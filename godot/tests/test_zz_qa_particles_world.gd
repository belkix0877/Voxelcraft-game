extends RefCounted
## 8e in a live world (Mike's QA): the "particles" setting, switched while playing, changes rain and snow, the
## chips of a real block break, death poofs, crit sparks and muzzle smoke, never to zero, and leaves casings
## alone; the battery saver caps frames at 30, 15 while the window is in the background, and gives the
## player's own cap back the moment focus returns or the saver is turned off.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func test_particles_and_battery_saver_live() -> String:
	var saved: Dictionary = Settings.values.duplicate(true)
	var saved_fps := Engine.max_fps
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA particles", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		err = await _particles(main)
		if err == "":
			err = await _battery(main)
	Settings.set_value("particles", "all")
	Settings.set_value("battery_saver", false)
	Settings.set_value("fps_cap", int(saved.get("fps_cap", 0)))
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	Settings.values = saved
	Engine.max_fps = saved_fps
	await _frames(2)
	return err

## the topmost block under the player (nothing rests on it, so a break throws only its own chips)
func _ground(main: Node) -> Vector3i:
	var w: VoxelWorld = main.world
	var at: Vector3 = main.player.position
	var x := floori(at.x)
	var z := floori(at.z)
	var y := w.gen.surface_height(x, z) + 8
	while y > 1 and w.get_block(x, y, z) == Blocks.AIR:
		y -= 1
	return Vector3i(x, y, z)

func _particles(main: Node) -> String:
	var weather = main.weather
	var mm: MobManager = main.mobs
	var chips = main.chips
	mm.spawning = false
	mm.clear()
	main.player.flying = true
	weather.rain = 1.0
	weather.target = 1.0
	# value: [rain, snow, chips of a break (14), poof (12), sparks (8), muzzle smoke (2)]
	var expect := {"all": [Weather.RAIN_AMOUNT, 240, 14, 12, 8, 2], "decreased": [Weather.RAIN_AMOUNT / 2, 120, 7, 6, 4, 1], "minimal": [Weather.RAIN_AMOUNT / 4, 60, 4, 3, 2, 1]}
	for v in ["decreased", "minimal", "all"]:   # from the default, down, and back up
		Settings.set_value("particles", v)
		await _frames(2)
		var e: Array = expect[v]
		if weather._rain_fx.amount != e[0]: return "%s: %d rain streaks, expected %d" % [v, weather._rain_fx.amount, e[0]]
		if weather._snow_fx.amount != e[1]: return "%s: %d snowflakes, expected %d" % [v, weather._snow_fx.amount, e[1]]
		# a real break of the block under the player (the same call as mining it)
		var g := _ground(main)
		var id: int = main.world.get_block(g.x, g.y, g.z)
		if id == Blocks.AIR: return "no block under the player at %s" % g
		var before: int = chips.chips.size()
		main.interaction._break_block(g, id)
		var got: int = chips.chips.size() - before
		if got != e[2]: return "%s: breaking a block threw %d chips, expected %d" % [v, got, e[2]]
		main.player.position.y = g.y + 3.0
		# MobFx: a death poof, crit sparks, muzzle smoke, scaled; a casing always 1
		var fx: MobFx = mm.fx
		var n0: int = fx._n
		var pig := mm.spawn("pig", Vector3(g.x + 3.5, main.world.gen.surface_height(g.x + 3, g.z) + 1, g.z + 0.5))
		if pig == null: return "no pig spawned"
		n0 = fx._n
		mm.kill(pig, false)
		if fx._n - n0 != e[3]: return "%s: a death poof of %d puffs, expected %d" % [v, fx._n - n0, e[3]]
		n0 = fx._n
		fx.sparks(Vector3(g) + Vector3(0.5, 2, 0.5))
		if fx._n - n0 != e[4]: return "%s: %d crit sparks, expected %d" % [v, fx._n - n0, e[4]]
		n0 = fx._n
		fx.muzzle_smoke(Vector3(g) + Vector3(0.5, 2, 0.5), Vector3.FORWARD)
		if fx._n - n0 != e[5]: return "%s: %d puffs of muzzle smoke, expected %d" % [v, fx._n - n0, e[5]]
		n0 = fx._n
		fx.casing(Vector3(g) + Vector3(0.5, 2, 0.5), Vector3.RIGHT)
		if fx._n - n0 != 1: return "%s: a casing added %d particles, expected 1 (casings aren't scaled)" % [v, fx._n - n0]
		await _frames(30)   # let the chips and puffs die down before the next round
	return ""

func _battery(main: Node) -> String:
	Settings.set_value("fps_cap", 0)
	Settings.set_value("battery_saver", false)
	await _frames(1)
	if Engine.max_fps != 0: return "no cap and no saver, but max_fps is %d" % Engine.max_fps
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	if Engine.max_fps != 0: return "the saver is off, yet losing focus capped frames at %d" % Engine.max_fps
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	Settings.set_value("battery_saver", true)
	await _frames(1)
	if Engine.max_fps != 30: return "battery saver on: max_fps %d, expected 30" % Engine.max_fps
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	if Engine.max_fps != 15: return "battery saver, window in the background: max_fps %d, expected 15" % Engine.max_fps
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if Engine.max_fps != 30: return "battery saver, focus back: max_fps %d, expected 30" % Engine.max_fps
	if Engine.physics_ticks_per_second != 60: return "the world tick changed to %d Hz" % Engine.physics_ticks_per_second
	# the player's own cap: a lower one stays, a higher one is held at 30 while the saver is on
	Settings.set_value("fps_cap", 60)
	await _frames(1)
	if Engine.max_fps != 30: return "60 fps cap with the saver: max_fps %d, expected 30" % Engine.max_fps
	Settings.set_value("battery_saver", false)
	await _frames(1)
	if Engine.max_fps != 60: return "saver off: the player's 60 fps cap wasn't given back (max_fps %d)" % Engine.max_fps
	# focus lost while the saver was off, then the saver turned on in the background, then focus back
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	Settings.set_value("battery_saver", true)
	await _frames(1)
	if Engine.max_fps != 15: return "saver turned on while in the background: max_fps %d, expected 15" % Engine.max_fps
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if Engine.max_fps != 30: return "focus back after that: max_fps %d, expected 30" % Engine.max_fps
	return ""
