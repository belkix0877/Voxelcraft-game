class_name TownWall
extends RefCounted
## Is there a wall round the middle of a village (docs/design/TOWNS.md)? It's found out the way a creature would: could anything
## walk in from outside and reach the well? We start at the well and go against its steps, so each place we come to is one it
## could come from: beside, a block lower (it jumps), up to FALL higher (it drops). Whatever stops that is a wall, be it stone,
## logs, a bramble hedge, a house or a cliff. A door is a gate: it stops them.
##
## A worker does the walking, on the blocks as they are when it's made. When it's done(), `closed` says whether it holds. If not,
## `gaps` are the fewest places that would close it, or empty when it's open on many sides. finish() waits for it.

const EDGE := 50                         # as far from the well as this is outside
const FALL := 3
const LEAST := 200                       # so many columns at least have to lie inside, the top of the wall among them
const MANY := 20                         # so many gaps are no gaps: there's no wall
const MIDDLE := 6.0
const TOP := 3                           # a place is looked for from so far above the last one to one below

var world: VoxelWorld
var mid := Vector2i.ZERO
var unsure := false                      # part of the village wasn't there to walk on: nothing is said
var closed := false
var gaps: Array[Vector3i] = []
var open_wide := false                   # there's a way out, and more of them than are worth counting
var inside := 0                          # columns of ground
var _places: Array[Vector3i] = []        # in the order they were come to
var _number := {}                        # place -> its index in _places
var _leads := []                         # for each place walked on from: the indices of those it leads to
var _outside := PackedByteArray()        # 1 for a place at the edge
var _middle := PackedByteArray()         # 1 for a place right round the well: nobody looks for gaps in there
var _at := 0
var _out := false
var _land := {}                          # chunk -> its blocks
var _blocks := PackedByteArray()
var _cx := 1 << 30
var _cz := 1 << 30
var _task := -1
static var _hedge := -1

func _init(w: VoxelWorld, x: int, z: int) -> void:
	world = w
	mid = Vector2i(x, z)
	for d: Vector2i in [Vector2i(4, 0), Vector2i(0, 4), Vector2i(-4, 0), Vector2i(0, -4)]:
		var y := Spawner.ground_y(w, x + d.x, z + d.y) + 1 if w.is_ready_at(x + d.x, z + d.y) else 0
		if y > 1: _come(Vector3i(x + d.x, y, z + d.y))
	unsure = _places.is_empty()
	if unsure: return
	stops(0)
	for cz in range((z - EDGE - 1) >> 4, ((z + EDGE + 1) >> 4) + 1):
		for cx in range((x - EDGE - 1) >> 4, ((x + EDGE + 1) >> 4) + 1):
			var c: Chunk = w.chunks.get(Vector2i(cx, cz))
			if c != null and c.stage == Chunk.Stage.READY: _land[Vector2i(cx, cz)] = c.blocks
	_task = WorkerThreadPool.add_task(_walk, false, "round a village's wall")

func _column(x: int, z: int) -> bool:
	if x >> 4 != _cx or z >> 4 != _cz:
		_cx = x >> 4
		_cz = z >> 4
		_blocks = _land.get(Vector2i(_cx, _cz), PackedByteArray())
	return not _blocks.is_empty()

## nothing gets through here: 0 it does, 1 it doesn't, 2 it doesn't and can be stood on
static func stops(id: int) -> int:
	if _hedge < 0: _hedge = int(Data.block_ids.get("BRAMBLE_HEDGE", 0))
	if Blocks.shape[id] == Blocks.S_DOOR or id == _hedge: return 1
	return 2 if Blocks.solid[id] == 1 else 0

func _come(p: Vector3i) -> int:
	if _number.has(p): return _number[p]
	var n := _places.size()
	_number[p] = n
	_places.append(p)
	var d := Vector2(p.x - mid.x, p.z - mid.y).length()
	var far := d >= EDGE
	_outside.append(1 if far else 0)
	_middle.append(1 if d <= MIDDLE else 0)
	_out = _out or far
	return n

func _walk() -> void:
	while _at < _places.size():
		var p := _places[_at]
		var to := PackedInt32Array()
		if _outside[_at] == 0:
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				if not _step(p, d, to):
					unsure = true
					return
		_leads.append(to)
		_at += 1
	var columns := {}
	for p in _places: columns[Vector2i(p.x, p.z)] = true
	inside = columns.size()
	closed = not _out and inside >= LEAST
	if _out: _find_gaps()

