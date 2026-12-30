extends RefCounted
## Controllers: layout detection, glyphs, stick shaping, the input map, triggers as buttons, switching
## between the pad and the keyboard (prompts, mouse cursor, focus styles), menu focus navigation, settings
## (controller section, rebinding, persistence), the inventory's virtual cursor, vibration and unplugging.
## Pad events are fed through Input.parse_input_event (device 0), as a real pad's would be.

const Prompts := preload("res://ui/prompts.gd")
const PadGlyphs := preload("res://ui/pad_glyphs.gd")
const SlotView := preload("res://ui/slot_view.gd")

var tree: SceneTree
var ui
var saved_settings := {}
var _changes: Array = []
var _on_change := func(d: Dictionary) -> void: _changes.append(d)

func setup(t: SceneTree) -> void:
	tree = t
	saved_settings = Settings.values.duplicate(true)
	Events.on("input_device_changed", _on_change)
	_goto(Game.State.MENU)
	ui = load("res://ui/ui_root.gd").new()
	tree.root.add_child(ui)
	await _frames(2)

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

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

static func button(b: int, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = b as JoyButton
	e.pressed = pressed
	Input.parse_input_event(e)

static func axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = a as JoyAxis
	e.axis_value = v
	Input.parse_input_event(e)

func _tap(b: int) -> void:
	button(b, true)
	await _frames(2)
	button(b, false)
	await _frames(2)

func _key(code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code as Key
	e.physical_keycode = code as Key
	e.pressed = true
	Input.parse_input_event(e)
	var r := InputEventKey.new()
	r.keycode = code as Key
	r.physical_keycode = code as Key
	r.pressed = false
	Input.parse_input_event(r)
	await _frames(2)

func _use_pad() -> void:
	# a stick nudge past the deadzone (no button: nothing on screen reacts to it)
	axis(JOY_AXIS_RIGHT_X, 0.9)
	await _frames(2)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	await _frames(2)

func _focus() -> Control:
	return tree.root.get_viewport().gui_get_focus_owner()

func test_family_detection() -> String:
	var cases := {"Xbox Series Controller": "xbox", "XInput Controller": "xbox", "Xbox Wireless Controller": "xbox",
		"PS4 Controller": "ps", "DualSense Wireless Controller": "ps", "Wireless Controller": "ps", "Sony PLAYSTATION(R)3 Controller": "ps",
		"Nintendo Switch Pro Controller": "nintendo", "Pro Controller": "nintendo", "Joy-Con (L/R)": "nintendo", "Generic USB Joystick": "xbox"}
	for n in cases:
		var got := Pad.detect_family(String(n))
		if got != cases[n]:
			return "%s detected as %s, expected %s" % [n, got, cases[n]]
	return ""

func test_glyphs_and_names() -> String:
	for fam in ["xbox", "ps", "nintendo"]:
		for a in Settings.PAD_ACTIONS:
			var t := PadGlyphs.texture_for(String(a[2]), fam, 2)
			if t == null or t.get_width() < 20 or t.get_height() < 20:
				return "no glyph for %s (%s)" % [a[2], fam]
		for b in ["ls", "rs", "joy:6", "joy:4", "mouse:1", "mouse:2", "mouse:3"]:
			if PadGlyphs.texture_for(b, fam, 2) == null:
				return "no glyph for %s (%s)" % [b, fam]
	var names := {"xbox": ["A", "B", "X", "Y", "RT", "LB"], "ps": ["Cross", "Circle", "Square", "Triangle", "R2", "L1"], "nintendo": ["B", "A", "Y", "X", "ZR", "L"]}
	for fam in names:
		var want: Array = names[fam]
		var got := [PadGlyphs.button_name(0, fam), PadGlyphs.button_name(1, fam), PadGlyphs.button_name(2, fam), PadGlyphs.button_name(3, fam),
			PadGlyphs.button_name(PadGlyphs.BTN_RT, fam), PadGlyphs.button_name(9, fam)]
		if got != want:
			return "%s names %s, expected %s" % [fam, got, want]
	# glyphs for different layouts differ (PlayStation shapes vs letters)
	var xa := PadGlyphs.texture_for("joy:0", "xbox", 1).get_image()
	var pa := PadGlyphs.texture_for("joy:0", "ps", 1).get_image()
	if xa.get_data() == pa.get_data():
		return "Xbox A and PlayStation Cross look the same"
	return ""

func test_stick_shape() -> String:
	if Pad.shape(Vector2(0.1, 0.05), 0.15, 1.8) != Vector2.ZERO:
		return "inside the deadzone should be zero"
	var full := Pad.shape(Vector2(0.99, 0.0), 0.15, 1.8)
	if absf(full.length() - 1.0) > 0.01:
		return "full tilt gives %.3f" % full.length()
	var half := Pad.shape(Vector2(0.55, 0.0), 0.15, 1.8)
	var lin := Pad.shape(Vector2(0.55, 0.0), 0.15, 1.0)
	if not (half.length() < lin.length() and half.length() > 0.05):
		return "curve: half tilt %.3f vs linear %.3f" % [half.length(), lin.length()]
	var diag := Pad.shape(Vector2(0.6, 0.6), 0.15, 1.8)
	if absf(diag.angle() - PI / 4) > 0.01:
		return "direction not kept"
	var drift := Pad.shape(Vector2(0.95, 0.05), 0.15, 1.8)
	if drift.y != 0.0:
		return "a nearly level push drifts vertically: %s" % drift
	return ""

func test_input_map() -> String:
	var want := {"jump": 0, "sneak": 1, "attack": PadGlyphs.BTN_RT, "use": PadGlyphs.BTN_LT, "inventory": 3, "hotbar_next": 10, "hotbar_prev": 9, "map": 4, "drop": 12, "perspective": 11, "reload": 2}
	for action in want:
		var found := false
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == want[action]:
				found = (e as InputEventJoypadButton).device == -1
		if not found:
			return "%s has no controller button %d (any device)" % [action, want[action]]
	var keys := 0
	for e in InputMap.action_get_events("jump"):
		if e is InputEventKey: keys += 1
	if keys != 1: return "jump lost its key"
	var stick := false
	for e in InputMap.action_get_events("move_forward"):
		if e is InputEventJoypadMotion and e.axis == JOY_AXIS_LEFT_Y and e.axis_value < 0.0: stick = true
	if not stick: return "move_forward has no left stick"
	for e in InputMap.action_get_events("ui_down"):
		if e is InputEventJoypadMotion: return "ui_down still has the stick's own (unrepeated) events"
	return ""

func test_triggers_are_buttons() -> String:
	_goto(Game.State.PLAYING)
	var presses := [0]
	var watch := func(e: InputEvent) -> void:
		if e.is_action_pressed("attack"): presses[0] += 1
	tree.root.window_input.connect(watch)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.5)
	await _frames(3)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	await _frames(3)
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _frames(3)
	var held := Input.is_action_pressed("attack")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.28)     # between release and press: still held (hysteresis)
	await _frames(3)
	var still := Input.is_action_pressed("attack")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _frames(3)
	var released := not Input.is_action_pressed("attack")
	tree.root.window_input.disconnect(watch)
	_goto(Game.State.MENU)
	if not held: return "right trigger didn't press attack"
	if presses[0] != 1: return "one pull pressed attack %d times" % presses[0]
	if not still: return "trigger let go too early"
	if not released: return "trigger release didn't release attack"
	return ""

