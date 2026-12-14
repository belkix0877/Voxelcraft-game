class_name UITheme
extends RefCounted
## The "granite & ochre" look of the old web UI, built in code: chunky bevelled panels and buttons
## (pixel-art 9-patch textures generated at startup), ochre primary buttons, ember danger buttons,
## dark inset slots and fields. UITheme.build() returns the Theme the UI root uses.
##
## Type variations: PrimaryButton, DangerButton, SegButton (toggle; pressed = moss), RowButton (list rows),
## InsetPanel, HudPanel, DebugPanel, ToastPanel, ModalPanel; labels TitleLabel, HeadingLabel, FieldLabel,
## HintLabel, BoneLabel, BoneHint, HudLabel, HudSmall, SlotCount, ValueLabel, RowTitle, RowSub.

const GRANITE := Color("8a867c")
const GRANITE_HI := Color("bdb8aa")
const GRANITE_LO := Color("4c4942")
const SLOT := Color("3a3833")
const SLOT_HI := Color("6b675d")
const INK := Color("1c1a16")
const BONE := Color("f3ecd9")
const OCHRE := Color("e2a63b")
const OCHRE_LO := Color("9c6b1c")
const MOSS := Color("6f9a3e")
const EMBER := Color("d4573a")
const BONE_DIM := Color("b9b2a0")

const SIZE_TITLE := 52
const SIZE_HEADING := 22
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

