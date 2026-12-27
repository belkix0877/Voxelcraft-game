class_name Noonwells
extends RefCounted
## Noonwells (world generation 4; docs/design/NOONWELL.md): square stone wells near the equator that wait for the sun to
## stand straight above them. One at most per 400 x 400 region, within BELT degrees of the equator.
##
##   surface   a flat stone roof with an eye of 3 x 3 in its middle, and a stone ring standing over it like a sun
##   well      7 x 7 and DEPTH deep, open to the sky through the eye. In its north and south walls dark dots are set where
##             the noon light reaches down to 8, 5, 4, 3 and 2 days before it lies on the middle stone (one dot): so many
##             days, so many dots. They are worked out for each well from the sun it really has (Seasons)
##   stair     the Barrows' spiral, beside it on the east, with a slit into the well at each turn
##   room      behind the west wall, sealed: NoonwellManager opens it once the middle stone sees the sun
##
## Like the other structures a Noonwell is decided from the seed and its region alone and drawn into each chunk it
## reaches, on worker threads; layouts are cached behind a Mutex and never written after they're published.

const REGION := 400
const BELT := 12.0
const REACH := 16            # no block of one is farther than this from its middle (x and z)
const HALF := 3              # the well's air: dx, dz -3 .. 3
const EYE := 1               # and the eye's: -1 .. 1
const DEPTH := 32            # air from the floor to the roof's underside
const RIM := 2               # the roof and the rim round its eye
const STAIR := 8             # the spiral's middle, this far east
const TRIES := 24
const STEEP := 5             # how much the ground may rise and fall over its footprint
# (static var, not const: jobs read these. See test_worker_tables_not_read_only)
static var COUNTS: Array[int] = [8, 5, 4, 3, 2]
const LOOT := 9              # loot.json

const AIR := 0
const SANDSTONE := 21
const LANTERN := 39
const CHEST := 40
const BASALT := 61
const SEAL := Blocks.BARROW_SEAL
const CS := 16
const SEA := 46

var _st: WeakRef             # (held weakly, as the Hollows hold it)
var st:                      # Structures
	get: return _st.get_ref()
var _mutex := Mutex.new()
var _cache := {}             # Vector2i region -> well Dictionary ({} = none)


func _init(s) -> void:
	_st = weakref(s)


# ───────────────────────── where ─────────────────────────

static func in_belt(z: float) -> bool:
	return absf(Seasons.latitude(z, 4)) <= BELT


## the well of a region, or {} (cached, thread-safe)
func well_at(rx: int, rz: int) -> Dictionary:
	if not in_belt(rz * REGION) and not in_belt((rz + 0.5) * REGION) and not in_belt((rz + 1) * REGION):
		return {}
	var key := Vector2i(rx, rz)
	_mutex.lock()
	var known := _cache.has(key)
	var w: Dictionary = _cache.get(key, {})
	_mutex.unlock()
	if known:
		return w
	w = _make(rx, rz)
	_mutex.lock()
	if _cache.has(key): w = _cache[key]
	else: _cache[key] = w
	_mutex.unlock()
	return w


## every well that reaches the box [x0, x1) x [z0, z1)
func wells_near(x0: int, z0: int, x1: int, z1: int) -> Array:
	var out := []
	for rz in range(floori(float(z0 - REACH) / REGION), floori(float(z1 + REACH) / REGION) + 1):
		for rx in range(floori(float(x0 - REACH) / REGION), floori(float(x1 + REACH) / REGION) + 1):
			var w := well_at(rx, rz)
			if not w.is_empty() and int(w.x) + REACH > x0 and int(w.x) - REACH < x1 and int(w.z) + REACH > z0 and int(w.z) - REACH < z1:
				out.append(w)
	return out


## the nearest well's middle within max_dist blocks, or {}
func nearest(x: float, z: float, max_dist: float) -> Dictionary:
	var best := {}
	var bd := max_dist
	for rz in range(floori((z - max_dist) / REGION), floori((z + max_dist) / REGION) + 1):
		for rx in range(floori((x - max_dist) / REGION), floori((x + max_dist) / REGION) + 1):
			var w := well_at(rx, rz)
			if w.is_empty(): continue
			var d := Vector2(float(w.x) - x, float(w.z) - z).length()
			if d < bd:
				bd = d
				best = w
	return best


func _r(rx: int, rz: int, k: int) -> float:
	return st._hf(rx, k, rz, 853)


func _make(rx: int, rz: int) -> Dictionary:
	var margin := REACH + 8
	for k in TRIES:
		var w := _make_at(rx, rz, rx * REGION + margin + int(_r(rx, rz, 2 * k) * (REGION - 2 * margin)),
			rz * REGION + margin + int(_r(rx, rz, 2 * k + 1) * (REGION - 2 * margin)))
		if not w.is_empty(): return w
	return {}


