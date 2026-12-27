extends RefCounted
## Winter in the real game (main.tscn), as somebody plays it: a world left while they stand on a frozen lake opens with the ice
## under their feet, a hut on the ice keeps its floor, somebody who left in the water comes up in the open, and a bed taken
## before a late winter's sunrise is left the same morning.


var tree: SceneTree
var main: Node
var info := {}
var _far := 0
var _o := Vector3i.ZERO

func setup(t: SceneTree) -> void:
	tree = t
	_far = int(Settings.get_value("render_distance"))
	Settings.set_value("render_distance", 4)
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

func _again() -> bool:
	main.save_game()
	Game.quit_to_menu()
	await _until(func() -> bool: return main.survival == null, 30.0)
	for i in 5: await tree.process_frame
	info = JSON.parse_string(FileAccess.get_file_as_string("user://worlds/%s/world.json" % info.id))
	if not await _play(): return false
	main.mobs.spawning = false
	return true

func _when(yd: float) -> void:
	main.seasons.from = 0
	main.day = floori(yd) + 1
	main.time_of_day = fposmod(yd, 1.0)
	Game.time_of_day = main.time_of_day
	main.seasons.move(main.day + main.time_of_day, main.player.position, true)

func _id(x: int, y: int, z: int) -> int: return main.world.get_block(_o.x + x, _o.y + y, _o.z + z)

## a lake twenty by twenty and three deep, in the middle of winter, and somebody beside it
func _lake() -> bool:
	info = Game.create_world("Winter", "4242", "survival", {"difficulty": "peaceful"})
	if not await _play(): return false
	main.mobs.spawning = false
	var p: Vector3 = main.player.position
	_o = Vector3i(floori(p.x / 16.0) * 16 - 4, 90, floori(p.z / 16.0) * 16 - 4)
	main.player.flying = true
	main.player.spawn_at(Vector3(_o) + Vector3(-1.5, 1.1, 10.5))
	for x in range(-3, 23):
		for z in range(-3, 23):
			var lake := x >= 0 and x < 20 and z >= 0 and z < 20
			for y in range(-3, 1): main.world.set_block(_o.x + x, _o.y + y, _o.z + z, Blocks.WATER if lake and y > -3 else Blocks.STONE)
	main.player.flying = false
	_when(50.4)
	return await _until(func() -> bool: return _ice() == 400, 30.0)

func _ice() -> int:
	var n := 0
	for x in 20: for z in 20: n += int(_id(x, 0, z) == Blocks.ICE)
	return n

func test_a_the_ice_holds_as_the_world_opens() -> String:
	if not await _lake(): return "the lake never froze: %d of 400" % _ice()
	main.player.spawn_at(Vector3(_o) + Vector3(10.5, 1.02, 10.5))
	await _until(func() -> bool: return main.player.on_ground, 5.0)
	if not await _again(): return "it doesn't open again"
	var there := _ice()
	await _until(func() -> bool: return false, 1.0)
	if main.player.head_in_water: return "you opened the world and went through the ice: %d of 400 there" % there
	return "" if there == 400 else "%d of 400 are frozen as the world opens" % there

## (with no light in it, for a light keeps the water open)
func test_b_a_hut_on_the_ice_keeps_its_floor() -> String:
	if Game.state != Game.State.PLAYING: return "no world"
	for x in range(2, 7):
		for z in range(2, 7):
			for y in range(1, 5):
				if x in [2, 6] or z in [2, 6] or y == 4: main.world.set_block(_o.x + x, _o.y + y, _o.z + z, Blocks.PLANKS)
	main.player.spawn_at(Vector3(_o) + Vector3(-1.5, 1.02, 10.5))
	if not await _again(): return "it doesn't open again"
	for x in range(2, 7):
		for z in range(2, 7):
			if _id(x, 0, z) != Blocks.ICE: return "%s at %d,%d under the hut" % [Data.name_of(_id(x, 0, z)), x, z]
	return ""

func test_c_who_left_in_the_water_comes_up() -> String:
	if Game.state != Game.State.PLAYING: return "no world"
	for x in range(13, 16): for z in range(13, 16): main.world.set_block(_o.x + x, _o.y, _o.z + z, Blocks.WATER)
	main.player.spawn_at(Vector3(_o) + Vector3(14.5, -0.9, 14.5))
	await _until(func() -> bool: return main.player.in_water, 5.0)
	if not await _again(): return "it doesn't open again"
	if _id(14, 0, 14) != Blocks.WATER: return "the lake closed over you"
	# behind the loading screen nobody has moved yet: your place in the water is kept for land that comes in late
	var here := Vector3i(_o.x + 14, _o.y + 3, _o.z + 14)
	main.world.swimmer = here
	main.player.in_water = false
	main.player.head_in_water = false
	main.seasons.frost.update(0.0, main.player, true)
	if main.world.swimmer != here: return "your place in the water is forgotten while the world opens"
	return ""

## to bed at this hour: [days on, the hour you wake at], or [] when they won't let you
func _sleep(yd: float) -> Array:
	_when(yd)
	main._update_sky(0.0)
	var from: float = main.day + main.time_of_day
	main._on_sleep({"pos": _o + Vector3i(-2, 1, 4)})
	if not main._sleeping: return []
	await _until(func() -> bool: return not main._sleeping, 20.0)
	return [main.day + main.time_of_day - from, main.time_of_day]

func test_d_a_late_bed_in_winter() -> String:
	if Game.state != Game.State.PLAYING: return "no world"
	main.mobs.clear()
	Engine.time_scale = 8.0
	var err := ""
	var night := await _sleep(45.9)
	if night.is_empty() or night[0] < 0.3 or night[0] > 0.6: err = "a winter's night slept through took %s days" % [night]
	var rise: float = main.seasons.sunrise()
	if err == "" and not (await _sleep(main.day - 1 + main.time_of_day)).is_empty(): err = "you wake, and can go straight back to bed"
	if err == "":
		var late := await _sleep(46.0 + rise - 0.02)
		if late.is_empty(): err = "nobody may sleep before sunrise"
		elif late[0] > 0.2: err = "to bed just before sunrise, and up %.2f days later" % late[0]
	if err == "":
		var summer := await _sleep(15.95)
		if summer.is_empty() or summer[0] > 0.4: err = "a summer's night took %s days" % [summer]
	Engine.time_scale = 1.0
	return err

func test_zz_cleanup() -> String:
	if Game.state != Game.State.MENU: Game.quit_to_menu()
	for i in 5: await tree.process_frame
	if info.has("id"): Game.delete_world(info.id)
	main.queue_free()
	Settings.set_value("render_distance", _far)
	await tree.process_frame
	return ""
