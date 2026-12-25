extends SceneTree
## what a frame costs in the same village at dusk in full rain, Medium. MODE = setup (live in it first) | plain | aged; TAG for the print
var main; var game; var p; var ev; var T; var houses := []; var V; var id := ""; var tag := OS.get_environment("TAG"); var mode := OS.get_environment("MODE")
func ok(f: Callable, s := 60.0) -> void:
	var t := Time.get_ticks_msec()
	while not f.call() and Time.get_ticks_msec() - t < s * 1000: await process_frame
func put(q: Vector3i, b: int, m := 0) -> void: main.world.set_block(q.x, q.y, q.z, b, m)
func solid(x, y, z) -> bool: return main.world.is_solid(x, y, z)
func ground(x: int, z: int) -> int:
	var y := 110
	while y > 1 and not solid(x, y, z): y -= 1
	return y
func build(near: Vector3, thing: int) -> Vector3i:        # 7 x 7, on a floor of its own one step up, clear of all that stands there
	for r in range(10, 48, 2):
		for a in 24:
			var c := Vector2i(int(near.x + cos(a * TAU / 24) * r), int(near.z + sin(a * TAU / 24) * r)); var lo := 999; var hi := -1; var bad := false
			for z in range(-4, 8):
				for x in range(-1, 8):
					var g := ground(c.x + x, c.y + z); lo = mini(lo, g); hi = maxi(hi, g); bad = bad or not main.world.get_block(c.x + x, g, c.y + z) in [1, 2, 64, 15]
			if bad or hi - lo > 1 or houses.any(func(h): return Vector2(h.x - c.x, h.z - c.y).length() < 14): continue
			var o := Vector3i(c.x, hi, c.y)
			for y in range(0, 6): for z in 7: for x in 7:
				put(o + Vector3i(x, y, z), 9 if y in [0, 5] or x in [0, 6] or z in [0, 6] else 0)
			for z in 7: for x in 7: if lo < hi: put(o + Vector3i(x, -1, z), 9)
			put(o + Vector3i(3, 1, 0), 63); put(o + Vector3i(3, 2, 0), 63, T.home and load("res://world/structures.gd").DOOR_TOP); put(o + Vector3i(1, 1, 1), 38); if thing: put(o + Vector3i(5, 1, 1), thing)
			var bed := o + Vector3i(1, 1, 5); put(bed, 41); ev.emit_event("block_placed", {"id": 41, "pos": bed}); houses.append(o); return bed
	return Vector3i.ZERO

func has(o, n: String) -> bool: return o != null and n in o
func wait(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second): main.survival.health = 20.0; main.survival.hunger = 20.0; await physics_frame
func go() -> void:
	V = main.world.gen.structures.nearest_village(364, 331); id = String(V.id); p.spawn_at(Vector3(V.x, 100, V.z)); await ok(func() -> bool: p.position.y = 100.0; p.vel = Vector3.ZERO; var m: Vector2i = main.world.meshed_around(p.position, 6); return m.x >= m.y and m.y > 100, 90)
	p.spawn_at(Vector3(V.x + 3.5, ground(int(V.x) + 3, int(V.z)) + 1, V.z + 0.5)); main.mobs.spawner.set("t", 0.0)
func hold() -> void:
	main.time_of_day = 0.74; var w = main.weather; w.set("_thunder_t", 99.0); main.survival.health = 20.0; main.survival.hunger = 20.0
	if has(w, "storm"): w.storm.enter(2) if w.storm.stage != 2 and false else null; w.storm.rain = 1.0; w.storm.target = 1.0; w.storm.gloom = 1.0; w.storm.stage = 3; w.storm.timer = 500.0
	else: w.rain = 1.0; w.target = 1.0; w.timer = 500.0
