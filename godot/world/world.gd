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

## Far-chunk batching (7d). Every chunk is its own MeshInstance3D with up to 4 surfaces, and each surface is a
## draw call in every pass (the depth pre-pass too), which costs most on integrated GPUs and OpenGL drivers.
## Chunks far enough out to draw with the lite shaders anyway are merged into REGION × REGION meshes on a worker
## thread, so the outer rings cost a few draw calls per region instead of a few per chunk. Near chunks stay
## separate so edits show at once. The ring where batching starts is one chunk past where the lite shaders
## start, so a region built a moment ago never draws a chunk that should already have the full shaders.
var batch_far := false
const REGION := 4                  # chunks per region side (64 × 64 blocks)
const BATCH_NEAR_LITE := 2         # shadows off (every chunk lite): batch chunks more than this many out (+1)
const REGION_SETTLE_MS := 250      # a region is rebuilt once nothing in it changed for this long
var _arrays := {}                  # Vector2i -> [whole, upper only or []] mesher arrays, kept for chunks in or near the batched ring
var _region_of := {}               # Vector2i chunk -> Vector2i region: chunks drawn by a built region (own node hidden)
var _regions := {}                 # Vector2i region -> MeshInstance3D
var _region_dirty := {}            # Vector2i region -> msec of its last change, waiting to be rebuilt
var _region_jobs := {}             # Vector2i region -> true while a worker builds it

## Cave culling (7c). Most quads in a loaded world are faces of caves nobody can see (61-78% have no sky light
## at all). The mesher splits each chunk at its lowest open-sky section: the upper part (that section and up)
## is always drawn; the lower part only when the camera could see into it. A chunk with a lower part keeps two
## meshes from the same arrays, the whole one and the upper part alone, on its one node, and the node shows
## the whole mesh only while its lower part could be seen (never a second node: no extra draw calls).
## The mesher also says which sides of each lower 16-block section connect through open cells. A search from
## the camera's section walks from section to section, only through sides that connect to the side it came in
## by, and never back against a direction it already took (a line of sight runs one way along each axis);
## upper sections count as all open. A lower part is drawn if a section of it with faces was reached.
## Sections of chunks not meshed yet count as all open, so nothing is hidden on a guess. Regions of batched
## far chunks draw whole meshes, as before.
var cave_cull := false
const CAVE_SETTLE_MS := 250        # after streaming changes connectivity, search again at most this often
var _cave_sec := PackedByteArray() # per section of the search grid: 1 if the last search reached it
var _cave_org := Vector3i(0, 0, -1)   # the grid's centre chunk (x, z) and radius; radius < 0: draw everything
var _cave_key := Vector4i(0, 0, 0, -1)   # camera chunk x, section, chunk z, render distance of the last search
var _cave_dirty := false           # a chunk's connectivity changed since the last search
var _cave_now := false             # ... and an edit did it: search before the frame is drawn
var _cave_t := 0                   # msec of the last search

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
	_cave_update()
	if not _region_dirty.is_empty():
		_start_region_jobs()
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
			_arrays.erase(p)
			if _region_of.has(p):
				_mark_region(_region_of[p])
				_region_of.erase(p)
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
	var parts := mesh_parts(ChunkMesher.new(nine, opts).build_parts())
	_mutex.lock()
	if urgent:
		_done.push_front(["mesh", c, parts, seq, true])
	else:
		_done.append(["mesh", c, parts, seq, false])
	_mutex.unlock()

## build_parts() as a chunk's node uses it: {whole: the whole mesh's layers, up: the upper part alone, or []
## without a lower part, split, conn, faces}. Joined on the worker thread, off the main one.
static func mesh_parts(parts: Dictionary) -> Dictionary:
	var has_lo := ChunkMesher.has_faces(parts["lo"])
	parts["whole"] = ChunkMesher.join_layers(parts["up"], parts["lo"]) if has_lo else parts["up"]
	if not has_lo:
		parts["up"] = []
	parts.erase("lo")
	return parts

