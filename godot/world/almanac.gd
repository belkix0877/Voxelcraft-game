class_name Almanac
extends Node
## Says what the year is doing, once each time: a season that begins, and the first snow you stand in (noted in the
## Journal). main.gd owns one while a world is open. Nothing is said for a season you walk into by crossing the equator
## or one you load into, and near the equator, where there are none, nothing at all.

const LOOKS := 1.0               # seconds between looks
const TURNS: Array[String] = [
	"Spring is here. The snow goes, and the fields wake up.",
	"Summer is here. The days are long, and crops grow fastest now.",
	"Autumn is here, and the harvest is at its richest. Fill your chests before the frost.",
	"Winter is here. While it freezes, crops only grow under a roof with light.",
]
const SEASONLESS := 0.3          # where the year swings less than this there are no seasons to speak of

var seasons: Seasons
var player: Player
var _season := -1
var _north := true
var _t := 0.0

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
			Events.emit_event("toast", {"text": TURNS[now]})
		_season = now
		_north = north
	var p := player.position
	if seasons.snow_at(p.x, p.y, p.z) > 0.5 and MobLight.open_sky(player.world, floori(p.x), floori(p.y + 1.0), floori(p.z)):
		Events.emit_event("sky_sign", {"sign": "first_snow"})
