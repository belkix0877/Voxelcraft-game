extends RefCounted
## The rings of stones at the poles (world/pole_rings.gd): there, whole, clear of everything else, and true to the sun.

func _gen(sd: int, ver := 4) -> WorldGen:
	var g := WorldGen.new(sd)
	g.gen_version = ver
	return g

## the blocks round a ring, generated as the game does
func _block(g: WorldGen, cache: Dictionary, x: int, y: int, z: int) -> int:
	var k := Vector2i(floori(x / 16.0), floori(z / 16.0))
	if not cache.has(k):
		var c := Chunk.new(k.x, k.y)
		g.generate(c)
		cache[k] = c
	return cache[k].blocks[(x & 15) + (z & 15) * 16 + y * 256]

func test_one_wherever_you_reach_a_pole() -> String:
	var flat := 0
	for sd: int in [1, 99, 4242]:
		var g := _gen(sd)
		for pole: int in [0, 1, -1]:
			var z: int = PoleRings.POLE + pole * PoleRings.POLE_STEP
			if absf(absf(Globe.lat(z)) - 90.0) > 0.1: return "pole %d isn't one" % pole
			for k in range(-3, 4):
				var r := g.structures.rings.ring_at(k, pole)
				if absi(r.z - z) > PoleRings.AWAY: return "seed %d: no ring %d at pole %d" % [sd, k, pole]
				if r.north != (Globe.lat(z) > 0.0): return "the wrong way round"
				if g.structures.rings.near(r.x - 1, r.z - 1, r.x + 1, r.z + 1, 0).size() != 1: return "near() misses it"
				if g.surface_height(r.x, r.z) > Structures.SEA: flat += 1
	print("    %d of 63 on dry land" % flat)
	return "" if flat > 40 else "only %d of 63 on dry land" % flat

func test_the_whole_ring_stands() -> String:
	for sd: int in [1, 99, 4242]:
		var g := _gen(sd)
		for pole: int in [0, 1]:
			var r := g.structures.rings.ring_at(0, pole)
			var cache := {}
			var at: Array = [[Vector2i.ZERO, PoleRings.TALL]]
			for s in PoleRings.stones(r.north): at.append([s, PoleRings.MIDNIGHT if at.size() == 1 else PoleRings.LOW])
			var taken := {}
			for a: Array in at:
				taken[a[0]] = true
				for up in range(1, a[1] + 1):
					if not _block(g, cache, r.x + a[0].x, r.y + up, r.z + a[0].y) in [Blocks.STONE, Blocks.MOSSY_COBBLE]: return "seed %d: a hole in the stone at %s" % [sd, a[0]]
				if _block(g, cache, r.x + a[0].x, r.y + a[1] + 1, r.z + a[0].y) != Blocks.AIR: return "something on the stone at %s" % a[0]
			if taken.size() != 13: return "%d stones" % taken.size()
			for dz in range(-9, 10):
				for dx in range(-9, 10):
					if dx * dx + dz * dz > 90 or taken.has(Vector2i(dx, dz)): continue
					if _block(g, cache, r.x + dx, r.y, r.z + dz) != Blocks.SNOW_GRASS: return "the ground isn't level at %d %d" % [dx, dz]
					for up in range(1, 12):
						if _block(g, cache, r.x + dx, r.y + up, r.z + dz) != Blocks.AIR: return "seed %d: something in the ring at %d %d %d" % [sd, dx, up, dz]
			# no crown is left hanging where a trunk was taken away
			for dz in range(-13, 14):
				for dx in range(-13, 14):
					for up in range(-3, 14):
						var id := _block(g, cache, r.x + dx, r.y + up, r.z + dz)
						if dx * dx + dz * dz < 145 and id in [Blocks.LOG, Blocks.PINE_LOG]: return "seed %d: a trunk at %d %d" % [sd, dx, dz]
	return ""

## on midsummer's day the tall stone's shadow falls on each stone at its hour, at both poles
func test_the_shadow_goes_round() -> String:
	var w := VoxelWorld.new(1, 4)
	var s := Seasons.new(w, {"day": 1, "time": 0.5})
	var out := ""
	for north in [true, false]:
		s.lat = 90.0 if north else -90.0
		s.today = 1.0 - s.from + (15.0 if north else 45.0) + Seasons.YEAR
		var i := 0
		for stone in PoleRings.stones(north):
			var sun := s.sun_dir(i / 12.0)
			if sun.y < 0.05: out = "the sun is down at hour %d" % (i * 2)
			var reach := PoleRings.TALL * Vector2(sun.x, sun.z).length() / sun.y       # how long the shadow is
			var to := -Vector2(sun.x, sun.z).normalized()
			if reach < PoleRings.R - 1.0: out = "hour %d: the shadow is only %.1f long" % [i * 2, reach]
			if absf(to.cross(Vector2(stone))) > 0.75 or to.dot(Vector2(stone)) < 7.0: out = "hour %d: the shadow misses its stone" % (i * 2)
			i += 1
	s.stop()
	w.free()
	return out

func test_older_worlds_have_none() -> String:
	var g := _gen(99, 3)
	var r := _gen(99).structures.rings.ring_at(0, 0)
	var c := Chunk.new(floori(r.x / 16.0), floori(r.z / 16.0))
	g.generate(c)
	for up in range(1, 8):
		if c.blocks[(r.x & 15) + (r.z & 15) * 16 + (r.y + up) * 256] == Blocks.MOSSY_COBBLE: return "a ring in a 1.2 world"
	return ""

## the map takes you there from the bottom of a mine: over the sea's ice and the tall stone, not into them
func test_the_map_lands_you_over_it() -> String:
	var g := WorldGen.new(4242)
	g.gen_version = 4
	for k in range(-2, 3):
		var r := g.structures.rings.ring_at(k, 0)
		for o: Vector2i in [Vector2i.ZERO, Vector2i(0, 40)]:
			var x := int(r.x) + o.x
			var z := int(r.z) + o.y
			var c := Chunk.new(x >> 4, z >> 4)
			g.generate(c)
			c.finish_generation()
			if Navigation.arrive(g, x, z) <= c.surface_y(x & 15, z & 15) + 1: return "you'd land in the ground at %d %d" % [x, z]
	return ""