func _apply_done(budget_ms: float) -> void:
	var t0 := Time.get_ticks_usec()
	while true:
		_mutex.lock()
		var job = _done.pop_front() if not _done.is_empty() else null
		_mutex.unlock()
		if job == null:
			break
		_jobs -= 1
		if job[0] == "region":
			_finish_region(job[1], job[2])
			if float(Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
				break
			continue
		var c: Chunk = job[1]
		if job[0] == "gen":
			c.stage = Chunk.Stage.READY
			_mark_neighbours_dirty(c)
		else:
			c.meshing = false
			if chunks.get(Vector2i(c.cx, c.cz)) == c and job[3] >= c.shown_seq:
				c.shown_seq = job[3]
				var parts: Dictionary = job[2]
				if _show_mesh(c, parts["whole"], parts) and job[4]:
					_cave_now = true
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
		_relite(c.whole_mesh, far)
		_relite(c.upper_mesh, far)
	_restate_batches()

func _relite(mesh: ArrayMesh, far: bool) -> void:
	if mesh == null:
		return
	for si in mesh.get_surface_count():
		var i := _materials.find(mesh.surface_get_material(si))
		if i == 0 or i == 1 or i == FAR_LITE or i == FAR_LITE + 1:
			mesh.surface_set_material(si, _material_for(i % FAR_LITE, far))

## shows a chunk's new mesh: `arrays` the whole mesh, parts what _mesh_task made of build_parts() (the upper
## part alone, or [] without a lower part, and the connectivity). Returns true when the connectivity changed.
func _show_mesh(c: Chunk, arrays: Array, parts := {}) -> bool:
	var p := Vector2i(c.cx, c.cz)
	var up: Array = parts.get("up", [])
	var changed := false
	if parts.has("conn"):
		# only the lower sections matter (upper ones are always drawn), so an edit on the surface doesn't
		# start a search
		var split: int = parts["split"]
		var faces: int = int(parts.get("faces", 255)) & ((1 << split) - 1)
		changed = parts["conn"] != c.conn or split != c.split or faces != c.faces
		c.conn = parts["conn"]
		c.split = split
		c.faces = faces
		if changed:
			_cave_dirty = true
	if batch_far:
		var ring := _batch_ring()
		if _region_of.has(p) or _keeps_arrays(p, ring):
			_arrays[p] = [arrays, up]
		else:
			_arrays.erase(p)
		if _region_of.has(p) or _batchable(p, ring):
			_mark_region(_region_key(p))
	if c.node == null:
		var mi := MeshInstance3D.new()
		mi.position = Vector3(c.cx * CS, 0, c.cz * CS)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		c.node = mi
		mi.set_meta("shown", in_view(c.cx, c.cz))
		shown_version += 1
	if _region_of.has(p):
		# its region draws it (from the arrays above once rebuilt); a mesh of its own would only be hidden
		(c.node as MeshInstance3D).mesh = null
		_drop_meshes(c)
		_apply_vis(c)
		return changed
	_set_node_mesh(c, arrays, up)
	return changed

## the chunk's own meshes: the whole one, and the upper part alone when there is a lower part to leave out
func _set_node_mesh(c: Chunk, arrays: Array, up := []) -> void:
	var far := far_lite(c.cx, c.cz)
	c.whole_mesh = _mesh_from(arrays, far)
	c.upper_mesh = _mesh_from(up, far) if not up.is_empty() else null
	(c.node as MeshInstance3D).mesh = c.whole_mesh
	c.node.set_meta("far_lite", far)
	_apply_vis(c)

## one layer set as a mesh (an empty mesh when every layer is empty: a chunk's null mesh means "in a region")
func _mesh_from(arrays: Array, far: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for li in arrays.size():
		if arrays[li] != null:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays[li])
			mesh.surface_set_material(mesh.get_surface_count() - 1, _material_for(li, far))
	return mesh

func _drop_meshes(c: Chunk) -> void:
	c.whole_mesh = null
	c.upper_mesh = null

## true when chunk c's terrain is on screen: its own mesh, or the region mesh that holds it (far terrain's mask).
## Cave culling doesn't count: a chunk whose parts are hidden because nothing can see them is still "drawn",
## so far terrain never fills in for it.
func chunk_drawn(c: Chunk) -> bool:
	if c.node == null:
		return false
	return bool(c.node.get_meta("shown", false)) or _region_of.has(Vector2i(c.cx, c.cz))

## shows the chunk's node inside the render distance unless a region draws it, with the whole mesh, or (cave
## culling) the upper part alone while nothing could see into the lower part
func _apply_vis(c: Chunk) -> void:
	if c.node == null:
		return
	var p := Vector2i(c.cx, c.cz)
	var shown: bool = c.node.get_meta("shown", false) and not _region_of.has(p)
	c.node.visible = shown
	if c.upper_mesh != null and c.whole_mesh != null:
		var want: ArrayMesh = c.whole_mesh if not shown or _lower_seen(c) else c.upper_mesh
		var mi := c.node as MeshInstance3D
		if mi.mesh != want:
			mi.mesh = want

## true when the chunk's whole mesh is on screen (its lower part included); for tests
func lower_drawn(c: Chunk) -> bool:
	return c.node != null and c.node.visible and (c.node as MeshInstance3D).mesh == c.whole_mesh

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
			if c.node.get_meta("shown", false) != v:
				c.node.set_meta("shown", v)
				shown_version += 1
			_apply_vis(c)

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

# ── far-chunk batching (see batch_far) ──

## turns batching on or off; off puts every chunk back on its own mesh at once
func set_batch_far(on: bool) -> void:
	if on == batch_far:
		return
	batch_far = on
	if on:
		_restate_batches()
	else:
		_clear_regions()

## how many chunks out the lite shaders start for batching purposes (-1: no batching)
func _batch_ring() -> int:
	if not batch_far:
		return -1
	return BATCH_NEAR_LITE if lite else lite_beyond

func _d2(p: Vector2i) -> int:
	var dx := p.x - _want_key.x
	var dz := p.y - _want_key.y
	return dx * dx + dz * dz

## the chunk is in the lite ring: keep its arrays, so it can join a region without being meshed again
func _keeps_arrays(p: Vector2i, ring: int) -> bool:
	return ring >= 0 and _d2(p) > ring * ring and in_view(p.x, p.y)

## the chunk belongs in its region mesh (one chunk past the start of the lite ring)
func _batchable(p: Vector2i, ring: int) -> bool:
	return ring >= 0 and _d2(p) > (ring + 1) * (ring + 1) and in_view(p.x, p.y)

func _region_key(p: Vector2i) -> Vector2i:
	return Vector2i(floori(float(p.x) / REGION), floori(float(p.y) / REGION))

func _mark_region(rk: Vector2i) -> void:
	_region_dirty[rk] = Time.get_ticks_msec()

## after the player moved a chunk or a setting changed: which chunks should be batched now, and which regions
## have to be rebuilt for it
func _restate_batches() -> void:
	if not batch_far:
		if not _regions.is_empty() or not _region_of.is_empty():
			_clear_regions()
		return
	var ring := _batch_ring()
	for p in chunks:
		var c: Chunk = chunks[p]
		if c.node == null:
			continue
		var keep := _keeps_arrays(p, ring)
		var want := _batchable(p, ring)
		var inr := _region_of.has(p)
		if want and not _arrays.has(p) and not inr:
			if not c.meshing:
				c.dirty = true      # it came from the near rings: mesh it again to get its arrays
		elif want != inr:
			_mark_region(_region_of[p] if inr else _region_key(p))
		if not keep and not inr:
			_arrays.erase(p)

## starts a worker for each region that changed and has settled (at most max_jobs jobs in flight overall)
func _start_region_jobs() -> void:
	var now := Time.get_ticks_msec()
	for rk in _region_dirty.keys():
		if _jobs >= max_jobs:
			break
		if _region_jobs.has(rk) or now - int(_region_dirty[rk]) < REGION_SETTLE_MS or _region_meshing(rk):
			continue
		_region_dirty.erase(rk)
		_start_region(rk)

## a chunk of the region is being meshed: wait for it, so the region isn't built twice in a row
func _region_meshing(rk: Vector2i) -> bool:
	for dz in REGION:
		for dx in REGION:
			var c: Chunk = chunks.get(Vector2i(rk.x * REGION + dx, rk.y * REGION + dz))
			if c != null and c.meshing:
				return true
	return false

func _start_region(rk: Vector2i) -> void:
	var ring := _batch_ring()
	var members: Array = []
	var parts: Array = []
	for dz in REGION:
		for dx in REGION:
			var p := Vector2i(rk.x * REGION + dx, rk.y * REGION + dz)
			var c: Chunk = chunks.get(p)
			if c == null or c.node == null or not _arrays.has(p) or not _batchable(p, ring):
				continue
			members.append(p)
			parts.append([Vector3(dx * CS, 0, dz * CS), _arrays[p][0]])
	if members.is_empty():
		_finish_region(rk, [members, [null, null, null, null]])
		return
	_region_jobs[rk] = true
	_jobs += 1
	var id := WorkerThreadPool.add_task(_region_task.bind(rk, members, parts), false, "batch region")
	_mutex.lock(); _tasks[id] = true; _mutex.unlock()

## worker: joins the members' arrays layer by layer, moving each chunk to its place in the region. The arrays
## are only read here; the main thread replaces a chunk's arrays when it is meshed again, never edits them.
func _region_task(rk: Vector2i, members: Array, parts: Array) -> void:
	var out := []
	for li in 4:
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		for part in parts:
			var layers: Array = part[1]
			var a = layers[li] if li < layers.size() else null
			if a == null or a[Mesh.ARRAY_VERTEX] == null or a[Mesh.ARRAY_INDEX] == null:
				continue
			var off: Vector3 = part[0]
			var base := verts.size()
			var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n := pv.size()
			verts.resize(base + n)
			for i in n:
				verts[base + i] = pv[i] + off
			if a[Mesh.ARRAY_NORMAL] != null: norms.append_array(a[Mesh.ARRAY_NORMAL])
			if a[Mesh.ARRAY_TEX_UV] != null: uvs.append_array(a[Mesh.ARRAY_TEX_UV])
			if a[Mesh.ARRAY_TEX_UV2] != null: uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
			if a[Mesh.ARRAY_COLOR] != null: cols.append_array(a[Mesh.ARRAY_COLOR])
			var src: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var ib := idx.size()
			var m := src.size()
			idx.resize(ib + m)
			for i in m:
				idx[ib + i] = src[i] + base
		if idx.is_empty():
			out.append(null)
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_INDEX] = idx
		# an attribute goes in only if every part had it (the mesher always gives all of them)
		var nv := verts.size()
		if norms.size() == nv: arr[Mesh.ARRAY_NORMAL] = norms
		if uvs.size() == nv: arr[Mesh.ARRAY_TEX_UV] = uvs
		if uv2.size() == nv: arr[Mesh.ARRAY_TEX_UV2] = uv2
		if cols.size() == nv: arr[Mesh.ARRAY_COLOR] = cols
		out.append(arr)
	_mutex.lock()
	_done.append(["region", rk, [members, out], 0])
	_mutex.unlock()

