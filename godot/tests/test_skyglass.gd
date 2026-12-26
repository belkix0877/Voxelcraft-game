extends RefCounted
## The polar winter's lights and the glass they leave (world/skyglass.gd).

const NIGHT := 45.0                     # the shortest day of the northern year
const O := Vector3i(8, 108, 8)

var tree: SceneTree
var world: VoxelWorld
var sim: WorldSim
var seasons: Seasons
var p: Player

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99, 4)
	world.render_distance = 3
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 2).x < 25:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame
	sim = WorldSim.new()
	tree.root.add_child(sim)
	sim.setup(world, null)
	seasons = Seasons.new(world, {"day": 1, "time": 0.5})
	p = Player.new()
	p.world = world

func _at(lat: float, year_day: float) -> void:
	seasons.lat = lat
	seasons.over = true
	seasons.today = 1.0 + fposmod(year_day - seasons.from, 60.0)

func _brightest(lat: float, day: float) -> float:
	var top := 0.0
	for h in 48:
		_at(lat, day + h / 48.0)
		top = maxf(top, Skyglass.lights(seasons, fposmod(seasons.today, 1.0), 1.0))
	return top

func test_a_lights_only_while_the_sun_stays_away() -> String:
	if _brightest(80.0, NIGHT) < 0.8: return "no lights in the polar night: %.2f" % _brightest(80.0, NIGHT)
	if _brightest(-80.0, 15.0) < 0.8: return "none in the southern one"
	for c: Array in [[80.0, 15.0], [80.0, 0.0], [-80.0, NIGHT], [60.0, NIGHT], [35.0, NIGHT], [0.0, NIGHT]]:
		if _brightest(c[0], c[1]) > 0.0: return "lights at %d on day %d" % [c[0], c[1]]
	_at(80.0, NIGHT)
	for h in 24:
		if Skyglass.lights(seasons, h / 24.0, 0.0) > 0.0: return "lights through a closed sky"
	seasons.over = false
	if Skyglass.lights(seasons, 0.0, 1.0) > 0.0: return "lights in another dimension"
	seasons.over = true
	world.gen_version = 3
	var old := Skyglass.lights(seasons, 0.0, 1.0)
	world.gen_version = 4
	return "" if old == 0.0 else "lights in a 1.2 world"

## a snowfield 80 blocks across in the air over the loaded land
func _snow() -> void:
	for z in range(-12, 24):
		for x in range(-12, 24):
			world.set_block(x, O.y, z, Blocks.ICE if x > 12 else Blocks.SNOW_GRASS)

func test_b_panes_come_and_go() -> String:
	seed(3)
	_snow()
	_at(80.0, NIGHT)
	p.position = Vector3(6, O.y + 1, 6)
	var g := Skyglass.new(world, seasons, p)
	for i in 600: g.update(1.0, 0.2)
	if not g.panes.is_empty(): return "panes under faint lights"
	for i in 900: g.update(1.0, 1.0)
	var n := g.panes.size()
	if n < 5 or n > Skyglass.A_DAY: return "%d panes in a day" % n
	var kinds := {}
	for q: Vector3i in g.panes:
		kinds[world.get_meta_at(q.x, q.y, q.z)] = true
		if world.get_block(q.x, q.y, q.z) != Blocks.SKYGLASS: return "no pane at %s" % q
		if world.get_block(q.x, q.y + 1, q.z) != Blocks.AIR: return "a pane under something"
		if Vector2(q.x - 6, q.z - 6).length() < Skyglass.NEAR - 3.0: return "a pane at your feet"
	# saved and opened again
	g = Skyglass.new(world, seasons, p, JSON.parse_string(JSON.stringify(g.to_dict())))
	if g.panes.size() != n or g._made != n: return "%d of %d panes after loading" % [g.panes.size(), n]
	# one is taken, and put down again where another lay: that one stays
	var mine: Vector3i = g.panes.keys()[0]
	world.set_block(mine.x, mine.y, mine.z, Blocks.SKYGLASS, 0)
	for i in 60: g.update(1.0, 0.0)
	if g.panes.size() != n: return "they melt in the dark"
	_at(80.0, 15.0)
	for i in 60: g.update(1.0, 0.0)
	if not g.panes.is_empty(): return "%d left in summer" % g.panes.size()
	var left := 0
	for z in range(-12, 24):
		for x in range(-12, 24):
			var id := world.get_block(x, O.y, z)
			if id == Blocks.SKYGLASS: left += 1
			elif id != (Blocks.ICE if x > 12 else Blocks.SNOW_GRASS): return "the ground isn't what it was at %d %d: %d" % [x, z, id]
	print("    %d panes, on %s" % [n, kinds.keys()])
	return "" if left == 1 else "%d panes stay, not the one put down" % left

