class_name Almanac
extends Node
## Says what the year is doing, once each time: a season that begins, and the first snow you stand in (noted in the
## Journal). main.gd owns one while a world is open. Nothing is said for a season you walk into by crossing the equator
## or one you load into, and near the equator, where there are none, nothing at all. It also says when you walk over the
## equator or a polar circle, and tells the Journal what you do with the year ("year": over the ice, under the midnight sun).

const LOOKS := 1.0               # seconds between looks
const TURNS: Array[String] = [
	"Spring is here. The snow goes, and the fields wake up.",
	"Summer is here. The days are long, and crops grow fastest now.",
	"Autumn is here, and the harvest is at its richest. Fill your chests before the frost.",
	"Winter is here. While it freezes, crops only grow under a roof with light.",
]
# past a polar circle nobody sows: there it's the light that turns
const POLAR_TURNS: Array[String] = [
	"Spring is here, and the light is coming back.",
	"Summer is here, and with it the nights when the sun never sets.",
	"Autumn is here. The light is going, and the long cold comes after it.",
	"Winter is here, and with it the days when the sun never comes up.",
]
const SEASONLESS := 0.3          # where the year swings less than this there are no seasons to speak of

var seasons: Seasons
var player: Player
var _season := -1
var _north := true
var _t := 0.0
var _was := Vector3.INF          # where you were at the last look
var _half := 0                   # which half of the globe: 1 north, -1 south
var _polar := -1                 # past a polar circle: 0 no, 1 yes
var _told_polar := false
var _ice := false
var _over_ice := 0.0
const STRIDE := 25.0             # further than this in a second is no walk
const EDGE := 0.3                # degrees past a line until you are over it (so that a walk along it stays quiet)

func setup(s: Seasons, p: Player) -> void:
	name = "Almanac"
	seasons = s
	player = p

func _process(dt: float) -> void:
	if seasons == null or player == null or not Game.simulating(): return
	_t -= dt
	if _t > 0.0: return
	_t = LOOKS
	look()

func look() -> void:
	if not seasons.over: return
	var now := seasons.season()
	var north := seasons.lat >= 0.0
	if now != _season:
		if _season >= 0 and north == _north and Seasons.swing(seasons.lat) >= SEASONLESS:
			Events.emit_event("toast", {"text": (POLAR_TURNS if absf(seasons.lat) > Globe.CIRCLE else TURNS)[now]})
		_season = now
		_north = north
	var p := player.position
	# (standing on it: high in the air it's cold enough on a summer day too, and this is only ever told once)
	if player.on_ground and seasons.snow_at(p.x, p.y, p.z) > 0.5 and MobLight.open_sky(player.world, floori(p.x), floori(p.y + 1.0), floori(p.z)):
		Events.emit_event("sky_sign", {"sign": "first_snow"})
	_crossings(p)
	_on_ice(p)
	if midnight_sun() and player.world != null and MobLight.open_sky(player.world, floori(p.x), floori(p.y + 1.0), floori(p.z)):
		Events.emit_event("year", {"what": "midnight_sun"})
	_was = p

## it's the middle of the night and the sun is up
func midnight_sun() -> bool:
	var h := fposmod(seasons.today, 1.0)
	return (h < 0.04 or h > 0.96) and seasons.sun_dir(h).y > 0.02

func _crossings(p: Vector3) -> void:
	if not Globe.known(): return
	var walked := _was.distance_to(p) < STRIDE
	var half := _half if absf(seasons.lat) < EDGE else signi(roundi(signf(seasons.lat)))
	if half != _half:
		if _half != 0 and walked:
			Events.emit_event("toast", {"text": "You've crossed the equator. There's no winter here. Further on there is, and it comes when it's summer where you were."})
			Events.emit_event("year", {"what": "equator"})
		_half = half
	var past := absf(seasons.lat) - Globe.CIRCLE
	var polar := _polar if _polar >= 0 and absf(past) < EDGE else int(past > 0.0)
	if polar != _polar:
		if polar == 1 and _polar == 0 and walked and not _told_polar:
			_told_polar = true
			Events.emit_event("toast", {"text": "You've crossed the polar circle. There are summer nights here when the sun never sets, and winter days when it never rises."})
		_polar = polar

## how far you walk over water that has frozen
func _on_ice(p: Vector3) -> void:
	if player.world == null or not player.on_ground: return
	var at := Vector3i(floori(p.x), floori(p.y - 0.2), floori(p.z))
	var ice := player.world.get_block(at.x, at.y, at.z) == Blocks.ICE \
		and (player.world.get_meta_at(at.x, at.y, at.z) == Frost.MARK or player.world.get_block(at.x, at.y - 1, at.z) == Blocks.WATER)
	var far := Vector2(p.x - _was.x, p.z - _was.z).length()
	if ice and _ice and far < STRIDE:
		_over_ice += far
		if _over_ice >= 1.0:
			Events.emit_event("year", {"what": "ice", "count": floori(_over_ice)})
			_over_ice -= floorf(_over_ice)
	_ice = ice
