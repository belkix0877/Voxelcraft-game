class_name Rounds
extends RefCounted
## A villager's daily rounds: from their own door to where they're expected (a farmer to the field, the others to the
## nearest neighbour) and home again, always along the same line, so that after some days a village has the paths its
## people wore (world/trails.gd wears them in). Made and worn ground is easier going than grass, so the lines of several
## villagers run together where they can. Only by day, and not when the sky closes.

const PAUSE := Vector2(30, 70)           # seconds between one round and the next
const DAYLIGHT := 0.35
const NO_WAY := 200.0                    # and before looking again when there was none
const LOOKS := 40                        # places looked at in one go while finding the way
const FAR := 1600                        # and in all: beyond that there's no way

enum { REST, FIND, TO_DOOR, OUT, THERE, BACK }

var leg := REST
var wait := 0.0
var line: Array = []                     # from the door to the place: feet positions (Vector3i)
var _walk: Array = []
var _at := 0
var _left := 0.0                         # seconds to give up in
var _way: Way
var _no_field := false                   # a farmer who can't get to one calls on a neighbour

func _init() -> void:
	wait = randf_range(10.0, PAUSE.y)

func leave() -> void:
	if leg == REST: return
	leg = REST
	_way = null
	wait = randf_range(PAUSE.x, PAUSE.y)

## one step of it; false while there's no round on, or they're busy with the work they came for
func step(v, w, dt: float) -> bool:
	if leg == REST:
		wait -= dt
		if wait > 0.0 or v.work_t > 0.0: return false
		if line.is_empty():
			var ends := _ends(v, w)
			if ends.is_empty():
				wait = PAUSE.y
				return false
			_way = Way.new(ends[0], ends[1], int(ends[2]))
			leg = FIND
		else:
			_go_to_door(v)
	if _way != null:
		v.walking = false
		if not _way.look(w, LOOKS): return true
		var found := _way.found
		_way = null
		if found.is_empty():                 # no way there (or something was built across it)
			if leg == FIND:
				_no_field = not _no_field
				line = []
				leave()
				wait = NO_WAY
				return false
			line = []
			leave()
			return false
		if leg == FIND:
			line = found
			_go_to_door(v)
		else:
			_start(found)
		return true
	if leg == THERE:
		if v.work_t > 0.0: return false
		var home := line.duplicate()
		home.reverse()
		leg = BACK
		_start(home)
	return _follow(v, w, dt)

func _go_to_door(v) -> void:
	leg = TO_DOOR
	_way = Way.new(Vector3i((v.body.pos + Vector3(0, 0.1, 0)).floor()), line[0], 0)

func _start(way: Array) -> void:
	_walk = way
	_at = 0
	_left = way.size() * 1.5 + 8.0

func _follow(v, w, dt: float) -> bool:
	_left -= dt
	if _left <= 0.0:                         # something's in the way: next time they look for a new line
		line = []
		leave()
		return false
	var to := Vector2.ZERO
	while _at < _walk.size():
		var p: Vector3i = _walk[_at]
		to = Vector2(p.x + 0.5 - v.body.pos.x, p.z + 0.5 - v.body.pos.z)
		if to.length() > 0.35 and not (_at == _walk.size() - 1 and v.hold > 0.0 and to.length() < 1.2): break      # (or as near as they dare, beside water)
		_at += 1
	if _at < _walk.size():
		v.walking = true
		v.ai_t = maxf(v.ai_t, 0.3)
		v.target_yaw = atan2(to.x, to.y)
		v.set_state(Mob.State.WANDER)
		return true
	match leg:
		TO_DOOR:
			leg = OUT
			_start(line)
		OUT:
			leg = THERE
			v._start_work(w)
		_:
			leave()
	return false

## where the round begins and ends, [door, place, how near is near enough], or [] while that isn't known
func _ends(v, w) -> Array:
	if w.gen == null or w.gen.structures == null: return []
	var doors := []
	var mine = null
	for vil: Dictionary in w.gen.structures.villages_near(v.home.x - 1.0, v.home.y - 1.0, v.home.x + 1.0, v.home.y + 1.0, true):
		if String(vil.id) != v.village: continue
		for r: Dictionary in w.gen.structures.residents(vil):
			var p := Vector3i(floori(r.x), 0, floori(r.z))
			if not w.is_ready_at(p.x, p.z): continue
			p.y = Spawner.ground_y(w, p.x, p.z) + 1
			if int(r.vi) == v.vi: mine = p
			else: doors.append(p)
	if mine == null: return []
	if v.prof == "farmer" and not _no_field:
		var field = v._find_spot(w, Vector3(mine) + Vector3(0.5, 0, 0.5))
		if field != null: return [mine, Vector3i(field.floor()), 2]      # (its spot can lie in the second row)
	doors.sort_custom(func(a, b): return Vector3(a - mine).length_squared() < Vector3(b - mine).length_squared())
	return [mine, doors[0], 0] if not doors.is_empty() else []


