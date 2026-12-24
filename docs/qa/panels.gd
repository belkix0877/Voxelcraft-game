extends SceneTree
## every panel in every window and GUI scale, with mouse and controller. PART = box (containers), menu, hud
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
const MORE := [Vector2i(1366, 768), Vector2i(1920, 1080)]
const SCALES := [0.75, 1.0, 1.25, 1.5]
var least := {}
func wait_s(s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000: await process_frame
func still(n: String) -> void:
	await shot(n); RenderingServer.render_loop_enabled = false
func rect(c: Control) -> Rect2: return c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
func size_to(z: Vector2i, k: float) -> void:
	root.size = z
	if float(st.get_value("gui_scale")) != k: st.set_value("gui_scale", k)
	await frames(5)
## what sticks out, what lies under the controller's prompts, and the smallest writing
func look(tag: String, s: Control, z: Vector2i, k: float) -> void:
	var win := Rect2(Vector2.ZERO, Vector2(root.size)).grow(1); var out := []; var small := 99.0; var small_at := ""
	var bar := Rect2()
	if ui.pad_bar != null and ui.pad_bar.is_visible_in_tree(): bar = rect(ui.pad_bar)
	for c in s.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or not (c is Label or c is BaseButton or c is LineEdit or c.get("style") == "slot"): continue
		if c is Label and c.text == "": continue
		var p = c.get_parent(); var scrolls := false
		while p != null and p != s:
			if p is ScrollContainer: scrolls = true
			p = p.get_parent()
		var r := rect(c); var word := String(c.get("text") if c.get("text") else c.name).left(18)
		if c is Label or c is Button:
			var px: float = c.get_theme_font_size("font_size") * c.get_global_transform_with_canvas().get_scale().y
			if px < small: small = px; small_at = word
		if scrolls: continue
		if not win.encloses(r): out.append("%s %d,%d %dx%d" % [word, r.position.x, r.position.y, r.size.x, r.size.y])
		elif bar.size.x > 0 and c is BaseButton and bar.intersects(r.grow(-2)): out.append("UNDER THE PROMPTS " + word)
	if out.size(): print("  OUT ", tag, " ", z, " ", int(k * 100), "%: ", out.size(), " ", out.slice(0, 4))
	if small < least.get(tag, [99.0])[0]: least[tag] = [small, "%s %d%% \"%s\"" % [z, int(k * 100), small_at]]
func all_sizes(tag: String, s: Callable) -> void:
	for k in SCALES:
		for z in SIZES + MORE:
			await size_to(z, k); look(tag, s.call(), z, k)
	await size_to(Vector2i(1280, 720), 1.0)
## can the D-pad get to everything from where the screen starts?
func reach(tag: String, s: Control) -> void:
	await frames(4)
	var at = root.gui_get_focus_owner()
	if at == null: print("  PAD ", tag, ": NOTHING HAS THE FOCUS"); return
	var seen := {at: true}; var todo := [at]
	while todo.size():
		var c: Control = todo.pop_back()
		for side in 4:
			var n: Control = c.find_valid_focus_neighbor(side)
			if n != null and not seen.has(n): seen[n] = true; todo.append(n)
	var lost := []; var all := 0
	for c in s.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled) and not c is ScrollContainer:
			all += 1
			if not seen.has(c): lost.append(String(c.get("text") if c.get("text") else c.name).left(20))
	print("  PAD ", tag, ": starts on ", focus(), ", ", all - lost.size(), " of ", all, " reached", " LOST " + str(lost) if lost.size() else "")
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); st.hold_saves = true
	st.apply_preset("medium"); st.set_value("render_distance", 3); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false)
	var now := int(Time.get_unix_time_from_system())
	for w in [["A very long name for a world, longer than it fits", 143, 45000.0], ["Second home", 3, 700.0], ["Test", 1, 0.0]]:
		var i: Dictionary = game.create_world(w[0], "77", "survival", {"difficulty": "hard"}); i.day = w[1]; i.played = w[2]; i.last_played = now - w[1] * 7000; game.save_info(i)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	ui = main.ui; RenderingServer.render_loop_enabled = false
	var part := OS.get_environment("PART")
	if part == "menu": await title_side()
	game.play_world(game.create_world("Panels", "4242", "survival", {"difficulty": "easy"})); await upto("play", playing, 90000); main.mobs.spawning = false; await wait_s(1.0)
	main.time_of_day = 0.4
	if part == "box": await boxes()
	elif part == "menu": await menus()
	else: await hud()
	print("SMALLEST WRITING (pixels):"); for t in least: print("  ", t, " %.1f at " % least[t][0], least[t][1])
	print("DONE"); quit()
