class_name BurrowRooms
extends RefCounted
## The forgotten rooms under a Mossling's map scrap (docs/design/BURROW-TRIPS.md): what they look like, where one may lie,
## and whether the ground there is still as the world made it. World generation knows nothing of them. A room is dug when
## you first come near, and only into solid ground nobody has touched: the chunks are made again on a worker thread and
## compared block by block with what's there. Burrows (world/burrows.gd) keeps the circles and says when.

static var KINDS: Array[String] = ["store", "grotto", "nook"]
const NAMES := {"store": "an old digger's store", "grotto": "a glowcap grotto", "nook": "a flooded nook"}
## a room and all its fittings lie between these two corners, measured from the middle of its floor
const LO := Vector3i(-5, -4, -5)
const HI := Vector3i(5, 4, 5)
const EDGE := 8                      # so many blocks round it must be untouched as well
const DEPTH := Vector2i(10, 18)      # the floor's depth under the lowest ground above it
const RING := 50                     # the search circle
const CHEST_AT := {"store": Vector3i(-3, 0, 0), "grotto": Vector3i(-3, 0, 0), "nook": Vector3i(-4, 0, 0)}
const NEAR := 150.0
const FAR := 400.0

# (static var, not const: jobs read these. See test_worker_tables_not_read_only)
static var GROUND: Array[int] = [Blocks.GRASS, Blocks.SNOW_GRASS, Blocks.DIRT, 64, Blocks.BURNT_GROUND]      # (64: a worn path)
static var COVER: Array[int] = [Blocks.AIR, 30, 31, 32, 33, 34, 35, 36, 37, Blocks.IVY]                       # what grows on it
static var WOOD: Array[int] = [7, 8, 24, 25, 27, 28, 89]
static var HOLDS: Array[int] = [Blocks.CHEST, Blocks.FURNACE, Blocks.FURNACE_LIT, 79, 80]
static var LOOSE: Array[int] = [5, 17]    # sand and gravel fall

const LOG := 7
const PLANKS := 9
const TABLE := 18
const LANTERN := 39
const BEDROLL := 41
const CLAY := 42
const HAY := 50
const MOSSY := 53
const SLAB := 55
const LADDER := 62
const SHELVES := 65
const GLOWCAP := 69
const FACES_EAST := 3

# ───────────────────────── where ─────────────────────────

## a place for a room about 150 to 400 blocks from (x, z), by the world's own heights and biomes (nothing is loaded for
## it): on land, away from villages and from the great ruins. {"x", "z", "hx", "hz"} or {}
static func choose(gen: WorldGen, x: float, z: float, rng: RandomNumberGenerator) -> Dictionary:
	for i in 80:
		var a := rng.randf() * TAU
		var r := rng.randf_range(NEAR + 30.0, FAR - 30.0)
		var at := Vector2i(floori(x + sin(a) * r), floori(z + cos(a) * r))
		if not fits(gen, at.x, at.y):
			continue
		var b := rng.randf() * TAU
		var off := rng.randf_range(12.0, 30.0)
		return {"x": at.x, "z": at.y, "hx": at.x + roundi(sin(b) * off), "hz": at.y + roundi(cos(b) * off)}
	return {}

static func fits(gen: WorldGen, x: int, z: int) -> bool:
	var ci := gen.column_info(x, z)
	if int(ci.y) in [WorldGen.BIOME_OCEAN, WorldGen.BIOME_BEACH, WorldGen.BIOME_RIVER] or lowest(gen, x, z) < 32:
		return false
	var st := gen.structures
	for v: Dictionary in st.villages_near(x - 100, z - 100, x + 100, z + 100):
		if Vector2(float(v.x) - x, float(v.z) - z).length() < 100.0: return false
	if gen.gen_version >= 2 and not st.barrows.barrows_near(x - 16, z - 16, x + 16, z + 16).is_empty(): return false
	return gen.gen_version < 3 or st.hollows.hollows_near(x - 16, z - 16, x + 16, z + 16).is_empty()

## the lowest ground over a room there
static func lowest(gen: WorldGen, x: int, z: int) -> int:
	var low := 999
	for dz in [-10, 0, 10]:
		for dx in [-10, 0, 10]:
			low = mini(low, gen.surface_height(x + dx, z + dz))
	return low

## the n-th place to try in a circle: first the one chosen, then others inside the ring
static func spot(circle: Dictionary, n: int) -> Vector2i:
	if n == 0:
		return Vector2i(circle.x, circle.z)
	var a := fposmod(n * 2.39996, TAU)                       # round and outwards, never twice the same way
	var r := 6.0 + 34.0 * sqrt(fposmod(n * 0.137, 1.0))
	return Vector2i(int(circle.hx) + roundi(sin(a) * r), int(circle.hz) + roundi(cos(a) * r))