func pct(a: Array, q: float) -> float: return a[mini(a.size() - 1, int(a.size() * q))]
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); ev = root.get_node("Events"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("medium"); T = load("res://world/towns.gd") if ResourceLoader.exists("res://world/towns.gd") else null
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; var headless := DisplayServer.get_name() == "headless"; RenderingServer.render_loop_enabled = false
	if mode == "aged": game.play_world(game.list_worlds()[0])
	else: game.play_world(game.create_world("W", "4242", "survival", {"difficulty": "normal"}))
	await ok(func() -> bool: return game.state == game.State.PLAYING, 120); p = main.player; await go()
	if mode == "setup": await setup(); return
	await wait(20.0); main.mobs.spawning = false
	for m in main.mobs.mobs.duplicate(): if m.type != "villager": main.mobs.remove(m)
	for i in 240: hold(); await process_frame
	var n := {"villagers": main.mobs.mobs.size(), "chunks": main.world.chunks.size(), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "MB": int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)}
	if has(main, "trails") and main.trails != null: n["trails"] = main.trails.to_list().size(); n["corners"] = main.overgrowth.corners.size(); n["burnt"] = main.scars.spots.size()
	print(tag, " HAS ", n)
	if not headless:
		RenderingServer.render_loop_enabled = true; var sum := [0.0, 0.0, 0.0]; var took := 0.0
		for d in 4:
			for i in 4: hold(); p.yaw = d * PI / 2; p.pitch = -0.05; await process_frame
			var g := [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)]; print(tag, " VIEW ", d, " draws ", g[0], " triangles ", g[1], " objects ", g[2])
			for k in 3: sum[k] += g[k] / 4.0
			var tt := Time.get_ticks_usec()
			for i in 10: hold(); await process_frame
			took += (Time.get_ticks_usec() - tt) / 40000.0
		print(tag, " DRAW ", sum, " a frame drawn by the processor ", int(took), " ms", " video MB ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)); quit(); return
	var a := []; var last := Time.get_ticks_usec()
	for i in 1500:
		hold(); await process_frame; var t := Time.get_ticks_usec(); a.append((t - last) / 1000.0); last = t
	var sum := 0.0; for x in a: sum += x
	var over := a.filter(func(x): return x > 8.0).size(); a.sort(); print(tag, " FRAME mean %.2f  median %.2f  95%% %.2f  99%% %.2f  worst %.2f ms  over 8 ms: %d of %d" % [sum / a.size(), pct(a, .5), pct(a, .95), pct(a, .99), a[-1], over, a.size()])
	var day: float = main.day + main.time_of_day; var parts := {"weather": func(): main.weather.update(1.0 / 60, true)}
	if has(main, "trails"):
		parts["trails"] = func(): main.trails.update(1.0 / 60, p, main.mobs.mobs, day)
		parts["burnt ground"] = func(): main.scars.update(1.0 / 60, day)
		parts["ivy"] = func(): main.overgrowth.update(1.0 / 60, day)
		parts["land"] = func(): main.care.update(1.0 / 60, day)
		parts["villages"] = func(): main.towns.update(1.0 / 60, day)
	for k in parts:
		var c := []; var s := 0.0
		for i in 900: var t := Time.get_ticks_usec(); parts[k].call(); c.append((Time.get_ticks_usec() - t) / 1000.0)
		for x in c: s += x
		c.sort(); print(tag, " PART %-14s mean %.3f  99%% %.3f  worst %.3f ms" % [k, s / c.size(), pct(c, .99), c[-1]])
	quit()
func setup() -> void:
	Engine.physics_ticks_per_second = 30; await wait(20)
	for thing in [19, 44, 18, 50]: print("home ", build(p.position, thing))
	ev.emit_event("villager_trade", {"count": 1, "village": id}); game.world_info["bosses"] = {"knight": true}
	for k in [0, 1, -1]: for q in [0, 1, -1]: main.care.land[main.care.region(V.x, V.z) + Vector2i(k, q)] = [95.0, 60.0, 0.0]
	var c := Vector3i(int(V.x) + 40, 0, int(V.z) + 10)
	for y in 8: for z in 12: for x in 12:                       # a cobblestone tower to grow ivy on
		if x in [0, 11] or z in [0, 11]: var q := Vector3i(c.x + x, ground(c.x + 5, c.z + 5) + 1 + y, c.z + z) if y == 0 else Vector3i(c.x + x, 66 + y, c.z + z); put(q, 4); ev.emit_event("block_placed", {"id": 4, "pos": q})
	var K = load("res://ui/playtest_capture.gd")
	for d in 5: K.day_goes_by(main); main.time_of_day = 0.3; await wait(110)                 # the villagers wear their paths
	for d in 35: K.day_goes_by(main); await wait(1.5)
	for d in 3: main.time_of_day = 0.3; await wait(110)
	var L = load("res://world/lightning.gd"); var hit := 0
	for a in 60:
		var t: Vector3i = L.top(main.world, int(V.x + cos(a * 0.7) * (20 + a)), int(V.z + sin(a * 0.7) * (20 + a)))
		if hit < 6 and t.y > 0 and main.weather.fire.burns(main.world.get_block(t.x, t.y, t.z)) == "leaf": main.weather.lightning.strike(t); hit += 1
	await wait(30); print("LIVED IN: rank ", main.towns.rank(id), " people ", main.towns.people(id), " trails ", main.trails.to_list().size(), " corners ", main.overgrowth.corners.size(), " burnt ", main.scars.spots.size(), " trees hit ", hit)
	game.quit_to_menu(); for i in 200: await process_frame
	quit()
