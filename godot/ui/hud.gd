extends Control
## In-game HUD: crosshair, 9-slot hotbar with item icons and counts, the selected item's name, debug
## panel (F3), FPS and coordinates readouts, and toasts. Fed only by the event bus:
##   "hud_hotbar" {slots: [{id, count}], selected}   "hud_debug" {visible, text}
##   "hud_info" {coords, ...}   "toast" {text, kind?}   (visibility is managed by UIRoot)

const ItemIcon := preload("res://ui/item_icon.gd")
const W := preload("res://ui/widgets.gd")
const SLOT_SIZE := 52.0
const SLOTS := 9
const MAX_TOASTS := 5

var crosshair: Control
var hotbar: PanelContainer
var slot_nodes: Array[Control] = []
var slot_icons: Array = []
var slot_counts: Array[Label] = []
var item_name: Label
var debug_panel: PanelContainer
var debug_label: Label
var fps_label: Label
var coords_label: Label
var toasts: VBoxContainer

var selected := 0
var slot_ids: Array[int] = []
var coords_text := ""
var _name_tween: Tween
var _fps_timer := 0.0
var _hotbar_seen := false

func _init() -> void:
	name = "HUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for i in SLOTS:
		slot_ids.append(0)

func _ready() -> void:
	_build()

func _build() -> void:
	# crosshair
	crosshair = Crosshair.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.custom_minimum_size = Vector2(24, 24)
	crosshair.size = Vector2(24, 24)
	crosshair.position = -Vector2(12, 12)
	add_child(crosshair)

	# bottom: item name over the hotbar
	var bottom := W.vbox(4)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -10
	add_child(bottom)
	item_name = W.label("", "HudLabel", HORIZONTAL_ALIGNMENT_CENTER)
	item_name.custom_minimum_size.y = 26
	item_name.modulate.a = 0.0
	bottom.add_child(item_name)
	hotbar = W.panel("HudPanel")
	hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(hotbar)
	var row := W.hbox(2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hotbar.add_child(row)
	for i in SLOTS:
		var s := Slot.new()
		s.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		row.add_child(s)
		var icon: Control = ItemIcon.new()
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 8
		icon.offset_top = 8
		icon.offset_right = -8
		icon.offset_bottom = -8
		s.add_child(icon)
		var n := W.label("", "SlotCount", HORIZONTAL_ALIGNMENT_RIGHT)
		n.set_anchors_preset(Control.PRESET_FULL_RECT)
		n.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		n.offset_right = -4
		n.offset_bottom = 1
		s.add_child(n)
		slot_nodes.append(s)
		slot_icons.append(icon)
		slot_counts.append(n)
	_refresh_selection()

	# top-left debug panel
	debug_panel = W.panel("DebugPanel")
	debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	debug_panel.position = Vector2(8, 8)
	debug_panel.visible = false
	add_child(debug_panel)
	debug_label = W.label("", "HudSmall")
	debug_label.add_theme_constant_override("outline_size", 0)
	debug_label.add_theme_constant_override("line_spacing", 3)
	debug_panel.add_child(debug_label)

	# top-right readouts
	var info := W.vbox(2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	info.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	info.offset_right = -12
	info.offset_top = 8
	add_child(info)
	fps_label = W.label("", "HudSmall", HORIZONTAL_ALIGNMENT_RIGHT)
	coords_label = W.label("", "HudSmall", HORIZONTAL_ALIGNMENT_RIGHT)
	info.add_child(fps_label)
	info.add_child(coords_label)

	# toasts, bottom-right above the hotbar
	toasts = W.vbox(6)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.alignment = BoxContainer.ALIGNMENT_END
	toasts.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toasts.offset_right = -14
	toasts.offset_bottom = -110
	add_child(toasts)
	update_readouts()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 0.25
		update_readouts()

func update_readouts() -> void:
	var show_fps := bool(Settings.get_value("show_fps"))
	fps_label.visible = show_fps
	if show_fps:
		fps_label.text = "%d FPS" % int(Engine.get_frames_per_second())
	var show_coords := bool(Settings.get_value("show_coords")) and coords_text != ""
	coords_label.visible = show_coords
	coords_label.text = coords_text

# ── event handlers (called by UIRoot) ──
func on_hotbar(d: Dictionary) -> void:
	var slots: Array = d.get("slots", [])
	var sel := int(d.get("selected", selected))
	var old_id: int = slot_ids[selected]
	var old_sel := selected
	for i in SLOTS:
		var id := 0
		var count := 0
		if i < slots.size() and slots[i] is Dictionary:
			var s: Dictionary = slots[i]
			id = int(s.get("id", 0))
			count = int(s.get("count", 0))
		slot_ids[i] = id
		slot_icons[i].item_id = id
		slot_counts[i].text = str(count) if id != 0 and count > 1 else ""
	selected = clampi(sel, 0, SLOTS - 1)
	_refresh_selection()
	var cur: int = slot_ids[selected]
	if cur != 0 and (selected != old_sel or cur != old_id or not _hotbar_seen):
		show_item_name(Data.name_of(cur))
	elif cur == 0 and selected != old_sel:
		_hide_item_name()
	_hotbar_seen = true

func _refresh_selection() -> void:
	for i in slot_nodes.size():
		var s: Slot = slot_nodes[i]
		s.selected = i == selected

func show_item_name(text: String) -> void:
	item_name.text = text
	if _name_tween:
		_name_tween.kill()
	item_name.modulate.a = 1.0
	_name_tween = create_tween()
	_name_tween.tween_interval(1.6)
	_name_tween.tween_property(item_name, "modulate:a", 0.0, 0.5)

func _hide_item_name() -> void:
	if _name_tween:
		_name_tween.kill()
	item_name.modulate.a = 0.0

func on_debug(d: Dictionary) -> void:
	debug_panel.visible = bool(d.get("visible", debug_panel.visible))
	if d.has("text"):
		debug_label.text = String(d.text)
	debug_panel.reset_size()

func on_info(d: Dictionary) -> void:
	if d.has("coords"):
		coords_text = String(d.coords)
		update_readouts()

func toast(d: Dictionary) -> void:
	var text := String(d.get("text", ""))
	if text == "":
		return
	while toasts.get_child_count() >= MAX_TOASTS:
		var oldest := toasts.get_child(0)
		toasts.remove_child(oldest)
		oldest.queue_free()
	var p := W.panel("ToastPanel")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if String(d.get("kind", "")) == "warn":
		var sb: StyleBoxFlat = (p.get_theme_stylebox("panel", "ToastPanel") as StyleBoxFlat).duplicate()
		sb.border_color = Color("d4573a")
		p.add_theme_stylebox_override("panel", sb)
	var row := W.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	var icon_id := int(d.get("icon", 0))
	if icon_id > 0:
		var ic: Control = ItemIcon.new()
		ic.custom_minimum_size = Vector2(24, 24)
		ic.item_id = icon_id
		row.add_child(ic)
	var l := W.label(text, "HudLabel")
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_constant_override("outline_size", 0)
	row.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	toasts.add_child(p)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.4)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

# ── pieces ──
class Crosshair extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var shadow := Color(0, 0, 0, 0.55)
		var white := Color(1, 1, 1, 0.92)
		# dark outline first so the cross reads on snow and sky alike
		draw_rect(Rect2(c.x - 2, c.y - 11, 4, 22), shadow)
		draw_rect(Rect2(c.x - 11, c.y - 2, 22, 4), shadow)
		draw_rect(Rect2(c.x - 1, c.y - 10, 2, 20), white)
		draw_rect(Rect2(c.x - 10, c.y - 1, 20, 2), white)

class Slot extends Control:
	var selected := false:
		set(v):
			if v != selected:
				selected = v
				z_index = 1 if v else 0
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if selected:
			draw_rect(r.grow(2), Color("1c1a16"))
			draw_rect(r, Color("e2a63b"))
			draw_rect(r.grow(-3), Color(0.33, 0.27, 0.16, 0.95))
			draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(r.size.x - 6, 2)), Color(1, 0.85, 0.5, 0.35))
		else:
			draw_rect(r, Color(0.23, 0.22, 0.2, 0.55))
			draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(0, 0, 0, 0.35))
			draw_rect(Rect2(r.position, Vector2(2, r.size.y)), Color(0, 0, 0, 0.35))
			draw_rect(Rect2(Vector2(r.position.x, r.end.y - 2), Vector2(r.size.x, 2)), Color(1, 1, 1, 0.08))
