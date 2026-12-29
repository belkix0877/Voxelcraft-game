extends Control
## The chat of a world with friends in it: the last lines at the left, over the hotbar, fading after a while; and while you
## write, more of them and the field. Plain labels only: nothing in a line is ever read as anything but letters.

signal close_requested

const W := preload("res://ui/widgets.gd")
const KEPT := 60
const SHOWN := 6
const READING := 12                 # so many while you write
const STAYS := 12.0                 # seconds
const WIDE := 460.0

var is_open := false
var log_box: VBoxContainer          # on the HUD
var field: LineEdit
var full: VBoxContainer
var lines: Array = []               # {who, text, mine}

func _init() -> void:
	name = "Chat"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var p := W.panel("ToastPanel")
	p.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_left = 14
	p.offset_bottom = -110
	p.custom_minimum_size.x = WIDE + 24.0
	add_child(p)
	var v := W.vbox(8)
	p.add_child(v)
	full = W.vbox(3)
	v.add_child(full)
	field = LineEdit.new()
	field.name = "Line"
	field.max_length = Names.LINE_MOST
	field.placeholder_text = "Write to your friends, Enter to send"
	field.custom_minimum_size = Vector2(0, 36)
	field.text_submitted.connect(send)
	v.add_child(field)
	log_box = W.vbox(3)
	log_box.name = "ChatLines"
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	log_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	log_box.offset_left = 18
	log_box.offset_bottom = -120

static func _line(d: Dictionary) -> Label:
	var l := W.label("%s: %s" % [d.who, d.text], "HudLabel")
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 15)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDE
	if d.mine: l.modulate = Color(1.0, 0.93, 0.78)
	return l

func hear(d: Dictionary) -> void:
	lines.append({"who": String(d.who), "text": String(d.text), "mine": d.get("mine") == true})
	if lines.size() > KEPT: lines.pop_front()
	var l := _line(lines[-1])
	log_box.add_child(l)
	while log_box.get_child_count() > SHOWN:
		var old := log_box.get_child(0)
		log_box.remove_child(old)
		old.queue_free()
	var tw := l.create_tween()
	tw.tween_interval(STAYS)
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)
	if is_open: _fill()

func _fill() -> void:
	for c in full.get_children():
		full.remove_child(c)
		c.queue_free()
	for d: Dictionary in lines.slice(-READING): full.add_child(_line(d))

func open() -> void:
	is_open = true
	log_box.visible = false
	field.text = ""
	_fill()
	field.grab_focus.call_deferred()

func close() -> void:
	is_open = false
	log_box.visible = true
	field.release_focus()

func clear() -> void:
	lines.clear()
	for c in log_box.get_children(): c.queue_free()

func send(text: String) -> void:
	var m := Events.get_tree().root.get_node_or_null("Main")
	if text.strip_edges() != "" and m != null and m.get("company") != null: m.company.write(text)
	close_requested.emit()

func _input(event: InputEvent) -> void:
	if is_open and is_visible_in_tree() and event is InputEventKey and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_requested.emit()

func default_focus() -> Control: return field
