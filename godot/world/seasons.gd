class_name Seasons
extends RefCounted
## The year, the climate, and the paths of the sun and the moon (docs/design/SEASONS.md).
##
##   the calendar   six months of ten days. A season is a month and a half, and it is the other way round south of the
##                  equator
##   the climate    each place has a warmth of its own (WorldGen.warmth_at: 0 mild, below -0.5 frozen all year); the year
##                  swings it, wide near the poles and hardly at all near the equator. Below FREEZES water freezes and
##                  snow falls instead of rain
##   snow           lies where it has fallen while it was cold enough and stays until it's warmer. It isn't blocks: the
##                  shaders draw it (world/seasons.gdshaderinc) and the rules ask snow_at()
##   sun and moon   as they stand over a real, tilted world: long days in summer, the sun low in winter, none at all in a
##                  polar winter; the moon goes round once a month, full on the first
##
## Everything that can be is worked out from the day and the place and not remembered. Only how far the snow came is saved.

const MONTH := 10
const MONTHS: Array[String] = ["Thaw", "Bloom", "Highsun", "Harvest", "Leaffall", "Deepfrost"]
const YEAR := 60
const NAMES: Array[String] = ["Spring", "Summer", "Autumn", "Winter"]
const BEGINS := 7                        # a world begins on the eighth of Thaw: the snow is gone, and the summer to come
const LAG := 7.0                         # the warmest day comes this long after the longest

const HOME := 35.0                       # the latitude worlds begin at
const DEGREE := 100.0                    # blocks to a degree: the equator is 3,500 south, the north pole 5,500 north
const SUN_LIMIT := 72.0                  # (the sun is never quite as strange as at the pole itself)
const TILT := 23.5                       # how far the world leans
const FREEZES := -0.5
const SWING := 0.8                       # how far the year moves the warmth, at HOME and beyond
const LAPSE := 0.011                     # colder by this for each block above HIGH
const HIGH := 70.0

const SETTLES := 0.02                    # how fast falling snow brings the snow to where the cold is, in a second
const MELTS := 0.0005                    # and how fast it draws back

static var current: Seasons = null       # the open world's, for rules that ask about a place

var world: VoxelWorld
var from := BEGINS                       # the day of the year the world's first day was
var today := 1.0                         # the world's day and its hours as one number
var lat := HOME                          # where you are
var over := true                         # you are in the Overworld
var frost: Frost
var lies := [1.0, 1.0]                   # how far the snow came, north and south: as cold a year as this has left some

# ── the calendar ──
## the day of the year, 0 .. 60 with its hours
func year_day(day := -1.0) -> float:
	return fposmod((today if day < 0.0 else day) - 1.0 + from, YEAR)

static func month_of(yd: float) -> int:
	return clampi(floori(yd / MONTH), 0, MONTHS.size() - 1)

static func season_of(yd: float, latitude := HOME) -> int:
	return (floori(yd / (YEAR / 4.0)) + (2 if latitude < 0.0 else 0)) % 4

func season() -> int:
	return season_of(year_day(), lat)

static func ordinal(n: int) -> String:
	if n in [1, 21]: return "%dst" % n
	if n in [2, 22]: return "%dnd" % n
	if n in [3, 23]: return "%drd" % n
	return "%dth" % n

## "Spring, the 8th of Thaw"; near the equator, where there are no seasons, "The 8th of Thaw"
func date() -> String:
	var yd := year_day()
	var the := "he %s of %s" % [ordinal(floori(yd) % MONTH + 1), MONTHS[month_of(yd)]]
	return "T" + the if swing(lat) < Almanac.SEASONLESS else "%s, t%s" % [NAMES[season_of(yd, lat)], the]

func year() -> int:
	return floori((today - 1.0 + from) / YEAR) + 1

# ── the climate ──
## worlds made before 1.3 are mild from end to end: their land was laid out without poles
static func latitude(z: float, gen: int) -> float:
	if gen < 4: return HOME
	return rad_to_deg(asin(sin(deg_to_rad(HOME - z / DEGREE))))      # (past a pole you come down the other side)

## what the latitude adds to a place's own warmth: nothing where worlds begin, a desert's worth at the equator
static func lat_warmth(latitude_: float) -> float:
	var c := cos(deg_to_rad(latitude_)) - cos(deg_to_rad(HOME))
	return c * (4.2 if c > 0.0 else 1.45)

