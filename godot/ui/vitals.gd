extends Control
## Survival vitals over the hotbar: hearts (bottom left) with armor above them, hunger (bottom right,
## drawn right to left) with air bubbles above it. Values are 0–20 in half-icon steps; bubbles only show
## underwater, armor only when worn, and nothing shows in creative. Hearts blink when health drops and
## shake when it is low. Fed by "hud_vitals" {health, hunger, air, max_air, armor, creative}.

const Glyphs := preload("res://ui/glyphs.gd")
const PX := 2.0               # glyph pixel size
const ICON := 9.0 * PX        # 18 px
const STEP := ICON + 2.0      # icon pitch
const ROW_GAP := 4.0
const LOW_HEALTH := 4.0

var health := 20.0
var hunger := 20.0
var air := 10.0
var max_air := 10.0
var armor := 0
var creative := false
var has_data := false

var _blink := 0.0             # seconds of heart blink left (after damage)
var _shake_t := 0.0
var _shake: PackedFloat32Array = PackedFloat32Array()
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	name = "Vitals"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(STEP * 20.0 + 40.0, ICON * 2.0 + ROW_GAP)
	_shake.resize(10)
	visible = false

func set_vitals(d: Dictionary) -> void:
	var new_health := float(d.get("health", health))
	if has_data and new_health < health - 0.01:
		_blink = 0.6
	health = clampf(new_health, 0.0, 20.0)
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
	if shaking():
		_shake_t -= delta
		if _shake_t <= 0.0:
			_shake_t = 0.06
			for i in 10:
				_shake[i] = float(_rng.randi_range(-1, 1)) * PX if _rng.randf() < 0.55 else 0.0
			redraw = true
	elif _shake[0] != 0.0 or _shake[5] != 0.0:
		_shake.fill(0.0)
		redraw = true
	if redraw:
		queue_redraw()

## "full"/"half"/"empty" for icon i of a 0–20 value
static func icon_state(value: float, i: int) -> String:
	var v := ceilf(value) - i * 2.0
	if v >= 2.0:
		return "full"
	if v >= 1.0:
		return "half"
	return "empty"

func _draw() -> void:
	if not has_data or creative:
		return
	var bottom := ICON + ROW_GAP
	var blink_on := _blink > 0.0 and int(_blink * 10.0) % 2 == 0
	for i in 10:
		var st := icon_state(health, i) + ("_flash" if blink_on else "")
		draw_texture_rect(Glyphs.tex("heart", st), Rect2(Vector2(i * STEP, bottom + _shake[i]), Vector2(ICON, ICON)), false)
	for i in 10:
		var x := size.x - ICON - i * STEP
		draw_texture_rect(Glyphs.tex("food", icon_state(hunger, i)), Rect2(Vector2(x, bottom), Vector2(ICON, ICON)), false)
	if armor > 0:
		for i in 10:
			draw_texture_rect(Glyphs.tex("armor", icon_state(float(armor), i)), Rect2(Vector2(i * STEP, 0), Vector2(ICON, ICON)), false)
	if show_air():
		var n := int(ceilf(air / max_air * 10.0))
		for i in n:
			var x := size.x - ICON - i * STEP
			var r := Rect2(Vector2(x, 0), Vector2(ICON, ICON))
			# the last bubble is about to pop: draw it smaller
			var part := air / max_air * 10.0 - float(i)
			if part < 0.5 and i == n - 1:
				r = r.grow(-PX * 2.0)
			draw_texture_rect(Glyphs.tex("bubble", "full"), r, false)
