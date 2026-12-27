extends "res://tests/beast_ground.gd"
## Named beasts, who lives where (world/beasts.gd): everything about one comes from the seed and its square, and NOTHING that
## happens in the game changes any of them; how far apart and how strong; what's kept in world.json; what villagers say and the
## map shows. The creature itself: test_beast_creature.gd.

class FakeLand extends RefCounted:
	var h := func(_x: int, _z: int) -> int: return 60
	var village := []
	var structures = self
	func surface_height(x: int, z: int) -> int: return h.call(x, z)
	func villages_near(_x0: int, _z0: int, _x1: int, _z1: int) -> Array: return village

const FROM := Vector2(8, 8)
var _lands := {}

func _land(world_seed: int) -> WorldGen:
	if not _lands.has(world_seed): _lands[world_seed] = WorldGen.new(world_seed)
	return _lands[world_seed]

func _all(g: WorldGen, far := 6) -> Array:
	var some := []
	for sz in range(-far, far):
		for sx in range(-far, far): some.append(BeastManager.make(g, FROM, sx, sz))
	return some

func test_the_seed_decides() -> String:
	var one := _all(_land(4243))
	var again := []
	var g := WorldGen.new(4243)
	for sz in range(5, -7, -1):
		for sx in range(5, -7, -1): again.push_front(BeastManager.make(g, FROM, sx, sz))
	if JSON.stringify(one) != JSON.stringify(again): return "asked the other way round, they differ"
	if JSON.stringify(one) == JSON.stringify(_all(_land(99))): return "another world has the same"
	return ""

## what's written here is in people's worlds: if this fails, a list or a number that the seed picks from has changed, and with it
## every beast in every world there is. Before 1.4 is out that's fine (write down the new ones); after that it isn't
func test_the_seed_gives_these_for_good() -> String:
	var says := []
	for r in _all(_land(4243), 2):
		says.append("-" if r.is_empty() else "%s, a %s, %d, %s, %d %d" % [BeastManager.title(r), r.type, r.strength, "+".join(r.traits), r.x, r.z])
	return "" if says == FOR_GOOD else "%s" % [says]
const FOR_GOOD := [
	"-",
	"-",
	"Murkquake, the Unbroken, a slime, 2, tough+splitter, 284 -653",
	"Tanglewick, the Rootbound, a spider, 2, venomous+tough, 631 -550",
	"Pale Shank, the Never-Late, a skeleton, 1, quick, -645 -80",
	"-",
	"Low Mutter, the Scarred, a zombie, 1, tough, 290 -215",
	"Grim Quill, the Fieldworn, a skeleton, 1, quick, 493 -305",
	"-",
	"-",
	"-",
	"-",
	"Threadwick, the Underbough, a spider, 2, venomous+tough, -497 601",
	"-",
	"Loose Rattle, the Icebound, a skeleton, 1, quick, 236 601",
	"-",
]

func test_where_they_live() -> String:
	var n := 0
	var kinds := {}
	var strong := {}
	var squares := 0
	for world_seed in [4243, 99, 7]:
		var g := _land(world_seed)
		var all := _all(g)
		squares += all.size()
		all = all.filter(func(r) -> bool: return not r.is_empty())
		n += all.size()
		for r: Dictionary in all:
			var at := Vector2(r.x, r.z)
			var far := at.distance_to(FROM)
			if BeastManager.square_of(r.x, r.z) != Vector2i(int(r.id.split(",")[0]), int(r.id.split(",")[1])): return "%s lives in another square" % r
			if far < BeastManager.START_FREE: return "one lives %.0f from the start" % far
			if g.surface_height(r.x, r.z) <= WorldGen.SEA: return "one lives in the water"
			if not g.nearest_village(at.x, at.y, BeastManager.VILLAGE_FREE - 2.0).is_empty(): return "one lives by a village"
			if r.strength != (1 if far < 700.0 else 2 if far < 1600.0 else 3): return "%.0f off, strength %d" % [far, r.strength]
			if r.traits.size() != mini(r.strength, 3 if r.type == "skeleton" else 2): return "strength %d: %s" % [r.strength, r.traits]
			if r.traits.filter(func(t) -> bool: return t in BeastManager.NUMBERS).size() > 1: return "%s" % r
			for t in r.traits:
				if not t in BeastManager.TRAITS[r.type] or r.traits.count(t) != 1: return "%s" % r
			if r.name.length() < 5 or r.name.length() > 18 or r.epithet == "": return "\"%s\"" % BeastManager.title(r)
			for o: Dictionary in all:
				if o.id != r.id and at.distance_to(Vector2(o.x, o.z)) < 2 * BeastManager.EDGE: return "%s and %s are neighbours" % [r, o]
			kinds[r.type] = kinds.get(r.type, 0) + 1
			strong[r.strength] = strong.get(r.strength, 0) + 1
	if n < squares * 0.2 or n > squares * 0.67: return "%d in %d squares" % [n, squares]
	for k in BeastManager.KINDS:
		if kinds.get(k, 0) < n * 0.12: return "%s" % kinds
	return "" if strong.size() == 3 else "%s" % strong

