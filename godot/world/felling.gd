class_name Felling
extends Node3D
## Trees that come down when you cut through their trunk. The world's blocks change once, at the cut; from there on it's one
## piece that tips over its stump, away from you, faster and faster, until the trunk meets what is really there: the ground,
## a slope, a wall, another tree. A roof gives way under it (roofs.gd). It hurts whoever is under it by its weight and its speed there. Then it lies a moment,
## the crown breaks up, and the trunk falls into its logs where it lies: what cutting it log by log would have given.
## What is a tree and what isn't: wild_trees.gd. What it still owes you is in every save (save_data), so nothing is lost.

const MOST := 3                       # so many at a time; one more goes straight to its logs
const H := 1.0 / 120.0                # one small step
const MOST_STEPS := 6                 # in a frame: slower than that, it falls slower
const G := 17.0
const TIP := 0.16                     # how fast it starts to go, radians a second
const AIR := 0.10                     # what the air in its crown takes, by speed squared
const WOOD := 0.45                    # from a log's middle to its bark
const FARTHEST := 2.3                 # radians: over a cliff's edge it goes no further round than that
const ROOM := 0.8                     # radians: it goes your way if it gets that far, else it looks for a better one
const LONGEST := 9.0                  # seconds, whatever happens
const LIES := 2.4                     # as long as the trunk lies there
const SHEDS := 0.25                   # after that its crown breaks up,
const SHED_IN := 1.1                  # in so many seconds,
const BITS := 7                       # bit by bit
const HURTS_FROM := 2.5               # blocks a second at that place of the trunk

class Felled:
	var state := 0                    # 0 its picture is being made, 1 falling, 2 lies
	var cut := {}                     # WildTrees.cut
	var stump := Vector3i.ZERO        # the block that was cut out
	var hinge := Vector3.ZERO
	var dir := Vector3.FORWARD        # the way it falls
	var axis := Vector3.RIGHT
	var at := 0.0                     # how far over, radians
	var speed := 0.0
	var tall := 1.0
	var weighs := 1.0                 # in logs; a leaf is a twentieth
	var logs := PackedVector3Array()  # their middles, seen from the hinge as it stood
	var gives: Array = []             # [item, how many, where in the tree]
	var struck := {}                  # who has had it already
	var smashed := {}                 # what it broke of somebody's roof
	var node: Node3D = null
	var crown: MeshInstance3D = null
	var foliage: Array = []           # the crown's mesh, and how much of it has gone
	var gone := 0
	var drop := 0.0                   # it comes down on its stump first: how far, and how fast
	var sinks := 0.0
	var job := -1
	var arrays: Array = []
	var bounced := 0
	var wet := false
	var t := 0.0
	var creaked := 0.0

var trees: WildTrees
var roofs: Roofs
var hands = null                      # takes a block out as it should be: its drops, and what hangs on it
var world: VoxelWorld
var player: Player
var survival: Survival = null
var mobs = null
var fire = null                       # Wildfire: what burns isn't felled
var sim: WorldSim = null
var down: Array[Felled] = []
var told := Callable()                # (Felled): friends see it come down too (net/happenings.gd)
var taking := Callable()              # in a friend's world: (cells) takes them out here. What it breaks, hits and gives is the host's to say

func setup(w: VoxelWorld, p: Player, saved = []) -> void:
	world = w
	player = p
	trees = WildTrees.new(w, saved)
	roofs = Roofs.new(w, trees)

func _exit_tree() -> void:
	for t in down:
		if t.job >= 0: WorkerThreadPool.wait_for_task_completion(t.job)
	down.clear()

