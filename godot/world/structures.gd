class_name Structures
extends RefCounted
## Villages, ruins, watchtowers, desert temples and dwellings, and underground dungeons, generated with the
## terrain (ported from legacy-web/game/js/03_structures.js). Their chests' loot and the villagers' deals live in
## structures_loot.gd (StructureLoot: main thread, reads Data); this file never touches an autoload.
##
## Everything is decided from the seed and world position alone: every chunk (on any worker thread, in any
## order) replays every structure that reaches it and keeps the blocks that fall inside it, so a building
## that straddles a chunk border is cut identically on both sides.
##
##   villages: one chance per 240 × 240 region; a well and plaza in the middle, then a smithy, a big house,
##     farms and houses placed round it with their doors facing the well, dirt paths from each door to the
##     plaza and lamp posts beside the longer paths. Styles by biome: oak, pine (taiga, snow) or sandstone
##     (desert, flat roofs). Sites are levelled onto the real ground (foundations down, air above, soft
##     steps at the edges); trees keep out of the village.
##   scattered: at most one per 80 × 80 cell, away from villages — a ruin or a watchtower (temperate land,
##     towers on mountains too), a temple or a dwelling (desert), or a dungeon deep underground.
##   chests: their loot table sits in meta bits 2-5 until the chest is first opened
##     (StructureLoot.fill_from_meta).
##
## Thread safety: build() runs on worker threads. Village and structure layouts are cached in two
## dictionaries behind a Mutex; a layout is computed outside the lock (it only reads the generator's pure
## column functions) and published once, after which nothing in it is ever written — readers share it.

const VILLAGE_REGION := 240
const STRUCT_CELL := 80
const VILLAGE_RADIUS := 44            # trees keep out of this circle round the well
const VILLAGE_REACH := 60             # no part of a village is farther than this from its centre
const STRUCT_REACH := 24
const PROFESSIONS := ["farmer", "smith", "builder", "shepherd", "butcher"]
const PROF_NAMES := {"farmer": "Farmer", "smith": "Smith", "builder": "Builder", "shepherd": "Shepherd", "butcher": "Butcher", "mapmaker": "Map maker"}
## loot tables (loot.json keys): 1 house, 2 smith, 3 ruin, 4 temple, 5 dungeon
const LOOT_HOUSE := 1
const LOOT_SMITH := 2
const LOOT_RUIN := 3
const LOOT_TEMPLE := 4
const LOOT_DUNGEON := 5

const CS := 16
const CH := 128
const AREA := 256
const SEA := 46

# block ids (block_ids.json)
const AIR := 0
const GRASS := 1
const DIRT := 2
const COBBLE := 4
const SAND := 5
const WATER := 6
const LOG := 7
const PLANKS := 9
const SNOW_GRASS := 15
const GRAVEL := 17
const TABLE := 18
const FURNACE := 19
const GLASS := 20
const SANDSTONE := 21
const STONEBRICK := 22
const PINE_LOG := 27
const PINE_PLANKS := 29
const TORCH := 38
const LANTERN := 39
const CHEST := 40
const BEDROLL := 41
const FARMLAND := 48
const WHEAT := 49
const MOSSY_COBBLE := 53
const COBBLE_SLAB := 54
const PLANK_SLAB := 55
const SANDSTONE_SLAB := 57
const IRON_BLOCK := 58
const GOLD_BLOCK := 59
const LADDER := 62
const DOOR := 63
const PATH := 64
const BOOKSHELF := 65
const DOOR_TOP := 8

## building footprints: width along local x, depth along local z (the door is on the front, local z = 0)
const PIECES := {"well": Vector2i(5, 5), "house": Vector2i(5, 5), "bighouse": Vector2i(7, 6), "smithy": Vector2i(7, 6),
	"farm": Vector2i(9, 7), "lamp": Vector2i(1, 1)}
## facing meta of the front of a piece turned r quarter turns (facing: 0 south, 1 west, 2 north, 3 east):
## 2, 3, 0, 1 for r = 0..3. Computed, not a const Array: indexing one from worker threads is a race.
static func front_facing(r: int) -> int:
	return (r + 2) % 4
## village styles: wall, corner post, floor, roof, roof edge slab, foundation, glass, flat roof
const STYLES := {
	"oak": {"wall": PLANKS, "post": LOG, "floor": PLANKS, "roof": PLANKS, "slab": PLANK_SLAB, "base": COBBLE, "glass": GLASS, "flat": false},
	"pine": {"wall": PINE_PLANKS, "post": PINE_LOG, "floor": PINE_PLANKS, "roof": PINE_PLANKS, "slab": PLANK_SLAB, "base": COBBLE, "glass": GLASS, "flat": false},
	"sand": {"wall": SANDSTONE, "post": SANDSTONE, "floor": SANDSTONE, "roof": SANDSTONE, "slab": SANDSTONE_SLAB, "base": SANDSTONE, "glass": GLASS, "flat": true},
}

var _gen: WeakRef                    # (held weakly: the two refer to each other, and Godot would never free either.
                                      # So keep the WorldGen, not only its structures: they don't work without it)
