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
var _unload_busy := {}             # Vector2i -> true: should unload, but a worker had it
var _bands := {}                   # radii -> offsets near those circles (band_offsets)
var render_distance := 8
var max_jobs := 4
## Godot runs at most 3 in 10 of its threads on "low priority" jobs: one of four, which left the land to a single core
## (docs/design/LOADING-MEASURED.md). So some of the land's jobs go out as high priority, wide_for() of them at once. The
## engine's own work (culling, physics, shaders) wants a thread at any time too, so a couple always stay free while you play.
var spread := true                 # (the speed test measures without it as well)
var _wide := 0                     # high priority jobs in flight
var _wide_now := 0                 # and how many there may be
var upload_budget_ms := 4.0

var _materials: Array[Material] = []
var _jobs := 0                     # jobs in flight
var _tasks := {}                   # WorkerThreadPool task id -> true, so shutdown can wait for them
var _closing := false
var _done: Array = []              # finished jobs from worker threads: [kind, chunk, data, seq]
var _mutex := Mutex.new()
# load order around the player: [dist2, Vector2i offset] nearest first, built and sorted once per render distance
# (want_offsets) and read relative to _want_centre. Rebuilding and sorting ~2,600 entries on every chunk crossing
# cost tens of ms at high render distances, which showed up as a stutter whenever the player moved or flew.
var _want_offsets: Array = []
var _want_offsets_r := -1
var _want_centre := Vector2i.ZERO
var _want_key := Vector3i(1 << 30, 0, 0)
var _focus := Vector3.ZERO
var frost_line := -99.0                # water on land colder than this freezes over (world/frost.gd); -99 never
## playing together (net/): who else is here, in chunks. The host keeps the land round its guests too (not drawn, just there)
var also: Array[Vector2i] = []
const ALSO_R := 6
var _also_t := 0
var told := Callable()                 # (pos, id, meta, what it was) for every block that changes
var landed := Callable()               # (chunk) each chunk that has just been made
var gate := Callable()                 # (Vector2i) -> bool: a guest's land waits here for what the host has to say about it
var swimmer := Vector3i(0, -99, 0)     # somebody is in the water here: it stays open round them
var care: Care = null                  # how the land is, for its colour (world/care.gd)
var mesh_opts := {"smooth": true, "ao": true, "fancy": true}
var lite := false                  # shadows off: solid and cut-out terrain use the unshaded lite shaders
## with shadows on, chunks farther than this many chunks (where shadows have faded out) draw with the lite
## shaders too: on OpenGL a shadowed sun draws every lit object a second time, so the full shaders are kept for
## the shadowed ring only (-1: every chunk uses the full shaders)
var lite_beyond := -1
const MEADOW := 6                  # _materials index of the blades of grass (world/meadow.gd)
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
var _arrays := {}                  # Vector2i -> the mesher's arrays, kept for chunks in or near the batched ring
var _region_of := {}               # Vector2i chunk -> Vector2i region: chunks drawn by a built region (own node hidden)
var _regions := {}                 # Vector2i region -> MeshInstance3D
var _region_dirty := {}            # Vector2i region -> msec of its last change, waiting to be rebuilt
var _region_jobs := {}             # Vector2i region -> true while a worker builds it

## the world's generation (WorldGen.gen_version): 1 for worlds made before 1.0.10, 2 for newer ones
var gen_version := 1

func _init(seed_value: int, p_gen_version := 1) -> void:
	world_seed = seed_value
	gen_version = p_gen_version
	gen = WorldGen.new(seed_value)
	gen.gen_version = gen_version
	max_jobs = max(2, OS.get_processor_count() - 1)
	VoxelLight._tables()   # build the shared lookup tables here, before any mesh worker can race to fill them

## how many land jobs may take a thread beside the low priority ones, on a computer with so many threads. Behind the
## loading screen nearly all; in play two threads stay free, and more than MOST at once only get in each other's way
const MOST := 8
static func wide_for(threads: int, loading: bool) -> int:
	return maxi(0, mini(threads - (1 if loading else 2), MOST) - maxi(1, int(threads * 0.3)))

