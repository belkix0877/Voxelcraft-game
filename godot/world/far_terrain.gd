class_name FarTerrain
extends Node3D
## Far terrain (stage 5b): so the horizon is hills and coast rather than fog, the land beyond the render
## distance is drawn as a cheap, flat-coloured, blocky height field (Overworld only).
##
##   • the world is cut into TILE × TILE-block tiles; each tile samples the generator every 4 blocks (8 for the
##     farthest ring) with WorldGen.far_grid() — heights and map colours, no chunk is generated — and becomes one
##     mesh: a top per cell, and walls down to lower neighbours, so it reads as blocks
##   • tiles are built on worker threads (at most two at a time) and added within a small per-frame budget, so
##     moving never stalls a frame; tiles that leave the ring are freed
##   • it sits SINK blocks low, and the shader cuts it away over every chunk that has a real mesh, using a small
##     mask texture (one texel per chunk column around the player, rebuilt when the meshed set changes), so it
##     never pokes through real terrain (far_terrain.gdshader)
## The "far_terrain" setting picks how far: "off", "near" (EXTRA.near blocks past the render distance) or "far".

const TILE := 64
const EXTRA := {"near": 128, "far": 384}
const SINK := 0.6
const MAX_JOBS := 2
const NEAR_STEP := 4
const FAR_STEP := 8
const MASK_PER_FRAME := 500
const MASK := 64                   # chunk columns per side of the mask (the loaded area is at most 2·(24+3)+1)

var world: VoxelWorld
var mode := "off"
var tiles := {}                    # Vector2i -> {"node": MeshInstance3D, "step": int}
var _material: ShaderMaterial
var _want: Array = []              # [dist², Vector2i, step], nearest first
var _key := Vector4i(1 << 30, 0, 0, 0)
var _scan := true                  # the plan may still have tiles to start
var _building := {}                # Vector2i -> step being built
var _jobs := 0
var _tasks := {}
var _done: Array = []              # [Vector2i, step, arrays, epoch]
var _mutex := Mutex.new()
var _epoch := 0                    # bumped on clear(): results from before are dropped
var _active := false
var _mask_img: Image
var _mask_tex: ImageTexture
var _mask_sig := -1                # a cheap signature of the meshed set the mask was built from
var _mask_wait := 0
var _pass_keys: Array = []         # a mask pass in progress: the chunks to look at, how far it got, what it found
var _pass_i := 0
var _pass_cells := PackedInt32Array()
var _pass_sig := 0
var _mask_shown := -1               # world.shown_version the mask was last checked against
var _mask_origin := Vector2i(1 << 30, 0)

func setup(w: VoxelWorld) -> void:
	world = w
	MapColors.build()
	_material = ShaderMaterial.new()
	_material.shader = load("res://world/far_terrain.gdshader")
	_mask_img = Image.create(MASK, MASK, false, Image.FORMAT_R8)
	_mask_tex = ImageTexture.create_from_image(_mask_img)
	_material.set_shader_parameter("chunk_mask", _mask_tex)
	_material.set_shader_parameter("mask_size", float(MASK))

func set_mode(m: String) -> void:
	if m == mode:
		return
	mode = m if EXTRA.has(m) else "off"
	_key = Vector4i(1 << 30, 0, 0, 0)

## the distance (blocks) far terrain reaches, or 0 when it's off; main.gd pushes the fog out to it
func reach() -> float:
	if not _active or not EXTRA.has(mode) or world == null:
		return 0.0
	return float(world.render_distance * Blocks.CS + int(EXTRA[mode]))

## how the land is treated, for its colour (Care.map)
func set_care(map: Texture2D) -> void:
	_material.set_shader_parameter("care_map", map)
	_material.set_shader_parameter("care_on", 1.0 if map != null else 0.0)

## the sky ambient, brightness and the sun (direction towards it, colour × energy in linear) — every frame
func set_lighting(ambient: Color, brightness: float, sun_dir: Vector3, sun_color: Color, horizon := Color(0.68, 0.80, 0.95)) -> void:
	if _material != null:
		_material.set_shader_parameter("horizon", horizon)
		_material.set_shader_parameter("sky_ambient", ambient)
		_material.set_shader_parameter("brightness", brightness)
		_material.set_shader_parameter("sun_dir", sun_dir)
		_material.set_shader_parameter("sun_color", Vector3(sun_color.r, sun_color.g, sun_color.b))