## a well with its middle here, or {} where the land doesn't suit it
func _make_at(rx: int, rz: int, x: int, z: int) -> Dictionary:
	if not in_belt(z): return {}
	var gen: WorldGen = st.gen
	var low := 999
	var high := 0
	for dz in [-8, 0, 8]:
		for dx in [-13, -6, 0, 6, 11]:
			var h := gen.surface_height(x + dx, z + dz)
			low = mini(low, h)
			high = maxi(high, h)
			if low <= SEA + 1 or high - low > STEEP or high > 88: return {}
	for v: Dictionary in st.villages_near(x - 110, z - 110, x + 110, z + 110):
		if Vector2(float(v.x) - x, float(v.z) - z).length() < 110.0: return {}
	for b: Dictionary in st.barrows.barrows_near(x - 70, z - 70, x + 70, z + 70):
		if Vector2(float(b.x) - x, float(b.z) - z).length() < 70.0: return {}
	for h: Dictionary in st.hollows.hollows_near(x - 70, z - 70, x + 70, z + 70):
		if Vector2(float(h.x) - x, float(h.z) - z).length() < 70.0: return {}
	# ruins and towers were there first: they never asked about wells
	var cell: int = st.STRUCT_CELL
	for gz in range(floori((z - 40.0) / cell), floori((z + 40.0) / cell) + 1):
		for gx in range(floori((x - 40.0) / cell), floori((x + 40.0) / cell) + 1):
			var s: Dictionary = st.structure_at(gx, gz)
			if not s.is_empty() and Vector2(float(s.x) - x, float(s.z) - z).length() < 40.0: return {}
	var w := {"rx": rx, "rz": rz, "x": x, "z": z, "roof": high, "y0": high - DEPTH, "low": low,
		"stair_top": gen.surface_height(x + STAIR, z), "lat": Seasons.latitude(z + 0.5, 4)}
	w["dots"] = dots(w.lat)
	return w


# ───────────────────────── the sun over it ─────────────────────────

## the noon (a day of the year and a half) at which the sun stands as straight above a place as it gets, in the north's spring;
## the other is as long before the middle of the year as this is after its beginning
static func noon_of(lat: float) -> float:
	return floorf(Seasons.YEAR / TAU * asin(clampf(lat / Seasons.TILT, -1.0, 1.0))) + 0.5


## how far the noon light moves aside for each block it falls, n days before that noon (n < 0: after it), > 0 towards the north
static func noon_slope(lat: float, n: int) -> float:
	return tan(deg_to_rad(lat - Seasons.sun_lean(noon_of(lat) - n)))


## how far down a noon light like that reaches: Vector2(z, y) of its foremost edge, from the middle of the floor. On a wall
## y > 0; on the floor y = 0 and the light lies between the wall and z
static func reaches(slope: float) -> Vector2:
	var side := -signf(slope)
	var up := (HALF + 0.5 + EYE + 0.5) / maxf(absf(slope), 0.0001) - RIM     # (past the eye's rim, from its far side)
	if up < DEPTH: return Vector2(side * (HALF + 0.5), DEPTH - up)
	return Vector2(side * (absf(slope) * (DEPTH + RIM) - EYE - 0.5), 0.0)


## the blocks with a dark dot, relative to the floor's middle (y = -1: in the floor)
static func dots(lat: float) -> Array[Vector3i]:
	var out: Array[Vector3i] = [Vector3i(0, -1, 0)]
	for before: int in [1, -1]:              # the light comes down one wall before the day and goes up the other after it
		var free := HALF                     # the outermost row on the floor that has no dots yet
		for n: int in COUNTS:
			var at := reaches(noon_slope(lat, n * before))
			var side := int(signf(at.x))
			var rows: Array = {8: [[-3, -1, 1, 3], [-3, -1, 1, 3]], 5: [[-1, 1], [-2, 0, 2]], 4: [[-3, -1, 1, 3]], 3: [[-2, 0, 2]], 2: [[-1, 1]]}[n]
			if at.y > 0.0:
				for i in rows.size():
					for x: int in rows[i]: out.append(Vector3i(x, mini(ceili(at.y - 0.3) + i * (2 if n == 8 else 1), DEPTH - 1), side * (HALF + 1)))
			else:
				free = mini(free, ceili(absf(at.x) - 0.1))
				for x: int in (rows[0] if rows.size() == 1 else [-3, -2, 0, 2, 3]): out.append(Vector3i(x, -1, side * maxi(free, 1)))
				free -= 1
	return out


# ───────────────────────── drawing ─────────────────────────

static func _fill(c, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, id: int) -> void:
	for y in range(y0, y1 + 1):
		for z in range(maxi(z0, c.z0), mini(z1, c.z0 + CS - 1) + 1):
			for x in range(maxi(x0, c.x0), mini(x1, c.x0 + CS - 1) + 1):
				c.put(x, y, z, id)


## the sealed door: 3 wide, 3 high, 3 deep, from the well's west wall into the room
static func door(w: Dictionary) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for dx in range(HALF + 1, HALF + 4):
		for y in 3:
			for dz in range(-1, 2):
				out.append(Vector3i(int(w.x) - dx, int(w.y0) + y, int(w.z) + dz))
	return out


