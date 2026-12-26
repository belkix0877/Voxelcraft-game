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
## toward the sun, and the moon, which goes its own way (world/seasons.gd)
var sun_dir := Vector3.UP:
	set(v): sun_dir = v; set_shader_parameter("sun_dir", v)
var sun_alpha := 1.0:
	set(v): sun_alpha = v; set_shader_parameter("sun_alpha", v)
var sun_color := Color(1.0, 0.96, 0.78):
	set(v): sun_color = v; set_shader_parameter("sun_color", v)
var moon_alpha := 1.0:
	set(v): moon_alpha = v; set_shader_parameter("moon_alpha", v)
var moon_dir := Vector3.DOWN:
	set(v): moon_dir = v; set_shader_parameter("moon_dir", v)
## what the stars turn round
var star_axis := Vector3(0, 0, 1):
	set(v):
		if v != star_axis: star_axis = v; set_shader_parameter("star_axis", v)
var star_alpha := 0.0:
	set(v): star_alpha = v; set_shader_parameter("star_alpha", v)
var star_spin := 0.0:
	set(v): star_spin = v; set_shader_parameter("star_spin", v)
## 0 none .. 1, opposite the sun (world/storm.gd)
## a blizzard or a dust storm before the whole sky: its colour, and how thick it is (a)
var veil := Color(0, 0, 0, 0):
	set(v):
		if v != veil: veil = v; set_shader_parameter("veil", v)
## the polar winter's lights, 0 none .. 1 (world/skyglass.gd)
var lights := 0.0:
	set(v):
		if v != lights: lights = v; set_shader_parameter("lights", v)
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
			"sun_dir", "sun_alpha", "sun_color", "moon_alpha", "moon_dir", "star_alpha", "star_spin", "star_axis"]:
		set_shader_parameter(p, get(p))
	set_shader_parameter("cover_alpha", 0.0)
