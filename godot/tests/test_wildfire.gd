extends RefCounted
## Lightning and what it sets alight (world/lightning.gd, world/wildfire.gd), by the player's own rules: a struck tree burns
## down to its trunk even in the rain; a plank roof catches half the time, and rain puts it out after five seconds, unharmed.

var tree: SceneTree
var world: VoxelWorld
var fire: Wildfire
const O := Vector3i(8, 90, 8)

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame

func _flat() -> void:
	for z in range(-10, 11):
		for x in range(-10, 11):
			world.set_block(O.x + x, O.y - 1, O.z + z, Blocks.STONE)
			for y in range(0, 14): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)
	if fire != null: fire.free()
	fire = Wildfire.new()
	tree.root.add_child(fire)
	fire.setup(world, null)

func _burn(secs: float) -> void:
	for i in int(secs * 10): fire.update(0.1)

func _count(ids: Array) -> int:
	var n := 0
	for z in range(-10, 11):
		for x in range(-10, 11):
			for y in range(0, 14):
				if world.get_block(O.x + x, O.y + y, O.z + z) in ids: n += 1
	return n

func _tree_at(x: int, z: int) -> void:
	for y in 6: world.set_block(O.x + x, O.y + y, O.z + z, Blocks.LOG)
	for dy in range(3, 8):
		var r := 2 if dy < 6 else 1
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dy >= 6 or dx != 0 or dz != 0: world.set_block(O.x + x + dx, O.y + dy, O.z + z + dz, Blocks.LEAVES)

func test_a_struck_tree_burns_to_its_trunk() -> String:
	_flat()
	_tree_at(0, 0)
	_tree_at(8, 8)
	var other := _count([Blocks.LEAVES]) / 2
	Game.rain = 1.0
	var at := Lightning.top(world, O.x, O.z)
	if at != O + Vector3i(0, 7, 0): Game.rain = 0.0; return "it would strike %s, not the top of the tree" % [at - O]
	fire.touch(at)
	_burn(4.0)
	var half := _count([Blocks.LEAVES])
	_burn(40.0)
	Game.rain = 0.0
	if half <= other: return "the whole crown is gone in four seconds"
	if _count([Blocks.LEAVES]) != other: return "%d leaves are left, %d belong to the tree beside it" % [_count([Blocks.LEAVES]), other]
	if _count([Blocks.LOG, Blocks.BURNT_LOG]) != 12: return "a trunk burnt"
	if _count([Blocks.BURNT_LOG]) != 6: return "%d blocks of the trunk are black" % _count([Blocks.BURNT_LOG])
	return "" if fire.fires.is_empty() else "it burns for ever"

func test_a_burnt_crown_grows_again() -> String:
	_flat()
	_tree_at(0, 0)
	var had := _count([Blocks.LEAVES])
	fire.today = 10.0
	Game.rain = 1.0
	fire.touch(Lightning.top(world, O.x, O.z))
	_burn(45.0)
	Game.rain = 0.0
	if _count([Blocks.LEAVES]) > 0: return "it didn't burn down"
	fire.sprout(400)
	fire.today = 12.0
	fire.sprout(400)
	if _count([Blocks.LEAVES]) > 0: return "leaves after two days"
	var kept := fire.to_list()                 # saved and opened again
	fire.burnt.clear()
	fire.from_list(JSON.parse_string(JSON.stringify(kept)))
	fire.today = 16.0
	for i in 6: fire.sprout(400)
	var some := _count([Blocks.LEAVES])
	var black := _count([Blocks.BURNT_LOG])
	fire.today = 20.0
	for i in 12: fire.sprout(400)
	if black == 0: return "the trunk is as new with %d of %d leaves" % [some, had]
	if some == 0 or some == had: return "after six days it has %d of %d leaves" % [some, had]
	if _count([Blocks.LEAVES]) != had: return "it came back with %d of %d leaves" % [_count([Blocks.LEAVES]), had]
	if not fire.burnt.is_empty(): return "it still waits for leaves that are there"
	if _count([Blocks.BURNT_LOG]) != 0 or _count([Blocks.LOG]) != 6: return "%d blocks of its trunk stay black" % _count([Blocks.BURNT_LOG])
	# no trunk, no tree
	Game.rain = 1.0
	fire.touch(Lightning.top(world, O.x, O.z))
	_burn(45.0)
	Game.rain = 0.0
	for y in 6: world.set_block(O.x, O.y + y, O.z, Blocks.AIR)
	fire.today = 70.0
	for i in 3: fire.sprout(400)
	return "" if _count([Blocks.LEAVES]) == 0 and fire.burnt.is_empty() else "leaves grow from nothing"

