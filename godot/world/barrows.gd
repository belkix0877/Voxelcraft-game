class_name Barrows
extends RefCounted
## Barrows (1.0.10, world generation 2): dungeons worth exploring. One at most per 160 x 160 region of the
## Overworld, under solid land: a ruined arch and a mossy shaft head at the surface, a spiral stair down to
## floor 1 "Halls" (cobble, lit), then a stair room down to floor 2 "Crypts" (stone brick, darker, better loot).
## Rooms sit on a 5 x 5 grid of 13 x 13 cells, joined by 3-wide corridors (a spanning tree plus a loop or two).
## Floor 3 "Vault": floor 2's stair room spirals down to a basalt antechamber, a corridor leads to a 17 x 17 arena
## with four pillars (the Barrow Knight's, BarrowManager runs the fight), and behind the arena's far wall a vault
## wrapped in Barrow Seal (unbreakable), its 3 x 3 door crumbling only when the Knight falls.
##
## Like the other structures, a Barrow is decided from the seed and its region alone and drawn into each chunk
## it reaches (REACH blocks from its centre), on worker threads; layouts are cached behind a Mutex and never
## written after they're published. Guards are not part of the blocks: BarrowManager (main thread) spawns each
## room's guards once, when the player first comes near, and saves which rooms it has done.

const REGION := 160
const REACH := 40           # no block of a Barrow is farther than this from its centre (x and z)
const CELL := 13
const GRID := 5
const FLOOR_GAP := 10       # walk surface of floor 1 to floor 2
const ROOM_H := 4           # air in a room: y .. y + 3 (the ceiling block is y + 4)
const COR_H := 3            # air in a corridor: y .. y + 2
const MIN_Y1 := 32          # floor 1 never higher up than needed, never lower than this (floor 3 must fit later)
const MAX_Y1 := 72

const LANDING := "landing"
const STAIR := "stair"
const GUARD := "guard"
const STORE := "store"
const LIBRARY := "library"
const CRYPT := "crypt"
const FLOODED := "flooded"
const SHRINE := "shrine"
const TRAP := "trap"
const ARENA := "arena"
const VAULT := "vault"
const ARENA_HALF := 8       # the arena's floor is 17 x 17 round the Barrow's centre
const ARENA_H := 5          # air in the arena: y .. y + 4 (its roof is level with the floor of a trap pit above)
const VAULT_HALF := 2       # the vault's floor is 5 x 5

const LOOT_HALLS := 6       # loot.json keys
const LOOT_CRYPTS := 7
const LOOT_VAULT := 8

## block ids and chunk sizes (the same numbers as structures.gd, kept here so the two scripts don't depend on
## each other's constants)
const AIR := 0
const COBBLE := 4
const WATER := 6
const PLANKS := 9
const GRAVEL := 17
const SANDSTONE := 21
const STONEBRICK := 22
const LANTERN := 39
const CHEST := 40
const MOSSY_COBBLE := 53
const COBBLE_SLAB := 54
const LADDER := 62
const PRESSURE_PLATE := 81
const DART_WALL := 82
const CRACKED_BRICK := 83
const BARROW_SEAL := 84
const CS := 16
const CH := 128
const SEA := 46

## the 8 cells round a spiral stair's centre pillar, in walking order
# (static var, not const: jobs read these. See test_worker_tables_not_read_only)
static var RING: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0),
	Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0)]

var _st: WeakRef  # (held weakly: the two refer to each other, and Godot would never free either)
var st:          # the Structures that owns this (hashing, the generator, villages)
	get: return _st.get_ref()
var _mutex := Mutex.new()
var _cache := {}            # Vector2i region -> Barrow Dictionary ({} = none)


func _init(s) -> void:
	_st = weakref(s)


func _r(rx: int, rz: int, k: int) -> float:
	return st._hf(rx, k, rz, 709)


# ───────────────────────── where ─────────────────────────

## the Barrow of a region, or {} (cached, thread-safe)
func barrow_at(rx: int, rz: int) -> Dictionary:
	var key := Vector2i(rx, rz)
	_mutex.lock()
	var known := _cache.has(key)
	var b: Dictionary = _cache.get(key, {})
	_mutex.unlock()
	if known:
		return b
	b = _make(rx, rz)
	_mutex.lock()
	if _cache.has(key):
		b = _cache[key]
	else:
		_cache[key] = b
	_mutex.unlock()
	return b


## every Barrow that reaches the box [x0, x1) x [z0, z1)
func barrows_near(x0: int, z0: int, x1: int, z1: int) -> Array:
	var out := []
	for rz in range(floori(float(z0 - REACH) / REGION), floori(float(z1 + REACH) / REGION) + 1):
		for rx in range(floori(float(x0 - REACH) / REGION), floori(float(x1 + REACH) / REGION) + 1):
			var b := barrow_at(rx, rz)
			if b.is_empty():
				continue
			if int(b.x) + REACH > x0 and int(b.x) - REACH < x1 and int(b.z) + REACH > z0 and int(b.z) - REACH < z1:
				out.append(b)
	return out


