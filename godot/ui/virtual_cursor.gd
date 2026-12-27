extends Control
## The controller's pointer on the container screens. The left stick moves it (slower over a slot, and it
## settles onto the nearest slot when you let go), the D-pad jumps slot to slot, the right stick scrolls
## the list under it. It drives the screen through ordinary mouse events (marked with
## Pad.VIRTUAL_DEVICE, so they don't count as using the mouse): hover, tooltips, clicks, shift-clicks and
## drag-spreading all reuse the mouse code as it is.
##
## The screen it serves (duck-typed) answers:
##   cursor_targets() -> Array[Rect2]        slots and buttons, in viewport pixels
##   cursor_scroll(at: Vector2, px: float)   scroll the list under `at`
##   cursor_scale() -> float                 screen pixels per GUI pixel
## and, if it has a list longer than its place, may answer too:
##   cursor_rows(at: Vector2, dir: Vector2) -> Array[Rect2]   what the D-pad finds in the list `at` lies on, hidden rows too
##   cursor_reveal(at: Vector2) -> Vector2   scroll what is at `at` into sight; how far it moved

const SPEED := 1100.0               # GUI pixels per second at full tilt
const FRICTION := 0.5               # speed over a slot
const MAGNET := 0.75                # settle onto a slot this close (× slot size), once the stick is let go
const SCROLL_SPEED := 1100.0
const DPAD_DELAY := 0.32
const DPAD_REPEAT := 0.1
const DOUBLE_MS := 400
## pointer, 9 × 13: o outline, b fill, s shade
const ARROW := [
	"o........",
	"oo.......",
	"obo......",
	"obbo.....",
	"obbbo....",
	"obbbbo...",
	"obbbbbo..",
	"obbbbbbo.",
	"obbbbsooo",
	"obosbo...",
	"oo.obso..",
	"o...obo..",
	".....oo..",
]
const DIRS := [["_dpad_u", Vector2.UP], ["_dpad_d", Vector2.DOWN], ["_dpad_l", Vector2.LEFT], ["_dpad_r", Vector2.RIGHT]]

var screen: Object
var pos := Vector2(640, 360)        # viewport pixels
var _sent := Vector2(-1, -1)
var doubles := false                # two quick presses in one place are a double click (the map; slots don't want them)
var _pressed := {}                  # mouse button -> [when, where] it was last pressed
var _down := {}                     # mouse button -> true while held through the pad
var _dpad := {}                     # action -> seconds to the next repeat
var _scroll_rest := 0.0
var _over := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 40
	visible = false
	size = Vector2(18, 26)

## start from where the mouse was
func place(at: Vector2) -> void:
	pos = at
	_sent = Vector2(-1, -1)
	send_motion()

func update(dt: float) -> void:
	var k: float = screen.cursor_scale()
	var targets: Array = screen.cursor_targets()
	_over = _target_at(targets, pos) != null
	var v := Pad.shape(Pad.left_stick(), Pad.deadzone(), 1.6)
	if v != Vector2.ZERO:
		pos += v * SPEED * k * (FRICTION if _over else 1.0) * dt
	else:
		var t = _nearest(targets, pos, 52.0 * k * MAGNET)
		if t != null:
			var c: Vector2 = (t as Rect2).get_center()
			pos = pos.lerp(c, 1.0 - exp(-18.0 * dt))
			if pos.distance_to(c) < 0.35:
				pos = c
	# the D-pad jumps to the next slot that way (repeating while held)
	for d in DIRS:
		var a := String(d[0])
		if Input.is_action_pressed(a):
			var fire := false
			if not _dpad.has(a):
				_dpad[a] = DPAD_DELAY
				fire = true
			else:
				_dpad[a] = float(_dpad[a]) - dt
				if float(_dpad[a]) <= 0.0:
					_dpad[a] = DPAD_REPEAT
					fire = true
			if fire:
				jump(d[1], targets)
		else:
			_dpad.erase(a)
	# the right stick scrolls the list under the pointer
	var r := Pad.shape(Pad.right_stick(), Pad.deadzone(), 1.5)
	if absf(r.y) > 0.0:
		_scroll_rest += r.y * SCROLL_SPEED * k * dt
		var whole := float(int(_scroll_rest))
		if whole != 0.0:
			_scroll_rest -= whole
			screen.cursor_scroll(pos, whole)
	var vr := get_viewport_rect()
	pos = pos.clamp(vr.position, vr.end - Vector2.ONE)
	send_motion()
	_follow()

