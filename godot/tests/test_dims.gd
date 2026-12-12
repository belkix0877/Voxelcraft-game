extends RefCounted
## The Emberdeep and the Skyreach generators: deterministic (the same seed gives the same blocks, also
## when chunks are generated on worker threads at once), the right blocks in the right places (a lava sea
## at its level, ashstone hills, ember ore, aetherite; voidstone islands with skymoss tops in an empty
## void), spawns on solid ground, and each dimension's look and portal rules.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _gen(dim: String, seed_value: int, cx: int, cz: int) -> Chunk:
	var g := Dims.make_gen(dim, seed_value)
	var c := Chunk.new(cx, cz)
	g.generate(c)
	return c

func _count(chunks: Array, id: int) -> int:
	var n := 0
	for c: Chunk in chunks:
		n += c.blocks.count(id)
	return n

func test_generators_are_deterministic() -> String:
	for dim in [Dims.EMBER, Dims.SKY]:
		for p in [Vector2i(0, 0), Vector2i(-3, 5), Vector2i(7, -2)]:
			var a := _gen(dim, 1234, p.x, p.y)
			var b := _gen(dim, 1234, p.x, p.y)
			if a.blocks != b.blocks or a.meta != b.meta:
				return "%s chunk %s differs between two runs" % [dim, p]
		var c1 := _gen(dim, 1234, 2, 2)
		var c2 := _gen(dim, 999, 2, 2)
		var c3 := _gen(dim, 1234, 9, 9)
		if c1.blocks == c2.blocks and c1.blocks == c3.blocks:
			return "%s ignores the seed" % dim
	return ""