## somebody has just cut this block out of the world, standing there. True when a tree comes down for it
func cut(p: Vector3i, id: int, meta: int, from: Vector3) -> bool:
	var c := trees.cut(p, id, meta)
	if c.is_empty(): return false
	if fire != null and not fire.fires.is_empty():
		for q in c.logs.keys() + c.leaves.keys():
			if fire.fires.has(q): return false
	trees.grown.erase(c.base)
	var t := _one(c, p)
	var mid := Vector3(p) + Vector3(0.5, 1.0, 0.5)
	var lean := Vector3.ZERO                                   # a crooked tree goes a little the way it leans
	for q: Vector3i in c.logs: lean += Vector3(q.x - p.x, 0, q.z - p.z)
	for q: Vector3i in c.leaves: lean += Vector3(q.x - p.x, 0, q.z - p.z) * 0.05
	var away := Vector3(mid.x - from.x, 0, mid.z - from.z)
	away = away.normalized() if away.length() > 0.05 else Vector3(1, 0, 0)
	_aim(t, mid, (away + (lean / t.weighs).limit_length(1.0) * 0.35).normalized())
	t.speed = TIP
	for group: Dictionary in [c.logs, c.leaves]:
		for q: Vector3i in group:
			if Game.is_creative(): break
			for pair in Items.block_drops(int(group[q][0]), int(group[q][1]), randf(), null):
				t.gives.append([int(pair[0]), int(pair[1]), Vector3(q) + Vector3.ONE * 0.5 - t.hinge])
	if down.size() >= MOST:
		_take_out(t)
		_pay(t)
		return true
	_begin(t)
	if told.is_valid(): told.call(t)
	return true

func _one(c: Dictionary, p: Vector3i) -> Felled:
	var t := Felled.new()
	t.cut = c
	t.stump = p
	t.weighs = c.logs.size() + c.leaves.size() * 0.05
	return t

func _begin(t: Felled) -> void:
	down.append(t)
	t.job = WorkerThreadPool.add_task(_draw.bind(t, _copy(t), world.mesh_opts.duplicate()), true, "felled tree")

## in a friend's world: the host says which tree comes down, and which way
func follow(c: Dictionary, p: Vector3i, dir: Vector3) -> void:
	if down.size() >= MOST * 2 or not world.is_ready_at(p.x, p.z): return
	var t := _one(c, p)
	t.speed = TIP
	_turn(t, Vector3(p) + Vector3(0.5, 1.0, 0.5), dir)
	_begin(t)

## which way it can fall: away from you if there's room, else beside that, wherever it gets furthest
func _aim(t: Felled, mid: Vector3, want: Vector3) -> void:
	var best := -1.0
	t.drop = 1.0
	for turn in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var d := want.rotated(Vector3.UP, turn)
		_turn(t, mid, d)
		var free := 0.0
		while free < ROOM and not _meets(t, free + 0.1, 0.0): free += 0.1
		if free > best + 0.05:
			best = free
			t.dir = d
		if free >= ROOM: break
	_turn(t, mid, t.dir)
	t.drop = 0.0

func _turn(t: Felled, mid: Vector3, d: Vector3) -> void:
	t.dir = d
	t.axis = Vector3.UP.cross(d).normalized()
	t.hinge = mid + d * 0.5
	t.logs.clear()
	t.tall = 1.0
	for q: Vector3i in t.cut.logs:
		var v := Vector3(q) + Vector3.ONE * 0.5 - t.hinge
		t.logs.append(v)
		t.tall = maxf(t.tall, v.y + 0.5)

func _pose(t: Felled, at: float) -> Transform3D:
	return Transform3D(Basis(t.axis, at), t.hinge - Vector3(0, minf(t.drop, 0.999), 0))      # (the leaves' shader tells by it how high the hinge was: never the whole block)

func _hard(p: Vector3) -> bool:
	var id := world.get_block(floori(p.x), floori(p.y), floori(p.z))
	return Blocks.solid[id] == 1 and not Items.is_leaves(id)

## does the wood touch anything, that far over? up: only from that high up the trunk
func _meets(t: Felled, at: float, up := 0.0) -> bool:
	var pose := _pose(t, at)
	var side := t.dir * WOOD
	for v in t.logs:
		if v.y < maxf(1.2, up): continue
		var p := pose * (v + side)
		var c := Vector3i(floori(p.x), floori(p.y), floori(p.z))
		if t.state == 0 and (t.cut.logs.has(c) or t.cut.leaves.has(c)): continue
		if _hard(p) and not (taking.is_valid() and t.smashed.has(c)): return true
	return false