## where something that comes to p from this side would have stood; false when that isn't loaded
func _step(p: Vector3i, d: Vector2i, to: PackedInt32Array) -> bool:
	# (how far up it's free over p: what drops in comes down there)
	if not _column(p.x, p.z): return false
	var c := (p.x & 15) + (p.z & 15) * 16
	var free := 0
	while free <= TOP + 1 and p.y + free < Blocks.CH and stops(_blocks[c + (p.y + free) * 256]) == 0: free += 1
	var x := p.x + d.x
	var z := p.z + d.y
	if not _column(x, z): return false
	c = (x & 15) + (z & 15) * 16
	var b := _blocks
	for up in range(-1, TOP + 1):
		var y := p.y + up
		if y < 1 or y + 2 >= Blocks.CH: continue
		if stops(b[c + y * 256]) != 0 or stops(b[c + (y + 1) * 256]) != 0: continue          # (no room to stand)
		if up < 0 and stops(b[c + (y + 2) * 256]) != 0: continue                              # (nor to jump)
		if up > 0 and free < up + 2: continue
		if Blocks.is_liquid(b[c + (y + 1) * 256]): continue                                    # (they swim on top)
		var under := b[c + (y - 1) * 256]
		if stops(under) != 2 and not (Blocks.is_liquid(b[c + y * 256]) or Blocks.is_liquid(under)): continue
		to.append(_come(Vector3i(x, y, z)))
	return true

func done() -> bool:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task): finish()
	return _task < 0

func finish() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1

## The fewest places that part the well from the outside (Menger): as many ways in as there are that share no place, each found
## round the ones before it. What can still be reached from the well then ends exactly at the gaps.
func _find_gaps() -> void:
	var n := _places.size()
	var next := PackedInt32Array()           # along the ways found: where each place leads on to, and where it was come from
	var prev := PackedInt32Array()
	next.resize(n)
	prev.resize(n)
	next.fill(-1)
	prev.fill(-1)
	var from := PackedInt32Array()           # 2 * place: come to it; 2 * place + 1: go on from it
	from.resize(n * 2)
	for way in MANY + 1:
		from.fill(-2)
		var line := PackedInt32Array()
		for i in n:
			if _middle[i] == 0: continue
			from[i * 2 + 1] = -1
			line.append(i * 2 + 1)
		var end := -1
		var i := 0
		while i < line.size() and end < 0:
			var at := line[i]
			i += 1
			var v := at >> 1
			if at & 1 == 0:
				if prev[v] == -1:                     # nobody's: go on
					if from[at + 1] == -2:
						from[at + 1] = at
						line.append(at + 1)
				elif from[prev[v] * 2 + 1] == -2:     # on another way: back along it, to turn off sooner
					from[prev[v] * 2 + 1] = at
					line.append(prev[v] * 2 + 1)
			else:
				if _outside[v] == 1:
					end = at
					break
				if prev[v] != -1 and from[at - 1] == -2:
					from[at - 1] = at
					line.append(at - 1)
				for w: int in _leads[v] if v < _leads.size() else PackedInt32Array():
					if _middle[w] == 1 or w == next[v] or from[w * 2] != -2: continue
					from[w * 2] = at
					line.append(w * 2)
		if end < 0:
			for v in n:
				if from[v * 2] == -2 or from[v * 2 + 1] != -2: continue
				var at := v                            # (the narrowest place just there: not in front of the gap, in it)
				var on := next[v]
				for k in 2:
					if on < 0 or on >= _leads.size() or at >= _leads.size(): break
					if _wide(on) < _wide(at): at = on
					on = next[on]
				gaps.append(_places[at])
			return
		if way == MANY:
			open_wide = true
			return
		# along the new way: where it went back along an old one, the two change over
		var steps := []
		while end >= 0:
			steps.append(end)
			end = from[end]
		steps.reverse()
		var undo := []
		var lay := []
		for k in range(1, steps.size()):
			var a: int = steps[k - 1]
			var b: int = steps[k]
			if a >> 1 == b >> 1: continue
			if a & 1 == 1: lay.append([a >> 1, b >> 1])
			else: undo.append([b >> 1, a >> 1])
		for e: Array in undo:
			if next[e[0]] == e[1]: next[e[0]] = -1
			if prev[e[1]] == e[0]: prev[e[1]] = -1
		for e: Array in lay:
			next[e[0]] = e[1]
			prev[e[1]] = e[0]

## how many ways there are on from a place, on the level (what stands on the wall itself beside a gap doesn't count)
func _wide(v: int) -> int:
	var n := 0
	for w: int in _leads[v]: n += int(absi(_places[w].y - _places[v].y) <= 1)
	return n

## in words, for the Journal: "a gap to the north, 18 blocks from the well"
func where() -> String:
	if gaps.is_empty(): return ""
	return place(gaps[0], mid) if gaps.size() == 1 else "%s, and %d more" % [place(gaps[0], mid), gaps.size() - 1]

static func place(p: Vector3i, m: Vector2i) -> String:
	var d := Vector2(p.x - m.x, p.z - m.y)
	return "a gap to the %s, %d blocks from the well" % [Barrows.direction_word(d.x, d.y), roundi(d.length())]