func _make(rx: int, rz: int) -> Dictionary:
	if _r(rx, rz, 1) >= 0.8:
		return {}
	var x := rx * REGION + REACH + 4 + int(_r(rx, rz, 2) * (REGION - 2 * REACH - 8))
	var z := rz * REGION + REACH + 4 + int(_r(rx, rz, 3) * (REGION - 2 * REACH - 8))
	var gen: WorldGen = st.gen
	var ci := gen.column_info(x, z)
	var top := int(ci.x)
	var biome := int(ci.y)
	if biome in [WorldGen.BIOME_OCEAN, WorldGen.BIOME_BEACH, WorldGen.BIOME_RIVER] or top <= SEA + 1 or top > CH - 12:
		return {}
	# floor 1 sits at least 9 below the lowest ground over the whole footprint, so its roof stays covered
	var low := top
	for dz in [-32, -16, 0, 16, 32]:
		for dx in [-32, -16, 0, 16, 32]:
			low = mini(low, gen.surface_height(x + dx, z + dz))
	var y1 := mini(low - 9, MAX_Y1)
	if y1 < MIN_Y1:
		return {}
	for v: Dictionary in st.villages_near(x - 110, z - 110, x + 110, z + 110):
		if Vector2(float(v.x) - x, float(v.z) - z).length() < 110.0:
			return {}
	var b := {"rx": rx, "rz": rz, "x": x, "z": z, "top": top, "biome": biome, "floors": []}
	var entry := Vector2i(2, 2)
	for f in 2:
		var fl := _floor(rx, rz, f, entry, y1 - f * FLOOR_GAP, x, z)
		b.floors.append(fl)
		entry = fl.rooms[fl.stair].cell
	b.floors.append(_vault_floor(rx, rz, entry, y1 - 2 * FLOOR_GAP, x, z))
	return b


## floor 3: the antechamber where floor 2's stair lands, a corridor to the arena (the Barrow's centre), and the
## sealed vault behind the arena's far wall. "dir" points from the arena's middle to its door (where the corridor
## comes in), "perp" along the door's width; the vault lies the other way.
func _vault_floor(rx: int, rz: int, entry: Vector2i, y: int, bx: int, bz: int) -> Dictionary:
	var k0 := 400
	var landing := _room(rx, rz, k0 + 50, entry, LANDING, bx, bz)
	var arena := {"cell": Vector2i(2, 2), "type": ARENA, "cx": bx, "cz": bz, "x0": bx - ARENA_HALF, "x1": bx + ARENA_HALF,
		"z0": bz - ARENA_HALF, "z1": bz + ARENA_HALF, "seed": k0 + 60}
	# the corridor is an L from the antechamber; its last leg comes into the arena along x or along z
	var flag: bool = false if entry.x == 2 else (true if entry.y == 2 else _r(rx, rz, k0 + 1) < 0.5)
	var dir := Vector2i(0, signi(entry.y - 2)) if (flag and entry.y != 2) or entry.x == 2 else Vector2i(signi(entry.x - 2), 0)
	var perp := Vector2i(absi(dir.y), absi(dir.x))
	var vc := Vector2i(bx, bz) - dir * (ARENA_HALF + 2 + VAULT_HALF)
	var vault := {"cell": Vector2i(2, 2), "type": VAULT, "cx": vc.x, "cz": vc.y, "x0": vc.x - VAULT_HALF, "x1": vc.x + VAULT_HALF,
		"z0": vc.y - VAULT_HALF, "z1": vc.y + VAULT_HALF, "seed": k0 + 70}
	return {"f": 2, "y": y, "rooms": [landing, arena, vault], "links": [[0, 1, flag]], "entry": 0, "stair": -1,
		"arena": 1, "vault": 2, "dir": dir, "perp": perp}


## the 9 blocks (3 wide, 3 high) of the arena's door (which = "door", closed while the Knight fights) or of the
## vault's sealed door (which = "seal"), on floor 3
static func gate(fl: Dictionary, which: String) -> Array[Vector3i]:
	var a: Dictionary = fl.rooms[fl.arena]
	var dir: Vector2i = fl.dir
	var perp: Vector2i = fl.perp
	var c := Vector2i(a.cx, a.cz) + dir * (ARENA_HALF + 1) * (1 if which == "door" else -1)
	var out: Array[Vector3i] = []
	for dy in 3:
		for w in [-1, 0, 1]:
			out.append(Vector3i(c.x + perp.x * w, int(fl.y) + dy, c.y + perp.y * w))
	return out


