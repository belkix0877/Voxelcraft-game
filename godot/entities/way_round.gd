class_name WayRound
extends RefCounted
## A way on foot for one body, block by block, round what stands between it and where it wants to be. Only named beasts ask (all
## other creatures go straight at you), and only once they are held up. It goes one block up or up to DROP down at a time, never
## through lava and never into a tree. A search of all MOST places takes 15 ms or more, so it is done a few places at a time.

const MOST := 260
const DROP := 4
const WADE := 3                  # a step through water counts as so many
const SIDES: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

var body: VoxelBody
var way := PackedVector3Array()   # once go_on() says it's done: the places to walk to, one after another (feet, the middle of a
                                  # block). If it can't be reached, or is too far for one search, the way to the nearest place to
                                  # it, if that is any nearer than where it began; empty: none
var _from: Vector3i
var _goal: Vector3i
var _best: Vector3i
var _came := {}
var _spent := {}
var _open := {}                   # place -> what the way through it costs at best
var _seen := 0

func _init(b: VoxelBody, to: Vector3) -> void:
	body = b
	_from = Vector3i(floori(b.pos.x), roundi(b.pos.y), floori(b.pos.z))
	_goal = Vector3i(to.floor())
	_best = _from
	_came[_from] = _from
	_spent[_from] = 0
	_open[_from] = _left(_from, _goal)

## looks at so many more places (a few a tick, so that nobody feels it); true: done
func go_on(places := MOST) -> bool:
	for i in places:
		if _open.is_empty() or _seen >= MOST: return _done()
		var here := _from
		var least := 1 << 30
		for p: Vector3i in _open:
			if _open[p] < least:
				least = _open[p]
				here = p
		_open.erase(here)
		_seen += 1
		if _left(here, _goal) < _left(_best, _goal): _best = here
		if _left(here, _goal) <= 1: return _done()
		for side in SIDES:
			var next := _step(body, here, side)
			if next == Vector3i.MAX: continue
			var cost: int = _spent[here] + (WADE if Blocks.model[body.world.get_block(next.x, next.y, next.z)] == Blocks.M_LIQUID else 1)
			if cost >= int(_spent.get(next, 1 << 30)): continue
			_spent[next] = cost
			_came[next] = here
			_open[next] = cost + _left(next, _goal)
	return false

func _done() -> bool:
	if _left(_best, _goal) < _left(_from, _goal):
		var at := _best
		while at != _from:
			way.append(_middle(at))
			at = _came[at]
		way.reverse()
	return true

static func _left(a: Vector3i, b: Vector3i) -> int:
	return absi(a.x - b.x) + absi(a.z - b.z) + absi(a.y - b.y)

static func _middle(p: Vector3i) -> Vector3:
	return Vector3(p.x + 0.5, p.y, p.z + 0.5)

## where one step that way takes it, or MAX
static func _step(body: VoxelBody, here: Vector3i, side: Vector3i) -> Vector3i:
	var w: VoxelWorld = body.world
	const A_BIT := Vector3(0, 0.02, 0)
	var next := here + side
	if body.blocked_at(_middle(next) + A_BIT):
		next.y += 1
		if body.blocked_at(_middle(here) + Vector3(0, 1.02, 0)) or body.blocked_at(_middle(next) + A_BIT): return Vector3i.MAX
	for i in DROP + 1:
		var at := w.get_block(next.x, next.y, next.z)
		if at == Blocks.LAVA: return Vector3i.MAX
		if Blocks.model[at] == Blocks.M_LIQUID: return next
		if body.blocked_at(_middle(next) - A_BIT):
			return Vector3i.MAX if Items.is_leaves(w.get_block(next.x, next.y - 1, next.z)) else next
		next.y -= 1
	return Vector3i.MAX