## for a worker thread: may a room lie under (x, z)? `now` is [[cx, cz, blocks]] as the world stands. The floor's height, or
## -1: the place has to suit, the ground has to be solid all round, and nobody may have touched it
static func look(gen: WorldGen, x: int, z: int, now: Array) -> int:
	if not fits(gen, x, z): return -1
	var y := solid_depth(gen, x, z, now)
	return y if y > 0 and untouched(gen, Vector3i(x, y, z), now) else -1

## the first depth there with solid ground all round a room, or -1
static func solid_depth(gen: WorldGen, x: int, z: int, now: Array) -> int:
	var low := lowest(gen, x, z)
	for d in range(DEPTH.x, DEPTH.y + 1, 2):
		var y := low - d
		if y + LO.y - EDGE < 2: break
		if now.all(func(e): return _all_solid(e, Vector3i(x, y, z))): return y
	return -1

static func _all_solid(e: Array, o: Vector3i) -> bool:
	var blocks: PackedByteArray = e[2]
	for y in range(o.y + LO.y - 2, o.y + HI.y + 3):
		for z in range(maxi(o.z + LO.z - 2 - int(e[1]) * 16, 0), mini(o.z + HI.z + 2 - int(e[1]) * 16, 15) + 1):
			for x in range(maxi(o.x + LO.x - 2 - int(e[0]) * 16, 0), mini(o.x + HI.x + 2 - int(e[0]) * 16, 15) + 1):
				if Blocks.opaque[blocks[Blocks.index(x, y, z)]] == 0: return false
	return true

# ───────────────────────── is it untouched? ─────────────────────────