func test_device_switch_prompts() -> String:
	_goto(Game.State.MENU)
	await _key(KEY_SHIFT)
	if Pad.active: return "keyboard didn't make the keyboard active"
	_changes.clear()
	await _use_pad()
	if not Pad.active: return "stick didn't make the pad active"
	if _changes.is_empty() or not bool(_changes[-1].pad): return "no input_device_changed {pad: true}"
	if ui.mouse_mode_wanted != Input.MOUSE_MODE_HIDDEN: return "mouse cursor not hidden in menus with the pad"
	if not UITheme.pad_mode: return "focus styles didn't switch to the controller's"
	Settings.values.pad_glyphs = "xbox"
	if Prompts.text_for("jump") != "A" or Prompts.text_for("attack") != "RT": return "xbox prompts: %s %s" % [Prompts.text_for("jump"), Prompts.text_for("attack")]
	Settings.values.pad_glyphs = "ps"
	if Prompts.text_for("jump") != "Cross" or Prompts.text_for("inventory") != "Triangle": return "ps prompts: %s" % Prompts.text_for("jump")
	Settings.values.pad_glyphs = "nintendo"
	if Prompts.text_for("jump") != "B" or Prompts.plain("{attack} to dig") != "ZR to dig": return "nintendo prompts: %s" % Prompts.text_for("jump")
	Settings.values.pad_glyphs = "auto"
	var row := Prompts.row("Press {inventory} to open")
	var glyph := row.find_child("Glyph_joy_3", false, false)
	if glyph == null: return "pad prompt row has no button glyph"
	if (ui.pad_bar as Control).visible == false: return "prompt bar hidden on the title with the pad"
	if not ui.title_keys.visible == false: return "keyboard hint still shown with the pad"
	# back to the keyboard
	await _key(KEY_SHIFT)
	if Pad.active: return "a key press didn't switch back"
	if ui.mouse_mode_wanted != Input.MOUSE_MODE_VISIBLE: return "mouse cursor not back"
	if Prompts.text_for("jump") != "Space" or Prompts.plain("Close ({inventory})") != "Close (E)": return "keyboard prompts: %s" % Prompts.text_for("jump")
	var krow := Prompts.row("{attack} kickflip")
	if krow.find_child("Glyph_mouse_1", false, false) == null: return "mouse button prompt has no mouse glyph"
	if (ui.pad_bar as Control).visible: return "prompt bar still shown on the keyboard"
	if not ui.title_keys.visible: return "keyboard hint not back"
	# a mouse that really moves switches too (a bump doesn't)
	await _use_pad()
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(3, 0)
	mm.position = Vector2(100, 100)
	Input.parse_input_event(mm)
	await _frames(2)
	if not Pad.active: return "a 3 px mouse bump switched away from the pad"
	for i in 6:
		var m2 := InputEventMouseMotion.new()
		m2.relative = Vector2(8, 0)
		m2.position = Vector2(100 + i * 8, 100)
		Input.parse_input_event(m2)
	await _frames(2)
	if Pad.active: return "moving the mouse didn't switch to the mouse"
	return ""

