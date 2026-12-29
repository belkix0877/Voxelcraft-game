class_name WorldSim
extends Node
## The living world, ported from the web version (07_world.js, 17_game.js):
##   • scheduled block updates: water and lava flow with levels (meta bits 0-2 = distance from a source,
##     bit 3 = falling), two water sources make a new one, lava meeting water hardens (basalt from a
##     source, cobblestone from a flow), plants and torches in the way are washed off;
##     sand, gravel and cinder fall (as falling-block entities) when nothing holds them up;
##     natural leaves more than 4 steps from a log decay after the log goes;
##   • random ticks: wheat grows in light, saplings grow into trees;
##   • currents: flow_at() says which way a liquid pushes things, running water and the rivers the land has.
## Any block change (the "block_changed" event) wakes the blocks around it. Updates only run within the
## simulation distance of the player; further ones wait.

const DELAY_WATER := 0.25
const DELAY_LAVA := 1.5
const BUDGET := 256               # updates per tick at most
const RANDOM_TICK_SECONDS := 25.0 # each growing block gets a growth chance about this often
static var DIR4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
static var DIR6 := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]

var world: VoxelWorld
var player: Node3D = null
var sim_time := 0.0
var runs := true                  # false in a friend's world: the host's game does all this
var others: Array = []            # and there, the guests: it goes on round them as well (anything with a position)
var pending := {}                 # Vector3i -> due time
var heap: Array = []              # binary heap of [due, Vector3i]
var still: Array = []              # Tides holding a chamber: the water in it is theirs, not ours
var felling: Felling = null        # trees that come down (world/felling.gd); it remembers which ones grew here
var falling: Array = []           # {id, meta, body: VoxelBody, node: MeshInstance3D}
var _materials: Array[ShaderMaterial] = []
var _meshes := {}

func setup(w: VoxelWorld, p: Node3D) -> void:
	world = w
	player = p
	Events.on("block_changed", _on_block_changed)
	Events.on("water_opened", _on_water_opened)

func _ready() -> void:
	var shader: Shader = load("res://entities/drop_item.gdshader")
	var atlas: Texture2D = load(Blocks.ATLAS)
	for i in 16:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("atlas", atlas)
		m.set_shader_parameter("light_level", max(float(i) / 15.0, 0.06))
		_materials.append(m)

func _exit_tree() -> void:
	Events.off("block_changed", _on_block_changed)
	Events.off("water_opened", _on_water_opened)

func _on_block_changed(d: Dictionary) -> void:
	if not runs: return
	var p: Vector3i = d.pos
	poke(p)
	for dv in DIR6:
		poke(p + dv)
	var old := int(d.old)
	# ice you break leaves the water it was: winter's always, however shallow
	if old == Blocks.ICE and int(d.id) == Blocks.AIR and (int(d.get("was", 0)) == Frost.MARK or world.get_block(p.x, p.y - 1, p.z) == Blocks.WATER):
		world.set_block(p.x, p.y, p.z, Blocks.WATER)
		var s := Seasons.current
		if s != null and s.over and s.world == world: s.frost.holes[p] = s.today
		return
	if old != int(d.id) and _is_log(old):
		check_leaves_near(p)

## ice has thawed (world/frost.gd): where the water has somewhere to go, it goes
func _on_water_opened(d: Dictionary) -> void:
	if not runs: return
	for p: Vector3i in d.cells:
		for dv: Vector3i in DIR6:
			if dv.y > 0: continue
			var id := world.get_block(p.x + dv.x, p.y + dv.y, p.z + dv.z)
			if Blocks.passable[id] == 1 or (id == Blocks.WATER and world.get_meta_at(p.x + dv.x, p.y + dv.y, p.z + dv.z) != 0):
				poke(p)
				poke(p + dv)

static func _is_log(id: int) -> bool:
	return id == Blocks.LOG or id == Blocks.BIRCH_LOG or id == Blocks.PINE_LOG or id == Blocks.BURNT_LOG or id == 70   # 70 charwood

static func _is_leaves(id: int) -> bool:
	return Items.is_leaves(id)

# ── scheduling ──
func schedule(p: Vector3i, delay: float) -> void:
	var due := sim_time + delay
	var cur = pending.get(p)
	if cur == null or due < float(cur):
		pending[p] = due
		_heap_push(due, p)

