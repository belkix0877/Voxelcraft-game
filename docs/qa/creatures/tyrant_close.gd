extends SceneTree
## The Tyrant's own blow and his enraged slam: does each happen, and is it heard before it lands? He starts just under half
## health. HOW = still (you stand), hug (you run at him all the time), circle (you run round him), roof (you stand level with
## him on a 4-high block). SECS of game time, with --fixed-fps 60.
var main; var game; var p; var t := 0.0; var warned := {}; var leads := {}; var tally := {}; var crushed := -99.0; var doubles := []; var gaps := []
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); var se = root.get_node("Settings"); se.apply_preset("low"); se.set_value("render_distance", 3)
	var how := OS.get_environment("HOW"); var secs := float(OS.get_environment("SECS"))
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("ty_" + how, "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; var w = main.world; var c := Vector3i(floori(p.position.x), 100, floori(p.position.z))
	for i in 200: await process_frame
	for x in range(-18, 19): for z in range(-18, 19): w.set_block(c.x + x, 99, c.z + z, 1); if maxi(absi(x), absi(z)) == 18: for y in 4: w.set_block(c.x + x, 100 + y, c.z + z, 1)
	var up := 4 if how == "roof" else 0
	if up > 0:
		for x in range(-2, 3): for z in range(-2, 3): for y in up: w.set_block(c.x + x, 100 + y, c.z + z, 1)
	p.spawn_at(Vector3(c) + Vector3(0.5, up, 0.5)); for i in 60: await process_frame
	var b = main.mobs.spawn("tyrant", Vector3(c) + Vector3(8.5, 4, 0.5)); b.hp = b.max_hp * 0.49
	var ev = root.get_node("Events")
	ev.on("sfx", func(d): if d.has("tell"): warned[String(d.name)] = t)
	ev.on("player_damage", _hit)
	var slams := 0; var landed := 0; var was := "idle"; var near := INF; var low := INF
	while t < secs:
		main.time_of_day = 0.42; if t - crushed > 1.0: main.survival.health = 20.0
		if crushed > 0.0 and absf(t - crushed - 0.9) < 0.009: doubles.append(snappedf(20.0 - main.survival.health, 0.1))
		b.hp = b.max_hp * 0.49
		for m in main.mobs.mobs.duplicate(): if m.type == "imp": main.mobs.remove(m)
		var to: Vector3 = b.body.pos - p.position; var flat := Vector2(to.x, to.z).length(); near = minf(near, flat)
		if flat < 2.2: low = minf(low, to.y)
		if b.boss_state == "slam_up" and was == "idle": slams += 1
		if was == "slam_down" and b.boss_state == "idle": landed += 1
		was = b.boss_state
		if how in ["hug", "circle"]:
			p.yaw = atan2(-to.x, -to.z) + (PI * 0.45 if how == "circle" and flat < 9.0 else 0.0); Input.action_press("move_forward")
		t += 1.0 / 60.0; await process_frame
	printerr("TYRANT %s, %.0f s: slams begun %d, landed %d; nearest %.1f blocks; within 2.2 blocks his feet came down to %.1f above yours (his blow needs under 1.5)" % [how, secs, slams, landed, near, low])
	for k in tally: var l: Array = leads[k]; l.sort(); printerr("TYRANT   %s: %d times, warning %.2f s ahead (%.2f to %.2f)" % [k, tally[k], l[l.size() / 2], l[0], l[-1]])
	printerr("TYRANT   his own blow after a slam that hit you, seconds later: %s; health lost over each slam: %s" % [gaps, doubles])
	printerr("TYRANT DONE"); quit()
func _hit(d: Dictionary) -> void:
	var k := String(d.get("cause", "?")); tally[k] = tally.get(k, 0) + 1
	if k.contains("crushed"): crushed = t
	elif k.contains("got you") and k.contains("Tyrant") and t - crushed < 1.0: gaps.append(snappedf(t - crushed, 0.01))
	var from: String = "roar" if k.contains("crushed") else "fireball"
	leads[k] = leads.get(k, []) + [t - float(warned.get(from, -99.0))]
