extends SceneTree
## Awkward cases for HollowManager, with the Thornback standing in. SC = quitout | quitin | death | leave | win | pit
var main; var p; var w; var sv; var hm; var game; var info; var h: Dictionary; var immortal := true; var said := []
func at(u: float, v: float, y: float) -> Vector3:
	var d: Vector2i = h.dir; return Vector3(int(h.x) + d.x * u - d.y * v + 0.5, y, int(h.z) + d.y * u + d.x * v + 0.5)
func out(s: String) -> void: print("FRAME %s: %s" % [OS.get_environment("SC"), s])
func secs(s: float) -> void:
	for i in int(s * 60):
		if immortal and not sv.dead: sv.health = 20.0; sv.hunger = 20.0
		await physics_frame
func until(c: Callable, s: float) -> bool:
	for i in int(s * 60):
		if c.call(): return true
		if immortal and not sv.dead: sv.health = 20.0; sv.hunger = 20.0
		await physics_frame
	return c.call()
func state() -> String:
	var n := 0; var y0 := int(h.y0)
	for dx in range(-14, 15):
		for dz in range(-14, 15):
			if dx * dx + dz * dz <= 196:
				for y in 18: if w.get_block(int(h.x) + dx, y0 + y, int(h.z) + dz) == Blocks.WATER: n += 1
	var seal := 0
	for v in 2:
		var q := Hollows.at_uv(h, 13, v)
		if w.get_block(q.x, y0 - 1, q.y) == Blocks.BARROW_SEAL: seal += 1
	var b := 0
	for m in main.mobs.mobs: if m.type == "thornback" and m.alive(): b += 1
	return "water %d, seals %d of 2, bosses %d, fighting %s, stage %d, tide held %s, player %.1f from middle, floor%+.1f, toasts %s" % [n, seal, b, hm.fighting(), hm.stage, hm.tide.held, Vector2(p.position.x - int(h.x) - 0.5, p.position.z - int(h.z) - 0.5).length(), p.position.y - y0, said]
func bind() -> void:
	main.mobs.spawning = false; p = main.player; w = main.world; sv = main.survival; hm = main.hollows; hm.boss_type = "thornback"
func load_in() -> void:
	game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	bind()
func ready_at(pos: Vector3) -> void:
	p.flying = true
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		p.position = pos; p.vel = Vector3.ZERO
		if hm._loaded(h) and w.pending_jobs() == 0: break
		await physics_frame
	p.flying = false; p.spawn_at(pos)
func wake(hp: float) -> bool:
	p.spawn_at(at(0, 0, h.y0)); var ok: bool = await until(func(): return hm.fighting(), 5.0)
	if ok: hm._fight.boss.hp = hm._fight.boss.max_hp * hp
	return ok
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	root.get_node("Events").on("toast", func(d): said.append(d.get("text", "").left(32)))
	info = game.create_world("fr" + OS.get_environment("SC"), "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info)
	await load_in()
	h = w.gen.structures.hollows.nearest(0, 0, 4000.0); await ready_at(at(21, 0, h.y0)); await secs(1.0)
	var land := at(21, 0, h.y0); var sc := OS.get_environment("SC")
	if sc == "quitout" or sc == "quitin":
		out("woke %s" % await wake(0.7)); await until(func(): return hm.tide._line > 1.5, 12.0); out("mid-rise: " + state())
		if sc == "quitout": p.position = land   # saved as if you'd logged out on the landing
		game.quit_to_menu(); await secs(0.5); info = game.load_info(info.id) if game.has_method("load_info") else info; said.clear(); await load_in()
		if sc == "quitout": await ready_at(land)
		else: await until(func(): return hm._loaded(h), 30.0)
		out("just loaded: " + state()); await secs(6.0); out("6 s later: " + state()); await secs(6.0); out("12 s later: " + state())
	elif sc == "death":
		out("woke %s" % await wake(0.2)); await until(func(): return hm.tide.level == 9, 40.0); await secs(1.0); out("full flood: " + state())
		p.position.y = int(h.y0) + 3; await secs(0.2); immortal = false; sv.damage(999, "You drowned.", {"raw": true}); await secs(1.0); out("dead %s: %s" % [sv.dead, state()])
		await secs(3.0); out("4 s dead: " + state()); sv.respawn(); immortal = true; await secs(2.0); out("respawned: " + state())
		if main.echo != null: out("echo: %s, landing %s" % [main.echo.to_dict() if main.echo.has_method("to_dict") else "?", land])
		said.clear(); await ready_at(land); await secs(4.0); out("back on the landing: " + state()); out("wakes again %s" % await wake(1.0)); out(state())
	elif sc == "leave":
		out("woke %s" % await wake(0.7)); await until(func(): return hm.tide._line > 1.5, 12.0)
		p.spawn_at(at(0, 0, h.y0 + 24)); await secs(0.3); out("up through the roof, mid-rise: " + state()); p.flying = true; await secs(4.0); out("4 s later: " + state())
		# far away at once, so the hall unloads while it drains
		p.flying = false; out("woke %s" % await wake(0.7)); await until(func(): return hm.tide.level == 3, 12.0); p.flying = true; p.position = at(400, 0, 90); p.vel = Vector3.ZERO
		await secs(8.0); out("400 blocks off: loaded %s, tide held %s, fighting %s" % [hm._loaded(h), hm.tide.held, hm.fighting()]); await ready_at(land); await secs(5.0); out("back after that: " + state())
	elif sc == "win":
		out("woke %s" % await wake(0.2)); await until(func(): return hm.tide.level == 9, 40.0)
		main.mobs.kill(hm._fight.boss, true); await secs(1.0); out("1 s after the kill: " + state())
		game.quit_to_menu(); await secs(0.5); said.clear(); await load_in(); await ready_at(land); await secs(5.0); out("quit during the last drain, loaded again: %s, down %s" % [state(), hm.down]); out("wakes again (should be false) %s" % await wake(1.0)); out(state())
	elif sc == "pit":
		out("woke %s" % await wake(0.2)); var c := at(0, 4, int(h.y0) - 1); var q := Vector3i(floori(c.x), int(h.y0) - 1, floori(c.z))
		w.set_block(q.x, q.y, q.z, 0); w.set_block(q.x, q.y - 1, q.z, 0); p.spawn_at(Vector3(q.x + 0.5, q.y - 1, q.z + 0.5))
		await until(func(): return hm.tide.level == 9, 40.0); var a0: float = sv.air; await secs(10.0)
		out("2 deep pit, 9 blocks of water over it, 10 s: air %.1f -> %.1f, wet %s, block at feet %d, over the head %d. %s" % [a0, sv.air, hm.tide.wet(p.position), w.get_block(q.x, q.y - 1, q.z), w.get_block(q.x, q.y + 1, q.z), state()])
		var hall := sv.air as float; p.spawn_at(at(0, 2, h.y0)); await secs(5.0); out("for comparison, 5 s on the open floor: air %.1f -> %.1f, wet %s" % [hall, sv.air, hm.tide.wet(p.position)])
	game.quit_to_menu(); await process_frame; game.delete_world(info.id); quit()
