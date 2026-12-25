extends Control
## Your blueprints ("open_plans" {works, new?}, from the Surveyor's Quill): on the left the ones you have and what is being built
## from them, on the right a picture, what it takes, and what to do with it. With a new one it opens on its name.
## Setting one out sends "plan_set_out" {plan}; the quill takes it from there (player/surveyor.gd).

signal close_requested

const W := preload("res://ui/widgets.gd")
const Icon := preload("res://ui/item_icon.gd")
const Picture := preload("res://ui/blueprint_picture.gd")

var is_open := false
var works: Works = null
var plans: Array = []
var chosen: Blueprint = null
var site: Works.Site = null              # a site under way is chosen instead
var fresh := false                       # just drawn up: not kept yet
var dir := Blueprint.DIR
var title: Label
var list: VBoxContainer
var scroll: ScrollContainer
var picture: Picture
var field: LineEdit
var about: Label
var needs: GridContainer
var names: Label                          # what they are, for a controller: the mouse has them under the pointer
var go: Button
var keep_name: Button
var away: Button
var empty: Label
var right: VBoxContainer
var _sure := false
var _panel: PanelContainer
var _unseen: Array = []                   # pictures still to be drawn, one a frame
var _kinds := 16                         # of blocks shown, two rows; one in a low window

