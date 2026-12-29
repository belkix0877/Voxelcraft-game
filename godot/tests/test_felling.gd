extends RefCounted
## Trees that come down (world/felling.gd, world/wild_trees.gd). First of all: nothing anybody built ever falls.

var tree: SceneTree
var world: VoxelWorld
var fell: Felling
var got := {}                  # item -> how many came out of trees
var at: Array[Vector3] = []
const C := Vector3(8, 70, 8)

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 4
	tree.root.add_child(world)
	fell = Felling.new()
	tree.root.add_child(fell)
	fell.setup(world, null)
	Events.on("spawn_drop", _drop)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(C, 3).x < 49:
		world.update(C, 50.0)
		await tree.process_frame

func teardown() -> void:
	Events.off("spawn_drop", _drop)
	fell.free()
	world.free()

func _drop(d: Dictionary) -> void:
	got[int(d.id)] = int(got.get(int(d.id), 0)) + int(d.count)
	at.append(d.pos)

## the wild trees of the land round here that a player could cut: [x, z, kind, height]
func _woods() -> Array:
	return world.gen.trees_near(8, 8, 44).filter(func(t: Array) -> bool: return world.is_ready_at(t[0], t[1]) and WildTrees.is_log(world.get_block(t[0], int(t[3]) + 1, t[1])))

func _chop(p: Vector3i, from := Vector3(-3, 0, 0)) -> bool:
	var id := world.get_block(p.x, p.y, p.z)
	var m := world.get_meta_at(p.x, p.y, p.z)
	world.set_block(p.x, p.y, p.z, Blocks.AIR)
	return fell.cut(p, id, m, Vector3(p) + Vector3(0.5, 0, 0.5) + from)

func _wait(secs := 14.0) -> void:
	var t := 0.0
	while not fell.down.is_empty() and t < secs:
		fell.update(1.0 / 60.0)
		t += 1.0 / 60.0
		if fell.down.any(func(d) -> bool: return d.state == 0): await tree.process_frame

## a flat place high over the land, and a tree grown on it
const O := Vector3i(8, 92, 8)
func _field(kind := WorldGen.T_OAK, write_down := true, p := O) -> Vector3i:
	fell.clear()
	for z in range(-14, 15):
		for x in range(-14, 15):
			world.set_block(O.x + x, O.y - 1, O.z + z, Blocks.GRASS)
			for y in range(0, 24): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)
	_plant(kind, p)
	fell.trees.grown.clear()
	if write_down: fell.trees.grown[p] = kind
	got.clear(); at.clear()
	return p

func _plant(kind: int, p: Vector3i) -> void:
	var cells := world.gen.tree_cells(kind, p.x, p.y - 1, p.z)
	for q: Vector3i in cells:
		if world.get_block(q.x, q.y, q.z) == Blocks.AIR or WildTrees.is_log(cells[q][0]): world.set_block(q.x, q.y, q.z, cells[q][0], cells[q][1])

func _logs(what := [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG]) -> int:
	var n := 0
	for z in range(-14, 15):
		for x in range(-14, 15):
			for y in range(0, 24): n += int(world.get_block(O.x + x, O.y + y, O.z + z) in what)
	return n

## the generator's answer for a column is the tree that really stands there, and no trunk is missed
func test_the_land_knows_its_trees() -> String:
	var known := {}
	var n := 0
	for t in world.gen.trees_near(8, 8, 60):
		known[Vector2i(t[0], t[1])] = t
		if not world.is_ready_at(t[0], t[1]): continue
		n += 1
	if n < 12: return "only %d trees round here to look at" % n
	var missed := 0
	var bare := 0
	for key: Vector2i in world.chunks:
		var c: Chunk = world.chunks[key]
		if c.stage != Chunk.Stage.READY or maxi(absi(key.x), absi(key.y)) > 3: continue
		for z in 16:
			for x in 16:
				var run := 0
				for y in range(Blocks.SEA, 110):
					if WildTrees.is_log(c.get_block(x, y, z)) and c.meta[x + z * 16 + y * 256] == 0: run += 1
					elif run > 0: break
				var w := Vector2i(key.x * 16 + x, key.y * 16 + z)
				if run >= 5 and not known.has(w): missed += 1
	for w: Vector2i in known:
		if world.is_ready_at(w.x, w.y) and not WildTrees.is_log(world.get_block(w.x, int(known[w][3]) + 1, w.y)): bare += 1
	if missed > 0: return "%d trunks the generator doesn't know of" % missed
	if bare * 10 > n: return "%d of %d trees it speaks of aren't there" % [bare, n]
	return ""

