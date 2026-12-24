extends SceneTree
# Three days as a player lives them, everything on at once: a hut, a pen, a night out, a storm, a village, the Emberdeep,
# saving and opening again twice. SEED, VILLAGE=x,z, OUT=folder. Says what's slow, what grows, what a save loses.
var game; var st; var ev; var main; var p; var sv; var D; var OUT := OS.get_environment("OUT"); var HUT := Vector3i.ZERO
var phase := "start"; var slow := []; var last_us := 0; var marks := []; var frames := 0; var total_us := 0; var saves := []; var said := {}

func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); ev = root.get_node("Events"); D = root.get_node("Data"); st.hold_saves = true
	st.apply_preset("medium"); st.set_value("render_distance", 6); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	ev.on("game_saved", func(d): saves.append(d.ms); marks.append("saved %d ms" % d.ms))
	ev.on("lightning_struck", func(_d): marks.append("lightning"))
	ev.on("toast", func(d): said[d.get("text", "")] = int(said.get(d.get("text", ""), 0)) + 1)
	ev.on("player_died", func(_d): marks.append("DIED"); print("  the player died in: ", phase))
	physics_frame.connect(_tick)
	await start(OS.get_environment("SEED")); await run(); print("DONE"); quit()
func _tick() -> void:
	var now := Time.get_ticks_usec(); var ms := (now - last_us) / 1000.0
	if last_us > 0 and game.state != game.State.LOADING and phase != "": frames += 1; total_us += now - last_us; if ms > 45.0: slow.append([ms, phase, " ".join(marks)])
	marks.clear(); last_us = now
	if main.survival != null and is_instance_valid(main.survival) and main.survival.hunger < 6.0: main.survival.hunger = 18.0
func begin(n: String) -> void:
	phase = n; count(n)
func count(n: String) -> void:
	var by := {}
	for m in main.mobs.mobs: by[m.type] = int(by.get(m.type, 0)) + 1
	print("%-16s day %.2f health %d | paths %d burnt %d walls %d leaves %d | nodes %d objects %d orphans %d mem %d MB | drops %d | %s" % [n, today(), main.survival.health, main.trails.spots.size(), main.scars.spots.size(), main.overgrowth.corners.size(), main.weather.fire.burnt.size(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), OS.get_static_memory_usage() / 1048576, main.drops.save_data().size(), by])
func wait(s: float) -> void:
	for i in int(s * 60): await physics_frame
func hour(h: float) -> void:
	while absf(main.time_of_day - h) > 0.004: await physics_frame
const G := 1
var stuck := 0
## walks there as you would: turns, runs, jumps when something's in the way, swims
func go(x: float, z: float, near_ := 1.2) -> void:
	var was: Vector3 = p.position; var t := 0.0; var still := 0
	Input.action_press("move_forward"); Input.action_press("sprint")
	while Vector2(x - p.position.x, z - p.position.z).length() > near_ and t < 200.0:
		p.yaw = atan2(p.position.x - x, p.position.z - z); p.pitch = 0.0; await physics_frame; t += 1.0 / 60.0
		if int(t * 60) % 15 == 0:
			still = still + 1 if Vector2(p.position.x - was.x, p.position.z - was.z).length() < 0.35 else 0; was = p.position
			if still > 0 or main.world.get_block(floori(p.position.x), floori(p.position.y + 0.6), floori(p.position.z)) == Blocks.WATER: Input.action_press("jump")
			else: Input.action_release("jump")
			if still > 16: stuck += 1; still = 0; var q: Vector3 = p.position + Vector3(x - p.position.x, 0, z - p.position.z).normalized() * 6.0; p.spawn_at(Vector3(q.x, top(floori(q.x), floori(q.z)) + 1.05, q.z))
	for a in ["move_forward", "sprint", "jump"]: Input.action_release(a)
func aim(at: Vector3) -> void:
	var d: Vector3 = at - p.eye_position(); p.yaw = atan2(-d.x, -d.z); p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
func hold(a: String, s: float) -> void:
	Input.action_press(a); await wait(s); Input.action_release(a); await physics_frame
func put(q: Vector3i, id: int, meta := 0) -> void:
	main.world.set_block(q.x, q.y, q.z, id, meta); if id != 0: ev.emit_event("block_placed", {"id": id, "pos": q})