func test_generators_are_thread_safe() -> String:
	for dim in [Dims.EMBER, Dims.SKY]:
		var g := Dims.make_gen(dim, 77)
		var out: Array[Chunk] = []
		for i in 12:
			out.append(Chunk.new(i % 4 - 2, i / 4 - 1))
		var task := func(i: int) -> void: g.generate(out[i])
		var id := WorkerThreadPool.add_group_task(task, out.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(id)
		for c in out:
			var solo := _gen(dim, 77, c.cx, c.cz)
			if solo.blocks != c.blocks:
				return "%s chunk %d,%d differs when generated on worker threads" % [dim, c.cx, c.cz]
	return ""

func test_emberdeep_blocks() -> String:
	var chunks := []
	for cz in range(-3, 3):
		for cx in range(-3, 3):
			chunks.append(_gen(Dims.EMBER, 4242, cx, cz))
	for id in [Dims.ASHSTONE, Dims.CINDER, Dims.EMBER_ORE, Blocks.LAVA, Blocks.BEDROCK, Dims.GLOWCAP]:
		if _count(chunks, id) == 0:
			return "no %s in 36 Emberdeep chunks" % Data.blocks[id].name
	# no overworld blocks
	for id in [Blocks.GRASS, Blocks.STONE, Blocks.WATER, Blocks.DIRT]:
		if _count(chunks, id) > 0:
			return "%s in the Emberdeep" % Data.blocks[id].name
	# the lava sea: every column that is low is filled with lava up to LAVA_Y, nothing above it there
	var c: Chunk = chunks[0]
	c.finish_generation()
	var sea := 0
	for i in Blocks.AREA:
		var x := i & 15
		var z := i >> 4
		if c.get_block(x, Dims.LAVA_Y, z) == Blocks.LAVA:
			sea += 1
			if c.get_block(x, Dims.LAVA_Y + 1, z) != Blocks.AIR:
				return "something sits on the lava sea at %d,%d" % [x, z]
	print("  emberdeep: %d ashstone, %d lava, %d ember ore, %d aetherite, %d glowcaps, %d charwood in 36 chunks" % [
		_count(chunks, Dims.ASHSTONE), _count(chunks, Blocks.LAVA), _count(chunks, Dims.EMBER_ORE), _count(chunks, Dims.AETHER_ORE),
		_count(chunks, Dims.GLOWCAP), _count(chunks, Dims.CHARWOOD)])
	# aetherite only deep down (rare: look wider)
	var deep := 0
	for cz in range(-8, 8):
		for cx in range(-8, 8):
			var ch := _gen(Dims.EMBER, 4242, cx, cz)
			deep += ch.blocks.count(Dims.AETHER_ORE)
			var i := ch.blocks.find(Dims.AETHER_ORE)
			while i >= 0:
				if (i >> 8) >= roundi(18.0 * Dims.VS):
					return "aetherite too high (y %d)" % (i >> 8)
				i = ch.blocks.find(Dims.AETHER_ORE, i + 1)
	if deep == 0:
		return "no aetherite in 256 Emberdeep chunks"
	return ""

func test_skyreach_blocks() -> String:
	var chunks := []
	for cz in range(-3, 3):
		for cx in range(-3, 3):
			chunks.append(_gen(Dims.SKY, 4242, cx, cz))
	for id in [Dims.VOIDSTONE, Dims.SKYMOSS, Dims.BLOOM_LEAVES, Blocks.BIRCH_LOG]:
		if _count(chunks, id) == 0:
			return "no %s in 36 Skyreach chunks" % Data.blocks[id].name
	for id in [Blocks.BEDROCK, Blocks.LAVA, Blocks.WATER, Blocks.STONE, Blocks.GRASS]:
		if _count(chunks, id) > 0:
			return "%s in the Skyreach" % Data.blocks[id].name
	# a void below the islands: nothing at the bottom of the world
	for c: Chunk in chunks:
		for y in 10:
			for i in Blocks.AREA:
				if c.blocks[i + y * Blocks.AREA] != Blocks.AIR:
					return "the Skyreach has ground at y %d" % y
	# skymoss is always on top of voidstone (or ore), with air above
	var c0: Chunk = chunks[21]
	for i in c0.blocks.size():
		if c0.blocks[i] == Dims.SKYMOSS and i + Blocks.AREA < c0.blocks.size():
			var up := c0.blocks[i + Blocks.AREA]
			if Blocks.solid[up] == 1 and up != Dims.CRYSTAL and up != Blocks.BIRCH_LOG and up != Dims.BLOOM_LEAVES:
				return "skymoss buried under %s" % Data.blocks[up].name
	# crystals (rare): look wider
	var crystals := 0
	for cz in range(-6, 6):
		for cx in range(-6, 6):
			crystals += _gen(Dims.SKY, 4242, cx, cz).blocks.count(Dims.CRYSTAL)
	if crystals == 0:
		return "no sky crystals in 144 chunks"
	return ""

func test_spawns_on_solid_ground() -> String:
	for dim in [Dims.EMBER, Dims.SKY]:
		for s in [1, 4242, 90210]:
			var g := Dims.make_gen(dim, s)
			var sp := g.find_spawn()
			var c := Chunk.new(floori(sp.x / 16.0), floori(sp.z / 16.0))
			g.generate(c)
			var lx := floori(sp.x) - c.cx * 16
			var lz := floori(sp.z) - c.cz * 16
			var below := c.get_block(lx, floori(sp.y) - 1, lz)
			if Blocks.solid[below] == 0 or below == Blocks.LAVA:
				return "%s seed %d spawn %s stands on %s" % [dim, s, sp, Data.blocks[below].name]
			if dim == Dims.EMBER and sp.y <= Dims.LAVA_Y + 1:
				return "Emberdeep spawn at the lava line (%s)" % sp
	return ""

func test_dimension_rules() -> String:
	if Dims.portal_target(Dims.EMBER_PORTAL, Dims.OVER) != Dims.EMBER: return "ember portal from the overworld"
	if Dims.portal_target(Dims.SKY_PORTAL, Dims.OVER) != Dims.SKY: return "rift from the overworld"
	if Dims.portal_target(Dims.EMBER_PORTAL, Dims.EMBER) != Dims.OVER: return "ember portal back home"
	if Dims.portal_target(Dims.SKY_PORTAL, Dims.SKY) != Dims.OVER: return "rift back home"
	if Dims.frame_of(Dims.EMBER_PORTAL) != Dims.BASALT or Dims.frame_of(Dims.SKY_PORTAL) != Dims.EMBER_BRICKS: return "frames"
	if Dims.portal_for_key(int(Data.item_ids.EMBER_STRIKER)) != Dims.EMBER_PORTAL: return "striker"
	if Dims.portal_for_key(int(Data.item_ids.RIFT_KEY)) != Dims.SKY_PORTAL: return "rift key"
	if Dims.portal_for_key(int(Data.item_ids.BOW)) != 0: return "a bow lights portals"
	if Dims.save_dir("user://worlds/x", Dims.OVER) != "user://worlds/x": return "overworld folder"
	if Dims.save_dir("user://worlds/x", Dims.EMBER) != "user://worlds/x/dims/ember": return "ember folder"
	if not (Dims.make_gen(Dims.EMBER, 1) is EmberGen) or not (Dims.make_gen(Dims.SKY, 1) is SkyGen): return "generators"
	# block ids match the data
	var ids := {"BASALT": Dims.BASALT, "ASHSTONE": Dims.ASHSTONE, "CINDER": Dims.CINDER, "EMBER_ORE": Dims.EMBER_ORE,
		"GLOWCAP": Dims.GLOWCAP, "CHARWOOD": Dims.CHARWOOD, "EMBER_BRICKS": Dims.EMBER_BRICKS, "EMBER_PORTAL": Dims.EMBER_PORTAL,
		"VOIDSTONE": Dims.VOIDSTONE, "SKYMOSS": Dims.SKYMOSS, "CRYSTAL": Dims.CRYSTAL, "BLOOM_LEAVES": Dims.BLOOM_LEAVES,
		"SKY_PORTAL": Dims.SKY_PORTAL, "AETHER_ORE": Dims.AETHER_ORE}
	for k in ids:
		if int(Data.block_ids[k]) != int(ids[k]):
			return "Dims.%s is %d, the data says %d" % [k, ids[k], Data.block_ids[k]]
	return ""