## main thread: shows the built region and hands each chunk over in the same frame, so nothing is drawn twice
## or not at all. Chunks no longer in it get their own mesh back from the kept arrays.
func _finish_region(rk: Vector2i, data: Array) -> void:
	_region_jobs.erase(rk)
	if _closing or not batch_far:
		return
	var members: Array = data[0]
	var out: Array = data[1]
	var mi: MeshInstance3D = _regions.get(rk)
	var mesh: ArrayMesh = null
	for li in out.size():
		if out[li] == null:
			continue
		if mesh == null:
			mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[li])
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material_for(li, true))
	var now_in := {}
	if mesh != null:
		if mi == null:
			mi = MeshInstance3D.new()
			mi.position = Vector3(rk.x * REGION * CS, 0, rk.y * REGION * CS)
			# past the shadowed ring: a region's large box would pull all of it into the shadow map
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_regions[rk] = mi
		mi.mesh = mesh
		for p in members:
			var c: Chunk = chunks.get(p)
			if c != null and c.node != null:
				now_in[p] = true
	elif mi != null:
		mi.queue_free()
		_regions.erase(rk)
	for p in _region_of.keys():
		if _region_of[p] == rk and not now_in.has(p):
			_region_of.erase(p)
			_release_chunk(p)
	for p in now_in:
		_region_of[p] = rk
		var c: Chunk = chunks[p]
		(c.node as MeshInstance3D).mesh = null    # the region draws it; its arrays stay for the next rebuild
		_drop_meshes(c)
		_apply_vis(c)
	shown_version += 1