# ── its picture: the same blocks through the same mesher as the land, so nothing changes at the cut ──
const ON := 2                         # how high in the scratch chunk its foot stands
func _copy(t: Felled) -> Chunk:
	var c := Chunk.new(t.stump.x >> 4, t.stump.z >> 4)
	for group: Dictionary in [t.cut.logs, t.cut.leaves]:
		for q: Vector3i in group:
			var l := Vector3i(q.x - t.stump.x + 8, q.y - t.stump.y + ON, q.z - t.stump.z + 8)
			if l.x < 0 or l.x > 15 or l.z < 0 or l.z > 15: continue
			c.set_block(l.x, l.y, l.z, int(group[q][0]))
			c.meta[l.x + l.z * 16 + l.y * Blocks.AREA] = int(group[q][1])
	for z in 16:
		for x in 16:
			var wx := t.stump.x + x - 8
			var wz := t.stump.z + z - 8
			var from := world.get_chunk(wx >> 4, wz >> 4)
			if from == null or from.tints.is_empty(): continue
			for k in 3: c.tints[(x + z * 16) * 3 + k] = from.tints[((wx & 15) + (wz & 15) * 16) * 3 + k]
	return c

func _draw(t: Felled, c: Chunk, opts: Dictionary) -> void:
	var none := Chunk.new(0, 0)
	var mesher := ChunkMesher.new([none, none, none, none, c, none, none, none, none], opts)
	mesher.stands = t.stump - Vector3i(8, ON, 8)               # (leaves bend and sprigs stand by their place in the world)
	t.arrays = mesher.build()
	var seen := Transform3D(Basis.IDENTITY, Vector3(t.stump) - Vector3(8, ON, 8) - t.hinge)
	for layer in 2:
		if t.arrays[layer] != null: t.arrays[layer][Mesh.ARRAY_VERTEX] = seen * (t.arrays[layer][Mesh.ARRAY_VERTEX] as PackedVector3Array)

func _show(t: Felled) -> void:
	t.node = Node3D.new()
	add_child(t.node)
	var far := world.far_lite(t.stump.x >> 4, t.stump.z >> 4)
	var glow := world.approx_light(Vector3(t.stump) + Vector3(0.5, 0.5, 0.5)).y / 15.0
	for layer in 2:
		if t.arrays[layer] == null: continue
		if glow > 0.0:
			var uv2: PackedVector2Array = t.arrays[layer][Mesh.ARRAY_TEX_UV2]
			for i in uv2.size(): uv2[i].y = glow
			t.arrays[layer][Mesh.ARRAY_TEX_UV2] = uv2
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, t.arrays[layer])
		m.surface_set_material(0, world._material_for(layer, far))
		var mi := MeshInstance3D.new()
		mi.mesh = m
		t.node.add_child(mi)
		if layer == 1:
			t.crown = mi
			t.foliage = t.arrays[layer]
	t.arrays = []
	t.node.transform = _pose(t, t.at)

## its blocks leave the world, all at once. What was changed since the cut stays, and isn't given twice
func _take_out(t: Felled) -> void:
	var cells: Array[Vector3i] = []
	var lost := {}
	for group: Dictionary in [t.cut.logs, t.cut.leaves]:
		for q: Vector3i in group:
			if world.get_block(q.x, q.y, q.z) == int(group[q][0]): cells.append(q)
			else: lost[q] = true
	if not lost.is_empty():
		t.gives = t.gives.filter(func(g: Array) -> bool:
			var v: Vector3 = g[2] + t.hinge
			return not lost.has(Vector3i(floori(v.x), floori(v.y), floori(v.z))))
	if taking.is_valid():
		taking.call(cells)
		return
	world.fill(cells, Blocks.AIR)
	# fill() says nothing to anybody: the map, the meadow and the leaves next door hear of it once a column
	var columns := {}
	for q in cells:
		if not columns.has(Vector2i(q.x, q.z)) or columns[Vector2i(q.x, q.z)].y < q.y: columns[Vector2i(q.x, q.z)] = q
	for q: Vector3i in columns.values():
		Events.emit_event("block_changed", {"pos": q, "old": Blocks.LEAVES, "id": Blocks.AIR, "was": 0})
	if sim != null: sim.check_leaves_near(t.stump + Vector3i(0, int(t.tall * 0.6), 0))
	for q: Vector3i in t.cut.logs:
		if not lost.has(q): Events.emit_event("block_broken", {"pos": q, "id": int(t.cut.logs[q][0]), "meta": 0, "felled": true})
	for q: Vector3i in t.cut.torches:
		if Blocks.shape[world.get_block(q.x, q.y, q.z)] == Blocks.S_TORCH:
			var id := world.get_block(q.x, q.y, q.z)
			world.set_block(q.x, q.y, q.z, Blocks.AIR)
			if not Game.is_creative(): Events.emit_event("spawn_drop", {"id": id, "count": 1, "pos": Vector3(q) + Vector3.ONE * 0.5})