var gen: WorldGen:
	get: return _gen.get_ref()
var _s := 0
var _mutex := Mutex.new()
var _villages := {}                   # Vector2i region -> village Dictionary ({} = none)
var _structs := {}                    # Vector2i cell -> structure Dictionary ({} = none)
var _cross := PackedByteArray()       # 1 for plants (cross / crop models): paths and sites clear them
## gen 2's dungeons (world/barrows.gd)
var barrows: Barrows
## gen 3's Drowned Hollows, the Mire Warden's flooded hall (world/hollows.gd)
var hollows: Hollows
## gen 4's Noonwells, near the equator (world/noonwells.gd)
var noonwells: Noonwells
## gen 4's rings of stones at the poles (world/pole_rings.gd)
var rings: PoleRings



func _init(g: WorldGen) -> void:
	_gen = weakref(g)
	barrows = Barrows.new(self)
	hollows = Hollows.new(self)
	noonwells = Noonwells.new(self)
	rings = PoleRings.new(self)
	var sd := g.world_seed
	_s = (sd ^ (sd >> 32)) & 0x7FFFFFFF
	_cross.resize(256)
	if Blocks.count > 0:
		for i in Blocks.count:
			_cross[i] = 1 if Blocks.model[i] == Blocks.M_CROSS else 0
	else:
		for id in [30, 31, 32, 33, 34, 35, 36, 37, 49]:
			_cross[id] = 1


# ───────────────────────── hashing ─────────────────────────

func _hash(x: int, y: int, z: int, salt: int) -> int:
	var h := (x * 374761393 + y * 668265263 + z * 1274126177 + (_s + salt) * 1442695041) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1103515245) & 0xFFFFFFFF
	return (h ^ (h >> 16)) & 0xFFFFFFFF


func _hf(x: int, y: int, z: int, salt: int) -> float:
	return float(_hash(x, y, z, salt)) / 4294967296.0


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


# ───────────────────────── geometry ─────────────────────────

## local (lx, lz) of a piece -> world (x, z); r quarter turns, r = 0 faces north (-z)
static func rot(p: Dictionary, lx: int, lz: int) -> Vector2i:
	var wd: Vector2i = PIECES[p.type]
	var px: int = p.x
	var pz: int = p.z
	match int(p.r):
		1: return Vector2i(px + (wd.y - 1 - lz), pz + lx)
		2: return Vector2i(px + (wd.x - 1 - lx), pz + (wd.y - 1 - lz))
		3: return Vector2i(px + lz, pz + (wd.x - 1 - lx))
	return Vector2i(px + lx, pz + lz)


## the footprint's size along world x and z
static func foot(p: Dictionary) -> Vector2i:
	var wd: Vector2i = PIECES[p.type]
	return Vector2i(wd.y, wd.x) if int(p.r) % 2 == 1 else wd


# ───────────────────────── villages ─────────────────────────

## the village of a region, or {} (cached). peek: only what is already known (never lays one out)
func village_at(rx: int, rz: int, peek := false) -> Dictionary:
	var key := Vector2i(rx, rz)
	_mutex.lock()
	var known := _villages.has(key)
	var v: Dictionary = _villages.get(key, {})
	_mutex.unlock()
	if known or peek:
		return v
	v = _make_village(rx, rz)
	_mutex.lock()
	if _villages.has(key):
		v = _villages[key]
	else:
		_villages[key] = v
	_mutex.unlock()
	return v


func _make_village(rx: int, rz: int) -> Dictionary:
	if _hf(rx, 31, rz, 501) >= 0.7:
		return {}
	var cx := rx * VILLAGE_REGION + 64 + int(_hf(rx, 32, rz, 502) * (VILLAGE_REGION - 128))
	var cz := rz * VILLAGE_REGION + 64 + int(_hf(rx, 33, rz, 503) * (VILLAGE_REGION - 128))
	var c0 := gen.column_info(cx, cz)
	var h0 := int(c0.x)
	var biome := int(c0.y)
	if not biome in [WorldGen.BIOME_PLAINS, WorldGen.BIOME_FOREST, WorldGen.BIOME_BIRCH, WorldGen.BIOME_TAIGA,
			WorldGen.BIOME_DESERT, WorldGen.BIOME_SNOWY]:
		return {}
	if h0 <= SEA or h0 >= SEA + 18 or c0.z >= 0.2:
		return {}
	var lo := h0
	var hi := h0
	for o in [Vector2i(10, 0), Vector2i(-10, 0), Vector2i(0, 10), Vector2i(0, -10), Vector2i(8, 8), Vector2i(-8, -8)]:
		var h := gen.surface_height(cx + o.x, cz + o.y)
		lo = mini(lo, h)
		hi = maxi(hi, h)
	if hi - lo > 5:
		return {}
	return _layout_village(cx, cz, h0, biome)


