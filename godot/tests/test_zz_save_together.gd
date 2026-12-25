extends RefCounted
## All that a world has learnt since 1.1.0, at once and in one place: a thunderstorm, a tree on fire, burnt ground, a path,
## ivy, land that's looked after, a village somebody has just moved to, a house half built, an echo that waits. Then you save,
## leave and come back, twice, and it's all as you left it. And a boss, beaten the moment you quit, stays beaten.

var tree: SceneTree
var main: Node
var info := {}
var v := {}
var id := ""
var at := Vector3i.ZERO                  # the corner of a stone floor over the village, where the building is done
var _far := 0

func setup(t: SceneTree) -> void:
	tree = t
	_far = int(Settings.get_value("render_distance"))
	Settings.set_value("render_distance", 6)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	for i in 3: await tree.process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if main.survival != null: main.survival.health = Survival.MAX_HEALTH
		if cond.call(): return true
		await tree.process_frame
	return cond.call()

func _play() -> bool:
	Game.play_world(info)
	return await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120.0)

## out to the menu and in again, with what the file says
func _again() -> bool:
	main.save_game()
	Game.quit_to_menu()
	await _until(func() -> bool: return main.survival == null, 30.0)
	for i in 5: await tree.process_frame
	info = JSON.parse_string(FileAccess.get_file_as_string("user://worlds/%s/world.json" % info.id))
	return await _play()

func _day() -> float: return float(main.day) + main.time_of_day

## what there is, as the file would have it
func _state() -> Dictionary:
	var out := {"weather": main.weather.to_dict(), "trails": main.trails.to_list(), "scars": {}, "ivy walls": main.overgrowth.to_list(), "care": main.care.to_dict(),
		"towns": main.towns.to_dict(), "works": main.works.to_dict(), "echo": Game.world_info.get("echo", {}), "bosses": Game.world_info.get("bosses", {}),
		"barrows": main.barrows.to_dict(), "chests": main.block_entities.save_data(), "day": main.day, "time": main.time_of_day}
	out.weather.burnt = main.weather.fire.to_list()
	for p: Vector3i in main.scars.spots: out.scars[str(p)] = main.scars.spots[p]
	for p: Vector3i in main.scars.trees: out.scars["tree " + str(p)] = main.scars.trees[p]
	out.care.land = main.care.land.keys().map(func(r: Vector2i) -> Array: return [r.x, r.y, main.care.land[r]])
	return JSON.parse_string(JSON.stringify(out))

## the blocks of all that was changed: chunk -> [blocks, their turn]
func _blocks() -> Dictionary:
	var out := {}
	for p: Vector2i in main.world.chunks:
		var c: Chunk = main.world.chunks[p]
		if c.stage == Chunk.Stage.READY and c.modified: out[p] = [c.blocks.duplicate(), c.meta.duplicate()]
	return out

## what isn't the same any more. (Clocks run on by a frame or two)
func _differs(a, b, where := "", most := 0.35) -> Array:
	if a is Dictionary and b is Dictionary:
		var out := []
		for k in a: out.append_array(_differs(a[k], b.get(k), "%s/%s" % [where, k], most))
		for k in b:
			if not a.has(k): out.append("%s/%s is new" % [where, k])
		return out
	if a is Array and b is Array:
		if a.size() != b.size(): return ["%s had %d and has %d" % [where, a.size(), b.size()]]
		var out := []
		for i in a.size(): out.append_array(_differs(a[i], b[i], "%s/%d" % [where, i], most))
		return out
	if (a is float or a is int) and (b is float or b is int): return [] if absf(a - b) <= most else ["%s was %s and is %s" % [where, a, b]]
	return [] if a == b else ["%s was %s and is %s" % [where, a, b]]

func _blocks_differ(a: Dictionary) -> Array:
	var out := []
	for p: Vector2i in a:
		var c: Chunk = main.world.chunks.get(p)
		if c == null or c.stage != Chunk.Stage.READY: continue
		for k in 2:
			var now: PackedByteArray = c.blocks if k == 0 else c.meta
			if now == a[p][k]: continue
			for i in now.size():
				if k == 1 and c.blocks[i] == Blocks.WHEAT and now[i] > a[p][k][i]: continue      # (the village's wheat ripens meanwhile)
				if now[i] != a[p][k][i]:
					out.append("%s at %s was %d and is %d" % [["block", "its turn"][k], Vector3i(p.x * 16 + (i & 15), i >> 8, p.y * 16 + ((i >> 4) & 15)), a[p][k][i], now[i]])
	return out

