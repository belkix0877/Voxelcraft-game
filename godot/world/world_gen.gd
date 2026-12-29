class_name WorldGen
extends RefCounted
## Overworld terrain generator (FastNoiseLite).
##
## Shape: domain-warped continents (deep ocean -> shelf -> coast -> lowland -> upland), erosion that
## smooths or roughens the hills, ridged mountain ranges with snowy peaks up to ~y 110, and winding
## rivers whose valleys are flattened and whose beds are cut below sea level.
## Climate: temperature + humidity (+ height) pick the biome and a smooth per-column grass tint.
## Underground: spaghetti tunnels (two 3D noises both near zero), deep caverns with lava at the
## bottom, ore / gravel / dirt / clay veins. Surface: oak, big oak, birch, spruce, tall spruce,
## bushes, fallen logs, boulders, cacti, tall grass, flowers and dead bushes.
##
## Thread safety: generate() is called concurrently from worker threads. After _init nothing on this
## object is written; generate() only reads the FastNoiseLite instances (const, thread-safe) and the
## packed tables copied in _init, and builds everything else in locals (RandomNumberGenerator
## instances included). No autoload is touched outside _init.

const BIOME_OCEAN := 0
const BIOME_BEACH := 1
const BIOME_PLAINS := 2
const BIOME_FOREST := 3
const BIOME_DESERT := 4
const BIOME_SNOWY := 5
const BIOME_MOUNTAINS := 6
const BIOME_BIRCH := 7
const BIOME_TAIGA := 8
const BIOME_RIVER := 9
const BIOME_NAMES: Array[String] = ["Ocean", "Beach", "Plains", "Forest", "Desert", "Snowy Tundra",
	"Mountains", "Birch Forest", "Taiga", "River", "Emberdeep", "Skyreach"]   # 10, 11: Dims.BIOME_EMBER/SKY

const CS := 16
const CH := 128
const AREA := 256
const SEA := 46

# block ids (all exist in Blocks; copied as local consts so hot loops avoid the class lookup)
const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const COBBLE := 4
const SAND := 5
const WATER := 6
const LOG := 7
const LEAVES := 8
const BEDROCK := 10
const SNOW_GRASS := 15
const CACTUS := 16
const GRAVEL := 17
const SANDSTONE := 21
const BIRCH_LOG := 24
const BIRCH_LEAVES := 25
const PINE_LOG := 27
const PINE_LEAVES := 28
const TALL_GRASS := 30
const RED_FLOWER := 31
const YELLOW_FLOWER := 32
const BLUE_FLOWER := 33
const DEAD_BUSH := 34
const CLAY := 42
const LAVA := 51
const ICE := 52
const MOSSY_COBBLE := 53

# indices into the column record returned by _column()
const C_H := 0       # terrain height (float, before rounding)
const C_CONT := 1    # continentalness
const C_MTN := 2     # mountain factor 0..1
const C_RIVER := 3   # river bed strength 0..1
const C_T := 4       # temperature (height-adjusted)
const C_M := 5       # humidity
const C_VAR := 6     # biome variant noise (birch forests inside forests)
const C_ERO := 7     # erosion 0 rugged .. 1 smooth
const C_LEN := 8

# trees: kinds
const T_OAK := 0
const T_BIG_OAK := 1
const T_BIRCH := 2
const T_SPRUCE := 3
const T_TALL_SPRUCE := 4
const T_BUSH := 5
const T_PINE_BUSH := 6
const T_FALLEN := 7
const T_BOULDER := 8

const CAVE_GRID := 4
const CAVE_GX := 5            # grid points across a chunk (0,4,8,12,16)
const CAVE_GY := 33           # grid points up the chunk (0..128)
const LAVA_LEVEL := 8         # cave air at or below this becomes lava

# per biome, 6 values each: trees per grid cell, bushes per cell, fallen logs, boulders, tall grass, flowers.
# A packed member, not a const Array: generation runs on several worker threads at once, and indexing a
# const (read-only) Array in Godot 4.3 goes through one scratch slot shared by every reader, which freed
# memory still in use and crashed 1.0.1.
const FLORA_N := 6
var _flora := PackedFloat32Array([
	0.0, 0.0, 0.0, 0.0, 0.0, 0.0,          # ocean
	0.0, 0.0, 0.0, 0.0, 0.0, 0.0,          # beach
	0.05, 0.07, 0.004, 0.006, 0.30, 0.035,  # plains
	0.72, 0.14, 0.03, 0.01, 0.14, 0.012,    # forest
	0.0, 0.0, 0.0, 0.0, 0.0, 0.0,          # desert (cacti + dead bushes in the plant pass)
	0.10, 0.03, 0.004, 0.012, 0.02, 0.0,    # snowy tundra
	0.14, 0.05, 0.004, 0.05, 0.06, 0.006,   # mountains
	0.66, 0.08, 0.025, 0.006, 0.16, 0.02,   # birch forest
	0.62, 0.08, 0.035, 0.03, 0.07, 0.003,   # taiga
	0.0, 0.0, 0.0, 0.0, 0.02, 0.0,         # river
])

var world_seed := 0
var _s := 0                   # 32-bit folded seed for hashing
var _ox := 0.0                # seed-dependent offset of the 2D noise plane (simplex is 0 at the origin)
var _oz := 0.0
var _tree_grid := 4
var _tree_margin := 7

# ore veins (copied from Data in _init): block id, veins per chunk, y range, size range
var _ore_id := PackedInt32Array()
var _ore_per := PackedFloat32Array()
var _ore_y0 := PackedInt32Array()
var _ore_y1 := PackedInt32Array()
var _ore_s0 := PackedInt32Array()
var _ore_s1 := PackedInt32Array()

# continentalness -> base height (piecewise linear)
var _curve_x := PackedFloat32Array([-1.0, -0.55, -0.3, -0.12, -0.03, 0.04, 0.16, 0.38, 0.7, 1.0])
var _curve_y := PackedFloat32Array([SEA - 30, SEA - 24, SEA - 14, SEA - 5, SEA - 1.5, SEA + 1.5, SEA + 4.0, SEA + 9.0, SEA + 15.0, SEA + 19.0])

var _n_warp_x: FastNoiseLite
var _n_warp_z: FastNoiseLite
var _n_cont: FastNoiseLite
var _n_ero: FastNoiseLite
var _n_mtn: FastNoiseLite
var _n_ridge: FastNoiseLite
var _n_detail: FastNoiseLite
var _n_river: FastNoiseLite
var _n_temp: FastNoiseLite
var _n_humid: FastNoiseLite
var _n_cwarp_x: FastNoiseLite
var _n_cwarp_z: FastNoiseLite
var _n_var: FastNoiseLite
var _n_patch: FastNoiseLite
var _n_soil: FastNoiseLite
var _n_flora: FastNoiseLite
var _n_cave_a: FastNoiseLite
var _n_cave_b: FastNoiseLite
var _n_cavern: FastNoiseLite
var _n_entrance: FastNoiseLite
## villages and scattered structures (built into each chunk after the trees)
var structures: Structures
## the world's generation: 1 for worlds made before 1.0.10 (generated exactly as they always were), 2 adds the
## Barrows (world/barrows.gd), 3 the Drowned Hollows (world/hollows.gd). Set right after construction, before any
## chunk is generated (world info "gen").
var gen_version := 1


func _init(p_seed: int) -> void:
	world_seed = p_seed
	_s = (p_seed ^ (p_seed >> 32)) & 0x7FFFFFFF
	_ox = float(_hash(1, 2, 3, 99) % 20000) - 10000.0
	_oz = float(_hash(3, 2, 1, 98) % 20000) - 10000.0
	_n_warp_x = _noise(1, 1.0 / 380.0, 3)
	_n_warp_z = _noise(2, 1.0 / 380.0, 3)
	_n_cont = _noise(3, 1.0 / 1300.0, 5)
	_n_ero = _noise(4, 1.0 / 620.0, 3)
	_n_mtn = _noise(5, 1.0 / 900.0, 3)
	_n_ridge = _noise(6, 1.0 / 300.0, 4)
	_n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_ridge.fractal_gain = 0.45
	_n_detail = _noise(7, 1.0 / 95.0, 4)
	_n_river = _noise(8, 1.0 / 620.0, 3)
	_n_river.fractal_gain = 0.4
	_n_temp = _noise(9, 1.0 / 800.0, 3)
	_n_humid = _noise(10, 1.0 / 620.0, 3)
	_n_cwarp_x = _noise(11, 1.0 / 240.0, 2)
	_n_cwarp_z = _noise(12, 1.0 / 240.0, 2)
	_n_var = _noise(13, 1.0 / 420.0, 2)
	_n_patch = _noise(14, 1.0 / 14.0, 2)
	_n_soil = _noise(15, 1.0 / 30.0, 1)
	_n_flora = _noise(16, 1.0 / 70.0, 2)
	_n_cave_a = _noise(17, 1.0 / 56.0, 1)
	_n_cave_b = _noise(18, 1.0 / 56.0, 1)
	_n_cavern = _noise(19, 1.0 / 72.0, 2)
	_n_entrance = _noise(20, 1.0 / 60.0, 1)
	_load_tables()
	structures = Structures.new(self)


