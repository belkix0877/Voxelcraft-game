extends SceneTree
## how a creature falls when it's killed: a strip of moments, from the side it was struck from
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
var WIDE := float(OS.get_environment("WIDE")) if OS.get_environment("WIDE") != "" else 1.0
var WHEN := Array(OS.get_environment("WHEN").split(",")).map(func(x): return float(x))
func pictures() -> void:
	mobs.set_physics_process(false); mobs.set_process(false); main.ui.visible = false; p.position = spot + Vector3(-12, 1, 0); p.set_physics_process(false); await hour(float(OS.get_environment("HOUR")))
	for x in range(-6, 7):
		for z in range(-6, 7):
			for y in 3: main.world.set_block(floori(spot.x) + x, int(spot.y) + y, floori(spot.z) + z, Blocks.AIR)
			main.world.set_block(floori(spot.x) + x, int(spot.y) - 1, floori(spot.z) + z, Blocks.SAND)
	await frames(40)
	var mid := spot + Vector3(0, 0.75, 0); var struck: bool = OS.get_environment("KB") != "0"
	for round in 2:
		seed(3 + round); var m = await one(spot, 0.0); m.set_process(false); m.set_physics_process(false); m.model._side = 1.0; m.refresh_light(main.world, game.daylight, true); m.chasing = true; m.looking = true; m.look_at = spot + Vector3(0, 1.6, 2.5)
		pose(m, 1.2); m.chasing = false; m.looking = false; m.kb = Vector2(0, -7) if struck else Vector2.ZERO; m.dead = 0.001
		var at := 0.0
		for k in WHEN:
			while at < k: at += 1.0 / 60; m.dead = at; m.model.animate(m, 1.0 / 60)
			look(mid + (Vector3(1.9, 0.9, 2.9) * WIDE if round == 0 else Vector3(3.3, 0.5, 0.3) * WIDE), mid - Vector3(0, 0.2, 0)); await shot("%d_%.2f" % [round, k])
		await clear()
