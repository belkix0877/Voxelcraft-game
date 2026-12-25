extends SceneTree
# A stretch of the year as a player lives it: a hut, a field outside, one under glass, a hunt when hungry, an hour of each night outside with
# a sword, a bedroll, saving and opening again. FROM=first day, DAYS=how many, SEED. One line a day.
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
var hits := 0; var died := 0; var most := 0; var spent := 0.0; var ate := 0; var meals := {}; var hp := 20.0; var hu := 20.0; var bread := 0; var told := {}
func watch() -> void:
	if main.survival == null or not is_instance_valid(main.survival): return
	var h: float = main.survival.health; if h < hp - 0.4: hits += 1
	hp = h; var u: float = main.survival.hunger; if u < hu: spent += hu - u
	hu = u; var n: int = main.mobs.count(true); if n > most: most = n
func near_animals(r: float) -> Array:
	return main.mobs.mobs.filter(func(m): return m.type in ["cow", "pig", "sheep"] and m.alive() and m.body.pos.distance_to(p.position) < r)
func field(at: Vector3i, glass: bool) -> void:
	for z in 3:
		for x in 5:
			var q := at + Vector3i(x, 0, z)
			for up in range(1, 5): put(q + Vector3i(0, up, 0), 0)
			put(q, Blocks.WATER if z == 1 and x == 2 else Blocks.FARMLAND, 0 if z == 1 and x == 2 else 1)
			if not (z == 1 and x == 2): put(q + Vector3i(0, 1, 0), D.block_ids.WHEAT, 0)
			if glass: put(q + Vector3i(0, 4, 0), Blocks.GLASS)
	if glass: put(at + Vector3i(2, 3, 1), D.block_ids.TORCH)
func reap(at: Vector3i) -> int:
	var n := 0
	for z in 3:
		for x in 5:
			var q := at + Vector3i(x, 1, z)
			if main.world.get_block(q.x, q.y, q.z) == D.block_ids.WHEAT and main.world.get_meta_at(q.x, q.y, q.z) >= 7: n += 1; put(q, D.block_ids.WHEAT, 0)
	return n
func grown(at: Vector3i) -> float:
	var s := 0.0; var n := 0
	for z in 3:
		for x in 5:
			var q := at + Vector3i(x, 1, z)
			if main.world.get_block(q.x, q.y, q.z) == D.block_ids.WHEAT: s += main.world.get_meta_at(q.x, q.y, q.z); n += 1
	return s / maxi(n, 1)
func feed() -> void:      # what a player would do about an empty stomach
	if main.survival.hunger > 11: return
	if bread >= 3: bread -= 3; main.survival.hunger = minf(20, main.survival.hunger + 5); meals.bread = int(meals.get("bread", 0)) + 1; hu = main.survival.hunger; return
	var a := near_animals(48.0)
	if a.is_empty(): meals.none = int(meals.get("none", 0)) + 1; return
	a.sort_custom(func(x, y): return x.body.pos.distance_to(p.position) < y.body.pos.distance_to(p.position))
	await go(a[0].body.pos.x, a[0].body.pos.z, 2.0); if is_instance_valid(a[0]): main.mobs.kill(a[0]) if main.mobs.has_method("kill") else main.mobs.remove(a[0])
	main.survival.hunger = minf(20, main.survival.hunger + 12); meals.meat = int(meals.get("meat", 0)) + 1; hu = main.survival.hunger
func census() -> void:
	var by := {}
	for m in main.mobs.mobs:
		if m.hostile: continue
		var k := "%s %s" % [m.type, "<60" if m.body.pos.distance_to(p.position) < 60 else "60-110"]; by[k] = int(by.get(k, 0)) + 1
	print("CENSUS count ", main.mobs.count(false), " ", by, " | hurt by ", told); told = {}
func day_to(d: float) -> void:
	main.day = floori(d); main.time_of_day = d - floorf(d); game.time_of_day = main.time_of_day