func _layout_village(cx: int, cz: int, h0: int, biome: int) -> Dictionary:
	var R := _rng(_hash(cx, 34, cz, 504))
	var style := "sand" if biome == WorldGen.BIOME_DESERT else ("pine" if biome == WorldGen.BIOME_TAIGA or biome == WorldGen.BIOME_SNOWY else "oak")
	var hmap := {}
	var v := {"x": cx, "z": cz, "h": h0, "style": style, "pieces": [], "paths": [], "id": "%d:%d" % [cx, cz],
		"radius": VILLAGE_RADIUS, "hmap": hmap}
	hmap[Vector2i(cx, cz)] = h0
	var taken: Array[Rect2i] = []
	var pieces: Array = v.pieces
	var paths: Array = v.paths
	pieces.append({"type": "well", "x": cx - 2, "z": cz - 2, "r": 0, "y": h0, "i": 0})
	taken.append(Rect2i(cx - 4, cz - 4, 9, 9))
	var want := ["smithy", "bighouse", "farm", "farm", "house", "house", "house", "house", "house", "farm", "house", "house"]
	var n := 0
	var attempt := 0
	while attempt < 70 and n < want.size():
		attempt += 1
		var type: String = want[n]
		var a := R.randf() * TAU
		var dist := 11.0 + R.randf() * 26.0
		var px := roundi(cx + cos(a) * dist)
		var pz := roundi(cz + sin(a) * dist)
		# the front (door) faces the well
		var dx := cx - px
		var dz := cz - pz
		var r := (1 if dx > 0 else 3) if absi(dx) > absi(dz) else (2 if dz > 0 else 0)
		var p := {"type": type, "x": px, "z": pz, "r": r}
		var fs := foot(p)
		if not _free(taken, px, pz, fs.x, fs.y):
			continue
		var lo := 999
		var hi := -999
		var wet := false
		for z in range(pz, pz + fs.y):
			for x in range(px, px + fs.x):
				var h := _h(hmap, x, z)
				lo = mini(lo, h)
				hi = maxi(hi, h)
				if h <= SEA:
					wet = true
		if wet or hi - lo > 3 or absi(_h(hmap, px + (fs.x >> 1), pz + (fs.y >> 1)) - h0) > 7:
			continue
		p.y = roundi((lo + hi) / 2.0) if type == "farm" else hi
		p.i = pieces.size()
		pieces.append(p)
		taken.append(Rect2i(px, pz, fs.x, fs.y))
		n += 1
		# a path from the door to the plaza
		var wd: Vector2i = PIECES[type]
		var door := rot(p, 4, -1) if type == "farm" else rot(p, wd.x >> 1, -1)
		paths.append([door.x, door.y, cx, cz])
	if n < 3:
		return {}
	# lamp posts beside the longer paths
	for path: Array in paths:
		var ax: int = path[0]
		var az: int = path[1]
		var bx: int = path[2]
		var bz: int = path[3]
		if absi(bx - ax) + absi(bz - az) < 9:
			continue
		var lx := roundi(ax + (bx - ax) * 0.5) + 1
		var lz := roundi(az + (bz - az) * 0.5) + 1
		if _free(taken, lx, lz, 1, 1) and _h(hmap, lx, lz) > SEA:
			pieces.append({"type": "lamp", "x": lx, "z": lz, "r": 0, "y": _h(hmap, lx, lz), "i": pieces.size()})
			taken.append(Rect2i(lx, lz, 1, 1))
	# every ground height the builder will ask for, so building only reads (and threads share it)
	for path: Array in paths:
		_walk_path(path, func(x: int, z: int) -> void: _h(hmap, x, z))
	for p: Dictionary in pieces:
		var wd: Vector2i = PIECES[p.type]
		for lz in range(-1, wd.y + 1):
			for lx in range(-1, wd.x + 1):
				var q := rot(p, lx, lz)
				_h(hmap, q.x, q.y)
	return v


## footprints keep two blocks apart
static func _free(taken: Array[Rect2i], x0: int, z0: int, w: int, d: int) -> bool:
	for t in taken:
		if not (x0 + w + 2 <= t.position.x or t.position.x + t.size.x + 2 <= x0 or z0 + d + 2 <= t.position.y or t.position.y + t.size.y + 2 <= z0):
			return false
	return true


func _h(hmap: Dictionary, x: int, z: int) -> int:
	var k := Vector2i(x, z)
	var h = hmap.get(k)
	if h == null:
		h = gen.surface_height(x, z)
		hmap[k] = h
	return h


## ground height for building: from the village's height map (read only), else computed
func _vh(v: Dictionary, x: int, z: int) -> int:
	var h = (v.hmap as Dictionary).get(Vector2i(x, z))
	return int(h) if h != null else gen.surface_height(x, z)


## calls f(x, z) for every cell of a path (two wide, an L from the door to the plaza)
static func _walk_path(path: Array, f: Callable) -> void:
	var ax: int = path[0]
	var az: int = path[1]
	var bx: int = path[2]
	var bz: int = path[3]
	var along_x := absi(bx - ax) >= absi(bz - az)
	var sx := signi(bx - ax)
	var sz := signi(bz - az)
	var x := ax
	var z := az
	while x != bx:
		for w in 2:
			f.call(x + (0 if along_x else w), z + (w if along_x else 0))
		x += sx
	while z != bz:
		for w in 2:
			f.call(x + (0 if along_x else w), z + (w if along_x else 0))
		z += sz


