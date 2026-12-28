extends RefCounted
## The land's own rivers run: the way they go (WorldGen.river_way) and what that does to things in the water (WorldSim.flow_at).

var tree: SceneTree
var world: VoxelWorld
var sim: WorldSim
var mid := Vector3i.ZERO           # a block at the top of the water, in mid-stream

func setup(t: SceneTree) -> void: tree = t

func teardown() -> void:
	if sim != null: sim.free()
	if world != null: world.free()

func test_the_way_they_go() -> String:
	for s in [4242, 7, 99]:
		var gen := WorldGen.new(s)
		var again := WorldGen.new(s)
		seed(s)
		var went: Array[int] = []
		var strong := 0
		var from_sea := 0
		while went.size() < 80:
			var x := randi_range(-6000, 6000)
			var z := randi_range(-6000, 6000)
			var bed: float = gen._column(x, z)[WorldGen.C_RIVER]
			var w := gen.river_way(x, z)
			if w.length() > 1.001: return "a river of strength %.2f" % w.length()
			if bed < 0.35 and w != Vector2.ZERO: return "water runs outside a river's bed, at %d, %d" % [x, z]
			if w != again.river_way(x, z): return "two answers for the same place"
			if bed < 0.7: continue
			if w.length() > 0.5: strong += 1
			# go with it: it carries on, and never against itself
			var at := Vector2(x, z)
			var n := 0
			while n < 200:
				w = gen.river_way(at.x, at.y)
				if w.length() < 0.05: break
				at += w.normalized()
				n += 1
			went.append(n)
			# and back up it: strong water never comes straight out of the sea
			at = Vector2(x, z)
			for i in 400:
				w = gen.river_way(at.x, at.y)
				if w.length() < 0.05: break
				if w.length() > 0.6 and gen._column(at.x, at.y)[WorldGen.C_CONT] < 0.06:
					from_sea += 1
					break
				at -= w.normalized()
		went.sort()
		if went[40] < 60: return "seed %d: half the rivers don't carry you %d blocks" % [s, went[40]]
		if strong < 50: return "seed %d: only %d of 80 mid-streams run well" % [s, strong]
		if from_sea > 8: return "seed %d: %d of 80 rivers pour out of the sea" % [s, from_sea]
	return ""

func test_what_they_carry() -> String:
	world = VoxelWorld.new(4242)
	world.render_distance = 2
	tree.root.add_child(world)
	seed(1)
	for i in 100000:
		var x := randi_range(-2000, 2000)
		var z := randi_range(-2000, 2000)
		if world.gen.river_way(x + 0.5, z + 0.5).length() > 0.9 and int(world.gen.column_info(x, z).x) <= Blocks.SEA - 3:
			mid = Vector3i(x, Blocks.SEA, z)
			break
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and not (world.is_ready_at(mid.x - 16, mid.z - 16) and world.is_ready_at(mid.x + 16, mid.z + 16) and world.is_ready_at(mid.x - 16, mid.z + 16) and world.is_ready_at(mid.x + 16, mid.z - 16)):
		world.update(Vector3(mid) + Vector3(0, 10, 0), 50.0)
		await tree.process_frame
	sim = WorldSim.new()
	tree.root.add_child(sim)
	sim.setup(world, null)
	if world.get_block(mid.x, mid.y, mid.z) != Blocks.WATER: return "no water in the river: %d" % world.get_block(mid.x, mid.y, mid.z)
	var here := Vector3(mid) + Vector3(0.5, 0.5, 0.5)
	var f := sim.flow_at(here)
	if f.length() < 0.5 or f.length() > 0.75 or f.y != 0.0: return "mid-stream pushes %s" % f
	var way := Vector2(f.x, f.z).normalized()
	# a dropped thing goes with it
	var drops := DropManager.new()
	tree.root.add_child(drops)
	drops.setup(world, null, null)
	drops.sim = sim
	drops.spawn({"id": Blocks.PLANKS, "count": 1}, here, Vector3.ZERO)
	var was := Game.state
	Game.state = Game.State.PLAYING
	for i in 120: drops._physics_process(1.0 / 60.0)
	Game.state = was
	var gone: Vector3 = drops.drops[0].body.pos - here
	drops.free()
	if Vector2(gone.x, gone.z).dot(way) < 0.8: return "a dropped thing went %s in 2 s, the river runs %s" % [gone, way]
	# a creature goes with it, and gets itself out; a dead one drifts on
	var mm := MobManager.new()
	tree.root.add_child(mm)
	var who := Player.new()
	who.position = here + Vector3(0, 12, 0)
	who.creative = true
	mm.setup(world, who)
	mm.sim = sim
	mm.spawning = false
	var pig := mm.spawn("pig", here - Vector3(0, 0.5, 0))
	pig._bank_t = 99.0
	pig.ai_t = 99.0
	pig.walking = false
	for i in 90: mm.tick(1.0 / 60.0)
	var went := Vector2(pig.body.pos.x - here.x, pig.body.pos.z - here.z)
	if went.dot(way) < 1.0: return "a pig in the river went %s, the river runs %s" % [went, way]
	pig._bank_t = 0.0
	pig.ai_t = 0.0
	var out := false
	for i in 60 * 40:
		mm.tick(1.0 / 60.0)
		if pig.body.on_ground and not pig.body.in_liquid:
			out = true
			break
	if not out: return "a pig never got out of the river"
	var z := mm.spawn("zombie", here - Vector3(0, 1.0, 0))
	mm.hit(z, 99.0, here - Vector3(way.x, 0, way.y), false)
	for i in 50: mm.tick(1.0 / 60.0)
	went = Vector2(z.body.pos.x - here.x, z.body.pos.z - here.z)
	mm.free()
	who.free()
	if went.dot(way) < 0.7: return "a body in the river went %s" % went
	# slack behind a stone, and none into it
	var up := Vector3i(floori(here.x - way.x), mid.y, floori(here.z - way.y))
	world.set_block(up.x, up.y, up.z, Blocks.STONE)
	if sim.flow_at(here).length() > f.length() * 0.3: return "no slack water behind a stone: %s" % sim.flow_at(here)
	world.set_block(up.x, up.y, up.z, Blocks.WATER)
	for d in [Vector3i(int(signf(f.x)), 0, 0), Vector3i(0, 0, int(signf(f.z)))]: world.set_block(mid.x + d.x, mid.y, mid.z + d.z, Blocks.STONE)
	if sim.flow_at(here) != Vector3.ZERO: return "it pushes into the rock: %s" % sim.flow_at(here)
	for d in [Vector3i(int(signf(f.x)), 0, 0), Vector3i(0, 0, int(signf(f.z)))]: world.set_block(mid.x + d.x, mid.y, mid.z + d.z, Blocks.WATER)
	if not sim.flow_at(here).is_equal_approx(f): return "the stones are gone, the river isn't back"
	# none under ice, none in a pond of your own above it
	world.set_block(mid.x, mid.y, mid.z, Blocks.ICE)
	if sim.flow_at(here + Vector3.DOWN) != Vector3.ZERO: return "it runs under the ice"
	world.set_block(mid.x, mid.y + 6, mid.z, Blocks.WATER)
	if sim.flow_at(here + Vector3(0, 6, 0)) != Vector3.ZERO: return "a pond of your own runs"
	return ""
