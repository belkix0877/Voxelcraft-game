extends RefCounted
## The whole road in one Survival world, by the real rules (docs/qa). SEED, WHAT (road | peaceful) from the environment.
var heal := true; var tree: SceneTree; var root: Node; var game; var main; var said := []; var t0 := 0; var info := {}; var id := ""
func say(s) -> void: print("[%5.1f s] %s" % [(Time.get_ticks_msec() - t0) / 1000.0, s])
func _toast(d) -> void: say("      toast: " + String(d.get("text", "")))
func ticks(n: int) -> void:
	for i in n:
		await tree.physics_frame
		if heal and main != null and main.get("survival") != null and main.survival != null and not main.survival.dead: main.survival.health = 20.0; main.survival.hunger = 20.0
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

func boss(type: String):
	for m in main.mobs.mobs: if m.type == type and m.alive(): return m
	return null
func things() -> Dictionary:
	var out := {}
	for s in main.inventory.slots + main.inventory.armor: if s != null: out[Data.name_of(int(s.id))] = int(out.get(Data.name_of(int(s.id)), 0)) + int(s.count)
	return out
func lying() -> Dictionary:
	var out := {}
	for d in main.drops.drops: out[Data.name_of(int(d.stack.id))] = int(out.get(Data.name_of(int(d.stack.id)), 0)) + int(d.stack.count)
	return out
func kit() -> void:
	main.inventory.clear(); main.inventory.slots[0] = Items.mk_stack(121, 1); main.inventory.slots[1] = Items.mk_stack(109, 16); main.inventory.slots[2] = Items.mk_stack(Blocks.PLANKS, 40); main.inventory.slots[3] = Items.mk_stack(int(Data.item_ids.DIAMOND), 5)
	for i in 4:
		for j in range(1, 400): if Data.name_of(j) == ["Iron Helmet", "Iron Chestplate", "Iron Leggings", "Iron Boots"][i]: main.inventory.armor[i] = Items.mk_stack(j, 1)
	main.inventory.changed()
func where(type: String) -> String:
	var e = main.echo.echo; var r: Dictionary = EchoManager.record(); var k = boss(type); var p: Vector3 = main.player.position
	return "boss %s | echo %s | on the ground %s | you %s" % ["gone" if k == null else "%d of %d, %.0f from you" % [k.hp, k.max_hp, k.body.pos.distance_to(p)],
		"none" if r.is_empty() else ("on record at (%d, %d, %d), not here" % [r.x, r.y, r.z] if e == null or not is_instance_valid(e) else "at %s, %.0f from you, %s" % [Vector3i(e.body.pos), e.body.pos.distance_to(p), "FIGHTING" if e.engaged else "waiting"]), lying(), Vector3i(p)]
func enter(c: String) -> void:
	if c == "knight":
		var b: Dictionary = main.world.gen.structures.barrows.nearest(main.player.position.x, main.player.position.z); var fl: Dictionary = b.floors[2]; var ar: Dictionary = fl.rooms[fl.arena]
		await stand(Vector3(ar.cx + 3.5, fl.y, ar.cz + .5))
	elif c == "warden":
		var h: Dictionary = main.world.gen.structures.hollows.nearest(main.player.position.x, main.player.position.z, 4000.0); await stand(Vector3(h.x + 4.5, int(h.y0) + .1, h.z + .5))
	else:
		var to := "ember" if c == "tyrant" else "sky"
		if main.dims.dim != to: main.dims.travel(to); await until(func() -> bool: return not main.dims.traveling and game.state == game.State.PLAYING, 60.0); await ticks(60)
		if last != Vector3.ZERO: await stand(last)
		elif c == "tyrant":
			for i in 12:
				var keep = main.inventory.slots[0]; held("EMBER_EFFIGY"); use(); await ticks(10); var used: bool = main.inventory.slots[0] == null; main.inventory.slots[0] = keep; main.inventory.changed()
				if used: break
				await stand(main.player.position + Vector3(24, 0, 10))
	main.player.flying = false; await ticks(90)
var last := Vector3.ZERO
func die(type: String, air: bool) -> void:
	heal = false; var k = boss(type); var a := Time.get_ticks_msec(); var tries := 0
	if air: main.player.flying = true; main.player.spawn_at(main.player.position + Vector3(0, 12, 0)); var q := Vector3.ZERO
	if air:
		for r in range(10, 400, 6):
			var p: Vector3 = main.player.position + Vector3(6, 0, 0); if not await stand(p): break
			var empty := true
			for y in range(1, 128): for d in [-4, 0, 4]: for e in [-4, 0, 4]: if main.world.is_solid(floori(p.x) + d, y, floori(p.z) + e): empty = false
			if empty: break
		main.player.flying = false; await ticks(20); k = boss(type); say("   over the void at %s" % Vector3i(main.player.position)); main.survival.health = 1.0
		Events.emit_event("player_damage", {"amount": 6.0, "cause": k.death_cause() if k != null else "The Void Wyrm got you.", "from": main.player.position + Vector3(2, 0, 0), "mob": k})
	while not main.survival.dead and tries < 60 * 60:
		tries += 1; main.survival.health = minf(main.survival.health, 1.0); await tree.physics_frame
	last = main.player.position; say("   dead: %s (%s)" % [main.survival.dead, "by its own blow after %.0f s" % (tries / 60.0) if main.survival.dead else "it never hit in 60 s"])