## villages whose area reaches the box [x0, x1) × [z0, z1). peek: only villages already laid out
func villages_near(x0: float, z0: float, x1: float, z1: float, peek := false) -> Array:
	var out := []
	for rz in range(floori((z0 - VILLAGE_REACH) / VILLAGE_REGION), floori((z1 + VILLAGE_REACH) / VILLAGE_REGION) + 1):
		for rx in range(floori((x0 - VILLAGE_REACH) / VILLAGE_REGION), floori((x1 + VILLAGE_REACH) / VILLAGE_REGION) + 1):
			var v := village_at(rx, rz, peek)
			if v.is_empty():
				continue
			var vx: int = v.x
			var vz: int = v.z
			if vx + VILLAGE_REACH > x0 and vx - VILLAGE_REACH < x1 and vz + VILLAGE_REACH > z0 and vz - VILLAGE_REACH < z1:
				out.append(v)
	return out


## true if (x, z) is inside one of these villages' tree-free circles
static func in_village(villages: Array, x: int, z: int) -> bool:
	for v: Dictionary in villages:
		var dx := x - int(v.x)
		var dz := z - int(v.z)
		if dx * dx + dz * dz < VILLAGE_RADIUS * VILLAGE_RADIUS:
			return true
	return false


## the nearest village centre to (x, z) within max_dist blocks, or {} (lays out villages as it looks)
func nearest_village(x: float, z: float, max_dist := 3000.0) -> Dictionary:
	var best := {}
	var best_d := max_dist
	var rx0 := floori(x / VILLAGE_REGION)
	var rz0 := floori(z / VILLAGE_REGION)
	var rings := ceili(max_dist / VILLAGE_REGION) + 1
	for ring in rings + 1:
		# a village in ring k is at least (k - 1) regions away: stop once nothing nearer can turn up
		if not best.is_empty() and (ring - 1) * VILLAGE_REGION > best_d:
			break
		for rz in range(rz0 - ring, rz0 + ring + 1):
			for rx in range(rx0 - ring, rx0 + ring + 1):
				if maxi(absi(rx - rx0), absi(rz - rz0)) != ring:
					continue
				var v := village_at(rx, rz)
				if v.is_empty():
					continue
				var d := Vector2(float(v.x) - x, float(v.z) - z).length()
				if d < best_d:
					best_d = d
					best = v
	return best


## who moved into a village since, from world/towns.gd: village id -> [resident]. (Main thread only, like residents())
var newcomers := {}

## residents of a village: one per house, with a profession from their building
## [{prof, x, z, y, vi}] (x, z: where they start, two steps in front of their door)
func residents(v: Dictionary) -> Array:
	var out := []
	for p: Dictionary in v.pieces:
		var type: String = p.type
		if not type in ["house", "bighouse", "smithy"]:
			continue
		var prof: String = "smith" if type == "smithy" else ("builder" if type == "bighouse" else \
			["farmer", "shepherd", "butcher", "farmer"][int(_hf(int(p.x), 35, int(p.z), 505) * 4.0)])
		var wd: Vector2i = PIECES[type]
		var at := rot(p, wd.x >> 1, -2)
		out.append({"prof": prof, "x": at.x + 0.5, "z": at.y + 0.5, "y": int(p.y) + 1, "vi": int(p.i)})
	out.append_array(newcomers.get(String(v.id), []))
	return out


# ───────────────────────── scattered structures ─────────────────────────

## the structure of a cell, or {} (cached): {type: ruin | dwell | temple | tower | dungeon, x, z, y, hmap}
func structure_at(gx: int, gz: int) -> Dictionary:
	var key := Vector2i(gx, gz)
	_mutex.lock()
	var known := _structs.has(key)
	var st: Dictionary = _structs.get(key, {})
	_mutex.unlock()
	if known:
		return st
	st = _make_structure(gx, gz)
	_mutex.lock()
	if _structs.has(key):
		st = _structs[key]
	else:
		_structs[key] = st
	_mutex.unlock()
	return st