func poke(p: Vector3i) -> void:
	var id := world.get_block(p.x, p.y, p.z)
	if id == Blocks.WATER:
		if not _held(p):
			schedule(p, DELAY_WATER)
	elif id == Blocks.LAVA:
		schedule(p, DELAY_LAVA)
	elif Blocks.falls[id] == 1:
		schedule(p, 0.05)

func _physics_process(dt: float) -> void:
	if world == null or not runs or not Game.simulating():
		return
	var t := Perf.start()
	tick(dt)
	random_ticks(dt)
	_update_falling(dt)
	Perf.add("sim", t)

## runs due updates (at most BUDGET); returns how many ran
func tick(dt: float, budget := BUDGET) -> int:
	sim_time += dt
	if pending.is_empty():
		return 0
	var due := []
	var later := []
	var r := int(Settings.get_value("sim_distance")) * Blocks.CS + 8
	var c := player.position if player != null else Vector3.ZERO
	while not heap.is_empty() and float(heap[0][0]) <= sim_time and due.size() < budget:
		var e: Array = _heap_pop()
		var p: Vector3i = e[1]
		if pending.get(p) != e[0]:
			continue   # rescheduled or already done: a stale heap entry
		if player != null and maxi(absi(p.x - floori(c.x)), absi(p.z - floori(c.z))) > r and not _near_other(p, r):
			later.append(p)
			continue
		due.append(p)
	for p in later:
		var t := sim_time + 1.0 + randf()
		pending[p] = t
		_heap_push(t, p)
	for p: Vector3i in due:
		pending.erase(p)
		if world.is_ready_at(p.x, p.z):
			update(p)
	return due.size()

func _near_other(p: Vector3i, r: int) -> bool:
	for o in others:
		if maxi(absi(p.x - floori(o.position.x)), absi(p.z - floori(o.position.z))) <= mini(r, VoxelWorld.ALSO_R * 16 - 16): return true
	return false

func _held(p: Vector3i) -> bool:
	for t: Tide in still:
		if t.has(p):
			return true
	return false

func update(p: Vector3i) -> void:
	var id := world.get_block(p.x, p.y, p.z)
	if id == Blocks.WATER and _held(p):
		return
	if id == Blocks.WATER or id == Blocks.LAVA:
		flow(p, id)
	elif Blocks.falls[id] == 1:
		fall(p, id)
	elif _is_leaves(id) and not (world.get_meta_at(p.x, p.y, p.z) & Blocks.LEAF_PLAYER):
		decay(p, id)

# ── liquids ──
## puts a liquid into a cell, washing away whatever plant or torch was there (it drops as an item)
func pour(p: Vector3i, id: int, m: int) -> void:
	var cur := world.get_block(p.x, p.y, p.z)
	if cur != Blocks.AIR and not Blocks.is_liquid(cur):
		_drop_block(p, cur, world.get_meta_at(p.x, p.y, p.z))
	world.set_block(p.x, p.y, p.z, id, m)

