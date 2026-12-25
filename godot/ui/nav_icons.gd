extends RefCounted
## Marker icons for the compass strip, the minimap and the map screen (stage 4b), drawn in code so they stay
## crisp at any size: a waypoint is a faceted gem in its colour (or one of the other Waypoints.SHAPES), the death point a bone skull on a red disc,
## the spawn point a little house (a bed when you slept in one), you an arrowhead. Every icon has an ink
## outline so it reads on snow, sand, water and lava alike. `s` scales (1 ≈ 16 px tall).

const UITheme := preload("res://ui/theme.gd")
const INK := Color("1c1a16")
const BONE := Color("f3ecd9")

static func marker(ci: CanvasItem, m: Dictionary, at: Vector2, s := 1.0, alpha := 1.0) -> void:
	match String(m.get("kind", "waypoint")):
		"death": death(ci, at, s, alpha)
		"spawn": spawn(ci, at, bool(m.get("bed", String(m.get("name", "")) == "Bed")), s, alpha)
		"swatch":
			ci.draw_circle(at, 7.0 * s, Color(INK, alpha))
			ci.draw_circle(at, 5.4 * s, Color(m.get("color", Color.WHITE), alpha))
		"ring":                    # a dashed circle, like the ones on the map
			for i in 6: ci.draw_arc(at, 10.0 * s, i * TAU / 6.0, (i + 0.62) * TAU / 6.0, 6, Color(m.get("color", Color.WHITE), alpha), 2.4 * s, true)
			ci.draw_circle(at, 2.4 * s, Color(m.get("color", Color.WHITE), alpha))
		_: pin(ci, String(m.get("shape", "gem")), at, m.get("color", Color.WHITE), s, alpha)

static func _pts(at: Vector2, s: float, raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in raw:
		out.append(at + (p as Vector2) * s)
	return out

static func _outline(ci: CanvasItem, pts: PackedVector2Array, a: float, w := 1.6) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, Color(INK, a), w, true)

