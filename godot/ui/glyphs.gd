extends RefCounted
## Little signs drawn in code for the container screens: the furnace's flame, the way from one thing to the next, and
## the durability line. (Hearts, food, armor and breath: ui/vitals.gd.)
##   o outline   f fill   h highlight

## furnace flame (13 × 13), filled by what's left of the fuel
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

## "this becomes that": three chevrons that light up one after the other as `frac` goes to 1
static func draw_way(ci: CanvasItem, size: Vector2, frac: float) -> void:
	var tall := size.y * 0.5 - 3.0
	for i in 3:
		var x := size.x * (0.12 + 0.27 * i)
		var lit := clampf(frac * 3.0 - i, 0.0, 1.0)
		var pts := PackedVector2Array([Vector2(x, 3), Vector2(x + tall * 0.75, 3 + tall), Vector2(x, 3 + tall * 2.0)])
		ci.draw_polyline(pts, Color(0.95, 0.92, 0.85, 0.2).lerp(Color("e2a63b"), lit), 3.5, true)
