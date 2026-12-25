extends RefCounted
## Living blueprints (world/blueprint.gd, world/works.gd): a build is drawn up, turned, counted, kept, and a builder builds it.

var tree: SceneTree
var world: VoxelWorld
const O := Vector3i(8, 90, 8)
const DIR := "user://test_blueprints"

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame

## a lawn at O.y - 1 with nothing above it
func _lawn() -> void:
	for z in range(-12, 24):
		for x in range(-12, 24):
			if not world.is_ready_at(O.x + x, O.z + z): continue
			world.set_block(O.x + x, O.y - 2, O.z + z, Blocks.DIRT)
			world.set_block(O.x + x, O.y - 1, O.z + z, Blocks.GRASS)
			for y in range(0, 12): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)

## a hut of 5 by 6 with its floor in the ground, a door to the south, a torch, a bed, a furnace that burns
func _hut(at: Vector3i) -> void:
	for z in 6:
		for x in 5:
			world.set_block(at.x + x, at.y - 1, at.z + z, Blocks.COBBLE)
			for y in 3:
				var wall := x == 0 or x == 4 or z == 0 or z == 5
				world.set_block(at.x + x, at.y + y, at.z + z, Blocks.PLANKS if wall else Blocks.AIR)
			world.set_block(at.x + x, at.y + 3, at.z + z, Blocks.PLANKS)
	world.set_block(at.x + 2, at.y + 1, at.z + 5, Blocks.DOOR, 0 | Blocks.DOOR_TOP | Blocks.DOOR_OPEN)
	world.set_block(at.x + 2, at.y, at.z + 5, Blocks.DOOR, 0 | Blocks.DOOR_OPEN)
	world.set_block(at.x, at.y, at.z, Blocks.LOG, 0)
	world.set_block(at.x + 1, at.y + 1, at.z + 3, Blocks.TORCH, 2)          # (its wall is to the west)
	world.set_block(at.x + 1, at.y, at.z + 1, Blocks.BED)
	world.set_block(at.x + 3, at.y, at.z + 1, Blocks.FURNACE_LIT, 1)
	world.set_block(at.x + 1, at.y + 4, at.z + 1, Blocks.LOG, 1)            # a beam on the roof

func test_a_hut_is_drawn_up() -> String:
	_lawn()
	_hut(O)
	# (pointed at from the outside: two corners of the walls, at the ground)
	var p := Blueprint.capture(world, O, O + Vector3i(4, 0, 5))
	if p == null: return "there's nothing in it"
	if p.size != Vector3i(5, 6, 6) or p.sink != 1: return "it is %s, %d deep" % [p.size, p.sink]
	if p.ids[p.at(2, 1, 5)] != Blocks.DOOR or p.metas[p.at(2, 1, 5)] != 0: return "the door isn't there, or stands open"
	if p.ids[p.at(3, 1, 1)] != Blocks.FURNACE: return "the furnace still burns"
	if p.guess() != "House": return "it calls it a %s" % p.guess()
	var n := {}
	for e: Array in p.needs(): n[e[0]] = e[1]
	if n.get(int(Data.item_ids.DOOR)) != 1 or n.get(Blocks.COBBLE) != 30 or n.get(Blocks.BED) != 1 or n.get(Blocks.LOG) != 2 or n.get(Blocks.TORCH) != 1: return "it takes %s" % [n]
	# one corner in the lawn beside it: the box is drawn in, and the lawn isn't part of it
	var q := Blueprint.capture(world, O + Vector3i(-2, -1, -1), O + Vector3i(6, -1, 7))
	if q == null or q.size != p.size or q.sink != 1 or q.needs() != p.needs(): return "with grass round it, it is %s: %s" % [q.size if q else null, q.needs() if q else null]
	var why := [""]
	if Blueprint.capture(world, O + Vector3i(9, 0, 9), O + Vector3i(11, 0, 11), why) != null or why[0] != "empty": return "a blueprint of nothing (%s)" % why[0]
	if Blueprint.capture(world, O, O + Vector3i(17, 0, 3), why) != null or why[0] != "big": return "one that is too big"
	return ""

func test_a_tree_and_the_hill_stay_out() -> String:
	_lawn()
	_hut(O)
	for y in 7: world.set_block(O.x + 6, O.y + y, O.z + 2, Blocks.LOG)
	for x in range(5, 8): world.set_block(O.x + x, O.y + 7, O.z + 2, Blocks.LEAVES)
	var p := Blueprint.capture(world, O + Vector3i(0, 0, 0), O + Vector3i(7, 0, 5))
	return "" if p != null and p.size == Vector3i(5, 6, 6) else "with a tree beside it, it is %s" % [p.size if p else null]

