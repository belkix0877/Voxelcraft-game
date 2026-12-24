extends RefCounted
## Drowned Hollows (world gen 3, world/hollows.gd): found and deterministic, only in gen 3, the chamber is dry and
## sealed where the water will stand, the U-bend's water stays in its stone lining, the way in is open from the stair
## to the chamber, and the Tide's box (R, WATER_H) is all chamber air or pillar.

var tree: SceneTree
var _chunks := {}

func setup(t: SceneTree) -> void:
	tree = t

## some Hollows of a seed, searched over a square of regions
func _find(seed_value: int, want: int, gen := 3) -> Array:
	var g := WorldGen.new(seed_value)
	g.gen_version = gen
	var out := []
	for rz in range(-6, 7):
		for rx in range(-6, 7):
			var h := g.structures.hollows.hollow_at(rx, rz)
			if not h.is_empty():
				out.append(h)
				if out.size() >= want:
					return out
	return out

## the blocks round a Hollow, generated with the given generation; returns a lookup Callable (x, y, z) -> id
func _area(seed_value: int, h: Dictionary, gen := 3, reach := Hollows.REACH) -> Callable:
	var g := WorldGen.new(seed_value)
	g.gen_version = gen
	_chunks = {}
	for cz in range(floori(float(int(h.z) - reach) / 16.0), floori(float(int(h.z) + reach) / 16.0) + 1):
		for cx in range(floori(float(int(h.x) - reach) / 16.0), floori(float(int(h.x) + reach) / 16.0) + 1):
			var c := Chunk.new(cx, cz)
			g.generate(c)
			c.finish_generation()
			_chunks[Vector2i(cx, cz)] = c
	return func(x: int, y: int, z: int) -> int:
		var c: Chunk = _chunks.get(Vector2i(floori(x / 16.0), floori(z / 16.0)))
		if c == null:
			return -1
		return c.get_block(x - c.cx * 16, y, z - c.cz * 16)

## a cell along the entry direction: u out from the chamber's centre, v across
static func _uv(h: Dictionary, u: int, v: int) -> Vector2i:
	var d: Vector2i = h.dir
	return Vector2i(int(h.x) + d.x * u - d.y * v, int(h.z) + d.y * u + d.x * v)

func test_found_and_deterministic() -> String:
	var a := _find(4242, 4)
	if a.size() < 2: return "only %d Hollows in 169 regions of seed 4242" % a.size()
	var g2 := WorldGen.new(4242)
	g2.gen_version = 3
	for h: Dictionary in a:
		var again := g2.structures.hollows.hollow_at(h.rx, h.rz)
		if JSON.stringify(again) != JSON.stringify(h): return "region %d,%d came out differently the second time" % [h.rx, h.rz]
	return ""

func test_layout_rules() -> String:
	for seed_value in [4242, 1, 77]:
		for h: Dictionary in _find(seed_value, 4):
			if int(h.y0) < Hollows.MIN_Y0: return "chamber floor at %d" % h.y0
			if int(h.y0) + Hollows.CHAMBER_H + Hollows.ROOF + Hollows.COVER > int(h.top) + 8: return "roof too near the surface"
			var s: Vector2i = h.stair
			var p: Vector2i = h.pool
			for q: Vector2i in [s + Vector2i(2, 2), s - Vector2i(2, 2), p + Vector2i(3, 3), p - Vector2i(3, 3)]:
				if absi(q.x - int(h.x)) > Hollows.REACH or absi(q.y - int(h.z)) > Hollows.REACH: return "the stair or pool pokes out of reach"
			for t: Vector2i in h.trees:
				if absi(t.x - int(h.x)) > Hollows.REACH or absi(t.y - int(h.z)) > Hollows.REACH: return "a tree pokes out of reach"
				if absi(t.x - s.x) <= 3 and absi(t.y - s.y) <= 3: return "a tree stands in the shaft head"
	return ""