func _make_structure(gx: int, gz: int) -> Dictionary:
	var r := _hf(gx, 41, gz, 601)
	if r >= 0.32:
		return {}
	var x := gx * STRUCT_CELL + 20 + int(_hf(gx, 42, gz, 602) * (STRUCT_CELL - 40))
	var z := gz * STRUCT_CELL + 20 + int(_hf(gx, 43, gz, 603) * (STRUCT_CELL - 40))
	# keep clear of villages
	for v: Dictionary in villages_near(x - 40, z - 40, x + 40, z + 40):
		if Vector2(float(v.x) - x, float(v.z) - z).length() < 70.0:
			return {}
	var c := gen.column_info(x, z)
	var h := int(c.x)
	var biome := int(c.y)
	var st := {}
	if biome == WorldGen.BIOME_DESERT and h > SEA:
		st = {"type": "temple" if r < 0.12 else "dwell", "x": x, "z": z, "y": h}
	elif h > SEA and h < CH - 16 and biome in [WorldGen.BIOME_PLAINS, WorldGen.BIOME_FOREST, WorldGen.BIOME_BIRCH, WorldGen.BIOME_TAIGA, WorldGen.BIOME_SNOWY]:
		st = {"type": "tower" if r < 0.14 else "ruin", "x": x, "z": z, "y": h}
	elif biome == WorldGen.BIOME_MOUNTAINS and h < CH - 16:
		st = {"type": "tower", "x": x, "z": z, "y": h}
	if r > 0.24 and h > 20 and gen.gen_version < 2:
		# the world is twice as deep as the web version's: dungeons hide anywhere from y 9 to ~39
		# (gen 2 has the Barrows instead)
		st = {"type": "dungeon", "x": x, "z": z, "y": 9 + int(_hf(gx, 44, gz, 604) * mini(30, h - 14))}
	if gen.gen_version >= 2 and not st.is_empty():
		# gen 2: keep ruins and towers off a Barrow's sign and shaft
		for b: Dictionary in barrows.barrows_near(x - 40, z - 40, x + 40, z + 40):
			if Vector2(float(b.x) - x, float(b.z) - z).length() < 60.0:
				return {}
	if gen.gen_version >= 3 and not st.is_empty():
		# gen 3: and off a Hollow's pool, trees and shaft head
		for hw: Dictionary in hollows.hollows_near(x - 50, z - 50, x + 50, z + 50):
			if Vector2(float(hw.x) - x, float(hw.z) - z).length() < 60.0:
				return {}
	if st.is_empty():
		return {}
	# ground heights over the footprint (the temple is the widest: 15 × 15)
	var hmap := {}
	if st.type != "dungeon":
		for dz in range(-8, 9):
			for dx in range(-8, 9):
				hmap[Vector2i(dx, dz)] = gen.surface_height(x + dx, z + dz)
	st.hmap = hmap
	return st


# ───────────────────────── building into a chunk ─────────────────────────

## the chunk's blocks as a canvas in world coordinates; writes outside the chunk are dropped
class Canvas:
	var x0 := 0
	var z0 := 0
	var b: PackedByteArray
	var m: PackedByteArray

	func inside(x: int, y: int, z: int) -> bool:
		return x >= x0 and x < x0 + CS and z >= z0 and z < z0 + CS and y >= 0 and y < CH

	func put(x: int, y: int, z: int, id: int, mt := 0) -> void:
		if x < x0 or x >= x0 + CS or z < z0 or z >= z0 + CS or y < 0 or y >= CH:
			return
		var i := (x - x0) + (z - z0) * CS + y * AREA
		b[i] = id
		m[i] = mt

	## the block at a cell inside the chunk, -1 outside
	func at(x: int, y: int, z: int) -> int:
		if x < x0 or x >= x0 + CS or z < z0 or z >= z0 + CS or y < 0 or y >= CH:
			return -1
		return b[(x - x0) + (z - z0) * CS + y * AREA]

	## the column (x, z) is within m blocks of the chunk
	func near(x: int, z: int, mg: int) -> bool:
		return x >= x0 - mg and x < x0 + CS + mg and z >= z0 - mg and z < z0 + CS + mg


## draws every village and scattered structure that reaches chunk (cx, cz) into its block and meta arrays
func build(cx: int, cz: int, b: PackedByteArray, meta: PackedByteArray) -> void:
	var c := Canvas.new()
	c.x0 = cx * CS
	c.z0 = cz * CS
	c.b = b
	c.m = meta
	for v: Dictionary in villages_near(c.x0, c.z0, c.x0 + CS, c.z0 + CS):
		_build_village(v, c)
	# one scattered structure per cell at most
	for gz in range(floori(float(c.z0 - STRUCT_REACH) / STRUCT_CELL), floori(float(c.z0 + CS + STRUCT_REACH) / STRUCT_CELL) + 1):
		for gx in range(floori(float(c.x0 - STRUCT_REACH) / STRUCT_CELL), floori(float(c.x0 + CS + STRUCT_REACH) / STRUCT_CELL) + 1):
			var st := structure_at(gx, gz)
			if st.is_empty():
				continue
			var sx: int = st.x
			var sz: int = st.z
			if sx + STRUCT_REACH > c.x0 and sx - STRUCT_REACH < c.x0 + CS and sz + STRUCT_REACH > c.z0 and sz - STRUCT_REACH < c.z0 + CS:
				_build_scattered(st, c)
	if gen.gen_version >= 2:
		for bw: Dictionary in barrows.barrows_near(c.x0, c.z0, c.x0 + CS, c.z0 + CS):
			barrows.build(bw, c)
	if gen.gen_version >= 3:
		for hw: Dictionary in hollows.hollows_near(c.x0, c.z0, c.x0 + CS, c.z0 + CS):
			hollows.build(hw, c)
	if gen.gen_version >= 4:
		for nw: Dictionary in noonwells.wells_near(c.x0, c.z0, c.x0 + CS, c.z0 + CS):
			noonwells.build(nw, c)
		for ring in rings.near(c.x0, c.z0, c.x0 + CS, c.z0 + CS): rings.build(ring, c)


