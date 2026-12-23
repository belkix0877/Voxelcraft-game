extends SceneTree
## What happens to a far boss when a fight is broken off. BOSS=tyrant|wyrm, a run of events one after another.
var main; var p; var sv; var D; var game; var toasts := []; var drops := []; var info
func say(s: String) -> void: printerr("T2 ", s)
func wait(s: float) -> void:
	for i in int(s * 60): await physics_frame
func near(at: Vector3) -> bool:
	for x in [-16, 0, 16]: for z in [-16, 0, 16]:
		if not main.world.is_ready_at(floori(at.x) + x, floori(at.z) + z): return false
	return true
func settle(at: Vector3) -> void:
	var t0 := Time.get_ticks_msec(); await physics_frame
	while Time.get_ticks_msec() - t0 < 12000 and not near(at): p.spawn_at(at); sv.health = 20.0; await physics_frame
	p.spawn_at(at)
func show(n: String, type: String) -> void:
	var l := []
	for m in main.mobs.mobs: if m.type == type: l.append("hp %.0f%s at %s%s" % [m.hp, " enraged" if m.enraged else "", Vector3i(m.body.pos), "" if m.alive() else " (dead)"])
	say("%s: in %s at %s, %d %s %s | beaten %s | toasts %s" % [n, main.dims.dim, Vector3i(p.position), l.size(), type, l, main.dims.bosses_beaten(), toasts]); toasts.clear()
func boss(type: String):
	for m in main.mobs.mobs: if m.type == type and m.alive(): return m
	return null
func go(d: String) -> void:
	main.dims.travel(d); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false
func edge(from: Vector3) -> Vector3:   # the nearest column of nothing but air
	var best := Vector3.ZERO; var bd := 999.0
	for x in range(-44, 45): for z in range(-44, 45):
		var d := Vector2(x, z).length()
		if d >= bd or not main.world.is_ready_at(x, z): continue
		var clear := true
		for y in range(1, 100): if main.world.get_block(x, y, z) != 0: clear = false; break
		if clear: bd = d; best = Vector3(x + 0.5, from.y + 2, z + 0.5)
	return best
func have(k: String) -> int: return main.inventory.count(int(D.item_ids[k]))
func open(i) -> void:
	game.play_world(i); while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; p = main.player; sv = main.survival
func _initialize() -> void:
	await process_frame
	D = root.get_node("Data"); game = root.get_node("Game"); root.get_node("Settings").set_value("render_distance", 3)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	root.get_node("Events").on("toast", func(d): toasts.append(String(d.get("text", "")))); root.get_node("Events").on("spawn_drop", func(d): drops.append(d))
	var type := OS.get_environment("BOSS"); var ev := OS.get_environment("EV"); var dm := "ember" if type == "tyrant" else "sky"
	info = game.create_world("t2", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); await open(info)
	await go(dm); var here: Vector3 = p.position; await settle(here); say("arrived at %s on block %d" % [here, main.world.get_block(floori(here.x), floori(here.y) - 1, floori(here.z))])
	if type == "tyrant": main.inventory.slots[2] = Items.mk_stack(int(D.item_ids["EMBER_EFFIGY"]), 1); main.interaction.selected = 2; main.dims.use_effigy(main.interaction)
	else: here = Vector3(6.5, main.world.gen.surface_height(6, 6) + 1, 6.5); await settle(here); await wait(2.0)
	main.inventory.slots[0] = Items.mk_stack(125, 1); main.inventory.slots[1] = Items.mk_stack(int(D.item_ids["AETHER_INGOT"]), 5); main.inventory.armor[1] = Items.mk_stack(155, 1); main.inventory.changed()
	var b = boss(type); if b == null: say("no boss: %s" % [toasts]); quit(); return
	main.mobs.hit(b, b.max_hp * 0.6, p.position, false); await wait(0.5); sv.health = 20.0; show("40% left", type)
	match ev:
		"reload":
			for k in 2:
				var h0: float = boss(type).hp
				game.quit_to_menu(); await process_frame; await process_frame; await open(game.list_worlds()[0]); await wait(3.0); sv.health = 20.0; show("saved, quit, opened (had %.0f)" % h0, type)
		"leave":
			await go("over"); await wait(1.0); show("went home", type); await go(dm); await settle(p.position); await wait(3.0); show("came back", type)
			if boss(type) != null: var q: Vector3 = p.position; p.spawn_at(q + Vector3(130, 20, 0)); p.flying = true; await wait(4.0); show("130 blocks away", type); p.spawn_at(q + Vector3(240, 20, 0)); await wait(4.0); show("240 blocks away", type); p.spawn_at(q); p.flying = false; await wait(4.0); sv.health = 20.0; show("back again", type)
		"die":
			sv.damage(1000.0, "The Cinder Tyrant got you." if type == "tyrant" else "The Void Wyrm got you.", {"raw": true}); await wait(1.0)
			show("died to it", type); say("  items on the ground %d, echo record %s" % [drops.size(), not main.echo.record().is_empty()])
			sv.respawn(); await wait(0.5); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
			main.mobs.spawning = false; await wait(1.0); show("respawned", type); await go(dm); await settle(p.position); await wait(3.0); sv.health = 20.0; show("came back", type)
			var e = main.echo.echo; say("  echo here: %s%s" % [e != null, " at %s, record %s,%s,%s" % [Vector3i(e.body.pos), main.echo.record().x, main.echo.record().y, main.echo.record().z] if e != null else " (record %s)" % [main.echo.record().keys()]])
		"void":
			drops.clear(); var ed := edge(here); say("the edge is at %s, %.0f from the middle" % [ed, Vector2(ed.x, ed.z).length()]); p.spawn_at(ed); var t := 0.0
			while not sv.dead and t < 20.0: t += 1.0 / 60.0; await physics_frame
			var ys := []; for d in drops: ys.append(d.pos.y)
			say("fell: dead %s after %.1f s, echo record %s, dropped %d things at heights %s" % [sv.dead, t, not main.echo.record().is_empty(), drops.size(), ys.slice(0, 3)]); await wait(3.0)
			sv.respawn(); await wait(0.5); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
			await wait(1.0); show("respawned", type); say("  have back: ingots %d of 5, sword %s" % [have("AETHER_INGOT"), main.inventory.count(125) > 0]); await go(dm); await settle(p.position); await wait(3.0); show("came back", type)
		"kill_fall":
			drops.clear(); p.spawn_at(edge(here)); await wait(1.0); main.mobs.hit(boss(type), 9999.0, p.position, false); say("beaten while falling, player at %s, spoils at %s" % [Vector3i(p.position), drops.map(func(d): return "%s x%d y%.0f" % [d.id, d.count, d.pos.y])])
			await wait(0.5); sv.health = 20.0; await wait(6.0); say("dead %s" % sv.dead); if sv.dead: sv.respawn(); await wait(1.0); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
			await go(dm); await settle(p.position); await wait(5.0); show("came back", type); p.spawn_at(here); await settle(here); await wait(6.0); say("  back where you stood: scales carried %d, things lying about %d" % [have("WYRM_SCALE"), main.drops.items.size() if main.get("drops") != null and main.drops.get("items") != null else -1])
		"kill_dead":
			drops.clear(); var bb = boss(type); sv.damage(1000.0, "A void orb got you.", {"raw": true}); await wait(0.2); drops.clear(); main.mobs.hit(bb, 9999.0, p.position, false); await wait(0.5); say("boss died just after you: dropped %s, beaten %s" % [drops.size(), main.dims.bosses_beaten()])
	say("done"); game.quit_to_menu(); await process_frame; quit()
