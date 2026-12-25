extends RefCounted
## docs/qa: how the year looks and sounds: a leafy wood in autumn, a white one in winter, by day and at night. OUT=folder, SCENES=autumn,winter,night
var tree: SceneTree; var main; var game; var p; var spot := Vector3.ZERO; var film := OS.get_environment("FILM") != ""
func ticks(n: int) -> void:
	for i in n: await tree.physics_frame
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png")
	var s = main.weather.signs
	print("SNAP ", n, " leaves ", s._leaves.size(), " lying ", s._leaves.filter(func(l): return l[5] >= 0).size(), " puffs ", s._puffs.size(), " ", main.seasons.date(), " ", main.weather._told.get("still"), " birds ", main.weather._told.get("birds"), " crickets ", main.weather._told.get("crickets"), " step ", YearSigns.ground(main.world, p.position, main.world.get_block(floori(p.position.x), floori(p.position.y - .2), floori(p.position.z))))
func when(day: int, t: float) -> void:
	main.day = day; main.time_of_day = t; game.time_of_day = t; main.seasons.move(float(day) + t, p.position, true); main.seasons.settle(); await ticks(30)
func run(t: SceneTree) -> void:
	tree = t; game = t.root.get_node("Game"); var st = t.root.get_node("Settings"); st.hold_saves = true; st.apply_preset("medium"); st.set_value("render_distance", 5); st.set_value("controls_hint", false)
	main = load("res://main.tscn").instantiate(); t.root.add_child(main); await ticks(3)
	RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("Film", OS.get_environment("SEED") if OS.get_environment("SEED") != "" else "4242", "survival", {"difficulty": "peaceful"}))
	while game.state != game.State.PLAYING: await tree.process_frame
	p = main.player; main.mobs.spawning = false; main.mobs.clear(); await ticks(120)
	main.weather.storm.stage = 0; main.weather.storm.target = 0.0
	# the leafiest open spot near
	var w = main.world; var most := -1
	for dx in range(-48, 49, 4):
		for dz in range(-48, 49, 4):
			var x := floori(p.position.x) + dx; var z := floori(p.position.z) + dz; var g := MobLight.height_at(w, x, z)
			if g > 200 or not w.get_block(x, g, z) in [Blocks.GRASS, Blocks.DIRT] or w.get_block(x, g + 1, z) != 0: continue
			var n := 0
			for a in range(-10, 11, 2):
				for b in range(-10, 11, 2):
					var c: Array = main.weather.signs._crown(x + a, z + b)
					if not c.is_empty() and c[1] in [Blocks.LEAVES, Blocks.BIRCH_LEAVES]: n += 1
			if not main.weather.signs._crown(x, z).is_empty(): n = 0
			if n > most: most = n; spot = Vector3(x + .5, g + 1, z + .5)
	print("SNAP place ", spot, " leafy ", most); p.spawn_at(spot); await ticks(60)
	var day_of := {"harvest": 26, "autumn": 32, "late": 39, "winter": 46, "night": 46}
	for sc in OS.get_environment("SCENES").split(","):
		p.spawn_at(spot); p.vel = Vector3.ZERO; await when(day_of[sc], 0.5 if sc != "night" else 0.9)
		main.mobs.clear()
		if sc in ["winter", "night"]:
			for k in [["cow", Vector3(2.0, 0, -4.5)], ["villager", Vector3(-1.5, 0, -3.5)]]:
				var at: Vector3 = spot + k[1]; at.y = MobLight.height_at(w, floori(at.x), floori(at.z)) + 1
				var m = main.mobs.spawn(k[0], at)
				if m != null: m.yaw = 0.6; m.target_yaw = 0.6
		p.yaw = -0.25; p.pitch = -0.05
		await ticks(60)
		var s = main.weather.signs
		RenderingServer.render_loop_enabled = true; await ticks(6)
		p.pitch = 0.12; s._in = 0.0; await ticks(34); await snap(sc + "_own")
		var cow = null
		for m in main.mobs.mobs: if m.type == "cow": cow = m
		for i in 260:
			if cow != null:
				var to: Vector3 = cow.body.pos + Vector3(0, 1, 0) - p.eye_position(); p.yaw = atan2(-to.x, -to.z); p.pitch = -0.1
			await tree.physics_frame
			if s._puffs.filter(func(q): return q[4] > 0.4 and q[2] > 0.35).size() >= 3: break
		main.ui.visible = false if "visible" in main.ui else true
		for c in main.ui.get_children(): if c is CanvasLayer or c is Control: c.visible = false
		if cow != null:
			cow.body.pos = spot + Vector3(0, 0.1, 5.0); cow.yaw = 0.0; cow.target_yaw = 0.0; await ticks(20)
			for i in 260:
				var side := Vector3(cos(cow.yaw), 0, -sin(cow.yaw)); p.flying = true; p.position = cow.body.pos + side * 2.6 + Vector3(sin(cow.yaw), 0, cos(cow.yaw)) * 0.6 + Vector3(0, -0.2, 0); p.vel = Vector3.ZERO
				var to: Vector3 = cow.body.pos + Vector3(sin(cow.yaw) * .9, 1.1, cos(cow.yaw) * .9) - p.eye_position(); p.yaw = atan2(-to.x, -to.z); p.pitch = atan2(to.y, 2.6)
				await tree.physics_frame
				if s._puffs.filter(func(q): return q[4] > 0.4 and q[2] > 0.2 and q[2] < 0.7).size() >= 3: break
		await snap(sc + "_cow")
		p.pitch = 0.2; s._let_go(p.eye_position() + p.look_dir() * 5.0 + Vector3(0, 2.0, 0)); await ticks(22); await snap(sc + "_bough")
		var t0 := Time.get_ticks_usec()
		for i in 300: s.update(1.0 / 60, 0.3)
		print("SNAP cost ms a frame ", (Time.get_ticks_usec() - t0) / 300000.0)
		RenderingServer.render_loop_enabled = false
	tree.quit()