func test_menu_focus_navigation() -> String:
	_goto(Game.State.MENU)
	ui.show_screen("title")
	await _use_pad()
	await _frames(2)
	if _focus() != ui.title_continue: return "title doesn't start on Continue (focus %s)" % _focus()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	if _focus() != ui.title_play: return "D-pad down didn't reach Play (focus %s)" % _focus()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	if _focus() == null or _focus().name != "Join": return "D-pad down didn't reach Join a friend (focus %s)" % _focus()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	if _focus() == null or _focus().name != "SettingsButton": return "D-pad down went to %s" % _focus()
	# the left stick steps once per push (with a repeat only when held)
	axis(JOY_AXIS_LEFT_Y, 0.9)
	await _frames(3)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(3)
	if _focus() == null or _focus().name != "Quit": return "stick down went to %s" % _focus()
	axis(JOY_AXIS_LEFT_Y, -0.9)
	await _frames(3)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(3)
	if _focus() == null or _focus().name != "SettingsButton": return "stick up went to %s" % _focus()
	# A opens settings, which focuses its first control; B comes back
	await _tap(JOY_BUTTON_A)
	await _frames(2)
	if ui.current_screen() != "settings": return "A didn't open settings (on %s)" % ui.current_screen()
	if _focus() == null or not ui.settings.is_ancestor_of(_focus()): return "settings has no focus: %s" % _focus()
	# the focused row lights up
	if ui.settings._lit_row == null: return "focused setting row not highlighted"
	await _tap(JOY_BUTTON_B)
	if ui.current_screen() != "title": return "B didn't go back (on %s)" % ui.current_screen()
	# worlds: Y makes a new world screen, B back, focus on Create when there are no worlds is fine
	ui.push_screen("worlds")
	await _frames(2)
	if _focus() == null or not ui.screens.worlds.is_ancestor_of(_focus()): return "world list has no focus"
	await _tap(JOY_BUTTON_Y)
	if ui.current_screen() != "create": return "Y didn't open create world"
	await _frames(2)
	if _focus() != ui.create_go: return "create world doesn't start on the Create button"
	await _tap(JOY_BUTTON_B)
	await _tap(JOY_BUTTON_B)
	if ui.current_screen() != "title": return "B B didn't get back to the title"
	# pause: Start pauses and resumes
	_goto(Game.State.PLAYING)
	await _frames(1)
	await _tap(JOY_BUTTON_START)
	if Game.state != Game.State.PAUSED: return "Start didn't pause"
	await _frames(2)
	if _focus() != ui.pause_resume: return "pause doesn't start on Keep playing"
	await _tap(JOY_BUTTON_B)
	if Game.state != Game.State.PLAYING: return "B on the pause menu didn't resume"
	_goto(Game.State.MENU)
	return ""

