class_name DropManager
extends Node3D
## Dropped items lying in the world: they fall and slide, bob and spin, merge with matching stacks nearby,
## drift toward the player and (wood and the like floats on water, stone and metal sinks: Items.floats) are picked up into the inventory, and vanish after 5 minutes.
## Listens for "spawn_drop" {id, count, pos, dur?, vel?} (mobs, broken blocks, death) and
## "drop_stack" {stack} (thrown from the player: Q, or items dragged out of an inventory window).

const LIFETIME := 300.0
const MAX_DROPS := 400
const PICKUP_RADIUS := 1.6       # starts drifting toward the player
const COLLECT_RADIUS := 0.7
const NAP := 6                   # ticks: how often what lies still looks whether the ground is there yet, or water has come
const NEAR := 20.0               # blocks: further off, what lies still turns in steps of TURN frames (about a pixel)
const TURN := 4
const LIGHT_ANEW := 4.0          # seconds: how long it keeps the light it found (_light)
const SIZE_BLOCK := 0.25
const SIZE_ITEM := 0.38

var world: VoxelWorld
var player: Player
var inv: Inventory
var ask := Callable()            # in a friend's world: (drop, room) asks the host for it, and (stack, pos, vel, delay) lays one down
var lay := Callable()
var sim = null                   # WorldSim: currents carry drops along
var drops: Array = []            # each: {stack, body: VoxelBody, node: Node3D, mesh: MeshInstance3D, age, delay, light_t, seed}
var _meshes := {}                # id -> Mesh (cached per item)
var _materials: Array[ShaderMaterial] = []   # one per light level 0..15 (shared by every drop)
var _merge_t := 0.0
var _changed := {}               # chunk -> when a block in it last changed (ticks_msec)
var _stirred := {}               # kinds of which one has moved or changed since they last tried to merge

func setup(w: VoxelWorld, p: Player, inventory: Inventory) -> void:
	world = w
	player = p
	inv = inventory
	Events.on("spawn_drop", _on_spawn_drop)
	Events.on("drop_stack", _on_drop_stack)
	Events.on("block_changed", _on_block_changed)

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
	Events.off("spawn_drop", _on_spawn_drop)
	Events.off("drop_stack", _on_drop_stack)
	Events.off("block_changed", _on_block_changed)

func _on_block_changed(d: Dictionary) -> void:
	if not drops.is_empty(): _changed[Vector2i(d.pos.x >> 4, d.pos.z >> 4)] = Time.get_ticks_msec()

## the light on it, from the sky and from lamps. Looking is dear (every lamp in nine chunks, the way to the open sky), and it's
## the same all over a block: so it keeps what it found, till it's in another block (not by bobbing on the water), one near it
## changes, or for LIGHT_ANEW
func _light(d: Dictionary) -> Vector2:
	var now := Time.get_ticks_msec()
	var p := Vector3i((d.body.pos + Vector3(0, 0.2, 0)).floor())
	if d.lit_at.x == p.x and d.lit_at.z == p.z and absi(d.lit_at.y - p.y) <= 1 and now - d.lit < LIGHT_ANEW * 1000.0 + d.seed * 300.0:
		var same := true
		for x in range(-1, 2):
			for z in range(-1, 2): same = same and int(_changed.get(Vector2i((p.x >> 4) + x, (p.z >> 4) + z), -1)) < d.lit
		if same: return d.light
	d.lit = now
	d.lit_at = p
	d.light = world.light_for_things(Vector3(p) + Vector3(0.5, 0.5, 0.5))
	return d.light

func _on_spawn_drop(d: Dictionary) -> void:
	var s: Dictionary = d.stack if d.get("stack") is Dictionary else Items.mk_stack(int(d.id), int(d.get("count", 1)), int(d.get("dur", -1)))
	var v: Vector3 = d.get("vel", Vector3(randf_range(-1.5, 1.5), 3.0, randf_range(-1.5, 1.5)))
	if lay.is_valid(): lay.call(s, d.pos, v, float(d.get("delay", 0.4)))
	else: spawn(s, d.pos, v, float(d.get("delay", 0.4)))

## throws a stack from the player's eyes in the look direction
func _on_drop_stack(d: Dictionary) -> void:
	var s = d.get("stack")
	if s == null or player == null:
		return
	var dir := player.look_dir()
	var from := player.eye_position() - Vector3(0, 0.3, 0) + dir * 0.3
	var v := dir * 5.5 + Vector3(0, 1.8, 0) + player.vel * 0.5
	if lay.is_valid(): lay.call((s as Dictionary).duplicate(), from, v, 1.5)
	else: spawn((s as Dictionary).duplicate(), from, v, 1.5)
	Events.emit_event("sfx", {"name": "throw", "vol": 0.6})

