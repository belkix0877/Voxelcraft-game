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
var save: WorldSave = null         # set before streaming starts to load/save edited chunks
var world_seed := 0
var chunks := {}                   # Vector2i -> Chunk
var kept := {}                     # Vector2i -> Chunk: player-edited chunks that went out of range (restored on return)
var shown_version := 0             # bumped whenever a chunk mesh appears, is hidden or shown, or goes away (far terrain's mask)
var _urgent := {}                  # Vector2i -> Chunk: edited chunks waiting to remesh (so update() needn't scan every chunk)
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
var lite := false                  # shadows off: solid and cut-out terrain use the unshaded lite shaders
## with shadows on, chunks farther than this many chunks (where shadows have faded out) draw with the lite
## shaders too: on OpenGL a shadowed sun draws every lit object a second time, so the full shaders are kept for
## the shadowed ring only (-1: every chunk uses the full shaders)
var lite_beyond := -1
const FAR_LITE := 4                # _materials index of the far (lite) terrain material; FAR_LITE + 1 cut-outs
const SHADERS := ["res://world/terrain.gdshader", "res://world/terrain_cutout.gdshader"]
const LITE_SHADERS := ["res://world/terrain_lite.gdshader", "res://world/terrain_cutout_lite.gdshader"]

func _init(seed_value: int) -> void:
	world_seed = seed_value
	gen = WorldGen.new(seed_value)
	max_jobs = max(2, OS.get_processor_count() - 1)
	VoxelLight._tables()   # build the shared lookup tables here, before any mesh worker can race to fill them

func _ready() -> void:
	var atlas: Texture2D = load("res://assets/textures/atlas.png")
	for path in ["res://world/terrain.gdshader", "res://world/terrain_cutout.gdshader", "res://world/water.gdshader", "res://world/portal.gdshader"]:
		var m := ShaderMaterial.new()
		m.shader = load(path)
		m.set_shader_parameter("atlas", atlas)
		_materials.append(m)
	_materials[2].render_priority = 1
	_materials[3].render_priority = 2
	for path in LITE_SHADERS:
		var m := ShaderMaterial.new()
		m.shader = load(path)
		m.set_shader_parameter("atlas", atlas)
		_materials.append(m)
	if lite:
		lite = false
		set_lite(true)

## the lite shaders skip the engine's light pass (the sun is lit per vertex, which is exact on flat block
## faces); they can't receive shadows, so they're used only while shadows are off
func set_lite(on: bool) -> void:
	if on == lite and not _materials.is_empty():
		return
	lite = on
	if _materials.is_empty():
		return   # applied in _ready
	for i in 2:
		(_materials[i] as ShaderMaterial).shader = load((LITE_SHADERS if on else SHADERS)[i])
	_refresh_far_lite()

## the sun for the lite shaders (the far-chunk ones always, the near ones while shadows are off): the direction
## towards it and its colour × energy (linear)
func set_sun(dir: Vector3, color: Color) -> void:
	if _materials.is_empty():
		return
	for i in ([0, 1, FAR_LITE, FAR_LITE + 1] if lite else [FAR_LITE, FAR_LITE + 1]):
		var m := _materials[i] as ShaderMaterial
		m.set_shader_parameter("sun_dir", dir)
		m.set_shader_parameter("sun_color", Vector3(color.r, color.g, color.b))

func set_brightness(v: float) -> void:
	for m in _materials:
		(m as ShaderMaterial).set_shader_parameter("brightness", v)

func set_ambient(c: Color) -> void:
	for m in _materials:
		(m as ShaderMaterial).set_shader_parameter("sky_ambient", c)

## a light the player holds: level 0..15 (0 = none) at a point (the eye), lighting the terrain like a torch
func set_hand_light(level: int, at: Vector3) -> void:
	var k := clampf(level / 15.0, 0.0, 1.0)
	for m in _materials:
		var sm := m as ShaderMaterial
		var was = sm.get_shader_parameter("hand_light")     # null until first set
		if k > 0.0 or (was != null and float(was) > 0.0):
			sm.set_shader_parameter("hand_light", k)
			sm.set_shader_parameter("hand_pos", at)

