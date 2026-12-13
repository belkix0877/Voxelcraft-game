extends Control
## Settings screen: tabs Graphics / Controls / Audio / Interface. Every control reads
## Settings.get_value(key) and writes Settings.set_value(key, value); presets go through
## Settings.apply_preset(), the graphics API through Settings.set_graphics_api() (+ restart prompt),
## key bindings through Settings.bind() / Settings.reset_keys().

signal back_requested

const W := preload("res://ui/widgets.gd")
const TAB_NAMES := ["Graphics", "Controls", "Audio", "Interface"]
const CONTROL_W := 340.0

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

func _init() -> void:
	name = "Settings"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_build()
	refresh()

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
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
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
	var done := W.button("Done", "PrimaryButton", func() -> void: back_requested.emit())
	done.custom_minimum_size.x = 200
	foot.add_child(done)

## fit the panel to the available area (called by UIRoot on resize / GUI scale change)
func fit(area: Vector2) -> void:
	if panel:
		panel.custom_minimum_size = Vector2(minf(900.0, area.x - 32.0), minf(640.0, area.y - 32.0))

func select_tab(i: int) -> void:
	tabs.current_tab = i
	_on_tab(i)

func _on_tab(i: int) -> void:
	for p in pages.size():
		pages[p].visible = p == i
	scroll.scroll_vertical = 0
	cancel_capture()

## re-read every control from Settings
func refresh() -> void:
	for r in refreshers:
		r.call()
	_refresh_keys()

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
		[["low", "Low"], ["medium", "Medium"], ["high", "High"], ["ultra", "Ultra"], ["custom", "Custom"]],
		on_preset, "Sets view distance, shadows and effects together")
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
	_slider(p, "sim_distance", "Simulation distance", 2, 10, 1, func(x: float) -> String: return "%d chunks" % int(x),
		Callable(), func(x: float) -> int: return int(x), false)
	_slider(p, "fov", "Field of view", 50, 110, 1, func(x: float) -> String: return "%d°" % int(x),
		Callable(), func(x: float) -> float: return float(x))
	_slider(p, "render_scale", "Render scale", 50, 100, 5, func(x: float) -> String: return "%d%%" % int(x),
		func(v: Variant) -> float: return float(v) * 100.0, func(x: float) -> float: return snappedf(x / 100.0, 0.01), false)
	_option(p, "fps_cap", "Max frame rate", [[0, "Unlimited"], [30, "30 FPS"], [60, "60 FPS"], [120, "120 FPS"], [144, "144 FPS"], [240, "240 FPS"]])
	_check(p, "vsync", "V-Sync", "Matches the monitor's refresh rate; no tearing")
	_check(p, "dynamic_resolution", "Dynamic resolution", "Lowers the 3D resolution a little when the frame rate drops below 55, and raises it again when there's room")
	_check(p, "hidpi_3d", "Full Retina / high-DPI 3D", "Draws the world at your screen's full pixel density (sharper, but up to 4× the work). Menus are always sharp")

	_section(p, "Lighting & effects")
	_option(p, "shadows", "Shadows", [["off", "Off"], ["low", "Low"], ["high", "High"], ["ultra", "Ultra"]])
	_check(p, "ssao", "Ambient occlusion", "Soft contact shadows in corners (SSAO)")
	_check(p, "smooth_lighting", "Smooth lighting")
	_check(p, "glow", "Glow")
	_check(p, "fog", "Fog")
	_check(p, "fancy_leaves", "Fancy leaves", "See-through foliage")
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

func _build_controls(p: VBoxContainer) -> void:
	_section(p, "Mouse")
	_slider(p, "sensitivity", "Mouse sensitivity", 10, 300, 5, func(x: float) -> String: return "%d%%" % int(x),
		func(v: Variant) -> float: return float(v) / 0.25 * 100.0, func(x: float) -> float: return snappedf(x / 100.0 * 0.25, 0.0001))
	_check(p, "invert_y", "Invert mouse Y")
	_section(p, "Movement")
	_check(p, "toggle_sprint", "Toggle sprint", "Press once to sprint instead of holding")
	_check(p, "toggle_sneak", "Toggle sneak", "Press once to sneak instead of holding")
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
	_option(p, "gui_scale", "GUI scale", [[0.75, "75%"], [1.0, "100%"], [1.25, "125%"], [1.5, "150%"]])
	_check(p, "show_fps", "Show FPS")
	_check(p, "show_coords", "Show coordinates")
	_section(p, "Gameplay")
	_check(p, "auto_collect", "Auto-collect mined blocks", "Mined blocks go straight to your inventory instead of dropping")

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

func is_capturing() -> bool:
	return capturing != ""

## UIRoot feeds every input event here first while capturing; returns true when consumed
func capture_event(e: InputEvent) -> bool:
	if capturing == "":
		return false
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
