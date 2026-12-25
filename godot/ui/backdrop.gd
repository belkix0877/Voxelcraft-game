extends Control
## What is behind the menus while no world is open: a picture of the menu's valley (assets/look/menu_valley.jpg, drawn by
## the game itself), which drifts slowly, and fades away once the living valley (world/menu_valley.gd) stands behind it.
## Over either, a soft shade on the left, where the title and its rows are.

const PICTURE := "res://assets/look/menu_valley.jpg"
const ZOOM := 1.12              # how much larger than the window the picture is, so it has room to drift
const DRIFT := 75.0             # seconds from one side to the other

var picture_alpha := 1.0:       # 1 the picture .. 0 the living valley
	set(v):
		picture_alpha = v
		queue_redraw()
var column := 1.0:              # how strong the left shade is (the title has it, other screens dim the whole view)
	set(v):
		column = v
		queue_redraw()
var _tex: Texture2D
var _t := 0.0
var _tw: Tween

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(PICTURE): _tex = load(PICTURE)

func _process(dt: float) -> void:
	_t += dt
	if picture_alpha > 0.0: queue_redraw()

## fades to the living valley, or back to its picture
func show_living(on: bool, seconds := 1.4) -> void:
	if _tw: _tw.kill()
	if seconds <= 0.0 or not is_inside_tree():
		picture_alpha = 0.0 if on else 1.0
		return
	_tw = create_tween()
	_tw.tween_property(self, "picture_alpha", 0.0 if on else 1.0, seconds).set_trans(Tween.TRANS_SINE)

func _draw() -> void:
	if picture_alpha > 0.0:
		if _tex != null:
			var k := maxf(size.x / _tex.get_width(), size.y / _tex.get_height()) * ZOOM
			var big := Vector2(_tex.get_size()) * k
			var room := big - size
			var way := 0.5 - 0.5 * cos(_t / DRIFT * PI)
			draw_texture_rect(_tex, Rect2(-room * Vector2(way, 0.5 + 0.12 * sin(_t * 0.07)), big), false, Color(1, 1, 1, picture_alpha))
		else:
			_shade(Rect2(Vector2.ZERO, size), Color(0.20, 0.30, 0.42, picture_alpha), Color(0.78, 0.56, 0.38, picture_alpha), false)
	if column > 0.0:
		_shade(Rect2(0, 0, minf(size.x, maxf(620.0, size.x * 0.52)), size.y), Color(0.045, 0.04, 0.035, 0.74 * column), Color(0.045, 0.04, 0.035, 0.0), true)
	_shade(Rect2(0, size.y - 70.0, size.x, 70.0), Color(0.045, 0.04, 0.035, 0.0), Color(0.045, 0.04, 0.035, 0.45), false)

## one colour running into another, across or down
func _shade(r: Rect2, a: Color, b: Color, across: bool) -> void:
	# (in steps along a curve, so the shade has no edge where it ends)
	var n := 8
	for i in n:
		var k0 := float(i) / n
		var k1 := float(i + 1) / n
		var c0 := a.lerp(b, smoothstep(0.0, 1.0, k0))
		var c1 := a.lerp(b, smoothstep(0.0, 1.0, k1))
		var p0 := r.position + (Vector2(r.size.x * k0, 0) if across else Vector2(0, r.size.y * k0))
		var p1 := r.position + (Vector2(r.size.x * k1, 0) if across else Vector2(0, r.size.y * k1))
		var w := Vector2(0, r.size.y) if across else Vector2(r.size.x, 0)
		draw_polygon(PackedVector2Array([p0, p1, p1 + w, p0 + w]), PackedColorArray([c0, c1, c1, c0]))
