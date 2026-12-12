extends RefCounted
## World simulation: liquids flow with levels and stop, two sources make a third, lava + water harden,
## falling blocks, leaf decay (and player leaves staying), wheat and sapling growth, currents.
## Uses a real VoxelWorld on a flat test floor, ticking the simulation by hand.

var tree: SceneTree
var world: VoxelWorld
var sim: WorldSim
var base := Vector3i(8, 60, 8)     # a stone floor at y=60 around (8, 8)

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(Vector3(8, 70, 8), 50.0)
		var ready := 0
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if world.is_ready_at(dx * 16 + 8, dz * 16 + 8): ready += 1
		if ready == 25: break
		await tree.process_frame
	sim = WorldSim.new()
	tree.root.add_child(sim)
	sim.setup(world, null)

func _flat() -> void:
	# a clean 30×30 stone floor with 12 blocks of air above
	sim.clear()
	for z in range(base.z - 15, base.z + 16):
		for x in range(base.x - 15, base.x + 16):
			world.set_block(x, base.y, z, Blocks.STONE)
			for y in range(base.y + 1, base.y + 13):
				world.set_block(x, y, z, Blocks.AIR)
	sim.clear()   # the floor itself poked lots of blocks: start from rest

func _run(seconds: float) -> void:
	var dt := 1.0 / 20.0
	for i in int(seconds / dt):
		sim.tick(dt, 100000)
		sim._update_falling(dt)

func _b(x: int, y: int, z: int) -> int:
	return world.get_block(x, y, z)

func test_water_spreads_seven_and_stops() -> String:
	_flat()
	var p := base + Vector3i(0, 1, 0)
	world.set_block(p.x, p.y, p.z, Blocks.WATER, 0)
	_run(6.0)
	for d in range(1, 8):
		if _b(p.x + d, p.y, p.z) != Blocks.WATER: return "no water %d blocks out" % d
		if world.get_meta_at(p.x + d, p.y, p.z) != d: return "level %d at distance %d" % [world.get_meta_at(p.x + d, p.y, p.z), d]
	if _b(p.x + 8, p.y, p.z) != Blocks.AIR: return "water went past level 7"
	if not sim.pending.is_empty() and sim.heap.size() > 0:
		_run(2.0)
	if sim.pending.size() > 0: return "water never settled (%d updates pending)" % sim.pending.size()
	# removing the source drains the flow
	world.set_block(p.x, p.y, p.z, Blocks.AIR)
	_run(6.0)
	for d in range(1, 8):
		if _b(p.x + d, p.y, p.z) == Blocks.WATER:
			var row := []
			for k in range(-1, 9): row.append("%s%d" % ["W" if _b(p.x + k, p.y, p.z) == Blocks.WATER else ".", world.get_meta_at(p.x + k, p.y, p.z)])
			return "flow didn't drain at %d: %s pending %d" % [d, row, sim.pending.size()]
	return ""

func test_water_falls_and_two_sources_make_one() -> String:
	_flat()
	var p := base + Vector3i(0, 6, 0)
	world.set_block(p.x, p.y - 1, p.z + 3, Blocks.STONE)   # something not under the column
	world.set_block(p.x, p.y, p.z, Blocks.WATER, 0)
	_run(4.0)
	if _b(p.x, base.y + 1, p.z) != Blocks.WATER: return "water didn't fall to the floor"
	if not (world.get_meta_at(p.x, p.y - 1, p.z) & Blocks.FALLING): return "column isn't marked falling"
	# infinite water: two sources with a gap between them fill it with a new source
	_flat()
	var q := base + Vector3i(0, 1, 0)
	world.set_block(q.x - 1, q.y, q.z, Blocks.WATER, 0)
	world.set_block(q.x + 1, q.y, q.z, Blocks.WATER, 0)
	_run(3.0)
	if _b(q.x, q.y, q.z) != Blocks.WATER or world.get_meta_at(q.x, q.y, q.z) != 0: return "gap between two sources isn't a source"
	return ""

func test_lava_meets_water() -> String:
	_flat()
	var p := base + Vector3i(0, 1, 0)
	world.set_block(p.x, p.y, p.z, Blocks.LAVA, 0)
	world.set_block(p.x + 1, p.y, p.z, Blocks.WATER, 0)
	_run(3.0)
	if _b(p.x, p.y, p.z) != 61: return "lava source next to water became %s, not basalt" % Blocks.names[_b(p.x, p.y, p.z)]
	return ""

