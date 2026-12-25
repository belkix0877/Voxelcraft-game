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
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 5); st.set_value("far_terrain", "off"); st.set_value("music", 0.0)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame;
	game.play_world(game.create_world("Film", "4242", "survival", {"keep_inventory": true})); await upto(playing)
	p = main.player; sv = main.survival; main.mobs.spawning = false; await upto(func() -> bool: return main.world.meshed_around(p.position, 3).x >= 45, 40); main.mobs.clear(); main.ui.visible = false
	var w = main.weather; var s = w.storm; w.fire.set_process(false); w.lightning.set_process(false); var A = root.get_node("Audio"); var ev = root.get_node("Events")
	var hold := func() -> void:
		force(1, true, 100.0); s.rain = 0.0; s.gloom = 0.7; s.wind = 0.6; w._thunder_t = 99.0; main.time_of_day = 0.42; game.time_of_day = 0.42; sv.health = 20.0; w.flash = 0.0; p.vel = Vector3.ZERO
	for i in 120: hold.call(); await process_frame
	for round in 2:
		seed(7 + round); A._bags.clear() if "_bags" in A else null
		for q in A.players_2d: q.stop()
		print("MARK ", Engine.get_process_frames()); ev.emit_event("sfx", {"name": "thunder", "vol": 0.6, "far": 1.0}); var roll = null; var gone := 0
		for q in A.players_2d:
			if q.playing and q.bus == "Thunder": roll = q; print("  take ", q.stream.resource_path.get_file())
		var st0 = roll.stream if roll != null else null
		for i in 300:
			hold.call()
			if i % 10 == 4: ev.emit_event("sfx", {"name": "step", "mat": "grass", "vol": 0.55})      # running: three steps a second
			await process_frame
			if gone == 0 and roll != null and (not roll.playing or roll.stream != st0): gone = i; print("  over after ", snappedf(i / 30.0, 0.1), " s")
	print("END ", Engine.get_process_frames()); quit()
