extends RefCounted
## Little pixel-art glyphs drawn in code for the HUD and container screens: hearts, hunger, armor and
## air bubbles (full / half / empty), plus the furnace's flame and progress arrow. Each is a small
## character map painted into an Image once and cached as an ImageTexture (draw with nearest filtering).
##   o outline   f fill   h highlight   d fill shade   b bone   w shine

# 9 × 9 maps; "." is transparent
const HEART := [
	".oo...oo.",
	"ohfo.offo",
	"ohffoffdo",
	"offffffdo",
	".offffdo.",
	"..offfdo.",
	"...ofdo..",
	"....oo...",
	".........",
]
const FOOD := [
	".....ooo.",
	"....offfo",
	"...ofhffo",
	"...offffo",
	"..obffffo",
	".obboddo.",
	"obbo.oo..",
	"obo......",
	".o.......",
]
const ARMOR := [
	"ooo...ooo",
	"ohfoooffo",
	"ohfffffdo",
	"oofffffoo",
	".offfffo.",
	".offffdo.",
	".offffdo.",
	".ooooooo.",
	".........",
]
const BUBBLE := [
	"..ooooo..",
	".offfffo.",
	"ofwwfffdo",
	"ofwffffdo",
	"offffffdo",
	"offffffdo",
	".offfddo.",
	"..ooooo..",
	".........",
]
## furnace flame (13 × 13) and arrow (22 × 15), filled by progress
const FLAME := [
	"......o......",
	".....ofo.....",
	".....ofo.....",
	"....offfo....",
	"...offffo....",
	"...offfffo.o.",
	"..offhffffofo",
	".ofo.ofhffffo",
	".offofhhhfffo",
	"offffhhhhhffo",
	"offffhhhhhffo",
	".offfhhhhffo.",
	"..ooooooooo..",
]
const ARROW := [
	"..............o.......",
	"..............oo......",
	"..............ofo.....",
	"..............offo....",
	"..............offfo...",
	"oooooooooooooooffffo..",
	"offfffffffffffffffffo.",
	"offffffffffffffffffffo",
	"offfffffffffffffffffo.",
	"oooooooooooooooffffo..",
	"..............offfo...",
	"..............offo....",
	"..............ofo.....",
	"..............oo......",
	"..............o.......",
]

const INK := Color("1c0f0b")
const BONE := Color("f3ecd9")
const HEART_FULL := {"o": INK, "f": Color("d8432f"), "d": Color("a12a1c"), "h": Color("ffb0a0")}
const HEART_EMPTY := {"o": INK, "f": Color("3b1712"), "d": Color("2e110d"), "h": Color("4a1d16")}
const FOOD_FULL := {"o": INK, "f": Color("b8692a"), "d": Color("8a4a1a"), "h": Color("e6a060"), "b": Color("efe6d2")}
const FOOD_EMPTY := {"o": INK, "f": Color("3a2414"), "d": Color("2d1b0f"), "h": Color("4a2e1a"), "b": Color("6b6458")}
const ARMOR_FULL := {"o": INK, "f": Color("c9ced6"), "d": Color("8d939c"), "h": Color("f4f6f8")}
const ARMOR_EMPTY := {"o": INK, "f": Color("3a3d44"), "d": Color("2e3036"), "h": Color("464a52")}
const BUBBLE_FULL := {"o": Color("1d3d7a"), "f": Color("7fb2ff"), "d": Color("4f84d6"), "w": Color.WHITE}

static var _cache := {}

## a glyph texture: kind "heart"/"food"/"armor"/"bubble", state "full"/"half"/"empty" (+ "_flash")
static func tex(kind: String, state: String) -> ImageTexture:
	var key := kind + ":" + state
	if _cache.has(key):
		return _cache[key]
	var rows: Array = HEART
	var full: Dictionary = HEART_FULL
	var empty: Dictionary = HEART_EMPTY
	match kind:
		"food":
			rows = FOOD; full = FOOD_FULL; empty = FOOD_EMPTY
		"armor":
			rows = ARMOR; full = ARMOR_FULL; empty = ARMOR_EMPTY
		"bubble":
			rows = BUBBLE; full = BUBBLE_FULL; empty = BUBBLE_FULL
	# "<state>_flash": the same glyph with a bone outline (hearts blink like this when hurt)
	var base := state.trim_suffix("_flash")
	var f := full.duplicate()
	var e := empty.duplicate()
	if base != state:
		f["o"] = BONE
		e["o"] = BONE
	var img: Image
	match base:
		"empty": img = paint(rows, e)
		# food drains from the left (it is drawn right to left), the others from the right
		"half": img = paint_split(rows, f, e, kind == "food")
		_: img = paint(rows, f)
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t

## paints a character map into a new image
static func paint(rows: Array, colors: Dictionary) -> Image:
	var h := rows.size()
	var wd := 0
	for r in rows:
		wd = max(wd, String(r).length())
	var img := Image.create(wd, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var row := String(rows[y])
		for x in row.length():
			var ch := row[x]
			if ch == "." or not colors.has(ch):
				continue
			img.set_pixel(x, y, colors[ch])
	return img

## half glyph: one side in `a` colours, the other in `b`
static func paint_split(rows: Array, a: Dictionary, b: Dictionary, right_full: bool) -> Image:
	var img := paint(rows, a)
	var other := paint(rows, b)
	var mid := img.get_width() / 2
	for y in img.get_height():
		for x in img.get_width():
			var use_b := x > mid if not right_full else x < mid
			if use_b:
				img.set_pixel(x, y, other.get_pixel(x, y))
	return img

## draws a map scaled by px with the part where `filled(x, y)` true in `on` colours and the rest in `off`
## (used for the furnace flame and arrow, which fill as they progress)
static func draw_progress(ci: CanvasItem, rows: Array, at: Vector2, px: float, on: Dictionary, off: Dictionary, frac: float, vertical: bool) -> void:
	var h := rows.size()
	var wd := 0
	for r in rows:
		wd = max(wd, String(r).length())
	for y in h:
		var row := String(rows[y])
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				continue
			var lit := false
			if vertical:
				lit = (h - y) <= frac * h + 0.001 and frac > 0.0
			else:
				lit = x < frac * wd
			var colors: Dictionary = on if lit else off
			if not colors.has(ch):
				continue
			ci.draw_rect(Rect2(at + Vector2(x, y) * px, Vector2(px, px)), colors[ch])

## the green → red durability bar along the bottom of an icon rect
static func draw_durability(ci: CanvasItem, r: Rect2, frac: float) -> void:
	if frac < 0.0:
		return
	var bar := Rect2(r.position.x + r.size.x * 0.14, r.end.y - r.size.y * 0.15, r.size.x * 0.72, 4)
	ci.draw_rect(bar.grow(1), Color(0.05, 0.04, 0.03, 0.9))
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x, 2)), Color(0.18, 0.16, 0.13))
	var c := Color.from_hsv(frac * 0.333, 0.85, 0.9)
	ci.draw_rect(Rect2(bar.position, Vector2(maxf(1.0, round(bar.size.x * frac)), 2)), c)

## the close button's × (pixel art, 2× scaled)
static func cross_tex(color: Color) -> ImageTexture:
	var key := "cross:" + color.to_html()
	if _cache.has(key):
		return _cache[key]
	var rows := ["xx...xx", "xxx.xxx", ".xxxxx.", "..xxx..", ".xxxxx.", "xxx.xxx", "xx...xx"]
	var img := paint(rows, {"x": color})
	img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t
