class_name Air
extends RefCounted
## Tells the shaders about the air (world/air.gdshaderinc): the fog at the edge of the world, the blue haze of far hills and
## the mist in low ground. main.gd calls it once a frame, after everything that sets the environment's own fog (weather, water,
## the other dimensions), so what the engine still fogs itself (dropped things, particles) goes along with it.

const HAZE := 760.0                  # blocks: about how far you'd have to look for the haze to be all you see
const MIST_FOOT := 47.0              # the height mist lies on: just above the sea
const MIST_DEPTH := 6.5              # it halves about every four blocks going up

static var _sent := {}

## how thick the mist is: from before dawn until the sun has burned it off, a little at dusk, more on some mornings than
## others, and after rain. h the sun's height, rising: morning or evening · damp: 0 dry .. 1 it has just rained
static func mist(h: float, rising: bool, day: int, damp: float) -> float:
	var dawn := smoothstep(-0.55, -0.05, h) * (1.0 - smoothstep(0.10, 0.45, h)) if rising else smoothstep(-0.6, -0.1, h) * (1.0 - smoothstep(-0.02, 0.10, h)) * 0.22
	var morning := 0.35 + 0.65 * absf(sin(float(day) * 2.399))
	return maxf(dawn * morning, damp * 0.8) * 0.024

static func _put(key: String, v: Vector4) -> void:
	if _sent.get(key) != v:
		_sent[key] = v
		RenderingServer.global_shader_parameter_set(key, v)

static func _lin(c: Color, w: float) -> Vector4:
	var l := c.srgb_to_linear()
	return Vector4(l.r, l.g, l.b, w)

## natural: the Overworld with the natural light, above water · thickness: see mist()
static func tell(e: Environment, natural: bool, top: Color, sun_dir: Vector3, sun: Color, sun_alpha: float, thickness: float) -> void:
	_put("air_reach", Vector4(e.fog_depth_begin, e.fog_depth_end, e.fog_density, HAZE))
	_put("air_mist", Vector4(thickness * e.fog_density if natural else 0.0, MIST_FOOT, MIST_DEPTH, 1.0 if natural else 0.0))
	_put("air_horizon", _lin(e.fog_light_color, Weather.dusk_glow(sun_dir.y) * sun_alpha if natural else 0.0))
	_put("air_top", _lin(top, 0.0 if natural else e.fog_sun_scatter))
	var up := smoothstep(-0.12, 0.05, sun_dir.y) * sun_alpha if natural else 1.0
	_put("air_sun", _lin(sun, 0.0) * up)
	_put("air_sun_dir", Vector4(sun_dir.x, sun_dir.y, sun_dir.z, sun_alpha))