func test_only_in_gen_3() -> String:
	var h: Dictionary = _find(4242, 1)[0]
	var wall := Vector2i(int(h.x) + Hollows.R + 2, int(h.z))
	var y := int(h.y0) + 2
	var at2 := _area(4242, h, 2, 20)
	if at2.call(wall.x, y, wall.y) == Blocks.DROWNED_SEAL: return "a gen 2 world has a Hollow's wall"
	var at3 := _area(4242, h, 3, 20)
	if at3.call(wall.x, y, wall.y) != Blocks.DROWNED_SEAL: return "a gen 3 world has no Hollow's wall (%d)" % at3.call(wall.x, y, wall.y)
	return ""

func test_chamber_dry_and_sealed() -> String:
	for seed_value in [4242, 77]:
		var h: Dictionary = _find(seed_value, 1)[0]
		var at := _area(seed_value, h)
		var cx := int(h.x)
		var cz := int(h.z)
		var y0 := int(h.y0)
		var air := 0
		var cells := 0
		for dz in range(-Hollows.R - Hollows.WALL, Hollows.R + Hollows.WALL + 1):
			for dx in range(-Hollows.R - Hollows.WALL, Hollows.R + Hollows.WALL + 1):
				var d2 := dx * dx + dz * dz
				if d2 <= Hollows.R * Hollows.R:
					for y in range(y0, y0 + Hollows.CHAMBER_H):
						var id: int = at.call(cx + dx, y, cz + dz)
						cells += 1
						if id == Blocks.AIR: air += 1
						if id == Blocks.WATER: return "seed %d: water in the chamber at %d,%d,%d" % [seed_value, cx + dx, y, cz + dz]
				elif d2 > (Hollows.R + 1) * (Hollows.R + 1) and d2 <= (Hollows.R + Hollows.WALL) * (Hollows.R + Hollows.WALL):
					# the wall behind the inner ring: sealed all the way up past the highest water
					for y in range(y0, y0 + Hollows.WATER_H + 1):
						var id: int = at.call(cx + dx, y, cz + dz)
						if id != Blocks.DROWNED_SEAL: return "seed %d: wall at %d,%d,%d is %d, not Drowned Seal" % [seed_value, cx + dx, y, cz + dz, id]
		if float(air) / cells < 0.85: return "seed %d: only %d of %d chamber cells are air" % [seed_value, air, cells]
	return ""

func test_ubend_holds_its_water() -> String:
	for seed_value in [4242, 77]:
		var h: Dictionary = _find(seed_value, 1)[0]
		var at := _area(seed_value, h)
		var y0 := int(h.y0)
		var t := y0 - 5
		var water := 0
		for u in range(Hollows.R - 1, Hollows.STAIR_U - 3):
			for v in range(0, 2):
				for y in range(t, y0):
					var p := _uv(h, u, v)
					if at.call(p.x, y, p.y) != Blocks.WATER:
						continue
					water += 1
					for n: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(0, -1, 0)]:
						var id: int = at.call(p.x + n.x, y + n.y, p.y + n.z)
						if id == Blocks.AIR: return "seed %d: water at %d,%d,%d can run into air" % [seed_value, p.x, y, p.y]
		if water < 30: return "seed %d: only %d water blocks in the U-bend" % [seed_value, water]
		# the ladder shaft up into the chamber is dry and climbable
		for y in range(t + 2, y0):
			var p := _uv(h, Hollows.R - 1, 0)
			if at.call(p.x, y, p.y) != Blocks.LADDER: return "seed %d: no ladder at %d" % [seed_value, y]
	return ""

func test_way_in_is_open() -> String:
	for seed_value in [4242, 77]:
		var h: Dictionary = _find(seed_value, 1)[0]
		var at := _area(seed_value, h)
		var y0 := int(h.y0)
		var open := [[Hollows.STAIR_U - 2, 0], [Hollows.STAIR_U - 2, 1], [Hollows.STAIR_U - 3, 0], [Hollows.STAIR_U - 4, 1],
			[Hollows.R - 1, 0], [Hollows.R - 1, 1]]
		for uv: Array in open:
			var p := _uv(h, int(uv[0]), int(uv[1]))
			for y in range(y0, y0 + 2):
				if at.call(p.x, y, p.y) != Blocks.AIR: return "seed %d: the way in is blocked at u %d v %d y %d" % [seed_value, uv[0], uv[1], y]
		# the well's surface sits in the landing's floor
		var w := _uv(h, Hollows.STAIR_U - 4, 0)
		if at.call(w.x, y0 - 1, w.y) != Blocks.WATER: return "seed %d: no well in the landing" % seed_value
		# the stair reaches the surface
		var s: Vector2i = h.stair
		if at.call(s.x, int(h.stair_top), s.y) != Hollows.LANTERN: return "seed %d: no lantern on the shaft head" % seed_value
	return ""