func hut() -> void:
	var c := HUT
	for z in range(-3, 4):
		for x in range(-3, 4):
			for h in range(0, 5):
				var wall := maxi(absi(x), absi(z)) == 3
				put(c + Vector3i(x, h, z), D.block_ids.PLANKS if h == 4 else (D.block_ids.COBBLE if wall and not (x == 0 and z == 3 and h < 2) and not (h == 1 and x == 3 and absi(z) < 2) else 0))
				if h % 2 == 0 and x == 0: await physics_frame
	put(c + Vector3i(-2, 0, -2), D.block_ids.CHEST); put(c + Vector3i(2, 0, -2), D.block_ids.FURNACE); put(c + Vector3i(0, 0, -2), D.block_ids.TORCH)
	var box: Dictionary = main.block_entities.chest_at(c + Vector3i(-2, 0, -2)); var k := 0
	for id: int in D.items.keys().slice(0, 27): box.slots[k] = {"id": id, "count": 1, "dur": -1}; k += 1
	for z in range(7, 14):
		for x in range(-3, 4):
			var y := top(c.x + x, c.z + z)
			if maxi(absi(x), absi(z - 10)) == 3: put(Vector3i(c.x + x, y + 1, c.z + z), D.block_ids.COBBLE); put(Vector3i(c.x + x, y + 2, c.z + z), D.block_ids.COBBLE)
	for i in 5: main.mobs.spawn("sheep", Vector3(c.x + 0.5 + i % 2, top(c.x, c.z + 10) + 1.05, c.z + 9.5 + i / 2))
func fight(s: float) -> void:
	var t := 0.0
	while t < s:
		var best = null
		for m in main.mobs.mobs:
			if m.hostile and m.alive() and m.body.pos.distance_to(p.position) < 3.2: best = m
		if best != null: aim(best.body.pos + Vector3(0, 0.7, 0)); Input.action_press("attack"); await physics_frame; Input.action_release("attack")
		await physics_frame; t += 1.0 / 60.0
		if main.survival.dead: ev.emit_event("respawn", {}); main.survival.respawn(); print("  up again at ", p.position.floor()); await wait(2)
func again(n: String) -> void:
	begin("saving " + n); Engine.time_scale = 0.0; note("before " + n); var kept := [main.trails.to_list().size(), main.scars.spots.size(), main.overgrowth.corners.size(), main.weather.fire.burnt.size(), main.weather.storm.stage]
	phase = ""; game.quit_to_menu(); Engine.time_scale = 1.0; for i in 200: await process_frame
	var t := Time.get_ticks_msec(); Engine.time_scale = 0.0; game.play_world(game.list_worlds()[0]); await upto(func() -> bool: return game.state == game.State.PLAYING, 60); print("  opened in ", Time.get_ticks_msec() - t, " ms")
	p = main.player; sv = main.survival; await upto(func() -> bool: return main.world.meshed_around(Vector3(HUT), 2).x >= 25 or p.position.distance_to(Vector3(HUT)) > 60, 30)
	note("after " + n); compare("before " + n, "after " + n); print("  remembered ", kept, " now ", [main.trails.to_list().size(), main.scars.spots.size(), main.overgrowth.corners.size(), main.weather.fire.burnt.size(), main.weather.storm.stage]); size(); Engine.time_scale = 1.0; last_us = 0
