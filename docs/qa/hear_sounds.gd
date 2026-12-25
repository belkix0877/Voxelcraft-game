extends SceneTree
## what you hear, in the real game: PART=cave (each cave sound, your steps, the steps behind you, one that comes by itself) or land (fires, thunder, metal)
var main; var game; var p; var w
func mark(n: String) -> void: print("MARK %s %d" % [n, Engine.get_process_frames()])
func frames(n: int) -> void:
	for i in n:
		if game.state != game.State.PLAYING: print("STATE was ", game.state, " dead ", main.survival.get("dead")); game.state = game.State.PLAYING
		main.survival.health = 20.0; await process_frame
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); var st = root.get_node("Settings"); var ev = root.get_node("Events"); var au = root.get_node("Audio"); st.hold_saves = true
	st.apply_preset("low"); st.set_value("render_distance", 3); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false); st.set_value("music_volume", 0.0)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	game.play_world(game.create_world("Hear", "4242", "survival", {"difficulty": "peaceful"}))
	while game.state != game.State.PLAYING: await process_frame
	RenderingServer.render_loop_enabled = false; p = main.player; main.mobs.spawning = false; main.mobs.clear(); w = main.weather
	au._next_music = 99999.0; main.survival.set_process(false); main.survival.health = 20.0
	var cave := OS.get_environment("PART").begins_with("cave"); var at: Vector3i = [Vector3i(179, 18, -83), Vector3i(119, 18, -83)][int(OS.get_environment("PART") == "cave2")]; var yaw: float = [180.0, -90.0][int(OS.get_environment("PART") == "cave2")]
	if cave:
		p.position = Vector3(at) + Vector3(.5, 1, .5); p.vel = Vector3.ZERO; p.set_physics_process(false)
		await frames(150)
		var g: int = at.y
		while main.world.get_block(at.x, g - 1, at.z) == 0 and g > 2: g -= 1
		p.position = Vector3(at.x + .5, g + 0.05, at.z + .5); p.set_physics_process(true)
		p.yaw = deg_to_rad(yaw); await frames(60)
		var u = w.unseen; u.wait = 9999.0
		var c = u.look(p.eye_position(), float(w._told.get("space", {}).get("size", 0)))
		print("CAVE in ", au.in_a_cave(w._told), " size ", w._told.space, " large ", c.large, " long ", c.long, " farthest ", c.ways[0][1], " light ", main.world.approx_light(p.eye_position()))
		var to: Vector3 = c.ways[0][0]; p.yaw = atan2(-to.x, -to.z); au._next_stone = 9999.0; u._quiet = 99.0
		for i in range(-1, 20):
			for side in [-1, 0, 1]:
				var q: Vector3 = p.position + to * float(i) + Vector3(-to.z, 0, to.x) * float(side)
				main.world.set_block(floori(q.x), g - 1, floori(q.z), 1)
				for h in 3: main.world.set_block(floori(q.x), g + h, floori(q.z), 0)
		await frames(20); mark("quiet"); await frames(60)
		mark("steps"); Input.action_press("move_forward"); await frames(120); Input.action_release("move_forward"); mark("gap"); print("WALKED ", snappedf(p.position.distance_to(Vector3(at)), .1), " size now ", w._told.space.size); await frames(45)
		for k in [0, 7]:
			u._quiet = 99.0; au._next_stone = 9999.0; u._play(k, c); mark("kind%d" % k); await frames(int(minf(u.voice.stream.get_length(), 9.0) * 30)); u.voice.stop(); u.room.stop()
		# yours, and then not yours
		Input.action_press("move_back"); u.wait = 9999.0; u._armed = 40.0; mark("walk"); await frames(115); u._armed = 40.0; Input.action_release("move_back"); mark("stop"); print("ARMED ", u._armed, " steps ", u._walk.n); await frames(4); print("ECHO ", u._echo.size()); await frames(90)
		# by itself: calm for 25 s, and nothing asked
		u.heard[9] = 9
		var had := 0
		for h in u.heard: had += h
		print("STATE playing ", game.is_playing()); u.wait = 0.0; u._quiet = 24.0; mark("itself"); var n := 0
		while n < 240:
			await process_frame; n += 1; var now := 0
			for h in u.heard: now += h
			if now > had: print("ITSELF after %.1f s, the next in %.0f s" % [n / 30.0, u.wait]); break
		await frames(120); w.unseen._fight({}); mark("fight"); await frames(45); print("SILENT ", not u.voice.playing)
	else:
		main.time_of_day = 0.45; game.time_of_day = 0.45; await frames(60)
		mark("quiet"); await frames(60)
		var f = w.fire.get_script().new(); f.setup(main.world, p); root.add_child(f)
		for far in [5, 20, 40]:
			var near := []
			for i in 30:
				var b := Vector3i(p.position) + Vector3i(far + i % 3, 3 + i / 9, i % 4); near.append([Vector3(b).distance_squared_to(p.position), b])
			for i in 60: f._sound(near, 1.0 / 30); await process_frame
			mark("fire%d" % far)
			for i in 90: f._sound(near, 1.0 / 30); await process_frame
			f._roar.stop(); f._loud = 0.0
		for i in 4:
			mark("thunder%d" % i); ev.emit_event("sfx", {"name": "thunder", "vol": 1.0, "far": 0.1}); print("NEAR ", au._tore); await frames(150); au.last_2d.stop()
		for m in ["stone", "metal"]:
			mark("step_" + m)
			for i in 8: ev.emit_event("sfx", {"name": "step", "mat": m, "vol": 0.55}); await frames(14)
	mark("end"); print("DONE"); quit()