## to the nearest target in a direction (a cone ahead, closest along it first)
func jump(dir: Vector2, targets: Array = []) -> bool:
	var best = null
	if screen.has_method("cursor_rows"):
		best = _ahead(dir, screen.cursor_rows(pos, dir))
		if best != null: best += screen.cursor_reveal(best)
	if best == null: best = _ahead(dir, targets if not targets.is_empty() else screen.cursor_targets())
	if best == null:
		return false
	pos = best
	send_motion()
	_follow()
	return true

## the middle of the nearest of them in that direction, or null
func _ahead(dir: Vector2, targets: Array):
	var k: float = screen.cursor_scale()
	var best = null
	var best_score := INF
	for t in targets:
		var c: Vector2 = (t as Rect2).get_center()
		var d := c - pos
		var along := d.dot(dir)
		if along < 6.0 * k:
			continue
		var side := absf(d.cross(dir))
		if side > along * 1.8 + 12.0 * k:
			continue
		var score := along + side * 2.5
		if score < best_score:
			best_score = score
			best = c
	return best

func _target_at(targets: Array, at: Vector2):
	for t in targets:
		if (t as Rect2).has_point(at):
			return t
	return null

func _nearest(targets: Array, at: Vector2, within: float):
	var best = null
	var best_d := within
	for t in targets:
		var r := t as Rect2
		var d := r.get_center().distance_to(at)
		if d < best_d or r.has_point(at):
			best_d = d if not r.has_point(at) else -1.0
			best = r
	return best

func _follow() -> void:
	var parent := get_parent() as Control
	if parent == null:
		return
	position = (parent.get_global_transform_with_canvas().affine_inverse() * pos).floor()
	queue_redraw()

func _mask() -> int:
	var m := 0
	if _down.has(MOUSE_BUTTON_LEFT): m |= MOUSE_BUTTON_MASK_LEFT
	if _down.has(MOUSE_BUTTON_RIGHT): m |= MOUSE_BUTTON_MASK_RIGHT
	return m

func send_motion() -> void:
	if pos.distance_to(_sent) < 0.25:
		return
	var e := InputEventMouseMotion.new()
	e.device = Pad.VIRTUAL_DEVICE
	e.position = pos
	e.global_position = pos
	e.relative = pos - _sent if _sent.x >= 0.0 else Vector2.ZERO
	e.button_mask = _mask()
	_sent = pos
	Input.parse_input_event(e)

## press or release a mouse button where the pointer is
func button(index: int, pressed: bool, shift := false) -> void:
	if pressed:
		_down[index] = true
	elif not _down.has(index):
		return
	else:
		_down.erase(index)
	send_motion()
	var e := InputEventMouseButton.new()
	e.device = Pad.VIRTUAL_DEVICE
	e.position = pos
	e.global_position = pos
	e.button_index = index as MouseButton
	e.pressed = pressed
	e.shift_pressed = shift
	if doubles and pressed:
		var was: Array = _pressed.get(index, [-DOUBLE_MS, pos])
		var now := Time.get_ticks_msec()
		e.double_click = now - int(was[0]) < DOUBLE_MS and pos.distance_to(was[1]) < 8.0
		_pressed[index] = [-DOUBLE_MS if e.double_click else now, pos]
	e.button_mask = _mask()
	Input.parse_input_event(e)

## a whole click (press and release)
func click(index: int, shift := false) -> void:
	button(index, true, shift)
	button(index, false, shift)

## lets go of anything still held (closing the screen, switching to the mouse)
func release_all() -> void:
	for b in _down.keys():
		button(int(b), false)
	_dpad.clear()

func _draw() -> void:
	var px := 2.0
	var colors := {"o": Color("1c1a16"), "b": Color("f3ecd9"), "s": Color("c9c1ac")}
	# soft shadow first
	for y in ARROW.size():
		var row := String(ARROW[y])
		for x in row.length():
			if row[x] != ".":
				draw_rect(Rect2(Vector2(x + 1, y + 1) * px, Vector2(px, px)), Color(0, 0, 0, 0.3))
	for y in ARROW.size():
		var row := String(ARROW[y])
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				continue
			var c: Color = colors[ch]
			if ch == "b" and _over:
				c = Color("ffe0a0")
			draw_rect(Rect2(Vector2(x, y) * px, Vector2(px, px)), c)