func _ready() -> void:
	var atlas: Texture2D = load(Blocks.ATLAS)
	for path in ["res://world/terrain.gdshader", "res://world/terrain_cutout.gdshader", "res://world/water.gdshader", "res://world/portal.gdshader"]:
		var m := ShaderMaterial.new()
		m.shader = load(path)
		m.set_shader_parameter("atlas", atlas)
		_materials.append(m)
	_materials[0].set_shader_parameter("atlas_smooth", atlas)      # the rich ground reads the grain from it, whatever the filter
	_materials[2].set_shader_parameter("ripples", load(NaturalLight.RIPPLES))
	_materials[2].render_priority = 1
	_materials[3].render_priority = 2
	for path in LITE_SHADERS:
		var m := ShaderMaterial.new()
		m.shader = load(path)
		m.set_shader_parameter("atlas", atlas)
		_materials.append(m)
	var blades := ShaderMaterial.new()
	blades.shader = load("res://world/meadow.gdshader")
	blades.set_shader_parameter("atlas", atlas)
	_materials.append(blades)
	if lite:
		lite = false
		set_lite(true)
	if alpha_coverage:
		alpha_coverage = false
		set_alpha_coverage(true)
	if texture_filter != "crisp":
		var f := texture_filter
		texture_filter = "crisp"
		set_texture_filter(f)
	if surfaces != "flat":
		set_surfaces(surfaces)
	if water_quality != "classic":
		set_water_quality(water_quality, water_compat)

## Texture filtering (8b): "crisp" (the original look), "balanced" or "smooth"; see terrain_common.gdshaderinc.
## Set it before add_child, or call set_texture_filter later. Crisp leaves the materials exactly as they were.
var texture_filter := "crisp"
const FILTER_MODES := {"crisp": 0, "balanced": 1, "smooth": 2}
## _materials that sample the block atlas through terrain_common (not the portal's)
const ATLAS_MATERIALS := [0, 1, 2, FAR_LITE, FAR_LITE + 1]

func set_texture_filter(mode: String) -> void:
	if not FILTER_MODES.has(mode):
		mode = "crisp"
	if mode == texture_filter and not _materials.is_empty():
		return
	texture_filter = mode
	if _materials.is_empty():
		return   # applied in _ready
	for i in ATLAS_MATERIALS:
		var m := _materials[i] as ShaderMaterial
		m.set_shader_parameter("texture_filter", FILTER_MODES[mode])
		if m.get_shader_parameter("atlas_mip") == null:      # the same texture, read in other ways
			m.set_shader_parameter("atlas_mip", m.get_shader_parameter("atlas"))
			m.set_shader_parameter("atlas_smooth", m.get_shader_parameter("atlas"))

## With shadows off nothing stands between a low sun and the block faces turned to it, so at dawn and dusk
## those faces lit up far brighter than with shadows on, where hills and trees cover most of them. This
## scales the sun down as it nears the horizon (half strength at the horizon, full from h = 0.3 up) as a
## stand-in for that cover. h is the sun's height (sin of its angle); the moon (h < 0) is left as it is.
const LOW_SUN_FLOOR := 0.5

static func low_sun_scale(h: float) -> float:
	if h < 0.0:
		return 1.0
	return lerpf(LOW_SUN_FLOOR, 1.0, smoothstep(0.0, 0.3, h))

## the lite shaders skip the engine's light pass (the sun is lit per vertex, which is exact on flat block
## faces); they can't receive shadows, so they're used only while shadows are off
func set_lite(on: bool) -> void:
	if on == lite and not _materials.is_empty():
		return
	lite = on
	if _materials.is_empty():
		return   # applied in _ready
	for i in 2:
		(_materials[i] as ShaderMaterial).shader = load(_shader_path(i))
	_refresh_far_lite()

## the shader near chunks draw with: 0 solid, 1 cut-out
func _shader_path(layer: int) -> String:
	if layer == 0 and surfaces != "flat" and not lite: return REAL_SHADER if surfaces == "real" else RICH_SHADER
	return _cutout_path((LITE_SHADERS if lite else SHADERS)[layer])

## Settings "surfaces": flat; rich (High, Ultra) = solid ground with grain, wet shine and puddles (world/rich.gdshaderinc);
## real (Realistic) = also textures with depth, and puddles that mirror the land. Needs the sun's shadows: with them off the
## lite shaders draw everything. Set it before add_child, or call set_surfaces later
var surfaces := "flat"
const RICH_SHADER := "res://world/terrain_rich.gdshader"
const REAL_SHADER := "res://world/terrain_real.gdshader"
const PUDDLE_SHADER := "res://world/puddle_mirror.gdshader"