## a post of yours beside a tree's leaves is a post; a tree is a tree, its branches and roots too
func test_a_post_at_the_edge_of_a_wood() -> String:
	_lawn()
	var o: Vector3i = O
	for y in 3: world.set_block(o.x, o.y + y, o.z, Blocks.LOG)
	world.set_block(o.x, o.y + 3, o.z, Blocks.PLANKS)
	world.set_block(o.x + 1, o.y + 2, o.z, Blocks.LEAVES)
	if Blueprint.in_tree(world, o, Blocks.LOG): return "a post under a roof, with a leaf beside it, is a tree"
	var t := o + Vector3i(6, 0, 6)
	for y in 5: world.set_block(t.x, t.y + y, t.z, Blocks.BIRCH_LOG)
	world.set_block(t.x, t.y + 5, t.z, Blocks.BIRCH_LEAVES)
	world.set_block(t.x + 1, t.y + 3, t.z, Blocks.BIRCH_LOG, 1)
	world.set_block(t.x + 2, t.y + 4, t.z + 1, Blocks.BIRCH_LOG, 1)
	for q: Vector3i in [t, t + Vector3i(0, 4, 0), t + Vector3i(1, 3, 0), t + Vector3i(2, 4, 1)]:
		if not Blueprint.in_tree(world, q, Blocks.BIRCH_LOG): return "%s of a birch isn't one" % (q - t)
	world.set_block(o.x + 2, o.y, o.z, Blocks.LOG, 1)
	if Blueprint.in_tree(world, o + Vector3i(2, 0, 0), Blocks.LOG): return "a log on the ground is a tree"
	return ""

func test_turned_all_round() -> String:
	_lawn()
	_hut(O)
	var p := Blueprint.capture(world, O, O + Vector3i(4, 0, 5))
	var q := p.turned(1)
	if q.size != Vector3i(6, 6, 5): return "turned once it is %s" % q.size
	if q.needs() != p.needs(): return "turning it changes what it takes"
	# the door looked south and is in the south wall: now it looks west, in the west wall
	if q.ids[q.at(0, 1, 2)] != Blocks.DOOR or q.metas[q.at(0, 1, 2)] != 1: return "the door doesn't turn with it"
	# what hangs on a wall still hangs on it, whichever way it's turned
	for r in 4:
		var t := p.turned(r)
		for i in t.ids.size():
			if t.ids[i] != Blocks.TORCH: continue
			var d: Vector2i = Blocks.FACING_DIR[t.metas[i] - 1]
			var c := t.cell(i)
			if t.ids[t.at(c.x + d.x, c.y, c.z + d.y)] != Blocks.PLANKS: return "turned %d times the torch hangs on nothing" % r
	var back := p.turned(4)
	if back.ids != p.ids or back.metas != p.metas: return "four turns don't bring it back"
	return "" if p.turned(1).turned(3).metas == p.metas else "one and three turns don't bring it back"

func test_kept_and_read_again() -> String:
	_clean_dir()
	_lawn()
	_hut(O)
	var p := Blueprint.capture(world, O, O + Vector3i(4, 0, 5))
	p.name = "My hut / 1"
	if not p.keep(DIR): return "it can't be written"
	var twin := p.turned(1)
	twin.file = ""
	twin.keep(DIR)
	var all := Blueprint.library(DIR)
	if all.size() != 2: return "%d are kept" % all.size()
	var q: Blueprint = all[0] if all[0].size == p.size else all[1]
	if q.ids != p.ids or q.metas != p.metas or q.sink != 1 or q.name != "My hut / 1": return "it comes back changed"
	# one that was made up, or broken on the way, does no harm
	var d := p.to_dict()
	for bad: Array in [["size", [5, 6]], ["size", [5, 6, 600]], ["size", [5, 6, 7]], ["ids", "nonsense!"], ["metas", 4], ["voxelcraft", "x"], ["size", ["a", 1, 1]], ["sink", []]]:
		var e := d.duplicate(true)
		e[bad[0]] = bad[1]
		if Blueprint.from_dict(e) != null: return "it reads a blueprint with %s" % [bad]
	var odd := p.turned(0)
	odd = Blueprint.from_dict(p.to_dict())
	odd.ids[odd.at(0, 1, 0)] = Blocks.BEDROCK
	odd.ids[odd.at(1, 1, 2)] = 250
	odd = Blueprint.from_dict(odd.to_dict())
	if odd.ids[odd.at(0, 1, 0)] != Blocks.AIR or odd.ids[odd.at(1, 1, 2)] != Blocks.AIR: return "bedrock can be had by blueprint"
	q.forget()
	if Blueprint.library(DIR).size() != 1: return "it can't be thrown away"
	_clean_dir()
	return ""

func _clean_dir() -> void:
	if not DirAccess.dir_exists_absolute(DIR): return
	for f in DirAccess.get_files_at(DIR): DirAccess.remove_absolute(DIR.path_join(f))

func test_zz_cleanup() -> String:
	world.queue_free()
	await tree.process_frame
	return ""