## one floor: rooms on the grid (the entry where the stair above lands, a stair room on the edge, others dealt
## by the seed), joined by a spanning tree of corridors plus a loop or two
func _floor(rx: int, rz: int, f: int, entry: Vector2i, y: int, bx: int, bz: int) -> Dictionary:
	var k0 := 100 + f * 100
	# the stair down: an edge cell well away from the entry
	var edge: Array[Vector2i] = []
	for j in GRID:
		for i in GRID:
			if (i == 0 or j == 0 or i == GRID - 1 or j == GRID - 1) and absi(i - entry.x) + absi(j - entry.y) >= 3:
				edge.append(Vector2i(i, j))
	var stair: Vector2i = edge[int(_r(rx, rz, k0 + 1) * edge.size())]
	# the other cells in a seeded order
	var others: Array = []
	for j in GRID:
		for i in GRID:
			var cell := Vector2i(i, j)
			if cell != entry and cell != stair:
				others.append([_r(rx, rz, k0 + 10 + j * GRID + i), cell])
	others.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var n := (4 + int(_r(rx, rz, k0 + 2) * 3)) if f == 0 else (4 + int(_r(rx, rz, k0 + 2) * 2))
	# room types: floor 1 always has a storeroom, floor 2 always a guard room and a trap hall; then a seeded deal
	var deal: Array = [STORE] if f == 0 else [GUARD, TRAP]
	var pool: Array = [GUARD, GUARD, LIBRARY, CRYPT, FLOODED, SHRINE, TRAP] if f == 0 else [CRYPT, CRYPT, LIBRARY, FLOODED, SHRINE, STORE, GUARD]
	var keyed := []
	for i in pool.size():
		keyed.append([_r(rx, rz, k0 + 40 + i), pool[i]])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e in keyed:
		deal.append(e[1])
	var rooms: Array = []
	rooms.append(_room(rx, rz, k0 + 50, entry, LANDING, bx, bz))
	rooms.append(_room(rx, rz, k0 + 55, stair, STAIR, bx, bz))
	for i in n - 2:
		rooms.append(_room(rx, rz, k0 + 60 + i * 5, others[i][1], deal[i], bx, bz))
	# corridors: Prim's tree from the entry (short links first, the seed breaks ties), then extra links
	var links: Array = []
	var linked := {}
	var inside := {0: true}
	while inside.size() < rooms.size():
		var best := Vector3i(-1, -1, 1 << 30)
		for a in inside:
			for b in rooms.size():
				if inside.has(b):
					continue
				var d := _grid_dist(rooms[a].cell, rooms[b].cell) * 10 + int(_r(rx, rz, k0 + 200 + a * 8 + b) * 7.0)
				if d < best.z:
					best = Vector3i(a, b, d)
		inside[best.y] = true
		links.append([best.x, best.y, _r(rx, rz, k0 + 300 + links.size()) < 0.5])
		linked[Vector2i(mini(best.x, best.y), maxi(best.x, best.y))] = true
	var extra := 1 + (1 if f == 0 and _r(rx, rz, k0 + 3) < 0.5 else 0)
	var pairs := []
	for a in rooms.size():
		for b in range(a + 1, rooms.size()):
			if not linked.has(Vector2i(a, b)) and _grid_dist(rooms[a].cell, rooms[b].cell) <= 2:
				pairs.append([_r(rx, rz, k0 + 400 + a * 8 + b), a, b])
	pairs.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for i in mini(extra, pairs.size()):
		links.append([pairs[i][1], pairs[i][2], _r(rx, rz, k0 + 500 + i) < 0.5])
	return {"f": f, "y": y, "rooms": rooms, "links": links, "entry": 0, "stair": 1}


func _room(rx: int, rz: int, k: int, cell: Vector2i, type: String, bx: int, bz: int) -> Dictionary:
	var sizes := [7, 9, 11]
	var big := type in [LANDING, STAIR, FLOODED, SHRINE, TRAP]
	var w: int = 11 if type == LANDING else (sizes[1 + int(_r(rx, rz, k) * 2)] if big else sizes[int(_r(rx, rz, k) * 3)])
	var d: int = 11 if type == LANDING else (sizes[1 + int(_r(rx, rz, k + 1) * 2)] if big else sizes[int(_r(rx, rz, k + 1) * 3)])
	var cx := bx + (cell.x - 2) * CELL
	var cz := bz + (cell.y - 2) * CELL
	return {"cell": cell, "type": type, "cx": cx, "cz": cz,
		"x0": cx - w / 2, "x1": cx + w / 2, "z0": cz - d / 2, "z1": cz + d / 2, "seed": k}