func test_settings_controller_section() -> String:
	_goto(Game.State.MENU)
	ui.show_screen("title")
	await _use_pad()
	ui.open_settings()
	await _frames(2)
	var s = ui.settings
	s.select_tab(0)
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	if s.tabs.current_tab != 1: return "RB didn't go to the Controls tab"
	# with the pad, the controller sections come first
	var page: Control = s.pages[1]
	if page.get_child(0) != s.pad_block: return "controller section isn't first with the pad"
	for key in ["pad_sensitivity", "pad_invert_y", "pad_deadzone", "pad_aim_assist", "pad_vibration", "pad_vibration_strength", "pad_glyphs", "pad_curve"]:
		if page.find_child(key, true, false) == null: return "no control for " + key
	if _focus() == null or not s.pad_block.is_ancestor_of(_focus()): return "Controls tab doesn't focus the controller section"
	# rebind jump to Y: inventory (on Y) takes A
	var jb: Button = s.pad_buttons.jump
	if jb.icon == null or jb.text != PadGlyphs.binding_name("joy:0", Pad.glyph_family()): return "jump row shows %s" % jb.text
	s.start_pad_capture("jump")
	await _frames(1)
	if jb.text != "> Press a button <": return "capture not shown"
	await _tap(JOY_BUTTON_Y)
	if Settings.pad_key_for("jump") != "joy:3": return "jump bound to %s" % Settings.pad_key_for("jump")
	if Settings.pad_key_for("inventory") != "joy:0": return "inventory not swapped: %s" % Settings.pad_key_for("inventory")
	if ui.current_screen() != "settings": return "the bound button also acted"
	var has_y := false
	for e in InputMap.action_get_events("jump"):
		if e is InputEventJoypadButton and e.button_index == JOY_BUTTON_Y: has_y = true
	if not has_y: return "input map not updated"
	# Start cancels a capture; B can be bound
	s.start_pad_capture("sneak")
	await _tap(JOY_BUTTON_START)
	if s.is_capturing() or Settings.pad_key_for("sneak") != "joy:1": return "Start didn't cancel the capture"
	if ui.current_screen() != "settings": return "Start left the settings while capturing"
	# a trigger can be bound
	s.start_pad_capture("reload")
	axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _frames(4)
	axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _frames(4)
	if Settings.pad_key_for("reload") != "joy:%d" % PadGlyphs.BTN_LT: return "trigger not bound: %s" % Settings.pad_key_for("reload")
	(page.find_child("reset_pad_keys", true, false) as Button).pressed.emit()
	if Settings.pad_key_for("jump") != "joy:0" or Settings.pad_key_for("reload") != "joy:2": return "reset didn't restore the defaults"
	# glyph family follows the setting
	Settings.set_value("pad_glyphs", "ps")
	await _frames(1)
	if jb.text != "Cross": return "prompt setting didn't change the rows: %s" % jb.text
	Settings.set_value("pad_glyphs", "auto")
	await _tap(JOY_BUTTON_B)
	return ""

func test_settings_persist() -> String:
	var vals := {"pad_sensitivity": 1.75, "pad_invert_y": true, "pad_deadzone": 0.22, "pad_curve": "precise", "pad_aim_assist": false,
		"pad_vibration": false, "pad_vibration_strength": 0.35, "pad_glyphs": "nintendo", "pad_turn_boost": true}
	for k in vals:
		Settings.set_value(k, vals[k])
	Settings.bind_pad("drop", "joy:8")
	var cfg := ConfigFile.new()
	if cfg.load(Settings.PATH) != OK: return "settings file not written"
	for k in vals:
		if cfg.get_value("settings", k) != vals[k]: return "%s saved as %s" % [k, cfg.get_value("settings", k)]
	var pk = cfg.get_value("settings", "pad_keys")
	if not (pk is Dictionary) or String(pk.get("drop", "")) != "joy:8": return "controller binding not saved: %s" % pk
	# and read back
	var before: Dictionary = Settings.values.duplicate(true)
	Settings.values = Settings.DEFAULTS.duplicate(true)
	Settings.load_settings()
	var ok: bool = Settings.get_value("pad_curve") == "precise" and is_equal_approx(float(Settings.get_value("pad_sensitivity")), 1.75) and Settings.pad_key_for("drop") == "joy:8"
	Settings.values = before
	Settings.reset_pad_keys()
	for k in vals:
		Settings.set_value(k, Settings.DEFAULTS[k])
	if not ok: return "settings didn't load back"
	return ""

func _inv_slot_rect(kind: String, i: int) -> Rect2:
	for v in ui.container.slot_views:
		var sv: SlotView = v
		if String(sv.ref.get("k", "")) == kind and int(sv.ref.get("i", -1)) == i:
			return ui.container._vp_rect(sv)
	return Rect2()

