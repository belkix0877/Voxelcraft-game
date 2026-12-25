extends SceneTree
## a real village: two houses built beside it, trade, newcomers, their rounds, saving, worn land, a lost bed, the horn
var main; var game; var p; var ev; var T; var id := ""; var V; var frame := {}; var houses := []; var watch := true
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
func folk() -> Array: return main.mobs.mobs.filter(func(m): return m.type == "villager")
func run(s: float) -> void:
	for i in int(s * 30):
		main.survival.health = 20.0; main.survival.hunger = 20.0; await physics_frame
		var now := {}
		for m in folk(): now[m.vi] = [m.body.pos, m.prof]
		if not frame.is_empty():
			for k in frame: if not now.has(k): tell("GONE", k, frame[k])
			for k in now: if not frame.has(k): tell("HERE", k, now[k])
		frame = now
func tell(what: String, vi: int, f: Array) -> void:
	var to: Vector3 = f[0] + Vector3(0, 1.2, 0); var d: Vector3 = to - p.eye_position(); var clear: bool = main.world.raycast(p.eye_position(), d.normalized(), d.length()).is_empty(); var seen: bool = clear and d.normalized().dot(p.look_dir()) > 0.35 and d.length() < 72
	print("    ", what, " ", f[1], " number ", vi, ", ", snappedf(d.length(), 1), " blocks away", "   <-- SEEN" if seen else "")
func dawn(n := 1, s := 60.0) -> void:
	for i in n:
		main.day += 1; main.time_of_day = 0.27; await run(s)
func state(tag: String) -> void:
	var k = main.towns.known.get(id, {}); print("== ", tag, ": day ", main.day, ", rank ", k.get("rank"), ", people ", main.towns.people(id), ", standing about ", folk().size(), ", free homes ", main.towns.free_homes(id).size(), ", me ", p.position.round(), " ", Vector2(p.position.x - V.x, p.position.z - V.z).length() < 60, ", meshed ", main.world.meshed_around(p.position, 3), ", state ", game.state, ", mood ", snappedf(main.care.at(V.x, V.z), 1), "/", snappedf(main.care.tended(V.x, V.z), 1), ", still needs ", main.towns.needs(id).filter(func(n): return not n[1]).map(func(n): return n[0]))
func horn(tag: String) -> void:
	main.inventory.slots[0] = null; var it := {"inv": main.inventory, "selected": 0}; var b = main.progression.use_horn(it); print("  horn, ", tag, ": ", "THE THORNBACK COMES" if b != null else "no"); if b != null: main.mobs.remove(b)
func reopen() -> void:
	frame = {}; game.quit_to_menu(); for i in 100: await process_frame
	game.play_world(game.list_worlds()[0]); await ok(func() -> bool: return game.state == game.State.PLAYING); p = main.player; await ok(func() -> bool: return main.world.meshed_around(p.position, 3).x >= 49); main.mobs.spawner.set("t", 0.0); await run(20)
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); ev = root.get_node("Events"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 6); Engine.physics_ticks_per_second = 30; T = load("res://world/towns.gd")
	ev.on("toast", func(d): print("    says: ", d.get("text"))); ev.on("biome_entered", func(d): if int(d.get("biome", 0)) == -1: print("    sign: ", d.name))
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("Towns", "4242", "survival", {"difficulty": "normal"})); await ok(func() -> bool: return game.state == game.State.PLAYING); p = main.player
	V = main.world.gen.structures.nearest_village(364, 331); id = String(V.id); p.spawn_at(Vector3(V.x, 100, V.z)); await ok(func() -> bool: p.position.y = 100.0; p.vel = Vector3.ZERO; return main.world.meshed_around(p.position, 4).x >= 81); p.spawn_at(Vector3(V.x + 3.5, ground(int(V.x) + 3, int(V.z)) + 1, V.z + 0.5)); await run(30); state("came")
	print("houses at ", build(p.position, 19), " ", build(p.position, 44)); await run(5); state("built two"); await dawn(1, 30); state("a dawn, before trading")
	ev.emit_event("villager_trade", {"count": 1, "village": id}); state("traded"); await dawn(3); state("three dawns")
	for m in folk():
		if m.vi >= 1000: print("  newcomer ", m.prof, " ", m.vi, " at ", m.body.pos.round(), ", on rounds ", m.rounds.line.size() if m.rounds.get("line") != null else "?", " places, says: ", main.towns.word(m), ", trades ", m.trades.size())
	horn("Knight awake"); await reopen(); state("reopened")
	for r in [0, 1]: for q in [0, 1]: main.care.land[main.care.region(V.x, V.z) + Vector2i(r, q)] = [90.0, 40.0, 0.0]
	await dawn(1, 10); state("the land tended"); game.world_info["bosses"] = {"knight": true}; horn("Knight beaten, still a hamlet"); await run(2); state("Knight beaten"); horn("a village"); for m in folk().slice(0, 1): print("  trades of ", m.prof, " ", m.trades.size())
	await reopen(); state("reopened"); horn("reopened")
	for r in main.care.land: main.care.land[r] = [-95.0, -70.0, 0.0]
	await dawn(12, 25); state("worn for twelve days"); print("  left: ", main.care.gone)
	var bed: Vector3i = houses[0] + Vector3i(1, 1, 5); put(bed, 0); ev.emit_event("block_broken", {"id": 41, "pos": bed}); await run(3); await dawn(1, 25); state("the smith's bed taken")
	for r in main.care.land: main.care.land[r] = [90.0, 0.0, 0.0]
	await dawn(16, 25); state("mended"); print("  left: ", main.care.gone, " on their way ", main.care._back); quit()
