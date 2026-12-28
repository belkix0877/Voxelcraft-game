class_name CloudSky
extends RefCounted
## The natural sky's clouds: how many there are, where the wind has taken them and how they are lit. The shape is in
## world/clouds.gdshaderinc, drawn as part of the sky. Everything follows from the world's clock and its seed, so everyone
## looking at the same world at the same moment sees the same clouds.

const MAP := "res://assets/look/clouds.png"      # made by tools/make_clouds.py
const FOOT := 150.0                              # the height the clouds stand on, above anything that can be built
const THICK := 62.0
const WIND := Vector2(2.6, 0.7)                  # blocks a second

## look-ups along each ray for a preset's shadow setting: the same machines that draw better shadows draw rounder clouds
const STEPS := {"off": 3, "low": 4, "high": 9, "ultra": 14, "real": 18}

static func steps() -> int:
	return int(STEPS.get(String(Settings.get_value("shadows")), 4))

## how much of the sky they fill at a moment: fair weather wanders between a few heaps and a well-filled sky over a day or
## so; rain closes it. clock: seconds of game time since the world began
static func cover(clock: float, world_seed: int, rain: float) -> float:
	var s := float(posmod(world_seed, 1000))
	var fair := 0.40 + 0.11 * sin(clock / 210.0 + s) + 0.07 * sin(clock / 83.0 + s * 1.7)
	return lerpf(fair, 1.0, smoothstep(0.0, 0.75, rain))

static func high(clock: float, world_seed: int, rain: float) -> float:
	var s := float(posmod(world_seed, 1000))
	return clampf(0.45 + 0.55 * sin(clock / 330.0 + s * 0.7), 0.0, 1.0) * (1.0 - rain)

static var _from := -Breeze.WAY
static var blown := 0.0                          # seconds of drift the storms have added so far (saved with the weather)

static func drift(clock: float, world_seed: int) -> Vector2:
	return Vector2(float(posmod(world_seed, 977)), float(posmod(world_seed, 653))) - WIND * (clock + blown) - Breeze.carried * WIND.length()

## sets the clouds on the sky's material. nl: NaturalLight.at() for now
static func tell(mat: VoxelSky, eye: Vector3, clock: float, world_seed: int, rain: float, h: float, tilt_dir: Vector3, nl: Dictionary, front := 0.0) -> void:
	var on := bool(Settings.get_value("clouds"))
	mat.set_shader_parameter("cloud_steps", steps() if on else 0)
	if not on:
		return
	if mat.get_shader_parameter("cloud_map") == null:
		mat.set_shader_parameter("cloud_map", load(MAP))
	var d := drift(clock, world_seed)
	mat.set_shader_parameter("cloud_at", Vector4(eye.x + d.x, maxf(FOOT - eye.y, 12.0), eye.z + d.y, THICK))
	mat.set_shader_parameter("cloud_cover", cover(clock, world_seed, rain))
	if absf(front) < 0.02: _from = -Breeze.way          # (it keeps to its side of the sky while the wind goes round)
	mat.set_shader_parameter("cloud_front", Vector3(_from.x, _from.y, 0.42 * front))
	mat.set_shader_parameter("cloud_high", high(clock, world_seed, rain))
	# they stand high enough to catch the sun a little before the land does, and a little after
	var up := smoothstep(-0.13, 0.10, h)
	var sun := (nl.sun as Color).srgb_to_linear() if h >= 0.0 else (NaturalLight.T.sun_low as Color).srgb_to_linear()
	var moon := (NaturalLight.T.moon as Color).srgb_to_linear() * 0.10 * (1.0 - up)
	var k := up * (1.0 - 0.93 * rain)
	mat.set_shader_parameter("cloud_light", tilt_dir if h > -0.13 else -tilt_dir)
	mat.set_shader_parameter("cloud_sun", Vector3(sun.r * k + moon.r, sun.g * k + moon.g, sun.b * k + moon.b))
	var hor := (nl.horizon as Color).srgb_to_linear()
	var top := (nl.top as Color).srgb_to_linear()
	var grey := hor.lerp(top, 0.45)
	var l := grey.get_luminance()
	grey = grey.lerp(Color(l, l, l * 1.06), 0.45)
	var bright := grey * 1.05
	var dark := grey * lerpf(0.50, 0.42, rain)
	mat.set_shader_parameter("cloud_bright", Vector3(bright.r, bright.g, bright.b))
	mat.set_shader_parameter("cloud_dark", Vector3(dark.r, dark.g, dark.b))

static var _land := Vector4(0, 0, 0, -1)

## the same clouds' shadows on the land (natural_light.gdshaderinc past_clouds). They fade with a low sun, whose light comes
## in under the clouds, and with rain, which has already dimmed the sun. over: only the Overworld has any
static func shade_land(over: bool, clock: float, world_seed: int, rain: float, h: float, sun_dir: Vector3) -> void:
	var v := Vector4.ZERO
	if over and bool(Settings.get_value("clouds")) and NaturalLight.on():
		var dark := 0.62 * smoothstep(0.10, 0.42, h) * (1.0 - smoothstep(0.1, 0.6, rain))
		if dark > 0.0:
			var d := drift(clock, world_seed)
			var reach := (FOOT + THICK * 0.3 - 60.0) / maxf(sun_dir.y, 0.2)
			v = Vector4(d.x + sun_dir.x * reach, d.y + sun_dir.z * reach, cover(clock, world_seed, rain), dark)
	if v != _land:
		_land = v
		RenderingServer.global_shader_parameter_set("cloud_land", v)