func build(w: Dictionary, c) -> void:
	var x: int = w.x
	var z: int = w.z
	if not c.near(x, z, REACH): return
	var y0: int = w.y0
	var roof: int = w.roof
	var out := HALF + 2
	# the trees over it are gone, the ground under its edges is filled
	_fill(c, x - 7, int(w.low), z - 8, x + STAIR + 3, roof + 14, z + 7, AIR)
	for gz in range(maxi(z - 8, c.z0), mini(z + 7, c.z0 + CS - 1) + 1):
		for gx in range(maxi(x - 7, c.x0), mini(x + STAIR + 3, c.x0 + CS - 1) + 1):
			var gy: int = st.gen.surface_height(gx, gz)
			if gy > int(w.low):
				var top := SANDSTONE if st._hf(gx, 5, gz, 857) < 0.3 else _ground(gx, gz)
				_fill(c, gx, int(w.low), gz, gx, gy - 2, gz, 2)
				c.put(gx, gy - 1, gz, top)
	# the well: walls two thick, air, the floor, the roof and its eye with a low rim
	_fill(c, x - out, y0 - 2, z - out, x + out, roof, z + out, SANDSTONE)
	_fill(c, x - HALF, y0, z - HALF, x + HALF, roof - 1, z + HALF, AIR)
	_fill(c, x - EYE - 1, roof + 1, z - EYE - 1, x + EYE + 1, roof + 1, z + EYE + 1, SANDSTONE)
	_fill(c, x - EYE, roof, z - EYE, x + EYE, roof + 1, z + EYE, AIR)
	for d: Vector3i in w.dots: c.put(x + d.x, y0 + d.y, z + d.z, BASALT)
	_build_room(x, y0, z, c)
	_build_stair(w, c)
	_build_ring(w, c)


func _ground(x: int, z: int) -> int:
	return 5 if int(st.gen.column_info(x, z).y) == WorldGen.BIOME_DESERT else 1


## 5 x 5 and 4 high, wrapped in the seal so that nobody digs his way in
func _build_room(x: int, y0: int, z: int, c) -> void:
	var a := x - HALF - 10         # the seal's far side .. its near side, just behind the well's inner wall
	var b := x - HALF - 2
	_fill(c, a, y0 - 2, z - 4, b, y0 + 5, z + 4, SEAL)
	_fill(c, a + 1, y0 - 1, z - 3, b - 1, y0 + 4, z + 3, SANDSTONE)
	_fill(c, a + 2, y0, z - 2, b - 2, y0 + 3, z + 2, AIR)
	for d: Vector3i in door({"x": x, "y0": y0, "z": z}): c.put(d.x, d.y, d.z, SEAL)
	# a sun on the far wall: a lantern with its rays round it; the chest under it
	for r: Vector2i in [Vector2i(-2, 1), Vector2i(-1, 3), Vector2i(1, 3), Vector2i(2, 1), Vector2i(-2, 3), Vector2i(2, 3)]:
		c.put(a + 1, y0 + r.y, z + r.x, BASALT)
	c.put(a + 1, y0 + 2, z, LANTERN)
	for dz: int in [-2, 2]: c.put(b - 1, y0 + 3, z + dz, LANTERN)
	c.put(a + 2, y0, z, CHEST, 3 | (LOOT << 2))


## the spiral, turned so that its lowest step stands beside the way out (as the Hollows' does)
func _build_stair(w: Dictionary, c) -> void:
	var sx := int(w.x) + STAIR
	var z: int = w.z
	var top: int = w.stair_top
	var y0: int = w.y0
	st.barrows._spiral(c, sx, z, top, y0, 0, y0 - 1, top - 1, 7, 6, Barrows.RING.find(Vector2i(-1, 0)))
	# its shaft is of the well's stone
	for y in range(y0 - 1, top):
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if absi(dx) == 2 or absi(dz) == 2: c.put(sx + dx, y, z + dz, SANDSTONE)
	# the way out at its foot, and a slit at each turn, at the height of your eyes
	_fill(c, int(w.x) + HALF + 1, y0, z, sx - 2, y0 + 1, z + 1, AIR)
	for y in slits(w): _fill(c, int(w.x) + HALF + 1, y, z, sx - 2, y, z, AIR)


## the stair passes the well's side every fourth block
static func slits(w: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var y := int(w.y0) + 5
	while y < mini(int(w.stair_top), int(w.roof)) - 1:
		out.append(y)
		y += 4
	return out


func _build_ring(w: Dictionary, c) -> void:
	var x: int = w.x
	var z := int(w.z) - HALF - 4
	var y: int = int(w.roof) + 6
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var r := Vector2(dx, dy).length()
			if r >= 4.6 and r < 6.2: c.put(x + dx, y + dy, z, SANDSTONE)
	for p: Vector2i in [Vector2i(0, 5), Vector2i(-5, 0), Vector2i(5, 0)]: c.put(x + p.x, y + p.y, z, LANTERN)
	# it stands on the ground whatever that does
	for dx in range(-2, 3): _fill(c, x + dx, int(w.low) - 1, z, x + dx, y - 6, z, SANDSTONE)
