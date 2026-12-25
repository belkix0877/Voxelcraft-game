extends RefCounted
## UI: theme, screens following Game.state, world list / create flows, loading, HUD events,
## Escape navigation, settings tabs, key capture, presets and GUI scale.

var tree: SceneTree
var ui
var saved_settings := {}
var made_worlds: Array[String] = []

func setup(t: SceneTree) -> void:
	tree = t
	saved_settings = Settings.values.duplicate(true)
	_goto(Game.State.MENU)
	ui = load("res://ui/ui_root.gd").new()
	tree.root.add_child(ui)
	await _frames(2)

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

## walk the state machine to `to` along allowed moves
func _goto(to: int) -> void:
	if Game.state == to:
		return
	if Game.state != Game.State.MENU:
		Game.set_state(Game.State.MENU)
	if to == Game.State.MENU:
		return
	Game.set_state(Game.State.LOADING)
	if to == Game.State.LOADING:
		return
	Game.set_state(Game.State.PLAYING)
	if to != Game.State.PLAYING:
		Game.set_state(to)

func _only_visible(id: String) -> String:
	for k in ui.screens:
		var vis: bool = (ui.screens[k] as Control).visible
		if vis != (k == id):
			return "screen %s visible=%s (expected only %s)" % [k, vis, id]
	return ""

func _esc() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.physical_keycode = KEY_ESCAPE
	e.pressed = true
	ui._input(e)

func test_theme() -> String:
	var t: Theme = load("res://ui/theme.gd").build()
	for v in ["PrimaryButton", "DangerButton", "HudLabel", "InsetPanel", "HeadingLabel"]:
		if not t.get_type_variation_list("Button").has(v) and t.get_type_variation_base(v) == &"":
			return "missing variation " + v
	if not t.has_stylebox("normal", "PrimaryButton") or not t.has_stylebox("panel", "PanelContainer"):
		return "missing styleboxes"
	if not t.has_icon("checked", "CheckButton") or not t.has_icon("grabber", "HSlider"):
		return "missing icons"
	return ""

func test_title_on_menu() -> String:
	if ui.current_screen() != "title": return "menu shows %s" % ui.current_screen()
	var e := _only_visible("title")
	if e != "": return e
	if not ui.backdrop.visible: return "no backdrop on title"
	if ui.hud.visible: return "HUD visible on menu"
	if not ui.screens.title.find_child("Version", true, false).text.contains(String(ProjectSettings.get_setting("application/config/version"))):
		return "version label"
	return ""

func test_world_list_and_delete() -> String:
	var info: Dictionary = Game.create_world("UI Test World", "123", "survival")
	made_worlds.append(String(info.id))
	ui.push_screen("worlds")
	var e := _only_visible("worlds")
	if e != "": return e
	var found := -1
	for i in ui.worlds.size():
		if String((ui.worlds[i] as Dictionary).get("id", "")) == String(info.id):
			found = i
	if found < 0: return "new world not listed"
	if ui.world_list.get_child_count() != ui.worlds.size(): return "row count"
	ui.select_world(found)
	if ui.btn_play.disabled: return "play disabled with a selection"
	ui._ask_delete()
	if not ui.is_modal_open(): return "no delete confirm"
	_esc()
	if ui.is_modal_open(): return "escape did not close confirm"
	if not DirAccess.dir_exists_absolute("user://worlds/" + String(info.id)): return "cancel deleted the world"
	ui.select_world(found)
	ui._ask_delete()
	ui._modal_answer(true)
	if DirAccess.dir_exists_absolute("user://worlds/" + String(info.id)): return "world not deleted"
	for w in ui.worlds:
		if String((w as Dictionary).get("id", "")) == String(info.id): return "deleted world still listed"
	_esc()
	if ui.current_screen() != "title": return "escape from worlds -> %s" % ui.current_screen()
	return ""

