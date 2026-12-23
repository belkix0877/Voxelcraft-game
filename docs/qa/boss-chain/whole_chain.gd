extends SceneTree
var main; var p; var sv; var D; var J; var toasts := []
func _t(d) -> void: toasts.append(String(d.get("text", "")))
func say(s: String) -> void: printerr("CH ", s)
func flush(n: String) -> void: say("  toasts after %s: %s" % [n, str(toasts)]); toasts.clear()
func wait(s: float) -> void:
	for i in int(s * 60): sv.health = 20.0; sv.hunger = 20.0; sv.air = 10.0; await physics_frame
func settle() -> void:
	var t0 := Time.get_ticks_msec(); var at: Vector3 = p.position
	while Time.get_ticks_msec() - t0 < 25000:
		sv.health = 20.0; p.vel = Vector3.ZERO; p.position = at
		var m: Vector2i = main.world.meshed_around(p.position, 2)
		if m.x >= m.y and main.world.pending_jobs() == 0: return
		await physics_frame
func give(k: String, n: int) -> void: main.inventory.add(int(D.item_ids[k]), n)
func held() -> Dictionary:
	var g := {}
	for st in main.inventory.slots:
		if st != null: var n: String = D.name_of(int(st.id)); g[n] = int(g.get(n, 0)) + int(st.count)
	return g
func quests(n: String) -> void:
	var o := []
	
	for c in J.chapters():
		if c.id == "below":
			for q in c.quests: o.append(String(q.id).substr(3) + "=" + J.status(q.id))
	say("  journal %s: %s" % [n, ", ".join(o)])
func slay(b, n: String) -> void:
	if b == null: say("  %s DID NOT COME" % n); return
	var hits := 0; var t := 0.0
	while is_instance_valid(b) and b.alive() and hits < 600:
		hits += 1; sv.health = 20.0
		if b.has_method("lantern"): b.hurt = 0.0
		main.mobs.hit(b, 40.0, p.position, false); await wait(0.5); t += 0.5
	say("  %s down after %d blows, max hp %.0f" % [n, hits, b.max_hp if is_instance_valid(b) else -1.0]); await wait(3.0)
	for d in main.drops.get_children(): if d is Node3D and "pos" in d: d.pos = p.position
	await wait(1.5); say("  carrying: %s" % str(held())); flush(n); quests("after " + n)
func use(k: String) -> void:
	for i in main.inventory.slots.size():
		var st = main.inventory.slots[i]
		if st != null and int(st.id) == int(D.item_ids[k]) and i < 9: main.interaction.selected = i
func _initialize() -> void:
	await process_frame
	D = root.get_node("Data"); root.get_node("Events").on("toast", _t)
	var game = root.get_node("Game"); main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var order := OS.get_environment("ORDER"); var part := OS.get_environment("PART"); var gen := int(OS.get_environment("GEN"))
	if part == "1":
		var info = game.create_world("ch", OS.get_environment("SEED"), "survival", {"difficulty": "normal"}); info["gen"] = gen; game.play_world(info)
	else: game.play_world(game.list_worlds()[0])
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; sv = main.survival; J = main.journal; toasts.clear()
	var pr = main.progression; var ix = main.interaction
	say("PART %s seed %s gen %d" % [part, OS.get_environment("SEED"), main.world.gen_version]); quests("at start")
	if part == "3":
		say("  picked up in %s, progress %s" % [main.dims.dim, str(Progression.progress())])
		if main.dims.dim != "over":
			main.dims.travel("over"); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
		main.mobs.spawning = false; await settle(); await _warden(); game.quit_to_menu(); await process_frame; say("done"); quit(); return
	if part == "look": await wait(1.0); quests("just opened"); say("  thornback task counted: %d, warden %d" % [J.task_progress("bl_thornback", 0), J.task_progress("bl_warden", 0)]); say("  progress %s" % str(Progression.progress())); quit(); return
	if part == "1":
		if gen >= 2: for wh in ["halls", "crypts"]: root.get_node("Events").emit_event("barrow_reached", {"where": wh})
		await settle(); give("BRAMBLE_HORN", 1); use("BRAMBLE_HORN"); var r = pr.use_horn(ix); say("  horn before the Knight: %s" % ("CAME" if r != null else "refused")); flush("early horn")
		await slay(main.mobs.spawn("knight", p.position + Vector3(2, 0, 0)), "KNIGHT")
		root.get_node("Events").emit_event("item_crafted", {"id": int(D.item_ids["BRAMBLE_HORN"]), "count": 1}); quests("horn made")
		var b = pr.use_horn(ix); flush("horn")
		var tries := 0
		while b == null and tries < 12: tries += 1; p.spawn_at(p.position + Vector3(24, 30, 0)); await settle(); p.spawn_at(Vector3(p.position.x, main.world.gen.surface_height(floori(p.position.x), floori(p.position.z)) + 1, p.position.z)); await settle(); b = pr.use_horn(ix)
		say("  spots tried for the horn: %d" % (tries + 1)); toasts.clear()
		await slay(b, "THORNBACK"); say("  rumours: %s" % str(J.rumours))
		game.quit_to_menu(); await process_frame; say("saved"); quit(); return
	say("  rumours kept: %d, knight done %s, thornback done %s" % [J.rumours.size(), Progression.done("knight"), Progression.done("thornback")])
	if order == "wyrm":
		await _far(); main.dims.travel("over"); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
		main.mobs.spawning = false; await settle(); await _warden()
	else: await _warden(); await _far()
	say("  a second Wyrm: %s, progress %s" % [main.mobs.mobs.any(func(m): return m.type == "wyrm" and m.alive()), str(Progression.progress())])
	game.quit_to_menu(); await process_frame; say("done"); quit()
func _warden() -> void:
	var h: Dictionary = main.world.gen.structures.hollows.nearest(p.position.x, p.position.z, 2400.0)
	p.spawn_at(Vector3(int(h.x) + 0.5, int(h.y0) + 1, int(h.z) + 0.5)); await settle(); var hm = main.hollows; var g = null
	for i in 600:
		if hm.fighting(): break
		await wait(0.02)
	flush("walking in"); quests("in the hall")
	await slay(hm._fight.boss if hm.fighting() else null, "WARDEN")
func _far() -> void:
	var game = root.get_node("Game"); var ix = main.interaction
	main.dims.travel("ember"); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; await settle(); give("EMBER_EFFIGY", 1); use("EMBER_EFFIGY"); toasts.clear()
	var ty = main.dims.use_effigy(ix); flush("effigy"); await slay(ty, "TYRANT")
	main.dims.travel("sky"); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; p.spawn_at(Vector3(20.5, p.position.y + 2, 0.5)); await settle(); await wait(3.0); flush("the sky")
	var wy = null
	for m in main.mobs.mobs: if m.type == "wyrm": wy = m
	await slay(wy, "WYRM"); await wait(4.0)