func spawn(stack: Dictionary, pos: Vector3, vel := Vector3.ZERO, delay := 0.4) -> void:
	if int(stack.get("count", 0)) <= 0 or int(stack.get("id", 0)) <= 0:
		return
	if drops.size() >= MAX_DROPS:
		var old := 0
		while old < drops.size() - 1 and _keeps(drops[old]): old += 1
		_remove(old)
	var body := VoxelBody.new(world, 0.125, 0.25)
	body.pos = pos - Vector3(0, 0.125, 0)
	body.vel = vel
	var node := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = _mesh_for(int(stack.id))
	if ItemMesh.is_flat(int(stack.id)):
		mesh.scale = Vector3.ONE * SIZE_ITEM
	mesh.material_override = _materials[15]
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mesh)
	add_child(node)
	var d := {"stack": stack, "body": body, "node": node, "mesh": mesh, "age": 0.0, "delay": delay,
		"light_t": 0.0, "seed": randf() * TAU, "copies": 1,
		"nap": 0, "lay": Vector3.INF, "turn": randi() % TURN,
		"light": Vector2.ZERO, "lit": -1000000, "lit_at": Vector3i.MAX}      # nap: ticks it still sleeps; lay: where it was a tick ago
	drops.append(d)
	_update_copies(d)
	_place(d)

## a beast's trophy, which there is only one of: it waits until it's fetched, and lava doesn't burn it
func _keeps(d: Dictionary) -> bool:
	return TrophyModels.is_one(int(d.stack.id))

func _remove(i: int) -> void:
	var d: Dictionary = drops[i]
	(d.node as Node3D).queue_free()
	drops.remove_at(i)

func clear() -> void:
	for d in drops:
		(d.node as Node3D).queue_free()
	drops.clear()
	_changed.clear()

func _physics_process(dt: float) -> void:
	var __t := Perf.start()
	_perf__physics_process(dt)
	Perf.add("drops", __t)

func _perf__physics_process(dt: float) -> void:
	if world == null or not Game.simulating():
		return
	_merge_t -= dt
	var do_merge := _merge_t <= 0.0
	if do_merge:
		_merge_t = 0.5
	var target := player.position + Vector3(0, 0.6, 0) if player != null else Vector3.ZERO
	var can_collect := player != null and Game.state != Game.State.DEAD and inv != null
	var kinds := {}                                              # id -> all there are of it, in their order, if one has stirred
	if do_merge:
		for id in _stirred: kinds[id] = []
		_stirred = {}
		for d in drops:
			if kinds.has(int(d.stack.id)): kinds[int(d.stack.id)].append(d)
	var i := drops.size() - 1
	while i >= 0:
		var d: Dictionary = drops[i]
		d.age += dt
		d.delay -= dt
		if ((d.age > LIFETIME and not _keeps(d)) or d.body.pos.y < 0.5) and not ask.is_valid():
			_remove(i)   # too old, or fell off a Skyreach island (the world's floor is at y = 0)
			i -= 1
			continue
		var b: VoxelBody = d.body
		# what lies still sleeps: it takes no steps but every NAP-th. You near it, or a push, wakes it at once
		if d.nap > 0:
			d.nap -= 1
			if b.vel != Vector3.ZERO or (can_collect and d.delay <= 0.0 and b.pos.distance_squared_to(target) < PICKUP_RADIUS * PICKUP_RADIUS): d.nap = 0
			elif d.nap > 0:
				if do_merge and kinds.has(int(d.stack.id)): _try_merge(i, kinds[int(d.stack.id)])
				i -= 1
				continue
		# only simulate drops in loaded chunks (others wait where they are)
		if world.is_ready_at(floori(b.pos.x), floori(b.pos.z)):
			var to_player := target - b.pos
			var dist := to_player.length()
			if can_collect and d.delay <= 0.0 and dist < PICKUP_RADIUS and inv.room(int(d.stack.id)) > 0:
				# drift toward the player, ignoring blocks for the last stretch
				b.vel = b.vel.lerp(to_player.normalized() * 9.0, 1.0 - exp(-12.0 * dt))
				b.pos += b.vel * dt
				if ask.is_valid():
					ask.call(d, inv.room(int(d.stack.id)))
					i -= 1
					continue
				if dist < COLLECT_RADIUS:
					_collect(i)
					i -= 1
					continue
			else:
				var gravity := 18.0
				if b.in_liquid:
					# bobs up in water, or goes to the bottom and rolls along it with the current; sinks slowly in lava
					gravity = -2.0 if _keeps(d) or (b.liquid_id == Blocks.WATER and Items.floats(int(d.stack.id))) else 5.0
					b.vel *= exp(-3.0 * dt)
					if sim != null:
						var f: Vector3 = sim.flow_at(b.pos + Vector3(0, 0.1, 0))
						var k := minf(1.0, dt * 3.0)
						b.vel.x += (f.x * 2.0 - b.vel.x) * k
						b.vel.z += (f.z * 2.0 - b.vel.z) * k
				b.step(dt, gravity, 20.0)
				if b.on_ground:
					var f := exp(-8.0 * dt)
					b.vel.x *= f
					b.vel.z *= f
					if (not b.in_liquid or not Items.floats(int(d.stack.id))) and absf(b.vel.x) + absf(b.vel.z) < 0.01:
						b.vel = Vector3.ZERO
						d.nap = NAP if b.pos == d.lay else 1 + randi() % NAP      # (not all of them in the same tick)
				if b.liquid_id == Blocks.LAVA and d.age > 0.5 and not _keeps(d) and not ask.is_valid():
					Events.emit_event("sfx", {"name": "fizz", "pos": b.pos})
					_remove(i)
					i -= 1
					continue
			if b.pos != d.lay:
				d.lay = b.pos
				_stirred[int(d.stack.id)] = true
			if do_merge and kinds.has(int(d.stack.id)):
				_try_merge(i, kinds[int(d.stack.id)])
		i -= 1

