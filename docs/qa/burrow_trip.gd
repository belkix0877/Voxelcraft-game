extends SceneTree
## a whole burrow trip in the running game, on a controller: food, the card, off it goes, the morning, the bag, the ring, the walk, the way down, the room; saved and opened again
var main; var game; var st; var p; var mobs; var said := []; var m; var t0 := 0
func frames(n: int) -> void:
	for i in n: keep(); await process_frame
func keep() -> void:
	if main != null and is_instance_valid(main) and main.get("survival") != null and main.survival != null and game.state == game.State.PLAYING: main.survival.health = 20.0; main.survival.hunger = 20.0
func upto(f: Callable, ms := 60000) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > ms: print("TIMEOUT"); return false
		keep(); await process_frame
	return true
func btn(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = down; e.pressure = float(down); Input.parse_input_event(e)
func tap(b: int) -> void:
	btn(b, true); await frames(6); btn(b, false); await frames(12)
func use() -> void:
	for v in [1.0, 0.0]:
		var e := InputEventJoypadMotion.new(); e.axis = JOY_AXIS_TRIGGER_LEFT; e.axis_value = v; Input.parse_input_event(e); await frames(8)
func at(t: Vector3) -> void:
	var d: Vector3 = (t - p.eye_position()).normalized(); p.yaw = atan2(-d.x, -d.z); p.pitch = asin(d.y); await frames(3)
func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true; await frames(4)
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); RenderingServer.render_loop_enabled = false
func focus() -> String:
	var f = root.gui_get_focus_owner()
	return "nothing" if f == null else "%s '%s'" % [f.name, f.get("text")]
func gy(x: float, z: float) -> float: return float(load("res://entities/spawner.gd").ground_y(main.world, floori(x), floori(z)) + 1)
func hold(id: int, n := 1) -> void:
	main.inventory.slots[main.interaction.selected] = null if id == 0 else {"id": id, "count": n}; await frames(3)
func say(x: String) -> void: print("[%5.1f s] %s" % [(Time.get_ticks_msec() - t0) / 1000.0, x])
func enter(w) -> void:
	game.play_world(w); await upto(func() -> bool: return game.state == game.State.PLAYING); p = main.player; mobs = main.mobs; await frames(60)
func open_card() -> void:
	m.following = false; m.stay_at = m.body.pos; p.position = m.body.pos + Vector3(0, 0.05, 1.8); p.vel = Vector3.ZERO; await frames(12)
	await hold(0); await at(m.body.pos + Vector3(0, 0.3, 0)); btn(JOY_BUTTON_B, true); await frames(10); await at(m.body.pos + Vector3(0, 0.3, 0)); await use(); btn(JOY_BUTTON_B, false); await frames(12)
