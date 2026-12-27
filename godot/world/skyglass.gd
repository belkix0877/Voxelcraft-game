class_name Skyglass
extends RefCounted
## The polar winter's lights and what they leave (docs/design/POLES.md). While the sun stays down for days, slow bands of
## light go over the sky (world/sky.gdshader draws them, lights() says how bright). Where they stand over you they turn a
## little of the ground to glass: panes set in the snow and the ice that glow. The first day with a sun melts what nobody took.
##
## A pane on the ground is the block itself with what it was in its meta, so that it can be that again. One you put down has
## 0 there and stays for good; it gives its whole light, one on the ground only FAINT. Panes come only near the player, a few each time and so many a day.

const SNOW := 1                    # a pane's meta: what it was
const GRASS := 2
const ICE := 3
const FAINT := 4                   # (Blocks.light_of)
const BRIGHT := 0.35               # the lights must be this bright over you
const EVERY := Vector2(14.0, 34.0) # seconds between two places they touch
const NEAR := 9.0
const FAR := 38.0
const A_DAY := 14                  # panes in one day
const MOST := 90                   # and lying about at one time in the land that's loaded
const KEPT := 1500                 # remembered in all; beyond that the oldest are forgotten and stay glass
const MELTS := 3                   # at a time

var world: VoxelWorld
var seasons: Seasons
var player: Player
var panes := {}                    # Vector3i -> true: the ones nobody took yet
var _day := -1
var _made := 0
var _wait := 6.0
var _t := 0.0

func _init(w: VoxelWorld, s: Seasons, p: Player, saved = null) -> void:
	world = w
	seasons = s
	player = p
	if not saved is Dictionary: return
	_day = int(saved.get("day", -1))
	_made = int(saved.get("made", 0))
	var l := WorldSave.unpack(saved.get("panes", []))
	for i in range(0, l.size() - 2, 3): panes[Vector3i(int(l[i]), int(l[i + 1]), int(l[i + 2]))] = true

func to_dict() -> Dictionary:
	var l := []
	for p: Vector3i in panes: l.append_array([p.x, p.y, p.z])
	return {"day": _day, "made": _made, "panes": WorldSave.pack(l)}

## how high the sun comes at noon today, as the sine of its height: below 0 it doesn't rise
static func noon(s: Seasons) -> float:
	return s.sun_dir(0.5).y

## how bright the lights are now, 0 .. 1. clear: 1 under an open sky, 0 when it's closed
static func lights(s: Seasons, time: float, clear: float) -> float:
	if s == null or not s.over or s.world == null or s.world.gen_version < 4: return 0.0
	var up := noon(s)
	if up >= 0.0 or clear <= 0.0: return 0.0
	# they come and go, some four times a day, and never quite alike
	var at := s.today * TAU
	var comes := smoothstep(-0.7, 0.8, sin(at * 3.0) + 0.6 * sin(at * 5.3 + 1.0) + 0.3 * sin(at * 0.41))
	return smoothstep(0.0, -0.04, up) * comes * lerpf(0.25, 1.0, smoothstep(-0.05, -0.4, s.sun_dir(time).y)) * clear

func update(dt: float, bright: float) -> void:
	if not seasons.over: return
	_t -= dt
	if _t <= 0.0:
		_t = 0.5
		if not panes.is_empty() and noon(seasons) > 0.0: _melt()
	if bright < BRIGHT: return
	_wait -= dt
	if _wait > 0.0: return
	_wait = randf_range(EVERY.x, EVERY.y)
	var day := floori(seasons.today)
	if day != _day:
		_day = day
		_made = 0
	if _made < A_DAY and _lying() < MOST: touch(player.position)

## how many lie about here. What somebody took is forgotten, and what you left behind far away doesn't count, or the
## lights would never leave you another one
func _lying() -> int:
	var n := 0
	for p: Vector3i in panes.keys():
		if not world.is_ready_at(p.x, p.z): continue
		if world.get_block(p.x, p.y, p.z) == Blocks.SKYGLASS and world.get_meta_at(p.x, p.y, p.z) != 0: n += 1
		else: panes.erase(p)
	for p: Vector3i in panes.keys().slice(0, maxi(0, panes.size() - KEPT)): panes.erase(p)
	return n

## the lights touch the ground somewhere about: a short line of panes. Returns how many
func touch(about: Vector3) -> int:
	for look in 6:
		var a := randf() * TAU
		var at := Vector2(about.x, about.z) + Vector2.from_angle(a) * randf_range(NEAR, FAR)
		# (they lie along the bands, which go from east to west)
		var way := Vector2.from_angle(randf_range(-0.5, 0.5)) * 1.5
		var n := 0
		for i in randi_range(3, 5):
			if _made + n >= A_DAY: break
			var q := at + way * i + Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6))
			if set_pane(Lightning.top(world, floori(q.x), floori(q.y))): n += 1
		if n == 0: continue
		_made += n
		Events.emit_event("sfx", {"name": "chime", "pos": Vector3(at.x, about.y, at.y), "pitch": 0.55, "vol": 0.35})
		return n
	return 0

## what the lights can turn to glass, as a pane's meta; 0: they leave it alone
static func _was(id: int, meta: int) -> int:
	if id == Blocks.SNOW_GRASS: return SNOW
	if id == Blocks.GRASS: return GRASS
	return ICE if id == Blocks.ICE and meta == 0 else 0          # (winter's own ice melts by itself: world/frost.gd)

func set_pane(p: Vector3i) -> bool:
	if p.y < 1 or world.get_block(p.x, p.y + 1, p.z) != Blocks.AIR: return false
	var was := _was(world.get_block(p.x, p.y, p.z), world.get_meta_at(p.x, p.y, p.z))
	if was == 0 or (was == GRASS and seasons.snow_at(p.x, p.y, p.z) < 0.5): return false
	if not world.set_block(p.x, p.y, p.z, Blocks.SKYGLASS, was): return false
	panes[p] = true
	return true

## the sun is back: a few at a time go where the land is there to see it, and the others when you come by
func _melt() -> void:
	var n := 0
	for p: Vector3i in panes.keys():
		if not world.is_ready_at(p.x, p.z): continue
		var was := world.get_meta_at(p.x, p.y, p.z) if world.get_block(p.x, p.y, p.z) == Blocks.SKYGLASS else 0
		panes.erase(p)
		if was == 0: continue                          # (somebody took it)
		world.set_block(p.x, p.y, p.z, [0, Blocks.SNOW_GRASS, Blocks.GRASS, Blocks.ICE][clampi(was, 1, 3)])
		n += 1
		if n >= MELTS: return
