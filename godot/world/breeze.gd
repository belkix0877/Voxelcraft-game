class_name Breeze
extends RefCounted
## The wind as the shaders feel it (global `breeze`): grass, leaves and the gusts that run over the land. It blows one way;
## how hard is world/storm.gd's `wind`. What it has carried so far is added up here, so a change of wind never jumps.

const WAY := Vector2(0.85, 0.53)              # where it blows to, over the ground (x, z)
const FAIR := 0.3                             # an ordinary day's wind: strength 1 in the shaders
const RUN := Vector2(0.021, 0.013)            # how fast gusts cross the map at strength 1 (its own lengths a second)

static var _run := Vector2.ZERO
static var _beat := 0.0

## how hard grass and leaves take it: 1 on an ordinary day, about 2.4 in a gale
static func strength(wind: float) -> float:
	return clampf(0.4 + wind * 2.0, 0.4, 2.4)

static func tell(dt: float, wind: float) -> void:
	var k := strength(wind)
	_run = (_run + RUN * dt * (0.3 + 0.7 * k)).posmod(1.0)
	_beat = fposmod(_beat + dt * (0.55 + 0.45 * k), 3600.0)
	RenderingServer.global_shader_parameter_set("breeze", Vector4(_run.x, _run.y, k, _beat))
