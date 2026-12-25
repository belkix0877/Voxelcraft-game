extends Control
## The block-built "HIGHLOAM" logo (the game's name since Dec 25; it was VOXELCRAFT): every pixel of a 5×7 glyph is a little block — grass where the
## sky can see it, dirt beneath, stone (with the odd iron ore) at the bottom — over a hard drop shadow.

const ItemIcon := preload("res://ui/item_icon.gd")
const WORD := "HIGHLOAM"
const GLYPHS := {
	"H": ["X...X", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
	"I": ["XXXXX", "..X..", "..X..", "..X..", "..X..", "..X..", "XXXXX"],
	"G": [".XXXX", "X....", "X....", "X..XX", "X...X", "X...X", ".XXX."],
	"M": ["X...X", "XX.XX", "X.X.X", "X.X.X", "X...X", "X...X", "X...X"],
	"V": ["X...X", "X...X", "X...X", "X...X", ".X.X.", ".X.X.", "..X.."],
	"O": [".XXX.", "X...X", "X...X", "X...X", "X...X", "X...X", ".XXX."],
	"X": ["X...X", "X...X", ".X.X.", "..X..", ".X.X.", "X...X", "X...X"],
	"E": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "XXXXX"],
	"L": ["X....", "X....", "X....", "X....", "X....", "X....", "XXXXX"],
	"C": [".XXXX", "X....", "X....", "X....", "X....", "X....", ".XXXX"],
	"R": ["XXXX.", "X...X", "X...X", "XXXX.", "X.X..", "X..X.", "X...X"],
	"A": [".XXX.", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
	"F": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "X...."],
	"T": ["XXXXX", "..X..", "..X..", "..X..", "..X..", "..X..", "..X.."],
}
const T_GRASS_SIDE := 1
const T_DIRT := 2
const T_STONE := 3
const T_IRON := 14
const T_COAL := 13
const LIGHT := Color(1.55, 1.45, 1.25)     # the blocks' own colours are too dark to read over a dusky hill

var px := 14:
	set(v):
		v = clampi(v, 4, 20)
		if v != px:
			px = v
			_resize()

var built := 1.0:                  # 0..1: its blocks drop into place, left to right
	set(v):
		built = v
		queue_redraw()
var _tw: Tween

func build_in(seconds := 1.0) -> void:
	if _tw: _tw.kill()
	built = 0.0
	_tw = create_tween()
	_tw.tween_property(self, "built", 1.0, seconds)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_resize()

func _resize() -> void:
	custom_minimum_size = Vector2((WORD.length() * 6 - 1) * px + 8, 7 * px + 10)
	queue_redraw()

static func _lit(g: Array, x: int, y: int) -> bool:
	return y >= 0 and y < 7 and x >= 0 and x < 5 and String(g[y])[x] == "X"

static func _hash(a: int, b: int, c: int) -> float:
	return float(hash(a * 73856093 ^ b * 19349663 ^ c * 83492791) & 0xffff) / 65535.0

func _draw() -> void:
	var atlas := ItemIcon.get_atlas()
	var total := Vector2((WORD.length() * 6 - 1) * px, 7 * px)
	var o := ((size - Vector2(8, 10)) - total) * 0.5
	o = o.floor()
	var sh := Vector2(maxi(3, px / 3), maxi(4, px * 2 / 5))
	for pass_i in 2:
		for li in WORD.length():
			var g: Array = GLYPHS[WORD[li]]
			for y in 7:
				for x in 5:
					if not _lit(g, x, y):
						continue
					var r := Rect2(o + Vector2((li * 6 + x) * px, y * px), Vector2(px, px))
					if built < 1.0:
						# each falls for a fifth of the time; the lowest of a letter come first
						var start := (float(li * 6 + x) / float(WORD.length() * 6) * 0.62 + float(6 - y) / 6.0 * 0.18)
						var k := clampf((built - start) / 0.2, 0.0, 1.0)
						if k <= 0.0: continue
						r.position.y -= (1.0 - k * k) * px * 5.0
					if pass_i == 0:
						draw_rect(Rect2(r.position + sh, r.size), Color(0.08, 0.06, 0.04, 0.8))
						continue
					var exposed := not _lit(g, x, y - 1)
					var tile := T_DIRT
					if exposed:
						tile = T_GRASS_SIDE
					elif y >= 4:
						var hv := _hash(li, x, y)
						tile = T_IRON if hv < 0.14 else (T_COAL if hv < 0.24 else T_STONE)
					if atlas:
						draw_texture_rect_region(atlas, r, ItemIcon.tile_region(tile), LIGHT)
					else:
						draw_rect(r, Color("6f9a3e") if exposed else Color("8a867c"))
					# block edges: dark bottom/right, light top/left
					var e: float = maxf(1.0, floorf(px / 7.0))
					draw_rect(Rect2(r.position.x, r.end.y - e, r.size.x, e), Color(0, 0, 0, 0.28))
					draw_rect(Rect2(r.end.x - e, r.position.y, e, r.size.y), Color(0, 0, 0, 0.22))
					if exposed:
						draw_rect(Rect2(r.position.x, r.position.y, r.size.x, e), Color(1, 1, 0.85, 0.35))