func set_surfaces(kind: String) -> void:
	surfaces = kind
	if _materials.is_empty():
		return   # applied in _ready
	var m := _materials[0] as ShaderMaterial
	m.shader = load(_shader_path(0))
	if kind == "real": RealBlocks.dress(m)
	_wet_pass(false)

## in the wet, Realistic draws the near ground a second time for what its puddles mirror (not on OpenGL)
var _puddles: ShaderMaterial = null
func _wet_pass(wet: bool) -> void:
	var m := _materials[0] as ShaderMaterial
	if not wet or surfaces != "real" or lite or water_compat:
		if m.next_pass != null: m.next_pass = null
		return
	if m.next_pass != null: return
	if _puddles == null:
		_puddles = ShaderMaterial.new()
		_puddles.shader = load(PUDDLE_SHADER)
		_puddles.set_shader_parameter("atlas_smooth", m.get_shader_parameter("atlas_smooth"))
	m.next_pass = _puddles

## how wet the open ground is, 0..1 (main.gd, every frame)
func set_wet(wet: float) -> void:
	if not _materials.is_empty(): _wet_pass(wet > 0.02)

## 8c: alpha-to-coverage on the cut-out materials (leaves, plants, glass) while MSAA is on, so their edges are
## smoothed too. Set it before add_child, or call set_alpha_coverage later. Off keeps the original shaders.
var alpha_coverage := false
const A2C_SHADERS := {
	"res://world/terrain_cutout.gdshader": "res://world/terrain_cutout_a2c.gdshader",
	"res://world/terrain_cutout_lite.gdshader": "res://world/terrain_cutout_lite_a2c.gdshader",
}

func _cutout_path(path: String) -> String:
	return A2C_SHADERS.get(path, path) if alpha_coverage else path

func set_alpha_coverage(on: bool) -> void:
	if on == alpha_coverage and not _materials.is_empty():
		return
	alpha_coverage = on
	if _materials.is_empty():
		return   # applied in _ready
	for i in [1, FAR_LITE + 1]:
		var m := _materials[i] as ShaderMaterial
		var base: String = LITE_SHADERS[1] if (i == FAR_LITE + 1 or lite) else SHADERS[1]
		m.shader = load(_cutout_path(base))
		if on and m.get_shader_parameter("atlas_cover") == null:
			m.set_shader_parameter("atlas_cover", m.get_shader_parameter("atlas"))

## 9b: water quality. "classic" is the original water (the material is left exactly as it was); "reflective"
## mirrors the sky's colours (by time of day, rain and dimension) with a Fresnel falloff; "mirror" also reflects
## what's on screen (hills, trees, mobs), traced through the depth buffer, on Forward+ only: on OpenGL
## (compat) it acts as reflective. Set water_quality and water_compat before add_child, or call
## set_water_quality later.
var water_quality := "classic"
var water_compat := false
const WATER_MODES := {"classic": 0, "reflective": 1, "mirror": 2}
const WATER_SHADER := "res://world/water.gdshader"
const WATER_SSR_SHADER := "res://world/water_ssr.gdshader"
var _sky_top := Color(0.32, 0.55, 0.92)
var _sky_horizon := Color(0.68, 0.80, 0.95)

## the water shader's reflect_mode for a quality on a renderer (0 classic, 1 sky, 2 sky + screen)
static func water_mode(quality: String, compat: bool) -> int:
	var m: int = WATER_MODES.get(quality, 0)
	return mini(m, 1) if compat else m

func set_water_quality(quality: String, compat := false) -> void:
	if not WATER_MODES.has(quality):
		quality = "classic"
	water_quality = quality
	water_compat = compat
	if _materials.is_empty():
		return   # applied in _ready
	var m := _materials[2] as ShaderMaterial
	var mode := water_mode(quality, compat)
	var path := WATER_SSR_SHADER if mode == 2 else WATER_SHADER
	if m.shader.resource_path != path:
		m.shader = load(path)
	m.set_shader_parameter("reflect_mode", mode)
	set_sky_colors(_sky_top, _sky_horizon)

const MURK_FADE := 12.0     # blocks over which a Hollow's murky water turns clear again (water_common.gdshaderinc)

## water inside this circle (centre x, centre z, radius; radius 0 = none) is a Drowned Hollow's: brown-green and thick
func set_murk(zone: Vector3) -> void:
	if not _materials.is_empty():
		(_materials[2] as ShaderMaterial).set_shader_parameter("murk", zone)

