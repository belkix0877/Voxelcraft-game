extends Control
## Settings screen: tabs Graphics / Controls / Audio / Interface. Every control reads
## Settings.get_value(key) and writes Settings.set_value(key, value); presets go through
## Settings.apply_preset(), the graphics API through Settings.set_graphics_api() (+ restart prompt),
## key bindings through Settings.bind() / Settings.reset_keys(), controller buttons through
## Settings.bind_pad() / Settings.reset_pad_keys().
## With a controller: LB/RB change tab (UIRoot), the focused row lights up, and the Controls tab puts the
## controller sections first.

signal back_requested
signal pad_capture_changed       # a controller rebind started or ended (UIRoot updates its prompt bar)

const W := preload("res://ui/widgets.gd")
const PadGlyphs := preload("res://ui/pad_glyphs.gd")
const Prompts := preload("res://ui/prompts.gd")
const ThemeBuilder := preload("res://ui/theme.gd")
const TAB_NAMES := ["Graphics", "Controls", "Audio", "Interface"]
const CONTROL_W := 340.0
const FILTER_OFF := "Turn the chat filter off?\n\nYou will see everything other players type, just as they typed it. That can mean swearing, insults, sexual words and hate, and it isn't suitable for children.\n\nHighloam doesn't write or check those messages. Whoever types one answers for it, and that goes for yours too. Friends who keep their filter on still see stars, and player names are always filtered.\n\nYou can turn it back on whenever you like."

## func(text: String, ok_label: String, on_ok: Callable, danger: bool, on_cancel: Callable) — set by UIRoot
var confirm: Callable

var panel: PanelContainer
var tabs: TabBar
var scroll: ScrollContainer
var pages: Array[VBoxContainer] = []
var refreshers: Array[Callable] = []
var preset_opt: OptionButton
var api_opt: OptionButton
var api_note: Label
var key_buttons := {}          # action -> Button
var capturing := ""            # action waiting for a key, or ""
var pad_buttons := {}          # action -> Button (controller bindings)
var capturing_pad := ""        # action waiting for a controller button, or ""
var pad_status: Label
var kbm_block: VBoxContainer   # Controls tab: mouse, movement and keys
var pad_block: VBoxContainer   # Controls tab: the controller
var _lit_row: PanelContainer   # the setting row the focus is in (controller)

var done: Button

func _init() -> void:
	name = "Settings"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_build()
	refresh()
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	Events.on("input_device_changed", _on_device_changed)
	Events.on("pad_connection", _on_pad_connection)

func _exit_tree() -> void:
	Events.off("input_device_changed", _on_device_changed)
	Events.off("pad_connection", _on_pad_connection)

func _build() -> void:
	panel = W.panel()
	W.center_in(self, panel)
	var v := W.vbox(12)
	panel.add_child(v)
	var head := W.hbox(10)
	v.add_child(head)
	var title := W.label("Settings", "HeadingLabel")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(W.label("Saved automatically", "HintLabel"))

	tabs = TabBar.new()
	tabs.clip_tabs = false
	tabs.focus_mode = Control.FOCUS_NONE
	for t in TAB_NAMES:
		tabs.add_tab(t)
	tabs.tab_changed.connect(_on_tab)
	v.add_child(tabs)

	var inset := W.panel("InsetPanel")
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(inset)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inset.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 10)
	scroll.add_child(margin)
	var stack := W.vbox(0)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(stack)
	for i in TAB_NAMES.size():
		var page := W.vbox(0)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.visible = i == 0
		stack.add_child(page)
		pages.append(page)
	_build_graphics(pages[0])
	_build_controls(pages[1])
	_build_audio(pages[2])
	_build_interface(pages[3])

	var foot := W.hbox(10)
	v.add_child(foot)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fill)
	done = W.button("Done", "PrimaryButton", func() -> void: back_requested.emit())
	done.name = "Done"
	done.custom_minimum_size.x = 200
	foot.add_child(done)

## fit the panel to the available area (called by UIRoot on resize / GUI scale change)
func fit(area: Vector2) -> void:
	if panel:
		var wide := minf(860.0, area.x - 32.0)
		panel.custom_minimum_size = Vector2(wide, minf(640.0, area.y - 32.0))
		# at the left where there's room, so the world behind shows what a setting does
		(panel.get_parent() as Control).offset_right = -(area.x - wide - 112.0) if area.x - wide > 300.0 else 0.0

