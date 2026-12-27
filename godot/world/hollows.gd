class_name Hollows
extends RefCounted
## Drowned Hollows (world generation 3): the Mire Warden's flooded hall (docs/design/MIRE-WARDEN.md). One at most
## per 320 x 320 region of the Overworld, under low, flat land: plains, forest, birch or taiga a little above the sea.
##
##   surface   a ring of dead trees round a dark pool, and a mossy shaft head with a lantern
##   shaft     a spiral stair (the Barrows' own) down to the chamber's floor level
##   U-bend    from the stair's foot a short landing, then a flooded well 5 deep, a flooded tunnel that passes under the
##             chamber's wall, and a dry ladder up through the chamber's floor: you arrive wet, and no water can pour
##             in (water doesn't climb, and the well's surface is level with nothing open)
##   chamber   R = 14 (29 across), CHAMBER_H = 18 blocks of air, eight 3 x 3 mossy pillars in a ring, rubble piles,
##             a lantern set in every second pillar. The wall is 3 thick and Drowned Seal (unbreakable); over the highest water line
##             (WATER_H) its innermost block is mossy stone, too shallow a hole to hide in; the inner face carries a band at each of the three
##             tide lines. The floor is gravel, clay and mossy cobble over stone.
##
## The water itself isn't part of the blocks: the chamber is dry until the fight, when the Tide (world/tide.gd) holds
## it with hold(chamber_centre(h), R, WATER_H) and raises it a stage at a time.
##
## Like the Barrows, a Hollow is decided from the seed and its region alone and drawn into each chunk it reaches
## (REACH blocks from its centre), on worker threads; layouts are cached behind a Mutex and never written after
## they're published. Only gen 3 worlds get them, so gen 1 and gen 2 worlds generate exactly as before.

const REGION := 320
const R := 14                 # the chamber's air: dx^2 + dz^2 <= R^2
const WALL := 3               # wall thickness
const CHAMBER_H := 18         # air from y0 to y0 + 17
const ROOF := 3
const WATER_H := 9            # three tide stages of 3 layers
const STAGE := 3
const COVER := 5              # ground left over the roof at the lowest point of the footprint
const REACH := 36             # no block of a Hollow is farther than this from its centre (x and z)
const STAIR_U := 24           # the spiral's centre, out from the chamber's centre along the entry direction
const PILLAR_RING := 9
const MARSH := 10             # how far from the pool the ground is mud and dead trees
const DRY := 45               # no desert this near the hall's middle
const MIN_Y0 := 14
# (static var, not const: jobs read these. See test_worker_tables_not_read_only)
static var GREEN := [WorldGen.BIOME_PLAINS, WorldGen.BIOME_FOREST, WorldGen.BIOME_BIRCH, WorldGen.BIOME_TAIGA]
const CHANCE := 1.0             # every region with room for one has one
const TRIES := 16             # spots a region tries before it goes without: one alone found room in 1 region of 60

static var DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const LADDER_FACING := {Vector2i(1, 0): 1, Vector2i(0, 1): 2, Vector2i(-1, 0): 3, Vector2i(0, -1): 0}

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const COBBLE := 4
const WATER := 6
const GRAVEL := 17
const STONEBRICK := 22
const PINE_LOG := 27
const DEAD_BUSH := 34
const LANTERN := 39
const CLAY := 42
const MOSSY_COBBLE := 53
const LADDER := 62
const SEAL := Blocks.DROWNED_SEAL
const CS := 16
const CH := 128
const SEA := 46

var _st: WeakRef            # (held weakly: the two refer to each other, and Godot would never free either)
var st:                     # Structures
	get: return _st.get_ref()
var _mutex := Mutex.new()
var _cache := {}            # Vector2i region -> Hollow Dictionary ({} = none)


func _init(s) -> void:
	_st = weakref(s)


func _r(rx: int, rz: int, k: int) -> float:
	return st._hf(rx, k, rz, 811)


# ───────────────────────── where ─────────────────────────

## the Hollow of a region, or {} (cached, thread-safe)
func hollow_at(rx: int, rz: int) -> Dictionary:
	var key := Vector2i(rx, rz)
	_mutex.lock()
	var known := _cache.has(key)
	var h: Dictionary = _cache.get(key, {})
	_mutex.unlock()
	if known:
		return h
	h = _make(rx, rz)
	_mutex.lock()
	if _cache.has(key):
		h = _cache[key]
	else:
		_cache[key] = h
	_mutex.unlock()
	return h