func title_side() -> void:
	await upto("valley", shown); await pad(JOY_BUTTON_DPAD_DOWN)
	for id in ["title", "worlds", "create", "settings"]:
		if id != "title": ui.push_screen(id)
		await frames(20); print("MENU ", id); await still("menu_" + id); await reach("menu_" + id, ui.screens[id])
		await all_sizes("menu_" + id, func(): return ui.screens[id])
		if id == "create":
			for z in [Vector2i(1024, 400), Vector2i(900, 480)]: await size_to(z, 1.0); look("menu_create", ui.screens[id], z, 1.0); await still("menu_create_%d" % z.y)
			await size_to(Vector2i(1280, 720), 1.0)
		if id != "title": ui.back(); await frames(10)
func menus() -> void:
	game.set_state(game.State.PAUSED); await frames(10); await pad(JOY_BUTTON_DPAD_DOWN); print("PAUSE"); await still("pause"); await reach("pause", ui.screens.pause); await all_sizes("pause", func(): return ui.screens.pause)
	ui.push_screen("settings"); await frames(10)
	var n: int = ui.settings.tabs.tab_count if ui.settings.tabs.get("tab_count") != null else ui.settings.pages.size()
	for i in n:
		await frames(6); print("SETTINGS tab ", i, " ", ui.settings.tabs.current_tab); await still("settings_%d" % i); await reach("settings_%d" % i, ui.settings); await all_sizes("settings_%d" % i, func(): return ui.settings)
		await pad(JOY_BUTTON_RIGHT_SHOULDER)
	ui.back(); await frames(5)
	ui.confirm("Delete \"A very long name for a world, longer than it fits\"?\nEverything you built there goes with it, and it can't be brought back.", "Delete", func(): pass, true); await frames(6); print("QUESTION"); await still("question"); await reach("question", ui.modal); await all_sizes("question", func(): return ui.modal); await pad(JOY_BUTTON_B)
	game.set_state(game.State.PLAYING); await frames(6)
	ui.open_journal({"journal": main.journal}); await frames(8)
	for i in 6:
		print("JOURNAL ", i); await still("journal_%d" % i); await reach("journal_%d" % i, ui.journal_screen); if i in [0, 3]: await all_sizes("journal_%d" % i, func(): return ui.journal_screen)
		await pad(JOY_BUTTON_RIGHT_SHOULDER)
	ui.close_journal(); await frames(5)
	ui.open_map({"nav": main.nav}); await frames(8); print("MAP"); await still("map"); await all_sizes("map", func(): return ui.map_screen); ui.close_map(); await frames(5)
	var m = main.mobs.spawn("mossling", main.player.position + Vector3(2, 0, 0)); await frames(3)
	for card in [false, true]:
		ui.open_pet_name({"mob": m, "inv": main.inventory}, card); await frames(8); print("MOSSLING card ", card); await still("pet_%s" % card); await reach("pet_%s" % card, ui.pet_name_screen); await all_sizes("pet_%s" % card, func(): return ui.pet_name_screen); ui.close_pet_name(); await frames(5)