func test_create_world_flow() -> String:
	var got := []
	var fn := func(d: Dictionary) -> void: got.append(d.info)
	Events.on("play_world", fn)
	ui.push_screen("worlds")
	ui.push_screen("create")
	var e := _only_visible("create")
	if e != "": return e
	if String(ui.create_name.text).length() < 5: return "default name '%s'" % ui.create_name.text
	ui.create_name.text = "UI Created"
	ui.create_seed.text = "hello"
	ui.mode_buttons.creative.emit_signal("pressed")
	if ui.create_mode != "creative": return "mode toggle"
	ui.create_world()
	Events.off("play_world", fn)
	if got.size() != 1: return "play_world emitted %d times" % got.size()
	var info: Dictionary = got[0]
	made_worlds.append(String(info.id))
	if info.name != "UI Created" or info.mode != "creative" or int(info.seed) != "hello".hash(): return "bad world %s" % [info]
	Game.delete_world(String(info.id))
	_esc()
	_esc()
	return "" if ui.current_screen() == "title" else "back chain ended on %s" % ui.current_screen()

## the valley's camera takes a second to glide out: a second click then must not make or open another world (its land
## would be saved into the wrong folder)
func test_a_second_click_on_the_way_in_opens_nothing_else() -> String:
	_goto(Game.State.LOADING)       # (nothing on its way from an earlier test)
	_goto(Game.State.MENU)
	var asked := []
	var fn := func(d: Dictionary) -> void: asked.append(String(d.info.name))
	Events.on("play_world", fn)
	ui.push_screen("create")
	ui.create_name.text = "First of two"
	ui.create_go.pressed.emit()
	var first := String(Game.world_info.get("id", ""))
	ui.create_name.text = "Second of two"
	ui.create_go.pressed.emit()
	var second := Game.create_world("Third", "5", "survival")
	Game.play_world(second)
	Events.off("play_world", fn)
	var now := String(Game.world_info.get("id", ""))
	var made: Array = Game.list_worlds().filter(func(w: Dictionary) -> bool: return w.name in ["First of two", "Second of two"])
	for w in made: Game.delete_world(String(w.id))
	Game.delete_world(String(second.id))
	_goto(Game.State.LOADING)
	_goto(Game.State.MENU)
	Game.play_world({"id": "again", "name": "again"})      # back in the menu, worlds open as before
	var again := String(Game.world_info.id) == "again"
	Game.delete_world("again")
	_goto(Game.State.LOADING)
	_goto(Game.State.MENU)
	if asked != ["First of two"]: return "asked to open %s" % [asked]
	if made.size() != 1: return "%d worlds made" % made.size()
	if now != first: return "the first world's land would be saved as another's"
	return "" if again else "no world can be opened after coming back"

func test_loading_screen() -> String:
	Game.world_info = {"name": "Loady"}
	_goto(Game.State.LOADING)
	var e := _only_visible("loading")
	if e != "": return e
	Events.emit_event("loading_progress", {"done": 20, "total": 40, "text": ""})
	if absf(ui.load_bar.value - 50.0) > 0.01: return "bar at %s" % ui.load_bar.value
	if not String(ui.load_text.text).contains("20"): return "text '%s'" % ui.load_text.text
	Events.emit_event("loading_progress", {"done": 40, "total": 40, "text": "Almost there"})
	if ui.load_text.text != "Almost there": return "custom text"
	return ""

func test_hud_events() -> String:
	_goto(Game.State.PLAYING)
	if ui.current_screen() != "": return "screen open while playing: " + ui.current_screen()
	if not ui.hud.visible: return "HUD hidden while playing"
	if ui.backdrop.visible: return "backdrop while playing"
	var slots := []
	for i in 9:
		slots.append({"id": 0, "count": 0})
	slots[0] = {"id": 1, "count": 64}
	slots[3] = {"id": 100, "count": 1}
	Events.emit_event("hud_hotbar", {"slots": slots, "selected": 3})
	if ui.hud.slot_icons[0].item_id != 1 or ui.hud.slot_counts[0].text != "64": return "slot 0"
	if ui.hud.slot_counts[3].text != "": return "count shown for 1"
	if ui.hud.item_name.text != Data.name_of(100): return "item name '%s'" % ui.hud.item_name.text
	Events.emit_event("hud_hotbar", {"slots": slots, "selected": 0})
	if ui.hud.item_name.text != Data.name_of(1): return "name after reselect"
	if not ui.hud.slot_nodes[0].selected or ui.hud.slot_nodes[3].selected: return "selection highlight"
	Events.emit_event("hud_debug", {"visible": true, "text": "XYZ 1 2 3"})
	if not ui.hud.debug_panel.visible or ui.hud.debug_label.text != "XYZ 1 2 3": return "debug panel"
	Events.emit_event("hud_debug", {"visible": false})
	if ui.hud.debug_panel.visible: return "debug panel not hidden"
	Settings.set_value("show_coords", true)
	Events.emit_event("hud_info", {"coords": "1, 2, 3", "world": "Testland", "day": 4})
	if not ui.hud.coords_label.visible or ui.hud.coords_label.text != "1, 2, 3": return "coords"
	Settings.set_value("show_coords", false)
	if ui.hud.coords_label.visible: return "coords not hidden"
	Settings.set_value("show_fps", true)
	if not ui.hud.fps_label.visible or not String(ui.hud.fps_label.text).ends_with("FPS"): return "fps"
	Settings.set_value("show_fps", false)
	Events.emit_event("toast", {"text": "Hello"})
	Events.emit_event("toast", {"text": "Warn", "kind": "warn", "icon": 7})
	if ui.hud.toasts.get_child_count() < 2: return "toasts"
	Events.emit_event("hud_hidden", {"hidden": true})
	if ui.hud.visible: return "hud_hidden ignored"
	Events.emit_event("hud_hidden", {"hidden": false})
	if not ui.hud.visible: return "hud not restored"
	await _frames(2)
	return ""