# ── the fall ──
func _process(dt: float) -> void:
	if down.is_empty(): return
	var t0 := Perf.start()
	if Game.simulating() or Game.state == Game.State.DEAD: update(dt)
	Perf.add("felling", t0)

func update(dt: float) -> void:
	var i := down.size() - 1
	while i >= 0:
		var t := down[i]
		if t.state == 0:
			if WorkerThreadPool.is_task_completed(t.job):
				WorkerThreadPool.wait_for_task_completion(t.job)
				t.job = -1
				_take_out(t)
				_show(t)
				t.state = 1
				_noise("crack", Vector3(t.stump) + Vector3.ONE * 0.5, t)
		elif t.state == 1:
			var left := minf(dt, H * MOST_STEPS)
			while left > 0.0 and t.state == 1:
				_step(t, minf(left, H))
				left -= H
			t.node.transform = _pose(t, t.at)
			if t.state == 1: _strike(t)
			t.creaked -= dt
			if t.creaked <= 0.0 and t.at < 0.5:
				t.creaked = randf_range(0.25, 0.5)
				_noise("creak", t.hinge, t)
		else:
			t.t += dt
			if t.crown != null and t.t >= SHEDS + SHED_IN * t.gone / BITS: _shed(t)
			if t.t >= LIES:
				_pay(t)
				t.node.queue_free()
				down.remove_at(i)
		i -= 1

func _step(t: Felled, h: float) -> void:
	t.t += h
	if t.drop < 1.0:                                           # the cut left a gap: down onto the stump, and there it goes
		t.sinks += G * h
		t.drop = minf(1.0, t.drop + t.sinks * h)
		t.at += TIP * 0.5 * h
		if t.drop >= 1.0: _noise("sits", t.hinge - Vector3(0, 1, 0), t)
		return
	# a stick on its end, tipping: the taller it is, the slower it goes; the crown brakes it in the air, water far more
	t.speed += h * (1.5 * G / t.tall * maxf(sin(t.at), 0.03) - AIR * t.speed * absf(t.speed))
	if _afloat(t):
		t.speed *= exp(-7.0 * h)
		if t.speed < 0.25 or t.at > PI * 0.5:
			_lands(t, 0.0)
			return
	var next := t.at + t.speed * h
	if t.speed > 0.0 and _meets(t, next):
		var hard := t.speed * t.tall
		var through := _smash(t, next)
		if t.bounced == 0: _thud(t, hard)
		if through: return                                     # (slower now; what's under it comes next)
		t.bounced += 1
		if hard < 2.0 or t.bounced > 3:
			_lands(t, hard)
			return
		t.speed *= -0.16
		return
	t.at = maxf(next, 0.0)
	if t.at >= FARTHEST or t.t > LONGEST: _lands(t, 0.0)

## it comes down on a roof: what of it breaks, breaks, and takes its speed for it. False when it holds
func _smash(t: Felled, at: float) -> bool:
	var pose := _pose(t, at)
	var hit: Array[Vector3i] = []
	var far := 0.0
	for v in t.logs:
		if v.y < 1.2: continue
		var p := pose * (v + t.dir * WOOD)
		if not _hard(p): continue
		hit.append(Vector3i(floori(p.x), floori(p.y), floori(p.z)))
		far = maxf(far, v.length())
	var power := Roofs.force(t.weighs, t.speed * far)
	var go := roofs.blow(hit, power, t.smashed)
	if go.is_empty(): return false
	var took := 0.0
	var heard := {}
	for q in go:
		var id := world.get_block(q.x, q.y, q.z)
		took += Roofs.strength(id)
		t.smashed[q] = true
		if not heard.has(Blocks.sounds[id]):
			heard[Blocks.sounds[id]] = true
			Events.emit_event("sfx", {"name": "break", "mat": Blocks.sounds[id], "pos": Vector3(q) + Vector3.ONE * 0.5, "pitch": 0.8})
	if hands != null: hands.lies = true
	if taking.is_valid(): go = []                              # (the host breaks them)
	for q in go:
		if hands != null: hands.remove_block_at(q, false)
		else: world.set_block(q.x, q.y, q.z, Blocks.AIR)
	if hands != null: hands.lies = false
	t.speed *= minf(sqrt(maxf(0.0, 1.0 - took / power)), 0.7)
	return true