func test_wild_trees_come_down() -> String:
	var woods := _woods()
	var fell_n := 0
	for t in woods.slice(0, 24):
		if not world.gen.tree_at(t[0], t[1]).is_empty() and _chop(Vector3i(t[0], int(t[3]) + 1, t[1])): fell_n += 1
		fell.clear()
	if fell_n < mini(24, woods.size()) * 0.8: return "only %d of %d came down" % [fell_n, mini(24, woods.size())]
	return ""

func test_what_you_build_stands() -> String:
	# a bare pole; a pole with planted leaves; a wall of logs; a cabin of them
	_field()
	for y in 9: world.set_block(O.x + 9, O.y + y, O.z, Blocks.LOG)
	if _chop(O + Vector3i(9, 0, 0)): return "a bare pole of logs fell"
	for q in world.gen.tree_cells(WorldGen.T_OAK, O.x - 9, O.y - 1, O.z).keys():
		var c: Array = world.gen.tree_cells(WorldGen.T_OAK, O.x - 9, O.y - 1, O.z)[q]
		world.set_block(q.x, q.y, q.z, c[0], Blocks.LEAF_PLAYER if Items.is_leaves(c[0]) else c[1])
	if _chop(O - Vector3i(9, 0, 0)): return "a tree somebody built of logs and leaves fell"
	# a pillar, and a wall, right against a wild tree, in its crown: every place round the trunk
	for kind in [WorldGen.T_OAK, WorldGen.T_BIG_OAK]:
		for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(2, 0, 0), Vector3i(-2, 0, 1), Vector3i(0, 0, -3)]:
			for noted in [true, false]:
				_field(kind, noted)
				for y in 8: world.set_block(O.x + d.x, O.y + y, O.z + d.z, Blocks.LOG)
				var before := _logs()
				if _chop(O + d): return "a pillar %s from a wild tree (kind %d) fell" % [d, kind]
				if _chop(O): return "the tree fell with somebody's pillar %s against it" % d if _touches(kind, d) else ""
				if _logs() != before - 2: return "logs went missing beside a pillar"
	return ""

func _touches(_kind: int, _d: Vector3i) -> bool: return true

func test_a_treehouse_stands() -> String:
	for what in [Blocks.PLANKS, Blocks.LADDER, Blocks.COBBLE, Blocks.CHEST]:
		for d: Vector3i in [Vector3i(1, 2, 0), Vector3i(0, 3, -1)]:
			_field(WorldGen.T_BIG_OAK)
			world.set_block(O.x + d.x, O.y + d.y, O.z + d.z, what)
			if _chop(O): return "a tree fell with %s on it" % Data.name_of(what)
	# a floor among the leaves, far from the wood
	_field(WorldGen.T_BIG_OAK)
	var leaf := O
	for q: Vector3i in world.gen.tree_cells(WorldGen.T_BIG_OAK, O.x, O.y - 1, O.z):
		if world.get_block(q.x, q.y, q.z) == Blocks.LEAVES and absi(q.x - O.x) > absi(leaf.x - O.x): leaf = q
	world.set_block(leaf.x + signi(leaf.x - O.x), leaf.y, leaf.z, Blocks.PLANKS)
	if _chop(O): return "a tree fell with a floor in its crown"
	return ""

func test_a_new_pole_on_an_old_stump() -> String:
	_field()
	if not _chop(O + Vector3i(0, 1, 0)): return "it didn't fall"
	await _wait()
	fell.trees.grown[O] = WorldGen.T_OAK            # (as if it were the land's own, which knows for ever)
	for y in range(1, 9): world.set_block(O.x, O.y + y, O.z, Blocks.LOG)
	if _chop(O + Vector3i(0, 1, 0)): return "a pole somebody put on the stump fell"
	return ""