func _build_village(v: Dictionary, c: Canvas) -> void:
	var S: Dictionary = STYLES[v.style]
	var sand: bool = v.style == "sand"
	var path_id := SANDSTONE if sand else PATH
	# paths first, so buildings sit on top of them
	for path: Array in v.paths:
		_walk_path(path, func(px: int, pz: int) -> void:
			if not c.near(px, pz, 0):
				return
			var h := _vh(v, px, pz)
			if h <= SEA:
				return
			var top := c.at(px, h, pz)
			if top == GRASS or top == DIRT or top == SNOW_GRASS or top == SAND or top == GRAVEL:
				c.put(px, h, pz, path_id)
			var above := c.at(px, h + 1, pz)
			if above > 0 and _cross[above] == 1:
				c.put(px, h + 1, pz, AIR))
	for p: Dictionary in v.pieces:
		var fs := foot(p)
		if not c.near(int(p.x), int(p.z), maxi(fs.x, fs.y) + 2):
			continue
		_build_piece(v, p, S, sand, c)


func _build_piece(v: Dictionary, p: Dictionary, S: Dictionary, sand: bool, c: Canvas) -> void:
	var type: String = p.type
	var wd: Vector2i = PIECES[type]
	var w := wd.x
	var d := wd.y
	var py: int = p.y
	var farm := type == "farm"
	var lamp := type == "lamp"
	# level the site: foundation down to the ground, air above, soft steps round the edge
	var fill: int = DIRT if farm else int(S.base)
	var clear_h := 2 if farm or lamp else 7
	for lz in range(-1, d + 1):
		for lx in range(-1, w + 1):
			var edge := lx < 0 or lz < 0 or lx >= w or lz >= d
			if edge and lamp:
				continue
			var q := rot(p, lx, lz)
			if not c.near(q.x, q.y, 0):
				continue
			var g := _vh(v, q.x, q.y)
			if not edge:
				for y in range(mini(g, py - 1), py):
					c.put(q.x, y, q.y, fill)
			for y in range(py + 1, py + clear_h + 1):
				var cur := c.at(q.x, y, q.y)
				if not edge or y > py + 2 or (cur > 0 and _cross[cur] == 0):
					c.put(q.x, y, q.y, AIR)
			if edge and g < py:
				var t0 := c.at(q.x, g, q.y)
				var top_id := t0 if t0 == SNOW_GRASS or t0 == SAND else (SAND if sand else GRASS)
				for y in range(g + 1, py + 1):
					c.put(q.x, y, q.y, top_id if y == py else DIRT)
	var face := front_facing(int(p.r))
	var back := (face + 2) % 4
	match type:
		"well":
			# a plaza ring, a knee-high stone rim round a deep shaft of water, four posts and a little roof
			for lz in 5:
				for lx in 5:
					var ring := lx == 0 or lz == 0 or lx == 4 or lz == 4
					if ring:
						_L(c, p, lx, 0, lz, SANDSTONE if sand else PATH)
					elif lx == 2 and lz == 2:
						for k in range(0, -4, -1):
							_L(c, p, lx, k, lz, WATER)
						_L(c, p, lx, -4, lz, S.base)
					else:
						_L(c, p, lx, 0, lz, S.base)
						_L(c, p, lx, 1, lz, S.base)
			# posts on the plaza corners hold up an open roof, so the well stays in view
			for o in [Vector2i(0, 0), Vector2i(4, 0), Vector2i(0, 4), Vector2i(4, 4)]:
				for k in range(1, 4):
					_L(c, p, o.x, k, o.y, S.post)
			for lz in 5:
				for lx in 5:
					if lx == 0 or lz == 0 or lx == 4 or lz == 4:
						_L(c, p, lx, 4, lz, S.slab)
			# a full block in the middle of the roof, so the lantern sits on it instead of floating over a slab
			_L(c, p, 2, 4, 2, S.roof)
			_L(c, p, 2, 5, 2, LANTERN)
		"lamp":
			_L(c, p, 0, 1, 0, S.post)
			_L(c, p, 0, 2, 0, S.post)
			_L(c, p, 0, 3, 0, LANTERN)
		"farm":
			for lz in 7:
				for lx in 9:
					if lx == 0 or lz == 0 or lx == 8 or lz == 6:
						_L(c, p, lx, 0, lz, S.post)
					elif lz == 3:
						_L(c, p, lx, 0, lz, WATER)
						_L(c, p, lx, -1, lz, S.base)
					else:
						_L(c, p, lx, 0, lz, FARMLAND)
						_L(c, p, lx, -1, lz, DIRT)
						var q := rot(p, lx, lz)
						_L(c, p, lx, 1, lz, WHEAT, int(_hf(q.x, 36, q.y, 506) * 8.0))
			_L(c, p, 4, 0, 0, PATH)
		_:
			_build_house(p, S, sand, c, w, d, face, back)