static func _grid_dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## the corridor legs of a link as boxes of centre lines: [[x0, z0, x1, z1], ...] (an L from centre to centre)
static func link_legs(fl: Dictionary, link: Array) -> Array:
	var a: Dictionary = fl.rooms[link[0]]
	var b: Dictionary = fl.rooms[link[1]]
	var ax: int = a.cx
	var az: int = a.cz
	var bx: int = b.cx
	var bz: int = b.cz
	if link[2]:
		return [[mini(ax, bx), az, maxi(ax, bx), az], [bx, mini(az, bz), bx, maxi(az, bz)]]
	return [[ax, mini(az, bz), ax, maxi(az, bz)], [mini(ax, bx), bz, maxi(ax, bx), bz]]


# ───────────────────────── who guards what ─────────────────────────

## the creatures guarding a room (spawned once by BarrowManager): floor 1 is beatable with stone or iron gear
func guards(b: Dictionary, f: int, i: int) -> Array:
	var room: Dictionary = b.floors[f].rooms[i]
	var k: int = room.seed + 1000
	var rx: int = b.rx
	var rz: int = b.rz
	var pick := func(j: int, opts: Array) -> String: return opts[int(_r(rx, rz, k + j) * opts.size())]
	var out := []
	match room.type:
		GUARD:
			for j in 2 + int(_r(rx, rz, k) * 2):
				out.append(pick.call(1 + j, ["zombie", "skeleton"] if f == 0 else ["spider", "skeleton"]))
			if f == 1 and _r(rx, rz, k + 9) < 0.15:
				out.append("stalker")
		STORE:
			for j in (1 if f == 0 else 1 + int(_r(rx, rz, k) * 2)):
				out.append(pick.call(1 + j, ["zombie", "skeleton"]))
		LIBRARY:
			if f == 1 or _r(rx, rz, k) < 0.5:
				out.append("skeleton")
		CRYPT:
			for j in ((1 + int(_r(rx, rz, k) * 2)) if f == 0 else 2):
				out.append("spider")
			if f == 1:
				out.append("skeleton")
		FLOODED:
			for j in (1 if f == 0 else 1 + int(_r(rx, rz, k) * 2)):
				out.append("zombie")
	return out


## where a room's guards stand (feet), away from the stairwell and the room's middle line
func guard_spots(b: Dictionary, f: int, i: int, n: int) -> Array:
	var fl: Dictionary = b.floors[f]
	var room: Dictionary = fl.rooms[i]
	var out := []
	var tries := 0
	while out.size() < n and tries < 40:
		var px: int = room.x0 + int(_r(b.rx, b.rz, room.seed + 1100 + tries) * (room.x1 - room.x0 + 1))
		var pz: int = room.z0 + int(_r(b.rx, b.rz, room.seed + 1200 + tries) * (room.z1 - room.z0 + 1))
		tries += 1
		if absi(px - room.cx) <= 2 and absi(pz - room.cz) <= 2:
			continue
		out.append(Vector3(px + 0.5, fl.y + (0 if room.type != FLOODED else -1), pz + 0.5))
	return out


# ───────────────────────── blocks ─────────────────────────

## the wall block of a floor's style at a cell: 0 Halls (cobble, moss), 1 Crypts (stone brick), 2 the depths
## (basalt with crystal glints: floor 2's stair room shows what's further down)
func _wall(style: int, x: int, y: int, z: int) -> int:
	var h: float = st._hf(x, y, z, 731)
	match style:
		0:
			return MOSSY_COBBLE if h < 0.35 else COBBLE
		1:
			return MOSSY_COBBLE if h < 0.1 else STONEBRICK
	return CRYSTAL if h < 0.03 else BASALT

const BASALT := 61
const CRYSTAL := 75
const BOOKSHELF := 65
const PLANK_SLAB := 55


## a solid box of a style's wall blocks, clipped to the chunk
func _solid(c, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, style: int) -> void:
	for y in range(maxi(y0, 0), mini(y1, CH - 1) + 1):
		for z in range(maxi(z0, c.z0), mini(z1, c.z0 + CS - 1) + 1):
			for x in range(maxi(x0, c.x0), mini(x1, c.x0 + CS - 1) + 1):
				c.put(x, y, z, _wall(style, x, y, z))


## a box of one block, clipped to the chunk
func _fill(c, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, id: int, mt := 0) -> void:
	for y in range(maxi(y0, 0), mini(y1, CH - 1) + 1):
		for z in range(maxi(z0, c.z0), mini(z1, c.z0 + CS - 1) + 1):
			for x in range(maxi(x0, c.x0), mini(x1, c.x0 + CS - 1) + 1):
				c.put(x, y, z, id, mt)


## draws the parts of a Barrow that fall inside the chunk
func build(b: Dictionary, c) -> void:
	var bx: int = b.x
	var bz: int = b.z
	if not c.near(bx, bz, REACH):
		return
	for fl: Dictionary in b.floors:
		_build_floor(b, fl, c)
	# the spiral down from the surface into floor 1's landing
	var y1: int = b.floors[0].y
	var top: int = b.top
	_spiral(c, bx, bz, top, y1, 0, y1 + ROOM_H, top - 1, 0, 5)
	_sign(b, c)


