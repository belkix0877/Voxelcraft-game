extends SceneTree
## Stage 7h measurement, not a test: where world generation time goes, before anything is changed. Headless:
##   godot --headless --path godot -s res://tests/measure_worldgen.gd -- [seed ...]
## (default seeds 4242 and 1). For each seed it prints:
##   1. one thread, 200 chunks spiralling out from spawn: ms per chunk for WorldGen.generate and for
##      Chunk.finish_generation (median, p95, max), and generate's phases (WorldGen.prof).
##   2. the same 200 chunks on the WorkerThreadPool, to show how well generation spreads over the cores (each
##      case run REPS times; median and range, against one-thread times measured the same way), five ways: (a) one shared WorldGen, as the game does; (b) one WorldGen per worker; (c) finish_generation
##      alone, on chunks generated already; (d) generate alone with the shared WorldGen; (e) generate alone,
##      one WorldGen per worker. Then, for the first seed only, baselines on the same pool: (f) arithmetic
##      only (the most this machine gives GDScript), (g) a small packed array allocated per step, (h) a
##      shared static table (Blocks.opaque) read per step, (i) the same table copied into a local once.
##   3. loading: a VoxelWorld at render distance 8 around spawn, updated every frame (as the game does)
##      until every chunk the game keeps in view (radius 8) is on screen: wall time, frames, and the
##      slowest frame.
## Paste the whole output in DUET-CHAT.txt.

const N := 200
var _first_seed := 0

func _initialize() -> void:
	await process_frame
	var seeds := []
	for a in OS.get_cmdline_user_args():
		seeds.append(int(a))
	if seeds.is_empty():
		seeds = [4242, 1]
	_first_seed = int(seeds[0])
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

## worker k of n generates chunks k, k + n, k + 2n ... with its own generator
func _gen_own(k: int, gens: Array, made: Array) -> void:
	var g: WorldGen = gens[k]
	var i := k
	while i < made.size():
		var c: Chunk = made[i]
		g.generate(c)
		c.finish_generation()
		i += gens.size()

## worker k of n generates (without finishing) chunks k, k + n ... with its own generator
func _gen_own_only(k: int, gens: Array, made: Array) -> void:
	var g: WorldGen = gens[k]
	var i := k
	while i < made.size():
		g.generate(made[i])
		i += gens.size()

## baselines for how well plain GDScript spreads over this machine's cores
func _math_one(k: int, res: Array) -> void:          # arithmetic only, no allocation, nothing shared
	var acc := 0.0
	for i in 200000:
		acc += sin(float(i + k) * 0.001) * 0.5
	res[k] = acc

func _alloc_one(k: int, res: Array) -> void:         # a small packed array per step (like WorldGen._column)
	var acc := 0.0
	for i in 40000:
		var a := PackedFloat32Array()
		a.resize(12)
		a[0] = float(i + k)
		acc += a[0]
	res[k] = acc

func _static_one(k: int, res: Array) -> void:        # a shared static table per step (like Blocks.opaque[id])
	var n := 0
	for i in 200000:
		n += Blocks.opaque[(i + k) & 31]
	res[k] = n

func _local_one(k: int, res: Array) -> void:         # the same table copied once into a local
	var op := Blocks.opaque
	var n := 0
	for i in 200000:
		n += op[(i + k) & 31]
	res[k] = n

## runs task(k, res) for k in 0..n-1 on this thread, then on the pool; prints the speed-up
func _scale(label: String, task: Callable, n: int) -> void:
	var res := []
	res.resize(n)
	var t := Time.get_ticks_usec()
	for k in n:
		task.call(k, res)
	var serial := (Time.get_ticks_usec() - t) / 1000.0
	var wall := _pool(task.bind(res), n)
	print("   %-38s one thread %5.0f ms, pool %5.0f ms, %.1fx" % [label, serial, wall, serial / wall])

func _finish_one(i: int, made: Array) -> void:
	(made[i] as Chunk).finish_generation()

func _generate_one(i: int, g: WorldGen, made: Array) -> void:
	g.generate(made[i])

func _fresh(coords: Array) -> Array:
	var out := []
	for p in coords:
		out.append(Chunk.new(p.x, p.y))
	return out

const REPS := 5

## runs f() REPS times; the wall times in ms
func _reps(f: Callable) -> Array:
	var out := []
	for r in REPS:
		out.append(f.call())
	return out

func _median(a: Array) -> float:
	var b := a.duplicate()
	b.sort()
	return float(b[b.size() >> 1])

func _range(a: Array) -> String:
	return "%.0f ms (%.0f to %.0f)" % [_median(a), a.min(), a.max()]

func _line(label: String, serial: float, walls: Array) -> void:
	var m := _median(walls)
	print("   %-30s %s, %.1fx (range %.1fx to %.1fx)" % [label, _range(walls), serial / m, serial / float(walls.max()), serial / float(walls.min())])