func test_good_land() -> String:
	var land := FakeLand.new()
	if not BeastManager.good_land(land, 0, 0): return "a meadow"
	land.village = [{"x": 10, "z": 70}]
	if BeastManager.good_land(land, 0, 0): return "a village"
	land.village = [{"x": 10, "z": 90}]
	if not BeastManager.good_land(land, 0, 0): return "a village far enough off"
	land.village = []
	for bad: Array in [["a pond", func(x, z): return 40 if x == 0 and z == 0 else 47], ["a rock in the sea", func(x, z): return 48 if x == 0 and z == 0 else 40],
			["a cliff", func(x, _z): return 60 if x < 3 else 75], ["a peak", func(_x, _z): return 120], ["the sea", func(_x, _z): return 30]]:
		land.h = bad[1]
		if BeastManager.good_land(land, 0, 0): return bad[0]
	return ""

func test_epithets_for_all() -> String:
	for type in BeastManager.TRAITS:
		for t in BeastManager.TRAITS[type]:
			if not BeastManager.EPITHETS.has(t): return "no epithet for %s" % t
	for land in BeastManager.LAND:
		if land in [WorldGen.BIOME_OCEAN, WorldGen.BIOME_RIVER] or BeastManager.LAND[land].is_empty(): return "nobody lives in %s" % land
	if BeastManager.title({"name": "Grim Rattle", "epithet": "the One-Eyed"}) != "Grim Rattle, the One-Eyed": return "with the"
	return "" if BeastManager.title({"name": "Grim Rattle", "epithet": "Twice-Strung"}) == "Grim Rattle Twice-Strung" else "without"

## THE RULE: you die to one, beat one, beat every boss, hear and find them, turn the difficulty: they all stay what they were
func test_nothing_changes_them() -> String:
	_reset()
	var here := _rec("spider", ["venomous", "quick"], 2)
	var was := JSON.stringify(_everyone())
	var m := rm.bring(here, _at(1, 0))
	var made := _made(m)
	for i in 3:
		mm._fill_ctx()
		sv.health = 1.0
		mm.melee(m)
		if not sv.dead: return "it didn't get you"
		sv.respawn()
		Events.emit_event("got_up", {})
		Game.state = Game.State.PLAYING
	if _made(m) != made: return "the one that got you is another now: %s, was %s" % [_made(m), made]
	for boss in ["knight", "thornback", "warden", "tyrant"]: Events.emit_event("mob_killed", {"type": boss, "pos": Vector3.ZERO, "by_player": true})
	Game.world_info.rules.difficulty = "hard"
	fake.day += 40
	for r in rm.around(c.x, c.z, 900.0):
		rm.found(r.id)
		rm.beaten(r.id)
	fake.day -= 40
	rm._put_away(here.id)
	if JSON.stringify(_everyone()) != was: return "their records changed"
	rm._known.clear()
	_rec("spider", ["venomous", "quick"], 2)
	if JSON.stringify(_everyone()) != was: return "made again, they're others"
	Game.world_info.rules.difficulty = "normal"
	if _made(rm.bring(here, _at(1, 0))) != made: return "it comes back another"
	for r in rm.around(c.x, c.z, 900.0):
		if r.id != here.id and not (r.is_read_only() and r.traits.is_read_only()): return "somebody could write in their records"
	return ""

func _everyone() -> Array:
	var some := []
	for sz in range(-3, 4):
		for sx in range(-3, 4): some.append(rm.beast_at(sq.x + sx, sq.y + sz))
	return some

func _made(m: Beast) -> Array:
	return [m._tag.text, m.max_hp, m.hp, m.speed, m.damage_amount(), m.arrow_damage(), m.sight, m.strength, m.traits, m.home.x, m.home.z, m.model.mat.get_shader_parameter("scar")]

func test_only_what_you_know_is_kept() -> String:
	_reset()
	rm.around(c.x, c.z, 2000.0)
	rm.rings()
	rm.known()
	if Game.world_info.has("beasts"): return "looking wrote in the save"
	var near := rm.around(c.x, c.z, 2000.0)
	if near.size() < 4: return "only %d round here" % near.size()
	for i in near.size() - 1:
		if BeastManager.home_of(near[i]).distance_to(Vector2(c.x, c.z)) > BeastManager.home_of(near[i + 1]).distance_to(Vector2(c.x, c.z)): return "not the nearest first"
	rm.found(near[0].id)
	rm.beaten(near[1].id)
	rm.beaten(near[1].id)
	if toasts.count("You beat %s" % BeastManager.title(near[1])) != 1: return "%s" % [toasts]
	Game.world_info = JSON.parse_string(JSON.stringify(Game.world_info))
	if BeastManager.notes().keys() != [near[0].id, near[1].id] or not BeastManager.is_beaten(near[1].id) or BeastManager.is_beaten(near[0].id): return "saved and read: %s" % Game.world_info.beasts
	if rm.known().map(func(r) -> String: return r.id) != [near[0].id, near[1].id]: return "known: %s" % [rm.known()]
	for junk in ["broken", {"x": 1}, {"3,4,5": {}}, {near[0].id: 7}]:
		Game.world_info["beasts"] = junk
		rm.known()
		rm.rings()
		if BeastManager.is_beaten(near[0].id): return "beaten, says %s" % junk
	return ""