## which way the rivers run (world/river_map.gd)
func set_river_map(map: Texture2D, on: bool) -> void:
	if not _materials.is_empty():
		(_materials[2] as ShaderMaterial).set_shader_parameter("river_map", map)
		(_materials[2] as ShaderMaterial).set_shader_parameter("river_on", 1.0 if on else 0.0)

## light running through a Hollow's water from the Warden's lantern: x, z, how far it has got, strength (0 = none)
func set_water_glow(g: Vector4) -> void:
	if not _materials.is_empty():
		(_materials[2] as ShaderMaterial).set_shader_parameter("pulse", g)

## a wave crossing a Hollow's water: direction x and z, how far along it the crest is, its height (0 = none)
func set_swell(w: Vector4) -> void:
	if not _materials.is_empty():
		(_materials[2] as ShaderMaterial).set_shader_parameter("swell", w)

## the sky's top and horizon colours this frame (main._update_sky, after a dimension's own sky), for the
## reflective water; kept while the water is classic, so switching later starts with the right sky
func set_sky_colors(top: Color, horizon: Color) -> void:
	_sky_top = top
	_sky_horizon = horizon
	if (water_quality == "classic" and not NaturalLight.on()) or _materials.is_empty():
		return
	var m := _materials[2] as ShaderMaterial
	m.set_shader_parameter("sky_top", top)
	m.set_shader_parameter("sky_horizon", horizon)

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
	if told.is_valid(): told.call(Vector3i(x, y, z), c.blocks[i], m, c.blocks[i])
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
				var v := float(Blocks.light_of(n.blocks[i], n.meta[i]) - absi(ex - x) - absi(ey - y) - absi(ez - z))
				if v > blk:
					blk = v
	return Vector2(sky, blk)

## the same for what you look at (things on the ground, trophies, your hand): under a branch, a bridge or a roof the light also
## comes in from the side, from the nearest column that is open to the sky, as it does for the creatures. Never darker than
## approx_light, which rules like what grows where go by
func light_for_things(p: Vector3) -> Vector2:
	var l := approx_light(p)
	if l.x < 14.0: l.x = maxf(l.x, MobLight.sky(self, floori(p.x), floori(p.y), floori(p.z)))
	return l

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
	var was := c.meta[mi]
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
	if told.is_valid(): told.call(Vector3i(x, y, z), id, m, old)
	Events.emit_event("block_changed", {"pos": Vector3i(x, y, z), "old": old, "id": id, "was": was})
	return true