func test_escape_and_pause() -> String:
	_goto(Game.State.PLAYING)
	_esc()
	if Game.state != Game.State.PAUSED: return "escape did not pause"
	var e := _only_visible("pause")
	if e != "": return e
	if ui.pause_name.text != "Testland" or not String(ui.pause_info.text).contains("Day 4"):
		return "pause info '%s'" % ui.pause_info.text
	ui.open_settings()
	e = _only_visible("settings")
	if e != "": return e
	_esc()
	if Game.state != Game.State.PAUSED or ui.current_screen() != "pause": return "escape from settings"
	_esc()
	if Game.state != Game.State.PLAYING: return "escape did not resume"
	if ui.hud.visible == false: return "HUD after resume"
	Game.set_state(Game.State.INVENTORY)
	if not ui.hud.visible: return "HUD hidden in inventory"
	_esc()
	if Game.state != Game.State.PLAYING: return "escape from inventory"
	Game.set_state(Game.State.PAUSED)
	ui.screens.pause.find_child("Resume", true, false).emit_signal("pressed")
	if Game.state != Game.State.PLAYING: return "resume button"
	var quit := []
	var fn := func(_d: Dictionary) -> void: quit.append(true)
	Events.on("quit_to_menu", fn)
	Game.set_state(Game.State.PAUSED)
	ui.screens.pause.find_child("SaveQuit", true, false).emit_signal("pressed")
	Events.off("quit_to_menu", fn)
	if quit.size() != 1: return "save and quit did not ask to quit"
	_goto(Game.State.MENU)
	return "" if ui.current_screen() == "title" else "menu after quit shows %s" % ui.current_screen()

func test_settings_tabs_and_controls() -> String:
	_goto(Game.State.MENU)
	ui.open_settings()
	var s = ui.settings
	for i in 4:
		s.select_tab(i)
		await _frames(1)
		for p in 4:
			if (s.pages[p] as Control).visible != (p == i): return "tab %d page %d" % [i, p]
	var glow: CheckButton = s.find_child("glow", true, false)
	var before := bool(Settings.get_value("glow"))
	glow.button_pressed = not before
	if bool(Settings.get_value("glow")) == before: return "glow switch did not write"
	var rd: HSlider = s.find_child("render_distance", true, false)
	rd.value = 14
	if int(Settings.get_value("render_distance")) != 14: return "render distance slider"
	if typeof(Settings.get_value("render_distance")) != TYPE_INT: return "render distance not int"
	var preset: OptionButton = s.find_child("preset", true, false)
	if String(Settings.get_value("preset")) != "custom": return "preset not custom after edit"
	if preset.get_item_metadata(preset.selected) != "custom": return "preset option not synced"
	for i in preset.item_count:
		if preset.get_item_metadata(i) == "high":
			preset.select(i)
			preset.item_selected.emit(i)
	if int(Settings.get_value("render_distance")) != 12: return "high preset not applied"
	if int(rd.value) != 12: return "slider not refreshed after preset"
	var api: OptionButton = s.find_child("graphics_api", true, false)
	if api.item_count != Settings.api_choices().size(): return "api choices"
	if not String(s.api_note.text).contains(Settings.current_api_name()): return "api note"
	var master: HSlider = s.find_child("master", true, false)
	master.value = 33
	if int(Settings.get_value("master")) != 33: return "master volume"
	_esc()
	return "" if ui.current_screen() == "title" else "settings back -> %s" % ui.current_screen()