## The easiest way from one place to another on foot, looked for a little at a time.
class Way:
	const SIDES := [Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(-1, 0, 0), Vector3i(0, 0, -1)]
	const ON_GRASS := 6                  # a step costs 10; so much more on grass, and to climb or come down a block
	const CLIMB := 8
	const SHORE := 12                    # beside water: they shy away from it, and are slow to get past

	var found: Array = []                # feet positions, both ends in it; empty when there's no way
	var _to: Vector3i
	var _near: int
	var _open := {}                      # cost and guess -> places
	var _f := 0
	var _cost := {}
	var _from := {}
	var _looked := 0

	func _init(from: Vector3i, to: Vector3i, near: int) -> void:
		_to = to
		_near = near
		_cost[from] = 0
		_f = _guess(from)
		_open[_f] = [from]

	func _guess(p: Vector3i) -> int:
		var dx := absi(p.x - _to.x)
		var dz := absi(p.z - _to.z)
		return maxi(0, 10 * maxi(dx, dz) + 4 * mini(dx, dz) - 14 * _near)

	static func stands(w, p: Vector3i) -> bool:
		var under: int = w.get_block(p.x, p.y - 1, p.z)
		var here: int = w.get_block(p.x, p.y, p.z)
		return under != Data.block_ids.FARMLAND and (Blocks.opaque[under] == 1 or under == Trails.PATH_BLOCK) \
			and Blocks.solid[here] == 0 and Blocks.model[here] != Blocks.M_LIQUID and Blocks.solid[w.get_block(p.x, p.y + 1, p.z)] == 0

	## looks at up to n more places; true when it's over, found or not
	func look(w, n: int) -> bool:
		while n > 0:
			while not _open.has(_f):
				if _open.is_empty(): return true
				_f += 1
			var p: Vector3i = _open[_f].pop_back()
			if _open[_f].is_empty(): _open.erase(_f)
			var g: int = _cost[p]
			if g + _guess(p) < _f: continue                  # reached more cheaply since
			if maxi(absi(p.x - _to.x), absi(p.z - _to.z)) <= _near and absi(p.y - _to.y) <= _near:
				found = [p]
				while _from.has(p):
					p = _from[p]
					found.push_front(p)
				return true
			n -= 1
			_looked += 1
			if _looked > FAR: return true
			var flat := []
			for d: Vector3i in SIDES:
				var q := p + d
				var level := stands(w, q)
				flat.append(level)
				if level: _reach(w, p, q, g + 10)
				elif stands(w, q + Vector3i.UP) and Blocks.solid[w.get_block(p.x, p.y + 2, p.z)] == 0: _reach(w, p, q + Vector3i.UP, g + 10 + CLIMB)
				elif stands(w, q + Vector3i.DOWN) and Blocks.solid[w.get_block(q.x, q.y + 1, q.z)] == 0 and Blocks.solid[w.get_block(q.x, q.y, q.z)] == 0: _reach(w, p, q + Vector3i.DOWN, g + 10 + CLIMB)
			for i in 4:                                      # across a corner only where both its sides are open
				var q: Vector3i = p + SIDES[i] + SIDES[(i + 1) % 4]
				if flat[i] and flat[(i + 1) % 4] and stands(w, q): _reach(w, p, q, g + 14)
		return false

	func _reach(w, p: Vector3i, q: Vector3i, g: int) -> void:
		if Trails._grass(w.get_block(q.x, q.y - 1, q.z)): g += ON_GRASS
		for d: Vector3i in SIDES:
			if Blocks.model[w.get_block(q.x + d.x, q.y - 1, q.z + d.z)] == Blocks.M_LIQUID:
				g += SHORE
				break
		if _cost.has(q) and int(_cost[q]) <= g: return
		_cost[q] = g
		_from[q] = p
		var f := g + _guess(q)
		if not _open.has(f): _open[f] = []
		_open[f].append(q)
