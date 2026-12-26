extends RefCounted
## The year in a field, a glasshouse and the calendar (world/farming.gd, world/almanac.gd).

var tree: SceneTree
var world: VoxelWorld
var sim: WorldSim
var seasons: Seasons
const O := Vector3i(8, 108, 8)
const SUMMER := 15.0             # days after a world's first
const AUTUMN := 27.0
const WINTER := 45.0
const NORTH := 62.0              # (this spot is a mild one: nearer the equator it never freezes)

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame
	sim = WorldSim.new()
	tree.root.add_child(sim)
	sim.setup(world, null)
	seasons = Seasons.new(world, {"day": 1, "time": 0.5})
	seasons.lat = NORTH

## a stone floor with open sky, a wheat field of 5 x 5, and over it a roof of `roof`
func _field(roof := Blocks.AIR) -> void:
	for z in range(-4, 5):
		for x in range(-4, 5):
			for y in range(0, 12): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)
			world.set_block(O.x + x, O.y - 1, O.z + z, Blocks.FARMLAND)
			world.set_block(O.x + x, O.y + 4, O.z + z, roof)
	for z in range(-2, 3):
		for x in range(-2, 3): world.set_block(O.x + x, O.y, O.z + z, Blocks.WHEAT, 0)

## how far the field came in 4 rounds of growing, on average
func _grown(day: float) -> float:
	seasons.today = 1.5 + day
	var was := Game.daylight
	Game.daylight = 1.0
	var sum := 0
	for i in 4:
		for z in range(-2, 3):
			for x in range(-2, 3):
				var p := O + Vector3i(x, 0, z)
				sim.grow(p, Blocks.WHEAT, world.get_meta_at(p.x, p.y, p.z))
	for z in range(-2, 3):
		for x in range(-2, 3): sum += world.get_meta_at(O.x + x, O.y, O.z + z)
	Game.daylight = was
	return sum / 25.0

func test_a_field_through_the_year() -> String:
	seed(5)
	_field()
	seasons.today = 1.5 + WINTER
	if not seasons.freezing(O.x, O.y, O.z): return "the test's winter is too mild: %.2f" % seasons.warmth_now(O.x, O.y, O.z)
	var summer := _grown(SUMMER)
	_field()
	var winter := _grown(WINTER)
	_field(Blocks.GLASS)
	var glass := _grown(WINTER)
	_field(Blocks.LEAVES)
	var tree_over := _grown(WINTER)
	seasons.today = 1.5
	if winter != 0.0: return "in the frost it grew %.2f" % winter
	if summer < 4.2: return "in summer it grew only %.2f in 4 rounds" % summer
	if glass < 1.4 or glass > 3.4: return "a glasshouse in winter grew %.2f" % glass
	return "" if tree_over == 0.0 else "leaves kept the frost out"

func test_bone_meal_waits_for_warmth_too() -> String:
	_field()
	seasons.today = 1.5 + WINTER
	var cold := sim.grow(O, Blocks.WHEAT, 0, true)
	_field(Blocks.GLASS)
	var inside := sim.grow(O, Blocks.WHEAT, 0, true)
	seasons.today = 1.5
	return "" if not cold and inside else "in the frost %s, under glass %s" % [cold, inside]

func test_the_autumn_harvest_is_richest() -> String:
	seed(9)
	var got := {}
	for d in [SUMMER, AUTUMN]:
		seasons.today = 1.5 + d
		var n := 0
		for i in 200: n += int(Farming.harvest(Blocks.WHEAT, 7, Items.block_drops(Blocks.WHEAT, 7, 0.5, null))[0][1])
		got[d] = n
	var green := Farming.harvest(Blocks.WHEAT, 3, Items.block_drops(Blocks.WHEAT, 3, 0.5, null))
	seasons.today = 1.5
	if got[SUMMER] != 200: return "200 plants gave %d in summer" % got[SUMMER]
	if got[AUTUMN] < 270 or got[AUTUMN] > 330: return "200 plants gave %d in autumn" % got[AUTUMN]
	return "" if green.size() == 1 and int(green[0][1]) == 1 else "a green plant gave %s" % [green]

func test_a_season_is_told_once_when_it_turns() -> String:
	var said: Array = []
	var signs: Array = []
	var hear := func(d: Dictionary) -> void: said.append(String(d.text))
	var see := func(d: Dictionary) -> void: signs.append(String(d.sign))
	Events.on("toast", hear)
	Events.on("sky_sign", see)
	_field()
	var p := Player.new()
	p.world = world
	p.position = Vector3(O) + Vector3(3.5, 0, 3.5)
	var a := Almanac.new()
	a.setup(seasons, p)
	seasons.today = 1.5
	a.look()                                    # the season you come into isn't news
	for d in [2.0, SUMMER, SUMMER + 0.1, AUTUMN]:
		seasons.today = 1.5 + d
		a.look()
	seasons.lat = -35.0                          # over the equator it's another season, and no news
	a.look()
	seasons.lat = NORTH
	a.look()
	var before := signs.size()
	seasons.today = 1.5 + WINTER
	seasons.settle()
	a.look()
	var in_the_air := signs.size() > before
	p.on_ground = true
	a.look()
	var open := signs.duplicate()
	_field(Blocks.PLANKS)
	a.look()
	var under := signs.size() - open.size()
	Events.off("toast", hear)
	Events.off("sky_sign", see)
	a.free()
	p.free()
	seasons.today = 1.5
	seasons.settle()
	if said != [Almanac.TURNS[1], Almanac.TURNS[2], Almanac.TURNS[3]]: return "said %s" % [said]
	if before != 0 or open != ["first_snow"]: return "first snow: %d before, then %s" % [before, open]
	if in_the_air: return "it told somebody in the air of the snow"
	return "" if under == 0 else "it saw the snow through a roof"

## past a polar circle it's the light that turns, not the harvest
func test_the_poles_have_their_own_seasons_news() -> String:
	var said := []
	var hear := func(d: Dictionary) -> void: said.append(String(d.text))
	Events.on("toast", hear)
	var p := Player.new()
	p.world = world
	p.position = Vector3(O) + Vector3(3.5, 0, 3.5)
	var a := Almanac.new()
	a.setup(seasons, p)
	seasons.lat = 80.0
	for d in [0.0, SUMMER, AUTUMN, WINTER]:
		seasons.today = 1.5 + d
		a.look()
	Events.off("toast", hear)
	a.free()
	p.free()
	seasons.lat = NORTH
	seasons.today = 1.5
	seasons.settle()
	return "" if said == [Almanac.POLAR_TURNS[1], Almanac.POLAR_TURNS[2], Almanac.POLAR_TURNS[3]] else "said %s" % [said]

func test_the_card_tells_the_date() -> String:
	var card: Button = load("res://ui/world_card.gd").new({"id": "none", "day": 21, "date": "Autumn, the 3rd of Harvest", "played": 12000.0}, "Normal")
	var now := String((card.find_child("Now", true, false) as Label).text)
	var sub := String((card.find_child("Sub", true, false) as Label).text)
	card.free()
	return "" if now == "Day 21  ·  Autumn, the 3rd of Harvest" and sub.begins_with("3 h 20 min played") and sub.ends_with("Survival  ·  Normal") else "%s / %s" % [now, sub]

func test_zz_cleanup() -> String:
	seasons.stop()
	seasons.world = null
	sim.queue_free()
	world.queue_free()
	await tree.process_frame
	return ""