func _build_floor(b: Dictionary, fl: Dictionary, c) -> void:
	var f: int = fl.f
	var y: int = fl.y
	if f == 2:
		_build_vault(b, fl, c)
		return
	# 1. shells: every room and corridor as solid wall (the stair room in the next floor's style)
	for room: Dictionary in fl.rooms:
		var style := f + 1 if room.type == STAIR else f
		_solid(c, room.x0 - 1, y - 1, room.z0 - 1, room.x1 + 1, y + ROOM_H, room.z1 + 1, style)
	for link: Array in fl.links:
		for leg: Array in link_legs(fl, link):
			_solid(c, leg[0] - 2, y - 1, leg[1] - 2, leg[2] + 2, y + COR_H, leg[3] + 2, f)
	# 2. air: corridors cut doorways through the room walls they meet
	for room: Dictionary in fl.rooms:
		_fill(c, room.x0, y, room.z0, room.x1, y + ROOM_H - 1, room.z1, AIR)
	for link: Array in fl.links:
		for leg: Array in link_legs(fl, link):
			_fill(c, leg[0] - 1, y, leg[1] - 1, leg[2] + 1, y + COR_H - 1, leg[3] + 1, AIR)
	# 3. what's in the rooms
	for i in fl.rooms.size():
		_furnish(b, fl, i, c)
	# lanterns where corridors turn (floor 1 only: floor 2 is darker)
	if f == 0:
		for link: Array in fl.links:
			var legs := link_legs(fl, link)
			var corner: Vector2i = Vector2i(fl.rooms[link[1]].cx, fl.rooms[link[0]].cz) if link[2] else Vector2i(fl.rooms[link[0]].cx, fl.rooms[link[1]].cz)
			var bent: bool = (legs[0][0] != legs[0][2] or legs[0][1] != legs[0][3]) and (legs[1][0] != legs[1][2] or legs[1][1] != legs[1][3])
			if bent:
				c.put(corner.x, y + COR_H - 1, corner.y, LANTERN)
	# 4. the stairs down from the stair room
	var sr: Dictionary = fl.rooms[fl.stair]
	var below: int = b.floors[f + 1].y
	_spiral(c, sr.cx, sr.cz, y, below, mini(f + 1, 2), below + ROOM_H, y - 1, sr.seed, ROOM_H - 1)


## floor 3: basalt and crystal throughout; the arena is taller, its four pillars break (a shield rush that hits one
## stuns the Knight), and the vault is wrapped in Barrow Seal so it can't be dug into
func _build_vault(b: Dictionary, fl: Dictionary, c) -> void:
	var y: int = fl.y
	var ld: Dictionary = fl.rooms[0]
	var ar: Dictionary = fl.rooms[fl.arena]
	var vt: Dictionary = fl.rooms[fl.vault]
	# shells, then the seal round the vault (it takes over the stretch of arena wall it shares)
	_solid(c, ld.x0 - 1, y - 1, ld.z0 - 1, ld.x1 + 1, y + ROOM_H, ld.z1 + 1, 2)
	_solid(c, ar.x0 - 1, y - 1, ar.z0 - 1, ar.x1 + 1, y + ARENA_H, ar.z1 + 1, 2)
	for leg: Array in link_legs(fl, fl.links[0]):
		_solid(c, leg[0] - 2, y - 1, leg[1] - 2, leg[2] + 2, y + COR_H, leg[3] + 2, 2)
	_fill(c, vt.x0 - 1, y - 1, vt.z0 - 1, vt.x1 + 1, y + ROOM_H, vt.z1 + 1, BARROW_SEAL)
	# air
	_fill(c, ld.x0, y, ld.z0, ld.x1, y + ROOM_H - 1, ld.z1, AIR)
	_fill(c, ar.x0, y, ar.z0, ar.x1, y + ARENA_H - 1, ar.z1, AIR)
	for leg: Array in link_legs(fl, fl.links[0]):
		_fill(c, leg[0] - 1, y, leg[1] - 1, leg[2] + 1, y + COR_H - 1, leg[3] + 1, AIR)
	_fill(c, vt.x0, y, vt.z0, vt.x1, y + ROOM_H - 1, vt.z1, AIR)
	# the antechamber: one lantern, like the other landings
	c.put(ld.x0 + 1, y + ROOM_H - 1, ld.z0 + 1, LANTERN)
	# the arena: four 2 x 2 stone brick pillars, lanterns hanging in the corners and by the pillars, a dais in the middle
	var cx: int = ar.cx
	var cz: int = ar.cz
	for sz in [-1, 1]:
		for sx in [-1, 1]:
			_fill(c, mini(cx + sx * 4, cx + sx * 5), y, mini(cz + sz * 4, cz + sz * 5), maxi(cx + sx * 4, cx + sx * 5), y + ARENA_H - 1, maxi(cz + sz * 4, cz + sz * 5), STONEBRICK)
			c.put(cx + sx * 7, y + ARENA_H - 1, cz + sz * 7, LANTERN)
			c.put(cx + sx * 3, y + ARENA_H - 1, cz + sz * 3, LANTERN)
	_fill(c, cx - 1, y - 1, cz - 1, cx + 1, y - 1, cz + 1, STONEBRICK)
	c.put(cx, y - 1, cz, CRYSTAL)
	# the vault: the chest facing the sealed door, two lanterns behind it
	var dir: Vector2i = fl.dir
	var facing: int = {Vector2i(0, 1): 0, Vector2i(-1, 0): 1, Vector2i(0, -1): 2, Vector2i(1, 0): 3}[dir]
	c.put(vt.cx, y, vt.cz, CHEST, facing | (LOOT_VAULT << 2))
	var back := Vector2i(vt.cx, vt.cz) - dir * VAULT_HALF
	var perp: Vector2i = fl.perp
	for w in [-1, 1]:
		var lp: Vector2i = back + perp * w * VAULT_HALF
		c.put(lp.x, y + ROOM_H - 1, lp.y, LANTERN)