## the year's swing here: 1 at HOME, a little more towards the poles, 0 at the equator
static func swing(latitude_: float) -> float:
	return clampf(absf(sin(deg_to_rad(latitude_))) / sin(deg_to_rad(HOME)), 0.0, 1.25)

## where the year stands for the north, -1 the coldest day .. 1 the warmest
static func signal_at(yd: float) -> float:
	return sin(TAU * (yd - LAG) / YEAR)

func felt(day := -1.0) -> float:
	return signal_at(year_day(day)) * (-1.0 if lat < 0.0 else 1.0)

## a place's warmth without the season, y taken into account
func warmth(x: float, y: float, z: float) -> float:
	return _own(x, z) - maxf(0.0, y - HIGH) * LAPSE

func _own(x: float, z: float) -> float:
	return world.gen.warmth_at(x, z) if world != null and world.gen != null else 0.0

func warmth_now(x: float, y: float, z: float) -> float:
	return warmth(x, y, z) + felt() * swing(lat) * SWING

## snow falls here and not rain, and water freezes
func freezing(x: float, y: float, z: float) -> bool:
	return over and warmth_now(x, y, z) < FREEZES

## below this warmth of its own a place lies under snow
func snow_line() -> float:
	return FREEZES - float(lies[0 if lat >= 0.0 else 1]) * swing(lat) * SWING

## how much snow lies in the open here, 0 .. 1 (whether it is in the open is for whoever asks to see)
func snow_at(x: float, y: float, z: float) -> float:
	return smoothstep(0.0, 0.16, snow_line() - warmth(x, y, z)) if over else 0.0

## water has frozen over: it takes a day or two longer than the air
func frozen(x: float, y: float, z: float) -> bool:
	return over and warmth(x, y, z) + felt(maxf(today - 1.5, 0.0)) * swing(lat) * SWING < FREEZES - 0.06

## how well things grow in the open, 0 (frozen) .. 1.25 (a warm summer)
func growth(x: float, y: float, z: float) -> float:
	if not over: return 1.0
	return clampf(remap(warmth_now(x, y, z), FREEZES, -0.1, 0.0, 1.0), 0.0, 1.25)

# ── what the leaves do ──
## where the year stands for leaves and grass, -1 .. 1, and 1 all year at the equator
func leaf_signal() -> float:
	return 1.0 - (1.0 - felt()) * minf(swing(lat), 1.0)

## 1 while the year grows colder, 0 while it grows warmer
func waning() -> float:
	var turn := cos(TAU * (year_day() - LAG) / YEAR) * (-1.0 if lat < 0.0 else 1.0)
	return smoothstep(0.12, -0.12, turn)

## how far the leaves have turned here, 0 green .. 1 all colours, and how many have fallen
func leaves(x: float, y: float, z: float) -> Vector2:
	var at := leaf_signal() + warmth(x, y, z) * 0.5
	return Vector2(smoothstep(0.25, -0.35, at) * waning(), smoothstep(-0.45, -0.8, at))

# ── the sun and the moon ──
## towards something in the sky: hour: its angle past its highest (radians), lean: how far north it stands (degrees)
static func on_sky(latitude_: float, hour: float, lean: float) -> Vector3:
	var f := deg_to_rad(latitude_)
	var d := deg_to_rad(lean)
	return Vector3(-cos(d) * sin(hour), sin(f) * sin(d) + cos(f) * cos(d) * cos(hour), sin(f) * cos(d) * cos(hour) - cos(f) * sin(d))

static func sun_lean(yd: float) -> float:
	return TILT * sin(TAU * yd / YEAR)

func _sky_lat() -> float:
	return clampf(lat, -SUN_LIMIT, SUN_LIMIT)

func sun_dir(time: float) -> Vector3:
	return on_sky(_sky_lat(), (time - 0.5) * TAU, sun_lean(year_day()))

## how far round its month the moon is, 0 new .. 0.5 full: full in the night of the first, new on the sixth
static func moon_age(yd: float) -> float:
	return fposmod((yd - 1.0) / MONTH + 0.5, 1.0)

## the moon rises later each day, from beside the sun to opposite it and back, and stands high when the sun is low
func moon_dir(time: float) -> Vector3:
	var yd := year_day()
	var a := moon_age(yd)
	return on_sky(_sky_lat(), (time - 0.5 - a) * TAU, TILT * sin(TAU * (yd / YEAR + a)) + 5.0 * sin(TAU * yd / 27.0))

## how much of the moon is lit, 0 .. 1
func moon_lit() -> float:
	return 0.5 - 0.5 * cos(TAU * moon_age(year_day()))

