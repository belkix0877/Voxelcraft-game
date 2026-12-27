extends RefCounted
## The rings on the map (a Barrow somebody told you of, a Mossling's scrap): one that's off the picture has an arrow you can
## see and how far it is, and every one has a line in the list that takes the map there.

class Nav extends Navigation:
	var some: Array[Dictionary] = []
	func dim() -> String: return Dims.OVER
	func player_pos() -> Vector3: return Vector3(2, 60, 2)
	func rumour_rings() -> Array[Dictionary]: return some
	func creative() -> bool: return false

var tree: SceneTree
const MapScreen := preload("res://ui/map_screen.gd")
var map: MapScreen
var nav: Nav

func setup(t: SceneTree) -> void:
	tree = t
	nav = Nav.new()
	nav.waypoints = Waypoints.new()
	map = MapScreen.new()
	tree.root.add_child(map)
	map.set_anchors_preset(Control.PRESET_TOP_LEFT)

func _open(size: Vector2, rings: Array[Dictionary]) -> void:
	map.size = size
	nav.some = rings
	map.close()
	map.scale_px = 2.0
	map.open(nav)
	for i in 3: await tree.process_frame

func test_an_arrow_you_can_see() -> String:
	for size: Vector2 in [Vector2(1280, 720), Vector2(712, 420)]:
		for i in 16:
			var way := Vector2.from_angle(i * TAU / 16.0)
			await _open(size, [{"centre": Vector2(2, 2) + way * 900.0, "r": 50.0, "text": "x"}])
			var o := map.rings_outside()
			if o.size() != 1: return "%s, way %d: %d arrows" % [size, i, o.size()]
			if not Rect2(Vector2.ZERO, map.canvas.size).grow(-24).has_point(o[0].at): return "%s, way %d: its arrow is at %s of %s" % [size, i, o[0].at, map.canvas.size]
			if Vector2(o[0].at).y > map.canvas.size.y - 60: return "%s, way %d: it lies on the buttons' names" % [size, i]
			if absf(Vector2(o[0].out).angle_to(way)) > 0.2: return "%s, way %d: it points %.2f off" % [size, i, Vector2(o[0].out).angle_to(way)]
	await _open(Vector2(1280, 720), [{"centre": Vector2(60, 2), "r": 50.0, "text": "x"}])
	return "" if map.rings_outside().is_empty() else "an arrow to a ring that's on the picture"

func test_a_line_in_the_list_that_takes_you_there() -> String:
	await _open(Vector2(712, 420), [{"centre": Vector2(2, 343), "r": 50.0, "text": "A villager's words"}, {"centre": Vector2(30, 20), "r": 50.0, "text": "a scrap", "scrap": true}])
	var rows := map.list.get_children().filter(func(c: Node) -> bool: return c.has_meta("x") or String(c.name).begins_with("Ring") or c is PanelContainer)
	if rows.size() != 2: return "%d lines for 2 rings" % rows.size()
	var words := []
	for r: Node in rows:
		for l in r.find_children("*", "Label", true, false): words.append(l.text)
	if words != ["A Barrow", "341 m south", "Something buried", "You're inside it"]: return "it says %s" % [words]
	(rows[0].find_children("*", "Button", true, false)[0] as Button).pressed.emit()
	await tree.process_frame
	if map.center.distance_to(Vector2(2, 343)) > 0.5 or map.rings_outside().any(func(o: Dictionary) -> bool: return o.ring == nav.some[0]): return "Find goes to %s" % map.center
	if 100.0 * map.scale_px > minf(map.canvas.size.x, map.canvas.size.y): return "the ring doesn't fit on the picture"
	for k in 8:
		var said := MapScreen.way_to({"centre": Vector2(0, -200).rotated(k * TAU / 8.0), "r": 50.0}, Vector2.ZERO)
		if said != "200 m " + Barrows.DIRS[k]: return "way %d is told as %s" % [k, said]
	return ""