## call every frame; overworld = false (the Emberdeep, the Skyreach) hides it
func update(focus: Vector3, overworld: bool) -> void:
	_active = overworld and EXTRA.has(mode) and world != null
	if not _active:
		if not tiles.is_empty() or not _building.is_empty():
			clear()
		return
	_apply_done(1.5)
	var rd := world.render_distance
	var pcx := floori(focus.x / Blocks.CS)
	var pcz := floori(focus.z / Blocks.CS)
	# the ring is planned round 2 x 2 chunk cells, so walking re-plans it every other chunk crossing at most (a
	# plan is ~700 tiles); the hole is a chunk smaller to make up for the centre being up to a chunk off
	var qx := floori(pcx / 2.0)
	var qz := floori(pcz / 2.0)
	var centre := Vector2(qx * 2 * Blocks.CS + Blocks.CS, qz * 2 * Blocks.CS + Blocks.CS)
	var hole := float(rd - 2) * Blocks.CS
	var tm := Perf.start()
	_update_mask(pcx, pcz)
	Perf.add("far mask", tm)
	var key := Vector4i(qx, qz, rd, int(EXTRA[mode]))
	if key != _key:
		_key = key
		tm = Perf.start()
		_plan(centre, hole, float(rd * Blocks.CS + int(EXTRA[mode])), float(rd * Blocks.CS + 96))
		Perf.add("far plan", tm)
		_scan = true
	if _tasks.size() > 32:
		for id in _tasks.keys():
			if WorkerThreadPool.is_task_completed(id):
				WorkerThreadPool.wait_for_task_completion(id)
				_tasks.erase(id)
	# tiles still to build (once a plan is all built or building, nothing new comes until the next plan)
	if _scan:
		var full := false
		for w in _want:
			if _jobs >= MAX_JOBS:
				full = true
				break
			var t: Vector2i = w[1]
			var step: int = w[2]
			if _building.has(t):
				continue
			var have = tiles.get(t)
			if have != null and int(have.step) == step:
				continue
			_start(t, step)
		_scan = full

## which tiles the ring needs, nearest first; frees the ones it no longer needs
func _plan(c: Vector2, hole: float, outer: float, near_edge: float) -> void:
	_want.clear()
	var needed := {}
	var buckets: Array = []
	var t0 := Vector2i(floori((c.x - outer) / TILE), floori((c.y - outer) / TILE))
	var t1 := Vector2i(floori((c.x + outer) / TILE), floori((c.y + outer) / TILE))
	for tz in range(t0.y, t1.y + 1):
		for tx in range(t0.x, t1.x + 1):
			var x0 := float(tx * TILE)
			var z0 := float(tz * TILE)
			var dx := maxf(maxf(x0 - c.x, 0.0), c.x - (x0 + TILE))
			var dz := maxf(maxf(z0 - c.y, 0.0), c.y - (z0 + TILE))
			var nearest := sqrt(dx * dx + dz * dz)
			if nearest > outer:
				continue
			var fx := maxf(absf(x0 - c.x), absf(x0 + TILE - c.x))
			var fz := maxf(absf(z0 - c.y), absf(z0 + TILE - c.y))
			if sqrt(fx * fx + fz * fz) < hole:
				continue   # wholly inside the loaded area: never seen
			var t := Vector2i(tx, tz)
			var step := NEAR_STEP if nearest < near_edge else FAR_STEP
			needed[t] = true
			var bi := int(nearest / Blocks.CS)
			while buckets.size() <= bi:
				buckets.append([])
			buckets[bi].append([nearest, t, step])
	# nearest first, by 16-block buckets (a sort with a comparison function cost milliseconds here)
	for bk: Array in buckets:
		_want.append_array(bk)
	for t in tiles.keys():
		if not needed.has(t):
			(tiles[t].node as Node).queue_free()
			tiles.erase(t)

func _start(t: Vector2i, step: int) -> void:
	_building[t] = step
	_jobs += 1
	var id := WorkerThreadPool.add_task(_build.bind(t, step, world.gen, _epoch), false, "far terrain")
	_mutex.lock(); _tasks[id] = true; _mutex.unlock()

func _build(t: Vector2i, step: int, gen: WorldGen, epoch: int) -> void:
	var arrays := build_arrays(gen, t, step)
	_mutex.lock()
	_done.append([t, step, arrays, epoch])
	_mutex.unlock()

