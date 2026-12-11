extends Control
## Menu backdrop for when no world is loaded: a dusk sky, a square sun, far blocky hills and a slowly
## scrolling slice of terrain (grass, dirt, stone with ores, water, trees) drawn from the block atlas.

const ItemIcon := preload("res://ui/item_icon.gd")
const T_GRASS_TOP := 0
const T_GRASS_SIDE := 1
const T_DIRT := 2
const T_STONE := 3
const T_SAND := 5
const T_WATER := 6
const T_LOG := 7
const T_LEAVES := 10
const T_COAL := 13
const T_IRON := 14
const T_GOLD := 15
const T_DIAMOND := 16
const T_GRAVEL := 21

var scroll := 0.0
var speed := 14.0          # pixels per second
var animate := true

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _process(delta: float) -> void:
	if animate and is_visible_in_tree():
		scroll += delta * speed
		queue_redraw()

static func _rnd(i: int, salt: int) -> float:
	return float(hash(i * 7919 + salt * 104729 + 13) & 0xffff) / 65535.0

## smooth 1-D value noise
static func _noise(x: float, period: float, salt: int) -> float:
	var f := x / period
	var i := floori(f)
	var t := f - i
	t = t * t * (3.0 - 2.0 * t)
	return lerpf(_rnd(i, salt), _rnd(i + 1, salt), t)

static func height_at(col: int) -> int:
	var n := _noise(col, 9.0, 1) * 0.7 + _noise(col, 3.0, 2) * 0.3
	return 1 + int(round(n * 6.0))   # blocks of ground above the bottom row band

func _gradient(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0 or h <= 0:
		return
	var atlas := ItemIcon.get_atlas()
	var tile := clampf(roundf(h / 15.0), 32.0, 64.0)
	# sky
	var horizon := h * 0.62
	_gradient(Rect2(0, 0, w, horizon * 0.55), Color("1d2537"), Color("3d4563"))
	_gradient(Rect2(0, horizon * 0.55 - 1, w, horizon * 0.45 + 1), Color("3d4563"), Color("c98a55"))
	_gradient(Rect2(0, horizon, w, h - horizon), Color("c98a55"), Color("6b4a35"))
	# sun
	var sun := Vector2(w * 0.74, horizon - tile * 2.2)
	var ss := tile * 1.4
	draw_rect(Rect2(sun - Vector2(ss, ss) * 0.9, Vector2(ss, ss) * 1.8), Color(1.0, 0.8, 0.45, 0.12))
	draw_rect(Rect2(sun - Vector2(ss, ss) * 0.68, Vector2(ss, ss) * 1.36), Color(1.0, 0.8, 0.45, 0.16))
	draw_rect(Rect2(sun - Vector2(ss, ss) * 0.5, Vector2(ss, ss)), Color("f6cf80"))
	# clouds
	var cw := tile * 0.5
	for c in 7:
		var cx := fposmod(_rnd(c, 7) * w * 1.6 - scroll * 0.35, w * 1.6) - w * 0.3
		var cy := h * 0.08 + _rnd(c, 8) * h * 0.3
		var len := 4 + int(_rnd(c, 9) * 6)
		var col := Color(1, 0.94, 0.88, 0.16 + _rnd(c, 10) * 0.12)
		draw_rect(Rect2(cx, cy, len * cw, cw), col)
		draw_rect(Rect2(cx + cw * 1.0, cy - cw, (len - 2) * cw, cw), col)
	# far hills (flat silhouette, slower)
	var fw := tile * 0.75
	var far_scroll := scroll * 0.4
	var f0 := floori(far_scroll / fw)
	for c in range(f0, f0 + int(w / fw) + 2):
		var fh := (_noise(c, 7.0, 21) * 0.75 + _noise(c, 2.5, 22) * 0.25) * tile * 4.0 + tile * 1.2
		var x := c * fw - far_scroll
		draw_rect(Rect2(x, horizon - fh, fw + 1, h - horizon + fh), Color("4a4560"))
	var mid_scroll := scroll * 0.65
	var m0 := floori(mid_scroll / fw)
	for c in range(m0, m0 + int(w / fw) + 2):
		var mh := _noise(c, 5.0, 31) * tile * 2.4 + tile * 0.4
		var x := c * fw - mid_scroll
		draw_rect(Rect2(x, horizon + tile * 0.6 - mh, fw + 1, h), Color("3a3344"))
	# near terrain from atlas tiles
	var rows := int(ceil(h / tile)) + 1
	var sea := 3
	var c0 := floori(scroll / tile)
	var shade := Color(0.72, 0.66, 0.66)
	for c in range(c0 - 2, c0 + int(w / tile) + 3):
		var x := c * tile - scroll
		var gh := height_at(c)
		for r in range(0, gh + 1):
			# r = 0 is the bottom row band; the surface block is at r = gh
			var y := h - (r + 1) * tile
			var depth := gh - r
			var t := T_STONE
			if depth == 0:
				t = T_SAND if gh <= sea + 1 else T_GRASS_SIDE
			elif depth <= 2:
				t = T_SAND if gh <= sea + 1 else T_DIRT
			else:
				var o := _rnd(c * 131 + r, 40)
				if o < 0.05:
					t = T_COAL
				elif o < 0.08:
					t = T_IRON
				elif o < 0.09:
					t = T_GOLD
				elif o < 0.095:
					t = T_DIAMOND
				elif o < 0.14:
					t = T_GRAVEL
			var lit := shade.darkened(clampf(depth * 0.09, 0.0, 0.55))
			draw_texture_rect_region(atlas, Rect2(x, y, tile, tile), ItemIcon.tile_region(t), lit)
		for r in range(gh + 1, sea + 2):
			var y := h - (r + 1) * tile
			draw_texture_rect_region(atlas, Rect2(x, y, tile, tile), ItemIcon.tile_region(T_WATER), Color(shade, 0.85))
		# trees on flat-ish grass
		if gh > sea + 1 and _rnd(c, 50) < 0.16 and height_at(c - 1) == gh:
			var base := h - (gh + 2) * tile
			var trunk := 3 + int(_rnd(c, 51) * 2)
			for i in trunk:
				draw_texture_rect_region(atlas, Rect2(x, base - i * tile, tile, tile), ItemIcon.tile_region(T_LOG), shade)
			var top := base - (trunk - 1) * tile
			for ly in range(-2, 1):
				var span := 1 if ly == -2 else 2
				for lx in range(-span, span + 1):
					if ly == 0 and lx == 0:
						continue
					draw_texture_rect_region(atlas, Rect2(x + lx * tile, top + ly * tile, tile, tile), ItemIcon.tile_region(T_LEAVES), shade.darkened(0.08))
	# soft darkening so panels and text pop
	_gradient(Rect2(0, 0, w, h * 0.5), Color(0.05, 0.04, 0.03, 0.35), Color(0.05, 0.04, 0.03, 0.0))
	_gradient(Rect2(0, h * 0.55, w, h * 0.45), Color(0.05, 0.04, 0.03, 0.0), Color(0.05, 0.04, 0.03, 0.55))