## one thread, generate only (no profiling), fresh chunks; ms
func _serial_g(seed_v: int, coords: Array) -> float:
	var g := WorldGen.new(seed_v)
	var made := _fresh(coords)
	var t := Time.get_ticks_usec()
	for c in made:
		g.generate(c)
	return (Time.get_ticks_usec() - t) / 1000.0

## one thread, finish_generation on generated chunks; ms
func _serial_f(made: Array) -> float:
	var t := Time.get_ticks_usec()
	for c in made:
		(c as Chunk).finish_generation()
	return (Time.get_ticks_usec() - t) / 1000.0

## the pool cases: each makes its own generators and fresh chunks before the clock starts
func _case_a(seed_v: int, coords: Array) -> float:
	return _pool(_gen_one.bind(WorldGen.new(seed_v), _fresh(coords)), N)

func _own_gens(seed_v: int, n: int) -> Array:
	var gens := []
	for k in n:
		gens.append(WorldGen.new(seed_v))
	return gens

func _case_b(seed_v: int, coords: Array, cores: int) -> float:
	return _pool(_gen_own.bind(_own_gens(seed_v, cores), _fresh(coords)), cores)

func _case_c(made: Array) -> float:
	return _pool(_finish_one.bind(made), N)

func _case_d(seed_v: int, coords: Array) -> float:
	return _pool(_generate_one.bind(WorldGen.new(seed_v), _fresh(coords)), N)

func _case_e(seed_v: int, coords: Array, cores: int) -> float:
	return _pool(_gen_own_only.bind(_own_gens(seed_v, cores), _fresh(coords)), cores)

## runs task(i) for i in 0..n-1 on the worker pool; wall ms
func _pool(task: Callable, n: int) -> float:
	var t := Time.get_ticks_usec()
	var gid := WorkerThreadPool.add_group_task(task, n, -1, true, "measure gen")
	WorkerThreadPool.wait_for_group_task_completion(gid)
	return maxf((Time.get_ticks_usec() - t) / 1000.0, 0.001)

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

	# 2. on the worker pool, each case REPS times (median and range: a shared box is noisy)
	var cores := OS.get_processor_count()
	var one_g := _reps(_serial_g.bind(seed_v, coords))
	var made_once := _fresh(coords)
	_pool(_generate_one.bind(WorldGen.new(seed_v), made_once), N)
	var one_f := _reps(_serial_f.bind(made_once))
	var sg := _median(one_g)
	var sf := _median(one_f)
	print("2. worker pool, %d runs each (one thread: generate %s, finish %s)" % [REPS, _range(one_g), _range(one_f)])
	_line("(a) shared WorldGen:", sg + sf, _reps(_case_a.bind(seed_v, coords)))
	_line("(b) one WorldGen per worker:", sg + sf, _reps(_case_b.bind(seed_v, coords, cores)))
	_line("(c) finish_generation only:", sf, _reps(_case_c.bind(made_once)))
	_line("(d) generate only, shared:", sg, _reps(_case_d.bind(seed_v, coords)))
	_line("(e) generate only, own:", sg, _reps(_case_e.bind(seed_v, coords, cores)))
	# baselines: the most this machine gives plain GDScript, and what allocation and shared tables cost
	if seed_v == _first_seed:
		var tasks := cores * 4
		_scale("(f) baseline, arithmetic only:", _math_one, tasks)
		_scale("(g) a packed array per step:", _alloc_one, tasks)
		_scale("(h) shared Blocks.opaque per step:", _static_one, tasks)
		_scale("(i) Blocks.opaque in a local:", _local_one, tasks)

	# 3. loading at render distance 8 (world.gd names autoloads, so it is loaded once they exist)
	var world = load("res://world/world.gd").new(seed_v)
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
		var near: Vector2i = world.meshed_around(focus, 2)
		if first_ring < 0 and near.x == near.y:
			first_ring = (Time.get_ticks_usec() - t_load) / 1000.0
		var m := _shown_in_view(world, spawn, 8)
		if m.x == m.y or frames > 20000:
			print("3. loading, render distance 8: %d of %d chunks in view shown in %.0f ms, %d frames, slowest update() %.1f ms; the 5 x 5 around spawn after %.0f ms" % [m.x, m.y, (Time.get_ticks_usec() - t_load) / 1000.0, frames, worst, first_ring])
			break
		await process_frame
	world.shutdown()
	world.queue_free()
	await process_frame


## chunks the game keeps in view (dx*dx + dz*dz <= r*r + 1, as world.in_view) that are on screen:
## meshed, or drawn as part of a far region. x = shown, y = all in view.
func _shown_in_view(world: Node, p: Vector3, r: int) -> Vector2i:
	var pcx := floori(p.x / 16.0)
	var pcz := floori(p.z / 16.0)
	var chunks: Dictionary = world.get("chunks")
	var regions = world.get("_region_of")
	var done := 0
	var total := 0
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dz * dz > r * r + 1:
				continue
			total += 1
			var k := Vector2i(pcx + dx, pcz + dz)
			var c: Chunk = chunks.get(k)
			if c != null and (c.shown_seq > 0 or (regions is Dictionary and regions.has(k))):
				done += 1
	return Vector2i(done, total)