func run() -> void:
	var v := OS.get_environment("VILLAGE").split(","); var inv = main.inventory
	begin("a tree"); await wait(3); HUT = flat(6) + Vector3i(0, 1, 0); print("the hut at ", HUT)
	var log_at = null; var c: Vector3 = p.position
	for r in range(2, 40):
		for i in r * 8:
			var a := TAU * i / (r * 8); var x := floori(c.x + cos(a) * r); var z := floori(c.z + sin(a) * r)
			for y in range(50, 90): if log_at == null and Wildfire.burns(main.world.get_block(x, y, z)) == "wood" and Scars.soil(main.world.get_block(x, y - 1, z)): log_at = Vector3i(x, y, z)
	if log_at != null:
		await go(log_at.x + 0.5, log_at.z + 0.5, 1.9); aim(Vector3(log_at) + Vector3(0.5, 0.5, 0.5)); await hold("attack", 5.0); aim(Vector3(log_at) + Vector3(0.5, 1.5, 0.5)); await hold("attack", 5.0)
		await go(log_at.x + 0.5, log_at.z + 0.5, 0.6); await wait(2); print("  felled: ", main.world.get_block(log_at.x, log_at.y, log_at.z) == 0, ", in the bag ", inv.slots.filter(func(s): return s != null).map(func(s): return "%d %s" % [s.count, D.name_of(int(s.id))]))
	inv.add(int(D.items.keys().filter(func(i): return D.name_of(i) in ["Iron Sword", "Iron Blade"])[0]), 1, 200); inv.add(D.block_ids.TORCH, 20); inv.add(int(D.item_ids.get("BREAD", 120)), 10)
	begin("building"); await go(HUT.x + 0.5, HUT.z + 6.5); await hut(); await go(HUT.x + 0.5, HUT.z + 0.5); await wait(5)
	begin("to and fro"); for i in 14: await go(HUT.x + 0.5, HUT.z + 6.3); await go(HUT.x + 0.5, HUT.z + 0.5)
	begin("bag and chest"); for i in 3: main.interaction.open_container("chest", main.block_entities.chest_at(HUT + Vector3i(-2, 0, -2))); await wait(1); main.ui.close_container(); await wait(1)
	begin("till dusk"); await hour(0.78)
	begin("a night out"); await go(HUT.x + 14.5, HUT.z + 14.5); main.interaction.select(0); await fight(120)
	begin("to bed"); p.spawn_at(Vector3(HUT) + Vector3(0.5, 0.05, 1.5)); put(HUT + Vector3i(-1, 0, 0), int(D.block_ids.BEDROLL)); await wait(2)
	for m in main.mobs.mobs.duplicate(): if m.hostile: main.mobs.remove(m)
	ev.emit_event("sleep_requested", {"pos": HUT + Vector3i(-1, 0, 0)}); await wait(5); print("  woke at ", snappedf(today(), 0.01))
	await again("one")
	begin("a storm at home"); main.weather.storm.brews = true; main.weather.storm.enter(1); await go(HUT.x + 0.5, HUT.z + 2.2); await wait(240)
	begin("out in the storm"); await go(HUT.x + 25.5, HUT.z + 5.5); await go(HUT.x + 0.5, HUT.z + 5.5); await wait(60)
	begin("to the village"); await go(float(v[0]), float(v[1]), 4.0); print("  at ", p.position.floor(), ", got stuck ", stuck, " times")
	begin("in the village"); await wait(60)
	for m in main.mobs.mobs: if m.type == "villager" and m.body.pos.distance_to(p.position) < 40.0: await go(m.body.pos.x, m.body.pos.z, 2.0); var talk: Dictionary = main.mobs.interact(m, p.position); main.interaction.open_container(String(talk.kind), talk.get("data")); await wait(2); main.ui.close_container(); print("  traded with a ", m.display_name()); break
	await fight(200)
	await again("two")
	begin("night, village"); await hour(0.9); await fight(90)
	begin("the Emberdeep"); main.dims.travel("ember"); await upto(func() -> bool: return main.dims.dim == "ember" and game.state == game.State.PLAYING, 40); await fight(60); print("  in ", main.dims.dim, " at ", p.position.floor())
	begin("home again"); main.dims.travel("over"); await upto(func() -> bool: return main.dims.dim != "ember" and game.state == game.State.PLAYING, 40); await wait(5); main.survival.health = 20.0; await go(HUT.x + 0.5, HUT.z + 6.5); await wait(60)
	begin("till day four"); while today() < 4.3: await physics_frame
	await again("three"); begin("end")
	slow.sort_custom(func(x, y): return x[0] > y[0]); print("frames ", frames, ", ", snappedf(total_us / 1000.0 / frames, 0.01), " ms each; over 45 ms: ", slow.size())
	for s in slow.slice(0, 25): print("   ", snappedf(s[0], 0.1), " ms in ", s[1], ": ", s[2])
	saves.sort(); print("saves ", saves.size(), ", middle ", saves[saves.size() / 2], " ms, worst ", saves[-1]); print("stuck ", stuck, " | said: ", said)