## the terrain's current sky ambient and brightness, for entities that light themselves the same way
func terrain_lighting() -> Dictionary:
	if _materials.is_empty():
		return {}
	var m := _materials[0] as ShaderMaterial
	return {"sky_ambient": m.get_shader_parameter("sky_ambient"), "brightness": m.get_shader_parameter("brightness")}

func set_waving(on: bool) -> void:
	for m in _materials:
		(m as ShaderMaterial).set_shader_parameter("wave_strength", 1.0 if on else 0.0)

# ── access ──
var void_below := false     # the Skyreach: nothing under y 0, you fall out of the world
func get_chunk(cx: int, cz: int) -> Chunk:
	return chunks.get(Vector2i(cx, cz))

func get_block(x: int, y: int, z: int) -> int:
	if y < 0: return Blocks.AIR if void_below else Blocks.BEDROCK
	if y >= CH: return Blocks.AIR
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.stage != Chunk.Stage.READY:
		return Blocks.AIR
	return c.blocks[(x & 15) + (z & 15) * CS + y * Blocks.AREA]

func is_ready_at(x: int, z: int) -> bool:
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	return c != null and c.stage == Chunk.Stage.READY

func get_meta_at(x: int, y: int, z: int) -> int:
	if y < 0 or y >= CH: return 0
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.stage != Chunk.Stage.READY:
		return 0
	return c.meta[(x & 15) + (z & 15) * CS + y * Blocks.AREA]

## changes only a block's metadata (facing, growth stage...) and remeshes its chunk
func set_meta_at(x: int, y: int, z: int, m: int) -> void:
	if y < 0 or y >= CH: return
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.stage != Chunk.Stage.READY: return
	var lx := x & 15
	var lz := z & 15
	var i := lx + lz * CS + y * Blocks.AREA
	if c.meta[i] == m: return
	c.meta[i] = m
	c.modified = true; c.save_dirty = true; c.dirty = true; _mark_urgent(c)
	# liquid surfaces and crops at a border are drawn using this block's meta too
	if lx == 0 or lx == 15 or lz == 0 or lz == 15:
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if (dx == -1 and lx != 0) or (dx == 1 and lx != 15) or (dz == -1 and lz != 0) or (dz == 1 and lz != 15) or (dx == 0 and dz == 0):
					continue
				var n: Chunk = chunks.get(Vector2i((x >> 4) + dx, (z >> 4) + dz))
				if n != null and n.stage == Chunk.Stage.READY:
					n.dirty = true
					_mark_urgent(n)
	var id := c.blocks[i]
	Events.emit_event("block_changed", {"pos": Vector3i(x, y, z), "old": id, "id": id})

## approximate light at a point for entities (dropped items, mobs): Vector2(sky 0..15, block 0..15).
## Light is only computed exactly inside the mesher, so this uses the height map for sky light and the
## nearby light sources (minus distance) for block light. Cheap enough to call a few times a second per entity.
func approx_light(p: Vector3) -> Vector2:
	var x := floori(p.x)
	var y := floori(p.y)
	var z := floori(p.z)
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.stage != Chunk.Stage.READY:
		return Vector2(15, 0)
	var h := c.heights[(x & 15) + (z & 15) * CS]
	var sky := 15.0 if y > h else clampf(13.0 - float(h - y) * 3.0, 0.0, 15.0)
	var blk := 0.0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var n: Chunk = chunks.get(Vector2i((x >> 4) + dx, (z >> 4) + dz))
			if n == null or n.stage != Chunk.Stage.READY:
				continue
			var bx := n.cx * CS
			var bz := n.cz * CS
			for i in n.emitters:
				var ex := bx + (i & 15)
				var ez := bz + ((i >> 4) & 15)
				var ey := i >> 8
				var v := float(Blocks.emit[n.blocks[i]] - absi(ex - x) - absi(ey - y) - absi(ez - z))
				if v > blk:
					blk = v
	return Vector2(sky, blk)

