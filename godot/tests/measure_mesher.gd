extends SceneTree
## Chunk meshing measurement, not a test. Headless:
##   godot --headless --path godot -s res://tests/measure_mesher.gd -- [seed ...]   (default 4242 and 1)
## For each seed: a 12 x 12 patch of generated chunks around spawn, and the inner 10 x 10 (100 chunks)
## meshed with ChunkMesher.build(), as the world does it.
##   1. one thread: ms per chunk (median, p95, max) and the phases (light, padding, faces, greedy,
##      output arrays) from ChunkMesher.prof.
##   2. the 100 chunks on the WorkerThreadPool, one task per chunk, REPS runs, against one-thread runs
##      measured the same way: median, range and speed-up.
## Paste the whole output in DUET-CHAT.txt.

const REPS := 5

func _initialize() -> void:
	await process_frame
	var seeds := []
	for a in OS.get_cmdline_user_args():
		seeds.append(int(a))
	if seeds.is_empty():
		seeds = [4242, 1]
	print("cores %d" % OS.get_processor_count())
	for s in seeds:
		_run(s)
	quit()

func _stats(us: Array) -> String:
	var a := us.duplicate()
	a.sort()
	return "median %.2f ms, p95 %.2f ms, max %.2f ms" % [a[a.size() >> 1] / 1000.0, a[int(a.size() * 0.95)] / 1000.0, a[a.size() - 1] / 1000.0]

func _median(a: Array) -> float:
	var b := a.duplicate()
	b.sort()
	return float(b[b.size() >> 1])

func _range(a: Array) -> String:
	return "%.0f ms (%.0f to %.0f)" % [_median(a), a.min(), a.max()]

func _mesh_one(i: int, nines: Array) -> void:
	ChunkMesher.new(nines[i]).build()

func _serial(nines: Array) -> float:
	var t := Time.get_ticks_usec()
	for i in nines.size():
		_mesh_one(i, nines)
	return (Time.get_ticks_usec() - t) / 1000.0

func _pooled(nines: Array) -> float:
	var t := Time.get_ticks_usec()
	var gid := WorkerThreadPool.add_group_task(_mesh_one.bind(nines), nines.size(), -1, true, "measure mesh")
	WorkerThreadPool.wait_for_group_task_completion(gid)
	return maxf((Time.get_ticks_usec() - t) / 1000.0, 0.001)

func _run(seed_v: int) -> void:
	print("\n=== seed %d ===" % seed_v)
	var gen := WorldGen.new(seed_v)
	var spawn := gen.find_spawn()
	var scx := floori(spawn.x / Blocks.CS)
	var scz := floori(spawn.z / Blocks.CS)
	var made := {}
	for dz in range(-6, 6):
		for dx in range(-6, 6):
			var c := Chunk.new(scx + dx, scz + dz)
			gen.generate(c)
			c.finish_generation()
			made[Vector2i(dx, dz)] = c
	var nines := []
	for dz in range(-5, 5):
		for dx in range(-5, 5):
			var nine := []
			for oz in range(-1, 2):
				for ox in range(-1, 2):
					nine.append(made[Vector2i(dx + ox, dz + oz)])
			nines.append(nine)

	# 1. one thread, by phase
	var us := []
	var phases := {}
	for nine in nines:
		var m := ChunkMesher.new(nine)
		m.prof = true
		var t0 := Time.get_ticks_usec()
		m.build()
		us.append(Time.get_ticks_usec() - t0)
		for k in m.prof_us:
			phases[k] = int(phases.get(k, 0)) + int(m.prof_us[k])
	print("1. one thread, %d chunks: %s" % [nines.size(), _stats(us)])
	var total := 0
	for k in phases:
		total += int(phases[k])
	for k in phases:
		var v := int(phases[k])
		print("   phase %-15s %6.2f ms per chunk  (%4.1f%%)" % [k + ":", v / 1000.0 / nines.size(), 100.0 * v / maxi(1, total)])

	# 2. the pool
	var one := []
	var pool := []
	for r in REPS:
		one.append(_serial(nines))
		pool.append(_pooled(nines))
	var s := _median(one)
	var p := _median(pool)
	print("2. %d runs each: one thread %s, pool %s, %.1fx (range %.1fx to %.1fx)" % [REPS, _range(one), _range(pool), s / p, s / float(pool.max()), s / float(pool.min())])
