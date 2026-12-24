extends SceneTree
## the spider in the real game: on the flat with a leap, up stairs, up a wall, dying. Follows its feet and takes a strip of pictures of each
var main; var game; var st; var p; var ev; var sounds := {}
const SCENES := {"leap": 0, "stairs": 1, "wall": 2}
func upto(f: Callable, s := 90.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: print("TIMEOUT"); return false
		await process_frame
	return true
func snap(cam: Camera3D, n: String, look: Vector3, from: Vector3) -> void:
	paused = true; cam.look_at_from_position(from, look); cam.current = true; RenderingServer.render_loop_enabled = true
	for i in 2: await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); RenderingServer.render_loop_enabled = false; paused = false
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); ev = root.get_node("Events"); st.hold_saves = true
	st.apply_preset("medium"); st.set_value("render_distance", 3); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("Legs", "4242", "survival", {"difficulty": "normal", "keep_inventory": true})); await upto(func() -> bool: return game.state == game.State.PLAYING)
	p = main.player; main.mobs.spawning = false; await upto(func() -> bool: return main.world.meshed_around(p.position, 2).x >= 25, 40); main.mobs.clear(); main.ui.visible = false
	var o := Vector3i(floori(p.position.x), 90, floori(p.position.z)); var w = main.world
	for z in range(-4, 5):
		for x in range(-14, 15):
			for y in range(0, 9): w.set_block(o.x + x, o.y + y, o.z + z, 0)
			w.set_block(o.x + x, o.y - 1, o.z + z, 21)
	ev.on("sfx", func(d): var k: String = "%s %s" % [d.get("name"), d.get("mat", "")]; sounds[k] = sounds.get(k, 0) + 1)
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 45
	for scene in SCENES:
		if OS.get_environment("ONLY") != "" and not scene in OS.get_environment("ONLY"): continue
		for x in range(-14, 15):
			for z in range(-4, 5):
				for y in range(0, 5): w.set_block(o.x + x, o.y + y, o.z + z, 21 if (scene == "stairs" and y < x + 4 and y < 4) or (scene == "wall" and x >= 0 and y < 4) else 0)
		p.position = Vector3(o) + Vector3(8.5 if scene != "leap" else 5.5, 4.05 if scene != "leap" else 0.05, 0.5); p.vel = Vector3.ZERO; main.time_of_day = 0.42; sounds.clear()
		for i in 60: await physics_frame
		var m = main.mobs.spawn("spider", Vector3(o) + Vector3(-9.5, 0.02, 0.5)); m.yaw = PI / 2; m.angry = 60.0
		var k := 0; var deep := 0.0; var deep_at := ""; var high := 0; var n := 0; var climbs := 0; var climbing := false; var leaps := 0; var longest := 0; var run := 0; var bite := 0; var spin := 0.0; var was: float = m.model.yaw_s; var peak := 0.0
		for i in 60 * 9:
			await physics_frame; await process_frame; main.survival.health = 20.0; main.time_of_day = 0.42
			if not is_instance_valid(m) or not m.alive(): break
			var sp = m.model._spider; n += 1; peak = maxf(peak, sp.climb); spin = maxf(spin, absf(wrapf(m.model.yaw_s - was, -PI, PI)) * 60); was = m.model.yaw_s
			if sp.climb > 0.2: run += 1; longest = maxi(longest, run)
			else: run = 0
			if sp.climb > 0.2 and not climbing: climbs += 1
			climbing = sp.climb > 0.2; leaps += int(m.vel_y > 5.5); bite += int(m.attack_anim > 0.98)
			var under := 0
			for f in 8:
				var at: Vector3 = m.model.to_global(sp.feet[f]); var b := Vector3i(at.floor())
				if w.get_block(b.x, b.y, b.z) != 0:
					var d := 0.0
					while d < 1.6 and w.is_solid(floori(at.x), floori(at.y + d), floori(at.z)): d += 0.02
					under = maxi(under, int(d * 100))
				elif sp._air < 0.2 and sp.climb < 0.05 and sp.feet[f].y < 0.01 and not w.is_solid(floori(at.x), floori(at.y - 0.3), floori(at.z)): high += 1
			if under > deep * 100: deep = under / 100.0; deep_at = "x %.1f climb %.2f" % [m.body.pos.x - o.x, sp.climb]
			var x: float = m.body.pos.x - o.x
			if scene == "leap" and m.on_ground and leaps == 0 and p.position.distance_to(m.body.pos) < 3.6 and p.position.distance_to(m.body.pos) > 2.6:      # (left to itself it leaps by chance)
				m.body.vel.y = 6.5; m.kb = Vector2(5, 0)
			var when: bool = (i % (7 if scene == "stairs" else 9) == 0 and x > (-4.4 if scene == "stairs" else -1.3)) if scene != "leap" else (i % 5 == 0 and x > 1.6)
			if when and k < 10 and OS.get_environment("OUT") != "":
				k += 1; var c: Vector3 = m.body.pos + Vector3(0, 0.6, 0); await snap(cam, "%s_%02d" % [scene, k], c, c + Vector3(0.8, 0.9, 4.2)); print("    ", scene, " ", k, ": x ", snappedf(x, .1), " y ", snappedf(m.body.pos.y - o.y, .1), " climb ", snappedf(sp.climb, .01), " air ", snappedf(sp._air, .01), " vel_y ", snappedf(m.vel_y, .1), " bite ", snappedf(m.attack_anim, .1))
		print(scene, ": ", n / 60.0, " s, at the end x ", snappedf(m.body.pos.x - o.x, .1), " y ", snappedf(m.body.pos.y - o.y, .1), " | climbs ", climbs, " (longest ", snappedf(longest / 60.0, .01), " s, most ", snappedf(peak, .01), ") leap frames ", leaps, " bites ", bite, " | a foot in stone at most ", deep, " (", deep_at, ") | standing feet in the air ", snappedf(100.0 * high / maxi(n * 8, 1), .1), "% | sounds ", sounds)
		if scene == "leap":
			m.hp = 0.0; main.mobs.kill(m, false)
			for i in 5:
				for j in 8: await physics_frame
				if is_instance_valid(m) and OS.get_environment("OUT") != "": var c: Vector3 = m.body.pos + Vector3(0, 0.5, 0); await snap(cam, "dead_%02d" % (i + 1), c, c + Vector3(0.8, 0.9, 4.2))
		main.mobs.clear(); await process_frame
	print("DONE"); quit()
