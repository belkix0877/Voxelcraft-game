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

func test_zz_cleanup() -> String:
	map.close()
	map.queue_free()
	nav.free()
	await tree.process_frame
	return ""