func _noise(k: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = (_s * 31 + k * 7919 + 104729) & 0x7FFFFFFF
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	if octaves > 1:
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = octaves
		n.fractal_lacunarity = 2.0
		n.fractal_gain = 0.5
	else:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	return n


## copies the knobs from Data (main thread only); falls back to built-in values if Data is not loaded
func _load_tables() -> void:
	var veins: Array = [["COAL_ORE", 13, 6, 56, 6, 14], ["IRON_ORE", 9, 3, 42, 4, 9], ["GOLD_ORE", 2.4, 3, 26, 3, 7],
		["DIAMOND_ORE", 1.1, 2, 15, 2, 5], ["GRAVEL", 2.5, 6, 50, 12, 24], ["DIRT", 2.5, 20, 56, 12, 24], ["CLAY", 0.6, 10, 30, 8, 14]]
	var ids: Dictionary = {"COAL_ORE": 11, "IRON_ORE": 12, "GOLD_ORE": 13, "DIAMOND_ORE": 14, "GRAVEL": 17, "DIRT": 2, "CLAY": 42}
	var data: Node = Engine.get_main_loop().root.get_node_or_null("Data") if Engine.get_main_loop() is SceneTree else null
	if data != null:
		var tables: Dictionary = data.get("tables")
		var bids: Dictionary = data.get("block_ids")
		if not bids.is_empty():
			ids = bids
		if tables.has("worldgen"):
			var wg: Dictionary = tables["worldgen"]
			if wg.has("oreVeins"):
				veins = wg["oreVeins"]
			_tree_grid = int(wg.get("treeGrid", 4))
			_tree_margin = int(wg.get("treeMargin", 7))
	for v in veins:
		var row: Array = v
		var nm: String = row[0]
		if not ids.has(nm):
			continue
		_ore_id.append(int(ids[nm]))
		# the table was tuned for a 64-high world: twice the height, twice the y range and count
		_ore_per.append(float(row[1]) * 2.0)
		_ore_y0.append(int(row[2]) * 2)
		_ore_y1.append(int(row[3]) * 2)
		_ore_s0.append(int(row[4]))
		_ore_s1.append(int(row[5]))


# ───────────────────────── hashing ─────────────────────────

func _hash(x: int, y: int, z: int, salt: int) -> int:
	var h := (x * 374761393 + y * 668265263 + z * 1274126177 + (_s + salt) * 1442695041) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1103515245) & 0xFFFFFFFF
	return (h ^ (h >> 16)) & 0xFFFFFFFF


## uniform float in [0, 1) from integer coordinates
func _hf(x: int, y: int, z: int, salt: int) -> float:
	return float(_hash(x, y, z, salt)) / 4294967296.0


# ───────────────────────── columns ─────────────────────────

func _curve(c: float) -> float:
	if c <= _curve_x[0]:
		return _curve_y[0]
	for i in range(1, _curve_x.size()):
		if c <= _curve_x[i]:
			var x0 := _curve_x[i - 1]
			var y0 := _curve_y[i - 1]
			return y0 + (_curve_y[i] - y0) * (c - x0) / (_curve_x[i] - x0)
	return _curve_y[_curve_y.size() - 1]


## everything about one world column that does not depend on its neighbours
func _column(wx: float, wz: float) -> PackedFloat32Array:
	var x := wx + _ox
	var z := wz + _oz
	var qx := x + _n_warp_x.get_noise_2d(x, z) * 90.0
	var qz := z + _n_warp_z.get_noise_2d(x, z) * 90.0
	var cont := _n_cont.get_noise_2d(qx, qz) * 2.0 + 0.2
	var ero := smoothstep(-0.3, 0.3, _n_ero.get_noise_2d(qx, qz) * 1.8)
	var land := smoothstep(-0.04, 0.2, cont)
	var h := _curve(cont)
	var det := _n_detail.get_noise_2d(x, z)
	h += det * lerpf(20.0, 5.0, ero) * (0.15 + 0.85 * land)
	# mountain ranges: inland, where the mountain noise is high and erosion low
	var mz := _n_mtn.get_noise_2d(qx, qz) * 2.0 + cont * 0.35 - 0.22
	var mtn := smoothstep(0.0, 0.5, mz) * smoothstep(0.02, 0.3, cont) * (1.0 - 0.55 * ero)
	if mtn > 0.0:
		var r := clampf(_n_ridge.get_noise_2d(qx, qz) * 0.62 + 0.5, 0.0, 1.0)
		h += mtn * (6.0 + 66.0 * r * r * (0.6 + 0.4 * mtn))
	# rivers: flatten a valley, then cut the bed below sea level
	var river := 0.0
	if cont > -0.06:
		var fade := smoothstep(-0.06, 0.06, cont) * (1.0 - smoothstep(0.55, 0.95, mtn))
		if fade > 0.0:
			var rv := absf(_n_river.get_noise_2d(qx + 1700.0, qz - 900.0))
			var wide := 0.75 + 0.5 * smoothstep(-0.4, 0.4, _n_var.get_noise_2d(z * 1.7, x * 1.7))
			var valley := smoothstep(0.075 * wide, 0.02 * wide, rv) * fade
			if valley > 0.0:
				h = lerpf(h, minf(h, SEA + 2.0 + 6.0 * smoothstep(0.03, 0.075, rv)), valley)
				var bed := smoothstep(0.02 * wide, 0.007 * wide, rv) * fade
				h = lerpf(h, SEA - 4.0, bed)
				river = bed
	if h > 90.0:
		h = 90.0 + (h - 90.0) * 0.62
	# climate, sampled through its own warp so borders wander
	var tx := x + _n_cwarp_x.get_noise_2d(x, z) * 110.0 + det * 40.0
	var tz := z + _n_cwarp_z.get_noise_2d(x, z) * 110.0 - det * 40.0
	var t := _n_temp.get_noise_2d(tx, tz) * 2.0
	if gen_version >= 4: t += Seasons.lat_warmth(Seasons.latitude(wz, gen_version))
	t -= maxf(0.0, h - SEA - 24.0) * 0.011
	var m := _n_humid.get_noise_2d(tx, tz) * 2.0
	var vr := _n_var.get_noise_2d(tx, tz) * 2.0
	var out := PackedFloat32Array()
	out.resize(C_LEN)
	out[C_H] = h
	out[C_CONT] = cont
	out[C_MTN] = mtn
	out[C_RIVER] = river
	out[C_T] = t
	out[C_M] = m
	out[C_VAR] = vr
	out[C_ERO] = ero
	return out


## how warm a column is of itself, at sea level: _column()'s C_T without its height (test_seasons.gd keeps the two in step)
func warmth_at(wx: float, wz: float) -> float:
	var x := wx + _ox
	var z := wz + _oz
	var det := _n_detail.get_noise_2d(x, z)
	var t := _n_temp.get_noise_2d(x + _n_cwarp_x.get_noise_2d(x, z) * 110.0 + det * 40.0, z + _n_cwarp_z.get_noise_2d(x, z) * 110.0 - det * 40.0) * 2.0
	return t + Seasons.lat_warmth(Seasons.latitude(wz, gen_version)) if gen_version >= 4 else t


## _height_of(_column(wx, wz)) without the climate noises and without allocating: the same steps as
## _column up to the height (keep the two in step; test_height_at_matches checks it). The height goes
## through a 32-bit float first, as it does when _column stores it.
func _height_at(wx: float, wz: float) -> int:
	var x := wx + _ox
	var z := wz + _oz
	var qx := x + _n_warp_x.get_noise_2d(x, z) * 90.0
	var qz := z + _n_warp_z.get_noise_2d(x, z) * 90.0
	var cont := _n_cont.get_noise_2d(qx, qz) * 2.0 + 0.2
	var ero := smoothstep(-0.3, 0.3, _n_ero.get_noise_2d(qx, qz) * 1.8)
	var land := smoothstep(-0.04, 0.2, cont)
	var h := _curve(cont)
	var det := _n_detail.get_noise_2d(x, z)
	h += det * lerpf(20.0, 5.0, ero) * (0.15 + 0.85 * land)
	var mz := _n_mtn.get_noise_2d(qx, qz) * 2.0 + cont * 0.35 - 0.22
	var mtn := smoothstep(0.0, 0.5, mz) * smoothstep(0.02, 0.3, cont) * (1.0 - 0.55 * ero)
	if mtn > 0.0:
		var r := clampf(_n_ridge.get_noise_2d(qx, qz) * 0.62 + 0.5, 0.0, 1.0)
		h += mtn * (6.0 + 66.0 * r * r * (0.6 + 0.4 * mtn))
	if cont > -0.06:
		var fade := smoothstep(-0.06, 0.06, cont) * (1.0 - smoothstep(0.55, 0.95, mtn))
		if fade > 0.0:
			var rv := absf(_n_river.get_noise_2d(qx + 1700.0, qz - 900.0))
			var wide := 0.75 + 0.5 * smoothstep(-0.4, 0.4, _n_var.get_noise_2d(z * 1.7, x * 1.7))
			var valley := smoothstep(0.075 * wide, 0.02 * wide, rv) * fade
			if valley > 0.0:
				h = lerpf(h, minf(h, SEA + 2.0 + 6.0 * smoothstep(0.03, 0.075, rv)), valley)
				var bed := smoothstep(0.02 * wide, 0.007 * wide, rv) * fade
				h = lerpf(h, SEA - 4.0, bed)
	if h > 90.0:
		h = 90.0 + (h - 90.0) * 0.62
	var h32 := Vector2(h, 0.0).x   # Vector2 holds 32-bit floats, like PackedFloat32Array
	return clampi(int(floorf(h32 + 0.5)), 6, CH - 10)


