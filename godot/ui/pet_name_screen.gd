extends Control
## "Name your Mossling": a small box over the game when you befriend one ("mossling_befriended" {mob}). Crouch
## and use an empty hand on yours and it opens again as its card ("pet_rename" {mob, inv, creative}): the
## name, how the bond stands and, from bond 2, a Pouch button (pouch_requested; UIRoot opens the chest window).
## With a bond of 2 the card also sends it digging (entities/mossling.gd: send_digging), with a lunch from your
## inventory if you like: the Lunch button goes through what you carry.
## The field starts with its current name, all selected, so typing replaces it. Enter or OK keeps what you
## typed (blank keeps the old name); Escape, B or × leave the name as it was. The world keeps running behind it.

signal close_requested
signal pouch_requested

const W := preload("res://ui/widgets.gd")

const MAX_LEN := 20

var is_open := false
var mob = null                 # the Mossling being named (anything with pet_name)
var title: Label
var field: LineEdit
var ok: Button
var bond_line: Label
var pouch: Button
var inv = null                 # the player's inventory and mode, for the pouch window (from "pet_rename")
var creative := false
var dig: Control               # the burrow trip's part of the card
var dig_note: Label
var send: Button
var lunch: Button
var lunch_id := 0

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
	bond_line = W.label("", "BoneHint")
	bond_line.name = "Bond"
	bond_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(bond_line)
	field = LineEdit.new()
	field.name = "Name"
	field.max_length = MAX_LEN
	field.custom_minimum_size = Vector2(0, 40)
	field.select_all_on_focus = true
	field.text_submitted.connect(func(_t: String) -> void: confirm())
	v.add_child(field)
	var row := W.hbox(10)
	v.add_child(row)
	ok = W.button("OK", "PrimaryButton", confirm)
	ok.name = "Ok"
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ok)
	pouch = W.button("Pouch", "", open_pouch)
	pouch.name = "Pouch"
	pouch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(pouch)
	dig = W.vbox(8)
	dig.name = "Dig"
	v.add_child(dig)
	dig_note = W.label("", "BoneHint")
	dig_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dig.add_child(dig_note)
	var dr := W.hbox(10)
	dig.add_child(dr)
	lunch = W.button("Lunch: none", "", next_lunch)
	lunch.name = "Lunch"
	lunch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dr.add_child(lunch)
	send = W.button("Send digging", "", send_off)
	send.name = "Send"
	send.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dr.add_child(send)

## card: false when befriending (just the name), true from sneak + empty hand (name, bond, pouch)
func open(m, card := false, player_inv = null, is_creative := false) -> void:
	mob = m
	is_open = true
	inv = player_inv
	creative = is_creative
	var pet := String(m.get("pet_name")) if m != null else ""
	field.text = pet
	title.text = pet if card and pet != "" else "Name your Mossling"
	var lvl := int(m.bond()) if m != null and m.has_method("bond") else 0
	bond_line.visible = card and lvl > 0
	if bond_line.visible:
		bond_line.text = _first_up(String(m.bond_text())) if m.has_method("bond_text") else "Bond %d of 3" % lvl
		if lvl < 2:
			bond_line.text += " · at bond 2 it carries a pouch and fetches what you drop"
	pouch.visible = card and lvl >= 2 and inv != null
	dig.visible = Burrows.offered and pouch.visible and mob.has_method("send_digging")
	lunch_id = 0
	_show_dig()
	_focus.call_deferred()

static func _first_up(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1)

## the Pouch button: keeps a typed name, then asks for the chest window
func open_pouch() -> void:
	var n := clean(field.text)
	if n != "" and mob != null and is_instance_valid(mob):
		mob.set("pet_name", n)
	pouch_requested.emit()

## what you carry that it eats, each once: [item id]
func lunches() -> Array:
	var out := []
	if inv != null:
		for s in inv.slots:
			if s != null and not out.has(int(s.id)) and Mossling.heal_of(int(s.id), "") > 0.0:
				out.append(int(s.id))
	return out

## the Lunch button: the next food you carry, and after the last one none
func next_lunch() -> void:
	var foods := lunches()
	var i := foods.find(lunch_id) + 1
	lunch_id = foods[i] if i < foods.size() else 0
	_show_dig()

func _show_dig() -> void:
	if not dig.visible:
		return
	var no := String(mob.trip_refusal())
	send.disabled = no != ""
	lunch.disabled = no != "" or lunches().is_empty()
	lunch.text = "Lunch: %s" % (Data.name_of(lunch_id) if lunch_id > 0 else "none")
	dig_note.text = no if no != "" else "A dig takes until tomorrow morning: no biting, no fetching, no pouch. A lunch makes a bad trip less likely."

## the Send digging button: keeps a typed name, hands over the lunch, and it's gone
func send_off() -> void:
	if mob == null or not is_instance_valid(mob):
		return
	var n := clean(field.text)
	if n != "":
		mob.set("pet_name", n)
	if lunch_id > 0 and (inv == null or inv.count(lunch_id) <= 0):
		lunch_id = 0
	if String(mob.send_digging(lunch_id)) != "":
		_show_dig()
		return
	if lunch_id > 0 and not creative:
		inv.take(lunch_id, 1)
		inv.changed()
	close_requested.emit()

func _focus() -> void:
	if is_open and is_visible_in_tree():
		if Pad.active:
			ok.grab_focus()          # no keyboard: A keeps the suggested name
		else:
			field.grab_focus()
			field.select_all()

## Esc closes the window at once; the text field would keep the first one for itself
func _input(event: InputEvent) -> void:
	if is_open and is_visible_in_tree() and field.has_focus() and event is InputEventKey and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_requested.emit()

func close() -> void:
	is_open = false
	mob = null
	inv = null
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
