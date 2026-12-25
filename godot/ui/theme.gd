class_name UITheme
extends RefCounted
## The look of every panel, button and field, built in code to go with the title screen: dark warm glass over the world,
## bone lettering, and one colour that means "here": ochre. Nothing is bevelled. Buttons are quiet washes that light up
## with an ochre bar at their left (the title's rows do the same), the one thing a screen is for is a plate of ochre.
## UITheme.build() returns the Theme the UI root uses.
##
## Type variations: PrimaryButton, DangerButton, SegButton (toggle; pressed = ochre line under it), RowButton (list rows),
## InsetPanel, HudPanel, DebugPanel, ToastPanel, ModalPanel; labels TitleLabel, HeadingLabel, FieldLabel,
## HintLabel, BoneLabel, BoneHint, HudLabel, HudSmall, SlotCount, ValueLabel, RowTitle, RowSub.

const INK := Color("1c1a16")
const BONE := Color("f3ecd9")
const BONE_DIM := Color("b9b2a0")
const OCHRE := Color("e2a63b")
const OCHRE_LO := Color("9c6b1c")
const GLOW := Color("ffd98a")              # words under the pointer
const EMBER := Color("d4573a")
const SHEET := Color(0.108, 0.097, 0.081, 0.93)      # a panel over the world
const WELL := Color(0.0, 0.0, 0.0, 0.26)             # a sunk part of a panel: lists, fields
const ROUND := 5

const SIZE_TITLE := 52
const SIZE_HEADING := 25
const SIZE_BODY := 16
const SIZE_BUTTON := 18

static var _cached: Theme

## the shared theme (built once)
static func build() -> Theme:
	if _cached == null:
		_cached = _make()
	return _cached

# ── fonts ──
static func font_body() -> Font:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 0.15
	return f

static func font_bold() -> Font:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 0.75
	return f

static func font_caps() -> Font:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 0.8
	f.spacing_glyph = 2
	return f

static func font_mono() -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "SF Mono", "Menlo", "DejaVu Sans Mono", "Liberation Mono", "Noto Sans Mono", "monospace"])
	sf.font_weight = 600
	sf.fallbacks = [ThemeDB.fallback_font]
	return sf

# ── boxes ──
## a flat box with rounded corners; `lines` = widths of the border at the left, top, right and bottom
static func plate(bg: Color, line := Color(0, 0, 0, 0), lines := Vector4i.ZERO, pad_h := 16.0, pad_v := 8.0, radius := ROUND) -> StyleBoxFlat:
	var sb := flat_box(bg, line, 0, pad_h, pad_v)
	sb.border_width_left = lines.x
	sb.border_width_top = lines.y
	sb.border_width_right = lines.z
	sb.border_width_bottom = lines.w
	sb.set_corner_radius_all(radius)
	return sb