## Which way a river runs here, and how strongly: a vector over the ground (x, z), as long as it is strong, 0 .. 1; ZERO
## anywhere but in a river's bed. A river lies where the river noise is near nought, so it runs along that line: across the
## noise's slope, the same way all along. Nothing of it is stored. It dies away at the banks and where a bed ends (in the
## hills, in the sea), stands slack where two meet, and one that would come in from the sea begins as a still inlet
func river_way(wx: float, wz: float) -> Vector2:
	if absf(_river_noise(wx, wz)) > 0.025: return Vector2.ZERO      # (no bed is wider)
	var col := _column(wx, wz)
	var strong := smoothstep(0.35, 0.9, col[C_RIVER])
	if strong <= 0.0: return Vector2.ZERO
	var slope := Vector2(_river_noise(wx + 1.5, wz) - _river_noise(wx - 1.5, wz), _river_noise(wx, wz + 1.5) - _river_noise(wx, wz - 1.5)) / 3.0
	strong *= smoothstep(0.0, 0.0012, slope.length())
	var way := Vector2(-slope.y, slope.x).normalized()
	var shore := smoothstep(0.06, 0.24, col[C_CONT])
	if shore < 1.0:
		var inland := Vector2(_shore_noise(wx + 24.0, wz) - _shore_noise(wx - 24.0, wz), _shore_noise(wx, wz + 24.0) - _shore_noise(wx, wz - 24.0)).normalized()
		strong *= lerpf(1.0, shore, smoothstep(-0.2, 0.3, way.dot(inland)))
	return way * strong

func _river_noise(wx: float, wz: float) -> float:
	var x := wx + _ox
	var z := wz + _oz
	return _n_river.get_noise_2d(x + _n_warp_x.get_noise_2d(x, z) * 90.0 + 1700.0, z + _n_warp_z.get_noise_2d(x, z) * 90.0 - 900.0)

func _shore_noise(wx: float, wz: float) -> float:
	var x := wx + _ox
	var z := wz + _oz
	return _n_cont.get_noise_2d(x + _n_warp_x.get_noise_2d(x, z) * 90.0, z + _n_warp_z.get_noise_2d(x, z) * 90.0)

func _height_of(col: PackedFloat32Array) -> int:
	return clampi(int(floorf(col[C_H] + 0.5)), 6, CH - 10)


func _biome_of(col: PackedFloat32Array, h: int) -> int:
	var t := col[C_T]
	if col[C_RIVER] > 0.3 and h < SEA:
		return BIOME_RIVER
	if h < SEA:
		return BIOME_OCEAN
	if (col[C_MTN] > 0.3 and h > SEA + 24) or h > SEA + 48:
		return BIOME_MOUNTAINS
	if t < -0.58:
		return BIOME_SNOWY
	if h <= SEA + 1 and col[C_CONT] < 0.05 and col[C_RIVER] < 0.05 and t > -0.35:
		return BIOME_BEACH
	if t < -0.22:
		return BIOME_TAIGA
	var m := col[C_M]
	if t > 0.3 and m < 0.05:
		return BIOME_DESERT
	if m > 0.15:
		# (birches keep to the cooler lands)
		return BIOME_BIRCH if col[C_VAR] > 0.25 and (gen_version < 4 or t < 0.45) else BIOME_FOREST
	return BIOME_PLAINS


func surface_height(wx: int, wz: int) -> int:
	return _height_at(float(wx), float(wz))


## height, biome and mountain factor of a world column: Vector3(h, biome, mtn) (structures site themselves with it)
func column_info(wx: int, wz: int) -> Vector3:
	var col := _column(float(wx), float(wz))
	var h := _height_of(col)
	return Vector3(h, _biome_of(col, h), col[C_MTN])


## the nearest village to (x, z) within max_dist blocks, or {} (see Structures: x, z, h, style, pieces, id)
func nearest_village(x: float, z: float, max_dist := 3000.0) -> Dictionary:
	return structures.nearest_village(x, z, max_dist)


## biome at a world column (for tools, mob spawning, the F3 screen...)
func biome_at(wx: int, wz: int) -> int:
	var col := _column(float(wx), float(wz))
	return _biome_of(col, _height_of(col))


## colder than this of itself, and the snow never melts: hardly anywhere where worlds begin (the seasons bring the snow there, and
## take it away again), some of the land from a kilometre north on, and most of what is beyond the polar circle
static func white_below(latitude: float) -> float:
	return lerpf(-1.3, -0.54, smoothstep(45.0, 62.0, absf(latitude)))

## ground this cold is white, and its water ice, all year long. (Before 1.3 there were no seasons: cold was cold)
func _never_thaws(cold: float, z: int) -> bool:
	return cold < -0.54 and (gen_version < 4 or cold < white_below(Seasons.latitude(z, gen_version)))


## Surface layers for a column: packed as top | fill << 8 | fill_depth << 16 | under_depth << 20
## (under = sandstone below the fill in sandy biomes). Depends only on world data, so trees rooted
## outside the chunk can ask for it too.
func _surface(biome: int, h: int, slope: int, x: int, z: int, col: PackedFloat32Array) -> int:
	var top := GRASS
	var fill := DIRT
	var depth := 3 + int((_n_soil.get_noise_2d(x, z) + 1.0) * 1.2)
	var under := 0
	var patch := _n_patch.get_noise_2d(x, z)
	var rocky := slope >= 4 or (slope >= 3 and h > SEA + 16)
	match biome:
		BIOME_OCEAN:
			if h >= SEA - 7:
				top = SAND
				fill = SAND
				under = 2 if h >= SEA - 3 else 0
			else:
				top = GRAVEL if patch > -0.15 else SAND
				fill = top
			if patch > 0.5 and h >= SEA - 12:
				top = CLAY
				fill = CLAY
			return top | (fill << 8) | (3 << 16) | (under << 20)
		BIOME_RIVER:
			top = SAND
			if patch > 0.28:
				top = GRAVEL
			elif patch < -0.45:
				top = CLAY
			return top | (top << 8) | (3 << 16)
		BIOME_BEACH:
			if slope <= 2:
				return SAND | (SAND << 8) | (4 << 16) | (2 << 20)
			top = GRAVEL if _hf(x, 2, z, 6) < 0.5 else STONE
			return top | (STONE << 8) | (1 << 16)
		BIOME_DESERT:
			if slope >= 3:
				return SANDSTONE | (SANDSTONE << 8) | (2 << 16)
			return SAND | (SAND << 8) | (4 << 16) | (4 << 20)
		BIOME_SNOWY:
			top = SNOW_GRASS if gen_version < 4 else GRASS
		BIOME_MOUNTAINS:
			if slope >= 2 or (h > SEA + 34 and patch > 0.2):
				top = GRAVEL if patch < -0.45 else STONE
				fill = STONE
	# above the snow line the ground is white wherever snow can lie
	var snow_line := 97 + int(patch * 4.0) - int(clampf(-col[C_T], 0.0, 1.0) * 6.0)
	if h >= snow_line and slope <= (6 if h >= snow_line + 4 else 3):
		return SNOW_GRASS | ((STONE if rocky else fill) << 8) | ((1 if rocky else depth) << 16)
	if rocky:
		top = GRAVEL if _hf(x, 3, z, 7) < 0.14 else STONE
		return top | (STONE << 8) | (1 << 16)
	if top == GRASS:
		if _never_thaws(col[C_T] + patch * 0.1, z):
			top = SNOW_GRASS       # a ragged snow edge instead of a hard biome border
		elif h <= SEA and col[C_RIVER] > 0.02:
			top = SAND             # sandy river banks at the waterline
	return top | (fill << 8) | (depth << 16) | (under << 20)


# ───────────────────────── chunk generation ─────────────────────────

## 7h measuring (tests/measure_worldgen.gd): when true, generate() adds the microseconds of each phase to
## prof_us. Single-threaded use only (the game never sets it).
var prof := false
var prof_us := {}

func _lap(phase: String, t: int) -> int:
	var now := Time.get_ticks_usec()
	prof_us[phase] = int(prof_us.get(phase, 0)) + now - t
	return now