func _init() -> void:
	name = "BlueprintScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.025, 0.02, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var p := W.panel("ModalPanel")
	_panel = p
	W.center_in(self, p)
	var v := W.vbox(12)
	p.add_child(v)
	var top := W.hbox(8)
	v.add_child(top)
	title = W.label("Blueprints", "RowTitle")
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var x := W.button("×", "SegButton", func() -> void: close_requested.emit(), 30)
	x.name = "Close"
	top.add_child(x)
	empty = W.label("No blueprints yet. With the quill in your hand, use one corner of something you built, then the opposite corner: it's drawn up, floor to roof.", "RowSub")
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(empty)
	var h := W.hbox(16)
	v.add_child(h)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(330, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	h.add_child(scroll)
	list = W.vbox(6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	right = W.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(right)
	picture = Picture.new(Vector2(470, 224), true)
	picture.name = "Picture"
	right.add_child(picture)
	var name_row := W.hbox(8)
	right.add_child(name_row)
	field = LineEdit.new()
	field.name = "Name"
	field.max_length = Blueprint.NAME_LEN
	field.custom_minimum_size = Vector2(0, 40)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.select_all_on_focus = true
	field.text_submitted.connect(func(_t: String) -> void: save_name())
	field.text_changed.connect(func(_t: String) -> void: _buttons())
	name_row.add_child(field)
	keep_name = W.button("Keep", "", save_name, 40)
	keep_name.name = "Keep"
	name_row.add_child(keep_name)
	about = W.label("", "RowSub")
	about.name = "About"
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(about)
	needs = GridContainer.new()
	needs.name = "Needs"
	needs.columns = 8
	needs.add_theme_constant_override("h_separation", 4)
	needs.add_theme_constant_override("v_separation", 6)
	right.add_child(needs)
	names = W.label("", "RowSub")
	names.name = "Names"
	names.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(names)
	var room := Control.new()
	room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(room)
	var row := W.hbox(10)
	right.add_child(row)
	go = W.button("Set out", "PrimaryButton", set_out)
	go.name = "SetOut"
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	away = W.button("Delete", "DangerButton", throw_away)
	away.name = "Delete"
	row.add_child(away)

## as much of it as the window has room for
func fit(area: Vector2) -> void:
	_panel.custom_minimum_size.x = minf(860.0, area.x - 24.0)
	scroll.custom_minimum_size = Vector2(clampf(area.x * 0.3, 210.0, 330.0), clampf(area.y - 130.0, 220.0, 440.0))
	picture.custom_minimum_size = Vector2(clampf(area.x * 0.38, 240.0, 470.0), clampf(area.y - 336.0, 90.0, 224.0))
	needs.columns = 8 if area.x >= 860.0 else 6
	_kinds = needs.columns * (2 if area.y >= 600.0 else 1)
	_name_them()
	if is_open: _show()

func open(w: Works, new_one: Blueprint = null) -> void:
	works = w
	is_open = true
	_name_them()
	fresh = new_one != null
	plans = Blueprint.library(dir)
	site = null
	chosen = new_one if fresh else (plans[0] if not plans.is_empty() else null)
	if chosen == null and not works.sites.is_empty(): site = works.sites[0]
	_fill()
	_focus.call_deferred()

func _enter_tree() -> void: Events.on("input_device_changed", _on_device)
func _exit_tree() -> void: Events.off("input_device_changed", _on_device)
func _on_device(_d: Dictionary) -> void: _name_them()

## the words say how many too: a low window has room for them or for the little pictures, not for both
func _name_them() -> void:
	names.visible = Pad.active
	needs.visible = not Pad.active or _kinds > needs.columns

func close() -> void:
	is_open = false
	field.release_focus()
	works = null
	site = null
	chosen = null
	plans = []

func _focus() -> void:
	if not is_open or not is_visible_in_tree(): return
	if fresh and not Pad.active:
		field.grab_focus()
		field.select_all()
	else: default_focus().grab_focus()

func default_focus() -> Control:
	if fresh: return keep_name if Pad.active else field
	return go if go.is_visible_in_tree() and not go.disabled else find_child("Close", true, false)

# ── the list ──
func _process(_dt: float) -> void:
	if _unseen.is_empty(): return
	var e: Array = _unseen.pop_front()
	if is_instance_valid(e[0]): e[0].show_plan(e[1])

func _fill() -> void:
	_unseen.clear()
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	title.text = "A new blueprint" if fresh else "Blueprints"
	scroll.visible = not fresh
	right.visible = chosen != null or site != null
	empty.visible = not right.visible
	scroll.get_parent().visible = right.visible
	if not fresh:
		if not works.sites.is_empty():
			list.add_child(W.label("Set out in this world", "BoneHint"))
			for s in works.sites: list.add_child(_card(s.plan, _place(s), func() -> void: _pick(null, s), s == site))
			list.add_child(W.label("Yours", "BoneHint"))
		for p: Blueprint in plans: list.add_child(_card(p, "%d x %d, %s" % [p.size.x, p.size.z, _tall(p)], func() -> void: _pick(p, null), p == chosen))
	_show()

func _place(s: Works.Site) -> String:
	var where := "Nowhere near a village" if s.village == "" or not works.towns.known.has(s.village) else "In %s" % works.towns.known[s.village].name
	return "%s · %d%%" % [where, roundi(done_part(s) * 100.0)]

func done_part(s: Works.Site) -> float:
	var all := 0
	for n in s.plan.needs(): all += int(n[1])
	var left := 0
	var m := works.missing(s)
	for k in m: left += int(m[k])
	return clampf(1.0 - float(left) / maxi(1, all), 0.0, 1.0)

func _card(p: Blueprint, sub: String, cb: Callable, on: bool) -> Button:
	var b := W.button("", "RowButton", cb, 76)
	b.toggle_mode = true
	b.button_pressed = on
	b.set_meta("plan", p)
	var h := W.hbox(10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	h.offset_top = 6
	h.offset_bottom = -6
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var pic := Picture.new(Vector2(84, 64))
	h.add_child(pic)
	_unseen.append([pic, p])
	var v := W.vbox(2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for l: Label in [W.label(p.name, "RowTitle"), W.label(sub, "RowSub")]:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(l)
	return b

func _pick(p: Blueprint, s: Works.Site) -> void:
	chosen = p
	site = s
	var i := 0
	for b in list.get_children():
		if b is Button: b.set_pressed_no_signal(b.get_meta("plan") == (p if p != null else s.plan))
		i += 1
	_show()

# ── the one that's chosen ──
func _show() -> void:
	_sure = false
	for c in needs.get_children():
		needs.remove_child(c)
		c.queue_free()
	var p: Blueprint = chosen if chosen != null else (site.plan if site != null else null)
	picture.show_plan(p)
	if p == null: return
	field.text = p.name
	field.get_parent().visible = site == null
	var got: Dictionary = works.in_store(site) if site != null else {}
	var want: Array = p.needs()
	if site != null:
		want = []
		var m := works.missing(site)
		for k in m: want.append([k, m[k]])
		want.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var said := PackedStringArray()
	for n: Array in want.slice(0, _kinds):
		var have := int(got.get(int(n[0]), 0)) if site != null and not works.creative else -1
		needs.add_child(_need(int(n[0]), int(n[1]), have))
		said.append("%s %s" % [_count(int(n[1]), have), Data.name_of(int(n[0]))])
	names.text = ", ".join(said)
	about.text = _about(p, want)
	_buttons()

## (a floor lies level with the ground: nothing of it stands above)
static func _tall(p: Blueprint) -> String:
	return "%d high" % (p.size.y - p.sink) if p.size.y > p.sink else "level with the ground"

func _about(p: Blueprint, want: Array) -> String:
	var more := "  and %d more kinds" % (want.size() - _kinds) if want.size() > _kinds else ""
	if site == null: return "%d blocks, %d x %d and %s. It takes:%s" % [p.blocks(), p.size.x, p.size.z, _tall(p), more]
	if works.creative: return "It goes up by itself while you're near."
	if want.is_empty(): return "All of it stands."
	if site.village == "": return "Yours to build. Still to come:%s" % more
	return "Still to come, and what the chest beside it has of it:%s" % more

static func _count(n: int, have: int) -> String: return str(n) if have < 0 else "%d/%d" % [mini(have, n), n]

func _need(id: int, n: int, have: int) -> Control:
	var v := W.vbox(0)
	v.custom_minimum_size = Vector2(54, 0)
	v.tooltip_text = Data.name_of(id)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	var i := Icon.new()
	i.item_id = id
	i.custom_minimum_size = Vector2(34, 34)
	i.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(i)
	var l := W.label(_count(n, have), "RowSub", HORIZONTAL_ALIGNMENT_CENTER)
	if have >= 0: l.add_theme_color_override("font_color", Color("9cc66b") if have >= n else Color("e2a63b"))
	v.add_child(l)
	return v

func _buttons() -> void:
	var named := Blueprint.clean(field.text) != ""
	keep_name.visible = chosen != null and (fresh or Blueprint.clean(field.text) != chosen.name)
	keep_name.disabled = not named
	keep_name.text = "Keep it" if fresh else "Rename"
	go.visible = site == null
	go.disabled = works == null or not works.here
	go.text = "Keep and set out" if fresh else "Set out"
	away.text = "Sure?" if _sure else ("Throw away" if fresh else ("Take it up" if site != null else "Delete"))

func save_name() -> bool:
	if chosen == null: return false
	var n := Blueprint.clean(field.text)
	if n == "": return false
	chosen.name = n
	if not chosen.keep(dir):
		Events.emit_event("toast", {"text": "It couldn't be saved. Is the disk full?", "kind": "warn"})
		return false
	if fresh:
		fresh = false
		Events.emit_event("plan", {"what": "drawn"})
	plans = Blueprint.library(dir)
	for p: Blueprint in plans:
		if p.file == chosen.file: chosen = p
	_fill()
	if Pad.active: _focus.call_deferred()          # (the button just pressed is gone: the D-pad needs another to start from)
	return true

func set_out() -> void:
	if chosen == null or (fresh and not save_name()): return
	var p := chosen
	close_requested.emit()
	Events.emit_event("plan_set_out", {"plan": p})

## Delete, Take it up or Throw away: a second press means it
func throw_away() -> void:
	if not _sure:
		_sure = true
		_buttons()
		return
	if fresh:
		close_requested.emit()
		return
	if site != null: works.take_up(site)
	elif chosen != null: chosen.forget()
	open(works)