static func flat_box(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, pad_h: float = 8.0, pad_v: float = 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

## a panel over the world: dark glass, a hairline round it and a wide soft shadow
static func sheet(pad_h := 26.0, pad_v := 22.0) -> StyleBoxFlat:
	var sb := plate(SHEET, Color(BONE, 0.13), Vector4i.ONE, pad_h, pad_v, 7)
	sb.shadow_color = Color(0, 0, 0, 0.34)
	sb.shadow_size = 22
	sb.shadow_offset = Vector2(0, 5)
	return sb

## the note beside a hovered thing: ink with an ochre edge at the left
static func note_box(pad_h := 11.0, pad_v := 7.0) -> StyleBoxFlat:
	var sb := plate(Color(0.055, 0.048, 0.04, 0.965), OCHRE, Vector4i(3, 0, 0, 0), pad_h, pad_v, 3)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 8
	return sb

static func _set_button_styles(t: Theme, type: String, boxes: Array) -> void:
	# pressed: the words sink a pixel
	(boxes[2] as StyleBoxFlat).content_margin_top += 1
	(boxes[2] as StyleBoxFlat).content_margin_bottom -= 1
	t.set_stylebox("normal", type, boxes[0])
	t.set_stylebox("hover", type, boxes[1])
	t.set_stylebox("pressed", type, boxes[2])
	t.set_stylebox("hover_pressed", type, boxes[2])
	t.set_stylebox("disabled", type, boxes[3])

static func _button_colours(t: Theme, type: String, rest: Color, hot: Color, down: Color, off: Color) -> void:
	t.set_color("font_color", type, rest)
	t.set_color("font_focus_color", type, rest)
	t.set_color("font_hover_color", type, hot)
	t.set_color("font_pressed_color", type, down)
	t.set_color("font_hover_pressed_color", type, down)
	t.set_color("font_disabled_color", type, off)

static func _focus_box() -> StyleBoxFlat:
	var f := plate(Color(0, 0, 0, 0), Color(OCHRE, 0.9), Vector4i(2, 2, 2, 2), 0, 0, ROUND + 2)
	f.draw_center = false
	f.set_expand_margin_all(3)
	return f

## the focus ring while a controller is in use: brighter, thicker and glowing, so the focused control
## reads from the sofa (the mouse never needs it, so the plain ring stays for mouse and keyboard)
static func pad_focus_box(expand: float = 4.0) -> StyleBoxFlat:
	var f := plate(Color(0, 0, 0, 0), Color("ffd27a"), Vector4i(3, 3, 3, 3), 0, 0, ROUND + 2)
	f.draw_center = false
	f.set_expand_margin_all(expand)
	f.shadow_color = Color(OCHRE, 0.55)
	f.shadow_size = 7
	return f

## a setting row with the focus in it (controller): an ochre bar on the left and a light wash
static func pad_row_box() -> StyleBoxFlat:
	var sb := flat_box(Color(1.0, 0.86, 0.55, 0.12), Color("ffd27a"), 0, 10, 5)
	sb.border_width_left = 4
	sb.border_width_bottom = 1
	sb.border_color = Color("ffd27a")
	return sb

static var pad_mode := false

## switches the shared theme's focus styles between mouse/keyboard and controller
static func set_pad_mode(on: bool) -> void:
	var t := build()
	pad_mode = on
	for type in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("focus", type, pad_focus_box() if on else _focus_box())
	if on:
		t.set_stylebox("focus", "RowButton", pad_focus_box(2.0))
	else:
		t.set_stylebox("focus", "RowButton", StyleBoxEmpty.new())
	t.set_stylebox("tab_focus", "TabBar", pad_focus_box(2.0) if on else _focus_box())

# ── icons, drawn smooth ──
## An icon painted by `at` (a point in points -> its colour) at the screen's own density, so it's as sharp as the lettering.
static func _icon(w: int, h: int, at: Callable) -> ImageTexture:
	var k := maxi(1, ceili(_density()))
	var img := Image.create(w * k, h * k, false, Image.FORMAT_RGBA8)
	for y in h * k:
		for x in w * k:
			img.set_pixel(x, y, at.call(Vector2(x + 0.5, y + 0.5) / k, 1.0 / k))
	var t := ImageTexture.create_from_image(img)
	t.set_size_override(Vector2i(w, h))
	return t

static func _density() -> float:
	return 1.0 if DisplayServer.get_name() == "headless" else Settings.screen_scale(DisplayServer.window_get_current_screen())

## how much of a point is inside a shape `d` away from its edge (inside is negative); `px` = one screen pixel
static func _in(d: float, px: float) -> float:
	return clampf(0.5 - d / px, 0.0, 1.0)

static func _round(p: Vector2, r: Rect2, radius: float) -> float:
	var q := (p - r.get_center()).abs() - r.size * 0.5 + Vector2(radius, radius)
	return q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - radius

static func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

static func _over(under: Color, c: Color, a: float) -> Color:
	return under.blend(Color(c, c.a * a))

## the switch: a rounded track that fills with ochre, and a bone knob
static func switch_icon(on: bool, disabled: bool) -> ImageTexture:
	var fade := 0.4 if disabled else 1.0
	return _icon(46, 26, func(p: Vector2, px: float) -> Color:
		var d := _round(p, Rect2(1, 2, 44, 22), 11.0)
		var c := Color(OCHRE if on else BONE, 0.0)
		c = _over(c, Color(OCHRE, 0.95) if on else Color(BONE, 0.16), _in(d, px))
		if not on: c = _over(c, Color(BONE, 0.35), _in(absf(d + 0.75) - 0.75, px))
		c = _over(c, BONE if on else BONE_DIM, _in(p.distance_to(Vector2(34 if on else 12, 13)) - 8.0, px))
		c.a *= fade
		return c)

## CheckBox square, with a tick
static func check_icon(on: bool, disabled: bool) -> ImageTexture:
	var fade := 0.4 if disabled else 1.0
	return _icon(24, 24, func(p: Vector2, px: float) -> Color:
		var d := _round(p, Rect2(2, 2, 20, 20), 4.0)
		var c := Color(OCHRE if on else BONE, 0.0)
		c = _over(c, OCHRE if on else Color(BONE, 0.08), _in(d, px))
		if on: c = _over(c, INK, _in(minf(_seg(p, Vector2(7, 12.5), Vector2(10.6, 16)), _seg(p, Vector2(10.6, 16), Vector2(17, 8.4))) - 1.3, px))
		else: c = _over(c, Color(BONE, 0.45), _in(absf(d + 0.75) - 0.75, px))
		c.a *= fade
		return c)

static func arrow_icon(color: Color) -> ImageTexture:
	return _icon(14, 9, func(p: Vector2, px: float) -> Color:
		return Color(color, color.a * _in(minf(_seg(p, Vector2(2, 2), Vector2(7, 7)), _seg(p, Vector2(7, 7), Vector2(12, 2))) - 0.95, px)))

static func cross_icon(color: Color) -> ImageTexture:
	return _icon(14, 14, func(p: Vector2, px: float) -> Color:
		return Color(color, color.a * _in(minf(_seg(p, Vector2(2.5, 2.5), Vector2(11.5, 11.5)), _seg(p, Vector2(11.5, 2.5), Vector2(2.5, 11.5))) - 1.1, px)))

static func grabber_icon(fill: Color) -> ImageTexture:
	return _icon(12, 22, func(p: Vector2, px: float) -> Color:
		var c := _over(Color(0, 0, 0, 0), Color(0, 0, 0, 0.4), _in(_round(p, Rect2(1, 2, 10, 20), 4.0), px))
		return _over(c, fill, _in(_round(p, Rect2(1, 1, 10, 19), 4.0), px)))

static func dot_icon(color: Color) -> ImageTexture:
	return _icon(12, 12, func(p: Vector2, px: float) -> Color: return Color(color, color.a * _in(p.distance_to(Vector2(6, 6)) - 3.2, px)))

static func _blank(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)

# ── the theme ──
static func _make() -> Theme:
	var t := Theme.new()
	var body := font_body()
	var bold := font_bold()
	var caps := font_caps()
	var mono := font_mono()
	t.default_font = body
	t.default_font_size = SIZE_BODY
	var bar := Vector4i(3, 0, 0, 0)          # the ochre bar at the left of what's under the pointer
	var under := Vector4i(0, 0, 0, 2)

	# buttons
	for type in ["Button", "OptionButton", "MenuButton"]:
		_set_button_styles(t, type, [plate(Color(BONE, 0.09)), plate(Color(OCHRE, 0.2), OCHRE, bar), plate(Color(OCHRE, 0.32), OCHRE, bar), plate(Color(BONE, 0.04))])
		t.set_stylebox("focus", type, _focus_box())
		t.set_font("font", type, bold)
		t.set_font_size("font_size", type, SIZE_BUTTON)
		_button_colours(t, type, BONE, GLOW, GLOW, Color(BONE, 0.32))
		t.set_color("icon_normal_color", type, Color.WHITE)
		t.set_constant("h_separation", type, 8)
		t.set_constant("outline_size", type, 0)
	t.set_type_variation("PrimaryButton", "Button")
	_set_button_styles(t, "PrimaryButton", [plate(OCHRE, OCHRE_LO, Vector4i(0, 0, 0, 3)), plate(Color("f0bd5c"), OCHRE_LO, Vector4i(0, 0, 0, 3)),
			plate(OCHRE.darkened(0.08), OCHRE_LO, Vector4i(0, 0, 0, 1)), plate(Color(OCHRE, 0.2))])
	_button_colours(t, "PrimaryButton", INK, INK, INK, Color(BONE, 0.32))
	t.set_type_variation("DangerButton", "Button")
	_set_button_styles(t, "DangerButton", [plate(Color(EMBER, 0.24)), plate(Color(EMBER, 0.62), Color("ff9a7d"), bar), plate(Color(EMBER, 0.8), Color("ff9a7d"), bar), plate(Color(EMBER, 0.08))])
	_button_colours(t, "DangerButton", Color("ffc3b2"), Color.WHITE, Color.WHITE, Color(BONE, 0.32))

	# a choice of a few (game mode, item kinds): the chosen one is lit, with a line under it
	t.set_type_variation("SegButton", "Button")
	_set_button_styles(t, "SegButton", [plate(Color(BONE, 0.07), OCHRE, Vector4i.ZERO, 16, 8, 0), plate(Color(BONE, 0.15), Color(BONE, 0.4), under, 16, 8, 0),
			plate(Color(OCHRE, 0.26), OCHRE, Vector4i(0, 0, 0, 3), 16, 8, 0), plate(Color(BONE, 0.03), OCHRE, Vector4i.ZERO, 16, 8, 0)])
	_button_colours(t, "SegButton", BONE_DIM, BONE, GLOW, Color(BONE, 0.32))

	# list rows (world list)
	t.set_type_variation("RowButton", "Button")
	var row_p := plate(Color(OCHRE, 0.2), OCHRE, Vector4i(4, 0, 0, 0), 12, 8)
	t.set_stylebox("normal", "RowButton", plate(Color(BONE, 0.05), OCHRE, Vector4i.ZERO, 12, 8))
	t.set_stylebox("hover", "RowButton", plate(Color(BONE, 0.12), OCHRE, Vector4i.ZERO, 12, 8))
	t.set_stylebox("pressed", "RowButton", row_p)
	t.set_stylebox("hover_pressed", "RowButton", row_p)
	t.set_stylebox("focus", "RowButton", StyleBoxEmpty.new())

	# a theme's default font answers for every type, so variations must name their font and size
	for v in ["PrimaryButton", "DangerButton", "SegButton", "RowButton"]:
		t.set_font("font", v, bold)
		t.set_font_size("font_size", v, SIZE_BUTTON)

	# panels
	t.set_stylebox("panel", "Panel", sheet())
	t.set_stylebox("panel", "PanelContainer", sheet())
	t.set_type_variation("ModalPanel", "PanelContainer")
	t.set_stylebox("panel", "ModalPanel", sheet(28, 24))
	t.set_type_variation("InsetPanel", "PanelContainer")
	t.set_stylebox("panel", "InsetPanel", plate(WELL, Color(0, 0, 0, 0), Vector4i.ZERO, 8, 8))
	t.set_type_variation("HudPanel", "PanelContainer")
	t.set_stylebox("panel", "HudPanel", plate(Color(0, 0, 0, 0), Color(0, 0, 0, 0), Vector4i.ZERO, 3, 3))
	t.set_type_variation("DebugPanel", "PanelContainer")
	t.set_stylebox("panel", "DebugPanel", plate(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), Vector4i.ZERO, 10, 7))
	t.set_type_variation("ToastPanel", "PanelContainer")
	t.set_stylebox("panel", "ToastPanel", plate(Color(0.055, 0.048, 0.04, 0.84), OCHRE, Vector4i(4, 0, 0, 0), 12, 6, 3))
	t.set_type_variation("SettingRow", "PanelContainer")
	t.set_stylebox("panel", "SettingRow", plate(Color(0, 0, 0, 0), Color(BONE, 0.08), Vector4i(0, 0, 0, 1), 10, 5, 0))

	# labels
	t.set_color("font_color", "Label", BONE)
	t.set_font("font", "Label", body)
	t.set_font_size("font_size", "Label", SIZE_BODY)
	t.set_constant("line_spacing", "Label", 2)
	_label_var(t, "TitleLabel", bold, SIZE_TITLE, BONE, 2, Vector2i(0, 4))
	_label_var(t, "HeadingLabel", bold, SIZE_HEADING, BONE)
	_label_var(t, "FieldLabel", caps, 13, BONE_DIM)
	_label_var(t, "SectionLabel", caps, 14, OCHRE)
	_label_var(t, "HintLabel", body, 14, BONE_DIM)
	_label_var(t, "BoneLabel", bold, 17, BONE, 0, Vector2i(0, 2))
	_label_var(t, "BoneHint", body, 13, Color(BONE, 0.85), 0, Vector2i(0, 1))
	_label_var(t, "SettingLabel", body, 16, BONE)
	_label_var(t, "ValueLabel", mono, 15, BONE)
	_label_var(t, "RowTitle", bold, 18, BONE)
	_label_var(t, "RowSub", body, 14, BONE_DIM)
	_label_var(t, "HudLabel", bold, 17, BONE, 0, Vector2i(0, 2))
	t.set_color("font_outline_color", "HudLabel", Color(0.06, 0.05, 0.04, 0.9))
	t.set_constant("outline_size", "HudLabel", 5)
	_label_var(t, "HudSmall", mono, 14, BONE, 0, Vector2i(1, 1))
	t.set_color("font_outline_color", "HudSmall", Color(0, 0, 0, 0.85))
	t.set_constant("outline_size", "HudSmall", 4)
	_label_var(t, "SlotCount", bold, 15, BONE, 0, Vector2i(0, 1))
	t.set_color("font_shadow_color", "SlotCount", Color(0, 0, 0, 0.7))
	t.set_color("font_outline_color", "SlotCount", Color(0.06, 0.05, 0.04, 0.85))
	t.set_constant("outline_size", "SlotCount", 4)

	# text fields: a line to write on
	var field := plate(WELL, Color(BONE, 0.28), under, 12, 8, 3)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", plate(Color(0, 0, 0, 0.36), OCHRE, under, 12, 8, 3))
	t.set_stylebox("read_only", "LineEdit", field)
	t.set_font("font", "LineEdit", body)
	t.set_font_size("font_size", "LineEdit", 17)
	t.set_color("font_color", "LineEdit", BONE)
	t.set_color("font_placeholder_color", "LineEdit", Color(BONE, 0.42))
	t.set_color("caret_color", "LineEdit", OCHRE)
	t.set_color("selection_color", "LineEdit", Color(OCHRE, 0.4))
	t.set_color("font_selected_color", "LineEdit", Color.WHITE)
	t.set_constant("caret_width", "LineEdit", 2)

	# sliders
	t.set_stylebox("slider", "HSlider", plate(Color(BONE, 0.17), Color(0, 0, 0, 0), Vector4i.ZERO, 0, 2, 2))
	t.set_stylebox("grabber_area", "HSlider", plate(Color("c08a2c"), Color(0, 0, 0, 0), Vector4i.ZERO, 0, 2, 2))
	t.set_stylebox("grabber_area_highlight", "HSlider", plate(OCHRE, Color(0, 0, 0, 0), Vector4i.ZERO, 0, 2, 2))
	t.set_icon("grabber", "HSlider", grabber_icon(BONE))
	t.set_icon("grabber_highlight", "HSlider", grabber_icon(GLOW))
	t.set_icon("grabber_disabled", "HSlider", grabber_icon(Color("6b675d")))
	t.set_icon("tick", "HSlider", _blank(1, 1))
	t.set_constant("center_grabber", "HSlider", 0)
	t.set_constant("grabber_offset", "HSlider", 0)

	# switches and check boxes
	var empty := StyleBoxEmpty.new()
	for type in ["CheckButton", "CheckBox"]:
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(s, type, empty)
		t.set_stylebox("focus", type, _focus_box())
		t.set_font("font", type, body)
		t.set_font_size("font_size", type, SIZE_BODY)
		_button_colours(t, type, BONE, GLOW, BONE, Color(BONE, 0.32))
		t.set_constant("h_separation", type, 10)
	for on in [true, false]:
		var is_on := "checked" if on else "unchecked"
		for mirrored in ["", "_mirrored"]:
			t.set_icon(is_on + mirrored, "CheckButton", switch_icon(on, false))
			t.set_icon(is_on + "_disabled" + mirrored, "CheckButton", switch_icon(on, true))
		t.set_icon(is_on, "CheckBox", check_icon(on, false))
		t.set_icon(is_on + "_disabled", "CheckBox", check_icon(on, true))
		t.set_icon("radio_" + is_on, "CheckBox", check_icon(on, false))

	# option buttons + their popup list
	t.set_icon("arrow", "OptionButton", arrow_icon(BONE))
	t.set_constant("arrow_margin", "OptionButton", 14)
	t.set_constant("modulate_arrow", "OptionButton", 1)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBox = t.get_stylebox(s, "OptionButton").duplicate()
		sb.content_margin_right = 40
		sb.content_margin_left = 14
		t.set_stylebox(s, "OptionButton", sb)
	t.set_stylebox("panel", "PopupMenu", flat_box(Color("1b1814"), Color(0.34, 0.31, 0.26), 1, 5, 5))
	t.set_stylebox("hover", "PopupMenu", plate(Color(OCHRE, 0.24), OCHRE, bar, 8, 4, 0))
	t.set_stylebox("separator", "PopupMenu", flat_box(Color(BONE, 0.14), Color(0, 0, 0, 0), 0, 0, 1))
	t.set_font("font", "PopupMenu", bold)
	t.set_font_size("font_size", "PopupMenu", 16)
	t.set_color("font_color", "PopupMenu", BONE)
	t.set_color("font_hover_color", "PopupMenu", GLOW)
	t.set_color("font_disabled_color", "PopupMenu", Color(BONE, 0.32))
	t.set_constant("v_separation", "PopupMenu", 10)
	t.set_constant("item_start_padding", "PopupMenu", 10)
	t.set_constant("item_end_padding", "PopupMenu", 10)
	var chosen := dot_icon(OCHRE)
	var other := _blank(12, 12)
	t.set_icon("radio_checked", "PopupMenu", chosen)
	t.set_icon("radio_unchecked", "PopupMenu", other)
	t.set_icon("checked", "PopupMenu", chosen)
	t.set_icon("unchecked", "PopupMenu", other)

	# tabs: words, with an ochre line under the open one
	var tab_un := plate(Color(0, 0, 0, 0), Color(BONE, 0.16), under, 18, 7, 0)
	t.set_stylebox("tab_selected", "TabBar", plate(Color(OCHRE, 0.12), OCHRE, Vector4i(0, 0, 0, 3), 18, 7, 0))
	t.set_stylebox("tab_unselected", "TabBar", tab_un)
	t.set_stylebox("tab_hovered", "TabBar", plate(Color(BONE, 0.08), Color(BONE, 0.4), under, 18, 7, 0))
	t.set_stylebox("tab_disabled", "TabBar", tab_un)
	t.set_stylebox("tab_focus", "TabBar", _focus_box())
	t.set_font("font", "TabBar", bold)
	t.set_font_size("font_size", "TabBar", 17)
	t.set_color("font_selected_color", "TabBar", GLOW)
	t.set_color("font_unselected_color", "TabBar", BONE_DIM)
	t.set_color("font_hovered_color", "TabBar", BONE)
	t.set_color("font_disabled_color", "TabBar", Color(BONE, 0.32))
	t.set_constant("h_separation", "TabBar", 6)
	t.set_constant("outline_size", "TabBar", 0)

	# scrollbars: a thin line
	for type in ["VScrollBar", "HScrollBar"]:
		var vertical: bool = type == "VScrollBar"
		var sc := plate(Color(BONE, 0.05), Color(0, 0, 0, 0), Vector4i.ZERO, 4 if vertical else 0, 0 if vertical else 4, 4)
		t.set_stylebox("scroll", type, sc)
		t.set_stylebox("scroll_focus", type, sc)
		t.set_stylebox("grabber", type, plate(Color(BONE, 0.3), Color(0, 0, 0, 0), Vector4i.ZERO, 4, 4, 4))
		t.set_stylebox("grabber_highlight", type, plate(Color(BONE, 0.55), Color(0, 0, 0, 0), Vector4i.ZERO, 4, 4, 4))
		t.set_stylebox("grabber_pressed", type, plate(OCHRE, Color(0, 0, 0, 0), Vector4i.ZERO, 4, 4, 4))
		for ic in ["increment", "increment_highlight", "increment_pressed", "decrement", "decrement_highlight", "decrement_pressed"]:
			t.set_icon(ic, type, _blank(1, 1))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())

	# progress bar
	t.set_stylebox("background", "ProgressBar", plate(Color(BONE, 0.14), Color(0, 0, 0, 0), Vector4i.ZERO, 0, 0, 3))
	t.set_stylebox("fill", "ProgressBar", plate(OCHRE, Color(0, 0, 0, 0), Vector4i.ZERO, 0, 0, 3))
	t.set_font("font", "ProgressBar", bold)
	t.set_color("font_color", "ProgressBar", BONE)

	# separators, tooltips, containers
	var line := StyleBoxLine.new()
	line.color = Color(BONE, 0.14)
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", 12)
	t.set_stylebox("panel", "TooltipPanel", note_box())
	t.set_color("font_color", "TooltipLabel", BONE)
	t.set_font("font", "TooltipLabel", bold)
	t.set_font_size("font_size", "TooltipLabel", 14)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 10)
	return t

static func _label_var(t: Theme, name: String, font: Font, size: int, color: Color, shadow_outline: int = -1, shadow: Vector2i = Vector2i.ZERO) -> void:
	t.set_type_variation(name, "Label")
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, color)
	if shadow != Vector2i.ZERO:
		t.set_color("font_shadow_color", name, Color(0, 0, 0, 0.6))
		t.set_constant("shadow_offset_x", name, shadow.x)
		t.set_constant("shadow_offset_y", name, shadow.y)
		if shadow_outline >= 0:
			t.set_constant("shadow_outline_size", name, shadow_outline)