func generate(chunk: Chunk) -> void:
	var t := Time.get_ticks_usec() if prof else 0
	var x0 := chunk.cx * CS
	var z0 := chunk.cz * CS
	var b := PackedByteArray()
	b.resize(CS * CS * CH)
	var meta := PackedByteArray()
	meta.resize(CS * CS * CH)
	var biomes := PackedByteArray()
	biomes.resize(AREA)
	var tints := PackedByteArray()
	tints.resize(AREA * 3)

	# columns with a one-block margin (for slopes and cave limits near water)
	var W := CS + 2
	var hs := PackedInt32Array()
	hs.resize(W * W)
	var cols: Array[PackedFloat32Array] = []
	cols.resize(AREA)
	for lz in range(-1, CS + 1):
		for lx in range(-1, CS + 1):
			if lx >= 0 and lx < CS and lz >= 0 and lz < CS:
				var col := _column(float(x0 + lx), float(z0 + lz))
				hs[(lx + 1) + (lz + 1) * W] = _height_of(col)
				cols[lx + lz * CS] = col
			else:   # the margin ring only needs heights
				hs[(lx + 1) + (lz + 1) * W] = _height_at(float(x0 + lx), float(z0 + lz))
	if prof: t = _lap("columns (noise)", t)

	var heights := PackedInt32Array()
	heights.resize(AREA)
	var slopes := PackedInt32Array()
	slopes.resize(AREA)
	var ylim := PackedInt32Array()      # highest y caves may carve in each column
	ylim.resize(AREA)
	var max_ylim := 0

	# ── terrain columns ──
	for lz in CS:
		for lx in CS:
			var ci := lx + lz * CS
			var gi := (lx + 1) + (lz + 1) * W
			var h := hs[gi]
			var hn := hs[gi - W]
			var hsouth := hs[gi + W]
			var hw := hs[gi - 1]
			var he := hs[gi + 1]
			var slope := maxi(maxi(absi(h - hn), absi(h - hsouth)), maxi(absi(h - hw), absi(h - he)))
			heights[ci] = h
			slopes[ci] = slope
			var col := cols[ci]
			var x := x0 + lx
			var z := z0 + lz
			var biome := _biome_of(col, h)
			biomes[ci] = biome
			var sf := _surface(biome, h, slope, x, z, col)
			var top := sf & 0xFF
			var fill := (sf >> 8) & 0xFF
			var depth := (sf >> 16) & 0xF
			var under := (sf >> 20) & 0xF
			# bedrock floor: solid at 0, thinning out to y 3
			b[ci] = BEDROCK
			for y in range(1, 4):
				b[ci + y * AREA] = BEDROCK if _hf(x, y, z, 1) < 1.0 - 0.25 * y else STONE
			var fill_y := h - depth + 1
			var under_y := fill_y - under
			var i := ci + 4 * AREA
			for y in range(4, under_y):
				b[i] = STONE
				i += AREA
			for y in range(maxi(4, under_y), fill_y):
				b[ci + y * AREA] = SANDSTONE
			for y in range(maxi(4, fill_y), h):
				b[ci + y * AREA] = fill
			b[ci + h * AREA] = top
			# water up to sea level, frozen in the cold
			if h < SEA:
				for y in range(h + 1, SEA + 1):
					b[ci + y * AREA] = WATER
				if _never_thaws(col[C_T] + _n_patch.get_noise_2d(float(x), float(z)) * 0.1, z):
					b[ci + SEA * AREA] = ICE
			# cave limit: keep a roof, never open under or right beside water
			var nmin := mini(mini(mini(hn, hsouth), mini(hw, he)), mini(mini(hs[gi - W - 1], hs[gi - W + 1]), mini(hs[gi + W - 1], hs[gi + W + 1])))
			var lim := h - 5
			if slope >= 2 and biome != BIOME_DESERT and biome != BIOME_BEACH and _n_entrance.get_noise_2d(float(x), float(z)) > 0.5:
				lim = h + 1       # cave entrances in hillsides: tunnels may break the surface here
			if mini(nmin, h) <= SEA + 1:
				lim = mini(lim, mini(nmin, h) - 4)
			ylim[ci] = lim
			max_ylim = maxi(max_ylim, lim)
			# grass tint
			_tint(tints, ci, col, biome, h)

	if prof: t = _lap("terrain fill", t)
	_carve_caves(b, x0, z0, ylim, max_ylim)
	if prof: t = _lap("caves", t)
	_ore_veins(b, chunk.cx, chunk.cz)
	if prof: t = _lap("ores", t)
	_decorate(b, meta, x0, z0, heights, slopes, biomes, cols)
	if prof: t = _lap("decorate (trees, plants)", t)
	structures.build(chunk.cx, chunk.cz, b, meta)
	if prof: t = _lap("structures", t)

	chunk.blocks = b
	chunk.meta = meta
	chunk.biome = biomes
	chunk.tints = tints


# ───────────────────────── tints ─────────────────────────

func _tint(tints: PackedByteArray, ci: int, col: PackedFloat32Array, biome: int, h: int) -> void:
	var c := _tint_rgb(col, biome, h)
	tints[ci * 3] = int(clampf(c.r, 0.0, 1.0) * 255.0)
	tints[ci * 3 + 1] = int(clampf(c.g, 0.0, 1.0) * 255.0)
	tints[ci * 3 + 2] = int(clampf(c.b, 0.0, 1.0) * 255.0)


## a column's grass and foliage tint
func _tint_rgb(col: PackedFloat32Array, biome: int, h: int) -> Color:
	var t := col[C_T]
	var m := col[C_M]
	# base: fresh yellow-green meadow
	var r := 0.86
	var g := 1.0
	var bl := 0.6
	# lush and humid: deeper green
	var lush := smoothstep(0.0, 0.45, m) * (1.0 - smoothstep(-0.1, -0.45, t))
	r = lerpf(r, 0.62, lush)
	g = lerpf(g, 0.95, lush)
	bl = lerpf(bl, 0.5, lush)
	# warm and dry: olive, savanna-like
	var dry := smoothstep(0.05, 0.45, t) * smoothstep(0.15, -0.3, m)
	r = lerpf(r, 1.0, dry)
	g = lerpf(g, 0.86, dry)
	bl = lerpf(bl, 0.46, dry)
	# cold: blue-green, then pale and frosty
	var cold := smoothstep(-0.1, -0.35, t)
	r = lerpf(r, 0.72, cold)
	g = lerpf(g, 0.86, cold)
	bl = lerpf(bl, 0.66, cold)
	var frost := smoothstep(-0.4, -0.65, t)
	r = lerpf(r, 0.82, frost)
	g = lerpf(g, 0.9, frost)
	bl = lerpf(bl, 0.8, frost)
	# high ground is a little greyer
	var alt := smoothstep(SEA + 25.0, SEA + 55.0, float(h)) * 0.5
	r = lerpf(r, 0.8, alt)
	g = lerpf(g, 0.9, alt)
	bl = lerpf(bl, 0.78, alt)
	if biome == BIOME_DESERT or biome == BIOME_BEACH:
		g = lerpf(g, 0.88, 0.5)
	return Color(r, g, bl)


# ───────────────────────── far terrain ─────────────────────────

