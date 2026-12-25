extends RefCounted
## Burnt land and how it comes back (world/scars.gd): black at once, flowers first, then grass, and a sapling where a burnt
## tree's trunk was felled.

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

func _lawn() -> void:
	for z in range(-8, 9):
		for x in range(-8, 9):
			world.set_block(O.x + x, O.y - 1, O.z + z, Blocks.DIRT)
			world.set_block(O.x + x, O.y, O.z + z, Blocks.GRASS)
			for y in range(1, 12): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)

func _count(id: int, y := 0) -> int:
	var n := 0
	for z in range(-8, 9):
		for x in range(-8, 9):
			if world.get_block(O.x + x, O.y + y, O.z + z) == id: n += 1
	return n

func _pass(s: Scars, day: float) -> void:
	s.today = day
	for i in 4: s.heal(400)

func test_lightning_marks_the_ground() -> String:
	_lawn()
	world.set_block(O.x + 1, O.y + 1, O.z, Blocks.TALL_GRASS)
	world.set_block(O.x, O.y + 1, O.z + 1, Blocks.OAK_SAPLING)
	var s := Scars.new(world)
	s.today = 5.0
	for i in 12: s.struck(O)
	var n := _count(Blocks.BURNT_GROUND)
	if n < 9 or n > 21: return "%d blocks are black" % n
	if world.get_block(O.x, O.y, O.z) != Blocks.BURNT_GROUND: return "not where it struck"
	if world.get_block(O.x + 1, O.y + 1, O.z) != Blocks.AIR: return "tall grass stands on burnt ground"
	if world.get_block(O.x, O.y + 1, O.z + 1) != Blocks.OAK_SAPLING: return "it burnt a sapling"
	if _count(Blocks.DIRT, -1) != 17 * 17: return "it burnt more than grass"
	return ""

func test_flowers_then_grass() -> String:
	_lawn()
	var s := Scars.new(world)
	s.today = 5.0
	for z in range(-6, 7):
		for x in range(-6, 7): s.burn(O + Vector3i(x, 0, z))
	_pass(s, 5.9)
	if _count(Blocks.AIR, 1) != 17 * 17 or _count(Blocks.BURNT_GROUND) != 169: return "something grows on the first day"
	_pass(s, 7.9)
	var blooms := 289 - _count(Blocks.AIR, 1)
	if blooms < 30 or blooms > 85: return "%d flowers on 169 blocks" % blooms
	if _count(Blocks.BURNT_GROUND) != 169: return "grass before the flowers"
	s = Scars.new(world, JSON.parse_string(JSON.stringify(s.to_dict())))      # saved and opened again
	world.set_block(O.x, O.y, O.z, Blocks.STONE)                               # somebody builds there
	_pass(s, 9.5)
	var left := _count(Blocks.BURNT_GROUND)
	if left < 30 or left > 140: return "after four and a half days %d of 169 are black" % left
	_pass(s, 12.0)
	if _count(Blocks.BURNT_GROUND) > 0 or not s.spots.is_empty(): return "it never heals"
	if world.get_block(O.x, O.y, O.z) != Blocks.STONE: return "it took back what was built"
	return "" if _count(Blocks.GRASS) == 288 else "%d blocks of grass" % _count(Blocks.GRASS)

## the grass creeps over it: no loose black squares are left standing in the green
func test_a_scar_draws_together() -> String:
	_lawn()
	var s := Scars.new(world)
	s.today = 5.0
	for z in range(-6, 7):
		for x in range(-6, 7): s.burn(O + Vector3i(x, 0, z))
	var most := 0
	var half := 0
	for i in 70:
		s.today = 5.0 + i * 0.1
		s.heal(400)
		var loose := 0
		for p: Vector3i in s.spots: loose += int(s._alone(p))
		most = maxi(most, loose)
		if s.spots.size() > 40 and s.spots.size() < 130: half += 1
	if half < 8: return "it goes all at once"
	if not s.spots.is_empty(): return "%d still black after a week" % s.spots.size()
	return "" if most <= 5 else "%d loose black squares at once" % most

func test_a_burnt_tree_leaves_its_mark_and_a_sapling() -> String:
	_lawn()
	for y in 6: world.set_block(O.x, O.y + 1 + y, O.z, Blocks.BIRCH_LOG)
	for z in range(-2, 3):
		for x in range(-2, 3):
			for y in range(5, 8):
				if world.get_block(O.x + x, O.y + y, O.z + z) == Blocks.AIR: world.set_block(O.x + x, O.y + y, O.z + z, Blocks.BIRCH_LEAVES)
	var s := Scars.new(world)
	s.today = 1.0
	var f := Wildfire.new()
	tree.root.add_child(f)
	f.setup(world, null)
	f.scars = s
	Game.rain = 1.0
	f.touch(O + Vector3i(0, 7, 0))
	for i in 450: f.update(0.1)
	Game.rain = 0.0
	f.free()
	var n := _count(Blocks.BURNT_GROUND)
	# embers fall by chance: 2 to 17 blocks over 180 trees, 9 on average
	if n < 1 or n > 24: return "%d blocks are burnt under the tree" % n
	if world.get_block(O.x, O.y + 1, O.z) != Blocks.BURNT_LOG: return "the trunk is gone"
	if Items.block_drops(Blocks.BURNT_LOG, world.get_meta_at(O.x, O.y + 1, O.z), 0.5, null) != [[Blocks.BIRCH_LOG, 1]]: return "a burnt birch isn't birch"
	_pass(s, 9.0)
	if world.get_block(O.x, O.y + 1, O.z) != Blocks.BURNT_LOG: return "a sapling took the trunk's place"
	for y in 6: world.set_block(O.x, O.y + 1 + y, O.z, Blocks.AIR)
	_pass(s, 9.5)
	if world.get_block(O.x, O.y + 1, O.z) != Blocks.BIRCH_SAPLING: return "no young tree where the felled one stood"
	return "" if s.trees.is_empty() else "it waits for another"

func test_zz_cleanup() -> String:
	world.queue_free()
	await tree.process_frame
	return ""