func _died(d) -> void: say("   died: %s" % d)
func run(t: SceneTree) -> void:
	tree = t; root = t.root; var c := OS.get_environment("WHAT"); var air := c == "void"; if air: c = "wyrm"
	t0 = Time.get_ticks_msec(); game = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 4); st.set_value("far_terrain", "off")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await ticks(3); Events.on("toast", _toast); Events.on("player_died", _died); Events.on("sfx", _fizz)
	info = game.create_world("Arena", OS.get_environment("SEED"), "survival", {"difficulty": "normal"}); game.play_world(info); await until(func() -> bool: return game.state == game.State.PLAYING, 90.0); main.mobs.spawning = false
	say("1. IN WITH GEAR"); kit(); await enter(c); if c == "wyrm": await ticks(140)
	say("   " + where(c)); if c == "wyrm": last = main.player.position
	var spot := last
	await die(c, air); await tree.physics_frame; for i in 90: await tree.physics_frame
	say("   " + where(c)); if spot != Vector3.ZERO: last = spot
	Events.emit_event("respawn_requested", {}); if main.survival.dead: main.survival.respawn()
	await until(func() -> bool: return game.state == game.State.PLAYING and not main.dims.traveling, 60.0); heal = true; await ticks(60)
	say("2. UP AGAIN in %s with %s; %s" % [main.dims.dim, things(), where(c)])
	say("3. BACK, EMPTY-HANDED"); var r: Dictionary = EchoManager.record()
	if c == "knight": 
		await stand(Vector3(r.x, r.y, r.z) + Vector3(-5, 0, 0)); main.player.flying = false; await ticks(200); say("   beside the echo's room: " + where(c))
	else: await enter(c); say("   " + where(c)); await ticks(300); say("   5 s on: " + where(c))
	if air: for i in 4: await ticks(240); say("      ... " + where(c))
	say("4. A SECOND DEATH with an echo out"); main.inventory.slots[0] = Items.mk_stack(int(Data.item_ids.DIAMOND), 3); main.inventory.slots[1] = Items.mk_stack(4, 20); main.inventory.changed()
	if c == "knight": await enter(c)
	if boss(c) != null:
		await die(c, false); for i in 60: await tree.physics_frame
		say("   " + where(c)); if main.survival.dead: main.survival.respawn(); await until(func() -> bool: return game.state == game.State.PLAYING and not main.dims.traveling, 60.0)
		heal = true; await ticks(30); await enter(c); var from: Vector3 = main.player.position
		for k in 12:
			var near = null
			for d in main.drops.drops: near = d; break
			if near == null: break
			main.player.flying = true; main.player.spawn_at(near.body.pos); await ticks(40)
		main.player.flying = false; say("   went to pick them up: have %s; %s" % [things(), where(c)])
	else: say("   no boss here to die by")
	say("5. THE ECHO BEATEN"); r = EchoManager.record(); main.inventory.clear(); burnt = 0
	if r.is_empty(): say("   NO ECHO ON RECORD")
	else:
		main.player.flying = true; await stand(Vector3(r.x, r.y + 1, r.z) + Vector3(2, 0, 0)); await ticks(180); var e = main.echo.echo; say("   " + where(c)); var n := 0
		
		var shore := find_shore(Vector3(r.x, r.y, r.z)); say("   shore %s" % shore)
		while e != null and is_instance_valid(e) and e.alive() and n < 60:
			e.body.pos = shore
			main.mobs.hit(e, 6.0, main.player.position, false); n += 1; await ticks(25)
		await ticks(10); say("   beaten with %d blows: %s; lying there %s" % [n, EchoManager.record().is_empty(), lying()])
		for k in 60:
			if main.drops.drops.is_empty(): break
			main.player.spawn_at(main.drops.drops[0].body.pos); await ticks(15)
		say("   BURNT %d" % burnt); say("   IN HAND: %s; still lying %s" % [things(), lying()])
	tree.quit()

var burnt := 0
func _fizz(d: Dictionary) -> void:
	if d.get("name", "") == "fizz" and d.has("pos"): burnt += 1

func find_shore(p: Vector3) -> Vector3:
	var w = main.world; var best := Vector3.INF
	for x in range(-24, 25):
		for z in range(-24, 25):
			for y in range(-14, 6):
				var q := Vector3i(floori(p.x) + x, floori(p.y) + y, floori(p.z) + z)
				if not w.is_solid(q.x, q.y - 1, q.z) or w.get_block(q.x, q.y, q.z) != 0 or w.get_block(q.x, q.y + 1, q.z) != 0: continue
				if w.get_block(q.x + 1, q.y - 1, q.z) != Blocks.LAVA and w.get_block(q.x, q.y - 1, q.z + 1) != Blocks.LAVA: continue
				var v := Vector3(q) + Vector3(.5, 0, .5)
				if best == Vector3.INF or v.distance_to(p) < best.distance_to(p): best = v
	return best
