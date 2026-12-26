extends RefCounted
## Rain seen from indoors: the drops know the roofs (world/rain_cover.gd).

var tree: SceneTree
var world: VoxelWorld
const O := Vector3i(8, 90, 8)

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame

## a hut 7 x 7 on open ground, its roof (of `roof`) 4 above the floor
func _hut(roof: int) -> void:
	for z in range(-7, 8):
		for x in range(-7, 8):
			world.set_block(O.x + x, O.y - 1, O.z + z, Blocks.STONE)
			for y in range(0, 12): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)
	for z in range(-3, 4):
		for x in range(-3, 4):
			world.set_block(O.x + x, O.y + 4, O.z + z, roof)
			if absi(x) == 3 or absi(z) == 3:
				for y in 4: world.set_block(O.x + x, O.y + y, O.z + z, Blocks.PLANKS)

func test_it_never_rains_in_a_room() -> String:
	var eye := Vector3(O) + Vector3(0.5, 1.6, 0.5)
	for roof in [Blocks.PLANKS, Blocks.GLASS]:
		_hut(roof)
		var c := RainCover.new()
		c.update(world, eye, RainCover.N)
		if c.at.w < 1.0 or c.texture == null: return "no picture of the roofs"
		for z in range(-3, 4):
			for x in range(-3, 4):
				if c.top(O.x + x, O.z + z) != O.y + 5: return "the roof (%s) stands at %.0f over %d, %d" % [Blocks.names[roof], c.top(O.x + x, O.z + z) - O.y, x, z]
		if c.top(O.x + 5, O.z) != O.y: return "outside it falls to %.0f, not to the ground" % (c.top(O.x + 5, O.z) - O.y)
		if c.open < 12: return "from indoors the storm outside isn't seen (%d open columns)" % c.open
	_hut(Blocks.LEAVES)
	var leafy := RainCover.new()
	leafy.update(world, eye, RainCover.N)
	if leafy.top(O.x, O.z) != O.y: return "leaves keep the rain out"
	return ""

## high on a mountain or flying, where the look upwards would leave the world at the top
func test_it_works_up_high() -> String:
	_hut(Blocks.PLANKS)
	for y in [104, 126, 140]:
		var c := RainCover.new()
		c.update(world, Vector3(O.x + 0.5, y, O.z + 0.5), RainCover.N)
		if c.at.w < 1.0: return "no picture of the roofs from %d up" % y
		if y == 104 and c.top(O.x, O.z) != O.y + 5: return "from %d up the roof stands at %.0f" % [y, c.top(O.x, O.z) - O.y]
	return ""

func test_deep_down_there_is_no_weather() -> String:
	var c := RainCover.new()
	c.update(world, Vector3(8.5, 20.0, 8.5), RainCover.N)
	return "" if c.open == 0 else "%d columns are open round a cave" % c.open

func test_it_is_drawn_bit_by_bit() -> String:
	_hut(Blocks.PLANKS)
	var c := RainCover.new()
	var eye := Vector3(O) + Vector3(0.5, 1.6, 0.5)
	var t0 := Time.get_ticks_usec()
	for i in RainCover.N / RainCover.ROWS:
		if c.at.w > 0.0: return "it's there before it's done"
		c.update(world, eye)
	print("  rain cover: %.3f ms a frame" % ((Time.get_ticks_usec() - t0) / 1000.0 / (RainCover.N / RainCover.ROWS)))
	return "" if c.at.w > 0.0 else "it's never done"

func test_zz_cleanup() -> String:
	world.queue_free()
	await tree.process_frame
	return ""
