extends Control
## "You died!" over a red-tinted world: the cause, where the items were dropped (or that they were kept),
## and Respawn / Title screen. It fades in, and the buttons wake up after a second so a click meant for
## the fight doesn't skip it. UIRoot shows it on "player_died" (the state is already DEAD).

signal respawn_pressed
signal title_pressed

const W := preload("res://ui/widgets.gd")
const ARM_DELAY := 1.0

var tint: ColorRect
var vignette: TextureRect
var content: VBoxContainer
var title: Label
var cause_label: Label
var where_label: Label
var tip_label: Label
var respawn_button: Button
var title_button: Button
var _tween: Tween

func _init() -> void:
	name = "Death"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

func _ready() -> void:
	tint = ColorRect.new()
	tint.color = Color(0.36, 0.03, 0.02, 0.45)
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)
	vignette = TextureRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.texture = _vignette()
	add_child(vignette)

	content = W.vbox(8)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.custom_minimum_size.x = 420
	W.center_in(self, content)
	title = W.label("You died!", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	title.name = "DeathTitle"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("ffd9cf"))
	title.add_theme_color_override("font_shadow_color", Color(0.25, 0.02, 0.0, 0.85))
	title.add_theme_constant_override("shadow_offset_y", 5)
	content.add_child(title)
	cause_label = W.label("", "BoneLabel", HORIZONTAL_ALIGNMENT_CENTER)
	cause_label.name = "Cause"
	cause_label.add_theme_font_size_override("font_size", 20)
	content.add_child(cause_label)
	where_label = W.label("", "BoneHint", HORIZONTAL_ALIGNMENT_CENTER)
	where_label.name = "Where"
	where_label.add_theme_font_size_override("font_size", 16)
	_wrap(where_label)
	content.add_child(where_label)
	tip_label = W.label("", "BoneLabel", HORIZONTAL_ALIGNMENT_CENTER)
	tip_label.name = "Tip"
	tip_label.add_theme_font_size_override("font_size", 16)
	tip_label.add_theme_color_override("font_color", Color("f2cf6b"))
	tip_label.visible = false
	_wrap(tip_label)
	content.add_child(tip_label)
	content.add_child(W.spacer(22))
	var buttons := W.vbox(10)
	buttons.custom_minimum_size.x = 340
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(buttons)
	respawn_button = W.button("Respawn", "PrimaryButton", func() -> void: respawn_pressed.emit(), 52)
	respawn_button.name = "Respawn"
	buttons.add_child(respawn_button)
	title_button = W.button("Title screen", "", func() -> void: title_pressed.emit())
	title_button.name = "TitleScreen"
	buttons.add_child(title_button)

## long lines break to stay inside a small window
const TEXT_W := 700.0
static func _wrap(l: Label) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = TEXT_W

## fills in the texts; at is where the player died (Vector3i, Vector3 or [x, y, z]) or null; echo: your death echo
## rose there and carries your things (EchoManager), so nothing was dropped
func set_info(cause: String, at, kept: bool, echo := false) -> void:
	var c := cause.strip_edges()
	if c == "":
		c = "You ran out of health"
	elif c.begins_with("was "):
		c = "You were " + c.substr(4)   # "was slain by a zombie" → "You were slain by a zombie"
	cause_label.text = c[0].to_upper() + c.substr(1)
	if kept:
		where_label.text = "You kept your items"
	elif echo:
		var pe := _pos_text(at)
		where_label.text = ("Your echo rose at %s, carrying your things. Beat it to get them back" % pe) if pe != "" \
			else "Your echo rose where you fell, carrying your things. Beat it to get them back"
	else:
		var p := _pos_text(at)
		where_label.text = "Your items were dropped at %s" % p if p != "" else "Your items were dropped where you died"

## what would have helped, after losing to a boss (its name is in the cause)
const TIPS := {
	"Barrow Knight": "Step back when the Knight's blade glows. Come in full armour, and eat first.",
	"Thornback": "Stand in front of something solid when the Thornback charges, then step aside.",
	"Cinder Tyrant": "When the Tyrant rises high above you, run: it's about to slam down. Strike between its fireballs.",
	"Warden": "Bring a stack of blocks and build up as the water rises: standing dry, the Warden's light can't hurt you. Step aside when it lunges, then hit it while it hangs there.",
}
func set_tip(cause: String) -> void:
	tip_label.text = ""
	for boss in TIPS:
		if cause.containsn(boss):
			tip_label.text = TIPS[boss]
	tip_label.visible = tip_label.text != ""

static func _pos_text(at) -> String:
	if at is Vector3i or at is Vector3:
		return "%d, %d, %d" % [floori(at.x), floori(at.y), floori(at.z)]
	if at is Array and (at as Array).size() >= 3:
		return "%d, %d, %d" % [floori(float(at[0])), floori(float(at[1])), floori(float(at[2]))]
	if at is Dictionary and at.has("x"):
		return "%d, %d, %d" % [floori(float(at.x)), floori(float(at.get("y", 0))), floori(float(at.get("z", 0)))]
	return ""

## fade in with the buttons asleep for a moment
func begin() -> void:
	set_buttons_enabled(false)
	if _tween:
		_tween.kill()
	modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var arm := create_tween()
	arm.tween_interval(ARM_DELAY)
	arm.tween_callback(func() -> void: set_buttons_enabled(true))

func set_buttons_enabled(on: bool) -> void:
	respawn_button.disabled = not on
	title_button.disabled = not on
	if on and is_visible_in_tree():
		respawn_button.grab_focus()

func buttons_enabled() -> bool:
	return not respawn_button.disabled

static func _vignette() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(0.2, 0.0, 0.0, 0.0), Color(0.25, 0.01, 0.0, 0.25), Color(0.12, 0.0, 0.0, 0.8)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 1.15)
	t.width = 256
	t.height = 256
	return t
