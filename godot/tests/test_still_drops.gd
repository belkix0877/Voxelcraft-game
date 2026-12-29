extends RefCounted
## What lies still on the ground sleeps (entities/drops.gd: NAP): it costs next to nothing, and whatever happens to it wakes it
## before you'd see that it slept.

var tree: SceneTree
var world: VoxelWorld
var player: Player
var sim: WorldSim
var dm: DropManager
var was: int
const O := Vector3i(8, 92, 8)
const DT := 1.0 / 60.0
const SOON := 7             # ticks: about a tenth of a second

func setup(t: SceneTree) -> void:
	tree = t
	was = Game.state
	Game.state = Game.State.PLAYING
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	player = Player.new()
	sim = WorldSim.new()
	tree.root.add_child(sim)
	sim.setup(world, null)
	sim.set_physics_process(false)
	dm = DropManager.new()
	tree.root.add_child(dm)
	dm.setup(world, player, Inventory.new())
	dm.sim = sim
	dm.set_physics_process(false); dm.set_process(false)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(O), 1).x < 9:
		world.update(Vector3(O), 50.0)
		await tree.process_frame

func teardown() -> void:
	Game.state = was as Game.State
	dm.free()
	sim.free()
	player.free()
	world.free()

func _field() -> void:
	dm.clear()
	dm.inv = Inventory.new()
	for z in range(-7, 8):
		for x in range(-7, 8):
			for y in range(-3, 6): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.STONE if y < 0 else Blocks.AIR)
	player.position = Vector3(O) + Vector3(30, 0, 0)

func _on(at: Vector3i) -> Vector3: return Vector3(at) + Vector3(0.5, 0.3, 0.5)

func _ticks(n: int) -> void:
	for i in n:
		dm._perf__physics_process(DT)
		dm._perf__process(DT)

## three deep water: what it's made of says where it ends
func test_iron_sinks_and_wood_floats() -> String:
	for kind: Array in [[118, false], [4, false], [102, false], [189, false], [9, true], [133, true], [227, true], [91, true], [210, true], [241, true], [240, false]]:
		_field()
		for z in range(-3, 4):
			for x in range(-3, 4):
				for y in range(-3, 0): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.WATER)
				world.set_block(O.x + x, O.y - 4, O.z + z, Blocks.STONE)
		dm.spawn(Items.mk_stack(kind[0]), Vector3(O) + Vector3(0.5, 1.0, 0.5), Vector3.ZERO, 0.0)
		var d: Dictionary = dm.drops[0]
		_ticks(360)
		var up: float = d.body.pos.y - O.y
		var what := "%s ends %.2f from the bank's edge" % [Data.name_of(kind[0]), up]
		if kind[1] and (up < -0.7 or up > 0.3): return what + ": it should float"
		if not kind[1] and up > -2.9: return what + ": it should lie on the bottom"
		if not kind[1] and d.nap == 0 and d.body.vel != Vector3.ZERO: return what + " and never comes to rest"
		if not kind[1]:                       # and you can dive for it
			player.position = d.body.pos + Vector3(0.6, 0, 0)
			_ticks(40)
			if not dm.drops.is_empty(): return "you can't pick up the %s from the bottom" % Data.name_of(kind[0])
	return ""

## a thing that has lain there a while
func _lies(at := O, id := Blocks.PLANKS, n := 1) -> Dictionary:
	dm.spawn(Items.mk_stack(id, n), _on(at), Vector3.ZERO, 0.0)
	_ticks(90)
	return dm.drops[-1]

func test_it_sleeps() -> String:
	_field()
	var d := _lies()
	if d.nap <= 0: return "it's awake"
	var at: Vector3 = d.body.pos
	if at.y != float(O.y): return "it lies at %s" % at
	var steps := 0
	for i in 60:
		_ticks(1)
		steps += int(d.nap == DropManager.NAP)
	if steps > 60 / DropManager.NAP + 1: return "%d steps in a second" % steps
	return "" if d.body.pos == at else "it moved in its sleep"

func test_nothing_hangs_in_the_air() -> String:
	for off in DropManager.NAP:                                # whenever in its sleep it happens
		_field()
		var d := _lies()
		_ticks(off)
		world.set_block(O.x, O.y - 1, O.z, Blocks.AIR)
		_ticks(SOON)
		if d.body.pos.y >= O.y: return "it hangs over the hole"
		_ticks(60)
		if d.body.pos.y != float(O.y - 1): return "it fell to %.2f" % d.body.pos.y
	return ""

