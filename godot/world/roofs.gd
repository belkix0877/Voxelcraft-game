class_name Roofs
extends RefCounted
## What of a house gives way under a falling tree (felling.gd): its roof, and nothing else of what anybody built. A roof is
## planks, logs, slabs, brick, stone that was worked, glass, wool or hay that somebody put there, with nothing on top of it
## and a room under it: free, dry, with a wall on three sides at least. Its rim belongs to it, eaves and all. A bridge, a
## jetty, a fence, a wall, a floor, an open platform isn't one, and over a bed it holds. In doubt it stands.

const WIDE := 14              # a wall further off than this isn't this room's
const RIM := 2                # so far out from over the room it's still the roof
const MOST := 12              # blocks, for one tree
const FORCE := 0.0065         # what a tree brings: its weight in logs times its speed there squared, in planks

## what each takes to break, in planks. What isn't here never breaks
static var STRENGTH := {}
static func strength(id: int) -> float:
	if STRENGTH.is_empty():
		var b := Data.block_ids
		var all := {}
		for k in ["PLANKS", "BIRCH_PLANKS", "PINE_PLANKS", "PLANK_SLAB"]: all[int(b[k])] = 1.0
		for k in ["LOG", "BIRCH_LOG", "PINE_LOG", "CHARWOOD"]: all[int(b[k])] = 1.6
		for k in ["GLASS", "SKYGLASS"]: all[int(b[k])] = 0.15
		for k in ["WOOL", "WOOL_RED", "WOOL_YELLOW", "WOOL_BLUE", "HAY"]: all[int(b[k])] = 0.4
		for k in ["COBBLE", "MOSSY_COBBLE", "COBBLE_SLAB", "STONEBRICK", "CRACKED_BRICK", "BRICKS", "BRICK_SLAB"]: all[int(b[k])] = 3.0
		for k in ["SANDSTONE", "SANDSTONE_SLAB"]: all[int(b[k])] = 2.0
		STRENGTH = all
	return float(STRENGTH.get(id, 0.0))

static func force(weighs: float, fast: float) -> float: return weighs * fast * fast * FORCE

var world: VoxelWorld
var trees: WildTrees
var _over := {}               # Vector3i -> is it over a room (asked once a blow)

func _init(w: VoxelWorld, t: WildTrees) -> void:
	world = w
	trees = t

func _id(p: Vector3i) -> int: return world.get_block(p.x, p.y, p.z)
func _free(p: Vector3i) -> bool: return Blocks.solid[_id(p)] == 0 and Blocks.model[_id(p)] != Blocks.M_LIQUID

## the wood came down on these, with so much force left (in planks). Which of the roof go: {Vector3i: true}, what was hit
## first, then what's round it as far as the force reaches. gone: what this tree has broken already
func blow(hit: Array[Vector3i], power: float, gone: Dictionary) -> Array[Vector3i]:
	_over.clear()
	var out: Array[Vector3i] = []
	var edge := hit.duplicate()
	var seen := {}
	while not edge.is_empty() and out.size() + gone.size() < MOST:
		var p: Vector3i = edge.pop_front()
		if seen.has(p): continue
		seen[p] = true
		if not is_roof(p, gone): continue
		var s := strength(_id(p))
		if s > power or _over_bed(p): continue
		power -= s
		out.append(p)
		for dy in [0, -1, 1]:                                  # (a gable goes up and down by steps)
			for d: Vector2i in Blocks.FACING_DIR: edge.append(p + Vector3i(d.x, dy, d.y))
	return out

func is_roof(p: Vector3i, gone := {}) -> bool:
	if not _made(p) or not _bare(p) or gone.has(p + Vector3i.UP): return false      # (what was under it is the wall, or the floor)
	if _over_room(p): return true
	for dy in [0, 1, -1]:
		var r := RIM if dy >= 0 else 1
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := p + Vector3i(dx, dy, dz)
				if gone.has(q) or _over_room(q): return true
	return false

## somebody sleeps under it: a bed below, or right beside that
func _over_bed(p: Vector3i) -> bool:
	var bedroll := int(Data.block_ids.BEDROLL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for k in range(1, WIDE):
				var id := world.get_block(p.x + dx, p.y - k, p.z + dz)
				if id == bedroll: return true
				if k > 2 and Blocks.solid[id] == 1: break      # (the roof itself may be thick there)
	return false

func _bare(p: Vector3i) -> bool: return Blocks.solid[_id(p + Vector3i.UP)] == 0

func _made(p: Vector3i) -> bool:
	var id := _id(p)
	return strength(id) > 0.0 and not (WildTrees.is_log(id) and trees._natural(p, id, {}))

func _over_room(p: Vector3i) -> bool:
	if not _over.has(p): _over[p] = _made(p) and _bare(p) and _room(p)
	return _over[p]

func _room(p: Vector3i) -> bool:
	var q := p + Vector3i.DOWN
	if _made(q): q.y -= 1                                      # (two thick)
	if not _free(q) or not _free(q + Vector3i.DOWN): return false
	var floor_ := q + Vector3i.DOWN
	while _free(floor_) and q.y - floor_.y < WIDE: floor_.y -= 1
	if Blocks.solid[_id(floor_)] == 0: return false            # water, or a long way down
	var open := 0
	for d: Vector2i in Blocks.FACING_DIR:
		var k := 1
		while k <= WIDE and Blocks.solid[world.get_block(q.x + d.x * k, q.y - 1, q.z + d.y * k)] == 0: k += 1
		if k > WIDE: open += 1
		if open > 1: return false
	return true
