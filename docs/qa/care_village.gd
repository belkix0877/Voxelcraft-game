extends SceneTree
const Care = preload("res://world/care.gd")
# a village on worn-out land, with you standing in it: who goes, how it looks (do they vanish before your eyes?), and who comes home
var main; var p; var frame := {}
func _initialize() -> void:
	await process_frame
	var g = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 6); Engine.physics_ticks_per_second = 30
	root.get_node("Events").on("toast", func(d): print("    says: ", d.get("text")))
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	g.play_world(g.create_world("Exodus", "4242", "survival"))
	while g.state != g.State.PLAYING: await process_frame
	p = main.player; var v := Vector2(364, 331); p.spawn_at(Vector3(v.x, 100, v.y)); var t := Time.get_ticks_msec()
	while main.world.meshed_around(p.position, 3).x < 49 and Time.get_ticks_msec() - t < 60000: await process_frame
	var y := 100
	while not main.world.is_solid(int(v.x), y - 1, int(v.y)): y -= 1
	p.spawn_at(Vector3(v.x + 0.5, y + 0.05, v.y + 0.5)); main.mobs.spawner.set("t", 0.0); await run(60)
	print("the village has ", folk().size(), " people")
	for q in range(-1, 2): for r in range(-1, 2): main.care.land[Care.region(v.x, v.y) + Vector2i(q, r)] = [-90.0, -66.0, 0.0]
	for d in 22:
		main.day += 1; main.time_of_day = 0.24; await run(75); print("day ", main.day, ": mood ", snappedf(main.care.mood(Care.region(v.x, v.y)), 1), ", people ", folk().size(), " ", folk().map(func(m): return m.prof))
	print("-- mended"); for r in main.care.land: main.care.land[r][0] = 60.0
	for id in main.care.gone:
		var xz := String(id).split(":")
		for w in main.world.gen.structures.villages_near(float(xz[0]) - 1, float(xz[1]) - 1, float(xz[0]) + 1, float(xz[1]) + 1, true):
			for res in main.world.gen.structures.residents(w):
				if main.care.left(id, int(res.vi)): print("    away: the ", res.prof, ", whose door is ", snappedf(Vector2(res.x - p.position.x, res.z - p.position.z).length(), 0.1), " blocks from you")
	for d in 16:
		main.day += 1; main.time_of_day = 0.24; await run(40)
		if d % 3 == 0 or main.care._back.size() > 0: print("day ", main.day, ": mood ", snappedf(main.care.mood(Care.region(v.x, v.y)), 1), ", people ", folk().size(), ", on their way ", main.care._back.size())
	quit()
func folk() -> Array: return main.mobs.mobs.filter(func(m): return m.type == "villager")
func run(s: float) -> void:
	for i in int(s * 30):
		main.survival.health = 20.0; if main.time_of_day > 0.6: main.time_of_day = 0.4
		await physics_frame
		var now := {}
		for m in folk(): now[m.vi] = [m.body.pos, m.prof, m]
		for k in frame: if not now.has(k): tell("GONE", frame[k])
		for k in now: if not frame.has(k) and not frame.is_empty(): tell("NEW", now[k])
		frame = now
func tell(what: String, f: Array) -> void:
	var to: Vector3 = f[0] + Vector3(0, 1.2, 0); var eye: Vector3 = p.eye_position(); var d := to - eye; var hit: Dictionary = main.world.raycast(eye, d.normalized(), d.length()) if main.world.has_method("raycast") else {}
	print("    ", what, " the ", f[1], " ", snappedf(d.length(), 0.1), " blocks from you, ", "nothing in between" if hit.is_empty() else "behind something", ", ", roundi(rad_to_deg(d.normalized().angle_to(p.look_dir()))), " degrees from where you look", "" if not hit.is_empty() or d.normalized().dot(p.look_dir()) < 0.35 or d.length() > 72.0 else "   <-- SEEN")