## what comes out of it: every log of it, and as many leaves' gifts as leaves would give
func test_all_its_wood() -> String:
	for kind in [WorldGen.T_OAK, WorldGen.T_BIG_OAK, WorldGen.T_BIRCH, WorldGen.T_SPRUCE, WorldGen.T_TALL_SPRUCE]:
		_field(kind)
		var had := _logs()
		if not _chop(O): return "kind %d didn't fall" % kind
		await _wait()
		if not fell.down.is_empty(): return "kind %d never came to rest" % kind
		var stay := _logs()
		var out := int(got.get(Blocks.LOG, 0)) + int(got.get(Blocks.BIRCH_LOG, 0)) + int(got.get(Blocks.PINE_LOG, 0))
		if out != had - 1 - stay: return "kind %d: %d logs stood, 1 cut, %d stay, but %d came out" % [kind, had, stay, out]
		if stay > 4: return "kind %d left %d logs hanging" % [kind, stay]
		for p in at:
			if p.y < O.y - 0.6 or p.y > O.y + 8.0: return "kind %d: something lies at %s, the ground is at %d" % [kind, p, O.y]
			if world.is_solid(floori(p.x), floori(p.y), floori(p.z)): return "something lies inside a block"
	return ""

func test_away_from_you() -> String:
	for from: Vector3 in [Vector3(-3, 0, 0), Vector3(3, 0, 0), Vector3(0, 0, 3), Vector3(2, 0, -2)]:
		_field(WorldGen.T_SPRUCE)
		_chop(O, from)
		await _wait()
		var mid := Vector3.ZERO
		for p in at: mid += (p - Vector3(O) - Vector3(0.5, 0, 0.5)) / at.size()
		if mid.dot(from) > -2.0: return "cut from %s it came down round %s" % [from, mid]
	return ""

## a wall in the way stops it where the wall is, and the wall stands
func test_comes_down_on_what_is_there() -> String:
	_field(WorldGen.T_SPRUCE)
	for z in range(-14, 15):
		for y in 3: world.set_block(O.x + 5, O.y + y, O.z + z, Blocks.COBBLE)
	_chop(O)
	var over := 0.0
	var t := 0.0
	while not fell.down.is_empty() and t < 14.0:
		fell.update(1.0 / 60.0)
		t += 1.0 / 60.0
		if fell.down.size() > 0:
			over = fell.down[0].at
			if fell.down[0].state == 0: await tree.process_frame
	if over < 0.6 or over > 1.3: return "over a wall three high it lay at %.2f" % over
	for z in range(-14, 15):
		for y in 3:
			if world.get_block(O.x + 5, O.y + y, O.z + z) != Blocks.COBBLE: return "the wall broke"
	return ""

## saved while it falls: the save has all of it, and the fall goes on
func test_saved_halfway() -> String:
	_field()
	var had := _logs()
	_chop(O)
	if not fell.save_data().is_empty(): return "it's still in the world and in the save as well"
	var t := 0.0
	while fell.down[0].state == 0 or fell.down[0].at < 0.5:
		fell.update(1.0 / 60.0)
		await tree.process_frame
		t += 1.0 / 60.0
		if t > 10.0: return "it doesn't fall"
	var n := 0
	for e in fell.save_data(): n += int(e.stack.count) if int(e.stack.id) == Blocks.LOG else 0
	if n != had - 1 - _logs(): return "%d logs in the save of %d" % [n, had - 1]
	if fell.down.is_empty(): return "saving ended the fall"
	return ""

func test_more_than_it_shows() -> String:
	_field()
	for d: Vector3i in [Vector3i(9, 0, 0), Vector3i(-9, 0, 0), Vector3i(0, 0, 9), Vector3i(0, 0, -9)]:
		_plant(WorldGen.T_BIRCH, O + d)
		fell.trees.grown[O + d] = WorldGen.T_BIRCH
	var had := _logs()
	for d: Vector3i in [Vector3i.ZERO, Vector3i(9, 0, 0), Vector3i(-9, 0, 0), Vector3i(0, 0, 9), Vector3i(0, 0, -9)]: _chop(O + d)
	if fell.down.size() != Felling.MOST: return "%d fall at once" % fell.down.size()
	await _wait()
	var out := int(got.get(Blocks.LOG, 0)) + int(got.get(Blocks.BIRCH_LOG, 0))
	if out != had - 5 - _logs(): return "%d logs of %d" % [out, had - 5 - _logs()]
	return ""

func test_grows_and_is_remembered() -> String:
	_field()
	var sim := WorldSim.new()
	tree.root.add_child(sim)
	sim.setup(world, null)
	sim.felling = fell
	fell.trees.grown.clear()
	var p := O + Vector3i(8, 0, 8)
	world.set_block(p.x, p.y, p.z, Blocks.OAK_SAPLING)
	sim.grow_tree(Blocks.OAK_SAPLING, p)
	var back := WildTrees.new(world, fell.trees.to_list())
	sim.free()
	if not back.grown.has(p): return "the save forgets what grew"
	if not _chop(p): return "a grown tree stands"
	if fell.trees.grown.has(p): return "it's still written down after it fell"
	return ""