## its trunk is in the water, all but the end that lies on the bank
func _afloat(t: Felled) -> bool:
	if t.at < 0.9: return false
	var pose := _pose(t, t.at)
	var wet := 0
	for v in t.logs:
		var p := pose * v
		if world.get_block(floori(p.x), floori(p.y), floori(p.z)) == Blocks.WATER: wet += 1
	if wet * 3 < t.logs.size(): return false
	if not t.wet:
		t.wet = true
		var tip := pose * Vector3(0, t.tall * 0.8, 0)
		if not taking.is_valid(): Events.emit_event("sfx", {"name": "splash", "pos": tip, "pitch": 0.6})
	return true

func _lands(t: Felled, _hard_: float) -> void:
	t.state = 2
	t.t = 0.0
	t.speed = 0.0

func _thud(t: Felled, hard: float) -> void:
	var pose := _pose(t, t.at)
	_noise("crash", pose * Vector3(0, t.tall * 0.7, 0), t)
	for k in 3: Events.emit_event("vfx_burst", {"pos": pose * Vector3(0, t.tall * (0.4 + k * 0.25), 0), "tile": _leaf_tile(t), "n": clampi(roundi(hard), 4, 14)})

func _leaf_tile(t: Felled) -> int:
	for q in t.cut.leaves: return Blocks.tex[int(t.cut.leaves[q][0]) * 4 + 1]
	return Blocks.tex[Blocks.LEAVES * 4 + 1]

## whoever is where the wood comes down, trunk or branch
func _strike(t: Felled) -> void:
	if t.speed <= 0.0 or t.at < 0.25: return
	var pose := _pose(t, t.at)
	var foot := pose * Vector3.ZERO
	var wood := PackedVector3Array()
	for v in t.logs: wood.append(pose * v)
	var near := func(at: Vector3, tall: float, wide: float) -> float:       # how fast the wood is where it touches this body, or 0
		var most := 0.0
		for p in wood:
			if absf(p.x - at.x) > wide + WOOD + 0.1 or absf(p.z - at.z) > wide + WOOD + 0.1 or p.y > at.y + tall + WOOD + 0.1 or p.y < at.y - WOOD: continue
			most = maxf(most, t.speed * foot.distance_to(p))
		return most
	if player != null and survival != null and not t.struck.has(player):
		var v: float = near.call(player.position, 1.8, 0.3)
		if v >= HURTS_FROM:
			t.struck[player] = true
			survival.damage(hurt(t.weighs, v), "A tree came down on you.", {"from": t.hinge})
	if mobs != null and not taking.is_valid():
		for m in mobs.mobs.duplicate():
			if t.struck.has(m) or not is_instance_valid(m) or not m.alive(): continue
			if m.body.pos.distance_squared_to(foot) > (t.tall + 4.0) * (t.tall + 4.0): continue
			var v: float = near.call(m.body.pos, m.body.height, m.body.half_w)
			if v < HURTS_FROM: continue
			t.struck[m] = true
			mobs.hit(m, hurt(t.weighs, v), t.hinge, false, minf(v * 0.6, 7.0))

## what it does to you: by its weight (in logs) and how fast it comes there. A small oak's top: a zombie nearly; a tall
## spruce's or a big oak's: anything that isn't a boss
static func hurt(weighs: float, fast: float) -> float:
	return clampf(fast * sqrt(weighs / 8.0) * 1.35, 1.0, 30.0)