## in another dimension the world has another land: the beasts still come from the Overworld's
func test_from_another_dimension() -> String:
	_reset()
	var was := JSON.stringify(_everyone())
	var g := world.gen
	rm._known.clear()
	rm._gen = null
	world.gen = SkyGen.new(4243)
	var now := JSON.stringify(_everyone())
	world.gen = g
	rm._known.clear()
	rm._gen = null
	return "" if now == was else "seen from the Skyreach they're others"

## what a village has heard of is worked out before anybody asks, and it's the same as if they had
func test_worked_out_ahead() -> String:
	_reset()
	rm._ahead(c.x, c.z)
	rm._done()
	var ready := rm._known.duplicate()
	rm._ahead(c.x, c.z)
	if rm._job >= 0: return "it asks again for what it knows"
	var near := rm.around(c.x, c.z, BeastManager.HEARD_OF)
	if rm._known.size() != ready.size(): return "a villager had to wait for %d squares" % (rm._known.size() - ready.size())
	rm._known.clear()
	for q: Vector2i in ready:
		if JSON.stringify(ready[q]) != JSON.stringify(rm.beast_at(q.x, q.y)): return "worked out ahead, %s is another: %s" % [q, ready[q]]
	return "" if near.size() > 1 else "only %d round here" % near.size()

func test_what_villagers_say() -> String:
	_reset()
	var near: Array = rm.around(c.x, c.z, BeastManager.HEARD_OF)
	if near.size() < 2: return "only %d near enough" % near.size()
	for i in 2:
		var says := rm.word(c.x, c.z)
		if not says.contains(BeastManager.title(near[i])): return "%s, not %s" % [says, BeastManager.title(near[i])]
		if rm.word(c.x, c.z) != says or toasts.size() != i + 1: return "told twice: %s" % [toasts]
		var rings := rm.rings()
		if rings.size() != i + 1: return "%d circles" % rings.size()
		var home := BeastManager.home_of(near[i])
		var ring: Dictionary = rings[i]
		if home.distance_to(ring.centre) > ring.r - 5.0 or home.distance_to(ring.centre) < 10.0: return "the circle is %.0f off, %.0f wide" % [home.distance_to(ring.centre), ring.r]
		rm.found(near[i].id)
		toasts.pop_back()
		if home.distance_to(rm.rings()[i].centre) > 0.1: return "found, and the circle isn't round it"
	rm.beaten(near[0].id)
	if rm.rings().size() != 1: return "a beaten one's circle stays"
	# a Barrow they know of comes first
	var j := FakeJournal.new()
	fake.journal = j
	var b := {"rx": 2, "rz": -1}
	var first := rm.word(c.x, c.z, b)
	j.rumours["2:-1"] = {}
	Game.world_info.erase("beasts")
	var then := rm.word(c.x, c.z, b)
	fake.journal = null
	if first != "" or then == "": return "with a Barrow: %s, then %s" % [first, then]
	Game.world_info.rules.difficulty = "peaceful"
	return "" if rm.word(c.x, c.z) == "" else "on peaceful"

class FakeJournal extends RefCounted:
	var rumours := {}

## the longest name there is still fits the map's side panel
func test_map_row_fits() -> String:
	var map: Control = load("res://ui/map_screen.gd").new()
	map.theme = UITheme.build()
	var row: Control = map._ring_row({"beast": "Brittle Splinter, the Resin-Stained", "text": "x", "centre": Vector2(900, 900), "r": 30.0})
	map.add_child(row)
	tree.root.add_child(map)
	await tree.process_frame
	var wide := row.get_combined_minimum_size().x
	map.free()
	return "" if wide <= map_panel() - 32.0 else "%.0f wide, in a panel of %.0f" % [wide, map_panel()]
func map_panel() -> float: return float(load("res://ui/map_screen.gd").PANEL_W)

func test_zz_cleanup() -> String:
	_lands.clear()
	await _put_back()
	return ""

## a job works out the squares ahead while the game asks for others: whoever asks, and however many at once, gets the same beast
func test_the_same_beasts_on_every_thread() -> String:
	var squares: Array[Vector2i] = []
	for z in range(-8, 8):
		for x in range(-8, 8): squares.append(Vector2i(x, z))
	var gens := []
	var got := []
	for i in 4:
		gens.append(WorldGen.new(4242))
		got.append([])
	var task := func(i: int) -> void:
		for lap in 6:
			for q in squares: got[i].append(BeastManager.make(gens[i], Vector2.ZERO, q.x, q.y))
	var id := WorkerThreadPool.add_group_task(task, 4, 4, true)
	WorkerThreadPool.wait_for_group_task_completion(id)
	for q in squares.size():
		var want := BeastManager.make(gens[0], Vector2.ZERO, squares[q].x, squares[q].y)
		for i in 4:
			for lap in 6:
				var r: Dictionary = got[i][lap * squares.size() + q]
				if r != want: return "%s is %s on another thread, and %s here" % [squares[q], r, want]
	return ""
