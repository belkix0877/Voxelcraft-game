extends SceneTree
## Mike's stutter repro (not part of the suite). Run headless so frame time = CPU cost (no drawing):
##   RD=24 FLY_S=30 godot --headless --path godot -s res://tests/measure_fly_stutter.gd
## RD = render distance (default 16), FLY_S = seconds of flight (default 30), PRESET (default high).
## Note: Perf flushes at the start of main._process, so a frame's bucket values appear on the NEXT row
## (the report prints them as "next row").
## Per frame: Godot's process time ("logic" on F3) and every Perf bucket's exact single-frame value (recovered from
## the smoothed average: f = (ms_new - 0.9 ms_old) / 0.1). Prints the distribution and the worst frames.
var main
var rows := []

func _perf() -> Dictionary:
	return (load("res://autoload/perf.gd") as GDScript).get("ms").duplicate()

func _initialize() -> void:
	await process_frame
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.apply_preset(OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "high")
	settings.values["render_distance"] = int(OS.get_environment("RD")) if OS.get_environment("RD") != "" else 16
	settings.values["vsync"] = false
	settings.values["fps_cap"] = 0
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	Engine.max_fps = 0
	var info = game.create_world("fly", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await process_frame
	main.mobs.spawning = false
	var p = main.player
	var w = main.world
	p.flying = true
	var y: float = w.gen.surface_height(0, 0) + 30.0
	p.spawn_at(Vector3(0.5, y, 0.5))
	var quiet := 0
	var t0 := Time.get_ticks_msec()
	while quiet < 30 and Time.get_ticks_msec() - t0 < 240000:
		await process_frame
		quiet = 0 if w.pending_jobs() > 0 else quiet + 1
	print("FLY settled in %.1f s, %d chunks, rd %d, renderer %s" % [(Time.get_ticks_msec() - t0) / 1000.0, w.chunks.size(), w.render_distance, RenderingServer.get_video_adapter_name()])
	var prev := _perf()
	var last := Time.get_ticks_usec()
	var last_cx := floori(p.position.x / 16.0)
	var since_cross := 999
	var fly_s := float(OS.get_environment("FLY_S")) if OS.get_environment("FLY_S") != "" else 30.0
	var tf := Time.get_ticks_msec()
	var phase := "fly"
	var hover_frames := 0
	while true:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1e6
		last = now
		if phase == "fly":
			p.position.x += 20.0 * minf(dt, 0.25)
			p.position.y = y
			if Time.get_ticks_msec() - tf > fly_s * 1000.0:
				phase = "hover"
		else:
			hover_frames += 1
			if hover_frames > 400:
				break
		var cx := floori(p.position.x / 16.0)
		since_cross = 0 if cx != last_cx else since_cross + 1
		last_cx = cx
		var cur := _perf()
		var f := {}
		for k in cur:
			var old: float = float(prev.get(k, cur[k]))
			var v := (float(cur[k]) - 0.9 * old) / 0.1
			if v > 0.05: f[k] = v
		prev = cur
		rows.append({"wall": dt * 1000.0, "logic": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			"phys": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, "cross": since_cross,
			"jobs": w.pending_jobs(), "phase": phase, "f": f})
	_report()
	game.quit_to_menu()
	await process_frame
	game.delete_world(info.id)
	quit()

func _pct(a: Array, q: float) -> float:
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(q * (s.size() - 1)), 0, s.size() - 1)]

func _report() -> void:
	for ph in ["fly", "hover"]:
		var L := []
		var W := []
		var cross_l := []
		for r in rows:
			if r.phase != ph: continue
			L.append(r.wall)
			W.append(r.wall)
			if r.cross <= 1: cross_l.append(r.wall)
		var over := func(a: Array, t: float) -> int: return a.filter(func(x): return x > t).size()
		print("FLY %-5s frames %d | frame p50 %.1f p90 %.1f p99 %.1f max %.1f ms | >16.7 %d, >33 %d, >50 %d | wall p50 %.1f max %.1f | crossing frames %d, their frame mean %.1f" % [
			ph, L.size(), _pct(L, 0.5), _pct(L, 0.9), _pct(L, 0.99), _pct(L, 1.0), over.call(L, 16.7), over.call(L, 33.3), over.call(L, 50.0),
			_pct(W, 0.5), _pct(W, 1.0), cross_l.size(), 0.0 if cross_l.is_empty() else cross_l.reduce(func(a, b): return a + b) / cross_l.size()])
	var idx := range(rows.size())
	idx.sort_custom(func(a, b): return rows[a].wall > rows[b].wall)
	print("FLY worst frames (frame ms, frames since a chunk crossing, jobs, then the buckets that frame):")
	for i in idx.slice(0, 12):
		var r: Dictionary = rows[i]
		var ks: Array = r.f.keys()
		ks.sort_custom(func(a, b): return r.f[a] > r.f[b])
		var parts := []
		for k in ks.slice(0, 6):
			parts.append("%s %.1f" % [k, r.f[k]])
		var nx: Dictionary = rows[mini(i + 1, rows.size() - 1)].f
		var nks: Array = nx.keys()
		nks.sort_custom(func(a, b): return nx[a] > nx[b])
		var np := []
		for k in nks.slice(0, 9):
			np.append("%s %.1f" % [k, nx[k]])
		parts.append(" || next row: " + ", ".join(np))
		print("  #%d %s frame %.1f | cross+%d jobs %d | buckets sum %.1f: %s" % [i, r.phase, r.wall, r.cross, r.jobs, r.f.values().reduce(func(a, b): return a + b, 0.0), ", ".join(parts)])
	# total time per bucket over the fly phase
	var tot := {}
	var n := 0
	for r in rows:
		if r.phase != "fly": continue
		n += 1
		for k in r.f: tot[k] = float(tot.get(k, 0.0)) + r.f[k]
	var ks2 := tot.keys()
	ks2.sort_custom(func(a, b): return tot[a] > tot[b])
	var parts2 := []
	for k in ks2.slice(0, 10): parts2.append("%s %.2f" % [k, tot[k] / n])
	print("FLY mean ms per fly frame by bucket: ", ", ".join(parts2))