# ── what's left of it ──
## one bit of the crown goes: every so many of its leaves, and they fly off where they were
func _shed(t: Felled) -> void:
	t.gone += 1
	var pose := _pose(t, t.at)
	if t.gone == 1 or t.gone == 4: _noise("leaves", pose * Vector3(0, t.tall * 0.7, 0), t)
	var n := 0
	for q: Vector3i in t.cut.leaves:
		n += 1
		if n % (BITS * 2) == t.gone: Events.emit_event("vfx_burst", {"pos": pose * (Vector3(q) + Vector3.ONE * 0.5 - t.hinge), "tile": _leaf_tile(t), "n": 4})
	if t.gone >= BITS:
		t.crown.queue_free()
		t.crown = null
		t.foliage = []
		return
	var all: PackedInt32Array = t.foliage[Mesh.ARRAY_INDEX]
	var left := PackedInt32Array()
	for i in range(0, all.size(), 6):                          # (a face is two triangles)
		if ((i / 6) * 2654435761 >> 7) % BITS >= t.gone: left.append_array(all.slice(i, i + 6))
	if left.is_empty(): return
	var part := t.foliage.duplicate()
	part[Mesh.ARRAY_INDEX] = left
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part)
	m.surface_set_material(0, t.crown.mesh.surface_get_material(0))
	t.crown.mesh = m

## where a thing of the tree is now: from the trunk out to its place, as far as there's room (never through the ground)
func _place(t: Felled, v: Vector3) -> Vector3:
	if t.state == 0: return v + t.hinge
	var pose := _pose(t, t.at)
	var p := pose * Vector3(-t.dir.x * 0.5, v.y, -t.dir.z * 0.5)
	var out := (pose * v - p) * 0.2
	for k in 6:
		if not world.is_ready_at(floori(p.x), floori(p.z)) or not _hard(p): break
		p.y = floorf(p.y) + 1.2
	for k in 5:
		if _hard(p + out): break
		p += out
	return p

func _pay(t: Felled) -> void:
	for g: Array in t.gives:
		Events.emit_event("spawn_drop", {"id": g[0], "count": g[1], "pos": _place(t, g[2]), "vel": Vector3(randf_range(-0.8, 0.8), 1.6, randf_range(-0.8, 0.8))})
	var pose := _pose(t, t.at)
	for q: Vector3i in t.cut.logs:
		if (q.y & 1) == 0 and t.state == 2: Events.emit_event("vfx_burst", {"pos": pose * (Vector3(q) + Vector3.ONE * 0.5 - t.hinge), "tile": Blocks.tex[int(t.cut.logs[q][0]) * 4 + 1], "n": 5})
	if t.state == 2: _noise("breaks", pose * Vector3(0, t.tall * 0.5, 0), t)
	t.gives = []

func _noise(what: String, at: Vector3, t: Felled) -> void:
	var big := clampf(t.weighs / 14.0, 0.5, 1.2)
	match what:
		"crack": Events.emit_event("sfx", {"name": "break", "mat": "wood", "pos": at, "pitch": 0.62})
		"sits": Events.emit_event("sfx", {"name": "place", "mat": "wood", "pos": at, "pitch": 0.5, "vol": big})
		"creak": Events.emit_event("sfx", {"name": "dig", "mat": "wood", "pos": at, "pitch": randf_range(0.42, 0.55), "vol": 0.7})
		"crash":
			Events.emit_event("sfx", {"name": "break", "mat": "wood", "pos": at, "pitch": 0.5, "vol": big})
			Events.emit_event("sfx", {"name": "break", "mat": "grass", "pos": at, "pitch": 0.55, "vol": big})
		"leaves": Events.emit_event("sfx", {"name": "break", "mat": "grass", "pos": at, "pitch": 0.8, "vol": 0.6})
		"breaks": Events.emit_event("sfx", {"name": "break", "mat": "wood", "pos": at, "pitch": 0.85, "vol": 0.7})

## for the save, as DropManager keeps its own: what the trees still coming down owe. The fall itself goes on
func save_data() -> Array:
	var out := []
	for t in down:
		if t.state == 0: continue                              # (its blocks are still in the world)
		for g: Array in t.gives:
			out.append({"stack": Items.mk_stack(g[0], g[1]), "pos": WorldSave.v3(_place(t, g[2])), "age": 0.0})
	return out

func clear() -> void:
	for t in down:
		if t.job >= 0: WorkerThreadPool.wait_for_task_completion(t.job)
		if t.node != null: t.node.queue_free()
	down.clear()
