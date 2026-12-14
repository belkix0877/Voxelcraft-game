extends RefCounted
## Marker icons for the compass strip, the minimap and the map screen (stage 4b), drawn in code so they stay
## crisp at any size: a waypoint is a faceted gem in its colour, the death point a bone skull on a red disc,
## the spawn point a little house (a bed when you slept in one), you an arrowhead. Every icon has an ink
## outline so it reads on snow, sand, water and lava alike. `s` scales (1 ≈ 16 px tall).

const UITheme := preload("res://ui/theme.gd")
const INK := Color("1c1a16")
const BONE := Color("f3ecd9")

static func marker(ci: CanvasItem, m: Dictionary, at: Vector2, s := 1.0, alpha := 1.0) -> void:
	match String(m.get("kind", "waypoint")):
		"death": death(ci, at, s, alpha)
		"spawn": spawn(ci, at, bool(m.get("bed", String(m.get("name", "")) == "Bed")), s, alpha)
		_: waypoint(ci, at, m.get("color", Color.WHITE), s, alpha)

static func _pts(at: Vector2, s: float, raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in raw:
		out.append(at + (p as Vector2) * s)
	return out

static func _outline(ci: CanvasItem, pts: PackedVector2Array, a: float, w := 1.6) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, Color(INK, a), w, true)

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
