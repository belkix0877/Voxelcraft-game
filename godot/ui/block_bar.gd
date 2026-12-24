extends Control
## Progress as a row of blocks: each one drops into place as the land it stands for is ready.

const COUNT := 20
const SIDE := 20.0
const GAP := 4.0
const OCHRE := Color("e2a63b")

var value := 0.0:           # 0..100
	set(v):
		value = clampf(v, 0.0, 100.0)
		set_process(true)
var _shown := 0.0           # how many blocks are down; the one on its way is the fraction

func _init() -> void:
	custom_minimum_size = Vector2(COUNT * (SIDE + GAP) - GAP, SIDE + 14.0)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func restart() -> void:
	value = 0.0
	_shown = 0.0
	queue_redraw()

func _process(dt: float) -> void:
	var to := value / 100.0 * COUNT
	_shown = minf(to, _shown + dt * maxf(9.0, (to - _shown) * 6.0))
	queue_redraw()
	if _shown >= to: set_process(false)

func _draw() -> void:
	var y := size.y - SIDE
	for i in COUNT:
		var at := Vector2(i * (SIDE + GAP), y)
		draw_rect(Rect2(at, Vector2(SIDE, SIDE)), Color(0.05, 0.045, 0.04, 0.55))
		var k := clampf(_shown - i, 0.0, 1.0)
		if k <= 0.0: continue
		at.y -= 14.0 * (1.0 - k) * (1.0 - k)
		var c := OCHRE.darkened(0.10 * float((i * 7) % 3) / 2.0)
		draw_rect(Rect2(at, Vector2(SIDE, SIDE)), Color(c, k))
		draw_rect(Rect2(at, Vector2(SIDE, 3)), Color(1.0, 0.9, 0.66, 0.6 * k))
		draw_rect(Rect2(at + Vector2(0, SIDE - 3), Vector2(SIDE, 3)), Color(0.42, 0.28, 0.08, 0.8 * k))