func test_inventory_virtual_cursor() -> String:
	_goto(Game.State.PLAYING)
	await _use_pad()
	var inv := Inventory.new()
	var stone := int(Data.block_ids.get("STONE", 1))
	var dirt := int(Data.block_ids.get("DIRT", 2))
	inv.slots[9] = Items.mk_stack(stone, 10)
	inv.slots[10] = Items.mk_stack(dirt, 4)
	Events.emit_event("open_container", {"kind": "inventory", "inv": inv, "creative": false})
	await _frames(3)
	var c = ui.container
	if not c.is_open or Game.state != Game.State.INVENTORY: return "inventory didn't open"
	if not c.vcursor.visible: return "no pointer with the pad"
	if ui.mouse_mode_wanted != Input.MOUSE_MODE_HIDDEN: return "mouse cursor not hidden in the inventory with the pad"
	if not c.pad_hints.visible: return "no controller hints under the inventory"
	if c.book_status != null and c.book_status.text.contains("Click"): return "the recipe book still says Click: %s" % c.book_status.text
	# point at slot 9: the tooltip names the stone and sits by the pointer
	var r9 := _inv_slot_rect("inv", 9)
	c.vcursor.place(r9.get_center())
	await _frames(3)
	if c.hover_view == null or int(c.hover_view.ref.i) != 9: return "pointer doesn't hover slot 9"
	if not c.tip.visible: return "no tooltip at the pointer"
	var tip_label := c.tip_box.get_child(0) as Label
	if tip_label == null or tip_label.text != Data.name_of(stone): return "tooltip says %s" % (tip_label.text if tip_label else "nothing")
	var tip_r: Rect2 = c._vp_rect(c.tip)
	if tip_r.get_center().distance_to(r9.get_center()) > 220.0: return "tooltip far from the pointer"
	# A picks the stack up, D-pad right to the next slot, X places one (and there's a stack there: swap rules)
	await _tap(JOY_BUTTON_A)
	if c.logic.cursor == null or int(c.logic.cursor.id) != stone: return "A didn't pick the stone up"
	# the D-pad moves slot to slot (slot 10, then 11)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _frames(2)
	if c.hover_view == null or int(c.hover_view.ref.i) != 10: return "D-pad right went to %s" % (c.hover_view.ref if c.hover_view else "nothing")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _frames(2)
	if c.hover_view == null or int(c.hover_view.ref.i) != 11: return "second D-pad right went to %s" % (c.hover_view.ref if c.hover_view else "nothing")
	# X: place one; A: place the rest
	await _tap(JOY_BUTTON_X)
	if inv.slots[11] == null or int(inv.slots[11].count) != 1: return "X didn't place one (slot 11: %s)" % inv.slots[11]
	await _tap(JOY_BUTTON_A)
	if inv.slots[11] == null or int(inv.slots[11].count) != 10 or c.logic.cursor != null: return "A didn't place the rest (slot 11: %s)" % inv.slots[11]
	if inv.slots[9] != null: return "slot 9 should be empty"
	# Y quick-moves the dirt down to the hotbar
	c.vcursor.place(_inv_slot_rect("inv", 10).get_center())
	await _frames(2)
	await _tap(JOY_BUTTON_Y)
	if inv.slots[10] != null: return "Y didn't quick-move the dirt"
	var in_hotbar := false
	for i in 9:
		if inv.slots[i] != null and int(inv.slots[i].id) == dirt: in_hotbar = true
	if not in_hotbar: return "dirt didn't reach the hotbar"
	# the left stick moves the pointer, and it settles onto a slot when let go
	var before: Vector2 = c.vcursor.pos
	axis(JOY_AXIS_LEFT_X, 1.0)
	await _frames(10)
	axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(30)
	if c.vcursor.pos.x <= before.x + r9.size.x * 0.8: return "stick didn't move the pointer (%s → %s)" % [before, c.vcursor.pos]
	var on_slot := false
	for t in c.cursor_targets():
		if (t as Rect2).get_center().distance_to(c.vcursor.pos) < 1.0: on_slot = true
	if not on_slot and c.view_at_mouse() == null: return "pointer didn't settle (at %s)" % c.vcursor.pos
	# B closes the inventory
	await _tap(JOY_BUTTON_B)
	if c.is_open or Game.state != Game.State.PLAYING: return "B didn't close the inventory"
	if Input.is_action_pressed("attack"): return "a virtual click was left held"
	_goto(Game.State.MENU)
	return ""

func test_creative_tabs_and_scroll() -> String:
	_goto(Game.State.PLAYING)
	await _use_pad()
	var inv := Inventory.new()
	Events.emit_event("open_container", {"kind": "inventory", "inv": inv, "creative": true})
	await _frames(3)
	var c = ui.container
	var tab0 := String(c.palette_tab)
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	if String(c.palette_tab) == tab0: return "RB didn't change the palette tab"
	await _tap(JOY_BUTTON_LEFT_SHOULDER)
	if String(c.palette_tab) != tab0: return "LB didn't come back"
	c.vcursor.place(c._vp_rect(c.palette_scroll).get_center())
	await _frames(2)
	axis(JOY_AXIS_RIGHT_Y, 1.0)
	await _frames(20)
	axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _frames(2)
	if c.palette_scroll.scroll_vertical <= 0: return "right stick didn't scroll the palette"
	# A on a palette item takes a stack, A on a hotbar slot puts it there
	var pal = null
	for v in c.palette_views:
		if (v as Control).is_visible_in_tree() and c._vp_rect(c.palette_scroll).has_point(c._vp_rect(v).get_center()):
			pal = v
			break
	if pal == null: return "no palette item showing"
	c.vcursor.place(c._vp_rect(pal).get_center())
	await _frames(2)
	await _tap(JOY_BUTTON_A)
	if c.logic.cursor == null: return "A on the palette took nothing"
	c.vcursor.place(_inv_slot_rect("inv", 4).get_center())
	await _frames(2)
	await _tap(JOY_BUTTON_A)
	if inv.slots[4] == null or int(inv.slots[4].id) != int(pal.ref.i): return "palette item not placed in the hotbar"
	await _tap(JOY_BUTTON_START)
	if c.is_open: return "Start didn't close the inventory"
	_goto(Game.State.MENU)
	return ""