## WildTrees asks only the trees near enough to own a log: near enough has to be right
func test_no_branch_goes_further_than_reach() -> String:
	for kind in [WorldGen.T_OAK, WorldGen.T_BIG_OAK, WorldGen.T_BIRCH, WorldGen.T_SPRUCE, WorldGen.T_TALL_SPRUCE]:
		for i in 60:
			var x := i * 37 - 900
			var z := i * 53 - 1200
			var cells := world.gen.tree_cells(kind, x, 70, z)
			for q: Vector3i in cells:
				if WildTrees.is_log(int(cells[q][0])) and maxi(absi(q.x - x), absi(q.z - z)) > WildTrees.REACH: return "kind %d has a branch %s from its trunk" % [kind, q - Vector3i(x, 71, z)]
	return ""

class Trunkless:
	var pos := Vector3.ZERO
	var height := 1.8
	var half_w := 0.3
class Standing:
	extends RefCounted
	var body := Trunkless.new()
	var took := 0.0
	func alive() -> bool: return true
class Herd:
	var mobs: Array = []
	func hit(m: Standing, much: float, _from: Vector3, _crit: bool, _push := -1.0) -> void: m.took += much

## it hurts what stands under it, once, by its weight, and nobody it doesn't touch
func test_hurts_by_its_weight() -> String:
	var took := []
	for kind in [WorldGen.T_OAK, WorldGen.T_BIG_OAK]:
		_field(kind)
		var all := Herd.new()
		for v: Vector3 in [Vector3(3.5, 0, 0.5), Vector3(-4, 0, 0.5), Vector3(0.5, 0, 7)]:
			var b := Standing.new()
			b.body.pos = Vector3(O) + v
			all.mobs.append(b)
		fell.mobs = all
		if not _chop(O): return "kind %d stands" % kind
		await _wait()
		fell.mobs = null
		took.append(all.mobs[0].took)
		if all.mobs[1].took > 0.0 or all.mobs[2].took > 0.0: return "it hurt somebody beside it"
	if took[0] <= 0.0: return "an oak on the head does nothing"
	if took[1] <= took[0]: return "a big oak hurts %.1f, a small one %.1f" % [took[1], took[0]]
	if took[1] > 30.0: return "%.1f is more than the most" % took[1]
	return ""

func test_hurts_you() -> String:
	_field()
	var p := Player.new()
	var sv := Survival.new()
	var inv := Inventory.new()
	sv.setup(p, inv)
	fell.player = p
	fell.survival = sv
	p.position = Vector3(O) + Vector3(3.5, 0, 0.5)
	_chop(O)                                                   # (cut by somebody on the other side)
	await _wait()
	var left := sv.health
	fell.player = null
	fell.survival = null
	sv.free()
	p.free()
	return "" if left < 20.0 else "it goes through you"

## into water it goes slowly, and its wood isn't lost at the bottom of the lake
func test_into_water() -> String:
	_field(WorldGen.T_BIRCH)
	for z in range(-14, 15):
		for x in range(1, 15):
			for y in range(1, 4): world.set_block(O.x + x, O.y - y, O.z + z, Blocks.WATER)
			world.set_block(O.x + x, O.y - 4, O.z + z, Blocks.SAND)
	var had := _logs()
	_chop(O + Vector3i(0, 1, 0))
	var wet := false
	var t := 0.0
	while not fell.down.is_empty() and t < 14.0:
		fell.update(1.0 / 60.0)
		t += 1.0 / 60.0
		if not fell.down.is_empty():
			wet = wet or fell.down[0].wet
			if fell.down[0].state == 0: await tree.process_frame
	if not wet: return "it never knew it was in the water"
	if int(got.get(Blocks.BIRCH_LOG, 0)) != had - 1 - _logs(): return "%d logs of %d" % [int(got.get(Blocks.BIRCH_LOG, 0)), had - 1 - _logs()]
	for p in at:
		if world.get_block(floori(p.x), floori(p.y), floori(p.z)) == Blocks.SAND: return "wood in the sand"
	return ""

