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
var last := {}
func _died(d) -> void: last = d; say("   died: %s | echo %s empty %s first_nights %s | tip: %s" % [d.cause, d.echo, d.get("empty"), d.get("first_nights"), main.ui.death.tip_label.text])
func foes(r: float) -> Dictionary:
	var by := {}
	for m in main.mobs.mobs: if m.alive() and m.hostile and m.body.pos.distance_to(main.player.position) < r: by[m.type] = int(by.get(m.type, 0)) + 1
	return by
func idle(n: int) -> void: for i in n: await tree.physics_frame
func have() -> int: return main.inventory.slots.filter(func(x): return x != null).size()
func run(t: SceneTree) -> void:
	tree = t; root = t.root; t0 = Time.get_ticks_msec(); game = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 5); st.set_value("far_terrain", "off")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await idle(3); Events.on("toast", _toast); Events.on("player_died", _died)
	var bed := OS.get_environment("WHAT") == "bed"
	info = game.create_world("Night", OS.get_environment("SEED"), "survival", {"difficulty": "hard" if bed else "normal"}); game.play_world(info); await until(func() -> bool: return game.state == game.State.PLAYING, 90.0)
	var home: Vector3 = main.player.position; var at := home + Vector3(6, 0, 0); at = ground(floori(at.x), floori(at.z))
	if bed: put(floori(at.x), floori(at.y), floori(at.z), Blocks.BED); main.survival.spawn_point = at + Vector3(0, 1, 0); main.survival.bed_spawn = true
	main.time_of_day = 0.82; await idle(30)
	for k in 5:
		if k < 2: main.inventory.slots[0] = Items.mk_stack(121, 1); main.inventory.slots[1] = Items.mk_stack(4, 20); main.inventory.changed()
		var z = main.mobs.spawn("zombie", main.player.position + Vector3(2, 1, 0)); var a := 0
		while not main.survival.dead and a < 7200: a += 1; await tree.physics_frame
		say("%d. dead after %.0f s, hour %.2f, day %d; round about: %s" % [k, a / 60.0, main.time_of_day, main.day, foes(24)])
		await idle(120)
		var wake: Vector3 = main.survival.spawn_point
		main.mobs.spawn("zombie", wake + Vector3(1.5, 1, 0)); main.mobs.spawn("skeleton", wake + Vector3(-5, 1, 0)); var sheep = main.mobs.spawn("sheep", wake + Vector3(0, 1, 2))
		Events.emit_event("respawn_requested", {}); await idle(5)
		if main.survival.dead: say("   STILL DEAD"); main.survival.respawn()
		await until(func() -> bool: return game.state == game.State.PLAYING and not main.dims.traveling, 60.0)
		var hp0: float = main.survival.health; var first := -1.0
		say("   up at %s (wake %s), health %.0f, things %d, foes within 24: %s, the sheep is there: %s, state %s" % [main.player.position.round(), wake.round(), hp0, have(), foes(24), is_instance_valid(sheep) and sheep.alive(), game.state])
		for i in 1800:
			await tree.physics_frame
			if first < 0 and not foes(10).is_empty(): first = i / 60.0
			if main.survival.dead: say("   DEAD AGAIN after %.0f s, standing still" % (i / 60.0)); break
		say("   30 s on: health %.0f, first monster within 10 after %.0f s, round about %s" % [main.survival.health, first, foes(24)])
		if main.survival.dead: Events.emit_event("respawn_requested", {}); await idle(30)
		if k == 2:
			main.mobs.spawn("zombie", main.player.position + Vector3(1.5, 1, 0)); var c := 0
			while not main.survival.dead and c < 7200: c += 1; await tree.physics_frame
			var e0: Dictionary = EchoManager.record().duplicate(true); await idle(60); game.quit_to_menu(); await until(func() -> bool: return game.state == game.State.MENU and main.world == null, 30.0); await idle(5)
			for w in game.list_worlds(): if w.id == info.id: info = w
			game.play_world(info); await until(func() -> bool: return game.state == game.State.PLAYING or (main.survival != null and main.survival.dead), 60.0); await idle(30)
			say("   LEFT ON THE DEATH SCREEN, OPENED AGAIN: dead %s, health %.0f, at %s, echo kept %s, round about %s" % [main.survival.dead, main.survival.health, main.player.position.round(), "%s then %s" % [things_in(e0), things_in(EchoManager.record())], foes(24)])
			if main.survival.dead: Events.emit_event("respawn_requested", {}); await idle(60)
	say("THE END"); tree.quit()

func things_in(r: Dictionary) -> String: return ",".join((r.get("slots", []) as Array).filter(func(x): return x != null).map(func(x): return "%d x%d" % [int(x.id), int(x.count)]))
