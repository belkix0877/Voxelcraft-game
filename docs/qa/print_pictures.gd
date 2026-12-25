extends RefCounted
## docs/qa: pictures of prints in the snow. OUT=folder
var tree: SceneTree; var main; var game; var p; var OUT := OS.get_environment("OUT"); var n := 0
func ticks(k: int) -> void:
	for i in k: await tree.physics_frame
func snap(name: String) -> void:
	RenderingServer.render_loop_enabled = true; await ticks(6); await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png("%s/%02d_%s.png" % [OUT, n, name]); n += 1; print("SNAP ", name); RenderingServer.render_loop_enabled = false
func hour(h: float) -> void:
	main.time_of_day = h; game.time_of_day = h; await ticks(20)
func look(at: Vector3) -> void:
	var d: Vector3 = at - p.eye_position(); p.yaw = atan2(-d.x, -d.z); p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
func run(t: SceneTree) -> void:
	tree = t; game = t.root.get_node("Game"); var st = t.root.get_node("Settings"); st.hold_saves = true; st.apply_preset("medium"); st.set_value("render_distance", 5); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false); st.set_value("music", 0)
	main = load("res://main.tscn").instantiate(); t.root.add_child(main); await ticks(3); RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("Film", "4242", "survival", {"difficulty": "normal"}))
	while game.state != game.State.PLAYING: await tree.process_frame
	p = main.player; main.mobs.spawning = false; main.mobs.clear(); seed(5); var w = main.world; var prints = main.weather.signs.prints
	main.day = 46; main.seasons.move(46.45, p.position, true); main.seasons.settle(); await hour(0.45); await ticks(100)
	# level ground
	var c := Vector3i.ZERO; var best := INF
	for r in range(0, 70, 3):
		for a in 20:
			var x := floori(p.position.x + cos(a * TAU / 20) * r); var z := floori(p.position.z + sin(a * TAU / 20) * r); var y := MobLight.height_at(w, x, z); var bad := 0.0
			for dx in range(-14, 15, 2):
				for dz in range(-14, 15, 2):
					var h := MobLight.height_at(w, x + dx, z + dz); bad += absf(h - y) if h < 200 else 9.0
					for up in range(1, 8): bad += 0.0 if w.get_block(x + dx, h + up, z + dz) in [0] else 0.4
					if w.get_block(x + dx, h, z + dz) in [Blocks.WATER, Blocks.ICE]: bad += 9.0
			if y > 60 and bad < best: best = bad; c = Vector3i(x, y + 1, z)
	print("SNAP ground ", c, " uneven ", best)
	p.spawn_at(Vector3(c) + Vector3(0.5, 0.05, 0.5)); main.ui.hud.visible = false; main.set("held_hidden", true); await ticks(60)
	# every kind's track side by side
	prints.clear(); var kinds := ["you", "villager", "zombie", "skeleton", "spider", "slime", "pig", "sheep", "cow", "mossling", "knight", "thornback"]
	for i in kinds.size():
		var how: Array = SnowPrints.WALKS[kinds[i]]; var s := 0.0; var left := false
		while s < 6.0:
			var x := c.x - 6.0 + i * 1.15; var z := c.z - 2.0 - s; var y := MobLight.height_at(w, floori(x), floori(z)) + 1
			prints.lay(kinds[i], Vector3(x, y, z), Vector3.FORWARD, left); left = not left; s += float(how[1])
	print("SNAP laid ", prints.count())
	var free: Vector3 = Vector3(c) + Vector3(0.5, 0.05, 1.5); p.spawn_at(free); await ticks(20)
	look(Vector3(c.x - 3.0, c.y, c.z - 3.5)); await snap("kinds_left"); look(Vector3(c.x + 4.0, c.y, c.z - 3.5)); await snap("kinds_right")
	prints.clear()
	# the night: a hut, foes and a herd
	var D = t.root.get_node("Data")
	for z in range(-2, 3):
		for x in range(-2, 3):
			for h in range(0, 4):
				var wall := maxi(absi(x), absi(z)) == 2
				w.set_block(c.x + x, c.y + h, c.z + z, D.block_ids.PLANKS if h == 3 or (wall and not (x == 0 and z == 2 and h < 2)) else 0)
	p.spawn_at(Vector3(c) + Vector3(0.5, 0.05, 0.5)); await ticks(30)
	for k in [["zombie", 16, 12], ["spider", -14, 15], ["skeleton", 24, -10], ["cow", -26, -18], ["cow", -24, -15], ["sheep", 20, 26], ["mossling", -12, 30]]:
		var x: int = c.x + k[1]; var z: int = c.z + k[2]; var m = main.mobs.spawn(k[0], Vector3(x + .5, MobLight.height_at(w, x, z) + 1.05, z + .5)); if m == null: print("SNAP no room for ", k)
	await ticks(30); prints.rnd.seed = 11; var t0 := Time.get_ticks_usec(); main.weather.sleep(600.0); print("SNAP slept in ", (Time.get_ticks_usec() - t0) / 1000.0, " ms, prints ", prints.count(), " fell ", prints.fell, " who ", main.mobs.mobs.map(func(m): return m.type))
	for i in prints._spots.size(): if prints._spots[i] != null: prints._spots[i][1] = prints.fell; prints._mm.set_instance_custom_data(i, Color(prints._mm.get_instance_custom_data(i).r, prints.fell, 0, 0))
	main.mobs.set_physics_process(false); main.time_of_day = 0.36; game.time_of_day = 0.36
	p.spawn_at(Vector3(c) + Vector3(0.5, 0.05, 3.6)); await ticks(30); var near: Array = prints._spots.filter(func(s): return s != null and s[0].distance_to(p.position) < 9.0 and s[0].z > c.z + 3); print("SNAP near the door ", near.size()); look(near[0][0] if not near.is_empty() else Vector3(c) + Vector3(2.0, 0, 12)); await snap("door_morning")
	p.flying = true; p.position = Vector3(c) + Vector3(-9, 13, 16); p.set_physics_process(false); await tree.process_frame; look(Vector3(c) + Vector3(0, 0, 3)); await snap("from_above"); await hour(0.5); await snap("noon_above"); await hour(0.95); await snap("night_above")
	await hour(0.4); var cow = main.mobs.mobs.filter(func(m): return m.type == "cow"); if not cow.is_empty(): var q: Vector3 = cow[0].body.pos; var d: Vector3 = (Vector3(c) - q); d.y = 0; d = d.normalized(); p.position = q + d * 9.0 + Vector3(0, 2.5, 0); await tree.process_frame; look(q); await snap("to_the_cow")
	t0 = Time.get_ticks_usec(); for i in 300: prints.update(1.0 / 60)
	print("SNAP update ", (Time.get_ticks_usec() - t0) / 300000.0, " ms a frame"); tree.quit()
