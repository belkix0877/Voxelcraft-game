extends SceneTree
# a dawn on which the four regions round you all change colour: how long are the frames, and how long until it's all drawn anew?
var main; var g; var base := 0
func _initialize() -> void:
	await process_frame
	g = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset(OS.get_environment("PRESET"))
	st.set_value("far_terrain", "off")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	g.play_world(g.create_world("Dawn", "4242", "survival"))
	while g.state != g.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); var p = main.player; p.spawn_at(Vector3(0.5, 80, 0.5)); p.set_physics_process(false); Engine.max_fps = 60
	for i in 900: await process_frame
	print(OS.get_environment("PRESET"), ": ", main.world.chunks.size(), " chunks, still waiting ", waiting())
	base = waiting(); await watch("an ordinary moment", 5)
	for n in [1, 4, 9]:
		for r in range(n):
			var at := Vector2i(r % 3 - 1, r / 3 - 1) if n == 9 else Vector2i(r % 2 - 1, r / 2 - 1)
			var s: float = main.care.land.get(at, [0, 0, 0])[1]; main.care.land[at] = [100.0, s, 0.0]
		main.care.dawn(1); print("  drawn anew: ", waiting()); await watch("%d regions" % n, 45)
	quit()
func waiting() -> int:
	var n := 0
	for k in main.world.chunks: n += int(main.world.chunks[k].dirty)
	return n
func watch(what: String, most: float) -> void:
	var t0 := Time.get_ticks_usec(); var last := t0; var all := []; var done := 0.0; var Pf = load("res://autoload/perf.gd"); var w := 0.0; var md := 0.0
	while (Time.get_ticks_usec() - t0) / 1e6 < most:
		await process_frame; var now := Time.get_ticks_usec(); all.append(main_ms()); last = now; w = maxf(w, float(Pf.last.get("world", 0.0))); md = maxf(md, float(Pf.last.get("meadow", 0.0)))
		if waiting() <= base and what != "an ordinary moment": done = (now - t0) / 1e6; break
	all.sort(); print("  ", what, ": work a frame, middle ", snappedf(all[all.size() / 2], 0.1), " ms, 1 in 20 over ", snappedf(all[all.size() * 95 / 100], 0.1), ", worst ", snappedf(all[-1], 0.1), "; the world's own share at worst ", snappedf(w, 0.1), "; all drawn after ", snappedf(done, 0.1), " s")
func main_ms() -> float: return Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