## every Hollow that reaches the box [x0, x1) x [z0, z1)
func hollows_near(x0: int, z0: int, x1: int, z1: int) -> Array:
	var out := []
	for rz in range(floori(float(z0 - REACH) / REGION), floori(float(z1 + REACH) / REGION) + 1):
		for rx in range(floori(float(x0 - REACH) / REGION), floori(float(x1 + REACH) / REGION) + 1):
			var h := hollow_at(rx, rz)
			if h.is_empty():
				continue
			if int(h.x) + REACH > x0 and int(h.x) - REACH < x1 and int(h.z) + REACH > z0 and int(h.z) - REACH < z1:
				out.append(h)
	return out


## the nearest Hollow's centre within max_dist blocks, or {} (for the Mire Chart and the map maker, later)
## (skip: "rx,rz" -> true, the ones to leave out)
func nearest(x: float, z: float, max_dist := 1200.0, skip := {}) -> Dictionary:
	var best := {}
	var bd := max_dist
	var rx0 := floori((x - max_dist) / REGION)
	var rz0 := floori((z - max_dist) / REGION)
	for rz in range(rz0, floori((z + max_dist) / REGION) + 1):
		for rx in range(rx0, floori((x + max_dist) / REGION) + 1):
			var h := hollow_at(rx, rz)
			if h.is_empty() or skip.has("%d,%d" % [rx, rz]):
				continue
			var d := Vector2(float(h.x) - x, float(h.z) - z).length()
			if d < bd:
				bd = d
				best = h
	return best


## the cell the Tide holds: the middle of the chamber's lowest layer of air
static func chamber_centre(h: Dictionary) -> Vector3i:
	return Vector3i(int(h.x), int(h.y0), int(h.z))


## is a block inside a Hollow's chamber air (for the fight: the arena, the boss bar, leaving)?
static func in_chamber(h: Dictionary, p: Vector3i) -> bool:
	var dx := p.x - int(h.x)
	var dz := p.z - int(h.z)
	return dx * dx + dz * dz <= R * R and p.y >= int(h.y0) and p.y < int(h.y0) + CHAMBER_H


## the middle column of pillar k (0..7)
static func pillar(h: Dictionary, k: int) -> Vector2i:
	var a := TAU * float(k) / 8.0 + PI / 8.0
	return Vector2i(int(h.x) + roundi(cos(a) * PILLAR_RING), int(h.z) + roundi(sin(a) * PILLAR_RING))


## is this column part of one of the hall's pillars?
static func in_pillar(h: Dictionary, x: int, z: int) -> bool:
	for k in 8:
		var p := pillar(h, k)
		if absi(x - p.x) <= 1 and absi(z - p.y) <= 1:
			return true
	return false


func _make(rx: int, rz: int) -> Dictionary:
	if _r(rx, rz, 1) >= CHANCE:
		return {}
	var margin := REACH + 8
	for k in TRIES:
		var h := _make_at(rx, rz, rx * REGION + margin + int(_r(rx, rz, 100 + 2 * k) * (REGION - 2 * margin)),
			rz * REGION + margin + int(_r(rx, rz, 101 + 2 * k) * (REGION - 2 * margin)))
		if not h.is_empty():
			return h
	return {}