func select_tab(i: int) -> void:
	tabs.current_tab = i
	_on_tab(i)

func _on_tab(i: int) -> void:
	for p in pages.size():
		pages[p].visible = p == i
	scroll.scroll_vertical = 0
	cancel_capture()
	_link_rows()

## up and down go from row to row and from the last one to Done. The engine's own search goes by what's nearest on the
## screen, and to it Done is nearer than a row that's still scrolled out of sight
func _link_rows() -> void:
	if done == null: return
	var rows: Array[Array] = []
	_rows_in(pages[tabs.current_tab], rows)
	for i in rows.size():
		var below: Control = rows[i + 1][0] if i + 1 < rows.size() else done
		for c: Control in rows[i]:
			c.focus_neighbor_bottom = c.get_path_to(below)
			c.focus_neighbor_top = c.get_path_to(rows[i - 1][0]) if i > 0 else NodePath()
	if not rows.is_empty(): done.focus_neighbor_top = done.get_path_to(rows[-1][0])

## what can be selected in each row that shows, top to bottom
func _rows_in(n: Node, out: Array[Array]) -> void:
	for ch in n.get_children():
		var c := ch as Control
		if c == null or not c.visible: continue
		if c is PanelContainer and c.theme_type_variation == &"SettingRow":
			var some := c.find_children("*", "Control", true, false).filter(func(x: Control) -> bool:
				return x.focus_mode == Control.FOCUS_ALL and x.visible and not (x is BaseButton and x.disabled))
			if not some.is_empty(): out.append(some)
		elif c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled): out.append([c])          # (a reset button)
		else: _rows_in(c, out)

## LB / RB: the tab before or after, with the focus on its first control
func cycle_tab(step: int) -> void:
	W.click()
	select_tab(posmod(tabs.current_tab + step, TAB_NAMES.size()))
	focus_first()

## the first control of the open tab takes the focus
func focus_first() -> void:
	var c := first_focusable(pages[tabs.current_tab])
	if c != null:
		c.grab_focus()
		scroll.scroll_vertical = 0

static func last_focusable(n: Node) -> Control:
	var kids := n.get_children()
	kids.reverse()
	for ch in kids:
		var c := ch as Control
		if c == null or not c.visible: continue
		var inner := last_focusable(c)
		if inner != null: return inner
		if c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and (c as BaseButton).disabled): return c
	return null

static func first_focusable(n: Node) -> Control:
	for ch in n.get_children():
		var c := ch as Control
		if c == null or not c.visible:
			continue
		if c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and (c as BaseButton).disabled):
			return c
		var inner := first_focusable(c)
		if inner != null:
			return inner
	return null

## re-read every control from Settings
func refresh() -> void:
	for r in refreshers:
		r.call()
	_refresh_keys()
	_refresh_pad_keys()
	_refresh_pad_status()
	_order_controls()
	_link_rows()

# ── row builders ──
func _section(page: VBoxContainer, text: String) -> void:
	if page.get_child_count() > 0:
		page.add_child(W.spacer(10))
	var l := W.label(text.to_upper(), "SectionLabel")
	l.custom_minimum_size.y = 30
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	page.add_child(l)