func _process(dt: float) -> void:
	var __t := Perf.start()
	_perf__process(dt)
	Perf.add("drops", __t)

func _perf__process(dt: float) -> void:
	var eye := player.position if player != null else Vector3.ZERO
	for d in drops:
		d.light_t -= dt
		if d.light_t <= 0.0:
			d.light_t = 0.5 + randf() * 0.2
			var l := _light(d)
			var sky := l.x / 15.0 * (0.1 + 0.9 * Game.daylight)
			var level: float = max(sky, l.y / 15.0)
			var mat := _materials[clampi(roundi(level * 15.0), 0, 15)]
			var mesh: MeshInstance3D = d.mesh
			if mesh.material_override != mat:
				mesh.material_override = mat
				for c in mesh.get_children():
					(c as MeshInstance3D).material_override = mat
		if d.nap > 0 and d.lay.distance_squared_to(eye) > NEAR * NEAR:
			d.turn = (d.turn + 1) % TURN
			if d.turn != 0: continue
		_place(d)

func _place(d: Dictionary) -> void:
	var t: float = d.age
	var node: Node3D = d.node
	node.position = d.body.pos + Vector3(0, 0.15 + sin(t * 2.6 + d.seed) * 0.05, 0)
	node.rotation.y = t * 1.4 + d.seed

func _collect(i: int) -> void:
	var d: Dictionary = drops[i]
	var s: Dictionary = d.stack
	var before := int(s.count)
	var left = inv.add_stack(s)
	var taken := before - (int(left.count) if left != null else 0)
	if taken > 0:
		Events.emit_event("sfx", {"name": "pop", "pitch": randf_range(0.85, 1.25)})
		Events.emit_event("item_picked_up", {"id": int(s.id), "count": taken})
		inv.changed()
	if left == null:
		_remove(i)
	else:
		d.stack = left
		_stirred[int(left.id)] = true
		_update_copies(d)

## merges this drop into a matching one close by (stackable items only) that comes before it in the list
func _try_merge(i: int, same: Array) -> void:
	var d: Dictionary = drops[i]
	var s: Dictionary = d.stack
	var id := int(s.id)
	var mx := Items.max_stack(id)
	if ask.is_valid() or mx <= 1 or s.has("dur") or int(s.count) >= mx:
		return
	for o: Dictionary in same:
		if is_same(o, d): return
		var os: Dictionary = o.stack
		if os.has("dur") or int(os.count) + int(s.count) > mx:
			continue
		if (o.body.pos as Vector3).distance_squared_to(d.body.pos) > 1.0:
			continue
		os.count = int(os.count) + int(s.count)
		o.age = min(o.age, d.age)
		_stirred[id] = true
		_update_copies(o)
		_remove(i)
		return

