class_name WildTrees
extends RefCounted
## Which blocks are a tree, and which only look like one. NOTHING ANYBODY BUILT EVER FALLS (a roof under a
## falling tree breaks, that's all: roofs.gd): a log doesn't remember who put it
## there, so it isn't asked. The land is made from its seed, the same way every time, so WorldGen knows of every column
## whether a tree was made there and of which blocks; what grew from a sapling is written down as it grows. Only those
## blocks come down, only while they're still what they were, and only when nothing but nature touches them: with a plank, a
## ladder or somebody's log against it (a treehouse, a cabin's wall) a tree stands as it always did. In doubt it stands.

const CROWN := 0.5            # so much of its crown must still be there: a bare pole on an old stump is somebody's
const ALIKE := 0.92           # for a tree nobody wrote down (it grew before this was known): nearly every leaf,
const LOOSE := 3              # and hardly a leaf round it that isn't its own
const REACH := 5              # no tree has a branch that goes out further (test_felling sees to it)

var world: VoxelWorld
var grown := {}               # Vector3i (its lowest log) -> kind

func _init(w: VoxelWorld, saved = {}) -> void:
	world = w
	if saved is Array:
		for i in range(0, saved.size() - 3, 4): grown[Vector3i(int(saved[i]), int(saved[i + 1]), int(saved[i + 2]))] = int(saved[i + 3])

func to_list() -> Array:
	var out := []
	for p: Vector3i in grown: out.append_array([p.x, p.y, p.z, grown[p]])
	return out

func grew(p: Vector3i, kind: int) -> void:
	if _here(): grown[p] = kind

func _here() -> bool: return not (world.gen is SkyGen or world.gen is EmberGen)

static func is_log(id: int) -> bool: return id == Blocks.LOG or id == Blocks.BIRCH_LOG or id == Blocks.PINE_LOG

## the log at p has just been cut out of the world (id, meta: what it was). What comes down for it, or {}:
## {logs: {Vector3i: [id, meta]}, leaves: the same, torches: [Vector3i], trunk: how many logs of it are the trunk, base}
func cut(p: Vector3i, id: int, meta: int) -> Dictionary:
	if not is_log(id) or meta != 0 or not _here(): return {}
	if world.get_block(p.x, p.y + 1, p.z) != id: return {}
	var t := world.gen.tree_at(p.x, p.z)
	if not t.is_empty() and p.y > int(t[1]):
		var got := _piece(int(t[0]), int(t[1]), p, id, false)
		if not got.is_empty(): return got
	# not one of the land's: did it grow here?
	var low := p.y
	while low > p.y - 16 and world.get_block(p.x, low - 1, p.z) == id: low -= 1
	for y in range(low, p.y - 16, -1):
		if grown.has(Vector3i(p.x, y, p.z)): return _piece(int(grown[Vector3i(p.x, y, p.z)]), y - 1, p, id, false)
	for kind: int in ([WorldGen.T_BIRCH] if id == Blocks.BIRCH_LOG else [WorldGen.T_SPRUCE, WorldGen.T_TALL_SPRUCE] if id == Blocks.PINE_LOG else [WorldGen.T_OAK, WorldGen.T_BIG_OAK]):
		var got := _piece(kind, low - 1, p, id, true)
		if not got.is_empty(): return got
	return {}

func _is(q: Vector3i, c: Array) -> bool:
	return world.get_block(q.x, q.y, q.z) == int(c[0]) and world.get_meta_at(q.x, q.y, q.z) == int(c[1])

