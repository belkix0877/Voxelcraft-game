extends SceneTree
## the skeleton in the game: at night, by torchlight, walking, drawing, burning, dead; then what eight of them cost, new against old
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
	var m = mobs.spawn("skeleton", at)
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
	if "f" in parts: await fight()
	if "c" in parts: await cost()
	print("DONE"); quit()
func pictures() -> void:
	mobs.set_physics_process(false); main.ui.visible = false; p.position = spot + Vector3(-12, 1, 0); p.set_physics_process(false)
	var m = await one(spot, 0.0); var mid := spot + Vector3(0, 1.0, 0)
	for v in [["day", 0.5], ["night", 0.0]]:
		await hour(v[1]); m.refresh_light(main.world, game.daylight, true); pose(m, 1.0)
		look(mid + Vector3(1.6, 0.35, 2.7), mid); await shot(v[0] + "_front")
		look(mid + Vector3(-2.2, 0.35, -2.4), mid); await shot(v[0] + "_back")
	look(mid + Vector3(3, 0.6, 9), mid); await shot("night_far")
	m.chasing = true; m.looking = true; m.look_at = mid + Vector3(3, 0.6, 9); m.draw = 1.0; pose(m, 1.0); await shot("night_far_draw"); m.draw = 0.0; m.chasing = false; m.looking = false; pose(m, 1.0)
	# walking and drawing, seen from the side, still at night but by a torch
	main.world.set_block(floori(spot.x) + 2, int(spot.y), floori(spot.z) + 1, Blocks.TORCH); await frames(40); m.refresh_light(main.world, game.daylight, true); pose(m, 1.0)
	print("by the torch: block light ", snappedf(m.blk, 0.01), " sky ", snappedf(m.sky, 0.01), " daylight ", snappedf(game.daylight, 0.01))
	look(mid + Vector3(1.4, 0.35, 2.7), mid); await shot("torch_front")
	m.hspeed = 2.3; pose(m, 1.3); look(mid + Vector3(3.0, 0.2, 0.6), mid); await shot("torch_walk1"); pose(m, 0.15); await shot("torch_walk2"); m.hspeed = 0.0; pose(m, 1.0)
	m.chasing = true; m.looking = true; m.look_at = mid + Vector3(0, 0.9, 8); look(mid + Vector3(3.0, 0.3, 1.0), mid); pose(m, 1.0); await shot("ready")
	for d in [0.3, 0.6]: m.draw = d; pose(m, 0.05); await shot("draw_%d" % int(d * 10))
	m.looking = true; m.look_at = mid + Vector3(0, 0.9, 8); m.draw = 1.0; pose(m, 1.0); look(mid + Vector3(3.0, 0.3, 1.0), mid); await shot("draw_side")
	look(mid + Vector3(0.4, 0.5, 3.4), mid + Vector3(0, .3, 0)); await shot("draw_front")
	m.look_at = mid + Vector3(0, 9, 8); pose(m, 1.0); look(mid + Vector3(3.0, 0.3, 1.0), mid); await shot("draw_up"); m.look_at = mid + Vector3(0, -8, 8); pose(m, 1.0); await shot("draw_down")
	m.draw = 0.0; m.looking = false; await hour(0.5); m.refresh_light(main.world, game.daylight, true); m.burn = 1.0; pose(m, 1.0)
	for i in 14: mobs.fx.fire(spot + Vector3(randf() - .5, randf() * 1.9, randf() - .5) * Vector3(.6, 1, .6))
	look(mid + Vector3(1.6, 0.35, 2.7), mid); await shot("burning")
	m.burn = 0.0; m.dead = 0.6; pose(m, 0.5); await shot("falling")
	await clear(); mobs.set_physics_process(true); p.set_physics_process(true); main.world.set_block(floori(spot.x) + 2, int(spot.y), floori(spot.z) + 1, 0)
func fight() -> void:
	# at night it hunts; then the sun comes up on it
	await hour(0.0); p.position = spot + Vector3(0, 0.1, 0); p.vel = Vector3.ZERO; await frames(10)
	var from := spot + Vector3(9, 0, 0); from.y = ground(from.x, from.z); var m = await one(from, 0.0)
	if m == null: return
	var hp0: float = main.survival.health; var seen := {}; var arrows := 0; var most := 0.0; var near := 99.0; var had := 0; var draws := 0; var was := -1.0
	for i in 60 * 40:
		await physics_frame
		if not is_instance_valid(m): break
		seen[m.state_name()] = seen.get(m.state_name(), 0) + 1; most = maxf(most, m.draw); near = minf(near, m.body.pos.distance_to(p.position))
		if mobs.arrows.size() > had: arrows += 1
		had = mobs.arrows.size()
		if m.draw_t >= 0 and was < 0: draws += 1
		was = m.draw_t; main.survival.health = 20.0
		main.time_of_day = 0.0
	print("40 s at night: states ", seen, " bow drawn ", draws, " arrows ", arrows, " fullest draw ", snappedf(most, 0.01), " nearest ", snappedf(near, 0.1), " its health ", m.hp)
	main.time_of_day = 0.5; var t := 0
	while is_instance_valid(m) and m.dead <= 0 and t < 60 * 60: await physics_frame; t += 1; main.survival.health = 20.0
	print("by day: dead after ", t / 60.0, " s, burning ", is_instance_valid(m) and m.burn > 0); await frames(90); print("gone ", not is_instance_valid(m), " mobs ", mobs.mobs.size(), " errors? see log")
func cost() -> void:
	await hour(0.0); mobs.set_physics_process(false); p.set_physics_process(false); main.set_process(false)
	var mid := spot + Vector3(0, 1, 0); look(mid + Vector3(0, 2.5, 9), mid); RenderingServer.render_loop_enabled = true
	var info := func() -> Array: return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	var old: Dictionary = MobModel._model("skeleton"); var new: Dictionary = MobModel._model("skeleton_v2")
	print("faces old ", old.mesh.surface_get_array_index_len(0) / 6, " new ", new.mesh.surface_get_array_index_len(0) / 6, " box old ", old.mesh.get_aabb(), " new ", new.mesh.get_aabb())
	for h in [0.0, 0.5]:
		await hour(h)
		await clear(); await frames(8); print("hour ", h, " nobody: draws, triangles ", info.call())
		for i in 8:
			var a := spot + Vector3((i % 4) * 1.6 - 2.4, 0, (i / 4) * 2.0 - 1.0); a.y = ground(a.x, a.z); var m = await one(a, 0.0); m.refresh_light(main.world, game.daylight, true)
		for which in ["new", "old", "new", "old"]:
			for m in mobs.mobs: m.model.mesh_instance.mesh = (new if which == "new" else old).mesh; m.model.mesh_instance.skin = (new if which == "new" else old).skin; m.hspeed = 2.3
			await frames(8); var ts := []
			for i in 40:
				var t := Time.get_ticks_usec(); await process_frame; ts.append((Time.get_ticks_usec() - t) / 1000.0)
			ts.sort(); print("hour ", h, " eight ", which, ": draws, triangles ", info.call(), " picture ", snappedf(ts[20], 0.1), " ms (drawn by the processor)")