## houses, the big house and the smithy: a framed box with windows, a door, a stepped roof and furniture
func _build_house(p: Dictionary, S: Dictionary, sand: bool, c: Canvas, w: int, d: int, face: int, back: int) -> void:
	var type: String = p.type
	var big := type != "house"
	var smithy := type == "smithy"
	var wall: int = S.base if smithy else S.wall
	var top := 3
	for lz in d:
		for lx in w:
			var edge_x := lx == 0 or lx == w - 1
			var edge_z := lz == 0 or lz == d - 1
			_L(c, p, lx, 0, lz, S.base if edge_x or edge_z else S.floor)
			for y in range(1, top + 1):
				if not (edge_x or edge_z):
					_L(c, p, lx, y, lz, AIR)
					continue
				var id: int = S.post if edge_x and edge_z else wall
				var win_x := edge_x and not edge_z and y == 2 and ((lz == 2 or lz == d - 3) if big else lz == (d >> 1))
				var win_z := edge_z and not edge_x and y == 2 and lz == d - 1 and ((lx == 2 or lx == w - 3) if big else lx == (w >> 1))
				var win_f := lz == 0 and not edge_x and y == 2 and big and (lx == 1 or lx == w - 2)
				if win_x or win_z or win_f:
					id = S.glass
				_L(c, p, lx, y, lz, id)
	var dx := w >> 1
	var r: int = p.r
	# the door's plate sits on the outside face of the front wall (door meta: facing | 8 top half)
	_L(c, p, dx, 1, 0, DOOR, r)
	_L(c, p, dx, 2, 0, DOOR, r | DOOR_TOP)
	_L(c, p, dx, 0, -1, SANDSTONE if sand else PATH)
	# a wall torch beside the door lights the street at night (meta 1 + the direction toward its wall;
	# local +z, into the house, is world direction r)
	_L(c, p, dx - 1, 2, -1, TORCH, 1 + r)
	# roof
	if S.flat:
		for lz in range(-1, d + 1):
			for lx in range(-1, w + 1):
				_L(c, p, lx, top + 1, lz, S.slab if lx < 0 or lz < 0 or lx >= w or lz >= d else S.roof)
	else:
		var k := 0
		while k * 2 <= mini(w, d) + 1:
			var ax := -1 + k
			var bx := w - k
			var az := -1 + k
			var bz := d - k
			if ax > bx or az > bz:
				break
			for lz in range(az, bz + 1):
				for lx in range(ax, bx + 1):
					if lx == ax or lx == bx or lz == az or lz == bz:
						_L(c, p, lx, top + 1 + k, lz, S.slab)
					elif lx == ax + 1 or lx == bx - 1 or lz == az + 1 or lz == bz - 1:
						_L(c, p, lx, top + 1 + k, lz, S.roof)
			k += 1
	# furniture: things at the back face the door, things by the front wall face into the room
	_L(c, p, 1, 1, d - 2, BEDROLL, back)
	if smithy:
		_L(c, p, w - 2, 1, d - 2, FURNACE, face)
		_L(c, p, w - 3, 1, d - 2, FURNACE, face)
		_L(c, p, 1, 1, 1, CHEST, back | (LOOT_SMITH << 2))
		_L(c, p, w - 2, 1, 1, IRON_BLOCK)
		_L(c, p, w - 2, 2, 1, LANTERN)
	elif big:
		_L(c, p, w - 2, 1, d - 2, BOOKSHELF)
		_L(c, p, w - 3, 1, d - 2, BOOKSHELF)
		_L(c, p, w - 2, 2, d - 2, BOOKSHELF)
		_L(c, p, w - 2, 1, 1, TABLE, back)
		_L(c, p, 1, 1, 1, CHEST, back | (LOOT_HOUSE << 2))
		_L(c, p, w - 3, 1, 1, LANTERN)
	else:
		if _hf(int(p.x), 37, int(p.z), 507) < 0.5:
			_L(c, p, w - 2, 1, d - 2, CHEST, face | (LOOT_HOUSE << 2))
		else:
			_L(c, p, w - 2, 1, d - 2, TABLE, face)
		_L(c, p, w - 2, 1, 1, LANTERN)


## one block of a piece at local (lx, ly, lz) (ly from the piece's floor)
func _L(c: Canvas, p: Dictionary, lx: int, ly: int, lz: int, id: int, mt := 0) -> void:
	var q := rot(p, lx, lz)
	c.put(q.x, int(p.y) + ly, q.y, id, mt)


func _sh(st: Dictionary, dx: int, dz: int) -> int:
	var h = (st.hmap as Dictionary).get(Vector2i(dx, dz))
	return int(h) if h != null else gen.surface_height(int(st.x) + dx, int(st.z) + dz)