func _initialize() -> void:
	await process_frame
	t0 = Time.get_ticks_msec(); game = root.get_node("Game"); st = root.get_node("Settings"); st.hold_saves = true
	st.apply_preset("low"); st.set_value("render_distance", 5); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false)
	var bu = load("res://world/burrows.gd"); bu.offered = true
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	root.get_node("Events").on("toast", func(d): say("   SAID: " + str(d.text)))
	var seed_s := OS.get_environment("SEED"); var info = game.create_world("Trip", seed_s if seed_s != "" else "4242", "survival", {"difficulty": "normal", "keep_inventory": true})
	await enter(info); say("in the world"); main.time_of_day = 0.35
	var home: Vector3 = mobs.home_point(); m = mobs.spawn("mossling", Vector3(p.position.x + 1.5, gy(p.position.x + 1.5, p.position.z), p.position.z))
	if m == null: print("NO ROOM"); quit(); return
	var food: int = load("res://autoload/data.gd").new().item_ids.get("APPLE", 0) if false else root.get_node("Data").item_ids.APPLE
	await hold(food, 20); var n := 0
	while not m.owned and n < 12:
		p.position = m.body.pos + Vector3(0, 0.05, 1.8); p.vel = Vector3.ZERO; await at(m.body.pos + Vector3(0, 0.3, 0)); await use(); await frames(70); n += 1
	say("befriended %s after %d tries, bond %d, apples left %s" % [m.owned, n, m.bond(), main.inventory.slots[main.interaction.selected]])
	m.add_bond(m.BOND_2 - m.bond_xp + 1.0); m.hp = m.max_hp
	await open_card(); main.inventory.slots[5] = {"id": food, "count": 3}; say("the card: state %d, focus %s" % [game.state, focus()])
	await tap(JOY_BUTTON_B); await open_card(); var path := [focus()]
	for i in 8:
		if focus().begins_with("nothing"): break
		if "Lunch" in focus(): await tap(JOY_BUTTON_A); path.append(focus()); break
		await tap(JOY_BUTTON_DPAD_DOWN if i % 2 == 0 else JOY_BUTTON_DPAD_RIGHT); path.append(focus())
	await shot("1_card")
	for i in 6:
		if "Send" in focus(): break
		await tap([JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN][i % 4]); path.append(focus())
	say("on the pad: " + " > ".join(path)); await tap(JOY_BUTTON_A); say("sent: trip %s, state %d" % [not m.trip.is_empty(), game.state])
	await frames(180); say("gone from sight %s; lunch %s" % [not m.visible, main.inventory.slots[5]])
	p.position = home + Vector3(2.5, 0.2, 2.5); var d0: int = main.day; main.time_of_day = 0.9995; await upto(func() -> bool: return main.day > d0, 20000); await frames(30); say("day %d hour %.2f: home already %s" % [main.day, main.time_of_day, m.visible]); main.time_of_day = 0.255; await frames(40); await shot("2_rise"); await frames(110); await shot("3_proud"); await frames(240)
	say("morning: day %d, visible %s, bags %d, %.1f from the bed, limp %s" % [main.day, m.visible, main.burrows.bags.size(), m.body.pos.distance_to(home), m.limp])
	if main.burrows._lying.is_empty(): print("NO BAG"); quit(); return
	var b = main.burrows._lying[0]; await hold(0); p.position = b.body.pos + Vector3(0, 0.1, 1.7); p.vel = Vector3.ZERO; await frames(10); await at(b.body.pos + Vector3(0, 0.2, 0)); await use(); await frames(12); say("the bag: state %d, holds %s" % [game.state, main.burrows.bags[0].slots.filter(func(s): return s != null)]); await shot("4_bag")
	await tap(JOY_BUTTON_X); await frames(10); say("X: left in it %d" % (main.burrows.bags[0].slots.filter(func(s): return s != null).size() if not main.burrows.bags.is_empty() else 0)); await tap(JOY_BUTTON_B); await frames(20); say("closed: state %d, bags lying %d" % [game.state, main.burrows.bags.size()])
	if main.burrows.circles.is_empty(): print("NO RING"); quit(); return
	var c: Dictionary = main.burrows.circles[0]; await tap(JOY_BUTTON_BACK); await frames(30); await shot("5_map"); say("map: state %d" % game.state); 
	if OS.get_environment("MAP") != "":
		for i in 6:
			await tap(JOY_BUTTON_LEFT_SHOULDER); await frames(20)
			if i in [1, 3, 5]: await shot("m%d" % i)
		print("DONE"); quit(); return
	await tap(JOY_BUTTON_B); await frames(10); if game.state != game.State.PLAYING: await tap(JOY_BUTTON_BACK)
	var ring := Vector2(c.hx, c.hz); say("ring %.0f blocks off, a %s; the room's place %.0f from its middle" % [ring.distance_to(Vector2(home.x, home.z)), c.kind, Vector2(c.x, c.z).distance_to(ring) if c.has("x") else -1.0])
	m.following = true; p.set_physics_process(false); var far := 0.0; var lost := 0.0; var walked := 0.0; var goal := ring; var legs := 0; var sniffed := false; var lead_t := 0.0; var under := false
	for i in 60 * 420:
		var here := Vector2(p.position.x, p.position.z); var step := 5.0 / 60
		sniffed = m._goal != null
		if sniffed:
			lead_t += 1.0 / 60; goal = Vector2(m.body.pos.x, m.body.pos.z); if here.distance_to(goal) < 3.0: step = 0.0
			if m._dug == m._goal: under = true; break
		elif here.distance_to(goal) < 2.0: legs += 1; goal = ring + Vector2.from_angle(legs * 1.1) * 28.0
		if step > 0.0:
			var to := here.move_toward(goal, step)
			if not main.world.is_ready_at(floori(to.x), floori(to.y)): await upto(func() -> bool: return main.world.is_ready_at(floori(to.x), floori(to.y)), 20000)
			walked += step; p.position = Vector3(to.x, move_toward(p.position.y, gy(to.x, to.y), 0.3) if absf(p.position.y - gy(to.x, to.y)) < 12 else gy(to.x, to.y), to.y)
		far = maxf(far, m.body.pos.distance_to(p.position)); lost += float(m.body.pos.distance_to(p.position) > 24.0) / 60
		keep(); main.time_of_day = 0.4; await process_frame
		if i % 1800 == 1799: say("  walking: %.0f from the ring's middle, room %s, mossling %.0f behind" % [here.distance_to(ring), c.at, m.body.pos.distance_to(p.position)])
	say("walked %.0f blocks, it was never further than %.0f (%.0f s over 24); legs in the ring %d; led for %.0f s; stands over it %s" % [walked, far, lost, legs, lead_t, under])
	if c.at.is_empty(): print("NEVER DUG, tries ", c.n); quit(); return
	var o := Vector3(c.at[0], c.at[1], c.at[2]); say("room floor %.0f under your feet, %.1f aside" % [p.position.y - o.y, Vector2(m.body.pos.x - o.x - .5, m.body.pos.z - o.z - .5).length()])
	p.position = m.body.pos + Vector3(1.2, 0.1, 1.6); await at(m.body.pos); await shot("6_here")
	var x := floori(o.x); var z := floori(o.z); var y := int(gy(x + .5, z + .5)) - 1; var kinds := {}      # a shaft, straight down
	while y > int(o.y):
		var id: int = main.world.get_block(x, y, z); kinds[id] = int(kinds.get(id, 0)) + 1; main.world.set_block(x, y, z, 0); y -= 1
	say("dug through %s" % kinds); m._told = m._goal
	p.set_physics_process(true); p.position = Vector3(o.x + .5, gy(x + .5, z + .5) if false else o.y + 1.2, o.z + .5); p.vel = Vector3.ZERO; await frames(90)
	say("in the room: rings %d, had %s, feet %.1f above its floor" % [main.burrows.circles.size(), main.burrows.had, p.position.y - o.y])
	var chest: Vector3i = Vector3i(o) + load("res://world/burrow_rooms.gd").CHEST_AT[c.kind]; await at(Vector3(chest) + Vector3(.5, .5, .5)); await shot("7_room"); await use(); await frames(12); say("the chest: state %d, %s" % [game.state, main.block_entities.chest_at(chest).slots.filter(func(s): return s != null)]); await shot("8_chest"); await tap(JOY_BUTTON_B)
	await frames(300); say("the mossling is %.0f away, %.0f higher" % [Vector2(m.body.pos.x - p.position.x, m.body.pos.z - p.position.z).length(), m.body.pos.y - p.position.y])
	var before: Dictionary = main.burrows.to_dict().duplicate(true); print("KEPT ", JSON.stringify(before).left(300)); print("DONE"); quit()
