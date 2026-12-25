extends RefCounted
## docs/qa: a walk through the year with its sound, one SCENE at a time: bloom, leaffall, winter, night, ice (Movie Maker: --write-movie)
var tree: SceneTree; var main; var game; var p; var spot := Vector3.ZERO
func ticks(n: int) -> void:
	for i in n: await tree.physics_frame
func run(t: SceneTree) -> void:
	var sc := OS.get_environment("SCENE")
	tree = t; game = t.root.get_node("Game"); var st = t.root.get_node("Settings"); st.hold_saves = true; st.apply_preset("medium"); st.set_value("render_distance", 5); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false); st.set_value("music", 0)
	main = load("res://main.tscn").instantiate(); t.root.add_child(main); await ticks(3); RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("Film", "4242", "survival", {"difficulty": "peaceful"}))
	while game.state != game.State.PLAYING: await tree.process_frame
	p = main.player; main.mobs.spawning = false; main.mobs.clear(); seed(5)
	var w = main.world
	main.day = {"bloom": 6, "leaffall": 31, "winter": 46, "night": 46, "ice": 46}[sc]; var h: float = {"bloom": 0.36, "leaffall": 0.6, "winter": 0.5, "night": 0.9, "ice": 0.62}[sc]
	main.time_of_day = h; game.time_of_day = h; main.seasons.move(float(main.day) + h, p.position, true); main.seasons.settle(); await ticks(120)
	# where to walk: the longest level way that leads among leaves, or over ice
	var best := -INF; var dir := 0.0
	for dx in range(-60, 61, 3):
		for dz in range(-60, 61, 3):
			var x := floori(p.position.x) + dx; var z := floori(p.position.z) + dz
			for k in 16:
				var a := k * TAU / 16; var y := MobLight.height_at(w, x, z); if y > 200: continue
				var n := 0.0; var ice := 0
				for s in 30:
					var qx := floori(x + .5 - sin(a) * s); var qz := floori(z + .5 - cos(a) * s); var q := MobLight.height_at(w, qx, qz); var id: int = w.get_block(qx, q, qz)
					if id == Blocks.WATER or absi(q - y) > 1 or q > 200 or w.get_block(qx, q + 1, qz) in [Blocks.WATER]: n -= 100.0; break
					if q > y: n -= 1.0
					y = q; ice += int(id == Blocks.ICE)
					var shut := false
					for side in [-1, 0, 1]:
						for up in [2, 3]:
							if Blocks.solid[w.get_block(floori(qx + .5 + cos(a) * side), q + up, floori(qz + .5 - sin(a) * side))] == 1: shut = true
					if shut: n -= 40.0
					for side in [-6, -3, 3, 6]:
						var cr: Array = main.weather.signs._crown(floori(qx + .5 + cos(a) * side), floori(qz + .5 - sin(a) * side))
						if not cr.is_empty(): n += 1.0 if cr[1] in [Blocks.LEAVES, Blocks.BIRCH_LEAVES] else -0.5
					if not main.weather.signs._crown(qx, qz).is_empty(): n -= 1.5
				if sc == "ice": n = n * 0.02 + ice
				if n > best: best = n; spot = Vector3(x + .5, MobLight.height_at(w, x, z) + 1, z + .5); dir = a
	print("SNAP ", sc, " from ", spot, " worth ", best)
	p.spawn_at(spot); p.yaw = dir; p.pitch = -0.08; await ticks(240)
	main.ui.hud.visible = false
	if sc in ["winter", "night"]:
		for k in [["cow", 9.0, 1.5], ["cow", 12.0, -2.0]]:
			var at: Vector3 = spot + Vector3(-sin(dir), 0, -cos(dir)) * k[1] + Vector3(cos(dir), 0, -sin(dir)) * k[2]; at.y = MobLight.height_at(w, floori(at.x), floori(at.z)) + 1; main.mobs.spawn(k[0], at)
	RenderingServer.render_loop_enabled = true; await ticks(10)
	print("SNAP MARK ", Engine.get_process_frames(), " ", main.seasons.date())
	var secs := 9.0; var steps := 0
	for i in int(secs * 60):
		var walk := i > 60 and i < 60 * 7
		if sc == "ice": walk = (i > 40 and i < 200) or (i > 330 and i < 440)
		if walk: Input.action_press("move_forward")
		else: Input.action_release("move_forward")
		if sc == "ice" and walk: Input.action_press("sprint")
		else: Input.action_release("sprint")
		if p.hit_wall and p.on_ground: Input.action_press("jump")
		else: Input.action_release("jump")
		p.yaw = dir + sin(i * 0.012) * 0.05; p.pitch = -0.08 + sin(i * 0.02) * 0.08
		if sc == "winter" and i == 430: main.weather.signs._let_go(p.eye_position() + Vector3(-sin(p.yaw), 0, -cos(p.yaw)) * 5.0 + Vector3(0, 2.2, 0))
		await tree.physics_frame
	var s = main.weather.signs; var t0 := Time.get_ticks_usec()
	for i in 200: s.update(1.0 / 60, 0.3)
	print("SNAP cost ", (Time.get_ticks_usec() - t0) / 200000.0, " ms with ", s._leaves.size(), " leaves, ", s._leaves.filter(func(l): return l[5] < 0).size(), " in the air")
	print("SNAP END ", Engine.get_process_frames()); tree.quit()
