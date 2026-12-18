extends SceneTree
## Mike's 8e check, not part of the suite. In a live world (seed 4242, Medium, noon, rain on):
## 1. the world tick (physics frames per real second) under the battery saver's 30 and background 15 fps caps.
##    Run headless for this: the cloud's software renderer can't reach 15 fps, headless can.
## 2. the drawn primitives and draw calls with rain at each "particles" value. Run under xvfb OpenGL for this
##    (headless draws nothing).
var main

func _pin() -> void:
	main.time_of_day = 0.5
	root.get_node("Game").time_of_day = 0.5

func _frames(n: int) -> void:
	for i in n:
		_pin()
		await process_frame

func _initialize() -> void:
	await process_frame
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.apply_preset("medium")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var info = game.create_world("8e measure", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await process_frame
	main.mobs.spawning = false
	main.mobs.clear()
	main.player.flying = true
	main.weather.rain = 1.0
	main.weather.target = 1.0
	await _frames(120)
	var headless := DisplayServer.get_name() == "headless"
	if headless:
		settings.set_value("battery_saver", true)
		for focus in [Node.NOTIFICATION_APPLICATION_FOCUS_IN, Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_FOCUS_IN]:
			main.notification(focus)
			await _frames(10)
			var f0 := Engine.get_process_frames()
			var p0 := Engine.get_physics_frames()
			var t0 := Time.get_ticks_usec()
			while Time.get_ticks_usec() - t0 < 5000000:
				await process_frame
			var s := (Time.get_ticks_usec() - t0) / 1e6
			print("8E max_fps %d: %.1f frames/s, %.1f world ticks/s" % [Engine.max_fps, (Engine.get_process_frames() - f0) / s, (Engine.get_physics_frames() - p0) / s])
		settings.set_value("battery_saver", false)
	else:
		for v in ["all", "decreased", "minimal", "all"]:
			settings.set_value("particles", v)
			await _frames(30)
			var dc := 0.0
			var prim := 0.0
			for i in 40:
				_pin()
				await process_frame
				dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				prim += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			print("8E particles %-9s rain %.2f, %d streaks: draw calls %.1f, primitives %.0f" % [v, main.weather.rain, main.weather._rain_fx.amount, dc / 40, prim / 40])
	settings.set_value("particles", "all")
	game.quit_to_menu()
	await process_frame
	game.delete_world(info.id)
	quit()
