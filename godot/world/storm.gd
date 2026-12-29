class_name Storm
extends RefCounted
## What the weather is doing and will do next, told in stages you can read: the sky closes from one side and the wind gets
## up, a light rain falls, then the shower or the storm itself, and at last the clouds break where they came from.
## Only numbers here: world/weather.gd shows it. (One per world, moved on by whoever runs the world, and saved with it.)

enum { CLEAR, GATHER, LIGHT, FULL, BREAK }

const DRY := Vector2(400, 1100)               # seconds between one weather and the next
const GATHERS := Vector2(50, 140)             # from the first cloud to the first drop
const STORMS := 0.35                          # how many of them are thunderstorms
const SHOWER_LIGHT := Vector2(12, 40)
const SHOWER_FULL := Vector2(150, 400)
# the player's own numbers: ten seconds, about a minute, or as long as three; a storm of 2 minutes, 5, or a whole day
const STORM_LIGHT := [Vector2(10, 10), Vector2(45, 75), Vector2(120, 180)]
const STORM_FULL := [120.0, 300.0, 1200.0]
const BREAKS := Vector2(50, 90)
const LIGHT_RAIN := 0.35
const SHOWER_RAIN := 0.7

var stage := CLEAR
var thunder := false                          # this one is (or will be) a thunderstorm
var brews := false                            # on a fair day: the next one will be. The sky at dusk tells (red_dusk)
var timer := 400.0                            # seconds left of this stage
var length := 400.0                           # and how long it is in all
var rain := 0.0                               # 0..1 now
var target := 0.0                             # what it is going to
var gloom := 0.0                              # how far the clouds have closed ahead of the rain, 0..1
var wind := 0.3                               # 0 still .. 1 a gale
var _t := 0.0
var _passed := 0.0                            # how far the one before this fair spell turned the wind

func _init(saved := {}) -> void:
	stage = clampi(int(saved.get("stage", CLEAR)), CLEAR, BREAK)
	thunder = bool(saved.get("thunder", false))
	rain = float(saved.get("rain", 0.0))
	target = float(saved.get("target", 0.0))
	brews = bool(saved.get("brews", randf() < STORMS))
	timer = float(saved.get("timer", 300.0 + randf() * 500.0))
	length = maxf(float(saved.get("length", timer)), timer)
	gloom = float(saved.get("gloom", minf(1.0, rain * 2.0)))
	if not saved.has("stage") and target > 0.0:       # a world from before the stages, saved in the rain
		stage = FULL
		thunder = target > 0.85
	wind = blow()

func to_dict() -> Dictionary:
	return {"stage": stage, "thunder": thunder, "brews": brews, "timer": snappedf(timer, 0.1), "length": snappedf(length, 0.1),
		"rain": snappedf(rain, 0.01), "target": target, "gloom": snappedf(gloom, 0.01)}

## what the host's sky is doing (net/guest.gd): the same here, without a jump in what falls
func follow(d: Dictionary) -> void:
	var was := [rain, gloom, wind]
	_init(d)
	rain = was[0] if absf(rain - was[0]) < 0.1 else rain
	gloom = was[1] if absf(gloom - was[1]) < 0.1 else gloom
	wind = was[2]

func step(dt: float) -> void:
	_t += dt
	timer -= dt
	if timer <= 0.0:
		enter((stage + 1) % (BREAK + 1))
	rain += (target - rain) * (1.0 - exp(-dt / 8.0))
	if stage == CLEAR and target <= 0.0 and rain < 0.002:
		rain = 0.0
	var closed := 1.0 if target > 0.0 else (through() if stage == GATHER else 0.0)
	gloom = move_toward(gloom, closed, dt / 25.0)
	wind = move_toward(wind, blow(), dt * 0.08)

## time that went by unseen (you slept): the weather went on through it
func skip(seconds: float) -> void:
	while seconds > 0.0:
		step(minf(seconds, 1.0))
		seconds -= 1.0

