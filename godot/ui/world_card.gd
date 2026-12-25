extends Button
## A world on the list: the view from where you last stood, its name, and what you'd want to know before opening it.
## The picture comes a little closer on the card that is picked, and its frame turns ochre.

const W := preload("res://ui/widgets.gd")
const OCHRE := Color("e2a63b")
const PIC := Vector2(148, 83)

var picture: Texture2D
var near := 0.0:            # 0..1 picked or under the pointer
	set(v):
		near = v
		if _frame: _frame.queue_redraw()
var _frame: Control
var _tw: Tween

func _init(w: Dictionary, difficulty: String) -> void:
	theme_type_variation = "RowButton"
	toggle_mode = true
	custom_minimum_size.y = PIC.y + 20.0
	focus_mode = Control.FOCUS_ALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture = WorldPicture.read(String(w.get("id", "")))
	var h := W.hbox(16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -12
	add_child(h)
	_frame = Control.new()
	_frame.name = "Picture"
	_frame.custom_minimum_size = PIC
	_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.draw.connect(_draw_picture)
	h.add_child(_frame)
	var txt := W.vbox(3)
	txt.alignment = BoxContainer.ALIGNMENT_CENTER
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(txt)
	var title := _line(String(w.get("name", "World")), "RowTitle")
	txt.add_child(title)
	var now: Array[String] = ["Day %d" % int(w.get("day", 1))]
	var past: Array[String] = []
	if float(w.get("played", 0.0)) >= 60.0: past.append("%s played" % length(float(w.played)))
	past.append(W.time_ago(int(w.get("last_played", 0))))
	var date := String(w.get("date", ""))      # (it fills the line: how long and how long ago go to the next one)
	if date != "": now.append(date)
	else: now.append_array(past)
	var a := _line("  ·  ".join(now), "RowSub")
	a.name = "Now"
	txt.add_child(a)
	var rules: Dictionary = w.get("rules", {}) if w.get("rules", {}) is Dictionary else {}
	var kind: Array[String] = [String(w.get("mode", "survival")).capitalize(), difficulty]
	if date != "": kind = past + kind
	if bool(rules.get("keep_inventory", false)): kind.append("You keep your things")
	var b := _line("  ·  ".join(kind), "RowSub")
	b.name = "Sub"
	txt.add_child(b)
	for sig: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]: sig.connect(warm)

func _line(text: String, look: String) -> Label:
	var l := W.label(text, look)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	return l

## "45 min", "3 h 20 min", "12 h"
static func length(seconds: float) -> String:
	var m := int(seconds / 60.0)
	if m < 60: return "%d min" % m
	return "%d h" % (m / 60) if m >= 600 or m % 60 == 0 else "%d h %d min" % [m / 60, m % 60]

func warm() -> void:
	var to := 1.0 if button_pressed else (0.5 if is_hovered() or has_focus() else 0.0)
	if not is_inside_tree():
		near = to
		return
	if _tw: _tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "near", to, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _draw_picture() -> void:
	var r := Rect2(Vector2.ZERO, PIC)
	_frame.draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0, 0, 0.35))
	if picture != null:
		var full := Vector2(picture.get_size())
		var part := full / (1.0 + 0.10 * near)
		_frame.draw_texture_rect_region(picture, r, Rect2((full - part) * 0.5, part), Color.WHITE.darkened(0.16 * (1.0 - near)))
	else:      # a world from before pictures, or one never paused: evening colours over a dark hill
		for i in 8: _frame.draw_rect(Rect2(0, PIC.y * i / 8.0, PIC.x, PIC.y / 8.0 + 0.5), Color("34455c").lerp(Color("c98a56"), i / 7.0))
		for i in 10:
			var top := PIC.y * (0.70 - 0.16 * sin(i * 0.9 + 0.6))
			_frame.draw_rect(Rect2(PIC.x * i / 10.0, top, PIC.x / 10.0 + 0.5, PIC.y - top), Color("26241f"))
	_frame.draw_rect(r, Color("1c1a16").lerp(OCHRE, near), false, 2.0)
