class_name VoxelWorld
extends Node3D
## The block world: chunk streaming around a focus point, generation and meshing on worker threads,
## block get/set, and voxel raycasts.
##
## Each frame (update()):
##   1. unload chunks far outside the render distance
##   2. queue generation for missing chunks, nearest first (load order recomputed only on chunk change)
##   3. queue meshing for generated chunks whose 8 neighbours are generated (edits first)
##   4. apply finished jobs within a time budget, so streaming never causes a long frame

const CS := Blocks.CS
const CH := Blocks.CH

var gen: WorldGen
var world_seed := 0
var chunks := {}                   # Vector2i -> Chunk
var kept := {}                     # Vector2i -> Chunk: player-edited chunks that went out of range (restored on return)
var _unload_t := 0
var render_distance := 8
var max_jobs := 4
var upload_budget_ms := 4.0

var _materials: Array[Material] = []
var _jobs := 0                     # jobs in flight
var _tasks := {}                   # WorkerThreadPool task id -> true, so shutdown can wait for them
var _closing := false
var _done: Array = []              # finished jobs from worker threads: [kind, chunk, data, seq]
var _mutex := Mutex.new()
var _want: Array = []              # load order: [dist2, Vector2i] sorted
var _want_key := Vector3i(1 << 30, 0, 0)
var _focus := Vector3.ZERO
var mesh_opts := {"smooth": true, "ao": true, "fancy": true}

func _init(seed_value: int) -> void:
	world_seed = seed_value
	gen = WorldGen.new(seed_value)
	max_jobs = max(2, OS.get_processor_count() - 1)

func _ready() -> void:
	var atlas: Texture2D = load("res://assets/textures/atlas.png")
	for path in ["res://world/terrain.gdshader", "res://world/terrain_cutout.gdshader", "res://world/water.gdshader"]:
		var m := ShaderMaterial.new()
		m.shader = load(path)
		m.set_shader_parameter("atlas", atlas)
		_materials.append(m)
	_materials[2].render_priority = 1

func set_brightness(v: float) -> void:
	for m in _materials:
		(m as ShaderMaterial).set_shader_parameter("brightness", v)

func set_ambient(c: Color) -> void:
	for m in _materials:
		(m as ShaderMaterial).set_shader_parameter("sky_ambient", c)

func set_waving(on: bool) -> void:
	for m in _materials:
		(m as ShaderMaterial).set_shader_parameter("wave_strength", 1.0 if on else 0.0)

# ── access ──
func get_chunk(cx: int, cz: int) -> Chunk:
	return chunks.get(Vector2i(cx, cz))

func get_block(x: int, y: int, z: int) -> int:
	if y < 0: return Blocks.BEDROCK
	if y >= CH: return Blocks.AIR
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.stage != Chunk.Stage.READY:
		return Blocks.AIR
	return c.blocks[(x & 15) + (z & 15) * CS + y * Blocks.AREA]

func is_ready_at(x: int, z: int) -> bool:
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	return c != null and c.stage == Chunk.Stage.READY

func is_solid(x: int, y: int, z: int) -> bool:
	return Blocks.solid[get_block(x, y, z)] == 1

## changes a block; remeshes this chunk (urgently) and the neighbours its light or faces can reach
func set_block(x: int, y: int, z: int, id: int) -> bool:
	if y < 0 or y >= CH: return false
	var cx := x >> 4
	var cz := z >> 4
	var c: Chunk = chunks.get(Vector2i(cx, cz))
	if c == null or c.stage != Chunk.Stage.READY: return false
	var lx := x & 15
	var lz := z & 15
	var old := c.get_block(lx, y, lz)
	if old == id: return true
	c.set_block(lx, y, lz, id)
	c.modified = true; c.dirty = true; c.urgent = true
	var light_change := Blocks.opaque[old] != Blocks.opaque[id] or Blocks.emit[old] != Blocks.emit[id] or Blocks.atten[old] != Blocks.atten[id]
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dz == 0: continue
			var border := (lx == 0 if dx == -1 else (lx == 15 if dx == 1 else true)) and (lz == 0 if dz == -1 else (lz == 15 if dz == 1 else true))
			var reach := (lx + 1 if dx == -1 else (16 - lx if dx == 1 else 0)) + (lz + 1 if dz == -1 else (16 - lz if dz == 1 else 0))
			if not border and not (light_change and reach <= 15): continue
			var n: Chunk = chunks.get(Vector2i(cx + dx, cz + dz))
			if n != null and n.stage == Chunk.Stage.READY:
				n.dirty = true
				n.urgent = true
	Events.emit_event("block_changed", {"pos": Vector3i(x, y, z), "old": old, "id": id})
	return true

