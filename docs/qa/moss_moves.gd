extends SceneTree
## how a creature falls when it's killed: the Mossling's burrow moves in motion: off, home and proud, limping beside you; and what its sore paw does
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
func note(m, what: String) -> void:
	var at := []
	for i in m.model.parts.size():
		if String(m.model.parts[i].tag) in ["armL", "armR", "foreL", "foreR", "FL", "FR"] or what == "parts": at.append("%s %.2f" % [m.model.parts[i].tag, (m.model.skel.get_bone_global_pose(i) * Vector3.ZERO).y])
	print(what, " ", at)
func pictures() -> void:
	mobs.spawning = false; main.ui.visible = false; p.set_physics_process(false); p.visible = false
	for x in range(-14, 8):
		for z in range(-6, 7):
			for y in 4: main.world.set_block(floori(spot.x) + x, int(spot.y) + y, floori(spot.z) + z, Blocks.AIR)
			main.world.set_block(floori(spot.x) + x, int(spot.y) - 1, floori(spot.z) + z, Blocks.DIRT)
	await frames(40); var hold := func() -> void:
		main.time_of_day = 0.45; game.time_of_day = 0.45; p.vel = Vector3.ZERO; main.survival.health = 20.0
	p.position = spot + Vector3(0, 0, 3); RenderingServer.render_loop_enabled = true
	var m = mobs.spawn("mossling", spot); m.owned = true; m.following = false; m.stay_at = spot; m.pet_name = "Bean"
	for i in 90: hold.call(); await process_frame
	look(spot + Vector3(0.9, 0.9, 2.2), spot + Vector3(0, 0.25, 0))
	if OS.get_environment("ALL") != "": m._begin("leave")
	print("MARK leave ", Engine.get_process_frames())
	for i in (115 if OS.get_environment('ALL') != '' else 1): hold.call(); await process_frame
	m.downed = false; m.visible = true; m.yaw = 0.0
	if OS.get_environment("ALL") != "": m._begin("rise"); m._tale = "proud"
	print("MARK rise ", Engine.get_process_frames())
	for i in (270 if OS.get_environment('ALL') != '' else 1): hold.call(); await process_frame
	var box := []
	for g in load("res://entities/mob_model.gd").characters().geo[load("res://entities/mob_model.gd").source_model("mossling")]:
		var a: Array = g.geo.pos; var bb := AABB(Vector3(a[0], a[1], a[2]), Vector3.ZERO)
		for q in range(3, a.size(), 3): bb = bb.expand(Vector3(a[q], a[q + 1], a[q + 2]))
		box.append(bb)
	for k in ["limp", "sound"]:
		m.limp = k == "limp"; m._act = ""; m.following = true; m.place(spot + Vector3(5, 0, 0)); p.position = spot + Vector3(3, 0, 0); print("MARK ", k, " ", Engine.get_process_frames())
		for i in 240:
			hold.call(); p.position.x = spot.x + 3.0 - i / 60.0 * 2.4; await process_frame
			var b: Vector3 = m.model.global_position; look(b + Vector3(-1.1, 0.3, 1.5), b + Vector3(0, 0.25, 0))
			if i > 90:
				var o := []
				for q in m.model.parts.size():
					var low := INF
					for c in 8: low = minf(low, (m.model.global_transform * m.model.skel.get_bone_global_pose(q) * box[q].get_endpoint(c)).y - spot.y)
					o.append("%s:%.3f:%.3f" % [m.model.parts[q].tag, low, m.model.global_position.x + (m.model.skel.get_bone_global_pose(q).origin).x * 0.0])
				print("F ", k, " ", i, " ", snappedf(m.hspeed, 0.01), " ", " ".join(o))
	print("END ", Engine.get_process_frames())