## sets many cells to one plain block at once: each chunk around them is redrawn once, and nothing is announced (no
## "block_changed", so no simulation wakes up). For big set pieces like Tide. Returns how many cells were set.
func fill(cells: Array[Vector3i], id: int) -> int:
	var touched := {}
	var n := 0
	for p in cells:
		if p.y < 0 or p.y >= CH:
			continue
		var key := Vector2i(p.x >> 4, p.z >> 4)
		var c: Chunk = touched.get(key)
		if c == null:
			c = chunks.get(key)
			if c == null or c.stage != Chunk.Stage.READY:
				continue
			touched[key] = c
		if told.is_valid(): told.call(p, id, 0, c.get_block(p.x & 15, p.y, p.z & 15))
		c.set_block(p.x & 15, p.y, p.z & 15, id)
		c.meta[(p.x & 15) + (p.z & 15) * CS + p.y * Blocks.AREA] = 0
		n += 1
	for key: Vector2i in touched:
		var c: Chunk = touched[key]
		c.modified = true
		c.save_dirty = true
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var b: Chunk = chunks.get(key + Vector2i(dx, dz))
				if b != null and b.stage == Chunk.Stage.READY and not (b.dirty and b.urgent):
					b.dirty = true
					_mark_urgent(b)
	return n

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
	_wide_now = wide_for(OS.get_processor_count(), budget_ms >= 20.0) if spread else 0
	var pcx := floori(focus.x / CS)
	var pcz := floori(focus.z / CS)
	var key := Vector3i(pcx, pcz, render_distance)
	# one chunk over (walking, flying): only chunks near the edge circles can change, so the passes below visit a
	# band of offsets round the new centre instead of every loaded chunk (2,600 at render distance 24: 15-25 ms
	# a crossing in the play test's stutter). A jump (teleport, portal, new render distance) does full passes.
	var step := key.z == _want_key.z and absi(key.x - _want_key.x) <= 1 and absi(key.y - _want_key.y) <= 1
	_unload_t += 1
	if key != _want_key:
		_unload_far(pcx, pcz, step)
	elif _unload_t > 60:
		_unload_t = 0
		_unload_retry(pcx, pcz)
	if key != _want_key:
		var tc := Perf.start()
		_want_key = key
		_cull_range(pcx, pcz, step)
		_refresh_far_lite(step)
		want_offsets(render_distance + 1)
		_want_centre = Vector2i(pcx, pcz)
		Perf.add("world cross", tc)
	var ta := Perf.start()
	_apply_done(upload_budget_ms if budget_ms < 0 else budget_ms)
	Perf.add("world apply", ta)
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
		elif not also.is_empty() and maxi(absi(p.x - pcx), absi(p.y - pcz)) > render_distance + 1:
			_urgent.erase(p)   # beside a guest, out of your sight: drawn when you get there
			ch.urgent = false
		elif ch.dirty and not ch.meshing and ch.stage == Chunk.Stage.READY and _neighbours_ready(ch.cx, ch.cz):
			_start_mesh(ch)
			_urgent.erase(p)
	# then nearest missing or stale chunks
	for w in _want_offsets:
		if _jobs >= max_jobs: break
		var p: Vector2i = _want_centre + (w[1] as Vector2i)
		var c: Chunk = chunks.get(p)
		if c == null and kept.has(p):
			c = kept[p]
			kept.erase(p)
			chunks[p] = c
			_mark_neighbours_dirty(c)
		elif c == null:
			if gate.is_valid() and not gate.call(p): continue
			c = Chunk.new(p.x, p.y)
			chunks[p] = c
			_start_gen(c)
		elif c.stage == Chunk.Stage.READY and c.dirty and not c.meshing and w[0] <= render_distance * render_distance + 1 and _neighbours_ready(p.x, p.y):
			_start_mesh(c)

	_also_t = (_also_t + 1) % 6
	if _also_t != 0: return
	for at in also:
		for dz in range(-ALSO_R, ALSO_R + 1):
			for dx in range(-ALSO_R, ALSO_R + 1):
				if _jobs >= max_jobs: return
				var p := at + Vector2i(dx, dz)
				if chunks.has(p) or kept.has(p): continue
				var c := Chunk.new(p.x, p.y)
				chunks[p] = c
				_start_gen(c)

func _beside_guest(p: Vector2i) -> bool:
	for at in also:
		if maxi(absi(p.x - at.x), absi(p.y - at.y)) <= ALSO_R + 2: return true
	return false

## guests have moved on or gone: the land they leave goes too
func also_at(at: Array[Vector2i]) -> void:
	if at == also: return
	also = at
	_unload_far(_want_key.x, _want_key.y)

## the load order's offsets for a square of radius r (Chebyshev), nearest first; sorted only when r changes
func want_offsets(r: int) -> Array:
	if r != _want_offsets_r:
		_want_offsets_r = r
		_want_offsets = []
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				_want_offsets.append([dx * dx + dz * dz, Vector2i(dx, dz)])
		_want_offsets.sort_custom(func(a, b): return a[0] < b[0])
	return _want_offsets

func _neighbours_ready(cx: int, cz: int) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var n: Chunk = chunks.get(Vector2i(cx + dx, cz + dz))
			if n == null or n.stage != Chunk.Stage.READY:
				return false
	return true

func _unload_far(pcx: int, pcz: int, band := false) -> void:
	var r := render_distance + 3
	if not band:
		_unload_busy.clear()
		for p in chunks.keys():
			if abs(p.x - pcx) > r or abs(p.y - pcz) > r:
				_unload_chunk(p)
		return
	# after a one-chunk move only the squares just outside the keep square can hold chunks to drop
	for d in range(r + 1, r + 3):
		for i in range(-d, d + 1):
			for o: Vector2i in [Vector2i(i, -d), Vector2i(i, d), Vector2i(-d, i), Vector2i(d, i)]:
				var p := Vector2i(pcx, pcz) + o
				if chunks.has(p):
					_unload_chunk(p)