func test_rumble_and_unplug() -> String:
	await _use_pad()
	Settings.values.pad_vibration = true
	Settings.values.pad_vibration_strength = 1.0
	Pad.last_rumble = {}
	Pad.stop_rumble()
	Events.emit_event("player_hurt", {"amount": 6.0, "cause": "test"})
	if Pad.last_rumble.is_empty() or float(Pad.last_rumble.strong) <= 0.3: return "no rumble on hurt: %s" % Pad.last_rumble
	Pad.stop_rumble()
	Pad.last_rumble = {}
	Events.emit_event("sfx", {"name": "gun_sidearm", "vol": 1.0})
	if Pad.last_rumble.is_empty(): return "no rumble on gunfire"
	Pad.stop_rumble()
	Pad.last_rumble = {}
	Settings.values.pad_vibration = false
	Events.emit_event("player_hurt", {"amount": 6.0, "cause": "test"})
	Settings.values.pad_vibration = true
	if not Pad.last_rumble.is_empty(): return "rumbled with vibration off"
	Settings.values.pad_vibration_strength = Settings.DEFAULTS.pad_vibration_strength
	# unplugging the pad in play pauses
	_goto(Game.State.PLAYING)
	Pad._on_joy_connection_changed(Pad.device, false)
	await _frames(2)
	if Game.state != Game.State.PAUSED: return "unplugging didn't pause"
	if Pad.active: return "still showing controller prompts with no controller"
	if not String(ui.pause_info.text).contains("Controller disconnected"): return "pause menu doesn't say why: %s" % ui.pause_info.text
	Game.set_state(Game.State.PLAYING)
	if Pad.disconnected_in_play: return "flag not cleared on resume"
	_goto(Game.State.MENU)
	return ""

## down through every settings tab passes every row once, then Done, and up from Done is the last row again; also the first time
## the settings open, when no tab was ever changed
func test_settings_down_misses_nothing() -> String:
	_goto(Game.State.MENU)
	await _use_pad()
	var fresh = load("res://ui/ui_root.gd").new()
	tree.root.add_child(fresh)
	await _frames(2)
	fresh.show_screen("title")
	fresh.open_settings()
	await _frames(3)
	var bad := ""
	for tab in fresh.settings.pages.size():
		if tab > 0: await _tap(JOY_BUTTON_RIGHT_SHOULDER)
		bad = await _walk_down(fresh.settings, tab)
		if bad != "": break
	fresh.queue_free()
	await _frames(1)
	return bad

func _walk_down(s, tab: int) -> String:
	var rows := []          # a setting's row, or a button that stands by itself (the resets)
	for c: Control in s.pages[tab].find_children("*", "Control", true, false):
		if c.focus_mode != Control.FOCUS_ALL or not c.is_visible_in_tree() or (c is BaseButton and c.disabled): continue
		var row: Node = c
		while row != s.pages[tab] and not (row is PanelContainer and row.theme_type_variation == &"SettingRow"): row = row.get_parent()
		if row == s.pages[tab]: row = c.get_parent()
		if not rows.has(row): rows.append(row)
	if rows.size() < 3: return "tab %d has %d rows" % [tab, rows.size()]
	s.first_focusable(rows[0]).grab_focus()
	await _frames(1)
	for i in rows.size():
		if _focus() == null or not rows[i].is_ancestor_of(_focus()): return "tab %d: row %d of %d (%s) was passed by for %s" % [tab, i + 1, rows.size(), s.first_focusable(rows[i]).name, _focus()]
		await _tap(JOY_BUTTON_DPAD_DOWN)
	if _focus() != s.done: return "tab %d: after its last row comes %s" % [tab, _focus()]
	await _tap(JOY_BUTTON_DPAD_UP)
	return "" if rows[-1].is_ancestor_of(_focus()) else "tab %d: up from Done is %s" % [tab, _focus()]

