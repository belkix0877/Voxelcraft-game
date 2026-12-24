extends SceneTree
## How many footsteps creatures would make if each planted foot sounded: a pen, a village's worth and a night chase,
## plus what the walk cycle does after a stop and while the game is paused. Counts plants (sin(phase) at its ends).
var main; var game; var p
func plants(ms: Array, secs: float) -> Array:
	var was := {}; var n := 0; var per := {}; var frames := int(secs * 60)
	for m in ms: was[m] = floori((m.model.phase - PI / 2) / PI); per[m] = 0
	for i in frames:
		main.time_of_day = 0.9; main.survival.health = 20.0; await process_frame
		for m in ms:
			if not is_instance_valid(m): continue
			var k := floori((m.model.phase - PI / 2) / PI)
			if k > was[m]: n += k - was[m]; per[m] += k - was[m]
			was[m] = k
	return [n / secs, per.values().max() / secs]
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); var se = root.get_node("Settings"); se.apply_preset("low"); se.set_value("render_distance", 3)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("st", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; var w = main.world; var c := Vector3i(floori(p.position.x), 100, floori(p.position.z))
	for i in 120: await process_frame
	for x in range(-13, 14): for z in range(-13, 14): w.set_block(c.x + x, 99, c.z + z, 3); if maxi(absi(x), absi(z)) == 13: for y in 3: w.set_block(c.x + x, 100 + y, c.z + z, 3)
	p.spawn_at(Vector3(c) + Vector3(0.5, 0, 0.5))
	for t in ["cow", "villager", "zombie", "spider"]:
		var ms := []
		for i in 10: ms.append(main.mobs.spawn(t, Vector3(c) + Vector3(cos(i * 0.628) * 9, 0.1, sin(i * 0.628) * 9)))
		for i in 30: await process_frame
		var r = await plants(ms, 12.0); printerr("STEPS 10 x %s: %.1f a second together, busiest one %.1f" % [t, r[0], r[1]])
		if t == "zombie":
			var fast = ms.filter(func(m): return is_instance_valid(m)); fast.sort_custom(func(a, b): return a.hspeed > b.hspeed)
			var before: float = fast[0].model.phase; printerr("STEPS pausing with a zombie at %.2f blocks/s" % fast[0].hspeed)
			game.set_state(game.State.PAUSED); for i in 120: await process_frame
			printerr("STEPS paused 2 s: its walk cycle moved %.1f half strides; tree paused %s" % [(fast[0].model.phase - before) / PI, paused]); game.set_state(game.State.PLAYING)
		main.mobs.clear()
	printerr("STEPS DONE"); quit()
