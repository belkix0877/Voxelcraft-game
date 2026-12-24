class_name VoxelSky
extends ShaderMaterial
## The sky's material (world/sky.gdshader). Its properties carry ProceduralSkyMaterial's names for the
## gradient, so main.gd and dimensions.gd set it the same way; the rest is the sun, moon and stars.

const SHADER := preload("res://world/sky.gdshader")

var sky_top_color := Color(0.32, 0.55, 0.92):
	set(v): sky_top_color = v; set_shader_parameter("sky_top_color", v)
var sky_horizon_color := Color(0.68, 0.80, 0.95):
	set(v): sky_horizon_color = v; set_shader_parameter("sky_horizon_color", v)
var ground_horizon_color := Color(0.68, 0.80, 0.95):
	set(v): ground_horizon_color = v; set_shader_parameter("ground_horizon_color", v)
var ground_bottom_color := Color(0.68, 0.80, 0.95):
	set(v): ground_bottom_color = v; set_shader_parameter("ground_bottom_color", v)
## toward the sun (the moon is the other way)
var sun_dir := Vector3.UP:
	set(v): sun_dir = v; set_shader_parameter("sun_dir", v)
var sun_alpha := 1.0:
	set(v): sun_alpha = v; set_shader_parameter("sun_alpha", v)
var sun_color := Color(1.0, 0.96, 0.78):
	set(v): sun_color = v; set_shader_parameter("sun_color", v)
var moon_alpha := 1.0:
	set(v): moon_alpha = v; set_shader_parameter("moon_alpha", v)
## 1 full, 0 half, -1 new
var moon_phase := 1.0:
	set(v): moon_phase = v; set_shader_parameter("moon_phase", v)
var star_alpha := 0.0:
	set(v): star_alpha = v; set_shader_parameter("star_alpha", v)
var star_spin := 0.0:
	set(v): star_spin = v; set_shader_parameter("star_spin", v)
## 0 none .. 1, opposite the sun (world/storm.gd)
## a blizzard or a dust storm before the whole sky: its colour, and how thick it is (a)
var veil := Color(0, 0, 0, 0):
	set(v):
		if v != veil: veil = v; set_shader_parameter("veil", v)
var moon_ring := 0.0:
	set(v):
		if v != moon_ring: moon_ring = v; set_shader_parameter("moon_ring", v)
var rainbow := 0.0:
	set(v):
		if v != rainbow: rainbow = v; set_shader_parameter("rainbow", v)
## the natural light's sky, with clouds in it (world/cloud_sky.gd sets those)
var natural := false:
	set(v): natural = v; set_shader_parameter("natural", v)
## a fixed starfield texture (the Skyreach), or null
var sky_cover: Texture2D = null:
	set(v):
		sky_cover = v
		set_shader_parameter("cover_tex", v)
		set_shader_parameter("cover_alpha", cover_alpha if v != null else 0.0)
var cover_alpha := 0.9:
	set(v): cover_alpha = v; set_shader_parameter("cover_alpha", v if sky_cover != null else 0.0)

func _init() -> void:
	shader = SHADER
	for p in ["sky_top_color", "sky_horizon_color", "ground_horizon_color", "ground_bottom_color",
			"sun_dir", "sun_alpha", "sun_color", "moon_alpha", "moon_phase", "star_alpha", "star_spin"]:
		set_shader_parameter(p, get(p))
	set_shader_parameter("cover_alpha", 0.0)

## the moon's phase on a given day (1-based): full on day 1, new on day 5, full again on day 9
static func phase_for_day(day: int) -> float:
	return 1.0 - 2.0 * (float(posmod(day - 1, 8)) / 8.0)