func is_solid(x: int, y: int, z: int) -> bool:
	return Blocks.solid[get_block(x, y, z)] == 1

## changes a block; remeshes this chunk (urgently) and the neighbours its light or faces can reach
func set_block(x: int, y: int, z: int, id: int, m := 0) -> bool:
	if y < 0 or y >= CH: return false
	var cx := x >> 4
	var cz := z >> 4
	var c: Chunk = chunks.get(Vector2i(cx, cz))
	if c == null or c.stage != Chunk.Stage.READY: return false
	var lx := x & 15
	var lz := z & 15
	var old := c.get_block(lx, y, lz)
	var mi := lx + lz * CS + y * Blocks.AREA
	if old == id:
		if c.meta[mi] != m:
			set_meta_at(x, y, z, m)
		return true
	c.set_block(lx, y, lz, id)
	c.meta[mi] = m
	c.modified = true; c.save_dirty = true; c.dirty = true; _mark_urgent(c)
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
				_mark_urgent(n)
	Events.emit_event("block_changed", {"pos": Vector3i(x, y, z), "old": old, "id": id})
	return true

## voxel ray (Amanatides & Woo): first targetable block within max_dist, or {} if none
## liquids are skipped unless want_liquid (buckets); portals are never hit
func raycast(origin: Vector3, dir: Vector3, max_dist: float, want_liquid := false, through_plants := false) -> Dictionary:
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
		if id != Blocks.AIR:
			var liquid := Blocks.model[id] == Blocks.M_LIQUID
			var portal := Blocks.layer[id] == 2 and not liquid and Blocks.model[id] != Blocks.M_CUBE
			var plant := through_plants and Blocks.model[id] == Blocks.M_CROSS
			if (want_liquid if liquid else not portal) and not plant and (liquid or _hits_box(id, pos, origin, dir)):
				return {"pos": pos, "normal": normal, "id": id, "dist": t, "meta": get_meta_at(pos.x, pos.y, pos.z)}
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
	var bx := Blocks.box_of(id, get_meta_at(pos.x, pos.y, pos.z))
	var a := Vector3(pos) + Vector3(bx[0], bx[1], bx[2])
	var b := Vector3(pos) + Vector3(bx[3], bx[4], bx[5])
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
		_cull_range(pcx, pcz)
		_refresh_far_lite()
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
	for p in _urgent.keys():
		var ch: Chunk = _urgent[p]
		if chunks.get(p) != ch or not ch.urgent:
			_urgent.erase(p)   # unloaded, or already remeshed
		elif ch.dirty and not ch.meshing and ch.stage == Chunk.Stage.READY and _neighbours_ready(ch.cx, ch.cz):
			_start_mesh(ch)
			_urgent.erase(p)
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
				shown_version += 1
			chunks.erase(p)
			if save != null:
				# edited chunks go to disk and are read back when they come into range again
				if c.save_dirty:
					save.save_chunk(c)
			elif c.modified:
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
	if save != null and save.has_chunk(c.cx, c.cz):
		save.load_chunk(c)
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
	# the options are copied here: a settings change replaces mesh_opts on the main thread while jobs run
	var id := WorkerThreadPool.add_task(_mesh_task.bind(c, nine, c.mesh_seq, urgent, mesh_opts.duplicate()), urgent, "mesh chunk")
	_mutex.lock(); _tasks[id] = true; _mutex.unlock()

func _mesh_task(c: Chunk, nine: Array, seq: int, urgent: bool, opts: Dictionary) -> void:
	var arrays := ChunkMesher.new(nine, opts).build()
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

## true when chunk (cx, cz) is past the shadowed ring and draws with the far (lite) materials
func far_lite(cx: int, cz: int) -> bool:
	if lite_beyond < 0 or lite:
		return false
	var dx := cx - _want_key.x
	var dz := cz - _want_key.y
	return dx * dx + dz * dz > lite_beyond * lite_beyond

