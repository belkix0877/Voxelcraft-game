extends Control
## One slot in a container screen: a rounded pocket in the dark glass with the item icon, its count, a durability
## bar and an ochre rim under the pointer. Styles: "slot" (normal), "result" (bigger, ochre rim), "palette"
## (creative), "recipe" (recipe book; `dim` greys it out) and "trash". It only draws; the container screen
## does the hit-testing and calls set_stack().

const ItemIcon := preload("res://ui/item_icon.gd")
const SIZE := 50.0
const RESULT_SIZE := 64.0

const OCHRE := Color("e2a63b")
const EMBER := Color("d4573a")

var ref := {}
var style := "slot"
var ghost_id := 0                 # faint placeholder icon (armor slots)
var clip: Control = null          # the scroll area it sits in (it can only be clicked where that shows it)
var payload = null                # anything the screen wants to keep with it (recipe book entry)
var stack = null
var hovered := false:
	set(v):
		if v != hovered:
			hovered = v
			overlay.queue_redraw()
			queue_redraw()
var dim := false:
	set(v):
		if v != dim:
			dim = v
			_update_look()
var dark := false:               # something you don't know yet: only its outline
	set(v):
		if v != dark:
			dark = v
			_update_look()

var icon: Control
var count_label: Label
var overlay: Overlay

func _init(p_ref := {}, p_style := "slot") -> void:
	ref = p_ref
	style = p_style
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := RESULT_SIZE if style == "result" else SIZE
	custom_minimum_size = Vector2(s, s)
	icon = ItemIcon.new()
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	var inset := 10.0 if style == "result" else 8.0
	icon.offset_left = inset
	icon.offset_top = inset
	icon.offset_right = -inset
	icon.offset_bottom = -inset
	add_child(icon)
	count_label = Label.new()
	count_label.theme_type_variation = "SlotCount"
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	count_label.offset_right = -4
	count_label.offset_bottom = 1
	add_child(count_label)
	overlay = Overlay.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.slot = self
	add_child(overlay)

func set_stack(s) -> void:
	if s != null and (not (s is Dictionary) or int(s.get("id", 0)) <= 0 or int(s.get("count", 0)) <= 0):
		s = null
	stack = s
	var id := int(s.id) if s != null else 0
	icon.item_id = id if id > 0 else ghost_id
	count_label.text = str(int(s.count)) if s != null and int(s.count) > 1 else ""
	overlay.dur = durability_fraction(s)
	_update_look()
	overlay.queue_redraw()

static var _outline: ShaderMaterial

## any icon as a dark shape with a lighter rim: something you don't know yet
static func outline() -> ShaderMaterial:
	if _outline == null:
		_outline = ShaderMaterial.new()
		_outline.shader = Shader.new()
		_outline.shader.code = """shader_type canvas_item;
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * 2.0;
	float a = step(0.5, texture(TEXTURE, UV).a);
	float near = max(max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
		max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
	COLOR = mix(vec4(0.78, 0.73, 0.62, 0.55 * step(0.5, near)), vec4(0.03, 0.028, 0.025, 0.95), a);
}
"""
	return _outline

func _update_look() -> void:
	icon.material = outline() if dark else null
	var ghost := stack == null and ghost_id > 0
	if ghost:
		icon.modulate = Color(1.9, 1.8, 1.6, 0.2)
	elif dark:
		icon.modulate = Color.WHITE
	elif dim:
		icon.modulate = Color(0.55, 0.55, 0.55, 0.45)
	else:
		icon.modulate = Color.WHITE
	count_label.modulate.a = 0.5 if dim else 1.0
	queue_redraw()

## fraction of durability left for a worn stack, or -1 when it has none or is like new
static func durability_fraction(s) -> float:
	if s == null or not (s is Dictionary) or not s.has("dur"):
		return -1.0
	var mx := int(Items.info(int(s.id)).get("dur", 0))
	if mx <= 0 or int(s.dur) >= mx:
		return -1.0
	return clampf(float(s.dur) / float(mx), 0.0, 1.0)

static var _boxes := {}

