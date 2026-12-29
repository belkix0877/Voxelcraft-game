extends Control
## Playing together, two windows in one: "Join a friend" from the title (your name, their address) and "Open to friends" from the
## pause menu (your name; then the address to give them, and who is here).

signal close_requested

const W := preload("res://ui/widgets.gd")

var hosting := false
var title: Label
var hint: Label
var name_field: LineEdit
var where_row: Control
var where: LineEdit
var note: Label
var here: Label
var go: Button
var back_b: Button
var _busy := false

func _init() -> void:
	name = "FriendsScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var p := W.panel()
	p.custom_minimum_size.x = 520
	W.center_in(self, p)
	var v := W.vbox(12)
	p.add_child(v)
	title = W.label("", "HeadingLabel")
	v.add_child(title)
	hint = _text("RowSub")
	v.add_child(hint)
	v.add_child(W.label("Your name there", "RowTitle"))
	name_field = _field("NameField", Names.MOST, "3 to 24 characters")
	v.add_child(name_field)
	where_row = W.vbox(8)
	v.add_child(where_row)
	where_row.add_child(W.label("Your friend's address", "RowTitle"))
	where = _field("Address", 80, "for example 192.168.1.20")
	where_row.add_child(where)
	here = _text("RowTitle")
	here.name = "Here"
	v.add_child(here)
	note = _text("BoneHint")
	note.name = "Note"
	v.add_child(note)
	var row := W.hbox(10)
	v.add_child(row)
	go = W.button("", "PrimaryButton", confirm)
	go.name = "Go"
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	back_b = W.button("Back", "", func() -> void: close_requested.emit())
	back_b.name = "Back"
	back_b.custom_minimum_size.x = 150
	row.add_child(back_b)

func _text(kind: String) -> Label:
	var l := W.label("", kind)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _field(called: String, most: int, says: String) -> LineEdit:
	var f := LineEdit.new()
	f.name = called
	f.max_length = most
	f.placeholder_text = says
	f.custom_minimum_size = Vector2(0, 40)
	f.text_submitted.connect(func(_t: String) -> void: confirm())
	return f

static func main_node() -> Node: return Events.get_tree().root.get_node_or_null("Main")

func open(as_host: bool) -> void:
	hosting = as_host
	_busy = false
	name_field.text = String(Settings.get_value("friend_name"))
	where.text = String(Settings.get_value("friend_address"))
	note.text = ""
	show_state()

func is_open_world() -> bool:
	var m := main_node()
	return m != null and m.get("company") is Host

func show_state() -> void:
	var on := hosting and is_open_world()
	title.text = "Your world is open" if on else ("Open this world to friends" if hosting else "Join a friend")
	hint.text = "Up to three friends can come in. They need the same version of Highloam." if hosting else "Your friend opens their world from the pause menu and tells you the address shown there."
	where_row.visible = not hosting
	name_field.editable = not on and not _busy
	where.editable = not _busy
	here.visible = on
	go.disabled = _busy
	go.text = "Close it to friends" if on else ("Open" if hosting else ("Knocking…" if _busy else "Join"))
	back_b.text = "Cancel" if _busy else "Back"
	if on:
		var m := main_node()
		var who: Array = m.company.friends.values().map(func(f: Friend) -> String: return f.called)
		here.text = "Here with you: %s" % ", ".join(who) if not who.is_empty() else "Nobody else is here yet."
		var at := addresses()
		note.text = ("Tell your friends this address: %s\n" % " or ".join(at) if not at.is_empty() else "This computer isn't on a network just now.\n") \
			+ "It works on the same home network. From further away, your router has to pass UDP port %d on to this computer. Give the address only to people you know." % Link.PORT

## what friends on the same network type in
static func addresses() -> Array:
	var out := []
	for a in IP.get_local_addresses():
		var n := a.split(".")
		if n.size() != 4: continue
		if n[0] == "10" or (n[0] == "192" and n[1] == "168") or (n[0] == "172" and int(n[1]) >= 16 and int(n[1]) < 32): out.append(a)
	return out.slice(0, 3)

func confirm() -> void:
	if _busy: return
	var m := main_node()
	if m == null: return
	if hosting and is_open_world():
		m.close_to_friends()
		note.text = ""
		show_state()
		return
	var called := name_field.text.strip_edges()
	var no := Names.why_not(called, [])
	if no != "":
		note.text = no
		name_field.grab_focus()
		return
	Settings.set_value("friend_name", called)
	if hosting:
		no = m.open_to_friends(called)
		note.text = no
		if no == "": show_state()
		return
	var to := parse(where.text)
	if to.is_empty():
		note.text = "Type the address your friend sees in their pause menu."
		where.grab_focus()
		return
	Settings.set_value("friend_address", where.text.strip_edges())
	_busy = true
	note.text = "Knocking at %s…" % to[0]
	show_state()
	m.join_friend(to[0], called, to[1], func(why: String) -> void:
		_busy = false
		note.text = why
		show_state())

## "192.168.1.20" or "192.168.1.20:24642" -> [address, port], [] if it's neither
static func parse(t: String) -> Array:
	var s := t.strip_edges()
	var port := Link.PORT
	if s.count(":") == 1:
		var n := s.split(":")
		if not n[1].is_valid_int() or int(n[1]) < 1 or int(n[1]) > 65535: return []
		s = n[0]
		port = int(n[1])
	if s == "" or s.contains(" ") or s.contains("/"): return []
	return [s, port]

func close() -> void:
	if not _busy: return
	_busy = false
	var m := main_node()
	if m != null: m.stop_joining()

func default_focus() -> Control:
	if go.disabled: return back_b
	return go if Pad.active or name_field.text != "" else name_field