func test_key_capture() -> String:
	ui.open_settings()
	var s = ui.settings
	s.select_tab(1)
	var b: Button = s.key_buttons["jump"]
	b.emit_signal("pressed")
	if not s.is_capturing(): return "not capturing"
	var k := InputEventKey.new()
	k.physical_keycode = KEY_J
	k.keycode = KEY_J
	k.pressed = true
	ui._input(k)
	if s.is_capturing(): return "still capturing"
	if Settings.key_for("jump") != "J": return "jump bound to %s" % Settings.key_for("jump")
	if b.text != "J": return "button shows %s" % b.text
	s.start_capture("pick")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	ui._input(wheel)
	if not s.is_capturing(): return "wheel bound"
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_XBUTTON1
	m.pressed = true
	ui._input(m)
	if Settings.key_for("pick") != "mouse:%d" % MOUSE_BUTTON_XBUTTON1: return "pick bound to %s" % Settings.key_for("pick")
	s.start_capture("drop")
	_esc()
	if s.is_capturing() or Settings.key_for("drop") != "Q": return "escape did not cancel capture"
	if ui.current_screen() != "settings": return "escape during capture left settings"
	s.find_child("reset_keys", true, false).emit_signal("pressed")
	if Settings.key_for("jump") != "Space": return "reset keys"
	ui.back()
	return ""

## with a controller, a short window keeps the world list and the new world's panel clear of the prompts at the bottom
func test_short_windows_keep_the_prompts_free() -> String:
	var was := Pad.active
	var err := ""
	for size: Vector2 in [Vector2(640, 480), Vector2(800, 600), Vector2(853, 480), Vector2(1280, 720)]:
		for id: String in ["worlds", "create"]:
			_goto(Game.State.MENU)
			ui.push_screen(id)
			for on: bool in [true, false]:
				Pad.active = on
				ui.root.size = size          # (a headless window is 64 by 64)
				ui._update_pad_bar(true)
				await _frames(3)
				var p: Control = ui.worlds_panel if id == "worlds" else ui.create_panel
				var r := p.get_global_rect()
				var bar: float = ui.pad_bar.position.y if on else size.y
				if r.position.y < 0.0 or r.end.y > bar: err = "%s at %s goes from %d to %d of %d" % [id, size, r.position.y, r.end.y, bar]
				if not on and absf(r.get_center().y - size.y * 0.5) > 2.0: err = "%s at %s isn't back in the middle" % [id, size]
	Pad.active = was
	ui._layout()
	ui._update_pad_bar(true)
	_goto(Game.State.MENU)
	return err

func test_gui_scale() -> String:
	Settings.set_value("gui_scale", 1.5)
	if absf(ui.scale.x - 1.5) > 0.001: return "scale %s" % ui.scale
	var vp: Vector2 = tree.root.get_visible_rect().size
	if (ui.root.size - vp / 1.5).length() > 1.0: return "root size %s" % ui.root.size
	Settings.set_value("gui_scale", 1.0)
	if absf(ui.scale.x - 1.0) > 0.001: return "scale not restored"
	return ""

## however small the window or big the interface, settings and the hotbar have the room they need
func test_the_interface_shrinks_to_fit_small_windows() -> String:
	for window: Vector2 in [Vector2(640, 480), Vector2(800, 600), Vector2(1024, 576), Vector2(1280, 720), Vector2(600, 900)]:
		for want: float in [0.75, 1.0, 1.25, 1.5]:
			var k: float = ui.fitting_scale(want, window)
			if k > want: return "grew"
			var room := window / k
			if room.x < ui.ROOM.x - 0.1 or room.y < ui.ROOM.y - 0.1: return "%s at %s leaves %s" % [window, want, room]
	ui.push_screen("settings")
	await _frames(2)
	var err := ""
	for i in 4:
		ui.settings.select_tab(i)
		var last: Control = ui.settings.last_focusable(ui.settings.pages[i])
		if last == null or last.find_valid_focus_neighbor(SIDE_BOTTOM) != ui.settings.done: err = "tab %d doesn't lead to Done" % i
	ui.settings.panel.custom_minimum_size = Vector2.ZERO
	var need: Vector2 = ui.settings.panel.get_combined_minimum_size()
	if need.x + 32.0 > ui.ROOM.x: err = "settings need %s" % need
	ui._layout()
	ui.back()
	return err