func enter(s: int) -> void:
	stage = s
	match s:
		CLEAR:
			_passed = 1.5 if thunder else 0.9
			timer = randf_range(DRY.x, DRY.y)
			target = 0.0
			thunder = false
			brews = randf() < STORMS
		GATHER:
			timer = randf_range(GATHERS.x, GATHERS.y)
			target = 0.0
			thunder = brews
		LIGHT:
			var r: Vector2 = STORM_LIGHT[randi() % STORM_LIGHT.size()] if thunder else SHOWER_LIGHT
			timer = randf_range(r.x, r.y)
			target = LIGHT_RAIN
		FULL:
			timer = STORM_FULL[randi() % STORM_FULL.size()] if thunder else randf_range(SHOWER_FULL.x, SHOWER_FULL.y)
			target = 1.0 if thunder else SHOWER_RAIN
		BREAK:
			timer = randf_range(BREAKS.x, BREAKS.y)
			target = 0.0
	length = timer

## how far through this stage it is, 0..1
func through() -> float:
	return clampf(1.0 - timer / maxf(length, 0.01), 0.0, 1.0)

## the wind this stage calls for: a fair day's breeze comes and goes, a storm brings a gale just ahead of itself
func blow() -> float:
	var fair := 0.30 + 0.12 * sin(_t / 47.0) + 0.08 * sin(_t / 19.0)
	match stage:
		GATHER: return lerpf(fair, 0.95 if thunder else 0.6, through())
		LIGHT: return 0.75 if thunder else 0.5
		FULL: return (0.85 if thunder else 0.55) + 0.12 * sin(_t / 7.0) * sin(_t / 23.0)
		BREAK: return lerpf(0.55 if thunder else 0.45, fair, through())
	return fair

## how far it turns the wind (radians): a front comes in on one wind and leaves on another, that then dies away
func veer() -> float:
	var most := 1.5 if thunder else 0.9
	match stage:
		FULL: return most * smoothstep(0.0, 0.3, through())
		BREAK: return most
		CLEAR: return _passed * (1.0 - smoothstep(0.1, 0.8, through()))
	return 0.0

## how grey the sky is: the clouds close before the rain falls, and open again after it
func overcast() -> float:
	return maxf(rain, gloom * (0.62 if thunder else 0.5))

## which side of the sky is further on: 1 the clouds are coming in from windward, -1 it clears from there, 0 all the same
func front() -> float:
	if stage == GATHER: return sin(PI * clampf(gloom, 0.0, 1.0))
	if stage == BREAK or stage == CLEAR: return -sin(PI * clampf(gloom, 0.0, 1.0))
	return 0.0

## the signs, and they never lie. A red sky as the sun goes down: a thunderstorm comes before tomorrow's dusk (no fair spell is
## as long as a day). h: the sun's height
func red_dusk(h: float, evening: bool) -> float:
	if stage != CLEAR or not brews or not evening: return 0.0
	return smoothstep(-0.24, -0.06, h) * (1.0 - smoothstep(0.10, 0.30, h)) * (1.0 - gloom)

## a ring round the moon where it's cold: snow before the night is much older. h: the sun's height
const RING := 420.0                           # seconds ahead
func moon_ring(h: float, cold: bool) -> float:
	if stage != CLEAR or not cold: return 0.0
	return smoothstep(-0.05, -0.25, h) * (1.0 - smoothstep(RING - 60.0, RING, timer)) * (1.0 - gloom)

## where it is cold a thunderstorm is a blizzard, and in the desert a dust storm: how thick the air is with it, 0..1. Dust
## blows itself out after a few minutes, however long the storm stands over the land
const DUST := 160.0
func rage(desert: bool) -> float:
	if not thunder: return 0.0
	match stage:
		LIGHT: return 0.35 * smoothstep(0.0, 0.5, through())
		FULL:
			if not desert: return 1.0
			return lerpf(1.0, 0.12, smoothstep(DUST, DUST + 60.0, length - timer))
	return 0.0

## a rainbow stands while the clouds break in front of a low sun and the last rain still falls. h: the sun's height
func rainbow(h: float) -> float:
	if stage != BREAK: return 0.0
	return smoothstep(0.0, 0.25, through()) * (1.0 - smoothstep(0.75, 1.0, through())) * smoothstep(0.04, 0.14, h) * (1.0 - smoothstep(0.52, 0.64, h))
