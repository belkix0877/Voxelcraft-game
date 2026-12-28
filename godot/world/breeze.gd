class_name Breeze
extends RefCounted
## The wind: which way it blows and how hard (world/storm.gd's `wind`), and what the shaders feel of it: grass, leaves and the
## gusts that run over the land (globals `breeze` and `breeze_way`). What it has carried so far is added up here, so neither a
## change of its strength nor of its direction ever jumps.
##
## It wanders over the day, the same way for the same world and hour, and swings round as a front passes (Storm.veer). It
## turns no faster than TURNS, so whatever leans in it can take `way` as it is, every frame.

const WAY := Vector2(0.85, 0.53)              # where it blows to over the ground (x, z) by and large, and in the menu
const FAIR := 0.3                             # an ordinary day's wind: strength 1 in the shaders
const RUN := 0.0247                           # how fast gusts cross the map at strength 1 (its own lengths a second)
const TURNS := 0.022                          # the most it turns in a second: a quarter round in a good minute

static var way := WAY.normalized()            # where it blows to now, one long
static var wind := FAIR
static var carried := Vector2.ZERO            # seconds it has blown off its usual way, for the clouds (CloudSky.drift)
static var _run := Vector2.ZERO
static var _beat := 0.0

## how hard grass and leaves take it: 1 on an ordinary day, about 2.4 in a gale
static func strength(w: float) -> float:
	return clampf(0.4 + w * 2.0, 0.4, 2.4)

## where it wants to blow: `when` days into this world, veer: Storm.veer()
static func heading(when: float, world_seed: int, veer := 0.0) -> float:
	var s := float(posmod(world_seed, 1000)) * 0.1
	return WAY.angle() + 0.85 * sin(when * TAU / 1.7 + s) + 0.45 * sin(when * TAU / 0.61 + s * 2.3) + veer

## a world opens, or the menu's: from here on it's this, with no turning first
static func set_out(angle := WAY.angle()) -> void:
	way = Vector2.from_angle(angle)

static func turn(dt: float, to: float) -> void:
	way = Vector2.from_angle(way.angle() + clampf(wrapf(to - way.angle(), -PI, PI), -TURNS * dt, TURNS * dt))
	carried += (way - WAY.normalized()) * dt

static func tell(dt: float, w: float) -> void:
	wind = w
	var k := strength(w)
	_run = (_run + way * RUN * dt * (0.3 + 0.7 * k)).posmod(1.0)
	_beat = fposmod(_beat + dt * (0.55 + 0.45 * k), 3600.0)
	RenderingServer.global_shader_parameter_set("breeze", Vector4(_run.x, _run.y, k, _beat))
	RenderingServer.global_shader_parameter_set("breeze_way", way)

## what it does to something in the air under the open sky: blocks a second, each second
static func push() -> Vector3:
	return Vector3(way.x, 0, way.y) * wind * wind