const WOODS := 0.66       # the same of a wood that turns in autumn
const GROWS := 0.75       # the alpha of a grass or leaf colour in far_grid(): it changes with how the land is
## What far terrain (stage 5b, world/far_terrain.gd) shows of the land: an n × n grid of columns sampled every
## `step` blocks from (x0, z0), without generating chunks. heights[i] is the y of the top surface (water at sea
## level, forest canopy above the ground) and colors[i] its colour from above (MapColors, biome-tinted).
## Pure: safe on a worker thread. MapColors.build() must have run.
func far_grid(x0: int, z0: int, step: int, n: int) -> Dictionary:
	var hs := PackedInt32Array()
	hs.resize(n * n)
	var cols: Array[PackedFloat32Array] = []
	cols.resize(n * n)
	for j in n:
		for i in n:
			var col := _column(float(x0 + i * step), float(z0 + j * step))
			cols[i + j * n] = col
			hs[i + j * n] = _height_of(col)
	var heights := PackedInt32Array()
	heights.resize(n * n)
	var colors := PackedColorArray()
	colors.resize(n * n)
	var map_colors := MapColors.colors   # shared static tables: read once, not per column
	var map_tinted := MapColors.tinted
	for j in n:
		for i in n:
			var k := i + j * n
			var h := hs[k]
			var col := cols[k]
			var x := x0 + i * step
			var z := z0 + j * step
			var dmax := 0
			if i > 0: dmax = maxi(dmax, absi(h - hs[k - 1]))
			if i < n - 1: dmax = maxi(dmax, absi(h - hs[k + 1]))
			if j > 0: dmax = maxi(dmax, absi(h - hs[k - n]))
			if j < n - 1: dmax = maxi(dmax, absi(h - hs[k + n]))
			var slope := roundi(float(dmax) / float(step))
			var biome := _biome_of(col, h)
			var tint := _tint_rgb(col, biome, h)
			var top := _surface(biome, h, slope, x, z, col) & 0xFF
			var c: Color = map_colors[top]
			if map_tinted[top] == 1:
				c *= tint
				c.a = GROWS
			var y := h
			if h < SEA:
				y = SEA
				var frozen := _never_thaws(col[C_T] + _n_patch.get_noise_2d(float(x), float(z)) * 0.1, z)
				c = map_colors[ICE] if frozen else c.lerp(MapColors.WATER_TOP.lerp(MapColors.WATER_DEEP, clampf((SEA - h - 1) / 10.0, 0.0, 1.0)), clampf(0.55 + (SEA - h) * 0.09, 0.55, 1.0))
				if not frozen:
					c.a = 0.0   # open water: far terrain gives it the sky's reflection
			else:
				# woods: the canopy, with clearings, instead of the ground under it
				var wood := 0.0
				match biome:
					BIOME_FOREST, BIOME_BIRCH: wood = 0.8
					BIOME_TAIGA: wood = 0.65
					BIOME_PLAINS, BIOME_SNOWY: wood = 0.06
				if wood > 0.0 and slope < 3 and _hf(x, 0, z, 41) < wood:
					var leaf := PINE_LEAVES if biome == BIOME_TAIGA or biome == BIOME_SNOWY else (BIRCH_LEAVES if biome == BIOME_BIRCH else LEAVES)
					c = map_colors[leaf]
					if map_tinted[leaf] == 1:
						c *= tint
						c.a = WOODS if leaf == LEAVES else GROWS
					elif leaf == BIRCH_LEAVES: c.a = WOODS
					c = c.darkened(0.12)
					y = h + 4 + int(_hf(x, 1, z, 42) * 3.0)
			heights[k] = y
			colors[k] = c
	return {"heights": heights, "colors": colors}


# ───────────────────────── caves ─────────────────────────

## Spaghetti tunnels where two 3D noises are both near zero, plus wide caverns deep down.
## The noise is sampled every 4 blocks and trilinearly interpolated; 4×4×4 cells whose corner values
## rule out any cave are skipped without touching their blocks.
func _carve_caves(b: PackedByteArray, x0: int, z0: int, ylim: PackedInt32Array, max_ylim: int) -> void:
	if max_ylim < 4:
		return
	var gy_top := mini(CAVE_GY - 1, max_ylim / CAVE_GRID + 1)
	var G2 := CAVE_GX * CAVE_GX
	var n := G2 * (gy_top + 1)
	var na := PackedFloat32Array()
	na.resize(n)
	var nb := PackedFloat32Array()
	nb.resize(n)
	var nc := PackedFloat32Array()
	nc.resize(n)
	for gy in gy_top + 1:
		var y := float(gy * CAVE_GRID)
		var deep := gy * CAVE_GRID < 56
		for gz in CAVE_GX:
			var z := float(z0 + gz * CAVE_GRID)
			for gx in CAVE_GX:
				var x := float(x0 + gx * CAVE_GRID)
				var i := gx + gz * CAVE_GX + gy * G2
				na[i] = _n_cave_a.get_noise_3d(x, y * 1.7, z)
				nb[i] = _n_cave_b.get_noise_3d(x, y * 1.7, z)
				nc[i] = _n_cavern.get_noise_3d(x, y * 2.2, z) if deep else -1.0
	# tunnel radius² threshold per y: a little wider deep down, thinner near the top
	var thr := PackedFloat32Array()
	thr.resize(CH)
	var cthr := PackedFloat32Array()
	cthr.resize(CH)
	for y in CH:
		thr[y] = 0.0115 * (1.0 + 0.6 * smoothstep(60.0, 10.0, float(y)))
		cthr[y] = 0.5 + 0.6 * smoothstep(14.0, 50.0, float(y))
	var tmax := sqrt(thr[4])
	for gy in gy_top:
		var ya := gy * CAVE_GRID
		var y_lo := maxi(4, ya)
		var y_hi := mini(ya + CAVE_GRID - 1, max_ylim)
		if y_lo > y_hi:
			continue
		for gz in 4:
			for gx in 4:
				var i000 := gx + gz * CAVE_GX + gy * G2
				var i100 := i000 + 1
				var i010 := i000 + CAVE_GX
				var i110 := i010 + 1
				var i001 := i000 + G2
				var i101 := i100 + G2
				var i011 := i010 + G2
				var i111 := i110 + G2
				var a000 := na[i000]; var a100 := na[i100]; var a010 := na[i010]; var a110 := na[i110]
				var a001 := na[i001]; var a101 := na[i101]; var a011 := na[i011]; var a111 := na[i111]
				var amin := minf(minf(minf(a000, a100), minf(a010, a110)), minf(minf(a001, a101), minf(a011, a111)))
				var amax := maxf(maxf(maxf(a000, a100), maxf(a010, a110)), maxf(maxf(a001, a101), maxf(a011, a111)))
				var tunnel := amin < tmax and amax > -tmax
				var b000 := 0.0; var b100 := 0.0; var b010 := 0.0; var b110 := 0.0
				var b001 := 0.0; var b101 := 0.0; var b011 := 0.0; var b111 := 0.0
				if tunnel:
					b000 = nb[i000]; b100 = nb[i100]; b010 = nb[i010]; b110 = nb[i110]
					b001 = nb[i001]; b101 = nb[i101]; b011 = nb[i011]; b111 = nb[i111]
					var bmin := minf(minf(minf(b000, b100), minf(b010, b110)), minf(minf(b001, b101), minf(b011, b111)))
					var bmax := maxf(maxf(maxf(b000, b100), maxf(b010, b110)), maxf(maxf(b001, b101), maxf(b011, b111)))
					tunnel = bmin < tmax and bmax > -tmax
				var c000 := nc[i000]; var c100 := nc[i100]; var c010 := nc[i010]; var c110 := nc[i110]
				var c001 := nc[i001]; var c101 := nc[i101]; var c011 := nc[i011]; var c111 := nc[i111]
				var cmax := maxf(maxf(maxf(c000, c100), maxf(c010, c110)), maxf(maxf(c001, c101), maxf(c011, c111)))
				var cavern := cmax > cthr[y_lo]
				if not tunnel and not cavern:
					continue
				for y in range(y_lo, y_hi + 1):
					var ty := float(y - ya) * 0.25
					var t2 := thr[y]
					var ct := cthr[y]
					# interpolate the four vertical edges at this y
					var a00 := a000 + (a001 - a000) * ty
					var a10 := a100 + (a101 - a100) * ty
					var a01 := a010 + (a011 - a010) * ty
					var a11 := a110 + (a111 - a110) * ty
					var b00 := b000 + (b001 - b000) * ty
					var b10 := b100 + (b101 - b100) * ty
					var b01 := b010 + (b011 - b010) * ty
					var b11 := b110 + (b111 - b110) * ty
					var c00 := c000 + (c001 - c000) * ty
					var c10 := c100 + (c101 - c100) * ty
					var c01 := c010 + (c011 - c010) * ty
					var c11 := c110 + (c111 - c110) * ty
					var fill := LAVA if y <= LAVA_LEVEL else AIR
					for lz in 4:
						var tz := float(lz) * 0.25
						var aw := a00 + (a01 - a00) * tz
						var ae := a10 + (a11 - a10) * tz
						var bw := b00 + (b01 - b00) * tz
						var be := b10 + (b11 - b10) * tz
						var cw := c00 + (c01 - c00) * tz
						var ce := c10 + (c11 - c10) * tz
						var ci := gx * 4 + (gz * 4 + lz) * CS
						for lx in 4:
							var tx := float(lx) * 0.25
							var a := aw + (ae - aw) * tx
							var bb := bw + (be - bw) * tx
							var c := cw + (ce - cw) * tx
							if (tunnel and a * a + bb * bb < t2) or c > ct:
								var col := ci + lx
								if y <= ylim[col]:
									var bi := col + y * AREA
									var cur := b[bi]
									if cur != WATER and cur != BEDROCK:
										b[bi] = fill


# ───────────────────────── ore veins ─────────────────────────