func _build_scattered(st: Dictionary, c: Canvas) -> void:
	var x: int = st.x
	var z: int = st.z
	var y: int = st.y
	match String(st.type):
		"ruin":
			# broken walls of an old cottage, overgrown with moss, a chest under the rubble
			for dz in range(-3, 4):
				for dx in range(-3, 4):
					var g := _sh(st, dx, dz)
					if absi(dx) != 3 and absi(dz) != 3:
						if _hf(x + dx, 1, z + dz, 611) < 0.5:
							c.put(x + dx, g, z + dz, MOSSY_COBBLE if _hf(x + dx, 2, z + dz, 611) < 0.5 else COBBLE)
						continue
					var tall := int(_hf(x + dx, 3, z + dz, 611) * 4.0)
					for k in tall + 1:
						c.put(x + dx, g + k, z + dz, MOSSY_COBBLE if _hf(x + dx, 4 + k, z + dz, 611) < 0.45 else COBBLE)
			c.put(x, _sh(st, 0, 0), z, CHEST, LOOT_RUIN << 2)
		"dwell":
			# a sandstone well-house: a cross of water under a slab roof on four corner pillars
			for dz in range(-2, 3):
				for dx in range(-2, 3):
					var inner := absi(dx) <= 1 and absi(dz) <= 1
					var cross := inner and (dx == 0 or dz == 0)
					var corner := absi(dx) == 2 and absi(dz) == 2
					c.put(x + dx, y, z + dz, WATER if cross else SANDSTONE)
					if cross:
						c.put(x + dx, y - 1, z + dz, WATER)
						c.put(x + dx, y - 2, z + dz, SANDSTONE)
					for k in range(1, 4):
						c.put(x + dx, y + k, z + dz, AIR)
					if corner:
						c.put(x + dx, y + 1, z + dz, SANDSTONE)
						c.put(x + dx, y + 2, z + dz, SANDSTONE)
					c.put(x + dx, y + 3, z + dz, SANDSTONE_SLAB)
		"temple":
			# a stepped sandstone pyramid with a treasure room in its heart
			var base := y
			for k in 7:
				var r := 7 - k
				for dz in range(-r, r + 1):
					for dx in range(-r, r + 1):
						var shell := absi(dx) == r or absi(dz) == r or k == 6
						if k == 0:
							for yy in range(_sh(st, dx, dz), base):
								c.put(x + dx, yy, z + dz, SANDSTONE)
						var id := AIR
						if shell or k == 0:
							id = STONEBRICK if k % 3 == 2 and shell else SANDSTONE
						c.put(x + dx, base + k, z + dz, id)
			for k in range(1, 3):
				c.put(x, base + k, z - 7, AIR)      # entrance
			for dz in range(-6, -1):
				c.put(x, base + 1, z + dz, AIR)
				c.put(x, base + 2, z + dz, AIR)
			# both chests face the corridor you come in by (north)
			c.put(x - 1, base + 1, z, CHEST, 2 | (LOOT_TEMPLE << 2))
			c.put(x + 1, base + 1, z, CHEST, 2 | (LOOT_TEMPLE << 2))
			c.put(x, base + 1, z + 1, GOLD_BLOCK)
			c.put(x, base + 3, z, LANTERN)
		"tower":
			# a ruined cobblestone watchtower with a ladder up to a lookout
			var g := mini(mini(_sh(st, 0, 0), _sh(st, 2, 2)), mini(mini(_sh(st, -2, -2), _sh(st, 2, -2)), _sh(st, -2, 2)))
			var top := mini(CH - 3, g + 10)
			for yy in range(g - 1, top + 1):
				for dz in range(-2, 3):
					for dx in range(-2, 3):
						if absi(dx) == 2 or absi(dz) == 2:
							if yy < top - 1 or _hf(x + dx, yy, z + dz, 611) < 0.6:
								c.put(x + dx, yy, z + dz, MOSSY_COBBLE if _hf(x + dx, yy + 50, z + dz, 611) < 0.3 else COBBLE)
						else:
							c.put(x + dx, yy, z + dz, PLANKS if yy == g - 1 or yy == top - 2 else AIR)
			# the ladder hangs on the north side of the south wall (ladder meta = facing away from its wall)
			for yy in range(g, top - 1):
				c.put(x, yy, z + 1, LADDER, 2)
			c.put(x, top - 2, z + 1, AIR)       # the hatch through the lookout floor
			c.put(x, g, z - 2, AIR)             # doorway
			c.put(x, g + 1, z - 2, AIR)
			c.put(x - 1, top - 1, z - 1, CHEST, LOOT_RUIN << 2)
			c.put(x + 1, top - 1, z - 1, TORCH)
			# and a wall torch by the door inside, so the climb isn't pitch dark
			c.put(x - 1, g + 1, z - 1, TORCH, 1 + 2)
		"dungeon":
			# a mossy room hidden underground with two chests
			for dy in range(-1, 5):
				for dz in range(-4, 5):
					for dx in range(-4, 5):
						var wall := absi(dx) == 4 or absi(dz) == 4 or dy == -1 or dy == 4
						var id := AIR
						if wall:
							id = MOSSY_COBBLE if _hf(x + dx, dy + 20, z + dz, 611) < 0.4 else COBBLE
						c.put(x + dx, y + dy, z + dz, id)
			c.put(x - 3, y, z, CHEST, 3 | (LOOT_DUNGEON << 2))
			c.put(x + 3, y, z + 1, CHEST, 1 | (LOOT_DUNGEON << 2))
			c.put(x, y + 3, z, LANTERN)
			c.put(x, y, z + 3, COBBLE_SLAB)