## the mesh of one tile (pure, worker-safe): cells of step × step blocks, samples one cell past each edge
## so the walls along the tile's border match its neighbours
static func build_arrays(gen: WorldGen, t: Vector2i, step: int) -> Array:
	var cells := TILE / step
	var n := cells + 2
	var x0 := t.x * TILE - step + step / 2
	var z0 := t.y * TILE - step + step / 2
	var g := gen.far_grid(x0, z0, step, n)
	var hs: PackedInt32Array = g.heights
	var cs: PackedColorArray = g.colors
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var lin := PackedColorArray()
	lin.resize(n * n)
	for i in n * n:
		lin[i] = cs[i].srgb_to_linear()
	for j in range(1, n - 1):
		for i in range(1, n - 1):
			var k := i + j * n
			var y := float(hs[k] + 1) - SINK
			var ax := float((i - 1) * step)
			var az := float((j - 1) * step)
			var bx := ax + step
			var bz := az + step
			var c: Color = lin[k]
			_quad(verts, norms, cols, idx, Vector3(ax, y, az), Vector3(ax, y, bz), Vector3(bx, y, bz), Vector3(bx, y, az), Vector3.UP, c)
			var side := c * 0.86
			side.a = c.a if c.a > 0.5 else 1.0
			# walls down to each lower neighbour (each shared edge is drawn once, by the higher cell)
			var yw := float(hs[k - 1] + 1) - SINK
			if yw < y:
				_quad(verts, norms, cols, idx, Vector3(ax, y, az), Vector3(ax, yw, az), Vector3(ax, yw, bz), Vector3(ax, y, bz), Vector3.LEFT, side)
			var ye := float(hs[k + 1] + 1) - SINK
			if ye < y:
				_quad(verts, norms, cols, idx, Vector3(bx, y, bz), Vector3(bx, ye, bz), Vector3(bx, ye, az), Vector3(bx, y, az), Vector3.RIGHT, side)
			var yn := float(hs[k - n] + 1) - SINK
			if yn < y:
				_quad(verts, norms, cols, idx, Vector3(bx, y, az), Vector3(bx, yn, az), Vector3(ax, yn, az), Vector3(ax, y, az), Vector3.FORWARD, side)
			var ys := float(hs[k + n] + 1) - SINK
			if ys < y:
				_quad(verts, norms, cols, idx, Vector3(ax, y, bz), Vector3(ax, ys, bz), Vector3(bx, ys, bz), Vector3(bx, y, bz), Vector3.BACK, side)
	if step == NEAR_STEP: _skirts(verts, norms, cols, idx, hs, lin, n, step)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays

## Where the real land ends, on the border of some chunk, the far land beyond it can stand blocks higher than the real
## ground (caves, banks and buildings aren't in its samples). Its own walls only reach down to the far cell this side of
## the border, so there was a slit with the bright sky in it. So along every chunk border the far land goes SKIRT blocks
## further down, on both sides; it's only ever seen in such a slit. Cells of one height share a quad.
const SKIRT := 7.0
static func _skirts(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array,
		hs: PackedInt32Array, lin: PackedColorArray, n: int, step: int) -> void:
	var per := Blocks.CS / step
	var cells := n - 2
	for side in 4:
		var along_x := side >= 2                  # 0 west, 1 east, 2 north, 3 south
		var far_edge := side % 2 == 1
		var normal: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][side]
		for row in range(per - 1 if far_edge else 0, cells, per):
			var at := float((row + (1 if far_edge else 0)) * step)
			var i := 0
			while i < cells:
				var k := (i + 1) + (row + 1) * n if along_x else (row + 1) + (i + 1) * n
				var h := hs[k]
				var j := i + 1
				while j < cells and hs[(j + 1) + (row + 1) * n if along_x else (row + 1) + (j + 1) * n] == h: j += 1
				var y := float(h + 1) - SINK
				var c: Color = lin[k] * 0.86
				c.a = lin[k].a if lin[k].a > 0.5 else 1.0
				var a := float(i * step)
				var b := float(j * step)
				if along_x:
					_quad(verts, norms, cols, idx, Vector3(a, y, at), Vector3(a, y - SKIRT, at), Vector3(b, y - SKIRT, at), Vector3(b, y, at), normal, c)
				else:
					_quad(verts, norms, cols, idx, Vector3(at, y, a), Vector3(at, y - SKIRT, a), Vector3(at, y - SKIRT, b), Vector3(at, y, b), normal, c)
				i = j

## a quad a → b → c → d, wound to face `normal` (clockwise seen from the front: Godot's front faces)
static func _quad(v: PackedVector3Array, nm: PackedVector3Array, cl: PackedColorArray, ix: PackedInt32Array,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, col: Color) -> void:
	var base := v.size()
	v.append(a); v.append(b); v.append(c); v.append(d)
	for i in 4:
		nm.append(normal)
		cl.append(col)
	if (b - a).cross(c - a).dot(normal) > 0.0:
		ix.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	else:
		ix.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

