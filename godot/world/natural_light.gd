class_name NaturalLight
extends RefCounted
## The natural light (Settings "lighting": natural or classic): the colours of the sun, the moon, the sky and the shade
## through a day, and the film grade that finishes the picture. main.gd asks for them every frame; the shaders' part is
## world/natural_light.gdshaderinc. It costs nothing extra to draw: the same lights with better colours, and a grade
## that rides in the pass the picture already ends with (Environment's colour correction, on every renderer).

const TILT := 0.55          # how far the sun's path leans over, so noon light comes in at an angle (classic: 0.25)
const CLASSIC_TILT := 0.25
const GRADE := "res://assets/look/grade.png"     # 32 slices of 32 x 32, made by tools/make_grade.py

## colours as you'd pick them (sRGB). Shade is lit by the sky alone, so it's the opposite colour of the sunlight.
static var T := {
	"sun_high": Color(1.0, 0.94, 0.80), "sun_mid": Color(1.0, 0.84, 0.60), "sun_low": Color(1.0, 0.56, 0.26), "sun_energy": 1.06,
	"moon": Color(0.52, 0.68, 1.0), "moon_energy": 0.34,
	"shade_day": Color(0.29, 0.385, 0.53), "shade_dusk": Color(0.35, 0.30, 0.42), "shade_night": Color(0.062, 0.088, 0.165),
	"top_day": Color(0.17, 0.42, 0.84), "top_dusk": Color(0.20, 0.23, 0.48), "top_night": Color(0.010, 0.020, 0.060),
	"hor_day": Color(0.64, 0.80, 0.95), "hor_dusk": Color(0.98, 0.58, 0.36), "hor_night": Color(0.040, 0.066, 0.140),
	"sun_red": Color(1.0, 0.27, 0.11), "top_red": Color(0.36, 0.10, 0.24), "hor_red": Color(0.95, 0.24, 0.14), "shade_red": Color(0.40, 0.23, 0.31),
	"storm_sky": Color(0.25, 0.285, 0.33), "storm_shade": Color(0.33, 0.37, 0.43),
}

const RIPPLES := "res://assets/look/ripples.png"  # the water's surface, made by tools/make_ripples.py

static var _grade: ImageTexture3D = null

static func on() -> bool:
	return String(Settings.get_value("lighting")) != "classic"

static func tilt() -> float:
	return TILT if on() else CLASSIC_TILT

## everything main.gd needs for a moment of the day. h: the sun's height, -1..1 · rain 0..1 · moon 0.45 (new) .. 1 (full)
## · bolt: a lightning flash 0..1 · red: a red dusk, the sign of a storm (Storm.red_dusk) 0..1
static func at(h: float, rain: float, moon: float, bolt: float, red := 0.0) -> Dictionary:
	var day := smoothstep(-0.10, 0.22, h)
	var dusk := clampf(1.0 - absf(h - 0.02) / 0.30, 0.0, 1.0)
	dusk = dusk * dusk * (3.0 - 2.0 * dusk)
	var sun: Color = (T.sun_low as Color).lerp(T.sun_mid, smoothstep(0.0, 0.22, h)).lerp(T.sun_high, smoothstep(0.18, 0.6, h))
	var energy: float
	if h >= 0.0:
		energy = float(T.sun_energy) * smoothstep(-0.03, 0.14, h) * (1.0 - 0.86 * rain)
	else:
		sun = T.moon
		energy = float(T.moon_energy) * moon * smoothstep(-0.03, 0.12, -h) * (1.0 - 0.8 * rain)
	var dim := lerpf(0.12, 1.0, day)
	var shade: Color = (T.shade_night as Color).lerp(T.shade_day, day).lerp(T.shade_dusk, dusk * 0.55)
	shade = shade.lerp((T.storm_shade as Color) * dim, rain * 0.8) + Color(0.5, 0.52, 0.6) * bolt * 0.8
	var top: Color = (T.top_night as Color).lerp(T.top_day, day).lerp(T.top_dusk, dusk * 0.75)
	var hor: Color = (T.hor_night as Color).lerp(T.hor_day, day).lerp(T.hor_dusk, dusk * 0.62)
	if red > 0.0:
		sun = sun.lerp(T.sun_red, red * 0.75 if h >= 0.0 else 0.0)
		top = top.lerp(T.top_red, red * 0.62)
		hor = hor.lerp(T.hor_red, red * 0.80)
		shade = shade.lerp(T.shade_red, red * 0.35)
	var storm: Color = (T.storm_sky as Color) * dim
	top = top.lerp(storm * 0.8, rain * 0.88).lerp(Color(0.85, 0.88, 1.0), bolt * 0.6)
	hor = hor.lerp(storm * 1.05, rain * 0.85).lerp(Color(0.9, 0.92, 1.0), bolt * 0.6)
	return {"sun": sun, "energy": energy, "shade": shade, "top": top, "horizon": hor, "night": 1.0 - smoothstep(-0.16, 0.06, h)}

static var _sent := [Vector4(-1, 0, 0, 0), Vector4(-1, 0, 0, 0)]

## tells the shaders (only when something has changed enough to see)
static func tell(night: float, wet: float, rain: float, below := Vector4.ZERO) -> void:
	var v := Vector4(1.0 if on() else 0.0, night, wet, rain)
	if (v - (_sent[0] as Vector4)).length() > 0.002:
		_sent[0] = v
		RenderingServer.global_shader_parameter_set("look", v)
	if below != _sent[1]:
		_sent[1] = below
		RenderingServer.global_shader_parameter_set("under", below)

## the film grade as the table the picture's last pass looks colours up in
static func grade() -> ImageTexture3D:
	if _grade == null:
		var strip := (load(GRADE) as Texture2D).get_image()
		if strip.is_compressed():
			strip.decompress()
		strip.convert(Image.FORMAT_RGB8)
		var n := strip.get_height()
		var slices: Array[Image] = []
		for i in n:
			slices.append(strip.get_region(Rect2i(i * n, 0, n, n)))
		_grade = ImageTexture3D.new()
		_grade.create(Image.FORMAT_RGB8, n, n, n, false, slices)
	return _grade

## puts the grade on an environment, or takes it off
static func finish(e: Environment) -> void:
	e.adjustment_enabled = on()
	e.adjustment_color_correction = grade() if on() else null