## furniture, light and loot by room type. Furniture keeps off the room's middle lines (|dx| or |dz| <= 1),
## where corridors come in
func _furnish(b: Dictionary, fl: Dictionary, i: int, c) -> void:
	var room: Dictionary = fl.rooms[i]
	var f: int = fl.f
	var y: int = fl.y
	var x0: int = room.x0
	var x1: int = room.x1
	var z0: int = room.z0
	var z1: int = room.z1
	var cx: int = room.cx
	var cz: int = room.cz
	var loot := LOOT_HALLS if f == 0 else LOOT_CRYPTS
	var h := func(k: int) -> float: return _r(b.rx, b.rz, room.seed + 2000 + k)
	var lit: bool = room.type != CRYPT and (f == 0 or room.type in [SHRINE, LANDING, STAIR, TRAP] or h.call(0) < 0.5)
	if lit:
		if room.type in [LANDING, STAIR]:
			c.put(x0 + 1, y + ROOM_H - 1, z0 + 1, LANTERN)
		else:
			c.put(cx, y + ROOM_H - 1, cz, LANTERN)
	match room.type:
		GUARD:
			for z in range(z0 + 1, z1, 2):
				if absi(z - cz) > 1:
					c.put(x0, y, z, COBBLE_SLAB)
					c.put(x1, y, z, COBBLE_SLAB)
		STORE:
			c.put(x1, y, z0 + 1, CHEST, 1 | (loot << 2))
			c.put(x1, y, z1 - 1, CHEST, 1 | (loot << 2))
			for p: Vector3i in [Vector3i(x0, y, z0), Vector3i(x0 + 1, y, z0), Vector3i(x0, y, z0 + 1), Vector3i(x0, y + 1, z0),
					Vector3i(x0, y, z1), Vector3i(x0, y, z1 - 1)]:
				c.put(p.x, p.y, p.z, PLANKS)
			c.put(x0 + 1, y, z1, PLANK_SLAB)
		LIBRARY:
			for x in range(x0, x1 + 1):
				if absi(x - cx) > 1:
					for dy in 3:
						c.put(x, y + dy, z0, BOOKSHELF)
						c.put(x, y + dy, z1, BOOKSHELF)
			c.put(x1, y, cz + 2, CHEST, 1 | (loot << 2))
		CRYPT:
			for p: Vector2i in [Vector2i(cx - 3, cz - 3), Vector2i(cx + 2, cz - 3), Vector2i(cx - 3, cz + 3), Vector2i(cx + 2, cz + 3)]:
				if p.x >= x0 and p.x + 1 <= x1 and p.y >= z0 and p.y <= z1:
					c.put(p.x, y, p.y, STONEBRICK)
					c.put(p.x + 1, y, p.y, COBBLE_SLAB)
			if h.call(1) < 0.35:
				c.put(x0, y, cz - 2, CHEST, 3 | (loot << 2))
		FLOODED:
			# the floor sinks one block under knee-deep water; the chest waits on a little island
			_solid(c, x0 - 1, y - 2, z0 - 1, x1 + 1, y - 2, z1 + 1, f)
			_fill(c, x0, y - 1, z0, x1, y - 1, z1, WATER)
			c.put(cx + 2, y - 1, cz + 2, COBBLE)
			c.put(cx + 2, y, cz + 2, CHEST, 1 | (loot << 2))
		SHRINE:
			for p: Vector2i in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2)]:
				c.put(cx + p.x, y, cz + p.y, LANTERN)
			_fill(c, cx - 1, y - 1, cz - 1, cx + 1, y - 1, cz + 1, STONEBRICK)
			c.put(cx, y - 1, cz, CRYSTAL)
		TRAP:
			_trap_hall(c, room, f, y)
		LANDING:
			c.put(x1, y, z1, COBBLE_SLAB)
			c.put(x1 - 1, y, z1, COBBLE)


