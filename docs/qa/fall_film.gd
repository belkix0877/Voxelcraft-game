extends SceneTree
## how a creature falls when it's killed: a film with sound: real creatures, really struck, at dusk
var main; var game; var st; var mobs; var p; var cam: Camera3D; var spot := Vector3.ZERO
func frames(n: int) -> void:
	for i in n: await process_frame
func upto(f: Callable, ms := 90000) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > ms: print("TIMEOUT"); return false
		await process_frame
	return true
func ground(x: float, z: float) -> float: return float(MobLight.height_at(main.world, floori(x), floori(z)) + 1)
func hour(h: float) -> void:
	main.time_of_day = h; game.time_of_day = h; await frames(6)
func look(from: Vector3, at: Vector3) -> void: cam.look_at_from_position(from, at); cam.current = true
func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true; await frames(4)
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); RenderingServer.render_loop_enabled = false
func clear() -> void:
	mobs.clear(); await frames(2)
func one(at: Vector3, yaw: float) -> Mob:
	var m = mobs.spawn(OS.get_environment("WHO"), at)
	if m == null: print("NO ROOM at ", at); return null
	m.yaw = yaw; m.target_yaw = yaw; m.model.yaw_s = yaw; m.on_ground = true
	return m
func pose(m, secs: float) -> void:      # its picture side alone, no thinking
	for i in int(secs * 30): m.model.animate(m, 1.0 / 30)
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); st.hold_saves = true
	st.apply_preset(OS.get_environment("PRESET")); st.set_value("render_distance", 4); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("Bones", "4242", "survival", {"difficulty": "normal", "keep_inventory": true}))
	await upto(func() -> bool: return game.state == game.State.PLAYING); mobs = main.mobs; p = main.player; mobs.spawning = false; await clear(); await frames(60)
	cam = Camera3D.new(); root.add_child(cam); cam.fov = 45
	# the flattest open 9 x 9 near the player
	var best := 99.0
	for dx in range(-24, 25, 2):
		for dz in range(-24, 25, 2):
			var c := Vector2(floorf(p.position.x) + dx + .5, floorf(p.position.z) + dz + .5); var lo := 999.0; var hi := -1.0
			for a in range(-4, 5):
				for b in range(-4, 5):
					var g := ground(c.x + a, c.y + b); lo = minf(lo, g); hi = maxf(hi, g)
			var wet: bool = main.world.get_block(floori(c.x), int(lo) - 1, floori(c.y)) == Blocks.WATER
			if hi - lo < best and hi < 200 and not wet: best = hi - lo; spot = Vector3(c.x, ground(c.x, c.y), c.y)
	print("place ", spot, " uneven by ", best)
	var parts := OS.get_environment("PART")
	if "p" in parts: await pictures()
	print("DONE"); quit()
func pictures() -> void:
	mobs.spawning = false; main.ui.visible = false; p.position = spot + Vector3(-1.2, 0, 3.4); p.set_physics_process(false); p.visible = false
	for x in range(-6, 7):
		for z in range(-6, 7):
			for y in 3: main.world.set_block(floori(spot.x) + x, int(spot.y) + y, floori(spot.z) + z, Blocks.AIR)
			main.world.set_block(floori(spot.x) + x, int(spot.y) - 1, floori(spot.z) + z, Blocks.GRASS)
	RenderingServer.render_loop_enabled = true; main.survival.set_process(false)
	var st0 := Engine.get_process_frames(); var hold := func() -> void:
		main.time_of_day = 0.745; game.time_of_day = 0.745; p.vel = Vector3.ZERO; main.survival.health = 20.0
	for i in 60: hold.call(); await process_frame
	var n := 0
	for what in ([["knight", Vector3(0, 0, -0.4), Vector3(0, 0, -1)]] if OS.get_environment("WHO") == "knight" else [["skeleton", Vector3(0.9, 0, 0.6), Vector3(0, 0, -1)], ["zombie", Vector3(-0.6, 0, -0.6), Vector3(0, 0, -1)], ["skeleton", Vector3(-0.9, 0, 0.4), Vector3(0.6, 0, -0.8)]]):
		var m = mobs.spawn(what[0], spot + what[1]); if m == null: print("NO ROOM"); continue
		look(spot + Vector3(-1.6, 1.5, 4.0), spot + Vector3(0, 0.55, -0.6)); print("MARK ", what[0], " ", Engine.get_process_frames())
		for i in 36: hold.call(); m.hp = maxf(m.hp, 1.0); await process_frame
		m.hp = 1.0; mobs.hit(m, 50.0, m.body.pos - what[2] * 2.0, true)
		for i in (190 if what[0] == "knight" else 130): hold.call(); await process_frame
		print("  there still: ", is_instance_valid(m) and m in mobs.mobs, " bodies ", mobs.mobs.size()); n += 1
	for i in 60: hold.call(); await process_frame
	print("left ", mobs.mobs.size())
