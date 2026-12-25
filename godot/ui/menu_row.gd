extends Button
## A row of the main menu: words on the world, no box. Under the pointer (or with the controller's focus) they slide a
## little to the right and an ochre bar grows at their left. The first row (big) is a plate of ochre with a line under it.

const BONE := Color("f3ecd9")
const OCHRE := Color("e2a63b")
const INK := Color("1c1a16")
var words := "":
	set(v):
		words = v
		queue_redraw()
var sub := "":
	set(v):
		sub = v
		_widen()
		queue_redraw()
var least := 340.0:        # as wide as this, and wider for a long line under the words
	set(v):
		least = v
		_widen()
var most := 564.0:
	set(v):
		most = v
		_widen()
var big := false
var hot := 0.0:            # 0..1 under the pointer
	set(v):
		hot = v
		queue_redraw()
var come := 1.0:           # 0..1 sliding in as the menu opens
	set(v):
		come = v
		modulate.a = v
		queue_redraw()
var _tw: Tween
var _in: Tween

func _init(what := "", first := false) -> void:
	words = what
	big = first
	flat = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(340, 72 if big else 42)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	mouse_entered.connect(_warm)
	mouse_exited.connect(_warm)
	focus_entered.connect(_warm)
	focus_exited.connect(_warm)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	pressed.connect(func() -> void: Events.emit_event("sfx", {"name": "click"}))

func _widen() -> void:
	var need := get_theme_font("font", "Label").get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 44.0 if sub != "" else 0.0
	custom_minimum_size.x = minf(maxf(least, need), most)

## the line under the words, in a size that fits (a world's name can be 40 letters long)
func _sub_size() -> int:
	var f := get_theme_font("font", "Label")
	for s in [14, 13, 12, 11]:
		if f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x <= size.x - 42.0: return s
	return 10

func _warm() -> void:
	var to := 1.0 if is_hovered() or has_focus() else 0.0
	if not is_inside_tree():
		hot = to
		return
	if _tw: _tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "hot", to, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func enter(delay: float) -> void:
	if _in: _in.kill()
	come = 0.0
	_in = create_tween()
	_in.tween_interval(delay)
	_in.tween_property(self, "come", 1.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _draw() -> void:
	var font := get_theme_font("font", "BoneLabel")
	var x := -26.0 * (1.0 - come) + 5.0 * hot
	var down := 1.0 if is_pressed() else 0.0
	if big:
		var r := Rect2(x, down * 2.0, size.x - 6.0, size.y - 4.0)
		draw_rect(Rect2(r.position + Vector2(0, 4.0 - down * 2.0), r.size), Color(0, 0, 0, 0.38))
		draw_rect(r, OCHRE.lerp(Color("f6cf80"), hot * 0.55))
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(1, 1, 1, 0.35))
		draw_rect(Rect2(r.position + Vector2(0, r.size.y - 3), Vector2(r.size.x, 3)), Color("9c6b1c"))
		var one := sub == ""
		draw_string(font, r.position + Vector2(18, r.size.y * 0.5 + 9 if one else 32.0), words, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 36, 26, INK)
		if not one:
			draw_string(get_theme_font("font", "Label"), r.position + Vector2(18, 54), sub, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 36, _sub_size(), Color(INK, 0.82))
		return
	var bar := 26.0 * hot
	if bar > 0.5:
		draw_rect(Rect2(0, (size.y - bar) * 0.5, 4, bar), OCHRE)
	var at := Vector2(x + 14.0, size.y * 0.5 + 8.0 + down)
	draw_string(font, at + Vector2(0, 2), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0, 0, 0, 0.55))
	draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, BONE.lerp(Color("ffd98a"), hot))
