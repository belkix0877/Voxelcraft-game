extends SceneTree
## Stutter check, not part of the suite: flies straight across new land and logs every frame's wall time and
## the systems that took it (Perf.last). Headless measures the main thread's logic only (no GPU uploads).
##   RD=16 SPEED=20 SECONDS=25 G --headless --path godot -s res://tests/measure_flyin.gd
var main

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var rd := int(OS.get_environment("RD")) if OS.get_environment("RD") != "" else 16
	var speed := float(OS.get_environment("SPEED")) if OS.get_environment("SPEED") != "" else 20.0
	var seconds := float(OS.get_environment("SECONDS")) if OS.get_environment("SECONDS") != "" else 25.0
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.apply_preset("ultra")
	settings.set_value("render_distance", rd)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var info = game.create_world("flyin", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await process_frame
	main.mobs.spawning = false
	main.player.flying = true
	if OS.get_environment("JOBS") != "":
		main.world.max_jobs = int(OS.get_environment("JOBS"))
	# let the start area finish loading
	var t0 := Time.get_ticks_msec()
	while main.world.pending_jobs() > 0 and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	print("start area ready after %.1f s, %d chunks" % [(Time.get_ticks_msec() - t0) / 1000.0, main.world.chunks.size()])
	var prev := Time.get_ticks_usec()
	var start := prev
	var frames: Array = []
	root.get_node("Events").on("game_saved", func(d): print("  autosave at %.1f s: %d chunks, %d ms" % [float(Time.get_ticks_usec() - start) / 1e6, d.chunks, d.ms]))
	var pos: Vector3 = main.player.global_position
	pos.y = 110.0
	while float(Time.get_ticks_usec() - start) / 1e6 < seconds:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - prev) / 1000.0
		prev = now
		pos.x += speed * minf(dt, 100.0) / 1000.0
		main.player.global_position = pos
		frames.append([dt, Perf.last.duplicate(), main.world.pending_jobs(), float(now - start) / 1e6])
	var dts: Array = frames.map(func(f): return f[0])
	dts.sort()
	var n := dts.size()
	var over := func(ms: float) -> int: return frames.filter(func(f): return f[0] > ms).size()
	print("RD %d speed %.0f: %d frames, median %.1f ms, p95 %.1f, p99 %.1f, max %.1f; >33 ms: %d, >50 ms: %d, >100 ms: %d"
		% [rd, speed, n, dts[n / 2], dts[int(n * 0.95)], dts[int(n * 0.99)], dts[n - 1], over.call(33.0), over.call(50.0), over.call(100.0)])
	# where the slow frames go: totals per system over frames slower than 33 ms
	var tot := {}
	var slow := frames.filter(func(f): return f[0] > 33.0)
	for f in slow:
		for k in f[1]:
			tot[k] = float(tot.get(k, 0.0)) + float(f[1][k])
	var ks := tot.keys()
	ks.sort_custom(func(a, b): return tot[a] > tot[b])
	var loose := 0
	for i in range(1, frames.size() - 1):
		if frames[i][0] > 16.7:
			var sum := 0.0
			for j in [i, i + 1]:
				for k in frames[j][1]:
					if not String(k).begins_with("world "):
						sum += float(frames[j][1][k])
			if sum < 3.0:
				loose += 1
	print("frames over 16.7 ms with under 3 ms in any system: %d; max_jobs %d; chunks %d" % [loose, main.world.max_jobs, main.world.chunks.size()])
	var cross: Array = frames.filter(func(f): return f[1].has("world cross") and float(f[1]["world cross"]) > 0.0).map(func(f): return float(f[1]["world cross"]))
	cross.sort()
	if not cross.is_empty():
		print("crossing frames: %d, world cross median %.2f ms, max %.2f ms" % [cross.size(), cross[cross.size() / 2], cross[cross.size() - 1]])
	var farc: Array = frames.filter(func(f): return f[1].has("far")).map(func(f): return float(f[1]["far"]))
	farc.sort()
	print("far on crossing-ish frames: p99 %.2f ms, max %.2f ms" % [farc[int(farc.size() * 0.99)], farc[farc.size() - 1]])
	for k in ["far mask", "far plan", "world apply"]:
		var v: Array = frames.filter(func(f): return f[1].has(k)).map(func(f): return float(f[1][k]))
		v.sort()
		if not v.is_empty():
			print("%s: p99 %.2f ms, max %.2f ms" % [k, v[int(v.size() * 0.99)], v[v.size() - 1]])
	print("in slow frames (sum ms): ", ", ".join(ks.slice(0, 10).map(func(k): return "%s %.0f" % [k, tot[k]])))
	frames.sort_custom(func(a, b): return a[0] > b[0])
	for f in frames.slice(0, 8):
		var b: Dictionary = f[1]
		var bk := b.keys()
		bk.sort_custom(func(a, c): return b[a] > b[c])
		print("  %.1f ms at %.1f s (%d jobs): %s" % [f[0], f[3], f[2], ", ".join(bk.slice(0, 6).map(func(k): return "%s %.1f" % [k, b[k]]))])
	quit()
