class_name BossBar
extends Control
## The boss's name and health along the top of the screen (web: #bossbar). Lives in the HUD and listens
## for "boss_bar" {visible: true, name, frac} / {visible: false} (sent by Dimensions). The red fill eases
## down when the boss is hurt, with a pale strip showing the damage just done.

const W := preload("res://ui/widgets.gd")
const BAR_W := 520.0
const BAR_H := 12.0

var title: Label
var frac := 1.0
var shown_frac := 1.0                 # the fill, easing toward frac
var lag_frac := 1.0                   # the pale "just lost" strip
var _lag_t := 0.0
var _alpha := 0.0
var _want := false

func _init() -> void:
	name = "BossBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(BAR_W, 40)
	size = custom_minimum_size
	position = Vector2(-BAR_W * 0.5, 14)
	title = W.label("", "HudLabel", HORIZONTAL_ALIGNMENT_CENTER)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 22
	add_child(title)
	modulate.a = 0.0
	visible = false

func _ready() -> void:
	Events.on("boss_bar", on_boss_bar)

func _exit_tree() -> void:
	Events.off("boss_bar", on_boss_bar)

func on_boss_bar(d: Dictionary) -> void:
	_want = bool(d.get("visible", false))
	if not _want:
		return
	var f := clampf(float(d.get("frac", 1.0)), 0.0, 1.0)
	if not visible:
		shown_frac = f
		lag_frac = f
	elif f < frac:
		_lag_t = 0.5
	frac = f
	title.text = String(d.get("name", ""))
	visible = true

func _process(dt: float) -> void:
	_alpha = move_toward(_alpha, 1.0 if _want else 0.0, dt * 3.0)
	modulate.a = _alpha
	if _alpha <= 0.0 and not _want:
		visible = false
		return
	shown_frac = move_toward(shown_frac, frac, dt * 1.5)
	_lag_t -= dt
	if _lag_t <= 0.0:
		lag_frac = move_toward(lag_frac, shown_frac, dt * 0.6)
	lag_frac = maxf(lag_frac, shown_frac)
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var r := Rect2(0, 24, w, BAR_H)
	draw_rect(r.grow(2.0), Color(0, 0, 0, 0.7))
	draw_rect(r, Color(0.08, 0.04, 0.04, 0.6))
	if lag_frac > shown_frac:
		draw_rect(Rect2(r.position.x + w * shown_frac, r.position.y, w * (lag_frac - shown_frac), BAR_H), Color(1.0, 0.85, 0.7, 0.75))
	var fill := Rect2(r.position, Vector2(w * shown_frac, BAR_H))
	draw_rect(fill, Color(0.66, 0.15, 0.1))
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, BAR_H * 0.5)), Color(0.91, 0.38, 0.23))
	# notches every tenth
	for i in range(1, 10):
		var x := w * i / 10.0
		draw_line(Vector2(x, r.position.y), Vector2(x, r.position.y + BAR_H), Color(0, 0, 0, 0.35), 1.0)