func _piece(kind: int, h: int, p: Vector3i, id: int, strict: bool) -> Dictionary:
	if h < 1: return {}
	var cells := world.gen.tree_cells(kind, p.x, h, p.z)
	if not cells.has(p) or int(cells[p][0]) != id or int(cells[p][1]) != 0: return {}
	# the trunk above the cut, and the branches that hang on it
	var logs := {}
	var q := p + Vector3i.UP
	while cells.has(q) and int(cells[q][0]) == id and int(cells[q][1]) == 0 and _is(q, cells[q]):
		logs[q] = cells[q]
		q.y += 1
	var trunk := logs.size()
	if trunk == 0 or (strict and cells.has(q) and is_log(int(cells[q][0]))): return {}
	var edge: Array = logs.keys()
	while not edge.is_empty():
		var at: Vector3i = edge.pop_back()
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var n := at + Vector3i(dx, dy, dz)
					if n.y > p.y and cells.has(n) and not logs.has(n) and is_log(int(cells[n][0])) and _is(n, cells[n]):
						logs[n] = cells[n]
						edge.append(n)
	# its leaves: those round the branches that stay stay too
	var stays: Array[Vector3i] = []
	for c: Vector3i in cells:
		if is_log(int(cells[c][0])) and not logs.has(c) and c.y >= p.y and c.y > h + 1 and c != p and _is(c, cells[c]): stays.append(c)
	var leaves := {}
	var had := 0
	for c: Vector3i in cells:
		if c.y <= p.y or not Items.is_leaves(int(cells[c][0])): continue
		if stays.any(func(s: Vector3i) -> bool: return absi(s.x - c.x) + absi(s.y - c.y) + absi(s.z - c.z) <= 2): continue
		had += 1
		if _is(c, cells[c]): leaves[c] = cells[c]
	if leaves.size() < maxf(4.0, had * (ALIKE if strict else CROWN)): return {}
	var torches: Array[Vector3i] = []
	var loose := 0
	var known := {}
	for group: Dictionary in [logs, leaves]:
		for c: Vector3i in group:
			for d in WorldSim.DIR6:
				var n: Vector3i = c + d
				if n == p or logs.has(n) or leaves.has(n): continue
				var nb := world.get_block(n.x, n.y, n.z)
				if nb == Blocks.AIR: continue
				if Items.is_leaves(nb):
					if world.get_meta_at(n.x, n.y, n.z) & Blocks.LEAF_PLAYER: return {}
					if strict and not cells.has(n):
						loose += 1
						if loose > LOOSE: return {}
				elif Blocks.shape[nb] == Blocks.S_TORCH:
					if not torches.has(n): torches.append(n)
				elif cells.has(n) and _is(n, cells[n]): pass            # (its own stump, or a branch that stays)
				elif not _natural(n, nb, known): return {}
	return {"logs": logs, "leaves": leaves, "torches": torches, "trunk": trunk, "base": Vector3i(p.x, h + 1, p.z)}

static var LAND := PackedByteArray([Blocks.GRASS, Blocks.DIRT, Blocks.STONE, Blocks.SAND, Blocks.WATER, Blocks.SNOW_GRASS, Blocks.GRAVEL,
	Blocks.CLAY, Blocks.ICE, Blocks.CACTUS, Blocks.LAVA, Blocks.BURNT_GROUND, Blocks.TALL_GRASS, Blocks.RED_FLOWER, Blocks.YELLOW_FLOWER,
	Blocks.BLUE_FLOWER, Blocks.DEAD_BUSH, Blocks.OAK_SAPLING, Blocks.BIRCH_SAPLING, Blocks.PINE_SAPLING, Blocks.COAL_ORE, Blocks.IRON_ORE])

## nobody put this here: the land itself, what grows on it, or another tree's wood
func _natural(q: Vector3i, id: int, known: Dictionary) -> bool:
	if LAND.has(id): return true
	if not is_log(id): return false
	# (only the trees whose branches reach here are made again, and each of them once: in thick woods there are thirty about)
	for t in world.gen.trees_near(q.x, q.z, REACH):
		if _owns(known, Vector3i(t[0], int(t[3]) + 1, t[1]), int(t[2]), q): return true
	for g: Vector3i in grown:
		if absi(g.x - q.x) <= REACH and absi(g.z - q.z) <= REACH and _owns(known, g, int(grown[g]), q): return true
	return false

func _owns(known: Dictionary, low: Vector3i, kind: int, q: Vector3i) -> bool:
	if not known.has(low): known[low] = world.gen.tree_cells(kind, low.x, low.y - 1, low.z)
	var cells: Dictionary = known[low]
	return cells.has(q) and is_log(int(cells[q][0])) and _is(q, cells[q])
