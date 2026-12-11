extends RefCounted
## Small builders shared by the UI screens. Every button made here clicks (Events "sfx" {name: "click"}).

static func click() -> void:
	Events.emit_event("sfx", {"name": "click"})

static func button(text: String, variation: String = "", cb: Callable = Callable(), min_h: float = 46.0) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.custom_minimum_size.y = min_h
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func() -> void: Events.emit_event("sfx", {"name": "click"}))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

static func label(text: String, variation: String = "", align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func panel(variation: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	return p

static func spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## a full-rect screen layer (blocks clicks from reaching the game) with a centre container
static func screen(name: String) -> Control:
	var s := Control.new()
	s.name = name
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	s.visible = false
	return s

static func center_in(parent: Control, child: Control) -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(child)
	parent.add_child(c)
	return c

## "just now", "5 min ago", "3 h ago", "yesterday", or a date
static func time_ago(unix: int) -> String:
	if unix <= 0:
		return "never"
	var now := int(Time.get_unix_time_from_system())
	var s := now - unix
	if s < 90:
		return "just now"
	if s < 3600:
		return "%d min ago" % int(round(s / 60.0))
	if s < 86400:
		return "%d h ago" % int(round(s / 3600.0))
	if s < 172800:
		return "yesterday"
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	var d := Time.get_datetime_dict_from_unix_time(unix + bias * 60)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s %d" % [int(d.day), months[int(d.month) - 1], int(d.year)]
