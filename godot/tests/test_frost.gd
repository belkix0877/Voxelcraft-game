extends RefCounted
## Lakes that freeze over and thaw (world/frost.gd)

## a chunk of ground with a pool three deep in the middle
func _pool(w: VoxelWorld) -> Chunk:
	var c := Chunk.new(0, 0)
	c.blocks.fill(Blocks.AIR)
	c.biome.fill(WorldGen.BIOME_PLAINS)
	for z in 16:
		for x in 16:
			for y in 47:
				var wet := x > 3 and x < 12 and z > 3 and z < 12 and y > (43 if x > 5 else 45)
				c.blocks[x + z * 16 + y * 256] = Blocks.WATER if wet else Blocks.STONE
	c.finish_generation()
	c.stage = Chunk.Stage.READY
	w.chunks[Vector2i(0, 0)] = c
	return c

func _count(b: PackedByteArray, id: int) -> int:
	return b.count(id)

func test_a_pool_freezes_from_the_shore_and_thaws() -> String:
	var w := VoxelWorld.new(4242, 4)
	var c := _pool(w)
	var none: Array[Vector3i] = []
	var own := w.gen.warmth_at(8, 8)
	var was := c.blocks.duplicate()
	var meta := c.meta.duplicate()
	var err := ""
	Frost.apply(c, w.gen, own - 0.2, none)
	if c.blocks != was: err = "it froze when it was warm"
	Frost.apply(c, w.gen, own + 0.026, none)
	var some := _count(c.blocks, Blocks.ICE)
	if (some == 0 or some >= 64) and err == "": err = "%d of 64 frozen on the first cold day: it should begin at the shore" % some
	Frost.apply(c, w.gen, own + 0.2, none)
	if _count(c.blocks, Blocks.ICE) != 64 and err == "": err = "%d of 64 frozen in deep cold" % _count(c.blocks, Blocks.ICE)
	if c.blocks[8 + 8 * 16 + 45 * 256] != Blocks.WATER and err == "": err = "the water under the ice is gone"
	# saved, it's the water
	var saved := Frost.thawed(c)
	if (saved[0] != was or saved[1] != meta) and err == "": err = "the save has ice in it"
	if _count(c.blocks, Blocks.ICE) != 64 and err == "": err = "saving thawed the lake itself"
	Frost.apply(c, w.gen, own - 0.2, none)
	if (c.blocks != was or c.meta != meta) and err == "": err = "it isn't as it was after the thaw"
	# ice that is always there stays
	c.blocks[8 + 8 * 16 + 46 * 256] = Blocks.ICE
	Frost.apply(c, w.gen, own - 0.2, none)
	if c.blocks[8 + 8 * 16 + 46 * 256] != Blocks.ICE and err == "": err = "it thawed ice that isn't winter's"
	if Frost.thawed(c)[0][8 + 8 * 16 + 46 * 256] != Blocks.ICE and err == "": err = "it saved lasting ice as water"
	w.free()
	return err

func test_a_lake_never_closes_over_a_swimmer() -> String:
	var w := VoxelWorld.new(4242, 4)
	var c := _pool(w)
	var s := Seasons.new(w, {"day": 1, "time": 0.5})
	w.frost_line = w.gen.warmth_at(8, 8) + 0.3
	w.swimmer = Vector3i(8, 45, 8)
	s.frost.freshen(c)

	var open := c.blocks.slice(46 * 256, 47 * 256).count(Blocks.WATER)
	w.swimmer = Vector3i(0, -99, 0)
	s.frost.freshen(c)
	var left := c.blocks.slice(46 * 256, 47 * 256).count(Blocks.WATER)
	s.world = null; s.frost.world = null; s.stop(); w.free()
	if open < 40: return "only %d open round a swimmer" % open
	return "" if left == 0 else "%d still open once they are out" % left

func test_a_light_a_roof_and_a_current_keep_water_open() -> String:
	var w := VoxelWorld.new(4242, 4)
	var c := _pool(w)
	var own := w.gen.warmth_at(8, 8)
	var at := func(x: int, y: int, z: int) -> int: return x + z * 16 + y * 256
	c.blocks[at.call(5, 50, 5)] = Blocks.STONE            # a roof, high up
	c.meta[at.call(10, 46, 10)] = 2                       # running water
	c.finish_generation()
	var lamps: Array[Vector3i] = [Vector3i(11, 47, 4)]
	Frost.apply(c, w.gen, own + 0.2, lamps)
	var got := [c.blocks[at.call(5, 46, 5)], c.blocks[at.call(10, 46, 10)], c.blocks[at.call(9, 46, 6)], c.blocks[at.call(5, 46, 11)]]
	w.free()
	return "" if got == [Blocks.WATER, Blocks.WATER, Blocks.WATER, Blocks.ICE] else "under a roof, running, by a light, open: %s" % str(got)