## voxel ray (Amanatides & Woo): first targetable block within max_dist, or {} if none
func raycast(origin: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
	var pos := Vector3i(floori(origin.x), floori(origin.y), floori(origin.z))
	var step := Vector3i(1 if dir.x > 0 else -1, 1 if dir.y > 0 else -1, 1 if dir.z > 0 else -1)
	var inv := Vector3(1e30 if dir.x == 0 else abs(1.0 / dir.x), 1e30 if dir.y == 0 else abs(1.0 / dir.y), 1e30 if dir.z == 0 else abs(1.0 / dir.z))
	var t_max := Vector3(
		((pos.x + (1 if step.x > 0 else 0)) - origin.x) / dir.x if dir.x != 0 else 1e30,
		((pos.y + (1 if step.y > 0 else 0)) - origin.y) / dir.y if dir.y != 0 else 1e30,
		((pos.z + (1 if step.z > 0 else 0)) - origin.z) / dir.z if dir.z != 0 else 1e30)
	var normal := Vector3i.ZERO
	var t := 0.0
	while t <= max_dist:
		var id := get_block(pos.x, pos.y, pos.z)
		if id != Blocks.AIR and Blocks.layer[id] != 2 and _hits_box(id, pos, origin, dir):
			return {"pos": pos, "normal": normal, "id": id, "dist": t}
		if t_max.x < t_max.y and t_max.x < t_max.z:
			pos.x += step.x; t = t_max.x; t_max.x += inv.x; normal = Vector3i(-step.x, 0, 0)
		elif t_max.y < t_max.z:
			pos.y += step.y; t = t_max.y; t_max.y += inv.y; normal = Vector3i(0, -step.y, 0)
		else:
			pos.z += step.z; t = t_max.z; t_max.z += inv.z; normal = Vector3i(0, 0, -step.z)
	return {}

## small blocks (torches, slabs, plants) are only hit inside their box
func _hits_box(id: int, pos: Vector3i, origin: Vector3, dir: Vector3) -> bool:
	if Blocks.model[id] == Blocks.M_CUBE:
		return true
	var o := id * 6
	var a := Vector3(pos) + Vector3(Blocks.box[o], Blocks.box[o + 1], Blocks.box[o + 2])
	var b := Vector3(pos) + Vector3(Blocks.box[o + 3], Blocks.box[o + 4], Blocks.box[o + 5])
	if Blocks.model[id] == Blocks.M_CROSS:
		a = Vector3(pos) + Vector3(0.15, 0, 0.15); b = Vector3(pos) + Vector3(0.85, 0.85, 0.85)
	return AABB(a, b - a).intersects_ray(origin, dir) != null

# ── streaming ──
func update(focus: Vector3, budget_ms := -1.0) -> void:
	if _closing:
		return
	_focus = focus
	var pcx := floori(focus.x / CS)
	var pcz := floori(focus.z / CS)
	var key := Vector3i(pcx, pcz, render_distance)
	_unload_t += 1
	if key != _want_key or _unload_t > 60:
		_unload_t = 0
		_unload_far(pcx, pcz)
	if key != _want_key:
		_want_key = key
		_want = []
		var r := render_distance + 1
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				_want.append([dx * dx + dz * dz, Vector2i(pcx + dx, pcz + dz)])
		_want.sort_custom(func(a, b): return a[0] < b[0])
	_apply_done(upload_budget_ms if budget_ms < 0 else budget_ms)
	if _tasks.size() > 64:
		for id in _tasks.keys():
			if WorkerThreadPool.is_task_completed(id):
				WorkerThreadPool.wait_for_task_completion(id)
				_tasks.erase(id)
	# edits first
	for c in chunks.values():
		var ch: Chunk = c
		if ch.urgent and ch.dirty and not ch.meshing and ch.stage == Chunk.Stage.READY and _neighbours_ready(ch.cx, ch.cz):
			_start_mesh(ch)
	# then nearest missing or stale chunks
	for w in _want:
		if _jobs >= max_jobs: break
		var p: Vector2i = w[1]
		var c: Chunk = chunks.get(p)
		if c == null and kept.has(p):
			c = kept[p]
			kept.erase(p)
			chunks[p] = c
			_mark_neighbours_dirty(c)
		elif c == null:
			c = Chunk.new(p.x, p.y)
			chunks[p] = c
			_start_gen(c)
		elif c.stage == Chunk.Stage.READY and c.dirty and not c.meshing and w[0] <= render_distance * render_distance + 1 and _neighbours_ready(p.x, p.y):
			_start_mesh(c)

func _neighbours_ready(cx: int, cz: int) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var n: Chunk = chunks.get(Vector2i(cx + dx, cz + dz))
			if n == null or n.stage != Chunk.Stage.READY:
				return false
	return true

func _unload_far(pcx: int, pcz: int) -> void:
	var r := render_distance + 3
	for p in chunks.keys():
		if abs(p.x - pcx) > r or abs(p.y - pcz) > r:
			var c: Chunk = chunks[p]
			if c.stage == Chunk.Stage.GENERATING or c.meshing:
				continue   # a worker still has it; try again later
			if c.node:
				c.node.queue_free()
				c.node = null
			chunks.erase(p)
			if c.modified:
				# keep the player's changes; the chunk is remeshed when it comes back into range
				c.dirty = true; c.urgent = false; c.shown_seq = 0
				kept[p] = c

func _start_gen(c: Chunk) -> void:
	c.stage = Chunk.Stage.GENERATING
	_jobs += 1
	var id := WorkerThreadPool.add_task(_gen_task.bind(c), false, "generate chunk")
	_mutex.lock(); _tasks[id] = true; _mutex.unlock()

func _gen_task(c: Chunk) -> void:
	gen.generate(c)
	c.finish_generation()
	_mutex.lock()
	_done.append(["gen", c, null, 0])
	_mutex.unlock()

func _start_mesh(c: Chunk) -> void:
	c.dirty = false
	c.meshing = true
	var urgent := c.urgent
	c.urgent = false
	c.mesh_seq += 1
	var nine := []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			nine.append(chunks.get(Vector2i(c.cx + dx, c.cz + dz)))
	_jobs += 1
	var id := WorkerThreadPool.add_task(_mesh_task.bind(c, nine, c.mesh_seq, urgent), urgent, "mesh chunk")
	_mutex.lock(); _tasks[id] = true; _mutex.unlock()

func _mesh_task(c: Chunk, nine: Array, seq: int, urgent: bool) -> void:
	var arrays := ChunkMesher.new(nine, mesh_opts).build()
	_mutex.lock()
	if urgent:
		_done.push_front(["mesh", c, arrays, seq])
	else:
		_done.append(["mesh", c, arrays, seq])
	_mutex.unlock()

func _apply_done(budget_ms: float) -> void:
	var t0 := Time.get_ticks_usec()
	while true:
		_mutex.lock()
		var job = _done.pop_front() if not _done.is_empty() else null
		_mutex.unlock()
		if job == null:
			break
		_jobs -= 1
		var c: Chunk = job[1]
		if job[0] == "gen":
			c.stage = Chunk.Stage.READY
			_mark_neighbours_dirty(c)
		else:
			c.meshing = false
			if chunks.get(Vector2i(c.cx, c.cz)) == c and job[3] >= c.shown_seq:
				c.shown_seq = job[3]
				_show_mesh(c, job[2])
		if float(Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
			break

## a chunk arriving changes its neighbours' borders and light
func _mark_neighbours_dirty(c: Chunk) -> void:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var n: Chunk = chunks.get(Vector2i(c.cx + dx, c.cz + dz))
			if n != null: n.dirty = true

func _show_mesh(c: Chunk, arrays: Array) -> void:
	var mesh := ArrayMesh.new()
	for li in 3:
		if arrays[li] != null:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays[li])
			mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[li])
	if c.node == null:
		var mi := MeshInstance3D.new()
		mi.position = Vector3(c.cx * CS, 0, c.cz * CS)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		c.node = mi
	(c.node as MeshInstance3D).mesh = mesh

## chunks with a visible mesh within r chunks of p (for loading progress)
func meshed_around(p: Vector3, r: int) -> Vector2i:
	var pcx := floori(p.x / CS)
	var pcz := floori(p.z / CS)
	var done := 0
	var total := 0
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			total += 1
			var c: Chunk = chunks.get(Vector2i(pcx + dx, pcz + dz))
			if c != null and c.shown_seq > 0:
				done += 1
	return Vector2i(done, total)

func pending_jobs() -> int:
	return _jobs

## waits for every worker job so the world can be freed safely (a job must never outlive the world)
func shutdown() -> void:
	_closing = true
	_mutex.lock()
	var ids := _tasks.keys()
	_mutex.unlock()
	for id in ids:
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
	_mutex.lock(); _done.clear(); _mutex.unlock()
	_jobs = 0

func _exit_tree() -> void:
	shutdown()