func run() -> void:
	physics_frame.connect(watch); ev.on("player_hurt", func(d): told[phase + ": " + str(d.get("cause", "?"))] = snappedf(told.get(phase + ": " + str(d.get("cause", "?")), 0.0) + float(d.get("amount", 0)), 0.1)); ev.on("mob_killed", func(d): print("  killed ", d)); var first := int(OS.get_environment("FROM")); var many := int(OS.get_environment("DAYS")); var w = main.world; var inv = main.inventory
	phase = "arrive"; if first > 1: day_to(first + 0.3); main.seasons.move(first + 0.3, p.position, true); main.seasons.settle()
	await wait(4); HUT = flat(9) + Vector3i(0, 1, 0); await go(HUT.x + .5, HUT.z + 6.5); await hut(); put(HUT + Vector3i(-1, 0, 0), int(D.block_ids.BEDROLL))
	var out := HUT + Vector3i(6, -1, -2); var under := HUT + Vector3i(-11, -1, -2); field(out, false); field(under, true)
	inv.slots[0] = load("res://items/items.gd").mk_stack(int(D.items.keys().filter(func(i): return D.name_of(i) in ["Iron Sword", "Iron Blade"])[0]), 1); inv.changed(); main.interaction.select(0)
	for n in many:
		hits = 0; most = 0; spent = 0.0; meals = {}; said = {}; frames = 0; total_us = 0; slow = []; last_us = 0; var t0 := Time.get_ticks_msec(); var before := main.day as int
		phase = "morning"; var r1 := reap(out); var r2 := reap(under); bread += r1 + r2
		await go(HUT.x + 14.5, HUT.z + 12.5); await feed(); await go(HUT.x + .5, HUT.z + 6.5); await wait(15)
		phase = "noon"; day_to(before + 0.5); await wait(30); var beasts := near_animals(60.0).size(); var young: int = near_animals(60.0).filter(func(m): return m.young > 0.0).size(); var light: float = game.daylight; await feed(); census()
		var step: String = load("res://world/year_signs.gd").ground(w, p.position, w.get_block(floori(p.position.x), floori(p.position.y - .2), floori(p.position.z))); var day_hits := hits
		phase = "dusk"; day_to(before + 0.79); await wait(10); phase = "night out"; most = 0; await go(HUT.x + 14.5, HUT.z + 13.5); var was_dead := marks.size(); await fight(60)
		phase = "to bed"; p.spawn_at(Vector3(HUT) + Vector3(0.5, 0.05, 1.5)); await wait(1); for m in main.mobs.mobs.duplicate(): if m.hostile and m.body.pos.distance_to(p.position) < 14: main.mobs.remove(m)
		ev.emit_event("sleep_requested", {"pos": HUT + Vector3i(-1, 0, 0)}); await wait(5)
		slow.sort_custom(func(x, y): return x[0] > y[0])
		print("DAY %d %s | woke %.2f%s | noon light %.2f %s snow %.1f | animals %d young %d | wheat out %d (%.1f) glass %d (%.1f) | hunger %d spent %d ate %s | night: most %d, hits %d, health %d | %.1f ms, over 45: %d %s | %d MB orphans %d | %d s | %s" % [before, main.seasons.date(), main.time_of_day, "" if main.day > before else " DID NOT SLEEP", light, step, main.seasons.snow_at(p.position.x, p.position.y, p.position.z), beasts, young, r1, grown(out), r2, grown(under), main.survival.hunger, spent, meals, most, hits - day_hits, main.survival.health, total_us / 1000.0 / maxi(frames, 1), slow.size(), slow[0].slice(0, 2) if not slow.is_empty() else "", OS.get_static_memory_usage() / 1048576, Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), (Time.get_ticks_msec() - t0) / 1000, said])
		if main.day == before: day_to(before + 1.27); await wait(1)
		if n % 5 == 4:
			var d0: String = main.seasons.date(); var g0 := [grown(out), grown(under), near_animals(60).size(), main.survival.hunger]; phase = ""; game.quit_to_menu(); for i in 120: await process_frame
			game.play_world(game.list_worlds()[0]); await upto(func() -> bool: return game.state == game.State.PLAYING, 60); p = main.player; sv = main.survival; w = main.world; inv = main.inventory; await wait(2); print("OPENED AGAIN: ", d0, " -> ", main.seasons.date(), " ", g0, " -> ", [grown(out), grown(under), near_animals(60).size(), main.survival.hunger]); hp = main.survival.health; hu = main.survival.hunger; last_us = 0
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
