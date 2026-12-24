extends SceneTree
## dying for real: a fall, the Skyreach, things kept, a bedroll, a boss; mouse, keys, controller, small windows. PART = 1 or 2
var main; var ui; var game; var st
func frames(n: int) -> void:
	for i in n: await process_frame
func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	await frames(3)
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png")
func upto(what: String, f: Callable, ms := 60000) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > ms: print("TIMEOUT ", what); return false
		await process_frame
	return true
func playing() -> bool: return game.state == game.State.PLAYING
func shown() -> bool: return main.valley != null and main.valley.shown
func pad(b: int) -> void:
	for d in [true, false]:
		var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = d; e.pressure = 1.0 if d else 0.0; e.device = 0
		Input.parse_input_event(e); await frames(3)
	await frames(8)
func focus() -> String:
	var c = root.gui_get_focus_owner()
	return "nobody" if c == null else "%s \"%s\"" % [c.name, c.get("words") if c.get("words") != null else c.get("text")]
func outside(top: String) -> Array:
	var win := Rect2(Vector2.ZERO, Vector2(root.size)).grow(1); var out := []
	for c in ui.screens[top].find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or not (c is Label or c is Button) : continue
		if c is Label and c.text == "": continue
		var p = c.get_parent(); var scrolls := false
		while p != null and p != ui.screens[top]:
			if p is ScrollContainer: scrolls = true
			p = p.get_parent()
		if scrolls: continue
		var r: Rect2 = c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
		if not win.encloses(r): out.append("%s \"%s\" %s" % [c.name, String(c.get("text") if c.get("text") else c.get("words")).left(20), r])
	return out
const SIZES := [Vector2i(800, 600), Vector2i(640, 480), Vector2i(1024, 576), Vector2i(1280, 720), Vector2i(2560, 1080), Vector2i(600, 900)]
func key(k: int) -> void:
	for d in [true, false]:
		var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = d; Input.parse_input_event(e); await frames(3)
	await frames(6)
func click(at: Vector2) -> void:
	var m := InputEventMouseMotion.new(); m.position = at; m.global_position = at; m.relative = Vector2(4, 4); Input.parse_input_event(m); await frames(3)
	for d in [true, false]:
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = d; e.position = at; e.global_position = at; Input.parse_input_event(e); await frames(3)
	await frames(6)
func mid(c: Control) -> Vector2: return c.get_global_transform_with_canvas() * (c.size * 0.5)
func wait_s(s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000: await process_frame
func dead() -> bool: return game.state == game.State.DEAD
func words() -> String:
	var d = ui.death
	return "[%s] [%s] [%s] [%s] wake [%s]" % [d.life_label.text, d.cause_label.text, d.where_label.text, d.tip_label.text if d.tip_label.visible else "", d.respawn_button.sub]
func things() -> int:
	var n := 0
	for s in main.survival.inv.slots: n += 0 if s == null else int(s.count)
	return n
func start(name: String, keep: bool) -> void:
	var i: Dictionary = game.create_world(name, "4242", "survival", {"difficulty": "normal", "keep_inventory": keep})
	game.play_world(i); await upto("play", playing, 90000); main.mobs.spawning = false; await wait_s(1.5)
	main.survival.inv.add(3, 40); main.survival.inv.add(9, 12)
func sizes(tag: String, list := SIZES) -> void:
	for z in list:
		root.size = z; await frames(6)
		var o := outside("death"); print("  ", tag, " ", z, " outside the window: ", o if o.size() else "nothing")
	root.size = Vector2i(1280, 720); await frames(6)
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); st.hold_saves = true
	st.apply_preset("medium"); st.set_value("render_distance", 4); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	ui = main.ui; RenderingServer.render_loop_enabled = false
	if OS.get_environment("PART") == "1": await one()
	else: await two()
	print("DONE"); quit()
