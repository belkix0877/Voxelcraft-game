extends RefCounted
## The Tide (world/tide.gd): the Mire Warden's rising water, in a sealed round chamber as big as the design's (29
## across). The sheet of water glides, the blocks follow a layer
## at a time and no further, and it never gets out. It leaves what you build alone, refills what you break,
## drains fully from a funnel at the crack, hands the chamber back to the normal water, and does a little each tick.

const R := 14
const H := 10
const DT := 1.0 / 60.0

var tree: SceneTree
var world: VoxelWorld
var sim: WorldSim
var tide: Tide
var c := Vector3i(8, 61, 8)        # the middle cell of the lowest layer of air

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
	sim.set_physics_process(false)
	tide = Tide.new()
	tree.root.add_child(tide)
	tide.setup(world, sim)
	tide.set_physics_process(false)

## stone all round, air inside, two blocks of air outside the walls to catch a leak
func _chamber() -> void:
	tide.let_go()
	for dz in range(-R - 4, R + 5):
		for dx in range(-R - 4, R + 5):
			var d2 := dx * dx + dz * dz
			var inside := d2 <= R * R
			var wall := not inside and d2 <= (R + 2) * (R + 2)
			for y in range(c.y - 1, c.y + H + 1):
				var solid := wall or y == c.y - 1 or (inside and y == c.y + H)
				world.set_block(c.x + dx, y, c.z + dz, Blocks.STONE if solid else Blocks.AIR)
	sim.clear()
	tide.hold(c, R, H)

func _run(seconds: float, until_idle := false) -> void:
	for i in int(seconds / DT):
		tide.tick(DT)
		sim.tick(DT, 100000)
		if until_idle and not tide.busy():
			return

## [water inside, water outside, cells below `level` that are neither water nor solid]
func _count(level: int) -> Array:
	var inside := 0
	var outside := 0
	var gaps := 0
	for dz in range(-R - 4, R + 5):
		for dx in range(-R - 4, R + 5):
			for y in range(c.y, c.y + H):
				var id := world.get_block(c.x + dx, y, c.z + dz)
				if dx * dx + dz * dz <= R * R:
					if id == Blocks.WATER: inside += 1
					elif y < c.y + level and Blocks.solid[id] == 0: gaps += 1
				elif id == Blocks.WATER: outside += 1
	return [inside, outside, gaps]

func test_rises_layer_by_layer() -> String:
	_chamber()
	var cols := tide._cols.size()
	var told := [0]
	var cb := func() -> void: told[0] += 1
	tide.risen.connect(cb)
	tide.rise(3, 6.0)
	_run(1.0)
	if absf(tide._line - 0.5) > 0.03 or not tide._sheet.visible: return "after 1 s the water line is at %.2f" % tide._line
	if _count(0)[0] != 0: return "blocks before the first layer is full"
	_run(1.1)
	if _count(1) != [cols, 0, 0] or tide.level != 1: return "after 2 s: %s, level %d" % [_count(1), tide.level]
	_run(6.0)
	tide.risen.disconnect(cb)
	var n := _count(3)
	if n != [cols * 3, 0, 0]: return "after 6 s: inside, outside, gaps %s, wanted %d, 0, 0" % [n, cols * 3]
	if tide.level != 3 or told[0] != 1: return "level %d, told %d times" % [tide.level, told[0]]
	# left alone for a long time it neither spreads nor falls
	_run(20.0)
	if _count(3) != n: return "it moved by itself: %s" % [_count(3)]
	if not sim.pending.is_empty(): return "the normal simulation is busy with it (%d)" % sim.pending.size()
	if not (absf(tide.surface() - (c.y + 2.0 + Blocks.fluid_height(Blocks.WATER, 0))) < 0.001): return "surface at %f" % tide.surface()
	tide.rise(99, 6.0)
	_run(8.0)
	return "" if tide.level == H and _count(H)[1] == 0 else "to the top: level %d, %s" % [tide.level, _count(H)]

