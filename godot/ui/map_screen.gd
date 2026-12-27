extends Control
## The map screen (stage 4b; M, or View on a controller). The world keeps running behind it, as with the
## inventory. Left: everything you've explored in this dimension (WorldMap's regions), with your waypoints,
## the death point, the spawn, you, and a search circle for each Barrow a villager told you about (hover it
## for their words). Right: the waypoint list.
##   mouse: drag to move, wheel to zoom (around the pointer), right-click to drop a waypoint there,
##          double-click to go there (creative only)
##   controller: the virtual pointer (left stick), A drag, X waypoint, Y back to you, LB/RB or the right
##          stick zoom
##   the list: each waypoint's picture (click: the next one, right-click: back), colour (click: the next), name (type to rename), Find (centres the
##          map on it), Show/Hide (on the compass and minimap), Go (creative), × delete; and the death
##          point's Find and Clear
## UIRoot opens it on "open_map" (sent by Navigation) and closes it on M, Escape or B.

signal close_requested

const UITheme := preload("res://ui/theme.gd")
const Prompts := preload("res://ui/prompts.gd")
const W := preload("res://ui/widgets.gd")
const NavIcons := preload("res://ui/nav_icons.gd")
const VirtualCursor := preload("res://ui/virtual_cursor.gd")
const Compass := preload("res://ui/compass.gd")

const PANEL_W := 340.0
const MIN_SCALE := 0.25
const MAX_SCALE := 8.0
const ZOOM_STEP := 1.25
const REDRAW_SECONDS := 0.25

var nav: Navigation = null
var is_open := false
var center := Vector2.ZERO            # the map's middle, in blocks (x, z)
var scale_px := 2.0                   # screen pixels per block
var canvas: Control
var panel: PanelContainer
var title: Label
var where: Label
var list: VBoxContainer
var scroll: ScrollContainer
var readout: Label
var hint: Label
var _above_bar: Control
var vcursor: VirtualCursor
var _dragging := false
var _drag_from := Vector2.ZERO
var _drag_center := Vector2.ZERO
var _opened_frame := -1
var _redraw_t := 0.0
var _rows_dirty := true
var _hover := {}
var _hover_ring := {}              # the rumour circle under the pointer (rumour_rings()), when no marker is

func _init() -> void:
	name = "MapScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.065, 0.058, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	canvas = MapCanvas.new()
	canvas.screen = self
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.offset_right = -PANEL_W
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	canvas.clip_contents = true
	canvas.gui_input.connect(_on_canvas_input)
	add_child(canvas)
	var arrows := RingArrows.new()
	arrows.name = "RingArrows"
	arrows.screen = self
	arrows.set_anchors_preset(Control.PRESET_FULL_RECT)
	arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(arrows)
	_build_panel()
	readout = W.label("", "HudSmall")
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	readout.grow_vertical = Control.GROW_DIRECTION_BEGIN
	readout.offset_left = 16
	readout.offset_bottom = -12
	add_child(readout)
	vcursor = VirtualCursor.new()
	vcursor.name = "PadCursor"
	vcursor.screen = self
	vcursor.doubles = true
	add_child(vcursor)