## a slot's pocket; the HUD's hotbar draws the same ones
static func pocket(kind: String) -> StyleBoxFlat:
	if _boxes.is_empty():
		var bone := UITheme.BONE
		_boxes = {
			"rest": UITheme.plate(Color(bone, 0.15), Color(bone, 0.12), Vector4i.ONE),
			"dim": UITheme.plate(Color(bone, 0.05), Color(bone, 0.05), Vector4i.ONE),
			"hover": UITheme.plate(Color(OCHRE, 0.2), Color(OCHRE, 0.95), Vector4i(2, 2, 2, 2)),
			"result": UITheme.plate(Color(OCHRE, 0.1), Color(OCHRE, 0.7), Vector4i(2, 2, 2, 2), 0, 0, 7),
			"hud": UITheme.plate(Color(0.15, 0.135, 0.115, 0.58), Color(bone, 0.16), Vector4i.ONE),
			"held": UITheme.plate(Color(0.16, 0.125, 0.07, 0.84), OCHRE, Vector4i(2, 2, 2, 5), 0, 0, 7),
		}
	return _boxes[kind]

static var _light: GradientTexture2D

## a soft pool of light behind a thing, so coal, basalt and gunmetal stand out from the dark glass
static func light() -> GradientTexture2D:
	if _light == null:
		_light = GradientTexture2D.new()
		_light.width = 96
		_light.height = 96
		_light.fill = GradientTexture2D.FILL_RADIAL
		_light.fill_from = Vector2(0.5, 0.5)
		_light.fill_to = Vector2(0.5, 1.0)
		_light.gradient = Gradient.new()
		_light.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		_light.gradient.colors = PackedColorArray([Color(UITheme.BONE, 0.36), Color(UITheme.BONE, 0.24), Color(UITheme.BONE, 0.0)])
	return _light

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var kind := "rest"
	if style == "result": kind = "result"
	elif style == "recipe" and dim: kind = "dim"
	draw_style_box(pocket(kind), r)
	if hovered and style != "trash": draw_style_box(pocket("hover"), r)
	if stack != null and not dim: draw_texture_rect(light(), r, false)
	if style == "trash":
		_draw_bin(r)

## a small bin for the creative trash slot
func _draw_bin(r: Rect2) -> void:
	var c := r.get_center()
	var col := EMBER if hovered else UITheme.BONE_DIM
	var px := 2.0
	var body := Rect2(c + Vector2(-7, -5) * px, Vector2(14, 16) * px)
	draw_rect(Rect2(c + Vector2(-9, -9) * px, Vector2(18, 3) * px), col)          # lid
	draw_rect(Rect2(c + Vector2(-3, -11) * px, Vector2(6, 2) * px), col)          # handle
	draw_rect(Rect2(body.position, Vector2(body.size.x, 2 * px)), col)
	draw_rect(Rect2(body.position, Vector2(2 * px, body.size.y)), col)
	draw_rect(Rect2(Vector2(body.end.x - 2 * px, body.position.y), Vector2(2 * px, body.size.y)), col)
	draw_rect(Rect2(Vector2(body.position.x, body.end.y - 2 * px), Vector2(body.size.x, 2 * px)), col)
	for k in [-3, 0, 3]:
		draw_rect(Rect2(c + Vector2(k - 0.5, -2) * px, Vector2(1, 10) * px), col)

## drawn above the icon: durability bar and the controller's frame
class Overlay extends Control:
	const Glyphs := preload("res://ui/glyphs.gd")
	var slot: Control
	var dur := -1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if slot != null and slot.style == "result":
			r = r.grow(-4)
		var inner := r.grow(-6)
		Glyphs.draw_durability(self, inner, dur)
		if slot != null and slot.hovered and slot.style != "trash" and UITheme.pad_mode:
			# on a controller the slot under the pointer gets a bright frame too (it's what A acts on)
			draw_rect(r.grow(-1), Color("ffd27a"), false, 3.0)

## a durability bar over an icon (HUD hotbar, cursor stack)
class DurBar extends Control:
	const Glyphs := preload("res://ui/glyphs.gd")
	var inset := 6.0
	var frac := -1.0:
		set(v):
			if v != frac:
				frac = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Glyphs.draw_durability(self, Rect2(Vector2.ZERO, size).grow(-inset), frac)