# ── pixel-art 9-patch boxes ──
## A bevelled box like the CSS ".panel"/".btn": outer ink ring, light top-left edge, dark bottom-right edge,
## flat fill, optional hard drop shadow below. `inset` swaps the bevel (sunken slot / field).
static func bevel_image(fill: Color, hi: Color, lo: Color, outer: Color, ow: int, bw: int, shadow: int = 0) -> Image:
	var w := (ow + bw) * 2 + 2
	var img := Image.create(w, w + shadow, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	draw_bevel(img, Rect2i(0, 0, w, w), fill, hi, lo, outer, ow, bw)
	for y in range(w, w + shadow):
		for x in range(1, w):
			img.set_pixel(x, y, Color(0, 0, 0, 0.32))
	return img

## paints a bevelled box into `img` inside rect `r`
static func draw_bevel(img: Image, r: Rect2i, fill: Color, hi: Color, lo: Color, outer: Color, ow: int, bw: int) -> void:
	var m := ow + bw
	for y in r.size.y:
		for x in r.size.x:
			var dl := x
			var dt := y
			var dr := r.size.x - 1 - x
			var db := r.size.y - 1 - y
			var c := fill
			if ow > 0 and min(min(dl, dt), min(dr, db)) < ow:
				c = outer
				# nibble the outer corners for a chunky rounded look
				if ow >= 2 and (dl == 0 or dr == 0) and (dt == 0 or db == 0):
					continue
			elif min(min(dl, dt), min(dr, db)) < m:
				c = hi if min(dl, dt) <= min(dr, db) else lo
			img.set_pixel(r.position.x + x, r.position.y + y, c)

static func bevel_box(fill: Color, hi: Color, lo: Color, outer: Color = INK, ow: int = 2, bw: int = 3,
		pad_h: float = 14.0, pad_v: float = 8.0, shadow: int = 0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(bevel_image(fill, hi, lo, outer, ow, bw, shadow))
	var m := ow + bw
	sb.texture_margin_left = m
	sb.texture_margin_top = m
	sb.texture_margin_right = m
	sb.texture_margin_bottom = m + shadow
	sb.expand_margin_bottom = shadow
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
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

## the three-tone bevel of a button in a colour family: [normal, hover, pressed, disabled]
static func _button_boxes(fill: Color, hi: Color, lo: Color, hover_fill: Color) -> Array:
	var normal := bevel_box(fill, hi, lo, INK, 2, 3, 16, 8)
	var hover := bevel_box(hover_fill, hi.lightened(0.1), lo, INK, 2, 3, 16, 8)
	# pressed: bevel flips and the label sinks 2 px
	var pressed := bevel_box(fill.darkened(0.08), lo, hi, INK, 2, 3, 16, 8)
	pressed.content_margin_top = 10
	pressed.content_margin_bottom = 6
	var disabled := bevel_box(fill.lerp(GRANITE_LO, 0.35), fill.lerp(GRANITE_LO, 0.2), fill.lerp(GRANITE_LO, 0.6), Color(INK, 0.7), 2, 3, 16, 8)
	return [normal, hover, pressed, disabled]

static func _set_button_styles(t: Theme, type: String, boxes: Array) -> void:
	t.set_stylebox("normal", type, boxes[0])
	t.set_stylebox("hover", type, boxes[1])
	t.set_stylebox("pressed", type, boxes[2])
	t.set_stylebox("hover_pressed", type, boxes[2])
	t.set_stylebox("disabled", type, boxes[3])

static func _focus_box() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = OCHRE
	f.set_border_width_all(3)
	f.set_expand_margin_all(3)
	return f

## the focus ring while a controller is in use: brighter, thicker and glowing, so the focused control
## reads from the sofa (the mouse never needs it, so the plain ring stays for mouse and keyboard)
static func pad_focus_box(expand: float = 4.0) -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = Color("ffd27a")
	f.set_border_width_all(3)
	f.set_expand_margin_all(expand)
	f.set_corner_radius_all(3)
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

# ── generated icons ──
static func _tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)

static func _blank(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img

## toggle switch for CheckButton: dark track (off) or moss (on), granite knob
static func switch_icon(on: bool, disabled: bool) -> ImageTexture:
	var w := 48
	var h := 26
	var img := _blank(w, h)
	img.fill_rect(Rect2i(1, 0, w - 2, h), INK)
	img.fill_rect(Rect2i(0, 1, w, h - 2), INK)
	var track := MOSS if on else SLOT
	img.fill_rect(Rect2i(2, 2, w - 4, h - 4), track)
	img.fill_rect(Rect2i(2, 2, w - 4, 2), track.darkened(0.3))  # inner shadow
	var kx := w - 2 - 20 if on else 2
	img.fill_rect(Rect2i(kx, 2, 20, h - 4), INK)
	draw_bevel(img, Rect2i(kx + 1, 3, 18, h - 6), GRANITE_HI if on else GRANITE, BONE if on else GRANITE_HI, GRANITE_LO, INK, 0, 2)
	if on:
		# a little light mark on the track
		img.fill_rect(Rect2i(9, 10, 3, 6), BONE)
	else:
		img.fill_rect(Rect2i(w - 15, 10, 6, 6), SLOT_HI)
		img.fill_rect(Rect2i(w - 14, 11, 4, 4), SLOT)
	if disabled:
		_fade(img, 0.45)
	return _tex(img)

## CheckBox square (or radio diamond-ish square)
static func check_icon(on: bool, disabled: bool) -> ImageTexture:
	var s := 24
	var img := _blank(s, s)
	img.fill_rect(Rect2i(1, 0, s - 2, s), INK)
	img.fill_rect(Rect2i(0, 1, s, s - 2), INK)
	img.fill_rect(Rect2i(2, 2, s - 4, s - 4), SLOT)
	img.fill_rect(Rect2i(2, 2, s - 4, 3), Color("22201c"))
	if on:
		var mark := ["..........X.", ".........XX.", "........XX..", "X......XX...", "XX....XX....", ".XX..XX.....", "..XXXX......", "...XX......."]
		for y in mark.size():
			for x in mark[y].length():
				if mark[y][x] == "X":
					img.fill_rect(Rect2i(5 + x, 7 + y, 2, 2), OCHRE)
	if disabled:
		_fade(img, 0.45)
	return _tex(img)

static func arrow_icon(color: Color) -> ImageTexture:
	var img := _blank(14, 9)
	for r in 7:
		img.fill_rect(Rect2i(r, r + 1, 14 - r * 2, 1), color)
	return _tex(img)

static func grabber_icon(fill: Color) -> ImageTexture:
	var img := _blank(16, 26)
	draw_bevel(img, Rect2i(0, 0, 16, 26), fill, fill.lightened(0.35), fill.darkened(0.45), INK, 2, 2)
	img.fill_rect(Rect2i(7, 8, 2, 10), fill.darkened(0.4))
	return _tex(img)

static func _fade(img: Image, a: float) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			c.a *= a
			img.set_pixel(x, y, c)

# ── the theme ──
static func _make() -> Theme:
	var t := Theme.new()
	var body := font_body()
	var bold := font_bold()
	var caps := font_caps()
	var mono := font_mono()
	t.default_font = body
	t.default_font_size = SIZE_BODY

	# buttons
	var std := _button_boxes(Color("a7a294"), Color("d3cebf"), Color("5d5a52"), Color("b8b3a4"))
	var pri := _button_boxes(OCHRE, Color("f6cf80"), OCHRE_LO, Color("eeb54d"))
	var dan := _button_boxes(Color("c9705c"), Color("eba08e"), Color("7d3526"), Color("d6806c"))
	for type in ["Button", "OptionButton", "MenuButton"]:
		_set_button_styles(t, type, std)
		t.set_stylebox("focus", type, _focus_box())
		t.set_font("font", type, bold)
		t.set_font_size("font_size", type, SIZE_BUTTON)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(c, type, INK)
		t.set_color("font_disabled_color", type, Color(INK, 0.45))
		t.set_color("icon_normal_color", type, INK)
		t.set_constant("h_separation", type, 8)
		t.set_constant("outline_size", type, 0)
	t.set_type_variation("PrimaryButton", "Button")
	_set_button_styles(t, "PrimaryButton", pri)
	t.set_type_variation("DangerButton", "Button")
	_set_button_styles(t, "DangerButton", dan)

	# segmented toggle (game mode): pressed = moss with bone text
	t.set_type_variation("SegButton", "Button")
	var seg_on := bevel_box(MOSS, MOSS.lightened(0.3), MOSS.darkened(0.45), INK, 2, 3, 16, 8)
	seg_on.content_margin_top = 10
	seg_on.content_margin_bottom = 6
	t.set_stylebox("normal", "SegButton", std[0])
	t.set_stylebox("hover", "SegButton", std[1])
	t.set_stylebox("pressed", "SegButton", seg_on)
	t.set_stylebox("hover_pressed", "SegButton", seg_on)
	t.set_color("font_pressed_color", "SegButton", BONE)
	t.set_color("font_hover_pressed_color", "SegButton", BONE)

	# list rows (world list): dark slots that light up, ochre border when selected
	t.set_type_variation("RowButton", "Button")
	var row_n := flat_box(Color("45423b"), Color("2c2a25"), 2, 12, 8)
	var row_h := flat_box(Color("57544c"), Color("6b675d"), 2, 12, 8)
	var row_p := flat_box(Color("5a4a2c"), OCHRE, 3, 12, 8)
	t.set_stylebox("normal", "RowButton", row_n)
	t.set_stylebox("hover", "RowButton", row_h)
	t.set_stylebox("pressed", "RowButton", row_p)
	t.set_stylebox("hover_pressed", "RowButton", row_p)
	t.set_stylebox("focus", "RowButton", StyleBoxEmpty.new())

	# a theme's default font answers for every type, so variations must name their font and size
	for v in ["PrimaryButton", "DangerButton", "SegButton", "RowButton"]:
		t.set_font("font", v, bold)
		t.set_font_size("font_size", v, SIZE_BUTTON)

	# panels
	var granite := bevel_box(GRANITE, GRANITE_HI, GRANITE_LO, INK, 3, 3, 26, 22, 8)
	t.set_stylebox("panel", "Panel", granite)
	t.set_stylebox("panel", "PanelContainer", granite)
	t.set_type_variation("ModalPanel", "PanelContainer")
	t.set_stylebox("panel", "ModalPanel", bevel_box(GRANITE, GRANITE_HI, GRANITE_LO, INK, 3, 3, 26, 22, 10))
	t.set_type_variation("InsetPanel", "PanelContainer")
	t.set_stylebox("panel", "InsetPanel", bevel_box(SLOT, Color("22201c"), SLOT_HI, INK, 0, 3, 6, 6))
	t.set_type_variation("HudPanel", "PanelContainer")
	t.set_stylebox("panel", "HudPanel", flat_box(Color(0.11, 0.1, 0.086, 0.72), INK, 2, 3, 3))
	t.set_type_variation("DebugPanel", "PanelContainer")
	t.set_stylebox("panel", "DebugPanel", flat_box(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 0, 10, 7))
	t.set_type_variation("ToastPanel", "PanelContainer")
	var toast := flat_box(Color(0.11, 0.1, 0.086, 0.86), OCHRE, 0, 12, 6)
	toast.border_width_left = 4
	t.set_stylebox("panel", "ToastPanel", toast)
	t.set_type_variation("SettingRow", "PanelContainer")
	var srow := flat_box(Color(0, 0, 0, 0), Color("4c4942"), 0, 10, 5)
	srow.border_width_bottom = 1
	t.set_stylebox("panel", "SettingRow", srow)

	# labels
	t.set_color("font_color", "Label", INK)
	t.set_font("font", "Label", body)
	t.set_font_size("font_size", "Label", SIZE_BODY)
	t.set_constant("line_spacing", "Label", 2)
	_label_var(t, "TitleLabel", bold, SIZE_TITLE, BONE, 2, Vector2i(0, 4))
	_label_var(t, "HeadingLabel", caps, SIZE_HEADING, INK)
	_label_var(t, "FieldLabel", caps, 13, INK)
	_label_var(t, "SectionLabel", caps, 14, OCHRE)
	_label_var(t, "HintLabel", body, 14, Color("2d2a24"))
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
	_label_var(t, "SlotCount", bold, 16, Color.WHITE, 0, Vector2i(2, 2))
	t.set_color("font_shadow_color", "SlotCount", Color("2a2620"))
	t.set_color("font_outline_color", "SlotCount", Color(0.1, 0.09, 0.07, 0.8))
	t.set_constant("outline_size", "SlotCount", 3)

	# text fields
	var field := bevel_box(SLOT, GRANITE_LO, SLOT_HI, INK, 0, 3, 10, 8)
	var field_focus := bevel_box(SLOT, OCHRE_LO, OCHRE, INK, 0, 3, 10, 8)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_stylebox("read_only", "LineEdit", field)
	t.set_font("font", "LineEdit", mono)
	t.set_font_size("font_size", "LineEdit", 16)
	t.set_color("font_color", "LineEdit", BONE)
	t.set_color("font_placeholder_color", "LineEdit", Color("9b968a"))
	t.set_color("caret_color", "LineEdit", OCHRE)
	t.set_color("selection_color", "LineEdit", Color(OCHRE, 0.4))
	t.set_color("font_selected_color", "LineEdit", Color.WHITE)
	t.set_constant("caret_width", "LineEdit", 2)

	# sliders
	var track := flat_box(INK, SLOT_HI, 2, 0, 5)
	var filled := flat_box(OCHRE_LO, INK, 2, 0, 5)
	filled.border_color = Color("6b4a14")
	var filled_hi := flat_box(OCHRE, INK, 2, 0, 5)
	filled_hi.border_color = OCHRE_LO
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled_hi)
	t.set_icon("grabber", "HSlider", grabber_icon(GRANITE_HI))
	t.set_icon("grabber_highlight", "HSlider", grabber_icon(OCHRE))
	t.set_icon("grabber_disabled", "HSlider", grabber_icon(GRANITE_LO))
	t.set_icon("tick", "HSlider", _tex(_blank(1, 1)))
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
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(c, type, BONE)
		t.set_constant("h_separation", type, 10)
	t.set_icon("checked", "CheckButton", switch_icon(true, false))
	t.set_icon("unchecked", "CheckButton", switch_icon(false, false))
	t.set_icon("checked_disabled", "CheckButton", switch_icon(true, true))
	t.set_icon("unchecked_disabled", "CheckButton", switch_icon(false, true))
	t.set_icon("checked_mirrored", "CheckButton", switch_icon(true, false))
	t.set_icon("unchecked_mirrored", "CheckButton", switch_icon(false, false))
	t.set_icon("checked", "CheckBox", check_icon(true, false))
	t.set_icon("unchecked", "CheckBox", check_icon(false, false))
	t.set_icon("checked_disabled", "CheckBox", check_icon(true, true))
	t.set_icon("unchecked_disabled", "CheckBox", check_icon(false, true))
	t.set_icon("radio_checked", "CheckBox", check_icon(true, false))
	t.set_icon("radio_unchecked", "CheckBox", check_icon(false, false))

	# option buttons + their popup list
	t.set_icon("arrow", "OptionButton", arrow_icon(INK))
	t.set_constant("arrow_margin", "OptionButton", 12)
	t.set_constant("modulate_arrow", "OptionButton", 0)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBoxTexture = (t.get_stylebox(s, "OptionButton") as StyleBoxTexture).duplicate()
		sb.content_margin_right = 40
		sb.content_margin_left = 14
		t.set_stylebox(s, "OptionButton", sb)
	var pop := flat_box(GRANITE, INK, 3, 4, 4)
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_stylebox("hover", "PopupMenu", flat_box(OCHRE, OCHRE_LO, 0, 8, 4))
	t.set_stylebox("separator", "PopupMenu", flat_box(GRANITE_LO, Color(0, 0, 0, 0), 0, 0, 1))
	t.set_font("font", "PopupMenu", bold)
	t.set_font_size("font_size", "PopupMenu", 16)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_color("font_disabled_color", "PopupMenu", Color(INK, 0.4))
	t.set_constant("v_separation", "PopupMenu", 10)
	t.set_constant("item_start_padding", "PopupMenu", 10)
	t.set_constant("item_end_padding", "PopupMenu", 10)
	var radio_off := _tex(_blank(12, 12))
	var radio_on_img := _blank(12, 12)
	radio_on_img.fill_rect(Rect2i(2, 2, 8, 8), INK)
	radio_on_img.fill_rect(Rect2i(4, 4, 4, 4), OCHRE)
	t.set_icon("radio_checked", "PopupMenu", _tex(radio_on_img))
	t.set_icon("radio_unchecked", "PopupMenu", radio_off)
	t.set_icon("checked", "PopupMenu", _tex(radio_on_img))
	t.set_icon("unchecked", "PopupMenu", radio_off)

	# tabs: raised granite for the open tab, dark stone for the others
	var tab_sel := bevel_box(GRANITE, GRANITE_HI, GRANITE_LO, INK, 2, 3, 20, 8)
	var tab_un := bevel_box(Color("6a665d"), Color("8a867c"), Color("3f3c36"), INK, 2, 3, 20, 7)
	var tab_hov := bevel_box(Color("7a766c"), Color("9a968a"), Color("3f3c36"), INK, 2, 3, 20, 7)
	t.set_stylebox("tab_selected", "TabBar", tab_sel)
	t.set_stylebox("tab_unselected", "TabBar", tab_un)
	t.set_stylebox("tab_hovered", "TabBar", tab_hov)
	t.set_stylebox("tab_disabled", "TabBar", tab_un)
	t.set_stylebox("tab_focus", "TabBar", _focus_box())
	t.set_font("font", "TabBar", caps)
	t.set_font_size("font_size", "TabBar", 15)
	t.set_color("font_selected_color", "TabBar", INK)
	t.set_color("font_unselected_color", "TabBar", Color("e6dfcc"))
	t.set_color("font_hovered_color", "TabBar", BONE)
	t.set_color("font_disabled_color", "TabBar", Color(BONE, 0.4))
	t.set_constant("h_separation", "TabBar", 6)
	t.set_constant("outline_size", "TabBar", 0)

	# scrollbars
	for type in ["VScrollBar", "HScrollBar"]:
		var vertical: bool = type == "VScrollBar"
		var sc := flat_box(Color(0, 0, 0, 0.28), Color(0, 0, 0, 0), 0, 0, 0)
		if vertical:
			sc.content_margin_left = 6
			sc.content_margin_right = 6
		else:
			sc.content_margin_top = 6
			sc.content_margin_bottom = 6
		t.set_stylebox("scroll", type, sc)
		t.set_stylebox("scroll_focus", type, sc)
		t.set_stylebox("grabber", type, bevel_box(GRANITE, GRANITE_HI, GRANITE_LO, INK, 1, 2, 4, 4))
		t.set_stylebox("grabber_highlight", type, bevel_box(GRANITE_HI, BONE, GRANITE_LO, INK, 1, 2, 4, 4))
		t.set_stylebox("grabber_pressed", type, bevel_box(OCHRE, Color("f6cf80"), OCHRE_LO, INK, 1, 2, 4, 4))
		for ic in ["increment", "increment_highlight", "increment_pressed", "decrement", "decrement_highlight", "decrement_pressed"]:
			t.set_icon(ic, type, _tex(_blank(1, 1)))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())

	# progress bar
	t.set_stylebox("background", "ProgressBar", bevel_box(SLOT, Color("22201c"), SLOT_HI, INK, 2, 2, 0, 0))
	var fill := bevel_box(MOSS, MOSS.lightened(0.3), MOSS.darkened(0.4), Color(0, 0, 0, 0), 0, 2, 0, 0)
	fill.expand_margin_left = -2
	fill.expand_margin_right = -2
	fill.expand_margin_top = -2
	fill.expand_margin_bottom = -2
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_font("font", "ProgressBar", bold)
	t.set_color("font_color", "ProgressBar", BONE)

	# separators, tooltips, containers
	var line := StyleBoxLine.new()
	line.color = GRANITE_LO
	line.thickness = 2
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", 12)
	t.set_stylebox("panel", "TooltipPanel", flat_box(Color(0.11, 0.07, 0.16, 0.94), Color("4a2f78"), 2, 9, 5))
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
