class_name Indoors
extends RefCounted
## A villager goes home when it snows hard: to their own doorstep the way they walk their rounds, opens the door, shuts it
## behind them, and stays by the fire until it eases. No house, or no way to it: then under the nearest roof (Mob.seek_cover).

enum { OUT, FIND, WALK, ENTER, IN, LEAVE }

const LOOKS := 40
const AGAIN := 40.0                      # seconds before trying again when they couldn't get in
const STEP := 0.55                       # how high they step (Mob.setup)...
const SILL := 0.15                       # ...and in a doorway, where there's no headroom for more than its sill
const CALM := 5.0                        # and how long it has to have eased before they come out

var leg := OUT
var wait := 0.0
var house := {}                          # {step, door, room: Vector3i}
var _walk: Array = []
var _at := 0
var _left := 0.0
var _lane := Vector3.ZERO                 # the open door takes up one side of the doorway: so far to the other they walk
var _way: Rounds.Way
var _woke := true                        # not looked yet whether they were at home as the world was opened

## true while it's what they are doing
func step(v, w, dt: float) -> bool:
	match leg:
		OUT:
			if _woke:
				_woke = false
				house = _home(v, w)
				if not house.is_empty() and v.body.pos.distance_to(_mid(house.room)) < 1.2:
					leg = IN
					wait = CALM
					return true
			wait -= dt
			if wait > 0.0 or not YearLife.snows(v.body.pos): return false
			house = _home(v, w)
			if house.is_empty(): return _give_up()
			_way = Rounds.Way.new(Vector3i((v.body.pos + Vector3(0, 0.1, 0)).floor()), house.step, 0)
			leg = FIND
		FIND:
			v.walking = false
			if not _way.look(w, LOOKS): return true
			var found := _way.found
			_way = null
			if found.is_empty(): return _give_up()
			_go(found, WALK)
		WALK, ENTER, LEAVE:
			_left -= dt
			if _left <= 0.0:
				v.body.step_height = STEP
				return _give_up()
			v.body.step_height = STEP if leg == WALK else SILL
			if _follow(v): return true
			v.body.step_height = STEP
			if leg == WALK:
				open(w, house.door, true)
				_lane = _gap(v)
				_go([house.step, house.door, house.room], ENTER)
			elif leg == ENTER:
				open(w, house.door, false)
				leg = IN
				wait = CALM
			else:
				open(w, house.door, false)
				leg = OUT
				wait = 0.0
				return false
		IN:
			v.walking = false
			v.set_state(Mob.State.IDLE)
			if v.body.pos.distance_to(_mid(house.room)) > 3.0: return _give_up()     # (frightened out of it)
			if v.ai_t <= 0.0:
				v.ai_t = 3.0 + randf() * 5.0
				v.target_yaw = randf() * TAU
			wait = CALM if YearLife.snows(v.body.pos, YearLife.EASES) else wait - dt
			if wait <= 0.0:
				open(w, house.door, true)
				_lane = _gap(v)
				_go([house.room, house.door, house.step], LEAVE)
	return true

## frightened: whatever they were at
func leave(v) -> void:
	if leg == OUT: return
	v.body.step_height = STEP
	_give_up()

func _give_up() -> bool:
	leg = OUT
	wait = AGAIN
	_way = null
	return false

func _go(way: Array, to: int) -> void:
	leg = to
	_walk = way
	_at = 0
	_left = way.size() * 1.5 + 6.0

static func _mid(p: Vector3i) -> Vector3:
	return Vector3(p) + Vector3(0.5, 0, 0.5)

func _gap(v) -> Vector3:
	var in_: Vector3 = Vector3(house.room - house.door).normalized()
	var side := Vector3(in_.z, 0, -in_.x) * 0.1
	return -side if v.body.blocked_at(_mid(house.door) + side) else side

func _follow(v) -> bool:
	while _at < _walk.size():
		var to: Vector3 = _mid(_walk[_at]) - v.body.pos + (_lane if leg != WALK else Vector3.ZERO)
		if Vector2(to.x, to.z).length() > (0.35 if leg == WALK else 0.15):
			v.walking = true
			v.ai_t = maxf(v.ai_t, 0.3)
			v.target_yaw = atan2(to.x, to.z)
			v.set_state(Mob.State.WANDER)
			return true
		_at += 1
	return false

## both halves of a door, if there is still one
static func open(w, p: Vector3i, wide: bool) -> void:
	var turned := false
	for y in [p.y, p.y + 1]:
		if w.get_block(p.x, y, p.z) != Blocks.DOOR: continue
		var m: int = w.get_meta_at(p.x, y, p.z)
		if bool(m & Blocks.DOOR_OPEN) == wide: continue
		w.set_meta_at(p.x, y, p.z, (m & ~Blocks.DOOR_OPEN) | (Blocks.DOOR_OPEN if wide else 0))
		turned = true
	if turned: Events.emit_event("sfx", {"name": "door", "open": wide, "pos": Vector3(p) + Vector3(0.5, 1.0, 0.5)})

## their own house, if it still stands as it was built: the doorstep, the door and a free place inside
static func _home(v, w) -> Dictionary:
	if w == null or w.gen == null or w.gen.structures == null: return {}
	for vil: Dictionary in w.gen.structures.villages_near(v.home.x - 1.0, v.home.y - 1.0, v.home.x + 1.0, v.home.y + 1.0, true):
		if String(vil.id) != v.village: continue
		for p: Dictionary in vil.pieces:
			if int(p.i) != v.vi or not p.type in ["house", "bighouse", "smithy"]: continue
			var wide: int = Structures.PIECES[p.type].x >> 1
			var at := []
			for lz in [-2, 0, 2]:
				var q := Structures.rot(p, wide, lz)
				if not w.is_ready_at(q.x, q.y): return {}
				at.append(Vector3i(q.x, int(p.y) + 1, q.y))
			at[0].y = Spawner.ground_y(w, at[0].x, at[0].z) + 1
			if not Rounds.Way.stands(w, at[2]) or not Cover.covered(w, _mid(at[2])): return {}
			return {"step": at[0], "door": at[1], "room": at[2]}
	return {}
