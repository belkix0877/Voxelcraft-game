extends SceneTree
## Records what the game sounds like, in real time and without a screen: SCENE = night (you on a pillar they gather round), fight, village, herd or a boss (thornback, knight, warden, tyrant), SECS, OUT = a .wav.
## Also counts each sound asked for, and how near its creature was. Run without --fixed-fps: the hush before a blow uses real time.
var main; var game; var p; var heard := {}; var warned := -99999; var leads := []
func _heard(d: Dictionary) -> void:
	var k := String(d.get("name", "")) + (" (step)" if d.has("foot") else (" (warning)" if d.has("tell") else (" (call)" if d.has("call") else "")))
	heard[k] = heard.get(k, 0) + 1
	if d.has("tell"): warned = Time.get_ticks_msec()
	elif k == "hurt" and not d.has("pos"): leads.append(Time.get_ticks_msec() - warned)
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); var se = root.get_node("Settings"); se.apply_preset("low"); se.set_value("render_distance", 3)
	var scene := OS.get_environment("SCENE"); var secs := float(OS.get_environment("SECS"))
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("hear_" + scene, "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; var w = main.world; var c := Vector3i(floori(p.position.x), 100, floori(p.position.z))
	for i in 200: await process_frame
	for x in range(-18, 19): for z in range(-18, 19): w.set_block(c.x + x, 99, c.z + z, 1); if maxi(absi(x), absi(z)) == 18: for y in 3: w.set_block(c.x + x, 100 + y, c.z + z, 1)
	p.spawn_at(Vector3(c) + Vector3(0.5, 0, 0.5)); var night := scene in ["night", "fight"]
	if scene == "night":
		for y in 5: w.set_block(c.x, 100 + y, c.z, 1)
		p.spawn_at(Vector3(c) + Vector3(0.5, 5, 0.5))
	var who: Array = {"night": ["zombie", "zombie", "zombie", "zombie", "slime", "slime"],
		"fight": ["zombie", "skeleton", "spider"],
		"village": ["villager", "villager", "villager", "villager", "villager", "villager", "cow", "sheep", "pig"],
		"herd": ["cow", "cow", "cow", "cow", "sheep", "sheep", "sheep", "pig", "pig", "pig"]}.get(scene, [scene])
	for i in 30: await process_frame
	for i in who.size(): var a := i * TAU / who.size(); var d := 13.0 if night else 6.0; main.mobs.spawn(who[i], Vector3(c) + Vector3(cos(a) * d, 0.1, sin(a) * d))
	root.get_node("Events").on("sfx", _heard)
	var rec := AudioEffectRecord.new(); AudioServer.add_bus_effect(0, rec); rec.set_recording_active(true)
	var t0 := Time.get_ticks_msec(); var frames := 0
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		main.time_of_day = 0.0 if night else 0.42; main.survival.health = 20.0; p.yaw += 0.003; frames += 1;
		if scene == "night" and (p.position - Vector3(c)).length() > 5.3: p.spawn_at(Vector3(c) + Vector3(0.5, 5, 0.5))   # knocked off
		await process_frame
	rec.set_recording_active(false); var wav := rec.get_recording()
	if wav != null: wav.save_to_wav(OS.get_environment("OUT"))
	printerr("HEAR %s: %d frames in %.0f s, creatures left %d, wav %s" % [scene, frames, secs, main.mobs.mobs.size(), wav != null])
	var had := leads.filter(func(x): return x < 2000); had.sort()
	printerr("HEAR   blows taken %d, with a warning in the 2 s before: %d, typically %s ms ahead (%s to %s)" % [leads.size(), had.size(), had[had.size() / 2] if had.size() else "-", had[0] if had.size() else "-", had[-1] if had.size() else "-"])
	var ks := heard.keys(); ks.sort_custom(func(a, b): return heard[a] > heard[b])
	for k in ks: printerr("HEAR   %s: %d" % [k, heard[k]])
	quit()