## a burning tree is heard from where it stands, dies down with the last leaf, and one far off doesn't pull it away
func test_you_hear_it_burn() -> String:
	_flat()
	_tree_at(0, 0)
	if fire._roar.playing: return "it's heard before anything burns"
	fire.touch(O + Vector3i(0, 7, 0))
	_burn(4.0)
	var here := Vector3(O) + Vector3(0.5, 5, 0.5)
	if not fire._roar.playing or fire._loud < 0.5: return "a tree in flames: playing %s, %.2f loud" % [fire._roar.playing, fire._loud]
	if fire._roar.position.distance_to(here) > 3.0: return "it sounds from %s, the tree is at %s" % [fire._roar.position, here]
	if not (fire._roar.stream as AudioStreamOggVorbis).loop: return "it stops after twelve seconds"
	var one := Wildfire.roar(1)
	if one <= 0.0 or one > 0.3: return "one leaf is %.2f loud" % one
	# through a portal: it's left behind, and there again when you come back
	var alight := fire.fires.size()
	for i in 180: fire.hush(1.0 / 60.0)
	if fire._roar.playing: return "you hear it in another world, %.2f loud" % fire._loud
	if fire.fires.size() != alight: return "%d of %d blocks still burn after a journey" % [fire.fires.size(), alight]
	_burn(3.0)
	if not fire._roar.playing: return "it's silent when you come back"
	_burn(60.0)
	if fire._roar.playing: return "it burns on in your ears: %d blocks alight, %.2f" % [fire.fires.size(), fire._loud]
	return ""

func test_a_fire_carries() -> String:
	var db := func(d: float) -> float: return linear_to_db(maxf(Wildfire.carries(d), 0.00001))
	if db.call(3.0) > 2.0: return "right beside it it's %.1f dB: too loud (the player)" % db.call(3.0)
	if db.call(40.0) < -9.0: return "at forty blocks it's %.1f dB" % db.call(40.0)
	if db.call(40.0) > db.call(9.0) - 6.0: return "from forty blocks it's as loud as beside it"
	return "" if db.call(121.0) < -60.0 else "it's heard from ever so far"

func test_rain_saves_a_roof() -> String:
	_flat()
	for z in range(-2, 3):
		for x in range(-2, 3): world.set_block(O.x + x, O.y + 4, O.z + z, Blocks.PLANKS)
	Game.rain = 1.0
	var caught := 0
	for i in 200:
		if fire.touch(O + Vector3i(0, 4, 0)): caught += 1
		fire.fires.clear()
	fire.light(O + Vector3i(0, 4, 0))
	_burn(4.0)
	var still := not fire.fires.is_empty()
	_burn(2.0)
	var out := fire.fires.is_empty()
	Game.rain = 0.0
	if caught < 70 or caught > 130: return "a roof caught %d times in 200" % caught
	if not still or not out: return "in the rain it goes out %s" % ("too soon" if not still else "too late")
	if _count([Blocks.PLANKS]) != 25: return "rain didn't save the roof"
	# where no rain falls on it, it burns through
	fire.light(O + Vector3i(0, 4, 0))
	_burn(25.0)
	if world.get_block(O.x, O.y + 4, O.z) != Blocks.AIR: return "a dry plank doesn't burn"
	if world.get_block(O.x, O.y - 1, O.z) != Blocks.STONE: return "stone burnt"
	fire.fires.clear()
	return ""

## a floor of planks, or a wall, lit in the middle and left alone for a while: how far it got each way
func _run(way: Vector2, wind: float, drought: float, secs: float, wall := false) -> Dictionary:
	var got := {"up": 0, "down": 0, "before": 0, "against": 0, "all": 0}
	Breeze.way = way
	Breeze.wind = wind
	for k in 6:
		_flat()
		fire.drought = drought
		var mid := O + (Vector3i(0, 6, 0) if wall else Vector3i(0, 1, 0))
		for a in range(-8, 9):
			for b in range(-6, 7): world.set_block(O.x + a, mid.y + (b if wall else 0), O.z + (0 if wall else b), Blocks.PLANKS)
		fire._land[Vector2i(mid.x >> 4, mid.z >> 4)] = 1.0
		for cx in range(-2, 3):
			for cz in range(-2, 3): fire._land[Vector2i((mid.x >> 4) + cx, (mid.z >> 4) + cz)] = 1.0
		fire.light(mid)
		_burn(secs)
		for a in range(-8, 9):
			for b in range(-6, 7):
				var p := Vector3i(O.x + a, mid.y + (b if wall else 0), O.z + (0 if wall else b))
				if world.get_block(p.x, p.y, p.z) == Blocks.PLANKS and not fire.fires.has(p): continue
				got.all += 1
				if wall and b != 0: got["up" if b > 0 else "down"] += 1
				if a != 0: got["before" if a * way.x > 0.0 else "against"] += 1
	Breeze.set_out()
	Breeze.wind = Breeze.FAIR
	return got

func test_fire_climbs_and_goes_before_the_wind() -> String:
	Game.rain = 0.0
	var wall := _run(Vector2.RIGHT, 0.0, 0.8, 40.0, true)
	if wall.up < wall.down * 2: return "up a wall it took %d, down it %d" % [wall.up, wall.down]
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT]:
		var gale := _run(way, 0.9, 0.8, 30.0)
		if gale.before < gale.against * 3 or gale.before < 12: return "the wind to %s: %d before it, %d against it" % [way, gale.before, gale.against]
	var dry := _run(Vector2.RIGHT, 0.3, 1.0, 40.0)
	var wet := _run(Vector2.RIGHT, 0.3, 0.0, 40.0)
	return "" if dry.all > wet.all * 2 else "after a long fair spell it took %d, after rain %d" % [dry.all, wet.all]