static func chunks_of(o: Vector3i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cz in range((o.z + LO.z - EDGE) >> 4, ((o.z + HI.z + EDGE) >> 4) + 1):
		for cx in range((o.x + LO.x - EDGE) >> 4, ((o.x + HI.x + EDGE) >> 4) + 1):
			out.append(Vector2i(cx, cz))
	return out

## makes each chunk again, one after another, and
## compares the room and its edge. Any difference underground, and anything that holds things, means no
static func untouched(gen: WorldGen, o: Vector3i, now: Array) -> bool:
	for e: Array in now:
		var made := Chunk.new(e[0], e[1])
		gen.generate(made)
		made.finish_generation()
		if not same(made, e[2], o): return false
	return true

static func same(made: Chunk, now: PackedByteArray, o: Vector3i) -> bool:
	var x0 := maxi(o.x + LO.x - EDGE - made.cx * 16, 0)
	var x1 := mini(o.x + HI.x + EDGE - made.cx * 16, 15)
	var z0 := maxi(o.z + LO.z - EDGE - made.cz * 16, 0)
	var z1 := mini(o.z + HI.z + EDGE - made.cz * 16, 15)
	for y in range(maxi(o.y + LO.y - EDGE, 0), mini(o.y + HI.y + EDGE, Blocks.CH - 1) + 1):
		for z in range(z0, z1 + 1):
			var row := z * Blocks.CS + y * Blocks.AREA
			for x in range(x0, x1 + 1):
				var was := made.blocks[row + x]
				var is_now := now[row + x]
				if HOLDS.has(was) or HOLDS.has(is_now): return false
				if was != is_now and not grown(made, x, y, z, was, is_now): return false
	return true

## a change the land makes by itself: paths, burnt ground, grass, flowers and ivy at the surface, and what fire or an axe
## does to a tree. (Felling a tree isn't building.)
static func grown(made: Chunk, x: int, y: int, z: int, was: int, is_now: int) -> bool:
	if WOOD.has(was): return WOOD.has(is_now) or COVER.has(is_now)
	var top := made.heights[x + z * Blocks.CS]
	while top > 0 and WOOD.has(made.blocks[x + z * Blocks.CS + top * Blocks.AREA]): top -= 1      # (under a tree: its ground)
	while top > 0 and Blocks.opaque[made.blocks[x + z * Blocks.CS + top * Blocks.AREA]] == 0: top -= 1
	if y == top: return GROUND.has(was) and GROUND.has(is_now)
	return y > top and COVER.has(was) and COVER.has(is_now)

# ───────────────────────── what they look like ─────────────────────────

## a room's blocks: {Vector3i from the middle of its floor: [block, meta]}
static func layout(kind: String, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	match kind:
		"grotto": return _grotto(rng)
		"nook": return _nook(rng)
	return _store(rng)

static func _pick(rng: RandomNumberGenerator, ids: Array) -> int:
	return ids[rng.randi() % ids.size()]

## a digger lived here: boards on the floor, props under a sagging roof, a bench with a lamp, a bed of straw, and the way
## out fallen in
static func _store(rng: RandomNumberGenerator) -> Dictionary:
	var c := {}
	for z in range(-3, 4):
		for x in range(-4, 5):
			for y in range(-1, 4):
				var wall := absi(x) == 4 or absi(z) == 3
				var id := Blocks.AIR
				if y == -1: id = Blocks.DIRT if wall or rng.randf() < 0.22 else PLANKS
				elif y == 3: id = PLANKS if x in [-3, 0, 3] and not wall else Blocks.DIRT
				elif wall: id = Blocks.COBBLE if y == 0 and rng.randf() < 0.75 else (Blocks.STONE if rng.randf() < 0.12 else Blocks.DIRT)
				c[Vector3i(x, y, z)] = [id, 0]
	for x in [-3, 0, 3]:                                     # the props, one of them long broken off
		for z in [-2, 2]:
			for y in 3:
				if x == 0 and z == 2 and y > 0: continue
				c[Vector3i(x, y, z)] = [LOG, 0]
	# where the way in came down: rubble spilling out of the wall, a ladder that goes nowhere
	for p in [Vector3i(3, 0, -1), Vector3i(3, 0, 0), Vector3i(3, 0, 1), Vector3i(3, 1, 0), Vector3i(3, 1, -1), Vector3i(2, 0, 0), Vector3i(3, 2, -1)]:
		c[p] = [_pick(rng, [Blocks.COBBLE, Blocks.COBBLE, Blocks.DIRT]), 0]
	c[Vector3i(2, 0, 1)] = [SLAB, 0]
	c[Vector3i(-1, 0, -2)] = [TABLE, 0]
	c[Vector3i(-1, 1, -2)] = [LANTERN, 0]
	c[Vector3i(1, 0, -2)] = [SHELVES, 0]
	c[Vector3i(1, 1, -2)] = [SLAB, 0]
	c[Vector3i(-3, 0, 1)] = [HAY, 0]
	c[Vector3i(-2, 0, 2)] = [HAY, 0]
	c[Vector3i(-1, 0, 2)] = [SLAB, 0]
	c[CHEST_AT.store] = [Blocks.CHEST, FACES_EAST]
	return c

## a round cave with nothing but its own light: glowcaps on banks of earth, a pool, moss on the walls
static func _grotto(rng: RandomNumberGenerator) -> Dictionary:
	var c := {}
	var air := func(x: int, y: int, z: int) -> bool:
		return y >= 0 and pow(x / 5.0, 2.0) + pow((y - 0.4) / 3.3, 2.0) + pow(z / 4.7, 2.0) < 1.0
	for y in range(-2, 5):
		for z in range(-5, 6):
			for x in range(-5, 6):
				if air.call(x, y, z):
					c[Vector3i(x, y, z)] = [Blocks.AIR, 0]
				elif air.call(x + 1, y, z) or air.call(x - 1, y, z) or air.call(x, y, z + 1) or air.call(x, y, z - 1) or air.call(x, y - 1, z):
					c[Vector3i(x, y, z)] = [MOSSY if rng.randf() < 0.45 else Blocks.STONE, 0]
				elif air.call(x, y + 1, z):
					c[Vector3i(x, y, z)] = [_pick(rng, [Blocks.DIRT, Blocks.DIRT, Blocks.DIRT, MOSSY]), 0]
	for p in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(0, 1), Vector2i(1, 0)]:      # the pool
		c[Vector3i(p.x, -1, p.y)] = [Blocks.WATER, 0]
		c[Vector3i(p.x, -2, p.y)] = [CLAY, 0]
		for q in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := Vector3i(p.x + q.x, -1, p.y + q.y)
			if c.get(n, [0])[0] != Blocks.WATER and rng.randf() < 0.5: c[n] = [CLAY, 0]
	var chest: Vector3i = CHEST_AT.grotto
	for z in range(-5, 6):                                   # banks along the wall, a step high
		for x in range(-5, 6):
			var p := Vector3i(x, 0, z)
			if c.get(p, [-1])[0] != Blocks.AIR or Vector2(x, z).length() < 3.1 or absi(z) <= 1: continue
			if c.get(p + Vector3i.UP, [-1])[0] == Blocks.AIR and rng.randf() < 0.7: c[p] = [Blocks.DIRT, 0]
	var beds := []
	for p: Vector3i in c:
		var over := p + Vector3i.UP
		if c[p][0] == Blocks.DIRT and p.y <= 0 and c.get(over, [-1])[0] == Blocks.AIR and over != chest and over != chest + Vector3i.RIGHT:
			beds.append(over)
	for i in mini(13, beds.size()):
		var k := rng.randi() % beds.size()
		c[beds[k]] = [GLOWCAP, 0]
		beds.remove_at(k)
	c[chest + Vector3i.DOWN] = [MOSSY, 0]
	c[chest] = [Blocks.CHEST, FACES_EAST]
	return c

## still, dark water three deep, a ledge of old stone, and the end of a jetty somebody built
static func _nook(rng: RandomNumberGenerator) -> Dictionary:
	var c := {}
	var open := func(x: int, y: int, z: int) -> bool:
		if y < 0: return x > -2 and pow((x - 1.2) / 3.9, 2.0) + pow(y / 3.9, 2.0) + pow(z / 4.3, 2.0) < 1.0
		return pow(x / 5.0, 2.0) + pow((y - 0.2) / 3.4, 2.0) + pow(z / 4.6, 2.0) < 1.0
	for y in range(-4, 5):
		for z in range(-5, 6):
			for x in range(-5, 6):
				var p := Vector3i(x, y, z)
				if open.call(x, y, z):
					c[p] = [Blocks.WATER if y < 0 else Blocks.AIR, 0]
				elif open.call(x, y + 1, z):
					c[p] = [_pick(rng, [MOSSY, Blocks.COBBLE, Blocks.STONE]) if y == -1 else _pick(rng, [CLAY, CLAY, Blocks.STONE, MOSSY]), 0]
				elif open.call(x + 1, y, z) or open.call(x - 1, y, z) or open.call(x, y, z + 1) or open.call(x, y, z - 1) or open.call(x, y - 1, z):
					c[p] = [MOSSY if rng.randf() < (0.6 if y < 1 else 0.2) else Blocks.STONE, 0]
	c[Vector3i(-1, -1, 0)] = [PLANKS, 0]                     # the jetty, and one post still standing further out
	c[Vector3i(0, -1, 0)] = [PLANKS, 0]
	for y in range(-3, 1):
		if c.get(Vector3i(2, y, 0), [-1])[0] in [Blocks.WATER, Blocks.AIR]: c[Vector3i(2, y, 0)] = [LOG, 0]
	c[Vector3i(2, 1, 0)] = [LANTERN, 0]
	c[Vector3i(-3, 0, -2)] = [LANTERN, 0]
	c[CHEST_AT.nook] = [Blocks.CHEST, FACES_EAST]
	return c

## digs the room out at `o` (the middle of its floor)
static func dig(world: VoxelWorld, o: Vector3i, cells: Dictionary) -> void:
	var by := {}
	var turned := []
	for p: Vector3i in cells:
		var e: Array = cells[p]
		if not by.has(e[0]): by[e[0]] = [] as Array[Vector3i]
		by[e[0]].append(o + p)
		if e[1] != 0: turned.append([o + p, e[1]])
	# sand and gravel next to it would come down the first time somebody touches them
	var firm: Array[Vector3i] = []
	for y in range(LO.y - 1, HI.y + 2):
		for z in range(LO.z - 1, HI.z + 2):
			for x in range(LO.x - 1, HI.x + 2):
				var p := Vector3i(x, y, z)
				if not cells.has(p) and LOOSE.has(world.get_block(o.x + x, o.y + y, o.z + z)): firm.append(o + p)
	world.fill(firm, Blocks.STONE)
	for id: int in by: world.fill(by[id], id)
	for t: Array in turned: world.set_meta_at(t[0].x, t[0].y, t[0].z, t[1])

# ───────────────────────── what's in the chest ─────────────────────────

## [item, fewest, most]; the last is the thing found nowhere else (left out until there's such an item)
static var HOLD := {
	"store": [["TORCH", 6, 12], ["COAL", 3, 7], ["IRON_DUST", 2, 4], ["BREAD", 1, 3], ["LADDER", 3, 6], ["DIGGERS_WHISTLE", 1, 1]],
	"grotto": [["GLOWCAP", 3, 6], ["BONE_MEAL", 3, 6], ["AMBER", 1, 2], ["SEEDS", 3, 6], ["GLOWCAP_JAR", 1, 1]],
	"nook": [["CLAY_BALL", 5, 10], ["BONE", 2, 4], ["GOLD_DUST", 1, 3], ["LANTERN", 1, 2], ["PEBBLE_FISH", 1, 1]],
}

static func fill_chest(kind: String, slots: Array, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 1
	for e: Array in HOLD.get(kind, HOLD.store):
		var id := int(Data.item_ids.get(e[0], Data.block_ids.get(e[0], 0)))
		if id <= 0: continue
		var i := rng.randi() % slots.size()
		while slots[i] != null: i = (i + 1) % slots.size()
		slots[i] = Items.mk_stack(id, rng.randi_range(int(e[1]), int(e[2])))
