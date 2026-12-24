extends Control
## Survival vitals over the hotbar, two quiet lines: health from the left, with armor as a thin line over it, and hunger
## from the right, with your breath over it. Values are 0–20 in half steps; the marks on a line are 2 points apart. Breath
## only shows underwater, armor only when worn, and nothing shows in creative. A blow leaves a pale trail that runs out
## after it; low health beats and shakes. Fed by "hud_vitals" {health, hunger, air, max_air, armor, creative}.

const TALL := 10.0            # the two lines
const THIN := 4.0             # armor, breath
const ROW := 16.0             # from the thin line's middle to the thick one's
const LOW_HEALTH := 4.0
const LOOK := {"heart": Color("d9503a"), "food": Color("d6a24e"), "armor": Color("b4c2d0"), "bubble": Color("8accec")}
const HOLE := Color(0.05, 0.044, 0.036, 0.62)

var health := 20.0
var hunger := 20.0
var air := 10.0
var max_air := 10.0
var armor := 0
var creative := false
var has_data := false

var trail := 20.0             # where health was before the blow; runs after it
var _hold := 0.0              # seconds before it does
var _beat := 0.0
var _blink := 0.0             # seconds of the heart's flash left (after damage)
var _shake_t := 0.0
var _shake := Vector2.ZERO
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	name = "Vitals"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(440, 34)
	visible = false

func set_vitals(d: Dictionary) -> void:
	var new_health := float(d.get("health", health))
	if has_data and new_health < health - 0.01:
		_blink = 0.6
		_hold = 0.45
	health = clampf(new_health, 0.0, 20.0)
	if not has_data: trail = health
	trail = maxf(trail, health)
	hunger = clampf(float(d.get("hunger", hunger)), 0.0, 20.0)
	max_air = maxf(0.001, float(d.get("max_air", max_air)))
	air = clampf(float(d.get("air", max_air)), 0.0, max_air)
	armor = clampi(int(d.get("armor", armor)), 0, 20)
	creative = bool(d.get("creative", creative))
	has_data = true
	visible = not creative
	queue_redraw()

func show_air() -> bool:
	return air < max_air - 0.001

func shaking() -> bool:
	return health <= LOW_HEALTH and health > 0.0

func _process(delta: float) -> void:
	var __t := Perf.start()
	_perf__process(delta)
	Perf.add("hud", __t)

func _perf__process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var redraw := false
	if _blink > 0.0:
		_blink = maxf(0.0, _blink - delta)
		redraw = true
	if _hold > 0.0:
		_hold -= delta
	elif trail > health:
		trail = maxf(health, trail - delta * maxf(8.0, (trail - health) * 4.0))
		redraw = true
	if shaking():
		_beat += delta
		_shake_t -= delta
		if _shake_t <= 0.0:
			_shake_t = 0.06
			_shake = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) if _rng.randf() < 0.55 else Vector2.ZERO
		redraw = true
	elif _shake != Vector2.ZERO:
		_shake = Vector2.ZERO
		redraw = true
	if redraw:
		queue_redraw()

func _draw() -> void:
	if not has_data or creative:
		return
	var half := floorf(size.x * 0.5) - 12.0
	var y := size.y - TALL * 0.5 - 3.0
	var beat := 0.5 + 0.5 * sin(_beat * 9.0) if shaking() else 0.0
	var c: Color = LOOK.heart
	c = c.lightened(0.35 * beat)
	_line(24.0, half - 24.0, y, TALL, health / 20.0, c, false, trail / 20.0, 10)
	draw_sign(self, "heart", Vector2(10, y) + _shake, 9.0 + 1.2 * beat, c.lerp(Color.WHITE, _blink))      # (the line stays red: you read what's left)
	var x0 := size.x - half
	_line(x0, half - 24.0, y, TALL, hunger / 20.0, LOOK.food, true, 0.0, 10)
	draw_sign(self, "food", Vector2(size.x - 10, y), 9.0, LOOK.food)
	if armor > 0:
		_line(24.0, half - 24.0, y - ROW, THIN, armor / 20.0, LOOK.armor)
		draw_sign(self, "armor", Vector2(10, y - ROW), 6.0, LOOK.armor)
	if show_air():
		_line(x0, half - 24.0, y - ROW, THIN, air / max_air, LOOK.bubble, true)
		draw_sign(self, "bubble", Vector2(size.x - 10, y - ROW), 5.5, LOOK.bubble)

