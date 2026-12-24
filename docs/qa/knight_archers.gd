extends SceneTree
## the Barrow Knight at half health calls two archers: do they come out, see you, draw, hit, and look right in the dark arena?
var main; var game; var p; var sv; var cam: Camera3D
func upto(f: Callable, s := 60.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: print("TIMEOUT"); return false
		await process_frame
	return true
func of(kind: String) -> Array: return main.mobs.mobs.filter(func(m): return m.type == kind and m.alive())
func shot(n: String, from: Vector3, at: Vector3) -> void:
	paused = true; cam.look_at_from_position(from, at); cam.current = true; RenderingServer.render_loop_enabled = true
	for i in 4: await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); RenderingServer.render_loop_enabled = false; paused = false
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("medium"); st.set_value("render_distance", 4); st.set_value("far_terrain", "off")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("knight", "4242", "survival", {"difficulty": "normal"})); await upto(func() -> bool: return game.state == game.State.PLAYING, 90)
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; sv = main.survival
	var b: Dictionary = main.world.gen.structures.barrows.barrow_at(floori(-95 / 160.0), floori(66 / 160.0)); var fl: Dictionary = b.floors[2]; var ar: Dictionary = fl.rooms[fl.arena]
	var c := Vector3(ar.cx + 0.5, fl.y, ar.cz + 0.5); var dir := Vector3(fl.dir.x, 0, fl.dir.y)
	p.flying = false; p.spawn_at(c + dir * 5.0); await upto(func() -> bool: return main.barrows.room_loaded(ar)); await upto(func() -> bool: return of("knight").size() > 0, 15)
	cam = Camera3D.new(); root.add_child(cam); cam.fov = 60; main.ui.visible = false
	var k = of("knight")[0]; print("knight ", k.hp, " archers before ", of("skeleton").size(), " fingers of his arena ", k.arena)
	for i in 60: await physics_frame; sv.health = 20.0
	k.hp = k.max_hp * 0.49
	await upto(func() -> bool: sv.health = 20.0; return of("skeleton").size() > 0, 30)
	var arch := of("skeleton"); print("archers ", arch.size(), " at ", arch.map(func(m): return (m.body.pos - c).snapped(Vector3.ONE * 0.1)))
	var got := {}
	root.get_node("Events").on("player_damage", func(d): got[d.cause] = got.get(d.cause, 0) + 1)
	var draws := {}; var was := {}; var states := {}; var stuck := {}; var glow := 0.0; var pics := 0; var ready_y := []; var shots := 0; var had := 0
	for i in 60 * 40:
		await physics_frame; sv.health = 20.0; k.hp = k.max_hp * 0.49
		for m in arch:
			if not is_instance_valid(m) or not m.alive(): continue
			states[m.state_name()] = states.get(m.state_name(), 0) + 1
			if m.draw_t >= 0 and was.get(m, -1.0) < 0: draws[arch.find(m)] = draws.get(arch.find(m), 0) + 1
			was[m] = m.draw_t; var g = m.model.mat.get_shader_parameter("cold_glow"); glow = maxf(glow, 0.0 if g == null else g)
			if m.body.pos.y < c.y - 0.6 or m.body.pos.y > c.y + 1.5: stuck[arch.find(m)] = m.body.pos
			if m.draw > 0.95 and pics < 3 and i > 120 + pics * 300:
				pics += 1; var at: Vector3 = m.body.pos + Vector3(0, 1.1, 0); var eye: Vector3 = p.eye_position()
				await shot("k%d_you" % pics, eye, at)
				var way: Vector3 = (eye - at).normalized(); await shot("k%d_near" % pics, at + way.rotated(Vector3.UP, 0.7) * 2.8 + Vector3(0, .2, 0), at)
		if main.mobs.arrows.size() > had: shots += main.mobs.arrows.size() - had
		had = main.mobs.arrows.size()
	print("40 s: bow drawn ", draws, " arrows ", shots, " states ", states, " brightest eyes ", snappedf(glow, 0.01), " left the floor ", stuck, " hits on a player standing still ", got, " archers now ", of("skeleton").size(), " player ", (p.position - c).snapped(Vector3.ONE * .1))
	print("DONE"); quit()
