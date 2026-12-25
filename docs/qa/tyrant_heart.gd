extends RefCounted
## The whole road in one Survival world, by the real rules (docs/qa). SEED, WHAT (road | peaceful) from the environment.
var tree: SceneTree; var root: Node; var game; var main; var said := []; var t0 := 0; var info := {}; var id := ""
func say(s) -> void: print("[%5.1f s] %s" % [(Time.get_ticks_msec() - t0) / 1000.0, s])
func _toast(d) -> void: say("      toast: " + String(d.get("text", "")))
func ticks(n: int) -> void:
	for i in n:
		await tree.physics_frame
		if main != null and main.get("survival") != null and main.survival != null and not main.survival.dead: main.survival.health = 20.0; main.survival.hunger = 20.0
func until(f: Callable, secs: float) -> bool:
	var a := Time.get_ticks_msec()
	while Time.get_ticks_msec() - a < secs * 1000.0:
		if f.call(): return true
		await ticks(2)
	return false
func next() -> String:
	var out := []
	for c in main.journal.chapters():
		if String(c.title) in ["Good Neighbours", "Below", "Into the Deep", "Above the Clouds"]:
			var a := []
			for q in c.quests: if main.journal.status(String(q.id)) == "active": a.append(String(q.title))
			var n = main.journal.chapter_counts(c); out.append("%s %d/%d: %s" % [c.title, n.x, n.y, ", ".join(a) if not a.is_empty() else "-"])
	return " | ".join(out)
func stand(p: Vector3) -> bool:
	main.player.flying = true; main.player.spawn_at(p)
	var ok: bool = await until(func() -> bool:
		main.player.spawn_at(p)
		for x in [-24, 0, 24]:
			for z in [-24, 0, 24]: if not main.world.is_ready_at(floori(p.x) + x, floori(p.z) + z): return false
		return true, 60.0)
	return ok
func ground(x: int, z: int) -> Vector3: return Vector3(x + .5, Spawner.ground_y(main.world, x, z) + 1, z + .5)
func put(x: int, y: int, z: int, b: int, m := 0) -> void:
	main.world.set_block(x, y, z, b, m)
	if b != 0: Events.emit_event("block_placed", {"id": b, "pos": Vector3i(x, y, z)})
func held(name) -> Object:
	var i: int = name if name is int else int(Data.item_ids[name])
	main.interaction.select(0); main.inventory.slots[0] = Items.mk_stack(i, 1); main.inventory.changed(); return main.interaction
func use() -> void: main.dims.use_item(main.interaction, main.inventory.slots[0])
func hut(k: Dictionary) -> Vector3i:
	var PC = load("res://ui/playtest_capture.gd"); var a: Vector3i = PC._plot(main.world, k)
	if a.y < 1: return a
	for y in range(-1, 4):
		for z in 5:
			for x in 5:
				var wall := x == 0 or z == 0 or x == 4 or z == 4
				put(a.x + x, a.y + y, a.z + z, Blocks.PLANKS if y == -1 or y == 3 or wall else 0)
	put(a.x + 2, a.y, a.z, Structures.DOOR, 2); main.world.set_block(a.x + 2, a.y + 1, a.z, Structures.DOOR, 2 | Structures.DOOR_TOP)
	put(a.x + 1, a.y, a.z + 1, Blocks.TORCH); put(a.x + 3, a.y, a.z + 3, Blocks.BED)
	return Vector3i(a.x + 3, a.y, a.z + 3)
func night(bed: Vector3i) -> bool:
	var d: int = main.day; main.time_of_day = 0.86; await ticks(20)
	for m in main.mobs.mobs.duplicate(): if m.hostile and not m.def.get("boss", false): main.mobs.remove(m)
	Events.emit_event("sleep_requested", {"pos": bed}); await ticks(260); await ticks(40)
	return main.day > d
func beat(type: String) -> float:
	var n := 0; var b = null
	for m in main.mobs.mobs: if m.type == type and m.alive(): b = m
	if b == null: return -1.0
	while is_instance_valid(b) and b.alive() and n < 900:
		main.mobs.hit(b, 9.0, main.player.position, false); n += 1; await ticks(6)
	if is_instance_valid(b) and b.alive(): return -2.0
	await ticks(180); return n * 0.1
func again() -> void:
	var before := next(); var ranks = main.towns.known.duplicate(true) if main.towns else {}
	main.save_game(); game.quit_to_menu(); await until(func() -> bool: return game.state == game.State.MENU and main.world == null, 30.0); await ticks(5)
	for w in game.list_worlds(): if w.id == info.id: info = w
	game.play_world(info); await until(func() -> bool: return game.state == game.State.PLAYING and main.journal != null, 60.0); await ticks(30)
	say("SAVED, LEFT, OPENED AGAIN. The journal is the same: %s; the village's rank and people too: %s" % [before == next(), ranks.is_empty() or (main.towns.known.has(id) and main.towns.known[id].rank == ranks[id].rank and main.towns.known[id].people.size() == ranks[id].people.size())])
	main.mobs.spawning = true
var burnt := 0
func _fizz(d) -> void: if d.get("name", "") == "fizz" and d.has("pos"): burnt += 1
func hearts() -> String:
	var l := []
	for e in main.drops.drops: if int(e.stack.id) == 186: l.append("%s liquid %d ground %s" % [e.body.pos.snapped(Vector3.ONE * .1), e.body.liquid_id, e.body.on_ground])
	return "in hand %d, lying %s, me %s ready %s, room %d, state %d, drops %d" % [main.inventory.count(186), l, main.player.position.snapped(Vector3.ONE * .1), main.world.is_ready_at(floori(main.player.position.x), floori(main.player.position.z)), main.inventory.room(186), game.state, main.drops.drops.size()]
func run(t: SceneTree) -> void:
	tree = t; root = t.root; t0 = Time.get_ticks_msec(); game = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 4); st.set_value("far_terrain", "off")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await ticks(3); Events.on("sfx", _fizz)
	info = game.create_world("Heart", OS.get_environment("SEED"), "survival", {"difficulty": "normal"}); game.play_world(info); await until(func() -> bool: return game.state == game.State.PLAYING, 90.0)
	main.dims.travel("ember"); await until(func() -> bool: return not main.dims.traveling and game.state == game.State.PLAYING, 60.0); await ticks(60); main.player.flying = false; main.mobs.spawning = true
	for r in 5:
		for i in 12:
			held("EMBER_EFFIGY"); use(); await ticks(10); if main.inventory.slots[0] == null: break
			await stand(main.player.position + Vector3(24, 0, 10))
		main.player.flying = false; burnt = 0
		var n := 0; var b = null
		for m in main.mobs.mobs: if m.type == "tyrant" and m.alive(): b = m
		if b == null: say("no tyrant"); continue
		while is_instance_valid(b) and b.alive() and n < 900: main.mobs.hit(b, 9.0, main.player.position, false); n += 1; await ticks(6)
		say("%d fell: %s; burnt %d; lava under me %s" % [r, hearts(), burnt, main.world.get_block(floori(main.player.position.x), floori(main.player.position.y - .5), floori(main.player.position.z)) == Blocks.LAVA])
		await ticks(20); say("   +20: %s; burnt %d" % [hearts(), burnt]); await ticks(160); say("   +180: %s; burnt %d" % [hearts(), burnt])
		main.inventory.clear(); main.drops.clear(); await ticks(200)
	say("THE END"); tree.quit()