## one line, `much` full: from its left, or from its right
func _line(x: float, wide: float, y: float, tall: float, much: float, c: Color, from_right := false, was := 0.0, marks := 0) -> void:
	var r := Rect2(x, y - tall * 0.5, wide, tall)
	draw_rect(r.grow(1.5), HOLE)
	if was > much: draw_rect(_part(r, was, from_right), Color(1.0, 0.94, 0.84, 0.95))
	var full := _part(r, much, from_right)
	if full.size.x > 0.0:
		draw_rect(full, c)
		draw_rect(Rect2(full.position, Vector2(full.size.x, maxf(1.0, tall * 0.3))), c.lightened(0.22))
	for i in range(1, marks):
		draw_rect(Rect2(roundf(x + wide * i / marks), r.position.y, 1, tall), Color(0.05, 0.044, 0.036, 0.4))

static func _part(r: Rect2, much: float, from_right: bool) -> Rect2:
	var w := r.size.x * clampf(much, 0.0, 1.0)
	return Rect2(r.end.x - w if from_right else r.position.x, r.position.y, w, r.size.y)

## the four signs, drawn as shapes: a heart, a full bowl, a shield, a bubble; `r` = half their height
static func draw_sign(ci: CanvasItem, kind: String, at: Vector2, r: float, c: Color) -> void:
	var edge := Color(0.05, 0.044, 0.036, 0.75)
	if kind == "bubble":
		ci.draw_arc(at, r, 0.0, TAU, 28, edge, 3.0, true)
		ci.draw_circle(at, r, Color(c, 0.3))
		ci.draw_arc(at, r - 0.3, 0.0, TAU, 28, c, 1.3, true)
		ci.draw_arc(at, r * 0.5, PI * 1.02, PI * 1.5, 8, Color.WHITE, 1.3, true)
		return
	var pts := PackedVector2Array()
	match kind:
		"heart":
			for i in 28:
				var a := TAU * i / 28.0
				pts.append(at + Vector2(pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a)) / 15.0 - 0.1) * r * 0.95)
		"food":
			for i in 15:
				var a := PI * i / 14.0
				pts.append(at + Vector2(cos(a), 0.05 + 0.8 * sin(a)) * r)
		_:
			for p: Vector2 in [Vector2(0, -1), Vector2(0.85, -0.7), Vector2(0.85, 0.05), Vector2(0.55, 0.62), Vector2(0, 1), Vector2(-0.55, 0.62), Vector2(-0.85, 0.05), Vector2(-0.85, -0.7)]:
				pts.append(at + p * r)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, edge, 3.0, true)
	ci.draw_colored_polygon(pts, c)
	ci.draw_polyline(closed, c, 1.0, true)
	if kind == "food":
		for k: float in [-0.42, 0.4, 0.0]:       # what's in it, heaped over the rim
			ci.draw_circle(at + Vector2(k, -0.18 - 0.2 * (1.0 - absf(k))) * r, r * 0.42, Color("b5533a").lightened(0.16 if k == 0.0 else 0.0))
		ci.draw_line(at + Vector2(-1.12, 0.06) * r, at + Vector2(1.12, 0.06) * r, c.lightened(0.4), 2.4, true)
	elif kind == "armor":
		ci.draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4]]), c.darkened(0.22))
	else:
		ci.draw_circle(at + Vector2(-0.42, -0.38) * r, r * 0.17, Color(1, 0.88, 0.82, 0.85))

## one of the signs as a control of its own (the inventory's list of how you're doing)
class Sign extends Control:
	const VitalsScript := preload("res://ui/vitals.gd")
	var kind := ""

	func _init(what := "heart") -> void:
		kind = what
		custom_minimum_size = Vector2(20, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		VitalsScript.draw_sign(self, kind, size * 0.5, 8.0, VitalsScript.LOOK[kind])