func test_what_comes_into_it() -> String:
	_field()
	var d := _lies()
	world.set_block(O.x, O.y, O.z, Blocks.SAND)                # sand that lands there, or what you build
	_ticks(SOON)
	if d.body.pos.y < O.y + 1: return "it's inside the block: %s" % d.body.pos
	_field()
	d = _lies()
	world.set_block(O.x, O.y, O.z, Blocks.DOOR, 0)             # a door, shut and opened
	world.set_block(O.x, O.y + 1, O.z, Blocks.DOOR, Blocks.DOOR_TOP)
	_ticks(60)
	var shut: Vector3 = d.body.pos
	for m in [4, 0, 4]:
		world.set_meta_at(O.x, O.y, O.z, m)
		world.set_meta_at(O.x, O.y + 1, O.z, m | Blocks.DOOR_TOP)
		_ticks(60)
	if d.body.pos.y < O.y or d.body.pos.distance_to(shut) > 3.0: return "the door threw it from %s to %s" % [shut, d.body.pos]
	return ""

func test_water_takes_it() -> String:
	_field()
	var d := _lies()
	for x in range(0, 5): world.set_block(O.x + x, O.y, O.z, Blocks.WATER, x)     # it runs away from its spring at O
	for x in range(-1, 6):
		for z in [-1, 1]: world.set_block(O.x + x, O.y, O.z + z, Blocks.STONE)
	var at: Vector3 = d.body.pos
	_ticks(SOON)
	if not d.body.in_liquid: return "it sleeps in the water"
	_ticks(120)
	if sim.flow_at(at + Vector3(0, 0.1, 0)).length() > 0.05 and absf(d.body.pos.x - at.x) < 0.3: return "the current leaves it: %s, was %s" % [d.body.pos, at]
	if d.nap > 0 and d.body.in_liquid: return "it went to sleep in the water"
	_field()
	_lies()
	world.set_block(O.x, O.y, O.z, Blocks.LAVA)
	_ticks(SOON)
	return "" if dm.drops.is_empty() else "the lava leaves it alone"

func test_they_still_come_together() -> String:
	_field()
	_lies(O, Blocks.PLANKS, 5)
	_lies(O + Vector3i(3, 0, 0), Blocks.PLANKS, 7)
	if dm.drops.size() != 2: return "they merged three blocks apart"
	dm.spawn(Items.mk_stack(Blocks.PLANKS, 2), _on(O) + Vector3(0.4, 0.5, 0), Vector3.ZERO, 0.0)
	_ticks(90)
	if dm.drops.size() != 2: return "%d heaps" % dm.drops.size()
	var n := 0
	for d in dm.drops: n += int(d.stack.count)
	if n != 14: return "%d planks of 14" % n
	# two that slept too far apart, moved together by somebody
	dm.drops[0].body.pos = dm.drops[1].body.pos + Vector3(0.3, 0, 0)
	_ticks(60)
	return "" if dm.drops.size() == 1 and int(dm.drops[0].stack.count) == 14 else "moved together they stay two"

func test_picked_up_at_once() -> String:
	_field()
	var d := _lies()
	if d.nap <= 1: _ticks(1)
	player.position = d.body.pos + Vector3(1.0, 0, 0)
	var x: float = d.body.pos.x
	_ticks(1)
	if d.body.pos.x <= x: return "it doesn't come at once"
	_ticks(60)
	if not dm.drops.is_empty() or dm.inv.count(Blocks.PLANKS) != 1: return "it isn't picked up"
	# no room for it: it stays; as soon as there is, it comes
	_field()
	for i in dm.inv.slots.size(): dm.inv.slots[i] = Items.mk_stack(Blocks.DIRT, 64)
	player.position = Vector3(O) + Vector3(1.2, 0, 0.5)
	_lies()
	if dm.drops.size() != 1: return "taken with no room for it"
	dm.inv.slots[4] = null
	_ticks(60)
	return "" if dm.drops.is_empty() else "there's room and it stays"

func test_your_mossling_tosses_it() -> String:
	_field()
	var d := _lies()
	if d.nap <= 1: _ticks(1)
	Mossling.toss_to(d, Vector3(O) + Vector3(4.5, 0, 0.5))
	_ticks(1)
	if d.body.pos.x <= O.x + 0.5: return "it lies on"
	_ticks(90)
	return "" if d.body.pos.x > O.x + 3 and d.nap > 0 else "it came down at %s" % d.body.pos

func test_a_lamp_beside_it() -> String:
	_field()
	for x in range(-3, 4):
		for z in range(-3, 4): world.set_block(O.x + x, O.y + 3, O.z + z, Blocks.STONE)
	var d := _lies()
	_ticks(60)
	var dark: Vector2 = d.light
	world.set_block(O.x + 1, O.y, O.z, Blocks.TORCH)
	_ticks(50)
	if d.light.y <= dark.y + 8.0: return "the torch doesn't light it: %s, was %s" % [d.light, dark]
	world.set_block(O.x + 1, O.y, O.z, Blocks.AIR)
	_ticks(50)
	return "" if d.light.y == dark.y else "it still shines: %s" % d.light
