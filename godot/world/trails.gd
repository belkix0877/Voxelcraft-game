class_name Trails
extends RefCounted
## Paths that wear in. Where someone walks the same way more than ten times, the grass gives out and the ground sinks a
## little (the path block). Keep walking there and it widens, a block to the left or the right. Leave it alone for some
## days and grass takes it back. Only what feet have worn heals: paths you lay yourself, and the villages' own, stay.
## Villagers wear the ground as you do. Animals and monsters wander, so they count for less, and they only ever wear trails
## one block wide with grass between them: a pen of sheep has its tracks, but it never goes bare.

const WORN := 10.0                       # more passes than this, the player's own number
const WIDEN := 20.0                      # and this many more for each block beside it
const FADE := 5.0                        # passes forgotten in a day
const REST := Vector2(3.0, 6.0)          # days unused until the grass is back: sooner here, later there
const LIGHT_FEET := 0.3
const MOST := 2500                       # places remembered

enum { TROD, PATH, EDGE }                # not yet a path; a path; a path's widened side, which doesn't widen further

var world: VoxelWorld
var spots := {}                          # Vector3i -> [passes, the day (with its hours) of the last one, state, the block it was]
var _t := 0.0
var _me := Vector3i(0, -1, 0)
var _seen := 0                           # how far the healing has looked through them
var _keys: Array = []

func _init(w: VoxelWorld, saved = []) -> void:
	world = w
	if saved is Array:
		for i in range(0, saved.size() - 6, 7):
			spots[Vector3i(int(saved[i]), int(saved[i + 1]), int(saved[i + 2]))] = [float(saved[i + 3]), float(saved[i + 4]), int(saved[i + 5]), int(saved[i + 6])]

## for the save: what is worn, and what is well on its way
func to_list() -> Array:
	var out := []
	for p: Vector3i in spots:
		var s: Array = spots[p]
		if int(s[2]) != TROD or float(s[0]) >= 3.0:
			out.append_array([p.x, p.y, p.z, snappedf(s[0], 0.1), snappedf(s[1], 0.01), s[2], s[3]])
	return out

static func _grass(id: int) -> bool:
	return id == Blocks.GRASS or id == Blocks.SNOW_GRASS

const PATH_BLOCK := 64

## a foot comes down on the block p, on its way along `way` (one of its sides). today: the day and its hours as one number
func tread(p: Vector3i, way: Vector2i, today: float, weight := 1.0) -> void:
	var id := world.get_block(p.x, p.y, p.z)
	var s = spots.get(p)
	if s == null:
		if not _grass(id) or spots.size() >= MOST: return
		var on := world.get_block(p.x, p.y + 1, p.z)
		if on != Blocks.AIR and on != Blocks.TALL_GRASS: return           # flowers and saplings are walked round
		s = [0.0, today, TROD, id]
		spots[p] = s
	elif id != (PATH_BLOCK if int(s[2]) != TROD else int(s[3])):
		spots.erase(p)                                                    # somebody dug it up or built on it
		return
	s[0] = maxf(0.0, float(s[0]) - FADE * maxf(0.0, today - float(s[1]))) + weight
	s[1] = today
	if weight < 1.0 and float(s[0]) > WORN and (int(s[2]) != TROD or _beside(p) > 1):
		s[0] = WORN
		return
	if int(s[2]) == TROD and float(s[0]) > WORN:
		_wear(p, s, PATH)
	elif int(s[2]) == PATH and float(s[0]) > WORN + WIDEN:
		s[0] = WORN
		_widen(p, way, today)

## how many of the eight blocks round this one are worn
func _beside(p: Vector3i) -> int:
	var n := 0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dz != 0) and world.get_block(p.x + dx, p.y, p.z + dz) == PATH_BLOCK: n += 1
	return n

func _wear(p: Vector3i, s: Array, state: int) -> void:
	if world.get_block(p.x, p.y + 1, p.z) == Blocks.TALL_GRASS:
		world.set_block(p.x, p.y + 1, p.z, Blocks.AIR)
	if world.set_block(p.x, p.y, p.z, PATH_BLOCK):
		s[0] = maxf(float(s[0]), WORN)
		s[2] = state

func _widen(p: Vector3i, way: Vector2i, today: float) -> void:
	var side := Vector3i(-way.y, 0, way.x) if way != Vector2i.ZERO else Vector3i(1, 0, 0)
	if randf() < 0.5: side = -side
	for q: Vector3i in [p + side, p - side]:
		var id := world.get_block(q.x, q.y, q.z)
		if not _grass(id): continue
		var on := world.get_block(q.x, q.y + 1, q.z)
		if on != Blocks.AIR and on != Blocks.TALL_GRASS: continue
		var s := [WORN, today, TROD, id]
		_wear(q, s, EDGE)
		if int(s[2]) == EDGE:
			spots[q] = s
			return

## who walks where. walkers: creatures (Mob); only in the Overworld
func update(dt: float, player: Player, walkers: Array, today: float) -> void:
	_t -= dt
	if _t > 0.0: return
	_t = 0.12
	if player != null and player.on_ground:
		var p := Vector3i((player.position + Vector3(0, -0.2, 0)).floor())
		if p != _me:
			tread(p, Vector2i(signi(p.x - _me.x), 0) if absi(p.x - _me.x) >= absi(p.z - _me.z) else Vector2i(0, signi(p.z - _me.z)), today)
			_me = p
	for m in walkers:
		if not m.body.on_ground or m.dead > 0.0: continue
		var p := Vector3i((m.body.pos + Vector3(0, -0.2, 0)).floor())
		if p != m.trod:
			var d: Vector3i = p - m.trod
			if absi(d.x) <= 1 and absi(d.z) <= 1:                         # (a step, not a creature just set down here)
				tread(p, Vector2i(d.x, 0) if d.x != 0 else Vector2i(0, d.z), today, 1.0 if m.type == "villager" else LIGHT_FEET)
			m.trod = p
	heal(today, 12)

## looks at the next n places: grass comes back where nobody has walked for some days, and what has faded is forgotten
func heal(today: float, n: int) -> void:
	for i in n:
		if _seen >= _keys.size():
			_keys = spots.keys()
			_seen = 0
			if _keys.is_empty(): return
		var p: Vector3i = _keys[_seen]
		_seen += 1
		var s = spots.get(p)
		if s == null: continue
		var idle := today - float(s[1])
		if int(s[2]) == TROD:
			if float(s[0]) - FADE * idle <= 0.0: spots.erase(p)
			continue
		if idle < lerpf(REST.x, REST.y, fposmod(hash(p) * 0.000731, 1.0)) or not world.is_ready_at(p.x, p.z): continue
		if world.get_block(p.x, p.y, p.z) == PATH_BLOCK and Blocks.opaque[world.get_block(p.x, p.y + 1, p.z)] == 0:
			world.set_block(p.x, p.y, p.z, int(s[3]))
		spots.erase(p)