## nothing jumps at the cut: the crown that falls has every corner of the one that stood (Alex)
func test_the_same_crown() -> String:
	_field()
	var nine := []
	for z in range(-1, 2):
		for x in range(-1, 2): nine.append(world.get_chunk(x, z))
	var stood := _corners(ChunkMesher.new(nine, world.mesh_opts.duplicate()).build()[1], Vector3.ZERO)
	if not _chop(O): return "it stands"
	var t = fell.down[0]
	WorkerThreadPool.wait_for_task_completion(t.job)
	t.job = -1
	var falls := _corners(t.arrays[1], t.hinge)
	t.job = WorkerThreadPool.add_task(func() -> void: pass)   # (as it was: update() waits for one)
	fell.clear()
	if falls.size() < 100: return "a crown of %d corners" % falls.size()
	if falls != stood: return "%d corners stood, %d fall, or they aren't where they were" % [stood.size(), falls.size()]
	return ""

func _corners(a: Array, from: Vector3) -> Array:
	var out := []
	for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
		if v.y + from.y > O.y + 1.5: out.append(Vector3i(((v + from) * 200.0).round()))
	out.sort()
	return out

# ── a roof under it breaks, and nothing else of what anybody built (world/roofs.gd) ──
## a house east of the tree, 7 by 7 with a floor, walls three high and a roof that comes out one further
var HOUSE := 5
var high := 3
func _house(roof: int, wall := Blocks.PLANKS, sides := 4) -> void:
	for z in range(-4, 5):
		for x in range(-1, 8):
			var p := O + Vector3i(HOUSE + x, 0, z)
			var rim := x == -1 or x == 7 or absi(z) == 4
			var at_wall := not rim and (x == 0 or x == 6 or absi(z) == 3)
			if at_wall and not (sides < 4 and absi(z) == 3) and not (sides < 2):
				for y in high: world.set_block(p.x, p.y + y, p.z, wall)
			world.set_block(p.x, p.y + high, p.z, roof)

func _built() -> Dictionary:
	var all := {}
	for z in range(-14, 15):
		for x in range(-14, 15):
			for y in range(-1, 24):
				var q := O + Vector3i(x, y, z)
				var id := world.get_block(q.x, q.y, q.z)
				if id != Blocks.AIR and not WildTrees.is_log(id) and not Items.is_leaves(id): all[q] = id
	return all

## cuts the tree so that it falls east; what of the building went: {Vector3i: id}
func _crash(kind: int) -> Dictionary:
	_plant(kind, O)
	fell.trees.grown = {O: kind}
	got.clear(); at.clear()
	var before := _built()
	if not _chop(O): return {"stood": 1}
	await _wait()
	var after := _built()
	var went := {}
	for q in before:
		if after.get(q, 0) != before[q]: went[q] = before[q]
	return went

func test_roof_breaks() -> String:
	var said := ""
	# (a small oak is too short to reach one it has room to fall beside)
	for how: Array in [[WorldGen.T_BIRCH, 6, 2], [WorldGen.T_SPRUCE, 6, 2], [WorldGen.T_BIG_OAK, 6, 2], [WorldGen.T_TALL_SPRUCE, 6, 3], [WorldGen.T_TALL_SPRUCE, 8, 4]]:
		var kind: int = how[0]
		HOUSE = how[1]; high = how[2]
		_field()
		_clear_tree()
		_house(Blocks.PLANKS, Blocks.COBBLE)
		world.set_block(O.x + HOUSE + 3, O.y, O.z, Blocks.CHEST)
		var went: Dictionary = await _crash(kind)
		if went.has("stood"): return "kind %d didn't fall" % kind
		said += "%d:%d " % [kind, went.size()]
		if went.is_empty(): return "the roof held a tree of kind %d" % kind
		if went.size() > Roofs.MOST: return "%d blocks went" % went.size()
		for q: Vector3i in went:
			if q.y != O.y + high or went[q] != Blocks.PLANKS: return "%s of the house broke, a %d" % [q - O, went[q]]
	if OS.get_environment("TEST_VERBOSE") != "": print("roof: ", said)
	return ""

func _clear_tree() -> void:
	for z in range(-6, 7):
		for x in range(-6, 7):
			for y in range(0, 24): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)

