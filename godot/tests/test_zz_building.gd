extends RefCounted
## End to end, building blocks (stage 3b): wall torches and ladders hang on walls and fall when the wall
## goes, doors are two blocks that open and close (and let you through when open), slabs stack into a
## full block, ladders can be climbed, a bed sets your spawn and sleeps you to morning at night.

var tree: SceneTree
var main: Node
var ix: Interaction
var w: VoxelWorld
var p: Player
var base := Vector3i.ZERO

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _aim(pos: Vector3i, normal: Vector3i) -> void:
	ix.target = {"pos": pos, "normal": normal, "id": w.get_block(pos.x, pos.y, pos.z), "dist": 2.0}

func _hold(id: int, n := 16) -> Dictionary:
	ix.inv.slots[ix.selected] = Items.mk_stack(id, n)
	return ix.inv.slots[ix.selected]

func _place(id: int) -> void:
	var s := _hold(id)
	ix._place(s, Items.info(id))

func test_building_blocks() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Building test", "31337", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	if Game.state != Game.State.PLAYING: return "never reached PLAYING"
	ix = main.interaction
	w = main.world
	p = main.player
	main.mobs.clear()
	await _frames(10)
	# a flat stone pad above the terrain with a wall on its north edge
	base = Vector3i(floori(p.position.x), floori(p.position.y) + 12, floori(p.position.z))
	for z in range(-6, 7):
		for x in range(-6, 7):
			w.set_block(base.x + x, base.y - 1, base.z + z, Blocks.STONE)
			for y in range(0, 6):
				w.set_block(base.x + x, base.y + y, base.z + z, Blocks.AIR)
	main.sim.clear()
	p.spawn_at(Vector3(base.x + 0.5, base.y, base.z + 3.5))
	var wall := base + Vector3i(0, 1, -3)
	w.set_block(wall.x, wall.y, wall.z, Blocks.STONE)

	# a torch on the south face of the wall: meta = 1 + direction toward the wall (north = 2)
	_aim(wall, Vector3i(0, 0, 1))
	_place(Blocks.TORCH)
	var tp := wall + Vector3i(0, 0, 1)
	if w.get_block(tp.x, tp.y, tp.z) != Blocks.TORCH: return "wall torch not placed"
	if w.get_meta_at(tp.x, tp.y, tp.z) != 3: return "wall torch meta %d, expected 3" % w.get_meta_at(tp.x, tp.y, tp.z)
	# a ladder on the east face: meta = index of the face direction (east = 3)
	_aim(wall, Vector3i(1, 0, 0))
	_place(Blocks.LADDER)
	var lp := wall + Vector3i(1, 0, 0)
	if w.get_block(lp.x, lp.y, lp.z) != Blocks.LADDER: return "ladder not placed"
	if w.get_meta_at(lp.x, lp.y, lp.z) != 3: return "ladder meta %d, expected 3" % w.get_meta_at(lp.x, lp.y, lp.z)
	var lb := Blocks.box_of(Blocks.LADDER, 3)
	if lb[3] > 0.2: return "east ladder should hug the west side of its cell: %s" % lb
	# the wall goes: both fall off
	ix.remove_block_at(wall, true)
	if w.get_block(tp.x, tp.y, tp.z) == Blocks.TORCH: return "torch stayed on a missing wall"
	if w.get_block(lp.x, lp.y, lp.z) == Blocks.LADDER: return "ladder stayed on a missing wall"

	# a door on the floor: two blocks, opens and closes both halves
	var floor_b := base + Vector3i(2, -1, 0)
	_aim(floor_b, Vector3i(0, 1, 0))
	_place(Blocks.DOOR)
	var dp := floor_b + Vector3i(0, 1, 0)
	if w.get_block(dp.x, dp.y, dp.z) != Blocks.DOOR or w.get_block(dp.x, dp.y + 1, dp.z) != Blocks.DOOR: return "door isn't two blocks"
	if not (w.get_meta_at(dp.x, dp.y + 1, dp.z) & Blocks.DOOR_TOP): return "top half not marked"
	var closed := Blocks.box_of(Blocks.DOOR, w.get_meta_at(dp.x, dp.y, dp.z))
	ix.toggle_door(dp + Vector3i(0, 1, 0))
	if not (w.get_meta_at(dp.x, dp.y, dp.z) & Blocks.DOOR_OPEN) or not (w.get_meta_at(dp.x, dp.y + 1, dp.z) & Blocks.DOOR_OPEN): return "door didn't open both halves"
	if Blocks.box_of(Blocks.DOOR, w.get_meta_at(dp.x, dp.y, dp.z)) == closed: return "open door has the same box as closed"
	ix.toggle_door(dp)
	if w.get_meta_at(dp.x, dp.y, dp.z) & Blocks.DOOR_OPEN: return "door didn't close"
	# breaking the top half takes the bottom too, and gives one door
	var doors_before := ix.inv.count(int(Data.item_ids.DOOR))
	ix.inv.slots[ix.selected] = null
	ix.remove_block_at(dp + Vector3i(0, 1, 0), true)
	if w.get_block(dp.x, dp.y, dp.z) == Blocks.DOOR: return "bottom half left behind"
	if ix.inv.count(int(Data.item_ids.DOOR)) != doors_before + 1: return "breaking a door gave %d doors" % (ix.inv.count(int(Data.item_ids.DOOR)) - doors_before)

	# slab on slab of the same kind = the full block
	var sp := base + Vector3i(-3, 0, 0)
	_aim(sp + Vector3i(0, -1, 0), Vector3i(0, 1, 0))
	_place(54)
	if w.get_block(sp.x, sp.y, sp.z) != 54: return "slab not placed"
	_aim(sp, Vector3i(0, 1, 0))
	_place(54)
	if w.get_block(sp.x, sp.y, sp.z) != Blocks.COBBLE: return "two slabs didn't make cobblestone (%s)" % Blocks.names[w.get_block(sp.x, sp.y, sp.z)]

	# climbing a ladder column
	var col := base + Vector3i(4, 0, -4)
	for y in range(0, 5):
		w.set_block(col.x, col.y + y, col.z - 1, Blocks.STONE)
		w.set_block(col.x, col.y + y, col.z, Blocks.LADDER, 0)
	await _frames(10)
	p.spawn_at(Vector3(col.x + 0.5, col.y, col.z + 0.5))
	await _frames(5)
	var y0 := p.position.y
	Input.action_press("jump")
	await _frames(50)
	Input.action_release("jump")
	print("  climbed %.2f blocks" % (p.position.y - y0))
	if p.position.y - y0 < 1.5: return "climbed only %.2f blocks" % (p.position.y - y0)
	await _frames(20)

	# a bed: spawn point by day; sleeping to morning at night
	var bp := base + Vector3i(-3, 0, 3)
	w.set_block(bp.x, bp.y, bp.z, Blocks.BED, 0)
	p.spawn_at(Vector3(base.x + 0.5, base.y, base.z + 0.5))
	main.time_of_day = 0.5
	await _frames(3)
	ix._interact("bed", bp)
	if main.survival.spawn_point.distance_to(Vector3(bp.x + 0.5, bp.y + 1, bp.z + 0.5)) > 0.01: return "bed didn't set the spawn point"
	main.time_of_day = 0.9
	await _frames(3)
	var day0: int = main.day
	ix._interact("bed", bp)
	await tree.create_timer(3.2).timeout
	if absf(main.time_of_day - main.seasons.sunrise()) > 0.02 or Game.daylight < 0.1: return "slept, but time is %.2f" % main.time_of_day
	if main.day != day0 + 1: return "sleeping through the night didn't start a new day"

	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return ""
