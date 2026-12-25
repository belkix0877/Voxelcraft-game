extends SceneTree
## a film with the game's own sound (run with --write-movie): a tree is struck in the rain at night, and burns
var main; var game; var st; var p; var sv; var ev
func upto(f: Callable, s := 90.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: print("TIMEOUT"); return false
		await process_frame
	return true
func playing() -> bool: return game.state == game.State.PLAYING
func wait(sim: float, each := Callable()) -> void:         # seconds of the world
	var n := int(sim * 60)
	for i in n:
		await physics_frame
		if each.is_valid() and i % 60 == 0: each.call()
func force(stage: int, thunder: bool, secs: float) -> void:
	var s = main.weather.storm; s.thunder = thunder; s.enter(stage); s.thunder = thunder; s.timer = secs; s.length = secs
	if stage == 3: s.target = 1.0 if thunder else 0.7
func clear_view(far: float, skip: Array) -> Array:       # [a crown's top, where to stand with nothing between]
	var L = load("res://world/lightning.gd"); var home: Vector3 = p.position
	for r in range(6, 80, 3):
		for a in 24:
			var t: Vector3i = L.top(main.world, floori(home.x + cos(a * TAU / 24) * r), floori(home.z + sin(a * TAU / 24) * r))
			if t.y < 0 or main.weather.fire.burns(main.world.get_block(t.x, t.y, t.z)) != "leaf" or skip.any(func(q): return Vector3(q).distance_to(Vector3(t)) < 14): continue
			for b in 16:
				var at := Vector3(t) + Vector3(cos(b * TAU / 16) * far, 0, sin(b * TAU / 16) * far); var g: Vector3i = L.top(main.world, floori(at.x), floori(at.z))
				if g.y < 0 or main.weather.fire.burns(main.world.get_block(g.x, g.y, g.z)) != "": continue
				var eye := Vector3(g) + Vector3(.5, 2.6, .5); var ok := true
				for low in [0.0, -4.0]:
					var to := Vector3(t) + Vector3(.5, low, .5) - eye
					for k in range(1, int((to.length() - 4.0) * 2)):
						var q := (eye + to.normalized() * k * 0.5).floor()
						if main.world.is_solid(int(q.x), int(q.y), int(q.z)): ok = false; break
				if ok: return [t, Vector3(g) + Vector3(.5, 1.02, .5)]
	return []

func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 5); st.set_value("far_terrain", "off"); st.set_value("music", 0.0)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame;
	game.play_world(game.create_world("Film", "4242", "survival", {"keep_inventory": true})); await upto(playing)
	p = main.player; sv = main.survival; main.mobs.spawning = false; await upto(func() -> bool: return main.world.meshed_around(p.position, 3).x >= 45, 40); main.mobs.clear(); main.ui.visible = false
	var w = main.weather; var s = w.storm; var v := clear_view(9.0, [])
	if v.is_empty(): print("no view"); quit(); return
	p.position = v[1]; p.vel = Vector3.ZERO; var turn := [0.0]
	var hold := func() -> void:
		force(3, true, 100.0); s.rain = 1.0; s.gloom = 1.0; s.wind = 0.6; w._thunder_t = 99.0; main.time_of_day = 0.42; game.time_of_day = 0.42; sv.health = 20.0
		var to: Vector3 = Vector3(v[0]) + Vector3(.5, -2.5, .5) - p.eye_position(); p.yaw = atan2(-to.x, -to.z) + turn[0]; p.pitch = atan2(to.y, Vector2(to.x, to.z).length()) * (1.0 - absf(turn[0]) / 2.0)
	hold.call(); await wait(3.0); await upto(func() -> bool: return main.world.meshed_around(p.position, 3).x >= 45, 40)
	print("START ", Engine.get_frames_drawn(), " ", Engine.get_process_frames())
	var d0: Vector3 = p.position
	w.lightning.strike(v[0]); w.flash = 0.0
	for i in 150: hold.call(); await process_frame
	var f = w.fire; f.set_process(false); var dir: Vector3 = (d0 - Vector3(v[0])) * Vector3(1, 0, 1); dir = dir.normalized()
	for b in AudioServer.bus_count: print('BUS ', AudioServer.get_bus_name(b), ' -> ', AudioServer.get_bus_send(b))
	for loop in [false, true]:                                      # the storm alone, and with the fire
		for far in [5.0, 9.0, 20.0, 40.0, 60.0]:
			for i in 120:
				hold.call(); p.position = Vector3(v[0]) + dir * far + Vector3(0, 0, 0); p.vel = Vector3.ZERO
				for q in f.fires: f.fires[q].t = minf(f.fires[q].t, 2.0)
				for b in AudioServer.bus_count:
					var bn := AudioServer.get_bus_name(b)
					if bn == "SFX": AudioServer.set_bus_mute(b, not loop)
					elif bn in ["Rain", "Outdoors", "Ambient", "Music"]: AudioServer.set_bus_mute(b, loop)
				await process_frame
				if i == 50: print("MARK ", loop, " ", far, " ", Engine.get_process_frames(), " away ", snappedf(f._roar.global_position.distance_to(p.eye_position()), 0.1), " alight ", f.fires.size(), " loud ", f._loud)
	print("END ", Engine.get_process_frames()); quit()