## towards the point the stars turn round
func star_pole() -> Vector3:
	var f := deg_to_rad(_sky_lat())
	return Vector3(0.0, sin(f), -cos(f))

## when the sun rises here today, 0 .. 0.5 (0.25 in spring and autumn); it sets as long before midnight
func sunrise() -> float:
	var c := -tan(deg_to_rad(_sky_lat())) * tan(deg_to_rad(sun_lean(year_day())))
	return 0.5 - acos(clampf(c, -1.0, 1.0)) / TAU

## the time by the sun: 0.25 whenever it rises, 0.75 when it sets (for habits: dusk, night)
func sun_time(time: float) -> float:
	var r := clampf(sunrise(), 0.06, 0.44)
	if time < r: return time / r * 0.25
	if time > 1.0 - r: return 1.0 - (1.0 - time) / r * 0.25
	return 0.25 + (time - r) / (1.0 - 2.0 * r) * 0.5

# ── as time goes by ──
func _init(w: VoxelWorld, info := {}) -> void:
	world = w
	current = self
	var day := int(info.get("day", 1))
	today = day + float(info.get("time", 0.3))
	var s = info.get("seasons", {})
	if s is Dictionary and s.has("from"):
		from = int(s.from)
		lies = [clampf(float(s.get("north", 1.0)), -1.0, 1.0), clampf(float(s.get("south", 1.0)), -1.0, 1.0)]
	else:                                # a new world, or one from before there were seasons: it is spring
		from = posmod(BEGINS - (day - 1), YEAR)
		settle()
	frost = Frost.new(w, self)

func to_dict() -> Dictionary:
	return {"from": from, "north": snappedf(lies[0], 0.001), "south": snappedf(lies[1], 0.001)}

func stop() -> void:
	if current == self: current = null
	RenderingServer.global_shader_parameter_set("season", Vector4(-99, 1, 0, 0))

## the snow as the last weeks must have left it
func settle() -> void:
	for i in 2:
		var s := signal_at(year_day()) * (1.0 if i == 0 else -1.0)
		var before := signal_at(year_day(today + YEAR - 2.0)) * (1.0 if i == 0 else -1.0)
		lies[i] = minf(s, before)

## time went by: falls: how hard it rains or snows
func step(dt: float, falls: float) -> void:
	for i in 2:
		var s := signal_at(year_day()) * (1.0 if i == 0 else -1.0)
		var l := float(lies[i])
		if s < l:
			if falls > 0.1: lies[i] = maxf(s, l - SETTLES * falls * dt)
		else:
			lies[i] = minf(s, l + MELTS * (1.0 + 2.0 * falls) * dt)

func move(day: float, eye: Vector3, overworld: bool) -> void:
	today = day
	over = overworld
	if world != null and overworld: lat = latitude(eye.z, world.gen_version)

# ── what the shaders are told ──
## a picture of the land's own warmth round you, a dot each 32 blocks, that goes round and round like Care's
const MAP := 64
const DOT := 32
var _img: Image
var _tex: ImageTexture
var _at := Vector2i(1 << 20, 0)
var _sent := Vector4(-1, -1, -1, -1)

func tell(eye: Vector3) -> void:
	var v := Vector4(snow_line(), leaf_signal(), waning(), 1.0) if over else Vector4(-99, 1, 0, 0)
	if (v - _sent).length() > 0.0015:
		_sent = v
		RenderingServer.global_shader_parameter_set("season", v)
	if over: draw_map(eye)

func draw_map(eye: Vector3) -> void:
	var c := Vector2i(floori(eye.x / DOT), floori(eye.z / DOT))
	if c == _at or world == null: return
	if _img == null: _img = Image.create(MAP, MAP, false, Image.FORMAT_RF)
	var fresh := maxi(absi(c.x - _at.x), absi(c.y - _at.y)) >= MAP / 2
	var h := MAP / 2
	for z in range(c.y - h, c.y + h):
		for x in range(c.x - h, c.x + h):
			if fresh or absi(x * 2 + 1 - _at.x * 2) > MAP or absi(z * 2 + 1 - _at.y * 2) > MAP:
				_img.set_pixel(posmod(x, MAP), posmod(z, MAP), Color(_own((x + 0.5) * DOT, (z + 0.5) * DOT), 0, 0))
	_at = c
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
		RenderingServer.global_shader_parameter_set("climate_map", _tex)
	else: _tex.update(_img)