## sets how far the full shaders reach (see lite_beyond) and re-materials the chunks already shown
func set_lite_beyond(chunks_out: int) -> void:
	if chunks_out == lite_beyond:
		return
	lite_beyond = chunks_out
	_refresh_far_lite()

func _material_for(layer: int, far: bool) -> Material:
	return _materials[FAR_LITE + layer] if far and layer < 2 else _materials[layer]

## swaps the terrain materials of chunks that crossed the edge of the shadowed ring
func _refresh_far_lite() -> void:
	if _materials.size() <= FAR_LITE + 1:
		return
	for p in chunks:
		var c: Chunk = chunks[p]
		if c.node == null:
			continue
		var far := far_lite(p.x, p.y)
		var mi := c.node as MeshInstance3D
		if mi.get_meta("far_lite", false) == far or mi.mesh == null:
			continue
		mi.set_meta("far_lite", far)
		for si in mi.mesh.get_surface_count():
			var i := _materials.find(mi.mesh.surface_get_material(si))
			if i == 0 or i == 1 or i == FAR_LITE or i == FAR_LITE + 1:
				mi.mesh.surface_set_material(si, _material_for(i % FAR_LITE, far))

func _show_mesh(c: Chunk, arrays: Array) -> void:
	var mesh := ArrayMesh.new()
	var far := far_lite(c.cx, c.cz)
	for li in arrays.size():
		if arrays[li] != null:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays[li])
			mesh.surface_set_material(mesh.get_surface_count() - 1, _material_for(li, far))
	if c.node == null:
		var mi := MeshInstance3D.new()
		mi.position = Vector3(c.cx * CS, 0, c.cz * CS)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		c.node = mi
		mi.visible = in_view(c.cx, c.cz)
		shown_version += 1
	(c.node as MeshInstance3D).mesh = mesh
	c.node.set_meta("far_lite", far)

## a chunk is drawn only inside the render distance (the circle that gets meshed). Chunks stay loaded a little
## beyond it so turning back is instant, but drawing them too cost up to 3× the draw calls after moving about
## (and they showed through the far terrain).
func in_view(cx: int, cz: int) -> bool:
	var dx := cx - _want_key.x
	var dz := cz - _want_key.y
	return dx * dx + dz * dz <= render_distance * render_distance + 1

func _cull_range(pcx: int, pcz: int) -> void:
	var r2 := render_distance * render_distance + 1
	for p in chunks:
		var c: Chunk = chunks[p]
		if c.node != null:
			var v: bool = (p.x - pcx) * (p.x - pcx) + (p.y - pcz) * (p.y - pcz) <= r2
			if c.node.visible != v:
				c.node.visible = v
				shown_version += 1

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

func _mark_urgent(c: Chunk) -> void:
	c.urgent = true
	_urgent[Vector2i(c.cx, c.cz)] = c

## writes every chunk changed since its last save; returns how many were written
func save_chunks() -> int:
	if save == null:
		return 0
	var n := 0
	for c: Chunk in chunks.values():
		if c.save_dirty and c.stage == Chunk.Stage.READY:
			save.save_chunk(c)
			n += 1
	for c: Chunk in kept.values():
		if c.save_dirty:
			save.save_chunk(c)
			n += 1
	return n

## swaps in another dimension's generator and save folder: waits for every worker job, drops all chunks
## (the caller saves edited ones first) and streams afresh from the next update()
func reset(new_gen: WorldGen, new_save: WorldSave) -> void:
	shutdown()
	for c: Chunk in chunks.values():
		if c.node:
			c.node.queue_free()
	chunks.clear()
	_urgent.clear()
	shown_version += 1
	kept.clear()
	_want.clear()
	_want_key = Vector3i(1 << 30, 0, 0)
	gen = new_gen
	save = new_save
	_closing = false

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