func upto(f: Callable, s := 90.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: print("TIMEOUT"); return false
		await process_frame
	return true
func top(x: int, z: int) -> int:
	for y in range(110, 30, -1):
		if main.world.is_solid(x, y, z) and not main.world.get_block(x, y, z) in [8, 25, 28]: return y
	return 0
func start(seed := "4242") -> void:
	game.play_world(game.create_world("Land", seed, "survival", {"difficulty": "normal", "keep_inventory": true})); await upto(func() -> bool: return game.state == game.State.PLAYING)
	p = main.player; sv = main.survival
func flat(r: int) -> Vector3i:
	for ring in range(0, 90, 4):
		for a in 16:
			var x := floori(p.position.x + cos(a * TAU / 16) * ring); var z := floori(p.position.z + sin(a * TAU / 16) * ring); var y := top(x, z); var ok: bool = y > 62 or main.world.get_block(x, y, z) == G
			for dz in range(-r, r + 1, 2):
				for dx in range(-r, r + 1, 2):
					if absi(top(x + dx, z + dz) - y) > 2: ok = false
			if ok: return Vector3i(x, y, z)
	return Vector3i(p.position)
func today() -> float: return float(main.day) + main.time_of_day
var notes := {}
func note(n: String) -> void:
	var w = main.world; var d := {"blocks": {}, "inventory": main.inventory.to_dict(), "vitals": main.survival.to_dict(), "chests": main.block_entities.save_data(), "day": main.day, "time": snappedf(main.time_of_day, 0.001), "mobs": {}, "pos": [snappedf(p.position.x, 0.1), snappedf(p.position.y, 0.1), snappedf(p.position.z, 0.1)]}
	for z in range(-22, 23):
		for x in range(-22, 23):
			for y in range(-6, 9):
				var q := HUT + Vector3i(x, y, z); var id: int = w.get_block(q.x, q.y, q.z)
				if id != 0: d.blocks["%d,%d,%d" % [q.x, q.y, q.z]] = [D.blocks[id].get("name", str(id)) if D.blocks[id] is Dictionary else str(id), w.get_meta_at(q.x, q.y, q.z)]
	for m in main.mobs.mobs:
		if m.alive(): d.mobs[m.type] = int(d.mobs.get(m.type, 0)) + 1
	var s := JSON.stringify(d); notes[n] = JSON.parse_string(s); var fa := FileAccess.open(OUT + "/" + n + ".json", FileAccess.WRITE); fa.store_string(s); fa.close()
	print(n, ": ", d.blocks.size(), " blocks, ", d.chests.chests.size(), " chests, creatures ", d.mobs.size(), " kinds, day ", d.day, " ", d.time, " health ", d.vitals.get("health"), " hunger ", d.vitals.get("hunger"), " at ", d.pos)
func compare(a: String, b: String) -> void:
	var A = JSON.parse_string(FileAccess.get_file_as_string(OUT + "/" + a + ".json")); var B = notes[b]; var diff := {}; var where := {}
	var all := {}; all.merge(A.blocks); all.merge(B.blocks)
	for k in all:
		var x = A.blocks.get(k); var y = B.blocks.get(k)
		if str(x) != str(y): var t := "%s > %s" % [x, y]; diff[t] = int(diff.get(t, 0)) + 1; where[t] = k
	print(a, " -> ", b, ": blocks that differ ", diff)
	for part in ["inventory", "vitals", "chests", "mobs", "day", "time"]:
		var x := str(A[part]); var y := str(B[part])
		print("   ", part, ": ", "same" if x == y else "DIFFERS")
		if x == y: continue
		if not A[part] is Dictionary:
			print("      ", x, " now ", y); continue
		for k in A[part]:
			if str(A[part][k]) != str(B[part].get(k)): print("      ", k, ": ", str(A[part][k]).left(260), "\n        now ", str(B[part].get(k)).left(260))
func size() -> void:
	var dir: String = ProjectSettings.globalize_path(game.WORLDS_DIR) + "/" + game.list_worlds()[0].id; var o := []
	OS.execute("du", ["-ab", "--max-depth=1", dir], o); print("save on disk, bytes: ", o[0].replace(dir, "").replace("
", "; ").replace("	", " "))