func _apply_done(budget_ms: float) -> void:
	var t0 := Time.get_ticks_usec()
	while true:
		_mutex.lock()
		var job = _done.pop_front() if not _done.is_empty() else null
		_mutex.unlock()
		if job == null:
			break
		_jobs -= 1
		var t: Vector2i = job[0]
		var step: int = job[1]
		if int(job[3]) != _epoch:
			continue
		_building.erase(t)
		var still := false
		for w in _want:
			if w[1] == t and int(w[2]) == step:
				still = true
				break
		if not still:
			continue   # the player moved on while it was built
		var arrays: Array = job[2]
		var mesh := ArrayMesh.new()
		if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var e = tiles.get(t)
		var mi: MeshInstance3D
		if e == null:
			mi = MeshInstance3D.new()
			mi.position = Vector3(t.x * TILE, 0, t.y * TILE)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.material_override = _material
			add_child(mi)
			tiles[t] = {"node": mi, "step": step}
		else:
			mi = e.node
			e.step = step
		mi.mesh = mesh
		if float(Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
			break

## marks the chunk columns that have a real mesh, so the shader draws far terrain only where there is none.
## Checked every few frames; the texture is uploaded only when the set (or the player's chunk) changed.
func _update_mask(pcx: int, pcz: int) -> void:
	if _pass_keys.is_empty():
		_mask_wait -= 1
		if _mask_wait > 0:
			return
		_mask_wait = 4
		var ox := pcx - MASK / 2
		var oz := pcz - MASK / 2
		# nothing drawn has changed and the window hasn't moved: no pass
		if world.shown_version == _mask_shown and _mask_origin == Vector2i(ox, oz) and _mask_sig != -1:
			return
		_mask_shown = world.shown_version
		_mask_origin = Vector2i(ox, oz)
		_pass_keys = world.chunks.keys()
		_pass_i = 0
		_pass_cells = PackedInt32Array()
		_pass_sig = (ox * 73856093) ^ (oz * 19349663)
	# the pass looks at MASK_PER_FRAME chunks a frame: over every loaded chunk at once it took up to 9 ms, every
	# few frames while chunks stream in (the play test's stutter). The mask trails by a few frames; far terrain
	# sits a little lower than the real ground, so the overlap doesn't show.
	var ox := _mask_origin.x
	var oz := _mask_origin.y
	var batched: Dictionary = world._region_of
	var end := mini(_pass_i + MASK_PER_FRAME, _pass_keys.size())
	for j in range(_pass_i, end):
		var p: Vector2i = _pass_keys[j]
		var x: int = p.x - ox
		var z: int = p.y - oz
		if x < 0 or z < 0 or x >= MASK or z >= MASK:
			continue
		var c: Chunk = world.chunks.get(p)   # (it may have unloaded since the pass began)
		if c == null or c.node == null or not (c.node.visible or batched.has(p)):
			continue
		var i := z * MASK + x
		_pass_cells.append(i)
		_pass_sig = _pass_sig ^ ((i + 1) * 2654435761)
	_pass_i = end
	if _pass_i < _pass_keys.size():
		return
	_pass_keys = []
	var sig := _pass_sig ^ _pass_cells.size()
	if sig == _mask_sig:
		return
	_mask_sig = sig
	_mask_img.fill(Color(0, 0, 0))
	for i in _pass_cells:
		_mask_img.set_pixel(i % MASK, i / MASK, Color(1, 0, 0))
	_mask_tex.update(_mask_img)
	_material.set_shader_parameter("mask_origin", Vector2(ox, oz))

## true when the far terrain would be cut away at this world column (the chunk there has a real mesh); tests
func masked_at(x: float, z: float) -> bool:
	var o: Vector2 = _material.get_shader_parameter("mask_origin")
	var cx := floori(x / Blocks.CS) - int(o.x)
	var cz := floori(z / Blocks.CS) - int(o.y)
	if cx < 0 or cz < 0 or cx >= MASK or cz >= MASK:
		return false
	return _mask_img.get_pixel(cx, cz).r > 0.5

## drops every tile (waits for the workers first)
func clear() -> void:
	_wait_all()
	_epoch += 1
	for t in tiles:
		(tiles[t].node as Node).queue_free()
	tiles.clear()
	_mask_sig = -1
	_pass_keys = []
	_building.clear()
	_want.clear()
	_key = Vector4i(1 << 30, 0, 0, 0)

func _wait_all() -> void:
	_mutex.lock()
	var ids := _tasks.keys()
	_tasks.clear()
	_mutex.unlock()
	for id in ids:
		WorkerThreadPool.wait_for_task_completion(id)
	_mutex.lock(); _done.clear(); _mutex.unlock()
	_jobs = 0

func pending_jobs() -> int:
	return _jobs

func _exit_tree() -> void:
	_wait_all()