## a chunk left its region: back on its own mesh, rebuilt from the kept arrays (or meshed again without them)
func _release_chunk(p: Vector2i) -> void:
	var c: Chunk = chunks.get(p)
	if c == null or c.node == null:
		_arrays.erase(p)
		return
	if _arrays.has(p):
		_set_node_mesh(c, _arrays[p][0], _arrays[p][1])
	else:
		c.dirty = true
	c.node.set_meta("shown", in_view(p.x, p.y))
	_apply_vis(c)
	if not _keeps_arrays(p, _batch_ring()):
		_arrays.erase(p)

## every chunk back on its own mesh, every region gone (batching off, a dimension change)
func _clear_regions() -> void:
	for p in _region_of.keys():
		_region_of.erase(p)
		_release_chunk(p)
	for rk in _regions:
		(_regions[rk] as Node).queue_free()
	_regions.clear()
	_region_dirty.clear()
	_arrays.clear()
	shown_version += 1

# ── cave culling (see cave_cull) ──

func set_cave_cull(on: bool) -> void:
	if on == cave_cull:
		return
	cave_cull = on
	_cave_key = Vector4i(0, 0, 0, -1)
	_cave_org = Vector3i(0, 0, -1)
	if on:
		_cave_update()
	else:
		for p in chunks:
			_apply_vis(chunks[p])