## a waypoint in its shape. Each is one ink-outlined silhouette in the pin's colour with a light or dark detail or two
static func pin(ci: CanvasItem, shape: String, at: Vector2, c: Color, s := 1.0, alpha := 1.0) -> void:
	var hi := Color(c.lightened(0.38), alpha)
	var lo := Color(c.darkened(0.45), alpha)
	match shape:
		"house":
			_solid(ci, at, s, alpha, c, [Vector2(0, -8), Vector2(8, -0.5), Vector2(5.5, -0.5), Vector2(5.5, 7), Vector2(-5.5, 7), Vector2(-5.5, -0.5), Vector2(-8, -0.5)])
			ci.draw_colored_polygon(_pts(at, s, [Vector2(0, -6.6), Vector2(5.6, -1.2), Vector2(-5.6, -1.2)]), hi)
			ci.draw_rect(Rect2(at + Vector2(-1.7, 1.8) * s, Vector2(3.4, 5.0) * s), lo)
		"pick":
			# a thin curved head with pointed tips on a long handle, tilted as if leaning on a wall
			_solid(ci, at, s, alpha, Color("d9a566"), _tilt([Vector2(-1.4, -4.5), Vector2(1.4, -4.5), Vector2(1.4, 10), Vector2(-1.4, 10)], 0.7))
			_solid(ci, at, s, alpha, c, _tilt([Vector2(-9.5, -0.4), Vector2(-5, -5), Vector2(0, -6.8), Vector2(5, -5), Vector2(9.5, -0.4),
				Vector2(4.6, -2.4), Vector2(0, -3.4), Vector2(-4.6, -2.4)], 0.7))
		"chest":
			_solid(ci, at, s, alpha, c, [Vector2(-7, -5.5), Vector2(7, -5.5), Vector2(7, 6), Vector2(-7, 6)])
			ci.draw_rect(Rect2(at + Vector2(-6.2, -4.7) * s, Vector2(12.4, 3.2) * s), hi)
			ci.draw_rect(Rect2(at + Vector2(-7, -1.2) * s, Vector2(14, 1.4) * s), Color(INK, alpha))
			ci.draw_rect(Rect2(at + Vector2(-1.6, -2.4) * s, Vector2(3.2, 4.2) * s), Color(INK, alpha))
			ci.draw_rect(Rect2(at + Vector2(-0.7, -1.4) * s, Vector2(1.4, 2.2) * s), Color(BONE, alpha))
		"danger":
			_solid(ci, at, s, alpha, c, [Vector2(0, -8), Vector2(8, 6.5), Vector2(-8, 6.5)])
			ci.draw_rect(Rect2(at + Vector2(-1.1, -3.0) * s, Vector2(2.2, 5.0) * s), Color(INK, alpha))
			ci.draw_rect(Rect2(at + Vector2(-1.1, 3.1) * s, Vector2(2.2, 2.0) * s), Color(INK, alpha))
		"star":
			var raw := []
			for i in 10:
				raw.append(Vector2.UP.rotated(i * PI / 5.0) * (8.5 if i % 2 == 0 else 3.9))
			_solid(ci, at, s, alpha, c, raw)
			ci.draw_circle(at, 2.0 * s, hi)
		"portal":
			_solid(ci, at, s, alpha, Color("4a4450"), [Vector2(-6, -8), Vector2(6, -8), Vector2(6, 8), Vector2(-6, 8)])
			ci.draw_rect(Rect2(at + Vector2(-3.4, -5.4) * s, Vector2(6.8, 10.8) * s), Color(c, alpha))
			ci.draw_colored_polygon(_pts(at, s, [Vector2(-3.4, -5.4), Vector2(1.0, -5.4), Vector2(-3.4, 1.6)]), hi)
		"leaf":
			var stem := _tilt([Vector2(0, 4), Vector2(0, 10), Vector2(0, -5.5), Vector2(0, 4.2)], 0.65)
			ci.draw_line(at + stem[0] * s, at + stem[1] * s, Color(INK, alpha), 2.0 * s, true)
			_solid(ci, at, s, alpha, c, _tilt([Vector2(0, -9), Vector2(3.8, -4.8), Vector2(4.8, 0), Vector2(3.2, 3.8), Vector2(0, 5.8),
				Vector2(-3.2, 3.8), Vector2(-4.8, 0), Vector2(-3.8, -4.8)], 0.65))
			ci.draw_line(at + stem[2] * s, at + stem[3] * s, lo, 1.3 * s, true)
		_:
			waypoint(ci, at, c, s, alpha)

static func _tilt(raw: Array, angle: float) -> Array:
	return raw.map(func(p: Vector2) -> Vector2: return p.rotated(angle))

static func _solid(ci: CanvasItem, at: Vector2, s: float, alpha: float, c: Color, raw: Array) -> void:
	var pts := _pts(at, s, raw)
	# the outline goes behind the fill, so it doesn't eat into thin shapes
	_outline(ci, pts, alpha, 3.0 * clampf(s, 0.8, 1.6))
	ci.draw_colored_polygon(pts, Color(c, alpha))

## a gem: the colour, a light upper-left facet and a dark lower-right one
static func waypoint(ci: CanvasItem, at: Vector2, c: Color, s := 1.0, alpha := 1.0) -> void:
	var shape := _pts(at, s, [Vector2(0, -7.5), Vector2(5.5, 0), Vector2(0, 7.5), Vector2(-5.5, 0)])
	ci.draw_colored_polygon(_pts(at, s, [Vector2(0, -8.5), Vector2(6.8, 0), Vector2(0, 8.5), Vector2(-6.8, 0)]), Color(0, 0, 0, 0.35 * alpha))
	ci.draw_colored_polygon(shape, Color(c, alpha))
	ci.draw_colored_polygon(_pts(at, s, [Vector2(0, -7.5), Vector2(0, 0), Vector2(-5.5, 0)]), Color(c.lightened(0.38), alpha))
	ci.draw_colored_polygon(_pts(at, s, [Vector2(0, 7.5), Vector2(0, 0), Vector2(5.5, 0)]), Color(c.darkened(0.3), alpha))
	_outline(ci, shape, alpha, 1.5 * clampf(s, 0.8, 1.6))