## the smallest window at the largest interface: 746 x 420 points is what's left of 960 x 540
func test_nothing_runs_off_a_small_window() -> String:
	var whole: Vector2 = ui.root.size
	ui.root.size = Vector2(746, 420)
	ui.death.set_info("The Mire Warden dragged you off your ledge.", Vector3i(-1234, 62, -4321), false, true, "Where you first arrived, back in the Overworld, 1234 blocks away")
	ui.death.set_tip("The Mire Warden dragged you off your ledge.")
	ui.death.set_life("The Long Meadow by Otterford  ·  Day 123")
	ui.title_continue.visible = true
	ui.title_continue.sub = "The Long Meadow by Otterford  ·  Day 123  ·  Survival"
	ui.pause_name.text = "The Long Meadow by the Sea near Otterford"
	ui._fit_pause_name()
	var bad := ""
	for id: String in ["title", "pause", "death"]:
		ui.show_screen(id)
		await _frames(4)
		var col: Control = {"title": ui.title_column, "pause": ui.pause_column, "death": ui.death.content}[id]
		for c: Control in col.get_children():
			if not c.is_visible_in_tree(): continue
			var top := col.position.y + c.position.y * col.scale.y
			var end := top + c.size.y * col.scale.y
			if bad == "" and (top < 0.0 or end > 420.0 - 30.0): bad = "%s: %s from %d to %d" % [id, c.name, top, end]
			if bad == "" and c is Button and String(c.sub) != "":
				var wide: float = c.get_theme_font("font", "Label").get_string_size(c.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				if wide > c.size.x - 36.0: bad = "%s: \"%s\" is cut off" % [id, c.sub]
	var l: Label = ui.pause_name
	if bad == "" and l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x > 564.0: bad = "the world's name is cut off"
	ui.root.size = whole
	ui._layout()
	_goto(Game.State.MENU)
	ui.show_screen("title")
	return bad

## a message stays as long as it takes to read, and a stack of them never goes up behind the minimap
func test_messages_can_be_read() -> String:
	if ui.hud.reading_time("Inventory full") > 3.0: return "two words stay for %.1f s" % ui.hud.reading_time("Inventory full")
	var long := "The builder of Goldenstead will see to what you've pegged out there: put a chest beside it with what it takes."
	if ui.hud.reading_time(long) < 5.0: return "%d letters are gone after %.1f s" % [long.length(), ui.hud.reading_time(long)]
	_goto(Game.State.PLAYING)
	var whole: Vector2 = ui.root.size
	ui.root.size = Vector2(746, 420)
	ui.hud.minimap.set_process(false)      # (without a world it would hide again)
	ui.hud.minimap.visible = true
	await _frames(2)
	for i in 5: ui.hud.toast({"text": "%d. %s" % [i, long]})
	await _frames(5)
	var top: float = ui.hud.toasts.position.y
	var n: int = ui.hud.toasts.get_child_count()
	var last: String = ui.hud.toasts.get_child(n - 1).get_meta("label").text if n > 0 else ""
	for c in ui.hud.toasts.get_children(): c.free()
	ui.hud.minimap.set_process(true)
	ui.root.size = whole
	ui._layout()
	_goto(Game.State.MENU)
	if not last.begins_with("4."): return "the newest is gone"
	return "" if n > 0 and top >= ui.hud.minimap.bottom() else "%d messages, up to %d behind the map that ends at %d" % [n, top, ui.hud.minimap.bottom()]

func test_zz_cleanup() -> String:
	for id in made_worlds:
		Game.delete_world(id)
	_goto(Game.State.MENU)
	Game.world_info = {}
	Game.opening = false
	ui.queue_free()
	await _frames(1)
	Settings.values = saved_settings.duplicate(true)
	Settings.save_settings()
	Settings.apply_input_map()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return "" if Game.state == Game.State.MENU else "state not reset"