## where the scene is seen from: the current camera, else the streaming focus (headless tests)
func _eye() -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else _focus

## searches again when the camera entered another section, an edit changed what connects (at once, before
## the frame is drawn), or streaming did (at most every CAVE_SETTLE_MS)
func _cave_update() -> void:
	if not cave_cull:
		return
	var eye := _eye()
	var key := Vector4i(floori(eye.x / CS), floori(eye.y / ChunkMesher.SEC), floori(eye.z / CS), render_distance)
	if key != _cave_key or _cave_now or (_cave_dirty and Time.get_ticks_msec() - _cave_t >= CAVE_SETTLE_MS):
		_cave_key = key
		cave_search(eye)

## the search itself (see cave_cull), then every chunk's parts shown or hidden to match
func cave_search(eye: Vector3) -> void:
	_cave_t = Time.get_ticks_msec()
	_cave_dirty = false
	_cave_now = false
	var ex := floori(eye.x)
	var ey := floori(eye.y)
	var ez := floori(eye.z)
	if ey < 0 or ey >= CH or Blocks.opaque[get_block(ex, ey, ez)] == 1:
		_cave_org = Vector3i(0, 0, -1)     # above or below the world, or inside a block: draw everything
	else:
		_cave_org = Vector3i(floori(eye.x / CS), floori(eye.z / CS), render_distance + 1)
		_cave_sec = _cave_reach(_cave_org, ey / ChunkMesher.SEC)
	for p in chunks:
		_apply_vis(chunks[p])