func one() -> void:
	await start("Hillside", false)
	var sv = main.survival; var p = main.player
	print("things before: ", things(), " spawn ", sv.spawn_point)
	p.position += Vector3(30, 40, 12); p.vel = Vector3.ZERO
	await upto("a real fall kills", dead, 30000)
	var fell: Vector3 = p.position
	# at once: a click and the A button and Enter meant for the fight
	var t0 := Time.get_ticks_msec()
	await key(KEY_ENTER); await click(mid(ui.death.respawn_button)); print("pressed after ", Time.get_ticks_msec() - t0, " ms: still dead ", dead())
	await shot("fall_early"); RenderingServer.render_loop_enabled = false
	await wait_s(2.2); print("FALL: ", words()); print("  things now ", things(), " focus ", focus(), " mouse shown ", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	await shot("fall"); RenderingServer.render_loop_enabled = false
	await key(KEY_ESCAPE); print("Escape: dead ", dead(), " screen ", ui.current_screen())
	await sizes("fall")
	await click(mid(ui.death.respawn_button)); await upto("up again", playing, 20000); await wait_s(0.5)
	print("mouse on Get back up: playing ", playing(), ", moved ", roundi(Vector2(p.position.x - fell.x, p.position.z - fell.z).length()), " blocks, health ", sv.health, " screen '", ui.current_screen(), "' mouse caught ", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, " blur ", ui.blur.is_visible_in_tree())
	# a boss, the longest words
	await wait_s(1.0); sv.damage(1000.0, "The Warden of the Mire drowned you in its light.", {"raw": true}); await wait_s(2.5)
	print("BOSS: ", words()); await sizes("boss")
	for z in [Vector2i(640, 480), Vector2i(600, 900)]:
		root.size = z; await frames(6); await shot("boss_%d" % z.x); RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280, 720); st.set_value("gui_scale", 1.5); await frames(8); print("  at 150%: ", outside("death")); await shot("boss_150"); RenderingServer.render_loop_enabled = false; st.set_value("gui_scale", 1.0); await frames(6)
	# leaving with the keys, then back into the same world
	var wid: String = game.world_info.id
	await key(KEY_DOWN); print("Down: focus ", focus()); await key(KEY_ENTER); await upto("title", func() -> bool: return game.state == game.State.MENU, 30000)
	print("Enter on Save and leave: screen ", ui.current_screen(), " blur ", ui.blur.is_visible_in_tree())
	await wait_s(1.0)
	for w in game.list_worlds():
		if w.id == wid: game.play_world(w)
	await upto("back in", func() -> bool: return playing() or dead(), 60000); await wait_s(1.0)
	print("the same world again: playing ", playing(), " health ", main.survival.health, " things ", things())
func two() -> void:
	await start("Kept", true)
	var sv = main.survival; var p = main.player
	await wait_s(0.5)
	# a bedroll of your own 9 blocks off
	var b := Vector3i(floori(p.position.x) + 9, 0, floori(p.position.z)); b.y = main.world.gen.surface_height(b.x, b.z) + 1
	main.world.set_block(b.x, b.y, b.z, main.world.get_script().get_script_constant_map().get("BED", 0) if false else load("res://world/blocks.gd").BED)
	main.world.set_block(b.x, b.y + 1, b.z, 0); main.world.set_block(b.x, b.y + 2, b.z, 0)
	sv.spawn_point = Vector3(b.x + 0.5, b.y + 1.0, b.z + 0.5); sv.bed_spawn = true
	var had := things()
	await pad(JOY_BUTTON_BACK) if false else await frames(1)
	sv.damage(1000.0, "The fire got the better of you.", {"raw": true}); await frames(4)
	await pad(JOY_BUTTON_A); await pad(JOY_BUTTON_A); print("A at once: still dead ", dead())
	await wait_s(2.5); print("KEPT: ", words(), " focus ", focus()); await shot("kept"); RenderingServer.render_loop_enabled = false
	await pad(JOY_BUTTON_B); print("B: dead ", dead(), " ", ui.current_screen()); await pad(JOY_BUTTON_START); print("Start: dead ", dead(), " ", ui.current_screen())
	await pad(JOY_BUTTON_DPAD_DOWN); print("Down: ", focus()); await pad(JOY_BUTTON_DPAD_DOWN); print("Down: ", focus()); await pad(JOY_BUTTON_DPAD_UP); print("Up: ", focus())
	if "Get back up" not in focus(): await pad(JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_A); await upto("up", playing, 20000); await wait_s(0.4)
	print("A: playing ", playing(), " at the bedroll ", p.position.distance_to(sv.spawn_point) < 1.5, " things ", things(), " of ", had)
	main.dims.travel("sky"); await wait_s(0.5); await upto("sky", func() -> bool: return main.dims.dim == "sky" and playing() and not main.dims.traveling, 90000); await wait_s(1.0)
	print("in ", main.dims.dim, " at ", p.position)
	p.position = Vector3(p.position.x + 300, 6, p.position.z + 300); p.vel = Vector3.ZERO
	await upto("a fall from the Skyreach", dead, 60000); await wait_s(2.5); print("SKY: ", words()); await shot("sky"); RenderingServer.render_loop_enabled = false; await sizes("sky")
	await pad(JOY_BUTTON_A); await upto("home", func() -> bool: return playing() and not main.dims.traveling, 90000); await wait_s(1.0)
	print("A: dim ", main.dims.dim, " playing ", playing(), " health ", sv.health, " from the bedroll ", snappedf(p.position.distance_to(sv.spawn_point), 0.1), " screen '", ui.current_screen(), "' things ", things())
	# not kept, in the Skyreach: what becomes of your things?
	game.world_info.rules.keep_inventory = false
	main.dims.travel("sky"); await wait_s(0.5); await upto("sky", func() -> bool: return main.dims.dim == "sky" and playing() and not main.dims.traveling, 90000); await wait_s(1.0)
	p.position = Vector3(p.position.x + 300, 6, p.position.z + 300); await upto("fall 2", dead, 60000); await wait_s(2.5); print("SKY, NOT KEPT: ", words(), " things ", things())
	await shot("sky_lost"); RenderingServer.render_loop_enabled = false
	await pad(JOY_BUTTON_DPAD_DOWN); await pad(JOY_BUTTON_A); await upto("title", func() -> bool: return game.state == game.State.MENU, 30000); print("Save and leave with A: ", ui.current_screen())
