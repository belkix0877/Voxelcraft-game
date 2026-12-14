class_name PortalOverlay
extends CanvasLayer
## The swirl you see while standing in a portal, and the full-screen passage while travelling between
## dimensions ("Travelling to The Emberdeep" over the turning colours, with a progress line).
## Also plays the portal's rising hum (a sound made here, so it needs no recording).
##   set_amount(a, rift)        0..1 while standing in a portal (the web version: up to 0.85)
##   travel_begin(name, rift) / travel_progress(done, total) / travel_end()

const SHADER := """
shader_type canvas_item;
uniform float amount = 0.0;          // 0 clear .. 1 fully covered
uniform vec3 deep : source_color = vec3(0.78, 0.24, 0.04);
uniform vec3 hot : source_color = vec3(1.0, 0.63, 0.24);
uniform float spin = 1.0;
uniform float cover = 0.0;          // 1 while travelling: fully opaque, so the loading screen never shows through
void fragment() {
	vec2 p = UV - 0.5;
	p.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME * spin;
	// arms of colour wheeling in toward the middle
	float sw = sin(a * 3.0 + r * 14.0 - t * 3.0 + sin(r * 9.0 + t) * 0.8) * 0.5 + 0.5;
	float sw2 = sin(a * 5.0 - r * 22.0 + t * 2.2) * 0.5 + 0.5;
	vec3 col = mix(deep, hot, sw * 0.7 + sw2 * 0.3);
	// clear in the middle, thick at the edges; the middle closes as amount grows
	float edge = smoothstep(0.75 - amount * 0.75, 0.95 - amount * 0.4, r * 1.25 + (sw - 0.5) * 0.12 * amount);
	float a_out = clamp(edge * (0.35 + amount * 0.75) + amount * amount * 0.55, 0.0, 1.0);
	COLOR = vec4(col, max(a_out * clamp(amount * 3.0, 0.0, 1.0), cover));
}
"""

var rect: ColorRect
var mat: ShaderMaterial
var title: Label
var sub: Label
var amount := 0.0
var traveling := false
var _travel_a := 0.0
var _hum: AudioStreamPlayer
var _rift := false

func _init() -> void:
	name = "PortalOverlay"
	layer = 12                       # over the UI root (10): it also hides the loading screen while travelling
	rect = ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = sh
	rect.material = mat
	rect.visible = false
	add_child(rect)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.add_child(box)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1, 0.97, 0.92))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	title.add_theme_constant_override("outline_size", 8)
	box.add_child(title)
	sub = Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(1, 0.95, 0.9, 0.85))
	sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	sub.add_theme_constant_override("outline_size", 6)
	box.add_child(sub)
	title.visible = false
	sub.visible = false
	_hum = AudioStreamPlayer.new()
	_hum.bus = "SFX"
	_hum.stream = _make_hum()
	add_child(_hum)

func _palette(rift: bool) -> void:
	_rift = rift
	mat.set_shader_parameter("deep", Color(0.27, 0.12, 0.63) if rift else Color(0.78, 0.24, 0.04))
	mat.set_shader_parameter("hot", Color(0.55, 0.39, 1.0) if rift else Color(1.0, 0.63, 0.24))
	mat.set_shader_parameter("spin", -1.0 if rift else 1.0)

## while standing in a portal
func set_amount(a: float, rift: bool) -> void:
	if a > 0.0 and rift != _rift:
		_palette(rift)
	amount = a

func travel_begin(dim_name: String, rift: bool) -> void:
	_palette(rift)
	traveling = true
	title.text = "Travelling to %s" % dim_name
	sub.text = ""
	title.visible = true
	sub.visible = true

func travel_progress(done: int, total: int) -> void:
	sub.text = "%d of %d nearby chunks ready" % [done, total]

func travel_end() -> void:
	traveling = false
	amount = 0.0
	title.visible = false
	sub.visible = false

func _process(dt: float) -> void:
	_travel_a = move_toward(_travel_a, 1.0 if traveling else 0.0, dt * (3.0 if traveling else 1.4))
	var a := maxf(amount, _travel_a)
	rect.visible = a > 0.002
	mat.set_shader_parameter("amount", a)
	mat.set_shader_parameter("cover", _travel_a)
	# the hum swells and rises with the swirl
	var vol := clampf(a * 1.3, 0.0, 1.0)
	if vol > 0.01:
		if not _hum.playing:
			_hum.play()
		_hum.volume_db = linear_to_db(maxf(vol * 0.55, 0.0001))
		_hum.pitch_scale = (0.75 if _rift else 0.9) + a * 0.5
	elif _hum.playing:
		_hum.stop()

## a looping 2-second drone: detuned low tones with a slow beat plus breathy, swirling noise
static func _make_hum() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 2
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		# whole cycles in 2 s keep the loop seamless
		var s := sin(TAU * 55.0 * t) * 0.32 + sin(TAU * 82.5 * t) * 0.22 + sin(TAU * 110.5 * t) * 0.12 + sin(TAU * 165.0 * t) * 0.06
		s *= 0.75 + 0.25 * sin(TAU * 1.5 * t)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.08
		s += lp * (0.55 + 0.45 * sin(TAU * 2.0 * t + sin(TAU * 0.5 * t) * 2.0))
		var v := clampi(int(s * 0.5 * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w