func test_a_fire_ends() -> String:
	_flat()
	Game.rain = 0.0
	fire.drought = 1.0
	for y in 8:
		for x in range(-8, 9): world.set_block(O.x + x, O.y + y, O.z, Blocks.LOG)
	fire.light(O)
	_burn(240.0)
	if not fire.fires.is_empty(): return "a wall of logs lights itself again and again: %d alight after four minutes" % fire.fires.size()
	if _count([Blocks.LOG]) != 136: return "logs burnt away or went black: %d of 136 left" % _count([Blocks.LOG])
	if not fire._spent.is_empty() or not fire._land.is_empty(): return "it remembers a fire that's over"
	# a thick block of leaves in a gale: it runs, but it doesn't take everything there is
	for x in range(-10, 11):
		for z in range(-10, 11):
			for y in range(0, 5): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.LEAVES)
	Breeze.wind = 0.9
	fire.light(O + Vector3i(0, 4, 0))
	var most := 0
	for i in 300:
		_burn(1.0)
		most = maxi(most, fire.fires.size())
	Breeze.wind = Breeze.FAIR
	var gone := 2205 - _count([Blocks.LEAVES])
	if most > Wildfire.RUNNING: return "%d blocks alight at once" % most
	if not fire.fires.is_empty(): return "it still burns after five minutes"
	return "" if gone <= Wildfire.LARDER + Wildfire.RUNNING else "it ate %d blocks" % gone

func test_the_land_dries_and_soaks() -> String:
	_flat()
	fire.drought = 0.0
	for i in 600: fire.weathered(1.0, 0.0)
	var fair := fire.drought
	for i in 60: fire.weathered(1.0, 1.0)
	return "" if fair > 0.6 and fair < 0.75 and fire.drought == 0.0 else "ten fair minutes: %.2f, then a minute's downpour: %.2f" % [fair, fire.drought]

func test_what_it_strikes() -> String:
	_flat()
	var p := Player.new()
	p.world = world
	p.position = Vector3(O) + Vector3(0.5, 0, 0.5)
	var l := Lightning.new()
	tree.root.add_child(l)
	l.setup(world, p, fire)
	var hurt := [0.0]
	var struck := func(d: Dictionary) -> void: hurt[0] = float(d.amount)
	Events.on("player_damage", struck)
	var err := ""
	var off := l.strike(O + Vector3i(6, -1, 0))
	if absf(off - 6.0) > 0.6 or hurt[0] > 0.0: err = "six blocks away is %.1f and hurts %.0f" % [off, hurt[0]]
	l.strike(O + Vector3i(1, -1, 0))
	if err == "" and hurt[0] < 5.0: err = "it struck beside you and you never felt it"
	hurt[0] = 0.0
	world.set_block(O.x, O.y + 4, O.z, Blocks.STONE)
	l.strike(O + Vector3i(0, 4, 0))
	if err == "" and hurt[0] > 0.0: err = "it reached you through your roof"
	if err == "" and (l._bolt.mesh == null or not l._bolt.visible): err = "no bolt to see"
	for i in 10: l.update(0.1)
	if err == "" and l._bolt.visible: err = "the bolt stays"
	Events.off("player_damage", struck)
	l.free()
	p.free()
	return err

## the bolt ahead of the rain goes into a tree, never into a roof or a tree beside one, and never close to you
func test_lightning_ahead_of_the_rain() -> String:
	_flat()
	var p := Player.new()
	p.world = world
	var l := Lightning.new()
	tree.root.add_child(l)
	l.setup(world, p, fire)
	var err := ""
	_tree_at(0, 0)
	var t := O + Vector3i(0, 7, 0)
	if not l._roofless(t): err = "a tree alone counts as beside a roof"
	for x in range(4, 7):
		for z in range(-1, 2): world.set_block(O.x + x, O.y + 3, O.z + z, Blocks.PLANKS)
	if err == "" and l._roofless(t): err = "it would light a tree beside a plank roof"
	var found := 0
	for i in 200:
		p.position = Vector3(O) + Vector3(randf_range(-40, 40), 0, randf_range(-40, 40))
		var q := l.choose_tree()
		if q.y < 0: continue
		found += 1
		if err == "" and Wildfire.burns(world.get_block(q.x, q.y, q.z)) != "leaf": err = "it chose %s" % Data.name_of(world.get_block(q.x, q.y, q.z))
		if err == "" and Vector2(q.x - p.position.x, q.z - p.position.z).length() < Lightning.DRY_NEAR - 1.5: err = "it strikes beside you"
		if err == "" and q == t: err = "it chose the tree beside the roof"
	l.free()
	p.free()
	return err

func test_zz_cleanup() -> String:
	fire.queue_free()
	world.queue_free()
	await tree.process_frame
	return ""