## a trap hall (9 or 11 wide): two dart lines across the walk lines, each a raised plate with a dart wall in the
## side wall that faces it (holes at chest height), and a cracked floor west of the middle over a 3-deep pit with
## a ladder up its east side (the ladder's top shows in the floor: a clue for those who look)
func _trap_hall(c, room: Dictionary, f: int, y: int) -> void:
	var cx: int = room.cx
	var cz: int = room.cz
	# the east-west walk line: a plate east of the middle; its dart wall in the north wall shoots south (facing 0)
	c.put(cx + 2, y, cz, PRESSURE_PLATE)
	c.put(cx + 2, y + 1, room.z0 - 1, DART_WALL, 0)
	# the north-south walk line: a plate north of the middle; its dart wall in the east wall shoots west (facing 1)
	c.put(cx, y, cz - 2, PRESSURE_PLATE)
	c.put(room.x1 + 1, y + 1, cz - 2, DART_WALL, 1)
	# the cracked floor and the pit under it
	var px0 := maxi(room.x0 + 1, cx - 4)
	var px1 := cx - 2
	_solid(c, px0 - 1, y - 5, cz - 2, px1 + 1, y - 2, cz + 2, f)
	_fill(c, px0, y - 4, cz - 1, px1, y - 2, cz + 1, AIR)
	_fill(c, px0, y - 1, cz - 1, px1, y - 1, cz + 1, CRACKED_BRICK)
	for yy in range(y - 4, y):
		c.put(px1, yy, cz + 1, LADDER, 1)   # against the pit's east wall


## a spiral stair round a centre pillar at (cx, cz), from walk surface `top` down to walk surface `bottom`, in
## half-block steps (a block, then a slab), 8 steps a turn (4 blocks down a turn, 3 blocks of head room). The 5 x 5
## shaft walls stand from wy0 to wy1 (block y) in the given style; the 3 x 3 inside is cleared from the bottom to
## `above` blocks over the top (more at the surface, where the ground round the shaft head can be higher).
func _spiral(c, cx: int, cz: int, top: int, bottom: int, style: int, wy0: int, wy1: int, seed_k: int, above: int, foot := -1) -> void:
	if not c.near(cx, cz, 3):
		return
	for y in range(wy0, wy1 + 1):
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if absi(dx) == 2 or absi(dz) == 2:
					c.put(cx + dx, y, cz + dz, _wall(style, cx + dx, y, cz + dz))
	_fill(c, cx - 1, bottom, cz - 1, cx + 1, top + above, cz + 1, AIR)
	var mat := COBBLE if style == 0 else STONEBRICK
	var slab := COBBLE_SLAB
	_fill(c, cx, bottom - 1, cz, cx, top - 1, cz, mat)
	c.put(cx, top, cz, LANTERN)
	var start := int(_r(cx, cz, 900 + seed_k) * 8.0)
	if foot >= 0:
		start = posmod(foot - 2 * (top - bottom), 8)     # the lowest step lands on RING[foot]
	for k in range(0, 2 * (top - bottom) + 1):
		var p: Vector2i = RING[(start + k) % 8]
		if k % 2 == 0:
			c.put(cx + p.x, top - k / 2 - 1, cz + p.y, mat)
		else:
			c.put(cx + p.x, top - (k + 1) / 2, cz + p.y, slab)