func flow(p: Vector3i, id: int) -> void:
	var mx := Blocks.fluid_max(id)
	var m := world.get_meta_at(p.x, p.y, p.z)
	var lava := id == Blocks.LAVA
	# lava touching water cools into rock: basalt from a source, cobblestone from a flow
	if lava:
		for dv in DIR6:
			var q: Vector3i = p + dv
			if world.get_block(q.x, q.y, q.z) == Blocks.WATER:
				world.set_block(p.x, p.y, p.z, 61 if m == 0 else Blocks.COBBLE)   # 61 basalt
				Events.emit_event("sfx", {"name": "fizz", "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
				return
	var state := m
	if m != 0:
		if world.get_block(p.x, p.y + 1, p.z) == id:
			state = Blocks.FALLING
		else:
			var best := 99
			var sources := 0
			for d: Vector2i in DIR4:
				if world.get_block(p.x + d.x, p.y, p.z + d.y) != id:
					continue
				var nm := world.get_meta_at(p.x + d.x, p.y, p.z + d.y)
				if nm == 0:
					sources += 1
				var e := 0 if (nm & Blocks.FALLING) else (nm & 7)
				best = mini(best, e)
			var below := world.get_block(p.x, p.y - 1, p.z)
			if not lava and sources >= 2 and (Blocks.solid[below] == 1 or (below == id and world.get_meta_at(p.x, p.y - 1, p.z) == 0)):
				state = 0   # two sources make a new one
			else:
				state = -1 if best + 1 > mx else best + 1
		if state != m:
			if state < 0:
				world.set_block(p.x, p.y, p.z, Blocks.AIR)
			else:
				world.set_block(p.x, p.y, p.z, id, state)
			return
	var below_id := world.get_block(p.x, p.y - 1, p.z) if p.y > 0 else Blocks.BEDROCK
	if Blocks.passable[below_id] == 1:
		pour(p + Vector3i(0, -1, 0), id, Blocks.FALLING)
		return
	if below_id == id:
		return   # pouring into a pool of the same liquid
	var lvl := 1 if (state == 0 or (state & Blocks.FALLING)) else (state & 7) + 1
	if lvl > mx:
		return
	for d: Vector2i in DIR4:
		var q := Vector3i(p.x + d.x, p.y, p.z + d.y)
		if world.is_ready_at(q.x, q.z) and Blocks.passable[world.get_block(q.x, q.y, q.z)] == 1:
			pour(q, id, lvl)

## which way a liquid pushes things at a point and how hard (1: water running off), or ZERO outside liquids / in still pools
func flow_at(pos: Vector3) -> Vector3:
	var x := floori(pos.x)
	var y := floori(pos.y)
	var z := floori(pos.z)
	var id := world.get_block(x, y, z)
	if not Blocks.is_liquid(id):
		return Vector3.ZERO
	var m := world.get_meta_at(x, y, z)
	if m & Blocks.FALLING:
		return Vector3.DOWN
	if m == 0:
		return _river_at(x, y, z) if id == Blocks.WATER else Vector3.ZERO
	var h0 := Blocks.fluid_height(id, m)
	var f := Vector2.ZERO
	for d: Vector2i in DIR4:
		var nb := world.get_block(x + d.x, y, z + d.y)
		var hn := h0
		if nb == id:
			hn = Blocks.fluid_height(id, world.get_meta_at(x + d.x, y, z + d.y))
		elif Blocks.passable[nb] == 1:
			hn = 0.0
		f += Vector2(d) * (h0 - hn)
	if f.length() < 0.0001:
		return Vector3.ZERO
	f = f.normalized()
	return Vector3(f.x, 0, f.y)

const RIVER := 0.7                # how hard a river pushes in mid-stream, against water running off (you swim up it, slowly)
var _ways := {}                   # Vector2i -> WorldGen.river_way there: asked again and again by what floats
var _ways_of: WorldGen = null

## a river's current at this block of still water: none under ice, slack behind what stands in it, and past what it runs up against
func _river_at(x: int, y: int, z: int) -> Vector3:
	if y > Blocks.SEA or y < Blocks.SEA - 5:
		return Vector3.ZERO
	var w := river_way(x, z)
	if w == Vector2.ZERO or world.get_block(x, Blocks.SEA, z) != Blocks.WATER:
		return Vector3.ZERO
	var back := w.normalized()
	for k in [1, 2]:
		if Blocks.solid[world.get_block(floori(x + 0.5 - back.x * k), y, floori(z + 0.5 - back.y * k))] == 1:
			w *= 0.15 if k == 1 else 0.5
			break
	if Blocks.solid[world.get_block(x + int(signf(w.x)), y, z)] == 1: w.x = 0.0
	if Blocks.solid[world.get_block(x, y, z + int(signf(w.y)))] == 1: w.y = 0.0
	return Vector3(w.x, 0, w.y) * RIVER

## WorldGen.river_way, remembered
func river_way(x: int, z: int) -> Vector2:
	if _ways_of != world.gen or _ways.size() > 8192:
		_ways.clear()
		_ways_of = world.gen
	var k := Vector2i(x, z)
	if not _ways.has(k): _ways[k] = world.gen.river_way(x + 0.5, z + 0.5)
	return _ways[k]

# ── falling blocks ──
func fall(p: Vector3i, id: int) -> void:
	if p.y <= 0:
		return
	var below := world.get_block(p.x, p.y - 1, p.z)
	if Blocks.passable[below] == 0 and not Blocks.is_liquid(below):
		return
	var m := world.get_meta_at(p.x, p.y, p.z)
	world.set_block(p.x, p.y, p.z, Blocks.AIR)
	var body := VoxelBody.new(world, 0.49, 0.98)
	body.pos = Vector3(p.x + 0.5, p.y + 0.01, p.z + 0.5)
	var node := MeshInstance3D.new()
	node.mesh = _block_mesh(id)
	node.material_override = _material_at(body.pos + Vector3(0, 0.5, 0))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)
	node.position = body.pos
	falling.append({"id": id, "meta": m, "body": body, "node": node, "age": 0.0})

func _update_falling(dt: float) -> void:
	var i := falling.size() - 1
	while i >= 0:
		var f: Dictionary = falling[i]
		var b: VoxelBody = f.body
		f.age += dt
		b.step(dt, 28.0, 40.0)
		(f.node as MeshInstance3D).position = b.pos
		if b.on_ground or f.age > 20.0 or b.pos.y < -4.0:
			_land(f)
			falling.remove_at(i)
		elif int(f.age * 10.0) % 3 == 0:
			(f.node as MeshInstance3D).material_override = _material_at(b.pos + Vector3(0, 0.5, 0))
		i -= 1

func _land(f: Dictionary) -> void:
	var b: VoxelBody = f.body
	(f.node as Node).queue_free()
	var p := Vector3i(floori(b.pos.x), floori(b.pos.y + 0.5), floori(b.pos.z))
	var cur := world.get_block(p.x, p.y, p.z)
	if Blocks.passable[cur] == 1 or Blocks.is_liquid(cur):
		if cur != Blocks.AIR and not Blocks.is_liquid(cur):
			_drop_block(p, cur, world.get_meta_at(p.x, p.y, p.z))
		world.set_block(p.x, p.y, p.z, int(f.id), int(f.meta))
		Events.emit_event("sfx", {"name": "place", "mat": Blocks.sounds[int(f.id)], "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
	elif not Game.is_creative():
		# landed on something it can't replace (a torch's spot taken, a slab...): it breaks into an item
		Events.emit_event("spawn_drop", {"id": int(f.id), "count": 1, "pos": b.pos + Vector3(0, 0.5, 0)})

## lands every falling block straight away (used when saving)
func settle_falling() -> void:
	for f in falling:
		var b: VoxelBody = f.body
		var y := floori(b.pos.y + 0.5)
		while y > 1 and (Blocks.passable[world.get_block(floori(b.pos.x), y - 1, floori(b.pos.z))] == 1):
			y -= 1
		b.pos.y = y
		_land(f)
	falling.clear()

# ── leaves ──
## natural leaves near a removed log are checked a moment later (staggered so a tree thins out)
func check_leaves_near(p: Vector3i) -> void:
	for dy in range(-4, 6):
		for dz in range(-4, 5):
			for dx in range(-4, 5):
				var q := Vector3i(p.x + dx, p.y + dy, p.z + dz)
				var id := world.get_block(q.x, q.y, q.z)
				if _is_leaves(id) and not (world.get_meta_at(q.x, q.y, q.z) & Blocks.LEAF_PLAYER):
					schedule(q, 0.8 + randf() * 6.0)

func leaf_supported(p: Vector3i) -> bool:
	var seen := {p: true}
	var frontier := [p]
	for d in range(0, 5):
		if frontier.is_empty():
			break
		var next := []
		for c: Vector3i in frontier:
			for dv in DIR6:
				var q: Vector3i = c + dv
				if seen.has(q):
					continue
				seen[q] = true
				if not world.is_ready_at(q.x, q.z):
					return true   # unknown terrain: leave it be
				var nb := world.get_block(q.x, q.y, q.z)
				if _is_log(nb):
					return true
				if d < 4 and _is_leaves(nb):
					next.append(q)
		frontier = next
	return false

func decay(p: Vector3i, id: int) -> void:
	if leaf_supported(p):
		return
	var m := world.get_meta_at(p.x, p.y, p.z)
	world.set_block(p.x, p.y, p.z, Blocks.AIR)
	_drop_block(p, id, m)

## a block removed by the world (washed away, decayed) drops what it would drop by hand, in survival
func _drop_block(p: Vector3i, id: int, m: int) -> void:
	if Game.is_creative():
		return
	for pair in Items.block_drops(id, m, randf(), null):
		Events.emit_event("spawn_drop", {"id": int(pair[0]), "count": int(pair[1]), "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})

# ── growth ──
func random_ticks(dt: float) -> void:
	if player == null:
		return
	var far := int(Settings.get_value("sim_distance"))
	var chance := dt / RANDOM_TICK_SECONDS
	var been := {}                     # (where two stand together, it grows no faster)
	for who in [player] + others:
		var pcx := floori(who.position.x / Blocks.CS)
		var pcz := floori(who.position.z / Blocks.CS)
		var r := far if who == player else mini(far, VoxelWorld.ALSO_R - 1)
		_grow_round(pcx, pcz, r, chance, been)

func _grow_round(pcx: int, pcz: int, r: int, chance: float, been: Dictionary) -> void:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := world.get_chunk(pcx + dx, pcz + dz)
			if c == null or c.stage != Chunk.Stage.READY or c.ticks.is_empty() or been.has(c):
				continue
			if not others.is_empty(): been[c] = true
			for i in c.ticks.duplicate():
				if randf() > chance:
					continue
				var p := Vector3i(c.cx * Blocks.CS + (i & 15), i >> 8, c.cz * Blocks.CS + ((i >> 4) & 15))
				grow(p, c.blocks[i], c.meta[i])

## one growth step for a crop or sapling (random ticks and bone meal)
func grow(p: Vector3i, id: int, m: int, forced := false) -> bool:
	if id == Blocks.WHEAT and m >= 7:
		return false
	var pace := Farming.pace(world, p) if id == Blocks.WHEAT or Chunk.grows(id) else 1.0      # (the season)
	if pace <= 0.0 or (not forced and randf() >= pace):
		return false
	if id == Blocks.WHEAT:
		var l := world.approx_light(Vector3(p) + Vector3(0.5, 0.5, 0.5))
		if not forced and maxf(l.x * Game.daylight, l.y) < 8.0:
			return false
		world.set_meta_at(p.x, p.y, p.z, mini(7, m + (randi_range(3, 5) if forced else (2 if randf() < pace - 1.0 else 1))))
		return true
	if Chunk.grows(id):
		if not forced and (randf() >= 0.35 or world.approx_light(Vector3(p) + Vector3(0.5, 1.5, 0.5)).x < 10.0):
			return false
		if forced and not tree_room(p):
			return false  # boxed in: no bone meal used
		if forced and randf() >= 0.45:
			return true   # bone meal used, the tree didn't grow this time
		return grow_tree(id, p)
	return false

## true if a sapling has room to grow (six blocks of air or leaves above it)
func tree_room(p: Vector3i) -> bool:
	for dy in range(1, 7):
		var b := world.get_block(p.x, p.y + dy, p.z)
		if b != Blocks.AIR and not _is_leaves(b):
			return false
	return true

## grows a tree from a sapling if there is room above it
func grow_tree(sapling: int, p: Vector3i) -> bool:
	if not tree_room(p):
		return false
	world.set_block(p.x, p.y, p.z, Blocks.AIR)
	var r := randf()
	if felling != null: felling.trees.grew(p, WorldGen.kind_grown(sapling, r))
	for e in world.gen.tree_blocks(sapling, p.x, p.y - 1, p.z, r):
		var q: Vector3i = e[0]
		var id: int = e[1]
		if id == Blocks.DIRT:
			continue
		var cur := world.get_block(q.x, q.y, q.z)
		var ok := cur == Blocks.AIR or Blocks.replaceable[cur] == 1
		if _is_log(id) and _is_leaves(cur):
			ok = true
		if ok and not Blocks.is_liquid(cur):
			world.set_block(q.x, q.y, q.z, id, int(e[2]))
	return true

# ── helpers ──
func _material_at(pos: Vector3) -> ShaderMaterial:
	var l := world.approx_light(pos)
	var level: float = max(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0)
	return _materials[clampi(roundi(level * 15.0), 0, 15)]

func _block_mesh(id: int) -> Mesh:
	if not _meshes.has(id):
		_meshes[id] = DropManager.block_mesh(id, 0.98)
	return _meshes[id]

func clear() -> void:
	for f in falling:
		(f.node as Node).queue_free()
	falling.clear()
	pending.clear()
	heap.clear()

func _heap_push(t: float, p: Vector3i) -> void:
	heap.append([t, p])
	var i := heap.size() - 1
	while i > 0:
		var par := (i - 1) >> 1
		if float(heap[par][0]) <= t:
			break
		var tmp = heap[par]
		heap[par] = heap[i]
		heap[i] = tmp
		i = par

func _heap_pop() -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		var n := heap.size()
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < n and float(heap[l][0]) < float(heap[m][0]): m = l
			if r < n and float(heap[r][0]) < float(heap[m][0]): m = r
			if m == i:
				break
			var tmp = heap[m]
			heap[m] = heap[i]
			heap[i] = tmp
			i = m
	return top