## chunks that were busy with a worker when they should have unloaded: tried again about once a second
func _unload_retry(pcx: int, pcz: int) -> void:
	var r := render_distance + 3
	for p: Vector2i in _unload_busy.keys():
		_unload_busy.erase(p)
		if chunks.has(p) and (abs(p.x - pcx) > r or abs(p.y - pcz) > r):
			_unload_chunk(p)

func _unload_chunk(p: Vector2i) -> void:
	if not also.is_empty() and _beside_guest(p): return
	var c: Chunk = chunks[p]
	if c.stage == Chunk.Stage.GENERATING or c.meshing:
		_unload_busy[p] = true   # a worker still has it; try again later
		return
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
	var id := WorkerThreadPool.add_task(_gen_task.bind(c), _goes_wide(c), "generate chunk")
	_mutex.lock(); _tasks[id] = true; _mutex.unlock()

## a job of this chunk's goes out now: may it have a thread of its own?
func _goes_wide(c: Chunk) -> bool:
	c.wide = _wide < _wide_now
	_wide += int(c.wide)
	return c.wide

func _gen_task(c: Chunk) -> void:
	gen.generate(c)
	if save != null and save.has_chunk(c.cx, c.cz):
		save.load_chunk(c)
	c.finish_generation()
	if frost_line > -50.0:
		var lamps: Array[Vector3i] = []
		if c.emitters.size() < 200:
			for e in c.emitters: lamps.append(Vector3i(e & 15, e >> 8, (e >> 4) & 15))
		lamps.append(swimmer - Vector3i(c.cx * 16, 0, c.cz * 16))
		Frost.apply(c, gen, frost_line, lamps)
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
	var opts := mesh_opts.duplicate()
	if care != null and care.here: opts.care = care.corners(c.cx, c.cz)
	opts.rims = not (gen is EmberGen or gen is SkyGen)      # (no snow there)
	var id := WorkerThreadPool.add_task(_mesh_task.bind(c, nine, c.mesh_seq, urgent, opts), _goes_wide(c) or urgent, "mesh chunk")
	_mutex.lock(); _tasks[id] = true; _mutex.unlock()

func _mesh_task(c: Chunk, nine: Array, seq: int, urgent: bool, opts: Dictionary) -> void:
	var mesher := ChunkMesher.new(nine, opts)
	var arrays := mesher.build()
	_mutex.lock()
	if urgent:
		_done.push_front(["mesh", c, arrays, seq, mesher.glow])
	else:
		_done.append(["mesh", c, arrays, seq, mesher.glow])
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
		if job[0] == "region":
			_finish_region(job[1], job[2])
			if float(Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
				break
			continue
		var c: Chunk = job[1]
		_wide -= int(c.wide)
		c.wide = false
		if job[0] == "gen":
			c.stage = Chunk.Stage.READY
			_mark_neighbours_dirty(c)
			if landed.is_valid() and chunks.get(Vector2i(c.cx, c.cz)) == c: landed.call(c)
		else:
			c.meshing = false
			if chunks.get(Vector2i(c.cx, c.cz)) == c and job[3] >= c.shown_seq:
				c.shown_seq = job[3]
				if job[4] != c.glow:
					c.glow = job[4]
					c.glow_seq += 1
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
func _refresh_far_lite(band := false) -> void:
	if _materials.size() <= FAR_LITE + 1:
		return
	var near_edge := band and lite_beyond >= 0 and not lite
	if band and not near_edge:
		_restate_batches(true)   # nothing is far-lite (or everything is): only the batching can change
		return
	for p in (_chunks_at(band_offsets([lite_beyond])) if near_edge else chunks.keys()):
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
	_restate_batches(band)

func _show_mesh(c: Chunk, arrays: Array) -> void:
	var p := Vector2i(c.cx, c.cz)
	if batch_far:
		var ring := _batch_ring()
		if _region_of.has(p) or _keeps_arrays(p, ring):
			_arrays[p] = arrays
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
		mi.visible = in_view(c.cx, c.cz)
		shown_version += 1
	if _region_of.has(p):
		# its region draws it (from the arrays above once rebuilt); a mesh of its own would only be hidden
		(c.node as MeshInstance3D).mesh = null
		return
	_set_node_mesh(c, arrays)

func _set_node_mesh(c: Chunk, arrays: Array) -> void:
	var mesh := ArrayMesh.new()
	var far := far_lite(c.cx, c.cz)
	for li in arrays.size():
		if arrays[li] != null:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays[li])
			mesh.surface_set_material(mesh.get_surface_count() - 1, _material_for(li, far))
	(c.node as MeshInstance3D).mesh = mesh
	c.node.set_meta("far_lite", far)