func test_by_weight_and_stuff() -> String:
	var n := {}
	HOUSE = 6; high = 2
	for roof in [Blocks.PLANKS, Blocks.COBBLE, Blocks.GLASS, Blocks.STONE, Blocks.DIRT, Data.block_ids.IRON_BLOCK]:
		for kind in [WorldGen.T_SPRUCE, WorldGen.T_TALL_SPRUCE]:
			_field()
			_clear_tree()
			_house(roof, Blocks.PLANKS)
			var went: Dictionary = await _crash(kind)
			if went.has("stood"): return "kind %d didn't fall" % kind
			n[[roof, kind]] = went.size()
			if roof in [Blocks.STONE, Blocks.DIRT, Data.block_ids.IRON_BLOCK] and not went.is_empty(): return "a roof of %d broke" % roof
	if OS.get_environment("TEST_VERBOSE") != "": print("weights: ", n)
	if n[[Blocks.PLANKS, WorldGen.T_TALL_SPRUCE]] <= n[[Blocks.PLANKS, WorldGen.T_SPRUCE]]: return "a tall spruce breaks no more than a small one: %s" % n
	if n[[Blocks.COBBLE, WorldGen.T_TALL_SPRUCE]] >= n[[Blocks.PLANKS, WorldGen.T_TALL_SPRUCE]]: return "stone holds no better than planks: %s" % n
	return ""

func test_only_roofs() -> String:
	# an open platform; a bridge; a jetty; a wall; a floor on the ground; a roof with a chest on every block that could go
	HOUSE = 6; high = 2
	for what in ["platform", "bridge", "jetty", "wall", "floor", "loaded"]:
		_field()
		_clear_tree()
		match what:
			"platform": _house(Blocks.PLANKS, Blocks.PLANKS, 0)
			"bridge":                                         # two banks and planks from one to the other
				_house(Blocks.PLANKS, Blocks.DIRT, 2)
			"jetty":
				_house(Blocks.PLANKS)
				for z in range(-2, 3):
					for x in range(1, 6): world.set_block(O.x + HOUSE + x, O.y, O.z + z, Blocks.WATER)
			"wall":
				for z in range(-6, 7):
					for y in 4: world.set_block(O.x + HOUSE, O.y + y, O.z + z, Blocks.PLANKS)
			"floor":
				for z in range(-6, 7):
					for x in 9: world.set_block(O.x + HOUSE + x, O.y - 1, O.z + z, Blocks.PLANKS)
			"loaded":
				_house(Blocks.PLANKS)
				for z in range(-4, 5):
					for x in range(-1, 8): world.set_block(O.x + HOUSE + x, O.y + high + 1, O.z + z, Blocks.CHEST)
		var went: Dictionary = await _crash(WorldGen.T_TALL_SPRUCE)
		if went.has("stood"): return "%s: the tree didn't fall" % what
		if not went.is_empty(): return "%s: %d blocks of it broke" % [what, went.size()]
	return ""

## over a bed it holds, and right beside that; the rest of the roof may go
func test_a_roof_over_a_bed() -> String:
	HOUSE = 6; high = 2
	_field()
	_clear_tree()
	_house(Blocks.PLANKS, Blocks.COBBLE)
	var bed := O + Vector3i(HOUSE + 2, 0, 0)
	world.set_block(bed.x, bed.y, bed.z, int(Data.block_ids.BEDROLL))
	var went: Dictionary = await _crash(WorldGen.T_TALL_SPRUCE)
	if went.is_empty(): return "nothing of the roof broke"
	for q: Vector3i in went:
		if absi(q.x - bed.x) <= 1 and absi(q.z - bed.z) <= 1: return "%s broke, over the bed at %s" % [q - O, bed - O]
	return ""

## each block that goes gives what it gives by hand, there; what hangs on it comes off with it
func test_what_a_roof_gives() -> String:
	HOUSE = 6; high = 2
	_field()
	_clear_tree()
	_house(Blocks.PLANKS, Blocks.COBBLE)
	for z in range(-4, 5):
		for x in range(-1, 8): world.set_block(O.x + HOUSE + x, O.y + high + 1, O.z + z, Blocks.TORCH)
	var player := Player.new()
	tree.root.add_child(player)
	var hands := Interaction.new()
	tree.root.add_child(hands)
	hands.setup(player, world, Inventory.new(), null, null)
	fell.hands = hands
	var went: Dictionary = await _crash(WorldGen.T_TALL_SPRUCE)
	fell.hands = null
	hands.free(); player.free()
	var planks := went.values().count(Blocks.PLANKS)
	var torches := went.values().count(Blocks.TORCH)
	if planks == 0: return "nothing broke"
	if torches != planks: return "%d planks went and %d of the torches on them" % [planks, torches]
	if int(got.get(Blocks.PLANKS, 0)) != planks or int(got.get(Blocks.TORCH, 0)) != torches: return "gave %s for %d planks, %d torches" % [got, planks, torches]
	return ""