func test_c_never_on_what_somebody_built() -> String:
	_at(80.0, NIGHT)
	var g := Skyglass.new(world, seasons, p)
	for id in [Blocks.PLANKS, Blocks.COBBLE, Blocks.FARMLAND, Blocks.GLASS, Blocks.STONE, Blocks.WATER, Blocks.SKYGLASS]:
		world.set_block(4, O.y, 4, id)
		if g.set_pane(Vector3i(4, O.y, 4)): return "%s turned to glass" % Blocks.names[id]
	world.set_block(4, O.y, 4, Blocks.ICE, Frost.MARK)
	if g.set_pane(Vector3i(4, O.y, 4)): return "winter's own ice turned to glass"
	return ""

func test_d_it_drops_itself() -> String:
	for meta in 4:
		if Items.block_drops(Blocks.SKYGLASS, meta, 0.5, null) != [[Blocks.SKYGLASS, 1]]: return "it drops %s" % [Items.block_drops(Blocks.SKYGLASS, meta, 0.5, null)]
	return ""

## one in the ground glows a little, one put down gives its whole light
func test_f_how_bright() -> String:
	for y in range(1, 6): world.set_block(20, O.y + y, 20, Blocks.AIR)
	var got := []
	for meta in [Skyglass.SNOW, 0]:
		world.set_block(20, O.y, 20, Blocks.AIR)
		world.set_block(20, O.y, 20, Blocks.SKYGLASS, meta)
		got.append(world.approx_light(Vector3(20.5, O.y + 1.5, 20.5)).y)
	return "" if got == [Skyglass.FAINT - 1.0, 10.0] else "%s" % [got]

## a field under a roof of it grows in the polar night, with no torch; under plain glass it doesn't
func test_e_a_field_under_it() -> String:
	_at(80.0, NIGHT)
	var was := Game.daylight
	Game.daylight = 0.0
	var got := []
	for roof: int in [Blocks.GLASS, Blocks.SKYGLASS]:
		for z in range(4, 9):
			for x in range(4, 9):
				world.set_block(x, O.y, z, Blocks.FARMLAND)
				world.set_block(x, O.y + 1, z, Blocks.WHEAT, 0)
				world.set_block(x, O.y + 4, z, roof)
		seed(8)
		var sum := 0
		for i in 8:
			for z in range(4, 9):
				for x in range(4, 9): sim.grow(Vector3i(x, O.y + 1, z), Blocks.WHEAT, world.get_meta_at(x, O.y + 1, z))
		for z in range(4, 9):
			for x in range(4, 9): sum += world.get_meta_at(x, O.y + 1, z)
		got.append(sum / 25.0)
		if not Farming.under_glass(world, Vector3i(6, O.y + 1, 6)): return "%s is no glass roof" % Blocks.names[roof]
	Game.daylight = was
	print("    wheat after 8 rounds in the dark: %s" % [got])
	if got[0] > 0.0: return "it grows in the dark under plain glass"
	return "" if got[1] > 3.0 else "it hardly grows: %.1f" % got[1]