## a stack shows as 1, 2 or 3 copies depending on its size
func _update_copies(d: Dictionary) -> void:
	var n := int(d.stack.count)
	var want := 1 if n < 2 else (2 if n < 16 else 3)
	if want == d.copies:
		return
	var mesh: MeshInstance3D = d.mesh
	for c in mesh.get_children():
		c.queue_free()
	for k in range(1, want):
		var extra := MeshInstance3D.new()
		extra.mesh = mesh.mesh
		extra.material_override = mesh.material_override
		extra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		extra.position = Vector3(0.06 * k, 0.05 * k, -0.05 * k)
		extra.rotation.y = 0.4 * k
		mesh.add_child(extra)
	d.copies = want

func count() -> int:
	return drops.size()

# ── meshes ──
func _mesh_for(id: int) -> Mesh:
	if _meshes.has(id):
		return _meshes[id]
	var m: Mesh
	if not ItemMesh.is_flat(id):
		m = block_mesh(id, SIZE_BLOCK)
	else:
		m = ItemMesh.for_item(id)   # the icon extruded into a pixel-deep slab (scaled on the node)
	_meshes[id] = m
	return m

static func _tile_rect(tile: int) -> Rect2:
	var a := ChunkMesher.ATLAS
	return Rect2((float(tile % 16) * ChunkMesher.CELL + ChunkMesher.GUT) / a, (float(tile / 16) * ChunkMesher.CELL + ChunkMesher.GUT) / a,
		ChunkMesher.TILE / a, ChunkMesher.TILE / a)

## a block of the given size (feet at y = 0): each face uses the block's atlas tile, shaded per side like
## the terrain. Used for dropped blocks and falling sand/gravel.
## a block as a small 3D model: its collision box (a whole cube, a slab, a chest...) with each face's
## texture cropped to the box as in the world, the front (furnaces, tables, chests) facing +z
static func block_mesh(id: int, size: float) -> Mesh:
	if TrophyModels.is_one(id): return TrophyModels.mesh(id, size)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shade := [0.8, 0.8, 1.0, 0.5, 0.65, 0.65]
	var grass := Color(0.55, 0.78, 0.36)
	var bx := Blocks.box.slice(id * 6, id * 6 + 6) if Blocks.model[id] == Blocks.M_BOX else PackedFloat32Array([0, 0, 0, 1, 1, 1])
	var lo := Vector3(bx[0], bx[1], bx[2])
	var hi := Vector3(bx[3], bx[4], bx[5])
	for f in 6:
		var tile := Blocks.face_tile(id, f, 0)
		var r := _tile_rect(tile)
		var col := Color(shade[f], shade[f], shade[f])
		var t := Blocks.tint[id]
		if t == 2 or (t == 1 and f == 2):
			col *= grass
		var pts := []
		var uvs := []
		for k in 4:
			var c: Array = ChunkMesher.corner(f, k)
			var q := lo + (hi - lo) * Vector3(c[0], c[1], c[2])
			pts.append((q - Vector3(0.5, lo.y, 0.5)) * size)
			var u := 0.0
			var v := 0.0
			match f:
				0: u = 1.0 - q.z; v = 1.0 - q.y
				1: u = q.z; v = 1.0 - q.y
				2, 3: u = q.x; v = q.z
				4: u = q.x; v = 1.0 - q.y
				5: u = 1.0 - q.x; v = 1.0 - q.y
			uvs.append(Vector2(r.position.x + u * r.size.x, r.position.y + v * r.size.y))
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(col)
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])
	return st.commit()

## a flat item: its icon on a double-sided square standing upright
func _sprite_mesh(tile: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := _tile_rect(tile)
	var h := SIZE_ITEM * 0.5
	var pts := [Vector3(-h, 0, 0), Vector3(h, 0, 0), Vector3(h, SIZE_ITEM, 0), Vector3(-h, SIZE_ITEM, 0)]
	var uvs := [Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), Vector2(r.end.x, r.position.y), r.position]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color.WHITE)
		st.set_uv(uvs[k])
		st.add_vertex(pts[k])
	return st.commit()

# ── saving ──
func save_data() -> Array:
	var out := []
	for d in drops:
		out.append({"stack": d.stack, "pos": WorldSave.v3(d.body.pos), "age": snappedf(d.age, 0.1)})
	return out

func load_data(arr: Array) -> void:
	clear()
	for e in arr:
		if not (e is Dictionary): continue
		var s = Inventory._clean(e.get("stack"))
		if s == null: continue
		var n := drops.size()
		spawn(s, WorldSave.to_v3(e.get("pos")) + Vector3(0, 0.125, 0), Vector3.ZERO, 0.0)
		if drops.size() > n:
			drops[-1].age = float(e.get("age", 0.0))
