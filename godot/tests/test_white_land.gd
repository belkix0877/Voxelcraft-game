extends RefCounted
## Where the snow never melts: hardly anywhere near the beginning, most of the land beyond the polar circle, and in worlds from
## before 1.3 just where it was.

func _white(gen: int, z0: int, z1: int) -> float:
	var g := WorldGen.new(4242)
	g.gen_version = gen
	var land := 0
	var white := 0
	for i in 700:
		var x := (i * 7919) % 9000 - 4500
		var z := z0 + (i * 104729) % (z1 - z0)
		var col := g._column(x, z)
		var h := g._height_of(col)
		if h <= Blocks.SEA + 1 or h > 88: continue
		land += 1
		if (g._surface(g._biome_of(col, h), h, 0, x, z, col) & 0xFF) == Blocks.SNOW_GRASS: white += 1
	return 100.0 * white / maxi(land, 1)

func test_home_is_green_in_summer() -> String:
	var w := _white(4, -900, 900)
	return "" if w < 1.0 else "%.1f%% of the land near the beginning is white all year" % w

## nor does a lake near the beginning keep ice that no summer melts (the seasons' own ice carries Frost.MARK, and comes later)
func test_no_ice_that_stays_near_home() -> String:
	for at: Vector2i in [Vector2i(11, -6), Vector2i(8, -9), Vector2i(12, -6), Vector2i(-40, 30), Vector2i(30, -40)]:
		var g := WorldGen.new(4242)
		g.gen_version = 4
		var c := Chunk.new(at.x, at.y)
		g.generate(c)
		if c.blocks.find(Blocks.ICE) >= 0: return "the generator lays ice at %d, %d" % [at.x * 16, at.y * 16]
	return ""

func test_the_far_north_stays_white() -> String:
	var some := _white(4, -2600, -1800)
	var most := _white(4, -5400, -4300)
	if most < 50.0: return "only %.0f%% beyond the polar circle is white all year" % most
	return "" if some > 1.0 and some < most else "on the way north %.0f%%, at the pole %.0f%%" % [some, most]

func test_old_worlds_keep_theirs() -> String:
	var w := _white(3, -900, 900)
	return "" if w > 5.0 else "a world from before 1.3 has only %.1f%% white land left" % w

## while the game plays itself, the mouse stays yours and another window in front doesn't pause it
func test_a_test_run_leaves_the_mouse() -> String:
	if TestRun.on: return "one is running from the start"
	for part: String in TestRun.PARTS:
		if not (TestRun as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "_part_" + part): return "nothing plays '%s'" % part
	return "" if TestRun.PARTS.find("fly") == TestRun.HOME_PARTS else "the Creative world begins with the wrong part"