func _put(p: Vector3i, b: int, m := 0) -> void:
	main.world.set_block(p.x, p.y, p.z, b, m)
	Events.emit_event("block_placed", {"id": b, "pos": p})

## a hut 5 by 5 with a door, a light and a bed
func _hut(o: Vector3i, wall: int) -> void:
	for z in 5:
		for x in 5:
			_put(o + Vector3i(x, 3, z), wall)
			for y in 3:
				if x == 0 or z == 0 or x == 4 or z == 4: _put(o + Vector3i(x, y, z), wall)
	_put(o + Vector3i(2, 0, 0), Structures.DOOR, 0)
	_put(o + Vector3i(2, 1, 0), Structures.DOOR, Structures.DOOR_TOP)
	_put(o + Vector3i(1, 0, 1), Blocks.TORCH)
	_put(o + Vector3i(1, 0, 3), Blocks.BED)

func _thrive() -> void:
	var r := Care.region(v.x, v.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			main.care.land[r + Vector2i(dx, dz)] = [70.0, 70.0, 0.0]
			main.care.shown[r + Vector2i(dx, dz)] = 70.0

func _tree_near(o: Vector3, far: int) -> Vector3i:
	for r in range(4, far, 2):
		for i in 24:
			var x := floori(o.x + cos(i * TAU / 24.0) * r)
			var z := floori(o.z + sin(i * TAU / 24.0) * r)
			var p := Lightning.top(main.world, x, z)
			if p.y > 0 and Items.is_leaves(main.world.get_block(p.x, p.y, p.z)): return p
	return Vector3i(0, -1, 0)

func test_a_all_of_it_at_once() -> String:
	info = Game.create_world("Together", "4242", "survival", {"difficulty": "normal"})
	if not await _play(): return "never reached PLAYING"
	main.day = 3
	main.time_of_day = 0.4
	v = main.world.gen.structures.nearest_village(main.player.position.x, main.player.position.z)
	id = String(v.id)
	var p: Player = main.player
	p.spawn_at(Vector3(int(v.x) + 6.5, 101, int(v.z) + 6.5))
	at = Vector3i(int(v.x) + 4, 100, int(v.z) + 4)
	if not await _until(func() -> bool:
		p.position = Vector3(at) + Vector3(2.5, 1, 2.5)
		p.vel = Vector3.ZERO
		var m: Vector2i = main.world.meshed_around(p.position, 4)
		return m.x >= m.y, 90.0): return "the village never loaded"
	for z in 30:
		for x in 30: main.world.set_block(at.x + x, at.y - 1, at.z + z, Blocks.GRASS)
	p.spawn_at(Vector3(at) + Vector3(2.5, 0.1, 2.5))
	# the village knows you, somebody hears of a home, the land is looked after
	Events.emit_event("villager_trade", {"count": 2, "village": id})
	_hut(at + Vector3i(8, 0, 8), Blocks.COBBLE)
	if not await _until(func() -> bool: return main.towns.free_homes(id).size() == 1, 20.0): return "the home isn't seen: %s" % main.towns.beds
	_thrive()
	# (weeks go by: ivy on the stone hut, somebody moves in)
	main.day += 40
	if not await _until(func() -> bool: return main.towns.known[id].people.size() == 1, 10.0): return "nobody moved in"
	var ivy := func() -> int:
		var n := 0
		for x in range(7, 14):
			for y in 4:
				for z in range(7, 14): n += int(main.world.get_block(at.x + x, at.y + y, at.z + z) == Blocks.IVY)
		return n
	if not await _until(func() -> bool: return ivy.call() > 3, 30.0): return "no ivy grew"
	# a path
	var worn := 0
	for i in 400:
		var g := Vector3i(int(v.x) - 20 + i % 20, 0, int(v.z) - 20 + i / 20)
		g.y = Spawner.ground_y(main.world, g.x, g.z)
		for k in 30: main.trails.tread(g, Vector2i(1, 0), _day())
		if main.world.get_block(g.x, g.y, g.z) == Trails.PATH_BLOCK: worn += 1
		if worn >= 12: break
	if worn < 3: return "no path was worn"
	# a house, half built
	main.towns.known[id].rank = 2
	var plan := Blueprint.capture(main.world, at + Vector3i(8, 0, 8), at + Vector3i(12, 0, 12))
	plan.name = "Hut"
	var chest := at + Vector3i(17, 0, 16)
	_put(chest, Blocks.CHEST)
	var bag := Works._as_bag(main.block_entities.chest_at(chest).slots)
	for e: Array in plan.needs(): bag.add(int(e[0]), maxi(1, int(e[1]) / 2))
	var s = main.works.set_out(plan, Works.corner_for(plan, at + Vector3i(21, -1, 20)))
	s.credit = 20.0
	await _until(func() -> bool: return s.laid >= 12, 20.0)
	if s.laid < 6: return "nothing is laid: step %d, lacks %s, manned %s" % [s.step, s.lacks, s.manned]
	# you fell in a fight here
	p.position = Vector3(at) + Vector3(26.5, 0, 3.5)
	main.inventory.add(121, 1)
	if not main.echo.on_death("A zombie got you.", main.inventory.slots.duplicate(true), main.inventory.armor.duplicate(true)): return "no echo rose"
	main.inventory.clear()
	p.position = Vector3(at) + Vector3(2.5, 0.1, 2.5)
	# a thunderstorm, and a tree on fire
	main.weather.storm.brews = true
	main.weather.storm.thunder = true
	main.weather.storm.enter(Storm.FULL)
	main.weather.storm.rain = 1.0
	var leaf := _tree_near(p.position, 70)
	if leaf.y < 0: return "no tree near the village"
	main.weather.lightning.strike(leaf)
	if not await _until(func() -> bool: return main.weather.fire.burnt.size() >= 6 and not main.scars.spots.is_empty(), 30.0): return "the tree doesn't burn"
	# and this morning somebody else has moved in, whom nobody has seen yet
	_hut(at + Vector3i(8, 0, 18), Blocks.PLANKS)
	if not await _until(func() -> bool: return main.towns.free_homes(id).size() == 1, 20.0): return "the second home isn't seen: %s" % main.towns.beds
	_thrive()
	main.day += 1
	if not await _until(func() -> bool: return main.towns.known[id].people.size() == 2, 10.0): return "nobody else moved in"
	print("    %d blocks burn, %d leaves are gone, %d squares of ground burnt, %d of path, %d shoots of ivy, %d laid, people %s, away %s" % [main.weather.fire.fires.size(),
		main.weather.fire.burnt.size(), main.scars.spots.size(), worn, ivy.call(), s.laid, main.towns.known[id].people.size(), main.care._back])
	for round in 2:
		main.save_game()
		var was := _state()
		var stood := _blocks()
		if not await _again(): return "the world doesn't open again"
		var bad := _differs(was, _state()) + _blocks_differ(stood)
		if not bad.is_empty(): return "after coming back %d times, %d things differ: %s" % [round + 1, bad.size(), "; ".join(bad.slice(0, 12))]
		var echoes := 0
		await _until(func() -> bool: return main.echo.echo != null, 10.0)
		await _until(func() -> bool: return false, 1.0)
		for m in main.mobs.mobs: echoes += int(m.type == "echo")
		if echoes != 1: return "%d echoes wait after coming back" % echoes
	return ""

## whoever had moved in, and hadn't walked up yet when you left, is there when you've come back
func test_b_who_moved_in_comes() -> String:
	if Game.state != Game.State.PLAYING: return "no world"
	var who: int = main.towns.known[id].people[1].vi
	main.player.spawn_at(Vector3(at) + Vector3(2.5, 0.1, 2.5))
	main.player.yaw = 0.0
	var here := func() -> bool:
		main.player.yaw += 0.02
		return main.mobs.mobs.any(func(m) -> bool: return m is Villager and m.village == id and m.vi == who)
	if await _until(here, 25.0): return ""
	return "number %d never came; there are %s" % [who, main.mobs.mobs.filter(func(m) -> bool: return m is Villager).map(func(m) -> int: return m.vi)]

func test_zz_cleanup() -> String:
	if Game.state != Game.State.MENU: Game.quit_to_menu()
	for i in 5: await tree.process_frame
	if info.has("id"): Game.delete_world(info.id)
	main.queue_free()
	Settings.set_value("render_distance", _far)
	await tree.process_frame
	return ""