## Veins are seeded per source chunk; every chunk replays the veins of its 3×3 neighbourhood so veins
## crossing a border are cut identically on both sides. Each vein gets its own seed drawn up front,
## so skipping far veins keeps the draws in step.
func _ore_veins(b: PackedByteArray, cx: int, cz: int) -> void:
	var x0 := cx * CS
	var z0 := cz * CS
	var rng := RandomNumberGenerator.new()
	var walk := RandomNumberGenerator.new()
	for oz in range(-1, 2):
		for ox in range(-1, 2):
			rng.seed = _hash(cx + ox, 77, cz + oz, 61)
			for o in _ore_id.size():
				var per := _ore_per[o]
				var cnt := int(per) + (1 if rng.randf() < per - floorf(per) else 0)
				var ore := _ore_id[o]
				for v in cnt:
					var px := float((cx + ox) * CS) + rng.randf() * CS
					var pz := float((cz + oz) * CS) + rng.randf() * CS
					var py := float(_ore_y0[o]) + rng.randf() * float(_ore_y1[o] - _ore_y0[o])
					var size := rng.randi_range(_ore_s0[o], _ore_s1[o])
					var vseed := rng.randi()
					var reach := float(size) * 0.7 + 2.0
					if px + reach < x0 or px - reach >= x0 + CS or pz + reach < z0 or pz - reach >= z0 + CS:
						continue
					walk.seed = vseed
					var big := size >= 10
					var ang := walk.randf() * TAU
					var dy := (walk.randf() - 0.5) * 0.8
					var dx := cos(ang)
					var dz := sin(ang)
					for k in size:
						# a step moves at most 1.25 sideways (0.8 + 0.45 jitter): stop once the rest of the
						# walk can't get back to this chunk (and its 1-block margin). Its RNG is its own, so
						# stopping early changes nothing else.
						var left := float(size - 1 - k) * 1.3
						if px < x0 - 1 - left or px >= x0 + CS + left or pz < z0 - 1 - left or pz >= z0 + CS + left:
							break
						var bx := int(floorf(px)) - x0
						var by := int(floorf(py))
						var bz := int(floorf(pz)) - z0
						if bx >= -1 and bx < CS and bz >= -1 and bz < CS and by >= 0 and by < CH - 1:
							if big:
								for yy in range(maxi(by, 1), by + 2):
									for zz in range(maxi(bz, 0), mini(bz + 2, CS)):
										var row := zz * CS + yy * AREA
										for xx in range(maxi(bx, 0), mini(bx + 2, CS)):
											if b[row + xx] == STONE:
												b[row + xx] = ore
							elif bx >= 0 and bz >= 0 and by >= 1:
								var i := bx + bz * CS + by * AREA
								if b[i] == STONE:
									b[i] = ore
						px += dx * 0.8 + (walk.randf() - 0.5) * 0.9
						py += dy * 0.8 + (walk.randf() - 0.5) * 0.7
						pz += dz * 0.8 + (walk.randf() - 0.5) * 0.9
						if walk.randf() < 0.3:
							ang += (walk.randf() - 0.5) * 1.6
							dx = cos(ang)
							dz = sin(ang)


# ───────────────────────── trees and plants ─────────────────────────

## Tree, bush, fallen log and boulder positions sit on a jittered grid decided by world position, so a
## chunk can replay the ones rooted in its margin and keep the blocks that fall inside it.
func _decorate(b: PackedByteArray, meta: PackedByteArray, x0: int, z0: int, heights: PackedInt32Array,
		slopes: PackedInt32Array, biomes: PackedByteArray, cols: Array[PackedFloat32Array]) -> void:
	var G := _tree_grid
	var M := _tree_margin
	var gz0 := floori(float(z0 - M) / G)
	var gz1 := floori(float(z0 + CS + M - 1) / G)
	var gx0 := floori(float(x0 - M) / G)
	var gx1 := floori(float(x0 + CS + M - 1) / G)
	# villages keep their land clear of trees
	var villages := structures.villages_near(x0 - M, z0 - M, x0 + CS + M, z0 + CS + M)
	var rings: Array[Dictionary] = []             # and so do the stones at the poles
	if gen_version >= 4: rings = structures.rings.near(x0 - M, z0 - M, x0 + CS + M, z0 + CS + M)
	var tree_rng := RandomNumberGenerator.new()   # one for all trees here (each reseeds it)
	for gz in range(gz0, gz1 + 1):
		for gx in range(gx0, gx1 + 1):
			var px := gx * G + int(_hf(gx, 12, gz, 22) * G)
			var pz := gz * G + int(_hf(gx, 13, gz, 23) * G)
			if px < x0 - M or px >= x0 + CS + M or pz < z0 - M or pz >= z0 + CS + M:
				continue
			if not villages.is_empty() and Structures.in_village(villages, px, pz):
				continue
			if not rings.is_empty() and rings.any(func(o: Dictionary) -> bool: return maxi(absi(o.x - px), absi(o.z - pz)) < PoleRings.CLEAR):
				continue
			var r := _hf(gx, 11, gz, 21)
			if r > 0.96:
				continue
			# the root column: from this chunk's tables when inside, else computed (same function)
			var lx := px - x0
			var lz := pz - z0
			var inside := lx >= 0 and lx < CS and lz >= 0 and lz < CS
			var col: PackedFloat32Array
			var h: int
			var biome: int
			if inside:
				col = cols[lx + lz * CS]
				h = heights[lx + lz * CS]
				biome = biomes[lx + lz * CS]
			else:
				col = _column(float(px), float(pz))
				h = _height_of(col)
				biome = _biome_of(col, h)
			var fo := biome * FLORA_N
			var p_tree: float = _flora[fo]
			var p_bush: float = _flora[fo + 1]
			var p_log: float = _flora[fo + 2]
			var p_rock: float = _flora[fo + 3]
			if p_tree + p_bush + p_log + p_rock <= 0.0:
				continue
			if h <= SEA or h > CH - 20:
				continue
			var dens := 0.3 + 0.85 * smoothstep(-0.35, 0.3, _n_flora.get_noise_2d(float(px), float(pz)))
			if biome == BIOME_PLAINS:
				dens = 0.4 + 1.6 * smoothstep(0.25, 0.6, _n_flora.get_noise_2d(float(px), float(pz)))
			p_tree *= dens
			p_bush *= dens
			if r >= p_tree + p_bush + p_log + p_rock:
				continue
			var slope: int
			if inside:
				slope = slopes[lx + lz * CS]
			else:
				var hn := _height_at(float(px), float(pz - 1))
				var hsx := _height_at(float(px), float(pz + 1))
				var hw := _height_at(float(px - 1), float(pz))
				var he := _height_at(float(px + 1), float(pz))
				slope = maxi(maxi(absi(h - hn), absi(h - hsx)), maxi(absi(h - hw), absi(h - he)))
			var top := _surface(biome, h, slope, px, pz, col) & 0xFF
			var grassy := top == GRASS or top == SNOW_GRASS
			if r < p_tree:
				if grassy and slope <= 1 and h < 100:
					_tree(b, meta, x0, z0, _tree_kind(biome, px, pz), px, h, pz, tree_rng)
			elif r < p_tree + p_bush:
				if grassy and slope <= 2:
					var cold := biome == BIOME_TAIGA or biome == BIOME_SNOWY or biome == BIOME_MOUNTAINS
					_tree(b, meta, x0, z0, T_PINE_BUSH if cold else T_BUSH, px, h, pz, tree_rng)
			elif r < p_tree + p_bush + p_log:
				if grassy and slope == 0:
					_tree(b, meta, x0, z0, T_FALLEN, px, h, pz, tree_rng)
			elif slope <= 2 and top != SAND:
				_boulder(b, x0, z0, px, h, pz)
	_plants(b, x0, z0, heights, slopes, biomes)


func _tree_kind(biome: int, x: int, z: int) -> int:
	var r := _hf(x, 5, z, 24)
	match biome:
		BIOME_TAIGA:
			return T_SPRUCE if r < 0.6 else T_TALL_SPRUCE
		BIOME_SNOWY:
			return T_SPRUCE if r < 0.75 else T_TALL_SPRUCE
		BIOME_MOUNTAINS:
			return T_SPRUCE if r < 0.75 else T_OAK
		BIOME_BIRCH:
			return T_BIRCH if r < 0.86 else T_OAK
		BIOME_FOREST:
			return T_OAK if r < 0.55 else T_BIG_OAK if r < 0.75 else T_BIRCH
	return T_OAK if r < 0.82 else T_BIG_OAK


## the tree the land was made with whose trunk stands in this column: [its kind, the ground's height], or [] (the same
## choices as _decorate(), for one column; test_felling.gd keeps the two in step). Bushes aren't trees
func tree_at(x: int, z: int) -> Array:
	var G := _tree_grid
	var gx := floori(float(x) / G)
	var gz := floori(float(z) / G)
	if x != gx * G + int(_hf(gx, 12, gz, 22) * G) or z != gz * G + int(_hf(gx, 13, gz, 23) * G): return []
	var r := _hf(gx, 11, gz, 21)
	if r > 0.96: return []
	var col := _column(float(x), float(z))
	var h := _height_of(col)
	if h <= SEA or h >= 100 or h > CH - 20: return []
	var biome := _biome_of(col, h)
	var flora := _n_flora.get_noise_2d(float(x), float(z))
	var dens := 0.4 + 1.6 * smoothstep(0.25, 0.6, flora) if biome == BIOME_PLAINS else 0.3 + 0.85 * smoothstep(-0.35, 0.3, flora)
	if r >= _flora[biome * FLORA_N] * dens: return []
	var slope := 0
	for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		slope = maxi(slope, absi(h - _height_at(float(x + d.x), float(z + d.y))))
	if slope > 1: return []
	var top := _surface(biome, h, slope, x, z, col) & 0xFF
	if top != GRASS and top != SNOW_GRASS: return []
	if Structures.in_village(structures.villages_near(x, z, x, z), x, z): return []
	if gen_version >= 4 and structures.rings.near(x, z, x, z).any(func(o: Dictionary) -> bool: return maxi(absi(o.x - x), absi(o.z - z)) < PoleRings.CLEAR):
		return []
	return [_tree_kind(biome, x, z), h]

