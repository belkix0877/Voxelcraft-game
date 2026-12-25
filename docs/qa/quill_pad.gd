extends SceneTree
## the Surveyor's Quill on a controller, in the running game: draw a hut, keep it, turn it, set it out, look at it, take it up; and by hand from above a cliff
var main; var game; var st; var p; var log_on := []
func frames(n: int) -> void:
	for i in n: await process_frame
func upto(f: Callable, ms := 90000) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > ms: print("TIMEOUT"); return false
		await process_frame
	return true
func btn(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = down; e.pressure = float(down); Input.parse_input_event(e)
func tap(b: int) -> void:
	btn(b, true); await frames(6); btn(b, false); await frames(10)
func trig(axis: int) -> void:
	for v in [1.0, 0.0]:
		var e := InputEventJoypadMotion.new(); e.axis = axis; e.axis_value = v; Input.parse_input_event(e); await frames(8)
func aim(t: Vector3) -> void:
	var d: Vector3 = (t - p.eye_position()).normalized()
	p.yaw = atan2(-d.x, -d.z); p.pitch = asin(d.y); await frames(8)
	var h: Dictionary = main.surveyor._aim()
	print("    aims at ", h.get("pos"), " wanted ", Vector3i(t.floor()))
func shot(n: String) -> void:
	await frames(3); root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png")
func focus() -> String:
	var f = root.gui_get_focus_owner()
	return "nothing" if f == null else "%s '%s'" % [f.name, f.get("text")]
func state(what: String) -> void:
	var s = main.surveyor
	print(what, ": game state ", game.state, ", focus ", focus(), ", corner ", s.corner, ", plan ", s.plan != null, " turns ", s.turns, " why '", s._why, "' bad ", s._bad.size(), ", sites ", main.works.sites.size(), ", hint '", s._said, "', on ground ", p.on_ground)
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); st.hold_saves = true
	st.apply_preset("low"); st.set_value("render_distance", 4); st.set_value("far_terrain", "off")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	game.play_world(game.create_world("Pad", "4242", "survival", {"difficulty": "peaceful", "keep_inventory": true}))
	await upto(func() -> bool: return game.state == game.State.PLAYING); p = main.player; main.mobs.spawning = false; main.mobs.clear()
	var ev = root.get_node("Events"); ev.on("toast", func(d): print("    toast: ", d.text))
	main.time_of_day = 0.45
	var B = load("res://world/blocks.gd"); var o := Vector3i(floori(p.position.x), 100, floori(p.position.z)); var w = main.world
	for x in range(-3, 28):
		for z in range(-3, 22):
			w.set_block(o.x + x, 99, o.z + z, B.GRASS); w.set_block(o.x + x, 98, o.z + z, B.DIRT)
	for x in 4: for z in 4: for y in 3:
		if x in [0, 3] or z in [0, 3] or y == 2: w.set_block(o.x + 8 + x, 100 + y, o.z + 6 + z, B.PLANKS)
	p.position = Vector3(o.x + 5.5, 100.01, o.z + 4.5); p.vel = Vector3.ZERO; await frames(40)
	var q: int = load("res://player/surveyor.gd").quill()
	main.inventory.slots[main.inventory.selected if "selected" in main.inventory else 0] = {"id": q, "count": 1}
	await tap(14); await frames(10); print("held ", main.interaction.held_id(), " quill ", q); state("start")
	await aim(Vector3(o.x + 8.02, 100.3, o.z + 6.5)); await trig(JOY_AXIS_TRIGGER_LEFT); state("first corner"); await shot("1_corner")
	p.position = Vector3(o.x + 13.5, 100.01, o.z + 11.5); await frames(10)
	await aim(Vector3(o.x + 11.98, 102.4, o.z + 9.5)); await trig(JOY_AXIS_TRIGGER_LEFT); await frames(15); state("second corner"); await shot("2_new")
	await tap(JOY_BUTTON_DPAD_UP); state("up from there"); await tap(JOY_BUTTON_DPAD_DOWN); await tap(JOY_BUTTON_DPAD_DOWN); state("down twice")
	for i in 6:
		if "SetOut" in focus(): break
		await tap([JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN][i % 2])
	state("at the button"); btn(JOY_BUTTON_A, true); await frames(3)
	var y0: float = p.position.y; await frames(4); btn(JOY_BUTTON_A, false); await frames(3); print("    jumped by ", p.position.y - y0); await frames(40); state("kept")
	p.position = Vector3(o.x + 14.5, 100.01, o.z + 11.5)
	await aim(Vector3(o.x + 19.5, 99.98, o.z + 13.5)); await frames(20); state("setting out"); await shot("3_ghost")
	await tap(JOY_BUTTON_X); await frames(10); state("turned")
	await tap(JOY_BUTTON_X); await tap(JOY_BUTTON_X); await tap(JOY_BUTTON_X); state("turned round")
	await trig(JOY_AXIS_TRIGGER_LEFT); state("set out"); await shot("4_site")
	btn(JOY_BUTTON_B, true); await frames(10); await trig(JOY_AXIS_TRIGGER_LEFT); btn(JOY_BUTTON_B, false); await frames(12); state("crouch and use"); await shot("5_book")
	for i in 5: await tap([JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP][mini(i % 3, 1)])
	state("in the list"); await tap(JOY_BUTTON_B); await frames(15); state("B closes it")
	await trig(JOY_AXIS_TRIGGER_RIGHT); state("RT with nothing")
	print("block still there: ", w.get_block(o.x + 8, 100, o.z + 6) == B.PLANKS)
	print("DONE"); quit()
