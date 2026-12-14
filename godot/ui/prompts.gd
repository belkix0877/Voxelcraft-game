extends RefCounted
## Button prompts for the device in use. Text may name actions in braces — "{jump} to ollie" — and each
## becomes the key, mouse button or controller button bound to it: a keycap or mouse glyph while the
## keyboard and mouse are in use, the pad's button (Xbox / PlayStation / Nintendo) while the pad is.
##   Prompts.row("{inventory} Inventory")      a row of labels and glyphs (HBoxContainer)
##   Prompts.plain("Close ({inventory})")      the same as words: "Close (E)" / "Close (Y)"
## A few pseudo-actions name fixed controls: move, look, pause, back, accept, tabs.

const PadGlyphs := preload("res://ui/pad_glyphs.gd")
const ThemeBuilder := preload("res://ui/theme.gd")

## controls that aren't rebindable: [keyboard, pad]
const FIXED := {
	"move": ["WASD", "ls"], "look": ["Mouse", "rs"], "pause": ["Esc", "joy:6"], "back": ["Esc", "joy:1"],
	"accept": ["Enter", "joy:0"], "tab_prev": ["", "joy:9"], "tab_next": ["", "joy:10"], "scroll": ["Wheel", "rs"],
	"cursor": ["Mouse", "ls"], "split": ["mouse:2", "joy:2"], "quick_move": ["Shift", "joy:3"], "take": ["mouse:1", "joy:0"],
	"pad_x": ["", "joy:2"], "pad_y": ["", "joy:3"],
}

static func pad_in_use() -> bool:
	return Pad.active

## the binding behind an action for the device: "joy:3", "ls", "mouse:1", "E"...
static func binding_for(action: String, pad: bool) -> String:
	if FIXED.has(action):
		return String(FIXED[action][1 if pad else 0])
	if pad:
		if action.begins_with("move_"):
			return "ls"
		return Settings.pad_key_for(action)
	return Settings.key_for(action)

## an action's control as words
static func text_for(action: String, pad := pad_in_use()) -> String:
	var b := binding_for(action, pad)
	if b == "":
		return "—"
	if pad:
		return PadGlyphs.binding_name(b, Pad.glyph_family())
	return Settings.key_label(b)

## replaces {action} tokens with words
static func plain(text: String, pad := pad_in_use()) -> String:
	var out := ""
	for part in split(text):
		out += text_for(String(part[1]), pad) if part[0] else String(part[1])
	return out

## [[is_token, text], ...]
static func split(text: String) -> Array:
	var parts: Array = []
	var i := 0
	while i < text.length():
		var a := text.find("{", i)
		if a < 0:
			parts.append([false, text.substr(i)])
			break
		var b := text.find("}", a)
		if b < 0:
			parts.append([false, text.substr(i)])
			break
		if a > i:
			parts.append([false, text.substr(i, a - i)])
		parts.append([true, text.substr(a + 1, b - a - 1)])
		i = b + 1
	return parts

## a row of labels and glyphs. `variation` styles the words; `glyph_h` is the glyph height in pixels.
static func row(text: String, variation := "HudLabel", font_size := 15, glyph_h := 22.0, pad := pad_in_use()) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in split(text):
		if part[0]:
			h.add_child(glyph(binding_for(String(part[1]), pad), pad, glyph_h))
		else:
			var t := String(part[1])
			if t.strip_edges() == "":
				continue
			var l := Label.new()
			l.text = t.strip_edges()
			l.theme_type_variation = variation
			l.add_theme_font_size_override("font_size", font_size)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(l)
			if t.ends_with("  "):
				# a wide gap ("Move    {jump} Jump") keeps the pairs apart
				var gap := Control.new()
				gap.custom_minimum_size.x = roundf(font_size * 0.8)
				gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
				h.add_child(gap)
	return h

## one glyph: a controller button or a mouse as a picture, a key as a keycap
static func glyph(binding: String, pad: bool, height := 22.0) -> Control:
	if binding == "":
		return keycap("—", height)
	if pad or binding.begins_with("mouse:"):
		var tex := PadGlyphs.texture_for(binding, Pad.glyph_family(), 2)
		if tex != null:
			var r := TextureRect.new()
			r.texture = tex
			r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var k := height / float(tex.get_height())
			r.custom_minimum_size = Vector2(tex.get_width(), tex.get_height()) * k
			r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.name = "Glyph_" + binding.replace(":", "_")
			return r
		if pad:
			return keycap(PadGlyphs.binding_name(binding, Pad.glyph_family()), height)
	return keycap(Settings.key_label(binding), height)

## a key drawn as a little bone keycap
static func keycap(text: String, height := 22.0) -> Control:
	var p := PanelContainer.new()
	p.name = "Key_" + text.validate_node_name()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeBuilder.BONE
	sb.border_color = ThemeBuilder.INK
	sb.set_border_width_all(2)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(height, height)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", ThemeBuilder.font_bold())
	l.add_theme_font_size_override("font_size", int(clampf(height * 0.56, 10.0, 18.0)))
	l.add_theme_color_override("font_color", ThemeBuilder.INK)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_constant_override("shadow_outline_size", 0)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	p.add_child(l)
	return p