func boxes() -> void:
	var inv = main.inventory; var x := 0
	for id in [3, 4, 9, 8, 11, 12, 13, 14, 38, 71, 73, 47, 20, 22, 5, 10, 16, 17, 28, 60]: inv.add(id, 5 + x); x += 3
	for k in ["IRON_PICKAXE", "DIAMOND_SWORD", "COAL", "BREAD", "OBSIDIAN"]:
		if load("res://autoload/data.gd") and root.get_node("Data").item_ids.has(k): inv.add(int(root.get_node("Data").item_ids[k]), 1)
	inv.changed()
	var v = main.mobs.spawn("villager", main.player.position + Vector3(2, 0, 0)); await frames(3)
	var trade: Dictionary = main.mobs.interact(v, main.player.position); print("trade gives ", trade.keys())
	var full := []; for i in 27: full.append({"id": 3 + i, "count": i + 1})
	var list := [["inventory", false, {}], ["inventory", true, {}], ["table", false, {}], ["furnace", false, main.block_entities.furnace_at(Vector3i(0, 60, 0))], ["chest", false, {"slots": full}], ["gunsmith", false, {}], ["trade", false, trade.get("data", {})]]
	for e in list:
		var tag := String(e[0]) + ("_creative" if e[1] else "")
		ui.open_container({"kind": e[0], "inv": inv, "creative": e[1], "data": e[2]}); await frames(8); print("BOX ", tag)
		var c = ui.container
		# the mouse over the third slot: rim and note
		var m := InputEventMouseMotion.new(); m.position = rect(c.slot_views[c.slot_views.size() - 8]).get_center(); m.global_position = m.position; m.relative = Vector2(9, 9); Input.parse_input_event(m); await frames(6)
		await still(tag + "_mouse"); await all_sizes(tag, func(): return ui.container)
		if c.book_button != null and is_instance_valid(c.book_button) and c.book_button.is_visible_in_tree():
			c.set_book_open(true); await frames(5); await still(tag + "_book"); await all_sizes(tag + "_book", func(): return ui.container); c.set_book_open(false)
		await pad(JOY_BUTTON_DPAD_RIGHT); await pad(JOY_BUTTON_DPAD_DOWN); await still(tag + "_pad")
		var at: Vector2 = c.vcursor.pos; var on = c.view_at_mouse(); var seen := {}
		# D-pad: sweep and count the targets it lands on
		for turn in 14:
			for go in ([JOY_BUTTON_DPAD_RIGHT] if turn % 2 == 0 else [JOY_BUTTON_DPAD_LEFT]):
				for i in 9:
					for d in [true, false]:
						var ev := InputEventJoypadButton.new(); ev.button_index = go; ev.pressed = d; Input.parse_input_event(ev); await frames(2)
					seen[c.vcursor.pos.round()] = true
			for d in [true, false]:
				var ev := InputEventJoypadButton.new(); ev.button_index = JOY_BUTTON_DPAD_UP if turn < 7 else JOY_BUTTON_DPAD_DOWN; ev.pressed = d; Input.parse_input_event(ev); await frames(2)
			seen[c.vcursor.pos.round()] = true
		print("  pointer at ", at, " on a slot ", on != null, ", D-pad stood in ", seen.size(), " places of ", c.cursor_targets().size())
		await all_sizes(tag + "_withpad", func(): return ui.container)
		await pad(JOY_BUTTON_B); print("  B closes: ", playing())
		if not playing(): ui.close_container(); await frames(4)
func hud() -> void:
	var sv = main.survival; var inv = main.inventory; var p = main.player
	for id in [3, 11, 14, 38, 9, 47]: inv.add(id, 12)
	await frames(4); print("HUD boxes: vitals ", rect(ui.hud.find_child("Vitals", true, false)))
	await all_sizes("hud", func(): return ui.hud)
	for z in [Vector2i(640, 480), Vector2i(600, 900), Vector2i(1280, 720)]:
		for k in SCALES:
			await size_to(z, k); var r := rect(ui.hud.find_child("Vitals", true, false))
			if not Rect2(Vector2.ZERO, Vector2(root.size)).encloses(r): print("  OUT bars ", z, " ", k, " ", r)
	await size_to(Vector2i(1280, 720), 1.0)
	RenderingServer.render_loop_enabled = true; await wait_s(1.0); root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/hud_full.png")
	sv.hunger = 13.0; sv.damage(7.0, "test", {"raw": true})
	for i in 5:
		await wait_s(0.02 if i == 0 else 0.25); root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/hud_hit%d.png" % i)
	for a in [[int(root.get_node("Data").item_ids.get("IRON_HELMET", 0)), 0], [int(root.get_node("Data").item_ids.get("IRON_CHESTPLATE", 0)), 1]]:
		if a[0] > 0: inv.armor[a[1]] = {"id": a[0], "count": 1}
	inv.changed(); sv.air = 4.0; sv._fire_t = 3.0; sv.send_vitals(true); await frames(2); root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/hud_fire_air.png")
	sv._fire_t = 0.0; sv.health = 3.0; sv.send_vitals(true); await wait_s(0.6); root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/hud_low.png")
	# under water for real
	var b := Vector3i(p.position.floor())
	for y in 4:
		for dx in range(-3, 4):
			for dz in range(-3, 4): main.world.set_block(b.x + dx, b.y + y, b.z + dz, load("res://world/blocks.gd").WATER)
	sv.health = 12.0; await wait_s(3.0); print("under water: head in it ", p.head_in_water, " air ", sv.air, " of ", sv.max_air()); root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/hud_water.png")
	# every item on a slot's colour
	RenderingServer.render_loop_enabled = false