## the right stick turns the pages of the Field Journal
func test_journal_scrolls() -> String:
	_goto(Game.State.PLAYING)
	await _use_pad()
	var j = load("res://world/journal.gd").new()
	tree.root.add_child(j)
	Events.emit_event("open_journal", {"journal": j})
	await _frames(4)
	var sc: ScrollContainer = ui.journal_screen.quest_scroll
	var bad := "" if ui.current_screen() == "journal" else "it didn't open"
	axis(JOY_AXIS_RIGHT_Y, 1.0)
	for i in 60:
		await _frames(1)
		if sc.scroll_vertical > 60: break
	axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _frames(2)
	var far := sc.scroll_vertical
	if bad == "" and far <= 60: bad = "the right stick moved it %d px" % far
	axis(JOY_AXIS_RIGHT_Y, -1.0)
	for i in 60:
		await _frames(1)
		if sc.scroll_vertical == 0: break
	axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _frames(2)
	if bad == "" and sc.scroll_vertical >= far: bad = "and up again it stays at %d" % sc.scroll_vertical
	if bad == "" and not ui._pad_bar_text("journal").contains("{scroll}"): bad = "the prompts don't say so"
	ui.close_journal()
	j.queue_free()
	_goto(Game.State.MENU)
	return bad

## Keep it and Rename go away when they're pressed: something else on the screen has to be selected then
func test_blueprint_keep_leaves_something_selected() -> String:
	_goto(Game.State.PLAYING)
	await _use_pad()
	var w := Works.new(null)
	var p := Blueprint.new()
	p.size = Vector3i(1, 1, 1)
	p.ids = PackedByteArray([Blocks.PLANKS])
	p.metas = PackedByteArray([0])
	p.name = "Pad test"
	var s = ui.plans_screen
	var kept: String = s.dir
	s.dir = "user://pad_test_plans"
	Events.emit_event("open_plans", {"works": w, "new": p})
	await _frames(3)
	var bad := "" if _focus() == s.keep_name else "it starts on %s" % _focus()
	for what: String in ["Keep it", "Rename"]:
		if bad != "": break
		if what == "Rename":
			s.field.text = "Another name"
			s._buttons()
			s.keep_name.grab_focus()
			await _frames(1)
		await _tap(JOY_BUTTON_A)
		await _frames(2)
		if s.fresh or s.keep_name.visible: bad = "%s didn't work" % what
		elif _focus() == null or not s.is_ancestor_of(_focus()): bad = "after %s nothing is selected" % what
	ui.close_plans()
	for b: Blueprint in Blueprint.library(s.dir): b.forget()
	s.dir = kept
	_goto(Game.State.MENU)
	return bad

## with a pointer their names show under it; a controller has none on these two screens, so they're written out
func test_names_without_a_pointer() -> String:
	_goto(Game.State.PLAYING)
	await _use_pad()
	var w := Works.new(null)
	var p := Blueprint.new()
	p.size = Vector3i(3, 1, 1)
	p.ids = PackedByteArray([Blocks.PLANKS, Blocks.PLANKS, Blocks.COBBLE])
	p.metas = PackedByteArray([0, 0, 0])
	var planks := "2 " + Data.name_of(Blocks.PLANKS)
	var s = ui.plans_screen
	Events.emit_event("open_plans", {"works": w, "new": p})
	await _frames(2)
	var bad := ""
	if not _says(s.right, planks) or not _says(s.right, "1 " + Data.name_of(Blocks.COBBLE)): bad = "a blueprint doesn't say what it takes"
	await _key(KEY_SHIFT)
	if bad == "" and _says(s.right, planks): bad = "with the mouse the names stay written out"
	await _use_pad()
	if bad == "" and not _says(s.right, planks): bad = "picking the controller up again doesn't bring the names"
	ui.close_plans()
	var j = load("res://world/journal.gd").new()
	tree.root.add_child(j)
	Events.emit_event("open_journal", {"journal": j})
	await _frames(2)
	var q: Dictionary = j.chapters()[0].quests[0]
	var r: Dictionary = q.rewards[0]
	var reward := "%d %s" % [int(r.get("count", 1)), Data.name_of(j.item_id(String(r.item)))]
	if bad == "" and not _says(ui.journal_screen.quest_list, reward): bad = "the journal doesn't say %s" % reward
	await _key(KEY_SHIFT)
	if bad == "" and _says(ui.journal_screen.quest_list, reward): bad = "with the mouse the rewards stay written out"
	ui.close_journal()
	j.queue_free()
	_goto(Game.State.MENU)
	return bad