func _build_panel() -> void:
	panel = W.panel("InsetPanel")
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -PANEL_W
	add_child(panel)
	var box := W.vbox(8)
	panel.add_child(box)
	var top := W.hbox(8)
	box.add_child(top)
	title = W.label("Map", "RowTitle")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close := W.button("×", "SegButton", func() -> void: close_requested.emit(), 34.0)
	close.custom_minimum_size.x = 38
	close.tooltip_text = "Close the map"
	top.add_child(close)
	where = W.label("", "RowSub")
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(where)
	var acts := W.hbox(6)
	box.add_child(acts)
	var add := W.button("Waypoint here", "PrimaryButton", _add_here, 38.0)
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acts.add_child(add)
	var me := W.button("Find me", "SegButton", recenter, 38.0)
	acts.add_child(me)
	var sec := W.label("WAYPOINTS", "SectionLabel")
	box.add_child(sec)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	list = W.vbox(6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	hint = W.label("", "RowSub")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_above_bar = W.spacer(26)          # (a controller's prompts lie over the bottom of the window)
	box.add_child(_above_bar)

func _ready() -> void:
	Events.on("waypoints_changed", _on_waypoints_changed)
	Events.on("input_device_changed", _on_device)

func _exit_tree() -> void:
	Events.off("waypoints_changed", _on_waypoints_changed)
	Events.off("input_device_changed", _on_device)

func _on_waypoints_changed(_d: Dictionary) -> void:
	_rows_dirty = true
	canvas.queue_redraw()

func _on_device(_d: Dictionary) -> void:
	if is_open:
		_update_hint()
		_rows_dirty = true
		vcursor.visible = Pad.active
		if not Pad.active:
			vcursor.release_all()

# ── open and close ──
func open(n: Navigation) -> void:
	nav = n
	is_open = true
	_opened_frame = Engine.get_process_frames()
	var p := nav.player_pos()
	center = Vector2(p.x, p.z)
	_dragging = false
	_rows_dirty = true
	Pad.cursor_mode = true
	vcursor.visible = Pad.active
	if Pad.active:
		vcursor.place(get_viewport_rect().size * 0.5 if is_inside_tree() else Vector2(400, 300))
	title.text = "Map · %s" % Dims.display_name(nav.dim())
	_update_hint()
	_refresh_rows()
	canvas.queue_redraw()

func close() -> void:
	if not is_open:
		return
	is_open = false
	_dragging = false
	vcursor.release_all()
	vcursor.visible = false
	Pad.cursor_mode = false
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f != null and is_ancestor_of(f):
		f.release_focus()

func _update_hint() -> void:
	var lines: Array[String] = []
	if not Pad.active:          # (a controller's buttons are in the bar at the bottom of the window)
		lines.append("Drag to move · wheel to zoom · right-click: waypoint there")
	if nav != null and nav.creative():
		lines.append("Creative: %s (or Go) to go there." % (Prompts.plain("{accept} twice", true) if Pad.active else "double-click"))
	hint.text = "\n".join(lines)
	_above_bar.visible = Pad.active
	readout.offset_bottom = -44 if Pad.active else -12          # (clear of that bar)
	readout.offset_top = readout.offset_bottom

# ── every frame ──
func _process(dt: float) -> void:
	if not is_open or not is_visible_in_tree() or nav == null or not is_instance_valid(nav):
		return
	if Pad.active:
		vcursor.update(dt)
	if _rows_dirty:
		_refresh_rows()
	_redraw_t -= dt
	if _redraw_t <= 0.0:
		_redraw_t = REDRAW_SECONDS      # you move, and new tiles arrive, behind the screen
		canvas.queue_redraw()
		var p := nav.player_pos()
		where.text = whereabouts(p)
		_refresh_distances()

## where you are, the date, and how far it is to the equator and the pole
func whereabouts(p: Vector3) -> String:
	var out := "You: %d, %d, %d" % [floori(p.x), floori(p.y), floori(p.z)]
	if globe(): out += " · " + Globe.belt(Globe.lat(p.z))
	if Seasons.current != null and nav.dim() == Dims.OVER: out += "\n" + Seasons.current.date()
	if globe():
		for north in [true, false]:
			var m := Globe.ahead(p.z, north)
			out += "\n%s: %s %s" % [m.name, Compass.distance_text(m.far), "north" if north else "south"]
	return out

## this map has an equator and poles
func globe() -> bool:
	return nav != null and nav.dim() == Dims.OVER and Globe.known()

func _input(event: InputEvent) -> void:
	if not is_open or not is_visible_in_tree():
		return
	# the map bound to a mouse button closes with it too
	if event is InputEventMouseButton and event.pressed and event.is_action_pressed("map") \
			and (event as InputEventMouseButton).button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		get_viewport().set_input_as_handled()
		if Engine.get_process_frames() != _opened_frame:
			close_requested.emit()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		if event.is_action_pressed("map") and Engine.get_process_frames() != _opened_frame:
			get_viewport().set_input_as_handled()
			close_requested.emit()
	elif event is InputEventJoypadButton and Pad.active:
		var e := event as InputEventJoypadButton
		var fresh := Engine.get_process_frames() == _opened_frame
		match e.button_index:
			JOY_BUTTON_A:
				if not fresh:
					vcursor.button(MOUSE_BUTTON_LEFT, e.pressed)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_X:
				if not fresh:
					vcursor.button(MOUSE_BUTTON_RIGHT, e.pressed)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_Y:
				if e.pressed and not fresh:
					recenter()
				get_viewport().set_input_as_handled()
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				if e.pressed:
					zoom_at(canvas.size * 0.5, ZOOM_STEP if e.button_index == JOY_BUTTON_RIGHT_SHOULDER else 1.0 / ZOOM_STEP)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
				get_viewport().set_input_as_handled()      # (the pointer reads them itself; the engine would go from field to field as well)
			JOY_BUTTON_BACK:
				if e.pressed and not fresh:
					close_requested.emit()
				get_viewport().set_input_as_handled()

# ── the map: moving, zooming, clicking ──
## a world point (blocks, x/z) on the canvas
func to_canvas(w: Vector2) -> Vector2:
	return (w - center) * scale_px + canvas.size * 0.5

## a canvas point in the world (blocks, x/z)
func to_world(c: Vector2) -> Vector2:
	return center + (c - canvas.size * 0.5) / scale_px

func zoom_at(at: Vector2, k: float) -> void:
	var before := to_world(at)
	scale_px = clampf(scale_px * k, MIN_SCALE, MAX_SCALE)
	center = before - (at - canvas.size * 0.5) / scale_px
	_tell()

func recenter() -> void:
	if nav == null:
		return
	var p := nav.player_pos()
	center = Vector2(p.x, p.z)
	_tell()

func find(pos: Vector3) -> void:
	center = Vector2(pos.x, pos.z)
	_tell()

## the map has moved: the line at the bottom tells of what is under the pointer now, or, with the pointer off the map (on a
## Find), of the middle of the picture
func _tell() -> void:
	canvas.queue_redraw()
	if nav == null or not is_inside_tree(): return
	var at := canvas.get_local_mouse_position() if not Pad.active else canvas.get_global_transform().affine_inverse() * vcursor.pos
	_update_readout(at if Rect2(Vector2.ZERO, canvas.size).has_point(at) and not panel.get_global_rect().has_point(canvas.get_global_transform() * at) else canvas.size * 0.5)

func _on_canvas_input(event: InputEvent) -> void:
	if not is_open or nav == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed and mb.double_click and nav.creative():
					_teleport(to_world(mb.position))
				elif mb.pressed:
					_dragging = true
					_drag_from = mb.position
					_drag_center = center
					var f := get_viewport().gui_get_focus_owner()
					if f != null:
						f.release_focus()
				else:
					_dragging = false
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					var w := to_world(mb.position)
					var wp := nav.add_at(floori(w.x), floori(w.y))
					Events.emit_event("toast", {"text": "%s added" % String(wp.name)})
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					zoom_at(mb.position, ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					zoom_at(mb.position, 1.0 / ZOOM_STEP)
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			center = _drag_center - (mm.position - _drag_from) / scale_px
		_update_readout(mm.position)
		canvas.queue_redraw()
	elif event is InputEventMagnifyGesture:
		zoom_at((event as InputEventMagnifyGesture).position, (event as InputEventMagnifyGesture).factor)
	elif event is InputEventPanGesture:
		center += (event as InputEventPanGesture).delta * 8.0 / scale_px
		canvas.queue_redraw()

func _update_readout(at: Vector2) -> void:
	var w := to_world(at)
	readout.text = "%d, %d" % [floori(w.x), floori(w.y)]
	_hover = marker_at(at)
	var was: Dictionary = _hover_ring
	_hover_ring = {} if not _hover.is_empty() else ring_at(at)
	if not _hover.is_empty():
		readout.text += "   %s · %s away" % [String(_hover.name), Compass.distance_text(Vector3(_hover.pos).distance_to(nav.player_pos()))]
	elif not _hover_ring.is_empty():
		readout.text += "   A Barrow is somewhere in this circle" if not _hover_ring.get("scrap", false) and not _hover_ring.has("beast") else "   " + String(_hover_ring.text)
	if _hover.is_empty() and _hover_ring.is_empty() and nav.care != null and nav.care.here:
		var how := Care.stage(nav.care.mood(Care.region(w.x, w.y)))
		if how != 0: readout.text += "   The land here is %s" % Care.STAGES[how]
	if was != _hover_ring:
		canvas.queue_redraw()

## the rumour circle a canvas point is inside (the smallest, if they overlap), or {}
func ring_at(at: Vector2) -> Dictionary:
	var best := {}
	var w := to_world(at)
	for r: Dictionary in nav.rumour_rings():
		if w.distance_to(r.centre) <= float(r.r) and (best.is_empty() or float(r.r) < float(best.r)):
			best = r
	return best

## the marker drawn under a canvas point, or {}
func marker_at(at: Vector2) -> Dictionary:
	var best := {}
	var best_d := 12.0
	for m: Dictionary in nav.markers(true):
		var d := to_canvas(Vector2(m.pos.x, m.pos.z)).distance_to(at)
		if d < best_d:
			best_d = d
			best = m
	return best

func _teleport(w: Vector2) -> void:
	var y := nav.player_pos().y
	if nav.main != null and nav.main.world != null and nav.main.world.is_ready_at(floori(w.x), floori(w.y)):
		var c: Chunk = nav.main.world.get_chunk(floori(w.x) >> 4, floori(w.y) >> 4)
		var s := c.surface_y(floori(w.x) & 15, floori(w.y) & 15)
		if s >= 0:
			y = s + 1
	Events.emit_event("teleport_requested", {"pos": Vector3(floorf(w.x) + 0.5, y, floorf(w.y) + 0.5)})
	center = w
	canvas.queue_redraw()

func _add_here() -> void:
	if nav == null:
		return
	var wp := nav.add_here()
	Events.emit_event("toast", {"text": "%s added" % String(wp.name)})

# ── the list ──
func _refresh_rows() -> void:
	_rows_dirty = false
	if nav == null:
		return
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var d := nav.dim()
	if nav.waypoints.death_in(d):
		list.add_child(_death_row())
	for ring: Dictionary in nav.rumour_rings():
		list.add_child(_ring_row(ring))
	var wps := nav.waypoints.in_dim(d)
	for w in wps:
		list.add_child(_waypoint_row(w))
	if wps.is_empty():
		var none := W.label("No waypoints here yet. Press %s while playing, or %s the map." % ([Prompts.plain("{waypoint}", true), Prompts.plain("{pad_x} on", true)] if Pad.active else [Settings.key_label(Settings.key_for("waypoint")), "right-click"]), "RowSub")
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(none)
	_refresh_distances()

func _death_row() -> Control:
	var p := W.panel("SettingRow")
	var row := W.hbox(6)
	p.add_child(row)
	var icon := IconBox.new()
	icon.marker = {"kind": "death"}
	row.add_child(icon)
	var txt := W.vbox(0)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(txt)
	txt.add_child(W.label("Death point", "SettingLabel"))
	var sub := W.label("", "RowSub")
	sub.set_meta("pos", _death_pos())
	sub.add_to_group("map_dist")
	txt.add_child(sub)
	row.add_child(_small("Find", func() -> void: find(_death_pos())))
	row.add_child(_small("Clear", func() -> void: nav.waypoints.clear_death(), "DangerButton"))
	return p

func _death_pos() -> Vector3:
	var dp: Vector3i = nav.waypoints.death.get("pos", Vector3i.ZERO)
	return Vector3(dp.x + 0.5, dp.y, dp.z + 0.5)

func _waypoint_row(w: Dictionary) -> Control:
	var id := int(w.id)
	var wp: Vector3i = w.pos
	var pos := Vector3(wp.x + 0.5, wp.y, wp.z + 0.5)
	var p := W.panel("SettingRow")
	var box := W.vbox(4)
	p.add_child(box)
	var top := W.hbox(6)
	box.add_child(top)
	var gem := IconBox.new()
	gem.name = "Shape"
	gem.marker = {"kind": "waypoint", "color": w.color, "shape": w.shape}
	gem.tooltip_text = "Change the picture (right-click: back)"
	gem.mouse_filter = Control.MOUSE_FILTER_STOP
	gem.pressed.connect(func(back: bool) -> void: nav.waypoints.cycle_shape(id, back))
	top.add_child(gem)
	var dot := IconBox.new()
	dot.name = "Colour"
	dot.custom_minimum_size.x = 22
	dot.marker = {"kind": "swatch", "color": w.color}
	dot.tooltip_text = "Change colour"
	dot.mouse_filter = Control.MOUSE_FILTER_STOP
	dot.pressed.connect(func(_back: bool) -> void: nav.waypoints.cycle_color(id))
	top.add_child(dot)
	var name_edit := LineEdit.new()
	name_edit.text = String(w.name)
	name_edit.max_length = Waypoints.MAX_NAME
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.select_all_on_focus = true
	name_edit.text_submitted.connect(func(t: String) -> void:
		name_edit.release_focus())
	name_edit.focus_exited.connect(func() -> void:
		if not nav.waypoints.rename(id, name_edit.text):
			name_edit.text = String(nav.waypoints.find(id).get("name", name_edit.text)))
	top.add_child(name_edit)
	var del := _small("×", func() -> void: nav.waypoints.remove(id), "DangerButton")
	del.tooltip_text = "Delete"
	top.add_child(del)
	var bottom := W.hbox(6)
	box.add_child(bottom)
	var sub := W.label("", "RowSub")
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.set_meta("pos", pos)
	sub.add_to_group("map_dist")
	bottom.add_child(sub)
	bottom.add_child(_small("Find", func() -> void: find(pos)))
	var shown := bool(w.shown)
	bottom.add_child(_small("Hide" if shown else "Show", func() -> void: nav.waypoints.set_shown(id, not shown)))
	if nav.creative():
		bottom.add_child(_small("Go", func() -> void: _teleport(Vector2(pos.x, pos.z))))
	if not shown:
		p.modulate.a = 0.6
	return p

func _small(text: String, cb: Callable, variation := "SegButton") -> Button:
	var b := W.button(text, variation, cb, 30.0)
	b.custom_minimum_size.x = 30 if text.length() <= 1 else 0
	b.add_theme_font_size_override("font_size", 14)
	return b

## the "x, y, z · 120 m" lines under each row
func _refresh_distances() -> void:
	if nav == null:
		return
	var you := nav.player_pos()
	for l in get_tree().get_nodes_in_group("map_dist") if is_inside_tree() else []:
		if not is_ancestor_of(l):
			continue
		if l.has_meta("ring"):
			(l as Label).text = way_to(l.get_meta("ring"), Vector2(you.x, you.z))
			continue
		var p: Vector3 = l.get_meta("pos")
		(l as Label).text = "%d, %d, %d · %s" % [floori(p.x), floori(p.y), floori(p.z), Compass.distance_text(p.distance_to(you))]

# ── the controller's pointer (VirtualCursor) ──
## (a row that is scrolled out of sight is no place for the pointer)
func cursor_targets() -> Array:
	var sight := scroll.get_global_rect()
	return _stops(panel).filter(func(c: Control) -> bool: return not scroll.is_ancestor_of(c) or sight.has_point(c.get_global_rect().get_center())).map(func(c: Control) -> Rect2: return c.get_global_rect())

func _stops(of: Node) -> Array:
	return _controls(of).filter(func(c) -> bool: return (c is Button or c is LineEdit or (c is IconBox and c.mouse_filter == Control.MOUSE_FILTER_STOP)) and c.is_visible_in_tree())

## up and down on the list the D-pad goes on past its edges
func cursor_rows(at: Vector2, dir: Vector2) -> Array:
	if dir.y == 0.0 or not scroll.get_global_rect().has_point(at): return []
	return _stops(list).map(func(c: Control) -> Rect2: return c.get_global_rect())

func cursor_reveal(at: Vector2) -> Vector2:
	var sight := scroll.get_global_rect()
	for row: Control in list.get_children():
		var r := row.get_global_rect()
		if not r.has_point(at): continue
		var by := maxf(0.0, r.end.y - sight.end.y) if r.position.y >= sight.position.y else r.position.y - sight.position.y
		var k := scroll.get_global_transform().get_scale().y
		var was := scroll.scroll_vertical
		scroll.scroll_vertical += int(signf(by) * ceilf(absf(by) / k))
		return Vector2(0.0, (was - scroll.scroll_vertical) * k)
	return Vector2.ZERO

func _controls(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		out.append(c)
		out.append_array(_controls(c))
	return out

func cursor_scroll(at: Vector2, px: float) -> void:
	if panel.get_global_rect().has_point(at):
		scroll.scroll_vertical += int(px)
	else:
		zoom_at(canvas.get_global_transform().affine_inverse() * at, pow(ZOOM_STEP, -px / 120.0))

func cursor_scale() -> float:
	return get_global_transform_with_canvas().get_scale().x

# ── the rings (where a Barrow, or whatever a Mossling smelled, lies somewhere) ──
## which way and how far, in words. Told in the list, for a ring that's off the picture as much as for one that isn't
static func way_to(ring: Dictionary, you: Vector2) -> String:
	var d := Vector2(ring.centre) - you
	if d.length() <= float(ring.r): return "You're inside it"
	return "%s %s" % [Compass.distance_text(d.length()), Barrows.DIRS[posmod(roundi(atan2(d.x, -d.y) / (TAU / 8.0)), 8)]]

func _ring_row(ring: Dictionary) -> Control:
	var p := W.panel("SettingRow")
	p.name = "Ring"
	p.tooltip_text = String(ring.text)
	var row := W.hbox(6)
	p.add_child(row)
	var icon := IconBox.new()
	icon.marker = {"kind": "ring", "color": ring_ink(ring)}
	row.add_child(icon)
	var txt := W.vbox(0)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(txt)
	var called := W.label("Something buried" if ring.get("scrap", false) else String(ring.get("beast", "A Barrow")), "SettingLabel")
	called.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART      # (a beast's whole name is longer than the panel is wide)
	called.custom_minimum_size.x = 120
	txt.add_child(called)
	var sub := W.label("", "RowSub")
	sub.set_meta("ring", ring)
	sub.add_to_group("map_dist")
	txt.add_child(sub)
	row.add_child(_small("Find", func() -> void: find_ring(ring)))
	return p

static func ring_ink(ring: Dictionary) -> Color: return ring.get("ink", UITheme.EMBER if ring.get("scrap", false) else UITheme.OCHRE)

## the map goes there, and far enough out to see all of it
func find_ring(ring: Dictionary) -> void:
	scale_px = clampf(minf(scale_px, minf(canvas.size.x, canvas.size.y) * 0.35 / float(ring.r)), MIN_SCALE, MAX_SCALE)
	find(Vector3(ring.centre.x, 0.0, ring.centre.y))

## the rings that are off the picture: [{ring, at (where its arrow goes), out (which way)}]
func rings_outside() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if nav == null: return out
	var area := Rect2(Vector2.ZERO, canvas.size)
	var edge := area.grow_individual(-30.0, -30.0, -30.0, -64.0)          # (under it are the buttons' names)
	var mid := edge.get_center()
	for ring: Dictionary in nav.rumour_rings():
		var c := to_canvas(ring.centre)
		if area.grow(float(ring.r) * scale_px * 0.7).has_point(c): continue
		var way := (c - mid).normalized()
		var reach := minf(edge.size.x * 0.5 / maxf(absf(way.x), 1e-4), edge.size.y * 0.5 / maxf(absf(way.y), 1e-4))
		out.append({"ring": ring, "at": mid + way * reach, "out": way})
	return out

## their arrows, over the map, so that only this is drawn again while they swell and shrink
class RingArrows extends Control:
	var screen
	var _t := 0.0
	var _some := false

	func _process(dt: float) -> void:
		if not screen.is_open or not is_visible_in_tree(): return
		_t += dt
		var some: bool = not screen.rings_outside().is_empty()
		if some or _some: queue_redraw()
		_some = some

	func _draw() -> void:
		if screen.nav == null or not is_instance_valid(screen.nav): return
		var font := UITheme.font_bold()
		var p: Vector3 = screen.nav.player_pos()
		var told: Array[Rect2] = []
		for o: Dictionary in screen.rings_outside():
			var ink: Color = screen.ring_ink(o.ring)
			var up := Vector2(o.out) * (1.0 + 0.12 * sin(_t * 3.2))          # (long and notched: you see which end is the tip)
			var side := Vector2(-up.y, up.x)
			var tip := Vector2(o.at) + Vector2(o.out) * 3.0 * sin(_t * 3.2)
			var pts := PackedVector2Array([tip + up * 15.0, tip + side * 10.0 - up * 11.0, tip - up * 5.0, tip - side * 10.0 - up * 11.0])
			draw_colored_polygon(pts, ink)
			NavIcons._outline(self, pts, 1.0, 2.0)
			var far := Compass.distance_text(Vector2(o.ring.centre).distance_to(Vector2(p.x, p.z)))
			var wide := font.get_string_size(far, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			var mid := Vector2(o.at) - Vector2(o.out) * (24.0 + absf(o.out.x) * wide * 0.5)
			var box := Rect2(mid - Vector2(wide * 0.5, 10), Vector2(wide, 20))
			if told.any(func(r: Rect2) -> bool: return r.intersects(box)): continue          # (two that lie the same way)
			told.append(box)
			draw_string_outline(font, mid + Vector2(-wide * 0.5, 6), far, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color(UITheme.INK, 0.9))
			draw_string(font, mid + Vector2(-wide * 0.5, 6), far, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)

# ── drawing the map ──
class MapCanvas extends Control:
	const LAND := """
shader_type canvas_item;
uniform vec2 center;          // the map's middle, in blocks (x, z)
uniform vec2 half_size;       // and on the canvas
uniform float scale;
varying vec2 at;
#include "res://world/map_snow.gdshaderinc"
void vertex() { at = center + (VERTEX - half_size) / scale; }
void fragment() { COLOR.rgb = with_snow(COLOR.rgb, at); }
"""
	var screen
	var snow := MapSnow.new()
	var mat := ShaderMaterial.new()
	var _land_item := RID()          # the land is drawn behind everything else, with a shader of its own

	func _init() -> void:
		mat.shader = Shader.new()
		mat.shader.code = LAND
		_land_item = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_land_item, get_canvas_item())
		RenderingServer.canvas_item_set_draw_behind_parent(_land_item, true)
		RenderingServer.canvas_item_set_material(_land_item, mat.get_rid())
		RenderingServer.canvas_item_set_default_texture_filter(_land_item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST_WITH_MIPMAPS)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and _land_item.is_valid(): RenderingServer.free_rid(_land_item)

	func _draw() -> void:
		RenderingServer.canvas_item_clear(_land_item)
		var s = screen
		var nav: Navigation = s.nav
		if nav == null or not is_instance_valid(nav) or nav.map == null or size.x < 40.0 or size.y < 40.0:
			return
		var area := Rect2(Vector2.ZERO, size)
		# the explored regions, under snow where it's winter
		mat.set_shader_parameter("center", s.center)
		mat.set_shader_parameter("half_size", size * 0.5)
		mat.set_shader_parameter("scale", s.scale_px)
		snow.tell(mat, s.center, maxf(size.x, size.y) / s.scale_px, nav.dim() == Dims.OVER)
		var rpx := float(WorldMap.RPX)
		for rk in nav.map.known_regions():
			var r := Rect2(s.to_canvas(Vector2(rk.x * rpx, rk.y * rpx)), Vector2(rpx, rpx) * s.scale_px)
			if not r.intersects(area):
				continue
			var tex := nav.map.region_texture(rk)
			if tex != null:
				tex.draw_rect(_land_item, r, false)
		if nav.care != null and nav.care.here: _land(s, nav.care, nav.map, area)
		# a faint grid every 256 blocks (with coordinates), finer every 16 when zoomed in
		_grid(s, 16.0 if s.scale_px >= 4.0 else (128.0 if s.scale_px >= 0.75 else 512.0))
		var font := UITheme.font_bold()
		if s.globe(): _globe(s, nav.map, font)
		# rumours: a soft search circle for each Barrow a villager told you about
		for ring: Dictionary in nav.rumour_rings():
			_rumour_ring(s, ring, font, ring == s._hover_ring)
		if nav.towns != null and nav.towns.here:
			for id: String in nav.towns.known:
				var k: Dictionary = nav.towns.known[id]
				var at: Vector2 = s.to_canvas(Vector2(k.x, k.z))
				if not area.grow(60).has_point(at): continue
				var big := int(k.rank) >= 3
				NavIcons.pin(self, "house", at, UITheme.OCHRE if int(k.rank) >= 2 else UITheme.BONE_DIM, 1.2 if big else 0.9)
				var px := 19 if big else 15
				if s.scale_px < (0.2 if big else 0.4): continue
				var wide := font.get_string_size(k.name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				draw_string_outline(font, at + Vector2(-wide * 0.5, -13), k.name, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(UITheme.INK, 0.85))
				draw_string(font, at + Vector2(-wide * 0.5, -13), k.name, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UITheme.OCHRE if int(k.rank) >= 2 else UITheme.BONE)
		# markers, then you
		var you := nav.player_pos()
		var sc := clampf(0.8 + s.scale_px * 0.12, 0.85, 1.35)
		for m: Dictionary in nav.markers(true):
			var at: Vector2 = s.to_canvas(Vector2(m.pos.x, m.pos.z))
			if not area.grow(20).has_point(at):
				continue
			var alpha := 0.45 if String(m.kind) == "waypoint" and not bool(m.get("shown", true)) else 1.0
			NavIcons.marker(self, m, at, sc, alpha)
			if s.scale_px >= 0.75 or m == s._hover:
				var txt := String(m.name)
				var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				var tp := at + Vector2(-w * 0.5, 12.0 * sc + 13.0)
				draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(UITheme.INK, 0.85 * alpha))
				draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(UITheme.BONE, alpha))
		var me: Vector2 = s.to_canvas(Vector2(you.x, you.z))
		if area.grow(-6).has_point(me):
			NavIcons.player_arrow(self, me, Vector2(0, -1).rotated(deg_to_rad(nav.heading())), 1.15)
		else:
			# off screen: an arrow on the edge toward you
			var mid := size * 0.5
			var dir := (me - mid).normalized()
			var t := minf(absf((mid.x - 16.0) / dir.x) if absf(dir.x) > 1e-4 else INF, absf((mid.y - 16.0) / dir.y) if absf(dir.y) > 1e-4 else INF)
			NavIcons.edge_arrow(self, mid + dir * t, dir, Color.WHITE, 2.0)
		if s.globe(): _ribbon(s, you.z)
		# north is up: a small rose in the corner
		var np := Vector2(size.x - 30, 34)
		draw_circle(np, 16, Color(UITheme.INK, 0.75))
		draw_colored_polygon(PackedVector2Array([np + Vector2(0, -12), np + Vector2(5, 2), np + Vector2(-5, 2)]), UITheme.OCHRE)
		draw_colored_polygon(PackedVector2Array([np + Vector2(0, 12), np + Vector2(5, 2), np + Vector2(-5, 2)]), UITheme.BONE_DIM)
		draw_string(font, np + Vector2(-5, -15), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.OCHRE)

	## one rumour: a faint ochre disc with a dashed rim, a "?" in the middle, and the villager's words on hover
	func _rumour_ring(s, ring: Dictionary, font: Font, hot: bool) -> void:
		var c: Vector2 = s.to_canvas(ring.centre)
		var rad: float = float(ring.r) * s.scale_px
		if not Rect2(Vector2.ZERO, size).grow(rad).has_point(c) or rad < 3.0:
			return
		var ink: Color = s.ring_ink(ring)      # (red on a Mossling's scrap, a beast's own for the ones with a name)
		draw_circle(c, rad, Color(ink, 0.16 if hot else 0.09))
		var n := clampi(int(rad * 0.35), 16, 96)          # dashes round the rim
		var rim := Color(ink, 0.9 if hot else 0.6)
		for i in n:
			var a0 := TAU * float(i) / float(n)
			draw_arc(c, rad, a0, a0 + TAU / float(n) * 0.55, 4, rim, 2.0 if hot else 1.5, true)
		if rad >= 10.0:
			draw_string_outline(font, c + Vector2(-5, 7), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color(UITheme.INK, 0.8))
			draw_string(font, c + Vector2(-5, 7), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
		if hot:
			var txt := String(ring.text) if ring.has("beast") else "\u201c%s\u201d" % String(ring.text)
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var tp := Vector2(clampf(c.x - w * 0.5, 8.0, maxf(8.0, size.x - w - 8.0)), clampf(c.y - rad - 10.0, 22.0, size.y - 8.0))
			draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(UITheme.INK, 0.9))
			draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UITheme.BONE)

	## how the land is, where you've been: a little green over what thrives, a straw brown over what's worn out
	func _land(s, care: Care, map: WorldMap, area: Rect2) -> void:
		var cell: Vector2 = Vector2.ONE * 16.0 * s.scale_px
		var cells := {}
		for r: Vector2i in care.land:
			if absf(care.mood(r)) < 10.0: continue
			for z in range(-2, 6):
				for x in range(-2, 6): cells[Vector2i(r.x * 4 + x, r.y * 4 + z)] = true
		for c: Vector2i in cells:
			var rect := Rect2(s.to_canvas(Vector2(c) * 16.0), cell)
			var m := care.at(c.x * 16.0 + 8.0, c.y * 16.0 + 8.0)
			if absf(m) < 5.0 or not rect.intersects(area) or map.color_at(c.x * 16 + 8, c.y * 16 + 8).a < 0.5: continue
			draw_rect(rect, Color(Color(0.36, 0.80, 0.24) if m > 0.0 else Color(0.82, 0.52, 0.20), 0.55 * absf(m) / 100.0))

	## the equator, the polar circles and the poles, drawn over the land you've explored and nowhere else
	func _globe(s, map: WorldMap, font: Font) -> void:
		var step := 16.0 * maxf(1.0, roundf(0.5 / s.scale_px))
		var left := floorf(s.to_world(Vector2.ZERO).x / step) * step
		var right: float = s.to_world(size).x
		for l: Dictionary in Globe.lines(s.to_world(Vector2.ZERO).y, s.to_world(size).y):
			var y: float = s.to_canvas(Vector2(0, l.z)).y
			var from := NAN
			var best := Vector2.ZERO                 # the longest stretch: where its name goes
			var x := left
			while x <= right + step:
				var seen := x <= right and map.color_at(floori(x + step * 0.5), floori(l.z)).a > 0.5
				var cx: float = s.to_canvas(Vector2(x, 0)).x
				if seen and is_nan(from): from = cx
				elif not seen and not is_nan(from):
					draw_line(Vector2(from, y), Vector2(cx, y), Color(UITheme.INK, 0.5), 4.0)
					draw_dashed_line(Vector2(from, y), Vector2(cx, y), l.ink, 2.0, 10.0)
					if cx - from > best.y - best.x: best = Vector2(maxf(from, 0.0), minf(cx, size.x))
					from = NAN
				x += step
			var wide := font.get_string_size(l.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			if best.y - best.x < 24.0: continue
			var at := Vector2(clampf((best.x + best.y - wide) * 0.5, 30.0, maxf(30.0, size.x - wide - 8.0)), y - 7.0)
			draw_string_outline(font, at, l.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(UITheme.INK, 0.9))
			draw_string(font, at, l.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, l.ink)

	## down the left edge: how warm the land is at each latitude, ice blue to desert gold, with its degrees and you
	func _ribbon(s, your_z: float) -> void:
		var y := 0.0
		while y < size.y:
			draw_rect(Rect2(0, y, 8, 8), Color(Globe.ink(Globe.lat(s.to_world(Vector2(0, y + 4.0)).y)), 0.85))
			y += 8.0
		draw_line(Vector2(8.5, 0), Vector2(8.5, size.y), Color(UITheme.INK, 0.8), 1.0)
		var every := 1.0
		for d: float in [1.0, 2.0, 5.0, 10.0, 15.0, 30.0]:
			every = d
			if d * Seasons.DEGREE * s.scale_px >= 70.0: break
		var step := every * Seasons.DEGREE
		var small := UITheme.font_body()
		var z := ceilf((s.to_world(Vector2.ZERO).y - Globe.EQUATOR) / step) * step + Globe.EQUATOR
		while true:
			y = s.to_canvas(Vector2(0, z)).y
			if y > size.y - 50.0: break
			if y > 14.0:
				draw_line(Vector2(0, y), Vector2(13, y), UITheme.BONE, 1.0)
				var txt := Globe.degrees(Globe.lat(z))
				draw_string_outline(small, Vector2(17, y + 4.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(UITheme.INK, 0.9))
				draw_string(small, Vector2(17, y + 4.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.BONE_DIM)
			z += step
		var me := clampf(s.to_canvas(Vector2(0, your_z)).y, 6.0, size.y - 6.0)
		draw_colored_polygon(PackedVector2Array([Vector2(1, me), Vector2(12, me - 6), Vector2(12, me + 6)]), UITheme.INK)
		draw_colored_polygon(PackedVector2Array([Vector2(3, me), Vector2(11, me - 4), Vector2(11, me + 4)]), Color.WHITE)

	func _grid(s, step: float) -> void:
		var tl: Vector2 = s.to_world(Vector2.ZERO)
		var br: Vector2 = s.to_world(size)
		var col := Color(UITheme.BONE, 0.07)
		var x := floorf(tl.x / step) * step
		while x <= br.x:
			var cx: float = s.to_canvas(Vector2(x, 0)).x
			draw_line(Vector2(cx, 0), Vector2(cx, size.y), col if fposmod(x, step * 4.0) != 0.0 else Color(col, 0.14), 1.0)
			x += step
		var z := floorf(tl.y / step) * step
		while z <= br.y:
			var cz: float = s.to_canvas(Vector2(0, z)).y
			draw_line(Vector2(0, cz), Vector2(size.x, cz), col if fposmod(z, step * 4.0) != 0.0 else Color(col, 0.14), 1.0)
			z += step

## a marker icon as a small square control (the list); clickable when its mouse_filter is STOP
class IconBox extends Control:
	signal pressed(back: bool)       # back: the right button
	var marker := {}

	func _init() -> void:
		custom_minimum_size = Vector2(30, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and (e.button_index == MOUSE_BUTTON_LEFT or e.button_index == MOUSE_BUTTON_RIGHT):
			W.click()
			pressed.emit(e.button_index == MOUSE_BUTTON_RIGHT)
			accept_event()

	func _draw() -> void:
		NavIcons.marker(self, marker, size * 0.5, 1.05)