## true when chunk c's terrain is on screen: its own mesh, or the region mesh that holds it (far terrain's mask)
func chunk_drawn(c: Chunk) -> bool:
	if c.node == null:
		return false
	return c.node.visible or _region_of.has(Vector2i(c.cx, c.cz))

## a chunk is drawn only inside the render distance (the circle that gets meshed). Chunks stay loaded a little
## beyond it so turning back is instant, but drawing them too cost up to 3× the draw calls after moving about
## (and they showed through the far terrain).
## the chunk offsets within 2 chunks of any of these radii (circles round the player): after a one-chunk move
## no chunk farther from every circle can have crossed one (a move changes a distance by at most 1.42)
func band_offsets(radii: Array) -> Array:
	var key := str(radii)
	if _bands.has(key):
		return _bands[key]
	var out: Array[Vector2i] = []
	var rmax := 0
	for r in radii:
		rmax = maxi(rmax, int(r))
	rmax += 2
	for dz in range(-rmax, rmax + 1):
		for dx in range(-rmax, rmax + 1):
			var d := sqrt(float(dx * dx + dz * dz))
			for r in radii:
				if absf(d - float(r)) <= 2.0:
					out.append(Vector2i(dx, dz))
					break
	_bands[key] = out
	return out

## the chunks round the player at these offsets (only those loaded)
func _chunks_at(offsets: Array) -> Array:
	var out := []
	var o0 := Vector2i(_want_key.x, _want_key.y)
	for o: Vector2i in offsets:
		var p := o0 + o
		if chunks.has(p):
			out.append(p)
	return out

func in_view(cx: int, cz: int) -> bool:
	var dx := cx - _want_key.x
	var dz := cz - _want_key.y
	return dx * dx + dz * dz <= render_distance * render_distance + 1

func _cull_range(pcx: int, pcz: int, band := false) -> void:
	var r2 := render_distance * render_distance + 1
	for p in (_chunks_at(band_offsets([render_distance])) if band else chunks.keys()):
		var c: Chunk = chunks[p]
		if c.node != null:
			var v: bool = (p.x - pcx) * (p.x - pcx) + (p.y - pcz) * (p.y - pcz) <= r2 and not _region_of.has(p)
			if c.node.visible != v:
				c.node.visible = v
				shown_version += 1

## chunks with a visible mesh within r chunks of p (for loading progress). In a square, unless `in_view`: then only
## those inside the view circle, the only ones ever meshed (a square nearly as wide as the view never fills)
func meshed_around(p: Vector3, r: int, in_view := false) -> Vector2i:
	var pcx := floori(p.x / CS)
	var pcz := floori(p.z / CS)
	var done := 0
	var total := 0
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if in_view and dx * dx + dz * dz > render_distance * render_distance + 1:
				continue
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
func _restate_batches(band := false) -> void:
	if not batch_far:
		if not _regions.is_empty() or not _region_of.is_empty():
			_clear_regions()
		return
	var ring := _batch_ring()
	if band and ring < 0:
		return   # nothing is batched, and a one-chunk move can't change that
	# a chunk's state turns on its distance against ring (keeps arrays), ring + 1 (batched) and the render distance
	var todo: Array = _chunks_at(band_offsets([ring, ring + 1, render_distance])) if band and ring >= 0 else chunks.keys()
	for p in todo:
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
			parts.append([Vector3(dx * CS, 0, dz * CS), _arrays[p]])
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
		c.node.visible = false
		(c.node as MeshInstance3D).mesh = null    # the region draws it; its arrays stay for the next rebuild
	shown_version += 1

## a chunk left its region: back on its own mesh, rebuilt from the kept arrays (or meshed again without them)
func _release_chunk(p: Vector2i) -> void:
	var c: Chunk = chunks.get(p)
	if c == null or c.node == null:
		_arrays.erase(p)
		return
	if _arrays.has(p):
		_set_node_mesh(c, _arrays[p])
	else:
		c.dirty = true
	c.node.visible = in_view(p.x, p.y)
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
	_clear_regions()
	shown_version += 1
	kept.clear()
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
	_wide = 0
	_region_jobs.clear()

func _exit_tree() -> void:
	shutdown()
