extends RefCounted
## Paths that wear in where feet go, widen with use, and grass over when left alone (world/trails.gd).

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
			world.set_block(O.x + x, O.y, O.z + z, Blocks.GRASS)
			for y in range(1, 4): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)

func _at(x: int, z: int) -> int:
	return world.get_block(O.x + x, O.y, O.z + z)

func _walk(t: Trails, times: int, day: float, weight := 1.0) -> void:
	for i in times:
		for x in range(-6, 7): t.tread(O + Vector3i(x, 0, 0), Vector2i(1, 0), day, weight)

func test_a_path_wears_in() -> String:
	_lawn()
	world.set_block(O.x + 2, O.y + 1, O.z, Blocks.TALL_GRASS)
	world.set_block(O.x + 4, O.y + 1, O.z, Blocks.TALL_GRASS + 1)
	var t := Trails.new(world)
	_walk(t, 10, 1.0)
	if _at(0, 0) != Blocks.GRASS: return "ten times already wear a path: it's more than ten"
	_walk(t, 1, 1.0)
	if _at(0, 0) != Trails.PATH_BLOCK or _at(-6, 0) != Trails.PATH_BLOCK: return "eleven times and no path"
	if _at(2, 0) != Trails.PATH_BLOCK or world.get_block(O.x + 2, O.y + 1, O.z) != Blocks.AIR: return "tall grass isn't trodden down"
	if _at(4, 0) != Blocks.GRASS: return "somebody walked through a flower"
	if _at(0, 1) != Blocks.GRASS or _at(0, -1) != Blocks.GRASS: return "it's wide from the start"
	var b: AABB = AABB(Vector3.ZERO, Vector3.ONE * float(Data.blocks[Trails.PATH_BLOCK].box[4]))
	if b.size.y >= 1.0: return "the ground doesn't sink"
	_walk(t, 21, 1.1)
	if (_at(0, 1) == Trails.PATH_BLOCK) == (_at(0, -1) == Trails.PATH_BLOCK): return "it didn't widen to one side"
	_walk(t, 100, 1.2)
	if _at(0, 1) != Trails.PATH_BLOCK or _at(0, -1) != Trails.PATH_BLOCK: return "it never got three wide"
	for i in 100: t.tread(O + Vector3i(0, 0, 1), Vector2i(1, 0), 1.3)
	if _at(0, 2) != Blocks.GRASS: return "it widens without end"
	return ""

func test_grass_comes_back() -> String:
	_lawn()
	var t := Trails.new(world)
	world.set_block(O.x, O.y, O.z + 4, Trails.PATH_BLOCK)       # one the player laid
	_walk(t, 14, 1.0)
	t.heal(3.5, 200)
	if _at(0, 0) != Trails.PATH_BLOCK: return "a path is gone in two days"
	# saved and opened again, it still knows
	var b := Trails.new(world, JSON.parse_string(JSON.stringify(t.to_list())))
	b.heal(8.0, 400)
	for x in range(-6, 7):
		if _at(x, 0) != Blocks.GRASS: return "seven days alone and no grass at %d" % x
	if _at(0, 4) != Trails.PATH_BLOCK: return "a path you laid yourself went"
	if not b.spots.is_empty(): return "it remembers what has healed"
	# now and then isn't often: ten a day fade
	_lawn()
	for d in 20: _walk(b, 4, 10.0 + d)
	if _at(0, 0) != Blocks.GRASS: return "four walks a day make a path"
	# a grazing herd doesn't bare its meadow in a day
	_walk(b, 14, 60.0, Trails.LIGHT_FEET)
	return "" if _at(0, 0) == Blocks.GRASS else "animals wear the ground like boots"

func test_the_ground_tells_when_a_pen_is_too_small() -> String:
	var bare := []
	for r in [4, 1]:                       # 9 x 9, and 3 x 3
		_lawn()
		var t := Trails.new(world)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var sheep: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, 0)]
		for step in 13400:                 # four days
			var i := step % sheep.size()
			var d: Vector2i = Blocks.FACING_DIR[rng.randi() % 4]
			var q := sheep[i] + d
			if absi(q.x) > r or absi(q.y) > r: continue
			sheep[i] = q
			t.tread(O + Vector3i(q.x, 0, q.y), d, 1.0 + step * 0.0003, Trails.LIGHT_FEET)
		var n := 0
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				if _at(x, z) == Trails.PATH_BLOCK: n += 1
		bare.append(n)
	if bare[0] > 4: return "%d blocks of a roomy pasture are bare" % bare[0]
	return "" if bare[1] >= 7 else "four sheep on nine blocks wear %d of them" % bare[1]

func test_what_you_dig_is_yours() -> String:
	_lawn()
	var t := Trails.new(world)
	_walk(t, 12, 1.0)
	world.set_block(O.x, O.y, O.z, Blocks.STONE)
	world.set_block(O.x + 1, O.y + 1, O.z, Blocks.STONE)
	t.heal(20.0, 100)
	if _at(0, 0) != Blocks.STONE: return "it healed over your stone"
	if _at(1, 0) != Trails.PATH_BLOCK: return "grass grew under a stone"
	return ""

func test_zz_cleanup() -> String:
	world.queue_free()
	await tree.process_frame
	return ""