func test_tide_box_is_chamber() -> String:
	var h: Dictionary = _find(4242, 1)[0]
	var at := _area(4242, h)
	var c := Hollows.chamber_centre(h)
	var solid_ok := [Blocks.AIR, Blocks.MOSSY_COBBLE, Blocks.COBBLE, Hollows.STONEBRICK, Hollows.LANTERN, Blocks.DROWNED_SEAL]   # the seal: the nook behind the ladder
	for dz in range(-Hollows.R, Hollows.R + 1):
		for dx in range(-Hollows.R, Hollows.R + 1):
			if dx * dx + dz * dz > Hollows.R * Hollows.R:
				continue
			for y in range(c.y, c.y + Hollows.WATER_H):
				var id: int = at.call(c.x + dx, y, c.z + dz)
				if not id in solid_ok: return "the Tide's box holds block %d at %d,%d,%d" % [id, c.x + dx, y, c.z + dz]
			if not Hollows.in_chamber(h, Vector3i(c.x + dx, c.y + 1, c.z + dz)): return "in_chamber disagrees at %d,%d" % [dx, dz]
	return ""

## every step from the door to the surface is there, half a block at a time: the door once took out the steps you
## need to climb back out
func test_stair_goes_all_the_way_up() -> String:
	for seed_value in [4242, 77]:
		var h: Dictionary = _find(seed_value, 1)[0]
		var at := _area(seed_value, h)
		var s: Vector2i = h.stair
		var y0 := int(h.y0)
		var foot := -1
		for v in 2:
			var p := _uv(h, Hollows.STAIR_U - 1, v)
			if at.call(p.x, y0, p.y) == Blocks.AIR: foot = Barrows.RING.find(p - s)
		if foot < 0: return "seed %d: no floor inside the door" % seed_value
		for j in range(1, 2 * (int(h.stair_top) - y0) + 1):
			var p := s + Barrows.RING[posmod(foot - j, 8)]
			var y := y0 + (j - 1) / 2
			var id: int = at.call(p.x, y, p.y)
			if id != (Barrows.COBBLE_SLAB if j % 2 == 1 else Barrows.COBBLE): return "seed %d: step %d, %d above the landing, is block %d" % [seed_value, j, y - y0, id]
			if at.call(p.x, y + 1, p.y) != Blocks.AIR or at.call(p.x, y + 2, p.y) != Blocks.AIR: return "seed %d: no headroom over step %d" % [seed_value, j]
	return ""

## the floor can't be dug deeper than one block: two down you'd sit dry through the flood (Mike's find)
func test_no_dry_pit_in_the_floor() -> String:
	var h: Dictionary = _find(4242, 1)[0]
	var at := _area(4242, h)
	var shaft := [_uv(h, Hollows.R - 1, 0), _uv(h, Hollows.R - 1, 1)]
	for dz in range(-Hollows.R, Hollows.R + 1):
		for dx in range(-Hollows.R, Hollows.R + 1):
			var p := Vector2i(int(h.x) + dx, int(h.z) + dz)
			if dx * dx + dz * dz > Hollows.R * Hollows.R or p in shaft: continue
			var id: int = at.call(p.x, int(h.y0) - 2, p.y)
			if id != Blocks.DROWNED_SEAL: return "block %d under the floor at %d,%d" % [id, dx, dz]
	return ""

## the marsh sits on dry land: nothing of it stands in the sea
func test_marsh_is_dry_land() -> String:
	for seed_value in [4242, 1, 77]:
		var g := WorldGen.new(seed_value)
		for h: Dictionary in _find(seed_value, 5):
			for t: Vector2i in h.trees:
				if g.surface_height(t.x, t.y) <= Hollows.SEA: return "seed %d: a dead tree in the sea at %s" % [seed_value, t]
			if int(h.pool_top) <= Hollows.SEA + 1: return "seed %d: the pool is at sea level" % seed_value
	return ""