## a Hollow centred here, or {} where the land doesn't suit it
func _make_at(rx: int, rz: int, x: int, z: int) -> Dictionary:
	var gen: WorldGen = st.gen
	var ci := gen.column_info(x, z)
	var top := int(ci.x)
	var biome := int(ci.y)
	if not biome in GREEN:
		return {}
	if top < SEA + 2 or top > SEA + 18:
		return {}
	var dir: Vector2i = DIRS[int(_r(rx, rz, 4) * 4.0) % 4]
	var sx := x + dir.x * STAIR_U
	var sz := z + dir.y * STAIR_U
	# the roof stays covered by COVER blocks under the lowest ground of the chamber's footprint, and the land is flat
	var low := top
	var high := top
	for dz in [-16, -8, 0, 8, 16]:
		for dx in [-16, -8, 0, 8, 16]:
			var hh := gen.surface_height(x + dx, z + dz)
			low = mini(low, hh)
			high = maxi(high, hh)
	if high - low > 8:
		return {}
	# a drowned place has no business beside a desert
	for k in 8:
		var a := TAU * k / 8.0
		if int(gen.column_info(x + roundi(cos(a) * DRY), z + roundi(sin(a) * DRY)).y) == WorldGen.BIOME_DESERT:
			return {}
	var stair_top := gen.surface_height(sx, sz)
	if stair_top <= SEA:
		return {}
	var y0 := low - COVER - ROOF - CHAMBER_H
	if y0 < MIN_Y0:
		return {}
	for v: Dictionary in st.villages_near(x - 140, z - 140, x + 140, z + 140):
		if Vector2(float(v.x) - x, float(v.z) - z).length() < 140.0:
			return {}
	for b: Dictionary in st.barrows.barrows_near(x - 110, z - 110, x + 110, z + 110):
		if Vector2(float(b.x) - x, float(b.z) - z).length() < 110.0:
			return {}
	# the pool and the dead trees at the surface, beside the shaft head: dry, fairly level ground all round
	var perp := Vector2i(-dir.y, dir.x)
	var pool := Vector2i(sx + perp.x * 7, sz + perp.y * 7)
	for k in 8:
		var a := TAU * k / 8.0
		var hh := gen.surface_height(pool.x + roundi(cos(a) * 9), pool.y + roundi(sin(a) * 9))
		if hh <= SEA + 1 or absi(hh - stair_top) > 3 or not int(gen.column_info(pool.x + roundi(cos(a) * 9), pool.y + roundi(sin(a) * 9)).y) in GREEN:
			return {}
	var pool_top := 999                        # level with the lowest of its banks, so no side of it hangs open
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			pool_top = mini(pool_top, gen.surface_height(pool.x + dx, pool.y + dz))
	if pool_top <= SEA + 1 or absi(pool_top - stair_top) > 3:
		return {}
	var trees: Array[Vector2i] = []
	for k in 9:
		var a := TAU * (float(k) + _r(rx, rz, 20 + k) * 0.6) / 9.0
		var rr := 5.0 + _r(rx, rz, 30 + k) * 4.0
		var tp := Vector2i(pool.x + roundi(cos(a) * rr), pool.y + roundi(sin(a) * rr))
		if absi(tp.x - sx) > 3 or absi(tp.y - sz) > 3:     # never in or against the shaft head
			trees.append(tp)
	return {"rx": rx, "rz": rz, "x": x, "z": z, "y0": y0, "top": top, "biome": biome, "dir": dir,
		"stair": Vector2i(sx, sz), "stair_top": stair_top, "pool": pool, "pool_top": pool_top, "trees": trees}


# ───────────────────────── drawing ─────────────────────────

## a mossy wall block for the parts above the water line and the roof
func _mossy(x: int, y: int, z: int) -> int:
	var h: float = st._hf(x, y, z, 823)
	return MOSSY_COBBLE if h < 0.55 else (STONEBRICK if h < 0.7 else COBBLE)


## the floor's top layer: silt and old stone
func _floor_block(x: int, z: int) -> int:
	var h: float = st._hf(x, 3, z, 827)
	if h < 0.45: return GRAVEL
	if h < 0.75: return CLAY
	return MOSSY_COBBLE


## a cell given along the entry direction: u out from the chamber's centre, v across
static func at_uv(h: Dictionary, u: int, v: int) -> Vector2i:
	var d: Vector2i = h.dir
	return Vector2i(int(h.x) + d.x * u - d.y * v, int(h.z) + d.y * u + d.x * v)


func _put_uv(c, h: Dictionary, u: int, v: int, y: int, id: int, mt := 0) -> void:
	var p := at_uv(h, u, v)
	c.put(p.x, y, p.y, id, mt)


## draws the parts of a Hollow that fall inside the chunk
func build(h: Dictionary, c) -> void:
	if not c.near(int(h.x), int(h.z), REACH):
		return
	_build_chamber(h, c)
	_build_stair(h, c)       # before the U-bend: the bend cuts the stair's door into the shaft wall
	_build_ubend(h, c)
	_build_surface(h, c)