## the mark at the surface: a ring of old stone round the shaft head and a broken arch, seen from ~40 blocks
func _sign(b: Dictionary, c) -> void:
	var bx: int = b.x
	var bz: int = b.z
	if not c.near(bx, bz, 7):
		return
	var desert: bool = int(b.biome) == WorldGen.BIOME_DESERT
	var g: WorldGen = st.gen
	var stone := func(x: int, y: int, z: int) -> int:
		if desert:
			return SANDSTONE
		return MOSSY_COBBLE if st._hf(x, y, z, 733) < 0.5 else STONEBRICK
	# a low wall of old stone round the shaft head, a block above the grass, with a few stones gone
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			if absi(dx) == 3 or absi(dz) == 3:
				var gx := bx + dx
				var gz := bz + dz
				var gy := g.surface_height(gx, gz)
				c.put(gx, gy - 1, gz, stone.call(gx, gy - 1, gz))
				if st._hf(gx, 0, gz, 734) < 0.7:
					c.put(gx, gy, gz, stone.call(gx, gy, gz))
				if absi(dx) == 3 and absi(dz) == 3:   # corner posts
					c.put(gx, gy + 1, gz, stone.call(gx, gy + 1, gz))
	# the arch over it: one pillar still standing, 9 high and plain (moss blended into grass and leaves from
	# afar), with what's left of its lintel, a lantern hanging from it and one burning on top, the pointer at
	# night; the other broken at 3, its top lying in the grass beside it
	var plain := SANDSTONE if desert else STONEBRICK
	var ax := bx - 3
	var ay := g.surface_height(ax, bz)
	for dy in 9:
		c.put(ax, ay + dy, bz, plain)
	for dx in range(1, 4):
		c.put(ax + dx, ay + 8, bz, plain)
	c.put(ax + 3, ay + 7, bz, LANTERN)
	c.put(ax, ay + 9, bz, LANTERN)
	var px := bx + 3
	var py := g.surface_height(px, bz)
	for dy in 3:
		c.put(px, py + dy, bz, stone.call(px, py + dy, bz))
	for i in 3:
		var fx := px + 2 + i
		c.put(fx, g.surface_height(fx, bz + 2), bz + 2, stone.call(fx, 0, bz + 2))

# ───────────────────────── rumours (M4) ─────────────────────────
# Villagers have heard of the nearest Barrow: which way (8-way), how far (a word), and one landmark from the
# biome it sits in. Pure: seed only, the same answer from any village every time.

const RUMOUR_RANGE := 400.0
const HINT_RADIUS := 50      # the map's search circle for a rumour (centre 12-30 blocks off the Barrow)
static var DIRS: Array[String] = ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]

## the nearest Barrow within max_dist of (x, z), or {}
func nearest(x: float, z: float, max_dist := RUMOUR_RANGE) -> Dictionary:
	var best := {}
	var bd := max_dist
	for rz in range(floori((z - max_dist) / REGION), floori((z + max_dist) / REGION) + 1):
		for rx in range(floori((x - max_dist) / REGION), floori((x + max_dist) / REGION) + 1):
			var b := barrow_at(rx, rz)
			if b.is_empty():
				continue
			var d := Vector2(float(b.x) - x, float(b.z) - z).length()
			if d <= bd:
				bd = d
				best = b
	return best

## which way, 8-way, going (dx, dz): north is -z, east is +x (the minimap's and F3's convention)
static func direction_word(dx: float, dz: float) -> String:
	return DIRS[posmod(roundi(atan2(dx, -dz) / (PI / 4.0)), 8)]

static func distance_word(d: float) -> String:
	if d < 160.0:
		return "not far"
	if d < 280.0:
		return "a fair walk"
	return "a long walk"

## a few words for where it is, from the biome over it ("" when there's nothing to say)
static func landmark(biome: int) -> String:
	var words := {WorldGen.BIOME_PLAINS: "across the open grass", WorldGen.BIOME_FOREST: "through the woods",
		WorldGen.BIOME_BIRCH: "past the birch woods", WorldGen.BIOME_TAIGA: "among the pines",
		WorldGen.BIOME_SNOWY: "out in the snow", WorldGen.BIOME_DESERT: "out in the sands",
		WorldGen.BIOME_MOUNTAINS: "up in the hills"}
	return String(words.get(biome, ""))

## what a villager at (x, z) says about the nearest Barrow: {"text", "x", "z", "rx", "rz", "hx", "hz", "hr"} (the
## last three: the map's search circle), or {} if none is near
func rumour(x: float, z: float) -> Dictionary:
	var b := nearest(x, z)
	if b.is_empty():
		return {}
	var dx := float(b.x) - x
	var dz := float(b.z) - z
	var way := direction_word(dx, dz)
	var far := distance_word(Vector2(dx, dz).length())
	var where := landmark(int(b.biome))
	var lead := (where + " to the " + way) if where != "" else ("to the " + way)
	var text := ""
	match int(_r(int(b.rx), int(b.rz), 40) * 3.0):
		0: text = "They say an old barrow lies %s, %s from here." % [lead, far]
		1: text = "My grandmother spoke of a sealed barrow %s. It's %s." % [lead, far]
		_: text = "Folk hear knocking under the ground %s, %s off. A barrow, they reckon." % [lead, far]
	# a search circle for the map: centred a little off the Barrow (so it's still a search), always holding it
	var ha := _r(int(b.rx), int(b.rz), 41) * TAU
	var hd := 12.0 + _r(int(b.rx), int(b.rz), 42) * 18.0
	return {"text": text, "x": int(b.x), "z": int(b.z), "rx": int(b.rx), "rz": int(b.rz),
		"hx": int(b.x) + roundi(sin(ha) * hd), "hz": int(b.z) + roundi(cos(ha) * hd), "hr": HINT_RADIUS}
