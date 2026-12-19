extends Control
## "Name your Mossling": a small box over the game when you befriend one ("mossling_befriended" {mob}), or
## when you sneak and use an empty hand on yours ("pet_rename" {mob}). The field starts with its current
## name, all selected, so typing replaces it. Enter or OK keeps what you typed (blank keeps the old name);
## Escape, B or × leave the name as it was. The world keeps running behind it, as with the map.

signal close_requested

const W := preload("res://ui/widgets.gd")

const MAX_LEN := 20

var is_open := false
var mob = null                 # the Mossling being named (anything with pet_name)
var title: Label
var field: LineEdit
var ok: Button

func _init() -> void:
	name = "PetNameScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.025, 0.02, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var p := W.panel("ModalPanel")
	p.custom_minimum_size.x = 400
	W.center_in(self, p)
	var v := W.vbox(12)
	p.add_child(v)
	var top := W.hbox(8)
	v.add_child(top)
	title = W.label("Name your Mossling", "RowTitle")
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close := W.button("×", "SegButton", func() -> void: close_requested.emit(), 30)
	close.name = "Close"
	close.tooltip_text = "Keep its name"
	top.add_child(close)
	v.add_child(W.label("It will answer to this, and it shows over its head.", "RowSub"))
	field = LineEdit.new()
	field.name = "Name"
	field.max_length = MAX_LEN
	field.custom_minimum_size = Vector2(0, 40)
	field.select_all_on_focus = true
	field.text_submitted.connect(func(_t: String) -> void: confirm())
	v.add_child(field)
	ok = W.button("OK", "PrimaryButton", confirm)
	ok.name = "Ok"
	v.add_child(ok)

func open(m) -> void:
	mob = m
	is_open = true
	field.text = String(m.get("pet_name")) if m != null else ""
	title.text = "Name your Mossling"
	_focus.call_deferred()

func _focus() -> void:
	if is_open and is_visible_in_tree():
		if Pad.active:
			ok.grab_focus()          # no keyboard: A keeps the suggested name
		else:
			field.grab_focus()
			field.select_all()

func close() -> void:
	is_open = false
	mob = null
	field.release_focus()

## Enter / OK: the typed name, if any, then back to the game
func confirm() -> void:
	var n := clean(field.text)
	if n != "" and mob != null and is_instance_valid(mob) and n != String(mob.get("pet_name")):
		mob.set("pet_name", n)
		Events.emit_event("toast", {"text": "%s it is!" % n})
		Events.emit_event("pet_named", {"name": n})
	close_requested.emit()

## a name as typed, tidied: no line breaks or control characters, no edge spaces, at most MAX_LEN letters
static func clean(t: String) -> String:
	var out := ""
	for ch in t:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	return out.strip_edges().left(MAX_LEN)

func default_focus() -> Control:
	return ok if Pad.active else field