func _build_chamber(h: Dictionary, c) -> void:
	var cx: int = h.x
	var cz: int = h.z
	var y0: int = h.y0
	var outer := R + WALL
	var roof0 := y0 + CHAMBER_H
	for z in range(maxi(cz - outer, c.z0), mini(cz + outer, c.z0 + CS - 1) + 1):
		for x in range(maxi(cx - outer, c.x0), mini(cx + outer, c.x0 + CS - 1) + 1):
			var d2 := (x - cx) * (x - cx) + (z - cz) * (z - cz)
			if d2 > outer * outer:
				continue
			if d2 <= R * R:
				# inside: stone, the floor, air, the roof
				c.put(x, y0 - 3, z, STONE)
				# sealed under the floor: two blocks down you'd stand dry in a pit while the hall is flooded
				c.put(x, y0 - 2, z, SEAL)
				c.put(x, y0 - 1, z, _floor_block(x, z))
				for y in range(y0, roof0):
					c.put(x, y, z, AIR)
				for y in range(roof0, roof0 + ROOF):
					c.put(x, y, z, _mossy(x, y, z))
			else:
				# the wall: sealed, with a mossy skin above the water; the innermost ring marks the three tide lines
				var inner := d2 <= (R + 1) * (R + 1)
				for y in range(y0 - 3, roof0 + ROOF):
					var id := _mossy(x, y, z) if inner and y > y0 + WATER_H else SEAL
					if inner and y > y0 and (y - y0) % STAGE == 0 and y - y0 <= WATER_H:
						id = STONEBRICK
					c.put(x, y, z, id)
	# pillars: eight 3 x 3 columns in a ring, a lantern set in every second one, facing the middle
	for k in 8:
		var pc := pillar(h, k)
		var px := pc.x
		var pz := pc.y
		if not c.near(px, pz, 2):
			continue
		for y in range(y0, roof0):
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					c.put(px + dx, y, pz + dz, _mossy(px + dx, y, pz + dz))
		var ix := px - signi(px - cx) if absi(px - cx) >= absi(pz - cz) else px
		var iz := pz - signi(pz - cz) if absi(pz - cz) > absi(px - cx) else pz
		if k % 2 == 0:                    # four lights for the whole hall: the rest is shadow
			c.put(ix, y0 + 12, iz, LANTERN)
	# rubble near the wall: loose cobble to build with if you came without blocks
	for k in 7:
		var a := TAU * (float(k) + _r(int(h.rx), int(h.rz), 40 + k)) / 7.0
		var rx := cx + roundi(cos(a) * (R - 2))
		var rz := cz + roundi(sin(a) * (R - 2))
		c.put(rx, y0, rz, COBBLE)
		if _r(int(h.rx), int(h.rz), 50 + k) < 0.5:
			c.put(rx + 1, y0, rz, COBBLE)
			c.put(rx, y0 + 1, rz, MOSSY_COBBLE)


## the flooded U-bend from the stair's foot into the chamber, lined with stone so no water finds a cave
func _build_ubend(h: Dictionary, c) -> void:
	var y0: int = h.y0
	var t := y0 - 5                        # the tunnel's floor of water (it is 2 high: t, t + 1)
	var up_u := R - 1                      # the dry ladder shaft up through the chamber's floor
	var well_u := STAIR_U - 4              # the flooded well beside the landing
	# stone lining round the whole bend
	for u in range(up_u - 1, well_u + 2):
		for v in range(-1, 3):
			for y in range(t - 1, y0 - 1):
				_put_uv(c, h, u, v, y, SEAL if y == y0 - 2 and u <= R else STONE)
	# the tunnel (2 wide, 2 high) under the wall, full of water
	for u in range(up_u, well_u + 1):
		for v in range(0, 2):
			for y in range(t, t + 2):
				_put_uv(c, h, u, v, y, WATER)
	# the well: water from the tunnel up to the landing's floor
	for v in range(0, 2):
		for y in range(t, y0 - 1):
			_put_uv(c, h, well_u, v, y, WATER)
	# the dry ladder shaft up into the chamber (water doesn't climb, so it stays dry above the tunnel)
	var facing: int = LADDER_FACING[h.dir]
	for y in range(t + 2, y0):
		_put_uv(c, h, up_u, 0, y, LADDER, facing)
		_put_uv(c, h, up_u, 1, y, AIR)
	# the landing between the stair's door and the well: 3 across, 3 high, on a stone floor
	for u in range(well_u - 1, STAIR_U - 2):
		for v in range(-1, 3):
			_put_uv(c, h, u, v, y0 - 1, STONE)
			for y in range(y0, y0 + 4):
				var edge := v == -1 or v == 2 or u == well_u - 1 or y == y0 + 3
				_put_uv(c, h, u, v, y, _mossy(u, y, v) if edge else AIR)
	for v in range(0, 2):
		_put_uv(c, h, well_u, v, y0 - 1, WATER)
	# the stair's door onto the landing
	for y in range(y0, y0 + 2):
		_put_uv(c, h, STAIR_U - 2, 0, y, AIR)
		_put_uv(c, h, STAIR_U - 2, 1, y, AIR)
	_put_uv(c, h, well_u - 1, 0, y0 + 2, LANTERN)
	# nothing (rubble) sits on or before the ladder's way out into the chamber, and the one-block nook behind it is wall
	for u in range(up_u - 3, up_u + 1):
		for v in range(-1, 3):
			for y in range(y0, y0 + 2):
				_put_uv(c, h, u, v, y, AIR)
	for y in range(y0, y0 + WATER_H + 1):
		_put_uv(c, h, R, 0, y, SEAL)