## a bone skull on a red disc
static func death(ci: CanvasItem, at: Vector2, s := 1.0, alpha := 1.0) -> void:
	var red := Color("e0483a")
	ci.draw_circle(at, 9.0 * s, Color(INK, alpha))
	ci.draw_circle(at, 7.6 * s, Color(red, alpha))
	ci.draw_circle(at + Vector2(0, -1.2) * s, 4.6 * s, Color(BONE, alpha))
	ci.draw_rect(Rect2(at + Vector2(-2.9, 1.4) * s, Vector2(5.8, 3.4) * s), Color(BONE, alpha))
	ci.draw_circle(at + Vector2(-1.8, -1.0) * s, 1.35 * s, Color(INK, alpha))
	ci.draw_circle(at + Vector2(1.8, -1.0) * s, 1.35 * s, Color(INK, alpha))
	ci.draw_rect(Rect2(at + Vector2(-0.45, 1.2) * s, Vector2(0.9, 1.2) * s), Color(INK, alpha))
	for i in 3:
		ci.draw_rect(Rect2(at + Vector2(-2.2 + i * 1.75, 3.4) * s, Vector2(0.6, 1.4) * s), Color(INK, 0.8 * alpha))

## a small house (spawn) or a bed (when you slept in one)
static func spawn(ci: CanvasItem, at: Vector2, bed := false, s := 1.0, alpha := 1.0) -> void:
	if bed:
		var frame := _pts(at, s, [Vector2(-7, -3), Vector2(7, -3), Vector2(7, 5), Vector2(-7, 5)])
		ci.draw_colored_polygon(frame, Color(Color("c8574a"), alpha))
		ci.draw_rect(Rect2(at + Vector2(-7, -3) * s, Vector2(5, 4) * s), Color(BONE, alpha))
		ci.draw_rect(Rect2(at + Vector2(-7, 1) * s, Vector2(14, 1.6) * s), Color(Color("8a3a30"), alpha))
		_outline(ci, frame, alpha)
		return
	var house := _pts(at, s, [Vector2(0, -7.5), Vector2(7, -1), Vector2(5, -1), Vector2(5, 6), Vector2(-5, 6), Vector2(-5, -1), Vector2(-7, -1)])
	ci.draw_colored_polygon(house, Color(BONE, alpha))
	ci.draw_rect(Rect2(at + Vector2(-1.6, 1.5) * s, Vector2(3.2, 4.5) * s), Color(UITheme.OCHRE, alpha))
	_outline(ci, house, alpha)

## you: an arrowhead pointing along `dir` (screen space)
static func player_arrow(ci: CanvasItem, at: Vector2, dir: Vector2, s := 1.0) -> void:
	var up := dir.normalized() if dir.length_squared() > 1e-6 else Vector2.UP
	var right := Vector2(-up.y, up.x)
	var raw := [Vector2(0, -8), Vector2(6, 7), Vector2(0, 3.5), Vector2(-6, 7)]
	var pts := PackedVector2Array()
	var shadow := PackedVector2Array()
	for p in raw:
		var v: Vector2 = right * p.x + (-up) * p.y
		pts.append(at + v * s)
		shadow.append(at + v * s * 1.22 + Vector2(0.8, 1.2))
	ci.draw_colored_polygon(shadow, Color(0, 0, 0, 0.4))
	ci.draw_colored_polygon(pts, Color.WHITE)
	_outline(ci, pts, 1.0, 1.8)

## a small triangle pointing along `dir` (a marker off the edge)
static func edge_arrow(ci: CanvasItem, at: Vector2, dir: Vector2, c: Color, s := 1.0, alpha := 1.0) -> void:
	var up := dir.normalized() if dir.length_squared() > 1e-6 else Vector2.RIGHT
	var right := Vector2(-up.y, up.x)
	var pts := PackedVector2Array([at + up * 4.5 * s, at + right * 3.6 * s - up * 2.0 * s, at - right * 3.6 * s - up * 2.0 * s])
	ci.draw_colored_polygon(pts, Color(c, alpha))
	_outline(ci, pts, alpha, 1.2)