## as many kinds as it shows, with the longest names there are, in the smallest window
func test_a_blueprints_names_fit() -> String:
	await _use_pad()
	var ids: Array = []
	for id in range(1, 160):
		if id >= Blocks.opaque.size() or Data.name_of(id) == "": continue
		var one := Blueprint.new()
		one.ids = PackedByteArray([id])
		one.metas = PackedByteArray([0])
		if not one.needs().is_empty() and Data.name_of(int(one.needs()[0][0])) != "": ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool: return Data.name_of(a).length() > Data.name_of(b).length())
	ids = ids.slice(0, 20)
	var p := Blueprint.new()
	p.size = Vector3i(ids.size(), 1, 1)
	p.ids = PackedByteArray(ids)
	p.metas.resize(ids.size())
	var b: Control = load("res://ui/blueprint_screen.gd").new()
	b.theme = load("res://ui/theme.gd").build()
	tree.root.add_child(b)
	b.open(Works.new(null), p)
	var bad := "" if p.needs().size() > 12 else "only %d kinds to try" % p.needs().size()
	for i in 9:
		if i == 6: await _key(KEY_SHIFT)          # and with the mouse, which has the pictures instead
		var area: Vector2 = [Vector2(712, 420), Vector2(960, 540), Vector2(1280, 720)][i % 3]
		if i == 3:          # and beside the list, where they have less room
			b.fresh = false
			b._fill()
		b.set_anchors_preset(Control.PRESET_TOP_LEFT)
		b.size = area
		b.fit(area)
		await _frames(4)
		var need: Vector2 = b._panel.get_combined_minimum_size()
		if bad == "" and (b.names.visible != (i < 6) or not (b.names.visible or b.needs.visible) or need.x > area.x or need.y > area.y): bad = "%s of %s, names %s" % [need, area, b.names.size]
	b.queue_free()
	await _frames(1)
	return bad

func _says(where: Control, what: String) -> bool:
	return where.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.is_visible_in_tree() and l.text.contains(what))

func test_sort_is_a_stop() -> String:
	_goto(Game.State.PLAYING)
	await _use_pad()
	var inv := Inventory.new()
	for kind: String in ["inventory", "crafting", "chest"]:
		Events.emit_event("open_container", {"kind": kind, "inv": inv, "creative": false, "data": {"slots": []} if kind == "chest" else null})
		await _frames(2)
		var c = ui.container
		var b: Control = c.find_child("Sort", true, false)
		var stops: Array = c.cursor_targets()
		var there := b != null and stops.has(c._vp_rect(b))
		ui.close_container()
		await _frames(2)
		if not there: return "%s: Sort isn't one of the %d stops" % [kind, stops.size()]
	_goto(Game.State.MENU)
	return ""

class Nav extends Navigation:
	func dim() -> String: return Dims.OVER
	func player_pos() -> Vector3: return Vector3(2, 60, 2)
	func rumour_rings() -> Array[Dictionary]: return []
	func creative() -> bool: return true

## by the clock: without a window the frames and their time run apart
func _rest(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms: await tree.process_frame

## creative: two quick presses of A on the map go there, two slow ones or two in different places don't
func test_map_two_presses_go_there() -> String:
	_goto(Game.State.MENU)
	await _use_pad()
	var nav := Nav.new()
	nav.waypoints = Waypoints.new()
	var map = load("res://ui/map_screen.gd").new()
	tree.root.add_child(map)
	map.set_anchors_preset(Control.PRESET_TOP_LEFT)
	map.size = Vector2(1000, 600)
	map.open(nav)
	await _frames(3)
	var went := []
	# (without a window the engine hands no clicks to controls: the pointer's own are passed on here)
	var pass_on := func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.device == Pad.VIRTUAL_DEVICE and DisplayServer.get_name() == "headless": map._on_canvas_input(e)
	tree.root.window_input.connect(pass_on)
	var on_go := func(d: Dictionary) -> void: went.append(d)
	Events.on("teleport_requested", on_go)
	var bad := ""
	map.vcursor.place(Vector2(10, 10))          # (without a window there are only 64 x 64 pixels)
	await _tap(JOY_BUTTON_A)
	if bad == "" and not went.is_empty(): bad = "one press went there"
	map.vcursor.place(Vector2(50, 50))
	await _tap(JOY_BUTTON_A)
	if bad == "" and not went.is_empty(): bad = "two presses in different places went there"
	await _rest(600)
	await _tap(JOY_BUTTON_A)
	if bad == "" and not went.is_empty(): bad = "two slow presses went there"
	await _rest(600)
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_A)
	if bad == "" and went.size() != 1: bad = "two quick presses went %d times" % went.size()
	if bad == "" and map.hint.text.contains("double-click"): bad = "it still says: %s" % map.hint.text
	Events.off("teleport_requested", on_go)
	tree.root.window_input.disconnect(pass_on)
	map.close()
	map.queue_free()
	nav.free()
	await _frames(1)
	return bad

func test_zz_cleanup() -> String:
	Events.off("input_device_changed", _on_change)
	await _key(KEY_SHIFT)
	# nothing may be left held for the tests that follow (a trigger rebound while pulled used to leave "use" on)
	var held := []
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_") and Input.is_action_pressed(a): held.append(a)
	Settings.values = saved_settings
	Settings.save_settings()
	Settings.apply_input_map()
	ui.queue_free()
	await _frames(2)
	_goto(Game.State.MENU)
	if not held.is_empty(): return "actions left held: %s" % [held]
	return ""