func _build_stair(h: Dictionary, c) -> void:
	var s: Vector2i = h.stair
	var top: int = h.stair_top
	var y0: int = h.y0
	# the Barrows' spiral, in their mossy cobble style, turned so its lowest step is one of the two cells inside the
	# door and the next one up is the other: no step has to be cleared for the door, so you can climb back out
	var a := Barrows.RING.find(at_uv(h, STAIR_U - 1, 0) - s)
	var b := Barrows.RING.find(at_uv(h, STAIR_U - 1, 1) - s)
	st.barrows._spiral(c, s.x, s.y, top, y0, 0, y0 - 1, top - 1, 7, 5, a if posmod(a - 1, 8) == b else b)


func _build_surface(h: Dictionary, c) -> void:
	var gen: WorldGen = st.gen
	var p: Vector2i = h.pool
	var s: Vector2i = h.stair
	var pt: int = h.pool_top
	# the ground round the pool has gone to mud and old stone, thinning out, and the living trees over it are gone
	for z in range(maxi(p.y - MARSH, c.z0), mini(p.y + MARSH, c.z0 + CS - 1) + 1):
		for x in range(maxi(p.x - MARSH, c.x0), mini(p.x + MARSH, c.x0 + CS - 1) + 1):
			var r := Vector2(x - p.x, z - p.y).length()
			if r > MARSH or (absi(x - s.x) <= 2 and absi(z - s.y) <= 2):
				continue
			var gy := gen.surface_height(x, z)
			for y in range(gy, gy + 16):
				c.put(x, y, z, AIR)
			var n: float = st._hf(x, 9, z, 833)
			if n > r / MARSH - 0.25:
				var m: float = st._hf(x >> 1, 11, z >> 1, 835)
				c.put(x, gy - 1, z, CLAY if m < 0.3 else (GRAVEL if m < 0.5 else (MOSSY_COBBLE if m < 0.65 else DIRT)))
			if n < 0.07 and r > 4.0:
				c.put(x, gy, z, DEAD_BUSH)
	# a dark pool sunk one block below its lowest bank, over clay
	if c.near(p.x, p.y, 4):
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var d2 := dx * dx + dz * dz
				if d2 > 10:
					continue
				var x := p.x + dx
				var z := p.y + dz
				for y in range(pt, pt + 4):
					c.put(x, y, z, AIR)
				c.put(x, pt - 3, z, CLAY)
				c.put(x, pt - 2, z, WATER if d2 <= 5 else CLAY)
				c.put(x, pt - 1, z, WATER if d2 <= 5 else MOSSY_COBBLE)
	# a broken rim of old stone round the shaft head, with a post left standing at two corners
	if c.near(s.x, s.y, 4):
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				if absi(dx) != 3 and absi(dz) != 3:
					continue
				var x := s.x + dx
				var z := s.y + dz
				var gy := gen.surface_height(x, z)
				c.put(x, gy - 1, z, _mossy(x, gy - 1, z))
				if st._hf(x, 13, z, 837) < 0.6:
					c.put(x, gy, z, _mossy(x, gy, z))
				if dx == dz and absi(dx) == 3:
					for y in range(gy, gy + (4 if dx > 0 else 2)):
						c.put(x, y, z, _mossy(x, y, z))
	# dead trees: bare trunks, some broken off short, the tall ones with a stump of a branch
	for k in (h.trees as Array).size():
		var tp: Vector2i = h.trees[k]
		if not c.near(tp.x, tp.y, 2):
			continue
		var gy := gen.surface_height(tp.x, tp.y)
		var tall := 2 + int(st._hf(tp.x, 7, tp.y, 831) * 8.0)
		c.put(tp.x, gy - 1, tp.y, DIRT)
		for y in range(gy, gy + tall):
			c.put(tp.x, y, tp.y, PINE_LOG)
		if tall >= 5:
			var side: Vector2i = DIRS[int(st._hf(tp.x, 8, tp.y, 831) * 4.0) % 4]
			c.put(tp.x + side.x, gy + tall - 2, tp.y + side.y, PINE_LOG)