func test_building_in_it() -> String:
	_chamber()
	var tower := c + Vector3i(3, 0, 0)
	for y in 5: world.set_block(tower.x, tower.y + y, tower.z, Blocks.COBBLE)
	world.set_block(c.x - 4, c.y, c.z, Blocks.TORCH)
	world.set_block(c.x - 6, c.y, c.z, Blocks.LAVA)
	tide.rise(3, 2.0)
	_run(3.0)
	for y in 5:
		if world.get_block(tower.x, tower.y + y, tower.z) != Blocks.COBBLE: return "the tide took the tower"
	if world.get_block(c.x - 4, c.y, c.z) != Blocks.WATER: return "a torch keeps the water out"
	if world.get_block(c.x - 6, c.y, c.z) != 61: return "lava under water is %d, not basalt" % world.get_block(c.x - 6, c.y, c.z)
	if tide.wet(Vector3(tower.x + 0.5, tower.y + 5, tower.z + 0.5)): return "wet on top of a tower above the water"
	if not tide.wet(Vector3(c.x + 0.5, c.y + 2.5, c.z + 0.5)): return "dry while swimming"
	# break it under the water line: it fills; above: it doesn't
	world.set_block(tower.x, tower.y + 1, tower.z, Blocks.AIR)
	world.set_block(tower.x, tower.y + 4, tower.z, Blocks.AIR)
	_run(0.1)
	if world.get_block(tower.x, tower.y + 1, tower.z) != Blocks.AIR: return "it refilled at once"
	_run(0.5)
	if world.get_block(tower.x, tower.y + 1, tower.z) != Blocks.WATER: return "the hole under water stayed dry"
	if world.get_block(tower.x, tower.y + 4, tower.z) != Blocks.AIR: return "water above the water line"
	return ""

func test_drains_from_the_crack() -> String:
	_chamber()
	tide.rise(9, 1.0)
	_run(3.0)
	if tide.level != 9: return "didn't fill (level %d)" % tide.level
	var crack := c + Vector3i(10, 0, 0)
	var told := [0]
	var cb := func() -> void: told[0] += 1
	tide.drained.connect(cb)
	tide.drain(crack, 8.0)
	_run(4.0)
	if absf(tide._line - 4.5) > 0.05: return "half way through the drain the line is at %.2f" % tide._line
	var n: int = _count(0)[0] / tide._cols.size()
	if n > 5 or n < 3: return "%d layers of blocks under a line at 4.5" % n
	var dip := tide._sheet.mesh.get_aabb()
	if dip.size.y < 0.5 or dip.position.y > -0.5: return "no dip at the crack"
	# a bucket emptied into it at the last moment goes too
	world.set_block(c.x, c.y, c.z - 13, Blocks.WATER)
	_run(5.0, true)
	tide.drained.disconnect(cb)
	if _count(0) != [0, 0, 0]: return "left behind: %s" % [_count(0)]
	if told[0] != 1 or tide.held or not sim.still.is_empty(): return "told %d times, still held %s" % [told[0], tide.held]
	# and ordinary water flows here again
	world.set_block(c.x, c.y, c.z, Blocks.WATER)
	_run(2.0)
	return "" if world.get_block(c.x + 2, c.y, c.z) == Blocks.WATER else "ordinary water no longer flows here"

## a world saved mid-fight: the water is there, no Tide is
func test_clears_a_saved_flood() -> String:
	_chamber()
	tide.rise(4, 1.0)
	_run(2.0)
	tide.let_go()
	tide.hold(c, R, H)
	if not tide.has_water(): return "doesn't see the old water"
	tide.drain(c, 1.0)
	_run(2.0)
	return "" if _count(0) == [0, 0, 0] else "left behind: %s" % [_count(0)]

## measured again when it's over the limit: a busy moment on the machine doesn't come twice, a slow tide does
func test_cost_of_a_tick() -> String:
	var ms := await _worst_tick()
	if ms >= 25.0:
		ms = minf(ms, await _worst_tick())
	return "" if ms < 25.0 else "a tick took %.1f ms, twice over" % ms

func _worst_tick() -> float:
	_chamber()
	var worst_ms := 0.0
	var worst_world := 0.0
	for phase in 2:
		var s0 := Time.get_ticks_usec()
		if phase == 0: tide.rise(3, 6.0)
		else: tide.drain(c, 4.0)
		print("  tide: %s starts in %.1f ms" % ["rise" if phase == 0 else "drain", (Time.get_ticks_usec() - s0) / 1000.0])
		while tide.busy():
			var t0 := Time.get_ticks_usec()
			tide.tick(DT)
			var t1 := Time.get_ticks_usec()
			world.update(Vector3(8, 70, 8))
			worst_ms = maxf(worst_ms, (t1 - t0) / 1000.0)
			worst_world = maxf(worst_world, (Time.get_ticks_usec() - t1) / 1000.0)
			await tree.process_frame
	print("  tide: worst tick %.1f ms, worst world update beside it %.1f ms" % [worst_ms, worst_world])
	return worst_ms

func test_zz_cleanup() -> String:
	tide.queue_free()
	sim.queue_free()
	world.queue_free()
	await tree.process_frame
	return ""