func test_liquid_washes_plants_and_lava_flows_short() -> String:
	_flat()
	var p := base + Vector3i(0, 1, 0)
	world.set_block(p.x + 2, p.y, p.z, Blocks.TORCH)
	world.set_block(p.x, p.y, p.z, Blocks.WATER, 0)
	_run(3.0)
	if _b(p.x + 2, p.y, p.z) != Blocks.WATER: return "torch not washed away"
	_flat()
	world.set_block(p.x, p.y, p.z, Blocks.LAVA, 0)
	_run(12.0)
	if _b(p.x + 3, p.y, p.z) != Blocks.LAVA: return "lava should reach 3 blocks"
	if _b(p.x + 4, p.y, p.z) == Blocks.LAVA: return "lava went past 3"
	return ""

func test_sand_falls() -> String:
	_flat()
	var p := base + Vector3i(2, 8, 2)
	world.set_block(p.x, p.y, p.z, Blocks.STONE)
	world.set_block(p.x, p.y + 1, p.z, Blocks.SAND)
	sim.clear()
	world.set_block(p.x, p.y, p.z, Blocks.AIR)   # pull the support
	_run(3.0)
	if _b(p.x, p.y + 1, p.z) == Blocks.SAND: return "sand hung in the air"
	if _b(p.x, base.y + 1, p.z) != Blocks.SAND: return "sand didn't land on the floor (%s)" % Blocks.names[_b(p.x, base.y + 1, p.z)]
	if not sim.falling.is_empty(): return "falling block still in flight"
	return ""

func test_leaves_decay_but_placed_leaves_stay() -> String:
	_flat()
	var p := base + Vector3i(0, 1, 0)
	for y in range(0, 4):
		world.set_block(p.x, p.y + y, p.z, Blocks.LOG)
	world.set_block(p.x + 1, p.y + 3, p.z, Blocks.LEAVES)
	world.set_block(p.x - 1, p.y + 3, p.z, Blocks.LEAVES, Blocks.LEAF_PLAYER)
	sim.clear()
	for y in range(0, 4):
		world.set_block(p.x, p.y + y, p.z, Blocks.AIR)
	_run(9.0)
	if _b(p.x + 1, p.y + 3, p.z) == Blocks.LEAVES: return "natural leaves didn't decay"
	if _b(p.x - 1, p.y + 3, p.z) != Blocks.LEAVES: return "player-placed leaves decayed"
	return ""

func test_growth_wheat_and_saplings() -> String:
	_flat()
	var p := base + Vector3i(0, 1, 0)
	world.set_block(p.x, p.y - 1, p.z, Blocks.FARMLAND)
	world.set_block(p.x, p.y, p.z, Blocks.WHEAT, 0)
	if not sim.grow(p, Blocks.WHEAT, 0, true): return "bone meal didn't grow wheat"
	if world.get_meta_at(p.x, p.y, p.z) < 3: return "wheat grew only to %d" % world.get_meta_at(p.x, p.y, p.z)
	var c := world.get_chunk(p.x >> 4, p.z >> 4)
	if not c.ticks.has((p.x & 15) + (p.z & 15) * 16 + p.y * 256): return "wheat not in the chunk's growth list"
	var s := base + Vector3i(4, 1, 4)
	world.set_block(s.x, s.y - 1, s.z, Blocks.GRASS)
	world.set_block(s.x, s.y, s.z, Blocks.OAK_SAPLING)
	if not sim.grow_tree(Blocks.OAK_SAPLING, s): return "sapling had no room"
	if _b(s.x, s.y, s.z) != Blocks.LOG: return "no trunk where the sapling was (%s)" % Blocks.names[_b(s.x, s.y, s.z)]
	var leaves := 0
	for dy in range(2, 9):
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				if Items.is_leaves(_b(s.x + dx, s.y + dy, s.z + dz)): leaves += 1
	if leaves < 10: return "tree has only %d leaves" % leaves
	return ""

func test_current_direction() -> String:
	_flat()
	var p := base + Vector3i(0, 1, 0)
	world.set_block(p.x, p.y, p.z, Blocks.WATER, 0)
	_run(4.0)
	var f := sim.flow_at(Vector3(p.x + 3.5, p.y + 0.2, p.z + 0.5))
	if f.x < 0.7: return "current at +x should push +x, got %s" % f
	if sim.flow_at(Vector3(p.x + 0.5, p.y + 0.2, p.z + 0.5)) != Vector3.ZERO: return "a source shouldn't push"
	return ""

func test_zz_cleanup() -> String:
	sim.queue_free()
	world.shutdown()
	world.queue_free()
	return ""