## a controller's D-pad goes on past the edges of the list's place, scrolling it, and stops on nothing that's out of sight
func test_the_dpad_scrolls_the_list() -> String:
	var some: Array[Dictionary] = []
	for i in 9: some.append({"centre": Vector2(300 * i, 700), "r": 50.0, "text": "x", "beast": "Number %d, the Long-Named" % i})
	for i in 20: nav.waypoints.add(Vector3i(i, 60, i), Dims.OVER, "Place %d" % i)
	for size: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(712, 420)]:
		await _open(size, some)
		map.set_process(false)         # (or the pointer is held inside the 64 x 64 pixels there are without a window)
		var cur = map.vcursor
		var finds := map.list.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Find")
		var rows := map.list.get_children()
		if finds.size() != 29 or rows.size() != 29: return "%d rows" % rows.size()
		cur.pos = (finds[0] as Control).get_global_rect().get_center()
		var seen := {}
		for way: Vector2 in [Vector2.DOWN, Vector2.UP]:
			for i in 100:
				for f: Control in rows:
					if f.get_global_rect().has_point(cur.pos): seen[f] = true
				if not cur.jump(way): break
				for k in 2: await tree.process_frame
				if way == Vector2.UP and not map.scroll.get_global_rect().has_point(cur.pos): break
				if not map.scroll.get_global_rect().has_point(cur.pos): return "%s: the pointer left the list, to %s" % [size, cur.pos]
				if not map._stops(map.list).any(func(c: Control) -> bool: return c.get_global_rect().grow(1.0).has_point(cur.pos)): return "%s: it stands on nothing at %s" % [size, cur.pos]
			if seen.size() != 29: return "%s, going %s: %d of 29 rows reached" % [size, way, seen.size()]
			if way == Vector2.DOWN and map.scroll.scroll_vertical == 0: return "it never scrolled"
			seen.clear()
		if map.scroll.scroll_vertical != 0: return "%s: back at the top it's scrolled by %d" % [size, map.scroll.scroll_vertical]
		if cur.pos.y > map.scroll.get_global_rect().position.y: return "%s: up from the first row goes nowhere" % size
		map.set_process(true)
	return ""

## the pointer reads the D-pad; the engine's own selection stays where it is, and out of the waypoints' names
func test_the_dpad_moves_no_selection() -> String:
	nav.waypoints.add(Vector3i(5, 60, 5), Dims.OVER, "Here")
	Pad.set_active(true)               # (first: the list is made anew when the device changes)
	await _open(Vector2(1280, 720), [{"centre": Vector2(2, 2), "r": 50.0, "text": "x", "beast": "One"}])
	map._opened_frame = -1
	var find: Button = map.list.find_children("*", "Button", true, false)[0]
	find.grab_focus()
	for i in 3:
		for down in [true, false]:
			var e := InputEventJoypadButton.new()
			e.button_index = JOY_BUTTON_DPAD_DOWN
			e.pressed = down
			Input.parse_input_event(e)
			for k in 2: await tree.process_frame
	var on := map.get_viewport().gui_get_focus_owner()
	Pad.set_active(false)
	return "" if on != null and on == find else "the selection went to %s" % on

func test_the_line_tells_of_what_you_found() -> String:
	await _open(Vector2(1280, 720), [{"centre": Vector2(2, 2), "r": 50.0, "text": "One lives here", "beast": "One"}, {"centre": Vector2(900, 2), "r": 50.0, "text": "Two lives here", "beast": "Two"}])
	map._update_readout(map.canvas.size * 0.5 + Vector2(0, 40))
	if not map.readout.text.contains("One lives here"): return "it says %s" % map.readout.text
	Pad.set_active(true)
	map.set_process(false)
	map.vcursor.pos = map.panel.get_global_rect().get_center()      # (on Find)
	map.find_ring(nav.some[1])
	Pad.set_active(false)
	map.set_process(true)
	await tree.process_frame
	return "" if map.readout.text.contains("Two lives here") and not map.readout.text.contains("One") else "after Find it says %s" % map.readout.text

## the buttons' bar lies over the bottom of the window with a controller: the line goes above it
func test_the_line_keeps_clear_of_the_buttons() -> String:
	await _open(Vector2(1280, 720), [{"centre": Vector2(2, 2), "r": 50.0, "text": "One lives here", "beast": "One"}])
	var by_mouse: float = map.readout.get_global_rect().end.y
	Pad.set_active(true)
	map._update_hint()
	for i in 2: await tree.process_frame
	var by_pad: float = map.readout.get_global_rect().end.y
	Pad.set_active(false)
	map._update_hint()
	for i in 2: await tree.process_frame
	if by_mouse - by_pad < 25.0: return "it ends at %d, with the mouse at %d" % [by_pad, by_mouse]
	return "" if is_equal_approx(map.readout.get_global_rect().end.y, by_mouse) else "it doesn't come down again"

func test_zz_cleanup() -> String:
	map.close()
	map.queue_free()
	nav.free()
	await tree.process_frame
	return ""