## the breadth-first walk over the (2r + 1)² chunks around org, 8 sections each. Returns a byte per section
## (index (gz * w + gx) * 8 + s): 1 if a line of sight from the camera's section could reach it.
func _cave_reach(org: Vector3i, cam_s: int) -> PackedByteArray:
	var S := ChunkMesher.SECTIONS
	var r := org.z
	var w := 2 * r + 1
	var n := w * w * S
	# each section's connectivity rows; chunks not meshed yet are all open
	var open := PackedByteArray()
	open.resize(S * 6)
	open.fill(63)
	var rows := PackedByteArray()
	for gz in w:
		for gx in w:
			var c: Chunk = chunks.get(Vector2i(org.x + gx - r, org.y + gz - r))
			rows.append_array(c.conn if c != null and c.conn.size() == S * 6 else open)
	var sec := PackedByteArray()
	sec.resize(n)
	var done := PackedByteArray()     # per section and side it was entered by (6: the camera's own): sides left by
	done.resize(n * 7)
	var q := PackedInt32Array()       # section << 9 | entry side << 6 | directions taken so far
	var start := (r * w + r) * S + clampi(cam_s, 0, S - 1)
	sec[start] = 1
	q.append((start << 9) | (6 << 6))
	var head := 0
	while head < q.size():
		var v := q[head]
		head += 1
		var i := v >> 9
		var e := (v >> 6) & 7
		var m := v & 63
		# never step against a direction already taken: +X (bit 0) rules out -X (bit 1), and so on
		var exits := 63 & ~(((m & 21) << 1) | ((m & 42) >> 1))
		if e < 6:
			exits &= rows[i * 6 + e]
		var fresh := exits & ~done[i * 7 + e]
		if fresh == 0:
			continue
		done[i * 7 + e] |= fresh
		var s := i % S
		var col := i / S
		var gx := col % w
		var gz := col / w
		for f in 6:
			if (fresh & (1 << f)) == 0:
				continue
			var j := -1
			if f == 0:
				if gx < w - 1: j = i + S
			elif f == 1:
				if gx > 0: j = i - S
			elif f == 2:
				if s < S - 1: j = i + 1
			elif f == 3:
				if s > 0: j = i - 1
			elif f == 4:
				if gz < w - 1: j = i + w * S
			elif gz > 0:
				j = i - w * S
			if j < 0:
				continue
			sec[j] = 1
			q.append((j << 9) | ((f ^ 1) << 6) | m | (1 << f))
	return sec

## true when the last search could see into chunk c's lower part (or culling is off, the camera is in a block,
## or the chunk is outside the search)
func _lower_seen(c: Chunk) -> bool:
	if not cave_cull or _cave_org.z < 0 or c.conn.is_empty():
		return true
	var r := _cave_org.z
	var w := 2 * r + 1
	var gx := c.cx - _cave_org.x + r
	var gz := c.cz - _cave_org.y + r
	if gx < 0 or gz < 0 or gx >= w or gz >= w:
		return true
	var b := (gz * w + gx) * ChunkMesher.SECTIONS
	for s in mini(c.split, ChunkMesher.SECTIONS):
		# a section counts if the search reached it and a face of this chunk is in it (a section of solid rock
		# next to the camera's is reached, but has nothing to draw)
		if _cave_sec[b + s] == 1 and (c.faces & (1 << s)) != 0:
			return true
	return false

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
	_cave_org = Vector3i(0, 0, -1)
	_cave_key = Vector4i(0, 0, 0, -1)
	_urgent.clear()
	_clear_regions()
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
	_region_jobs.clear()

func _exit_tree() -> void:
	shutdown()