## and the trees round a place, up to so far away: [[x, z, kind, height], ...]
func trees_near(x: int, z: int, far: int) -> Array:
	var out := []
	for gz in range(floori(float(z - far) / _tree_grid), floori(float(z + far) / _tree_grid) + 1):
		for gx in range(floori(float(x - far) / _tree_grid), floori(float(x + far) / _tree_grid) + 1):
			var px := gx * _tree_grid + int(_hf(gx, 12, gz, 22) * _tree_grid)
			var pz := gz * _tree_grid + int(_hf(gx, 13, gz, 23) * _tree_grid)
			var t := tree_at(px, pz)
			if not t.is_empty(): out.append([px, pz, t[0], t[1]])
	return out

## the blocks a tree is made of, alone on open ground: Vector3i -> [id, meta]
func tree_cells(kind: int, x: int, h: int, z: int) -> Dictionary:
	var b := PackedByteArray()
	b.resize(Blocks.VOL)
	var m := PackedByteArray()
	m.resize(Blocks.VOL)
	_tree(b, m, x - 8, z - 8, kind, x, h, z)
	var out := {}
	for y in range(h + 1, mini(CH, h + 24)):
		var row := y * AREA
		if b.slice(row, row + AREA).count(AIR) == AREA: continue
		for c in AREA:
			if b[row + c] != AIR: out[Vector3i(x - 8 + (c & 15), y, z - 8 + (c >> 4))] = [b[row + c], m[row + c]]
	return out

## writes a leaf into air inside this chunk
func _leaf(b: PackedByteArray, x0: int, z0: int, wx: int, y: int, wz: int, id: int) -> void:
	var lx := wx - x0
	var lz := wz - z0
	if lx < 0 or lx >= CS or lz < 0 or lz >= CS or y < 0 or y >= CH:
		return
	var i := lx + lz * CS + y * AREA
	if b[i] == AIR:
		b[i] = id


## writes a log into air, leaves or plants inside this chunk (axis meta: 0 up, 1 along x, 2 along z)
func _log(b: PackedByteArray, meta: PackedByteArray, x0: int, z0: int, wx: int, y: int, wz: int, id: int, axis: int) -> void:
	var lx := wx - x0
	var lz := wz - z0
	if lx < 0 or lx >= CS or lz < 0 or lz >= CS or y < 0 or y >= CH:
		return
	var i := lx + lz * CS + y * AREA
	var cur := b[i]
	if cur == AIR or cur == LEAVES or cur == BIRCH_LEAVES or cur == PINE_LEAVES or cur == TALL_GRASS:
		b[i] = id
		meta[i] = axis


## ellipsoid of leaves, clipped to the chunk, with a ragged edge (per-block hash)
func _blob(b: PackedByteArray, x0: int, z0: int, cx: float, cy: float, cz: float, rx: float, ry: float, id: int) -> void:
	var nx := ceili(rx)
	var ny := ceili(ry)
	var bx := roundi(cx)
	var by := roundi(cy)
	var bz := roundi(cz)
	var xa := maxi(bx - nx, x0)
	var xb := mini(bx + nx, x0 + CS - 1)
	var za := maxi(bz - nx, z0)
	var zb := mini(bz + nx, z0 + CS - 1)
	if xa > xb or za > zb:
		return
	var irx := 1.0 / rx
	var iry := 1.0 / ry
	for y in range(maxi(by - ny, 0), mini(by + ny, CH - 1) + 1):
		var ey := (float(y) - cy) * iry
		ey *= ey
		for z in range(za, zb + 1):
			var ez := (float(z) - cz) * irx
			ez = ez * ez + ey
			if ez >= 1.05:
				continue
			var row := (z - z0) * CS + y * AREA - x0
			for x in range(xa, xb + 1):
				var ex := (float(x) - cx) * irx
				if ex * ex + ez < 1.05 - _hf(x, y, z, 23) * 0.38:
					var i := row + x
					if b[i] == AIR:
						b[i] = id


## flat disc of leaves (spruce layers)
func _disc(b: PackedByteArray, x0: int, z0: int, cx: int, y: int, cz: int, r: float, id: int) -> void:
	if y < 0 or y >= CH:
		return
	var n := ceili(r)
	var r2 := r * r + 0.35
	for dz in range(-n, n + 1):
		var z := cz + dz
		if z < z0 or z >= z0 + CS:
			continue
		for dx in range(-n, n + 1):
			var x := cx + dx
			if x < x0 or x >= x0 + CS:
				continue
			if float(dx * dx + dz * dz) <= r2 - _hf(x, y, z, 29) * 0.9:
				var i := (x - x0) + (z - z0) * CS + y * AREA
				if b[i] == AIR:
					b[i] = id


## a straight run of logs from (ax,ay,az) (exclusive) to (bx,by,bz), lying along its main direction
func _branch(b: PackedByteArray, meta: PackedByteArray, x0: int, z0: int, ax: int, ay: int, az: int, bx: int, by: int, bz: int, id: int) -> void:
	var dx := bx - ax
	var dy := by - ay
	var dz := bz - az
	var n := maxi(maxi(absi(dx), absi(dy)), absi(dz))
	if n == 0:
		return
	var axis := 0 if absi(dy) >= maxi(absi(dx), absi(dz)) else (1 if absi(dx) >= absi(dz) else 2)
	for i in range(1, n + 1):
		var f := float(i) / n
		_log(b, meta, x0, z0, ax + roundi(dx * f), ay + roundi(dy * f), az + roundi(dz * f), id, axis)


## R: a generator to reuse (reseeded here, so the tree is the same either way); null makes one
func _tree(b: PackedByteArray, meta: PackedByteArray, x0: int, z0: int, kind: int, x: int, h: int, z: int,
		R: RandomNumberGenerator = null) -> void:
	if R == null:
		R = RandomNumberGenerator.new()
	R.seed = _hash(x, 3, z, 22)
	var log_id := LOG
	var leaf := LEAVES
	if kind == T_BIRCH:
		log_id = BIRCH_LOG
		leaf = BIRCH_LEAVES
	elif kind == T_SPRUCE or kind == T_TALL_SPRUCE or kind == T_PINE_BUSH:
		log_id = PINE_LOG
		leaf = PINE_LEAVES
	match kind:
		T_OAK:
			var th := 4 + R.randi_range(0, 2)
			var top := h + th
			_blob(b, x0, z0, x, top + 0.3, z, 2.2 + R.randf() * 0.6, 1.8 + R.randf() * 0.4, leaf)
			if R.randf() < 0.55:
				var a := R.randf() * TAU
				var y0 := h + 2 + R.randi_range(0, maxi(0, th - 4))
				var ex := x + roundi(cos(a) * 2.0)
				var ez := z + roundi(sin(a) * 2.0)
				var ey := y0 + 1 + R.randi_range(0, 1)
				_blob(b, x0, z0, ex, ey + 0.6, ez, 1.6, 1.2, leaf)
				_branch(b, meta, x0, z0, x, y0, z, ex, ey, ez, log_id)
			for y in range(h + 1, top + 1):
				_log(b, meta, x0, z0, x, y, z, log_id, 0)
		T_BIG_OAK:
			var th := 7 + R.randi_range(0, 3)
			var top := h + th
			_blob(b, x0, z0, x, top + 0.5, z, 2.7, 2.1, leaf)
			var nb := 3 + R.randi_range(0, 1)
			var a0 := R.randf() * TAU
			for i in nb:
				var a := a0 + float(i) / nb * TAU + (R.randf() - 0.5) * 0.8
				var y0 := h + 3 + R.randi_range(0, maxi(0, th - 5))
				var ln := 2.0 + R.randf() * 1.4
				var ex := x + roundi(cos(a) * ln)
				var ez := z + roundi(sin(a) * ln)
				var ey := mini(top, y0 + 2 + R.randi_range(0, 1))
				_blob(b, x0, z0, ex, ey + 0.6, ez, 2.0 + R.randf() * 0.4, 1.5, leaf)
				_branch(b, meta, x0, z0, x, y0, z, ex, ey, ez, log_id)
			for y in range(h + 1, top + 1):
				_log(b, meta, x0, z0, x, y, z, log_id, 0)
			# root flares
			if R.randf() < 0.5: _log(b, meta, x0, z0, x + 1, h + 1, z, log_id, 1)
			if R.randf() < 0.5: _log(b, meta, x0, z0, x - 1, h + 1, z, log_id, 1)
			if R.randf() < 0.5: _log(b, meta, x0, z0, x, h + 1, z + 1, log_id, 2)
			if R.randf() < 0.5: _log(b, meta, x0, z0, x, h + 1, z - 1, log_id, 2)
		T_BIRCH:
			var th := 6 + R.randi_range(0, 2)
			var top := h + th
			_blob(b, x0, z0, x, top - 0.5, z, 1.75 + R.randf() * 0.4, 2.6 + R.randf() * 0.6, leaf)
			_leaf(b, x0, z0, x, top + 1, z, leaf)
			_leaf(b, x0, z0, x, top + 2, z, leaf)
			for y in range(h + 1, top + 1):
				_log(b, meta, x0, z0, x, y, z, log_id, 0)
		T_SPRUCE, T_TALL_SPRUCE:
			var tall := kind == T_TALL_SPRUCE
			var th := (11 if tall else 7) + R.randi_range(0, 4 if tall else 3)
			var top := h + th
			var base := h + 2 + int(th * (0.4 if tall else 0.2))
			var max_r := (2.1 if tall else 2.5) + R.randf() * 0.6
			for y in range(top + 1, base - 1, -1):
				var d := top + 1 - y
				var rr := minf(max_r, 0.6 + d * 0.42)
				if d % 2 == 1 and d > 1:
					rr *= 0.6    # alternating wide and narrow layers
				_disc(b, x0, z0, x, y, z, rr, leaf)
			_leaf(b, x0, z0, x, top + 2, z, leaf)
			for y in range(h + 1, top + 1):
				_log(b, meta, x0, z0, x, y, z, log_id, 0)
		T_BUSH, T_PINE_BUSH:
			_blob(b, x0, z0, x, h + 1.4, z, 1.4 + R.randf() * 0.5, 1.15, leaf)
			_log(b, meta, x0, z0, x, h + 1, z, log_id, 0)
		T_FALLEN:
			var ln := 3 + R.randi_range(0, 2)
			var along_x := R.randf() < 0.5
			var id := BIRCH_LOG if _hf(x, 9, z, 31) < 0.3 else LOG
			for i in ln:
				var wx := x + i if along_x else x
				var wz := z if along_x else z + i
				var lx := wx - x0
				var lz := wz - z0
				if lx < 0 or lx >= CS or lz < 0 or lz >= CS:
					continue
				var bi := lx + lz * CS + (h + 1) * AREA
				var under := b[bi - AREA]
				if b[bi] == AIR and under != AIR and under != WATER:
					b[bi] = id
					meta[bi] = 1 if along_x else 2
			return
	# the root sits on dirt, not grass
	var rx := x - x0
	var rz := z - z0
	if rx >= 0 and rx < CS and rz >= 0 and rz < CS:
		var ri := rx + rz * CS + h * AREA
		if b[ri] == GRASS or b[ri] == SNOW_GRASS:
			b[ri] = DIRT