func _row(page: VBoxContainer, text: String, control: Control, hint: String = "") -> Label:
	var row := W.panel("SettingRow")
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var h := W.hbox(16)
	row.add_child(h)
	var left := W.vbox(0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(left)
	var l := W.label(text, "SettingLabel")
	left.add_child(l)
	var hint_label: Label = null
	if hint != "":
		hint_label = W.label(hint, "RowSub")
		hint_label.add_theme_font_size_override("font_size", 13)
		# long hints wrap instead of widening the panel
		hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_label.custom_minimum_size.x = 200
		left.add_child(hint_label)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(control)
	page.add_child(row)
	return hint_label

func _slider(page: VBoxContainer, key: String, text: String, minv: float, maxv: float, step: float,
		fmt: Callable, to_ui: Callable = Callable(), from_ui: Callable = Callable(), live: bool = true) -> HSlider:
	var box := W.hbox(12)
	box.custom_minimum_size.x = CONTROL_W
	var s := HSlider.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size.y = 26
	s.focus_mode = Control.FOCUS_ALL
	s.name = key
	box.add_child(s)
	var val := W.label("", "ValueLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size.x = 84
	box.add_child(val)
	var read := func() -> float:
		var cur: Variant = Settings.get_value(key)
		return float(to_ui.call(cur)) if to_ui.is_valid() else float(cur)
	var write := func(x: float) -> void:
		var out: Variant = from_ui.call(x) if from_ui.is_valid() else x
		if Settings.get_value(key) != out:
			Settings.set_value(key, out)
			_sync_preset()
	s.value_changed.connect(func(x: float) -> void:
		val.text = String(fmt.call(x))
		if live or not s.has_meta("dragging"):
			write.call(x))
	s.drag_started.connect(func() -> void: s.set_meta("dragging", true))
	s.drag_ended.connect(func(_changed: bool) -> void:
		s.remove_meta("dragging")
		write.call(s.value))
	refreshers.append(func() -> void:
		var x: float = read.call()
		s.set_value_no_signal(x)
		val.text = String(fmt.call(s.value)))
	_row(page, text, box)
	return s

func _check(page: VBoxContainer, key: String, text: String, hint: String = "") -> CheckButton:
	var c := CheckButton.new()
	c.name = key
	c.focus_mode = Control.FOCUS_ALL
	c.size_flags_horizontal = Control.SIZE_SHRINK_END
	c.toggled.connect(func(on: bool) -> void:
		W.click()
		Settings.set_value(key, on)
		_sync_preset())
	refreshers.append(func() -> void: c.set_pressed_no_signal(bool(Settings.get_value(key))))
	_row(page, text, c, hint)
	return c

## choices: [[value, label], ...]
func _option(page: VBoxContainer, key: String, text: String, choices: Array, on_change: Callable = Callable(), hint: String = "") -> OptionButton:
	var o := OptionButton.new()
	o.name = key
	o.custom_minimum_size = Vector2(CONTROL_W, 42)
	o.fit_to_longest_item = false
	for i in choices.size():
		var ch: Array = choices[i]
		o.add_item(String(ch[1]))
		o.set_item_metadata(i, ch[0])
	o.item_selected.connect(func(i: int) -> void:
		W.click()
		var value: Variant = o.get_item_metadata(i)
		if on_change.is_valid():
			on_change.call(value)
		else:
			Settings.set_value(key, value)
			_sync_preset())
	refreshers.append(func() -> void: _select_value(o, Settings.get_value(key)))
	_row(page, text, o, hint)
	return o

static func _select_value(o: OptionButton, value: Variant) -> void:
	for i in o.item_count:
		var m: Variant = o.get_item_metadata(i)
		if typeof(m) == typeof(value) and m == value:
			o.select(i)
			return
		if (m is float or m is int) and (value is float or value is int) and absf(float(m) - float(value)) < 0.001:
			o.select(i)
			return

func _sync_preset() -> void:
	if preset_opt:
		_select_value(preset_opt, Settings.get_value("preset"))

# ── pages ──
func _build_graphics(p: VBoxContainer) -> void:
	_section(p, "Quality")
	var on_preset := func(v: Variant) -> void:
		var name_v := String(v)
		if name_v == "custom":
			Settings.set_value("preset", "custom")
		else:
			Settings.apply_preset(name_v)
		refresh()
	preset_opt = _option(p, "preset", "Quality preset",
		[["low", "Low"], ["medium", "Medium"], ["high", "High"], ["ultra", "Ultra"], ["realistic", "Realistic"], ["custom", "Custom"]],
		on_preset, "Sets view distance, shadows and effects together. Realistic is for strong graphics cards only")
	api_opt = OptionButton.new()
	api_opt.name = "graphics_api"
	api_opt.custom_minimum_size = Vector2(CONTROL_W, 42)
	var choices := Settings.api_choices()
	for i in choices.size():
		var ch: Array = choices[i]
		api_opt.add_item(String(ch[1]))
		api_opt.set_item_metadata(i, ch[0])
	api_opt.item_selected.connect(_on_api_selected)
	api_note = _row(p, "Graphics API", api_opt, "Now using: " + Settings.current_api_name())
	refreshers.append(func() -> void: _select_value(api_opt, String(Settings.get_value("graphics_api"))))

	_section(p, "View")
	_slider(p, "render_distance", "Render distance", 4, 24, 1, func(x: float) -> String: return "%d chunks" % int(x),
		Callable(), func(x: float) -> int: return int(x), false)
	_option(p, "far_terrain", "Far terrain", [["off", "Off"], ["near", "Near"], ["far", "Far"]], Callable(),
		"Simple land past the render distance, out to the horizon (Overworld)")
	_slider(p, "sim_distance", "Simulation distance", 2, 10, 1, func(x: float) -> String: return "%d chunks" % int(x),
		Callable(), func(x: float) -> int: return int(x), false)
	_slider(p, "fov", "Field of view", 50, 110, 1, func(x: float) -> String: return "%d°" % int(x),
		Callable(), func(x: float) -> float: return float(x))
	_slider(p, "render_scale", "Render scale", 50, 100, 5, func(x: float) -> String: return "%d%%" % int(x),
		func(v: Variant) -> float: return float(v) * 100.0, func(x: float) -> float: return snappedf(x / 100.0, 0.01), false)
	_option(p, "fps_cap", "Max frame rate", [[0, "Unlimited"], [30, "30 FPS"], [60, "60 FPS"], [120, "120 FPS"], [144, "144 FPS"], [240, "240 FPS"]])
	_check(p, "vsync", "V-Sync", "Matches the monitor's refresh rate; no tearing")
	_check(p, "battery_saver", "Battery saver", "Caps the frame rate at 30, and 15 when the game is in the background. The world, sound and music carry on as normal")
	_check(p, "dynamic_resolution", "Dynamic resolution", "Lowers the 3D resolution a little when the frame rate drops below 55, and raises it again when there's room")
	_check(p, "hidpi_3d", "Full Retina / high-DPI 3D", "Draws the world at your screen's full pixel density (sharper, but up to 4× the work). Menus are always sharp")
	_option(p, "texture_filter", "Texture filtering", [["crisp", "Crisp"], ["balanced", "Balanced"], ["smooth", "Smooth"]], Callable(),
		"Smooth and Balanced calm distant blocks and stay sharp up close. Crisp keeps every pixel sharp, and shimmers")
	_option(p, "anisotropy", "Anisotropic filtering", [["off", "Off"], ["4x", "4×"], ["8x", "8×"], ["16x", "16×"]], Callable(),
		"Keeps ground at a low angle sharp with Balanced or Smooth. Takes effect the next time you start the game")
	_option(p, "anti_aliasing", "Anti-aliasing", Settings.aa_choices(Settings.opengl_srgb), Callable(),
		"Smooths jagged edges. MSAA costs the most on weaker graphics; FXAA is cheaper but softer")
	_check(p, "sharpen", "Sharpen", "Sharpens the picture when the render scale is below 100%")
	_option(p, "color_look", "Colour look", [["classic", "Classic"], ["vivid", "Vivid"], ["warm", "Warm"], ["cool", "Cool"], ["cinematic", "Cinematic"]], Callable(),
		"Classic is the game's own colours. The others grade the picture (the menus and HUD stay as they are)")

	_section(p, "Lighting & effects")
	_option(p, "lighting", "Light and colour", [["natural", "Natural"], ["classic", "Classic"]], Callable(),
		"Natural has warm sun, cool shade, moonlit nights and a film finish. Classic is plainer: flat clouds, and no rainbows, wet ground or weather signs in the sky")
	_option(p, "shadows", "Shadows", [["off", "Off"], ["low", "Low"], ["high", "High"], ["ultra", "Ultra"], ["real", "Realistic"]])
	_option(p, "shadow_softness", "Shadow edges", [["sharp", "Sharp"], ["normal", "Normal"], ["soft", "Soft"]], Callable(),
		"Softer shadow edges cost a little on weaker graphics")
	_check(p, "ssao", "Contact shading", "Corners and the ground under plants and trees get a soft shade. For stronger graphics")
	_check(p, "smooth_lighting", "Smooth lighting")
	_check(p, "glow", "Glow")
	_check(p, "light_shafts", "Light shafts", "The sun shines in shafts between trees and hills. For stronger graphics")
	_check(p, "fog", "Fog")
	_check(p, "fancy_leaves", "Full tree crowns", "Round, leafy crowns. Off: plain cubes of leaves")
	_option(p, "surfaces", "Ground", [["flat", "Simple"], ["rich", "Detailed"], ["real", "Realistic"]], Callable(),
		"Detailed: light catches the grain of stone and wood, and rain leaves wet ground and puddles. Realistic: stones and joints have real depth. Needs shadows")
	_option(p, "meadow", "Meadow grass", [["off", "Off"], ["near", "Near"], ["far", "Far"]], Callable(),
		"Blades of grass on the ground round you that bend in the wind and under your feet. For stronger graphics")
	_option(p, "particles", "Particles", [["all", "All"], ["decreased", "Decreased"], ["minimal", "Minimal"]], Callable(),
		"Rain, snow, block chips, smoke and sparks. Fewer particles help weaker graphics, mostly in rain")
	_option(p, "water_quality", "Water", Settings.water_choices(Settings.opengl_srgb), Callable(),
		("Mirror also reflects hills, trees and creatures, and costs the most. " if not Settings.opengl_srgb else "") + "In Natural light all water mirrors the sky. In Classic light only Reflective%s, and Classic is plain with a faint shine" % (" and Mirror do" if not Settings.opengl_srgb else " does"))
	_check(p, "clouds", "Clouds")
	_check(p, "view_bobbing", "View bobbing")
	_slider(p, "brightness", "Brightness", 0, 100, 1,
		func(x: float) -> String: return "Moody" if x <= 0.0 else ("Bright" if x >= 100.0 else "%d%%" % int(x)),
		func(v: Variant) -> float: return float(v) * 100.0, func(x: float) -> float: return snappedf(x / 100.0, 0.01))

func _on_api_selected(i: int) -> void:
	W.click()
	var key := String(api_opt.get_item_metadata(i))
	if key == String(Settings.get_value("graphics_api")):
		return
	var label := api_opt.get_item_text(i)
	var current := Settings.current_api_name()
	# a renderer that needs Vulkan/DirectX is tried in a short test launch before it is kept
	if Settings.driver_for(key) != "":
		api_opt.disabled = true
		api_note.text = "Testing %s… (a small window opens for a moment)" % label
	var why: String = await Settings.try_graphics_api(key)
	if not is_instance_valid(api_opt):
		return
	api_opt.disabled = false
	if why != "":
		_select_value(api_opt, String(Settings.get_value("graphics_api")))
		api_note.text = "Now using: %s  ·  %s %s, so it wasn't switched" % [current, label, why]
		return
	api_note.text = "Now using: %s" % current
	if confirm.is_valid():
		confirm.call("Restart now to switch to %s?\nThe world is saved first." % label, "Restart now",
			func() -> void: Settings.restart_game(), false,
			func() -> void: api_note.text = "Now using: %s  ·  %s after a restart" % [current, label])

func _build_controls(page: VBoxContainer) -> void:
	page.add_theme_constant_override("separation", 10)
	kbm_block = W.vbox(0)
	kbm_block.name = "KeyboardMouse"
	page.add_child(kbm_block)
	pad_block = W.vbox(0)
	pad_block.name = "Controller"
	page.add_child(pad_block)
	_build_kbm(kbm_block)
	_build_pad(pad_block)

func _build_kbm(p: VBoxContainer) -> void:
	_section(p, "Mouse")
	_slider(p, "sensitivity", "Mouse sensitivity", 10, 300, 5, func(x: float) -> String: return "%d%%" % int(x),
		func(v: Variant) -> float: return float(v) / 0.25 * 100.0, func(x: float) -> float: return snappedf(x / 100.0 * 0.25, 0.0001))
	_check(p, "invert_y", "Invert mouse Y")
	_section(p, "Movement")
	_check(p, "toggle_sprint", "Toggle sprint", "Press once to sprint instead of holding")
	_check(p, "toggle_sneak", "Toggle crouch", "Press once to crouch instead of holding")
	_section(p, "Keys")
	for a in Settings.ACTIONS:
		var action := String(a[0])
		var b := W.button("", "", Callable(), 38)
		b.name = action
		b.custom_minimum_size.x = 220
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		b.pressed.connect(func() -> void: start_capture(action))
		key_buttons[action] = b
		_row(p, String(a[1]), b)
	p.add_child(W.spacer(10))
	var reset_row := W.hbox(10)
	var hint := W.label("Click a key, then press the new key or mouse button. Esc cancels.", "RowSub")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reset_row.add_child(hint)
	var on_reset := func() -> void:
		cancel_capture()
		Settings.reset_keys()
		_refresh_keys()
	var reset := W.button("Reset all keys", "DangerButton", on_reset, 40)
	reset.name = "reset_keys"
	reset_row.add_child(reset)
	p.add_child(reset_row)

func _build_pad(p: VBoxContainer) -> void:
	_section(p, "Controller")
	pad_status = W.label("", "ValueLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	pad_status.name = "PadStatus"
	pad_status.custom_minimum_size.x = CONTROL_W
	pad_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_row(p, "Connected", pad_status)
	_slider(p, "pad_sensitivity", "Look sensitivity", 20, 300, 5, func(x: float) -> String: return "%d%%" % int(x),
		func(v: Variant) -> float: return float(v) * 100.0, func(x: float) -> float: return snappedf(x / 100.0, 0.01))
	_option(p, "pad_curve", "Look response", [["linear", "Linear"], ["standard", "Standard"], ["precise", "Precise"]], Callable(),
		"How tilting the stick turns into turning: Precise is gentle near the middle")
	_check(p, "pad_invert_y", "Invert look Y")
	_slider(p, "pad_deadzone", "Stick deadzone", 5, 40, 1, func(x: float) -> String: return "%d%%" % int(x),
		func(v: Variant) -> float: return float(v) * 100.0, func(x: float) -> float: return snappedf(x / 100.0, 0.01))
	_check(p, "pad_turn_boost", "Turn boost", "Turning speeds up a little when you hold the stick all the way")
	_check(p, "pad_aim_assist", "Aim assist", "Looking slows a little while the crosshair is on a creature")
	_check(p, "pad_vibration", "Vibration")
	var strength := _slider(p, "pad_vibration_strength", "Vibration strength", 0, 100, 5,
		func(x: float) -> String: return "Off" if x <= 0.0 else "%d%%" % int(x),
		func(v: Variant) -> float: return float(v) * 100.0, func(x: float) -> float: return snappedf(x / 100.0, 0.01))
	strength.value_changed.connect(func(_x: float) -> void: Pad.rumble(0.5, 0.5, 0.15))
	_option(p, "pad_glyphs", "Button prompts", [["auto", "Automatic"], ["xbox", "Xbox"], ["ps", "PlayStation"], ["nintendo", "Nintendo"]],
		Callable(), "Automatic picks them from the controller's name")
	_section(p, "Controller buttons")
	for fixed in [["Move", "ls"], ["Look", "rs"], ["Pause menu", "joy:6"]]:
		var fb := W.button("", "", Callable(), 38)
		fb.name = "fixed_" + String(fixed[1]).replace(":", "_")
		fb.custom_minimum_size.x = 220
		fb.size_flags_horizontal = Control.SIZE_SHRINK_END
		fb.disabled = true
		fb.focus_mode = Control.FOCUS_NONE
		fb.set_meta("binding", fixed[1])
		pad_buttons["#" + String(fixed[1])] = fb
		_row(p, String(fixed[0]), fb)
	for a in Settings.PAD_ACTIONS:
		var action := String(a[0])
		var b := W.button("", "", Callable(), 38)
		b.name = "pad_" + action
		b.custom_minimum_size.x = 220
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		b.add_theme_constant_override("icon_max_width", 40)
		b.pressed.connect(func() -> void: start_pad_capture(action))
		pad_buttons[action] = b
		_row(p, String(a[1]), b)
	p.add_child(W.spacer(10))
	var reset_row := W.hbox(10)
	var hint := W.label("Pick an action, then press the new button. Start cancels.", "RowSub")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reset_row.add_child(hint)
	var on_reset := func() -> void:
		cancel_capture()
		Settings.reset_pad_keys()
		_refresh_pad_keys()
	var reset := W.button("Reset controller buttons", "DangerButton", on_reset, 40)
	reset.name = "reset_pad_keys"
	reset_row.add_child(reset)
	p.add_child(reset_row)

## the controller sections come first while a controller is in use
func _order_controls() -> void:
	if pad_block == null:
		return
	var page := pad_block.get_parent()
	var to := 0 if Pad.active else page.get_child_count() - 1
	if pad_block.get_index() == to:
		return
	page.move_child(pad_block, to)
	_link_rows()
	# the device just changed: start the Controls tab from its top (the section for it)
	if tabs.current_tab == TAB_NAMES.find("Controls"):
		scroll.scroll_vertical = 0

func _refresh_pad_status() -> void:
	if pad_status == null:
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		pad_status.text = "None (plug one in or pair it)"
	else:
		var n := Input.get_joy_name(Pad.device if pads.has(Pad.device) else int(pads[0]))
		pad_status.text = n if n != "" else "Controller"
		if pads.size() > 1:
			pad_status.text += "  (+%d)" % (pads.size() - 1)

func _refresh_pad_keys() -> void:
	pad_capture_changed.emit()
	var fam := Pad.glyph_family()
	for action in pad_buttons:
		var b: Button = pad_buttons[action]
		var binding := String(b.get_meta("binding")) if String(action).begins_with("#") else Settings.pad_key_for(action)
		if action == capturing_pad:
			b.text = "> Press a button <"
			b.icon = null
			b.theme_type_variation = "PrimaryButton"
			continue
		b.theme_type_variation = ""
		b.text = PadGlyphs.binding_name(binding, fam) if binding != "" else "—"
		b.icon = PadGlyphs.texture_for(binding, fam, 2) if binding != "" else null
		# the button pictures are already coloured: don't tint them with the dark text colour (QA: they
		# looked black until hovered)
		for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			b.add_theme_color_override(c, Color.WHITE)

func start_pad_capture(action: String) -> void:
	cancel_capture()
	capturing_pad = action
	_refresh_pad_keys()

func _on_device_changed(_d: Dictionary) -> void:
	_refresh_pad_keys()
	_order_controls()
	if not Pad.active and _lit_row != null:
		_light_row(null)

func _on_pad_connection(_d: Dictionary) -> void:
	_refresh_pad_status()

## controller: the row holding the focus lights up
func _on_focus_changed(c: Control) -> void:
	if not Pad.active or c == null or not is_ancestor_of(c):
		_light_row(null)
		return
	var n: Node = c
	while n != null and n != self:
		if n is PanelContainer and (n as PanelContainer).theme_type_variation == &"SettingRow":
			_light_row(n as PanelContainer)
			return
		n = n.get_parent()
	_light_row(null)

func _light_row(row: PanelContainer) -> void:
	if _lit_row == row:
		return
	if _lit_row != null and is_instance_valid(_lit_row):
		_lit_row.remove_theme_stylebox_override("panel")
	_lit_row = row
	if row != null:
		row.add_theme_stylebox_override("panel", ThemeBuilder.pad_row_box())

func _build_audio(p: VBoxContainer) -> void:
	_section(p, "Volume")
	var pct := func(x: float) -> String: return "Off" if x <= 0.0 else "%d%%" % int(x)
	var to_int := func(x: float) -> int: return int(x)
	_slider(p, "master", "Master volume", 0, 100, 1, pct, Callable(), to_int)
	_slider(p, "sfx", "Sound effects", 0, 100, 1, pct, Callable(), to_int)
	_slider(p, "music", "Music", 0, 100, 1, pct, Callable(), to_int)
	_slider(p, "ambient", "Ambient", 0, 100, 1, pct, Callable(), to_int)

func _build_interface(p: VBoxContainer) -> void:
	_section(p, "Interface")
	_option(p, "menu_scene", "Main menu", [["auto", "Auto"], ["living", "Living valley"], ["picture", "Still picture"]], Callable(),
		"What is behind the title. Auto shows the picture on the Low preset")
	_option(p, "gui_scale", "GUI scale", [[0.75, "75%"], [1.0, "100%"], [1.25, "125%"], [1.5, "150%"]])
	_check(p, "show_fps", "Show FPS")
	_check(p, "show_coords", "Show coordinates")
	_check(p, "controls_hint", "Controls card", "A short list of the main controls the next time you enter a world")
	_section(p, "Finding your way")
	_check(p, "compass", "Compass", "A strip along the top with your heading and your waypoints")
	_check(p, "minimap", "Minimap", "A round map of what's around you, top right")
	_option(p, "minimap_size", "Minimap size", [["small", "Small"], ["medium", "Medium"], ["large", "Large"]])
	_option(p, "minimap_zoom", "Minimap zoom", [[0.5, "Far"], [1.0, "Wide"], [1.5, "Medium"], [2.0, "Close"], [3.0, "Closer"], [4.0, "Closest"]],
		Callable(), "Also the = and - keys while playing")
	_check(p, "minimap_rotate", "Minimap turns with you", "Off: north is always up")
	_section(p, "Gameplay")
	_check(p, "auto_collect", "Auto-collect mined blocks", "Mined blocks go straight to your inventory instead of dropping")
	_check(p, "slow_strike", "More time to lift a fish", "Fishing: it holds the bait longer before it lets go")
	_check(p, "storm_monsters", "More monsters in thunderstorms", "Off: a storm is only weather, and you're snug indoors. On: they come out as they do at night")
	_section(p, "Playing with friends")
	_build_chat_filter(p)

## Off only after a yes to the warning; on again at once.
func _build_chat_filter(p: VBoxContainer) -> void:
	var c := _check(p, "chat_filter", "Chat filter", "Stars out swearing, insults and hate, in what you read and in what you type")
	for made in c.toggled.get_connections(): c.toggled.disconnect(made.callable)
	c.toggled.connect(func(on: bool) -> void:
		W.click()
		if on or not confirm.is_valid():
			Settings.set_value("chat_filter", on)
			return
		c.set_pressed_no_signal(true)       # it stays on until the answer is yes, however the question is closed
		confirm.call(FILTER_OFF, "Turn it off", func() -> void:
			Settings.set_value("chat_filter", false)
			if is_instance_valid(c): c.set_pressed_no_signal(false), true, Callable(), "Keep it on"))

# ── key capture ──
static func key_text(key: String) -> String:
	var l := Settings.key_label(key)
	if l.begins_with("mouse:"):
		return "Mouse " + l.substr(6)
	return l if l != "" else "—"

func _refresh_keys() -> void:
	for action in key_buttons:
		var b: Button = key_buttons[action]
		if action == capturing:
			b.text = "> Press a key <"
			b.theme_type_variation = "PrimaryButton"
		else:
			b.text = key_text(Settings.key_for(action))
			b.theme_type_variation = ""

func start_capture(action: String) -> void:
	capturing = action
	_refresh_keys()

func cancel_capture() -> void:
	if capturing != "":
		capturing = ""
		_refresh_keys()
	if capturing_pad != "":
		capturing_pad = ""
		_refresh_pad_keys()

func is_capturing() -> bool:
	return capturing != "" or capturing_pad != ""

## UIRoot feeds every input event here first while capturing; returns true when consumed
func capture_event(e: InputEvent) -> bool:
	if capturing_pad != "":
		return _capture_pad_event(e)
	if capturing == "":
		return false
	# a controller can't set a key: any of its buttons cancels (and nothing from it navigates meanwhile)
	if e is InputEventJoypadButton or e is InputEventJoypadMotion or e is InputEventAction:
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).pressed:
			cancel_capture()
		return true
	if e is InputEventKey:
		var k := e as InputEventKey
		if not k.pressed or k.echo:
			return true
		var code: int = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		if code == KEY_ESCAPE:
			cancel_capture()
			return true
		var ks := OS.get_keycode_string(code)
		if ks != "":
			Settings.bind(capturing, ks)
			W.click()
		capturing = ""
		_refresh_keys()
		return true
	if e is InputEventMouseButton:
		var m := e as InputEventMouseButton
		if not m.pressed:
			return true
		if m.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			return true
		Settings.bind(capturing, "mouse:%d" % m.button_index)
		W.click()
		capturing = ""
		_refresh_keys()
		return true
	return false

## while waiting for a controller button: the next button press binds (Start, or Escape / a click, cancels)
func _capture_pad_event(e: InputEvent) -> bool:
	if e is InputEventJoypadButton:
		var jb := e as InputEventJoypadButton
		if not jb.pressed:
			return true
		if jb.button_index == JOY_BUTTON_START or jb.button_index == JOY_BUTTON_GUIDE:
			cancel_capture()
			return true
		Settings.bind_pad(capturing_pad, "joy:%d" % jb.button_index)
		W.click()
		capturing_pad = ""
		_refresh_pad_keys()
		return true
	if e is InputEventKey:
		var k := e as InputEventKey
		if k.pressed and not k.echo and (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE):
			cancel_capture()
		return true
	if e is InputEventMouseButton:
		if (e as InputEventMouseButton).pressed and e.device != Pad.VIRTUAL_DEVICE:
			cancel_capture()
		return true
	if e is InputEventAction or e is InputEventJoypadMotion:
		return true
	return false
