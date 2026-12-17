extends SceneTree
## Stage 7h measurement, not a test: where world generation time goes, before anything is changed. Headless:
##   godot --headless --path godot -s res://tests/measure_worldgen.gd -- [seed ...]
## (default seeds 4242 and 1). For each seed it prints:
##   1. one thread, 200 chunks spiralling out from spawn: ms per chunk for WorldGen.generate and for
##      Chunk.finish_generation (median, p95, max), and generate's phases (WorldGen.prof).
##   2. the same 200 chunks on the WorkerThreadPool, all at once: wall time and chunks per second, to show
##      how well generation spreads over the cores.
##   3. loading: a VoxelWorld at render distance 8 around spawn, updated every frame (as the game does)
##      until every chunk within 8 is meshed: wall time, frames, and the slowest frame.
## Paste the whole output in DUET-CHAT.txt.

const N := 200

func _initialize() -> void:
	await process_frame
	var seeds := []
	for a in OS.get_cmdline_user_args():
		seeds.append(int(a))
	if seeds.is_empty():
		seeds = [4242, 1]
	print("cores %d, worker threads %d" % [OS.get_processor_count(), ProjectSettings.get_setting("threading/worker_pool/max_threads", -1)])
	for s in seeds:
		await _run(s)
	quit()

## chunk coordinates in a square spiral around (cx, cz), nearest first
func _spiral(cx: int, cz: int, n: int) -> Array:
	var out := []
	var r := 0
	while out.size() < n:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r and out.size() < n:
					out.append(Vector2i(cx + dx, cz + dz))
		r += 1
	return out

func _stats(us: Array) -> String:
	var a := us.duplicate()
	a.sort()
	var med: float = a[a.size() / 2] / 1000.0
	var p95: float = a[mini(a.size() - 1, int(a.size() * 0.95))] / 1000.0
	var mx: float = a[a.size() - 1] / 1000.0
	return "median %.2f ms, p95 %.2f ms, max %.2f ms" % [med, p95, mx]

func _gen_one(i: int, g: WorldGen, made: Array) -> void:
	var c: Chunk = made[i]
	g.generate(c)
	c.finish_generation()

func _run(seed_v: int) -> void:
	print("\n=== seed %d ===" % seed_v)
	var gen := WorldGen.new(seed_v)
	var spawn := gen.find_spawn()
	var scx := floori(spawn.x / Blocks.CS)
	var scz := floori(spawn.z / Blocks.CS)
	print("spawn %s (chunk %d, %d)" % [spawn, scx, scz])
	var coords := _spiral(scx, scz, N)

	# 1. one thread, by phase
	gen.prof = true
	gen.prof_us = {}
	var g_us := []
	var f_us := []
	for p in coords:
		var c := Chunk.new(p.x, p.y)
		var t0 := Time.get_ticks_usec()
		gen.generate(c)
		var t1 := Time.get_ticks_usec()
		c.finish_generation()
		var t2 := Time.get_ticks_usec()
		g_us.append(t1 - t0)
		f_us.append(t2 - t1)
	gen.prof = false
	print("1. one thread, %d chunks" % N)
	print("   generate:           " + _stats(g_us))
	print("   finish_generation:  " + _stats(f_us))
	var total := 0
	for k in gen.prof_us:
		total += int(gen.prof_us[k])
	for k in gen.prof_us:
		var v := int(gen.prof_us[k])
		print("   phase %-26s %6.2f ms per chunk  (%4.1f%%)" % [k + ":", v / 1000.0 / N, 100.0 * v / maxi(1, total)])

	# 2. all at once on the worker pool
	var gen2 := WorldGen.new(seed_v)
	var made := []
	for p in coords:
		made.append(Chunk.new(p.x, p.y))
	var tw := Time.get_ticks_usec()
	var gid := WorkerThreadPool.add_group_task(_gen_one.bind(gen2, made), made.size(), -1, true, "measure gen")
	WorkerThreadPool.wait_for_group_task_completion(gid)
	var wall := (Time.get_ticks_usec() - tw) / 1000.0
	var serial := 0.0
	for k in N:
		serial += (g_us[k] + f_us[k]) / 1000.0
	print("2. worker pool: %d chunks in %.0f ms wall (%.0f chunks/s); one thread took %.0f ms, so %.1fx" % [N, wall, N / (wall / 1000.0), serial, serial / maxf(wall, 0.001)])

	# 3. loading at render distance 8
	var world := VoxelWorld.new(seed_v)
	world.render_distance = 8
	root.add_child(world)
	var focus := spawn + Vector3(0, 1.6, 0)
	var t_load := Time.get_ticks_usec()
	var frames := 0
	var worst := 0.0
	var first_ring := -1.0
	while true:
		var tf := Time.get_ticks_usec()
		world.update(focus)
		worst = maxf(worst, (Time.get_ticks_usec() - tf) / 1000.0)
		frames += 1
		var near := world.meshed_around(focus, 2)
		if first_ring < 0 and near.x == near.y:
			first_ring = (Time.get_ticks_usec() - t_load) / 1000.0
		var m := world.meshed_around(focus, 8)
		if m.x == m.y or frames > 20000:
			print("3. loading, render distance 8: %d of %d chunks meshed in %.0f ms, %d frames, slowest update() %.1f ms; the 5 x 5 around spawn after %.0f ms" % [m.x, m.y, (Time.get_ticks_usec() - t_load) / 1000.0, frames, worst, first_ring])
			break
		await process_frame
	world.shutdown()
	world.queue_free()
	await process_frame