func _boulder(b: PackedByteArray, x0: int, z0: int, x: int, h: int, z: int) -> void:
	var r := 0.9 + _hf(x, 4, z, 25) * 0.9
	var mossy := _hf(x, 6, z, 26)
	for dy in range(-1, 3):
		var y := h + 1 + dy
		if y < 1 or y >= CH:
			continue
		for dz in range(-2, 3):
			var lz := z + dz - z0
			if lz < 0 or lz >= CS:
				continue
			for dx in range(-2, 3):
				var lx := x + dx - x0
				if lx < 0 or lx >= CS:
					continue
				var d := sqrt(float(dx * dx + dz * dz) + dy * dy * 1.7) + _hf(x + dx, y, z + dz, 27) * 0.5
				if d > r + 0.4:
					continue
				var i := lx + lz * CS + y * AREA
				var cur := b[i]
				if dy >= 0 and cur != AIR:
					continue
				if cur == WATER or cur == BEDROCK:
					continue
				b[i] = MOSSY_COBBLE if _hf(x + dx, y, z + dz, 28) < mossy * 0.8 else COBBLE


## ground plants: tall grass, flower patches, cacti, dead bushes
func _plants(b: PackedByteArray, x0: int, z0: int, heights: PackedInt32Array, slopes: PackedInt32Array, biomes: PackedByteArray) -> void:
	for lz in CS:
		for lx in CS:
			var ci := lx + lz * CS
			var h := heights[ci]
			if h + 4 >= CH:
				continue
			var ai := ci + (h + 1) * AREA
			if b[ai] != AIR:
				continue
			var below := b[ai - AREA]
			var biome := biomes[ci]
			var x := x0 + lx
			var z := z0 + lz
			var r := _hf(x, 7, z, 41)
			if below == SAND:
				if biome == BIOME_DESERT:
					# cacti on a sparse lattice so two never touch
					if r < 0.05 and posmod(x, 3) == 0 and posmod(z, 3) == 0 and slopes[ci] == 0:
						var tall := 1 + int(_hf(x, 2, z, 32) * 3.0)
						for y in range(h + 1, h + 1 + tall):
							b[ci + y * AREA] = CACTUS
					elif r < 0.014:
						b[ai] = DEAD_BUSH
				elif biome == BIOME_BEACH and r < 0.003:
					b[ai] = DEAD_BUSH
				continue
			if below != GRASS:
				continue
			var p_grass: float = _flora[biome * FLORA_N + 4]
			var p_flower: float = _flora[biome * FLORA_N + 5]
			var patch := _n_flora.get_noise_2d(float(x) * 3.0, float(z) * 3.0)
			if r < p_flower * maxf(0.0, 0.3 + patch * 3.0):
				var f := _hf(x >> 3, 9, z >> 3, 43)
				b[ai] = RED_FLOWER if f < 0.42 else (YELLOW_FLOWER if f < 0.82 else BLUE_FLOWER)
			elif _hf(x, 8, z, 42) < p_grass * (0.6 + patch * 1.4):
				b[ai] = TALL_GRASS
			elif biome == BIOME_TAIGA and r > 0.995:
				b[ai] = DEAD_BUSH


# ───────────────────────── spawn ─────────────────────────

## A dry, grassy spot near (0, 0) with room to stand; returns the feet position.
func find_spawn() -> Vector3:
	var cache := {}
	for r in range(0, 1200, 8):
		var steps := maxi(1, int(TAU * r / 8.0))
		for k in steps:
			var a := float(k) / steps * TAU
			var x := roundi(cos(a) * r)
			var z := roundi(sin(a) * r)
			var col := _column(float(x), float(z))
			var h := _height_of(col)
			if h <= SEA + 1 or h > SEA + 30:
				continue
			var biome := _biome_of(col, h)
			if biome != BIOME_PLAINS and biome != BIOME_FOREST and biome != BIOME_BIRCH and biome != BIOME_TAIGA:
				continue
			# check the real blocks (trees, caves) in the generated chunk
			var ccx := floori(x / float(CS))
			var ccz := floori(z / float(CS))
			var key := Vector2i(ccx, ccz)
			var ch: Chunk = cache.get(key)
			if ch == null:
				ch = Chunk.new(ccx, ccz)
				generate(ch)
				cache[key] = ch
			var lx := x - ccx * CS
			var lz := z - ccz * CS
			if ch.get_block(lx, h, lz) != GRASS:
				continue
			var feet := ch.get_block(lx, h + 1, lz)
			if (feet != AIR and feet != TALL_GRASS) or ch.get_block(lx, h + 2, lz) != AIR or ch.get_block(lx, h + 3, lz) != AIR:
				continue
			return Vector3(x + 0.5, h + 1, z + 0.5)
	return Vector3(0.5, surface_height(0, 0) + 1, 0.5)


static func kind_grown(sapling: int, r: float) -> int:
	if sapling == Blocks.PINE_SAPLING: return T_TALL_SPRUCE if r < 0.3 else T_SPRUCE
	if sapling == Blocks.BIRCH_SAPLING: return T_BIRCH
	return T_BIG_OAK if r < 0.15 else T_OAK

## the blocks of a tree grown from a sapling at (x, h + 1, z): [[Vector3i, id, meta], ...].
## Uses the same tree shapes as the terrain; the tree is drawn into scratch copies of the 3×3 chunks around it.
func tree_blocks(sapling: int, x: int, h: int, z: int, r: float) -> Array:
	var kind := kind_grown(sapling, r)
	var out := []
	var y0 := maxi(0, h)
	var y1 := mini(CH - 1, h + 40)
	var pcx := x >> 4
	var pcz := z >> 4
	for dcz in range(-1, 2):
		for dcx in range(-1, 2):
			var x0 := (pcx + dcx) * CS
			var z0 := (pcz + dcz) * CS
			var b := PackedByteArray()
			b.resize(Blocks.VOL)
			var m := PackedByteArray()
			m.resize(Blocks.VOL)
			_tree(b, m, x0, z0, kind, x, h, z)
			for y in range(y0, y1 + 1):
				var row := y * AREA
				for c in AREA:
					var id := b[row + c]
					if id != AIR:
						out.append([Vector3i(x0 + (c & 15), y, z0 + (c >> 4)), id, m[row + c]])
	return out
