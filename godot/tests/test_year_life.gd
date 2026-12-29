extends RefCounted
## Animals, villagers and Mosslings through the year (year_life.gd, indoors.gd): young ones in spring that keep to their
## mothers and grow up, winter wool, no fewer herds in winter, villagers at home while it snows hard and out again after,
## and a wild Mossling asleep in the cold.

const DT := 1.0 / 60.0
var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var seasons: Seasons
var got: Array = []
var _info := {}
var c := Vector3i.ZERO

func setup(t: SceneTree) -> void:
	tree = t
	_info = Game.world_info
	Game.world_info = {"rules": {"difficulty": "normal"}, "mode": "survival"}
	world = VoxelWorld.new(4242)
	world.render_distance = 3
	tree.root.add_child(world)
	var spawn := world.gen.find_spawn()
	await _load(spawn)
	c = Vector3i(floori(spawn.x), 0, floori(spawn.z))
	for z in range(-14, 15):
		for x in range(-14, 15): c.y = maxi(c.y, Spawner.ground_y(world, c.x + x, c.z + z) + 6)
	for z in range(-14, 15):
		for x in range(-14, 15):
			for y in range(0, 6): world.set_block(c.x + x, c.y + y, c.z + z, Blocks.GRASS if y == 0 else Blocks.AIR)
	player = Player.new()           # (not in the tree: it stands where it's put)
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	Events.on("spawn_drop", _on_drop)

func teardown() -> void:
	Events.off("spawn_drop", _on_drop)
	mm.free()
	player.free()
	world.free()
	if seasons != null: seasons.stop()
	Game.world_info = _info
	Game.rain = 0.0
	Game.gloom = 0.0
	Game.daylight = 1.0

func _on_drop(d: Dictionary) -> void: got.append(d)

func _load(p: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		world.update(p, 50.0)
		await tree.process_frame
		var ok := true
		for dz in range(-2, 3):
			for dx in range(-2, 3): ok = ok and world.is_ready_at(floori(p.x) + dx * 16, floori(p.z) + dz * 16)
		if ok: return

func _at(x: float, z: float) -> Vector3: return Vector3(c.x + 0.5 + x, c.y + 1, c.z + 0.5 + z)

## day of the year (0 .. 60), as cold as `lat` makes it
func _year(yd: float, lat := 62.0) -> void:
	if seasons != null: seasons.stop()
	seasons = Seasons.new(world, {"day": 1, "time": 0.5})
	seasons.today = 1.0 + fposmod(yd - seasons.from, 60.0)
	seasons.lat = lat
	mm.clear()
	got.clear()
	Game.daylight = 1.0
	Game.rain = 0.0
	Game.gloom = 0.0
	player.creative = true
	player.sneaking = false
	player.sprinting = false
	player.vel = Vector3.ZERO
	player.position = _at(-12, -12)

func _run(seconds: float, until := Callable()) -> bool:
	for i in int(seconds / DT):
		mm.tick(DT)
		if until.is_valid() and until.call(): return true
	return false

func test_young_ones_in_spring() -> String:
	_year(5.0, 35.0)
	if not YearLife.spring(): return "the fifth of Thaw isn't spring"
	var cow := mm.spawn("cow", _at(0, 0))
	if cow == null: return "no cow"
	for i in 3000: YearLife.births(mm, 10)
	if mm.mobs.size() != 1: return "one alone had a young one"
	mm.spawn("cow", _at(2, 0))
	for i in 3000: YearLife.births(mm, 10)
	if mm.mobs.size() != 3: return "two cows and %d young in one spring" % (mm.mobs.size() - 2)
	var calf: Mob = mm.mobs[2]
	if calf.young <= 0.0 or calf.body.height > cow.body.height * 0.6: return "it was born grown: %.2f high" % calf.body.height
	calf.place(_at(10, 10))
	if not _run(40.0, func() -> bool: return calf.body.pos.distance_to(YearLife.mother(calf).body.pos) < 4.0): return "it didn't go to its mother"
	# saved, and as young when it's back
	var d: Dictionary = calf.save()
	var again := mm.spawn("cow", _at(5, 5))
	again.restore(JSON.parse_string(JSON.stringify(d)))
	if absf(again.small - calf.small) > 0.01 or again.max_hp != 5.0: return "saved, it came back %.2f big with %.0f hearts" % [again.small, again.max_hp]
	mm.kill(again, true)
	if not got.is_empty(): return "a calf left something"
	calf.young = 0.5
	_run(1.0)
	if calf.young > 0.0 or calf.small != 1.0 or absf(calf.body.height - cow.body.height) > 0.01 or calf.max_hp != 10.0: return "it didn't grow up"
	for yd in [20.0, 35.0, 50.0]:
		_year(yd, 35.0)
		if YearLife.spring(): return "spring on day %d" % yd
	_year(5.0, 2.0)
	return "spring at the equator" if YearLife.spring() else ""

func test_winter_wool() -> String:
	var counts := {}
	for yd in [22.0, 52.0]:
		_year(yd)
		var most := 0
		for i in 40:
			var s := mm.spawn("sheep", _at(0, 0))
			got.clear()
			if not mm.use_item(s, {"id": int(Data.item_ids.SHEARS), "count": 1}): return "it wouldn't be shorn"
			most = maxi(most, int(got[0].count))
			mm.remove(s)
		counts[yd] = most
	return "" if counts[22.0] == 3 and counts[52.0] == 5 else "at most %s sheaves of wool" % counts

func test_there_is_food_in_winter() -> String:
	var n := []
	for yd in [22.0, 52.0]:
		_year(yd)
		player.position = _at(0, 0)
		for i in 400:
			mm.spawner.timer = 0.0
			mm.spawner.update(DT, mm)
		n.append(mm.count(false))
	return "" if n[1] >= mini(n[0], 8) and n[1] > 0 else "%d animals in summer, %d in winter" % n

func test_a_wild_mossling_sleeps_in_the_cold() -> String:
	_year(52.0)
	if not YearLife.cold(_at(0, 0)): return "it doesn't freeze here"
	var m := mm.spawn("mossling", _at(0, 0)) as Mossling
	_run(4.0)
	if m.pose_doze < 1.0: return "wide awake in the frost"
	var was := m.body.pos
	player.position = _at(-3.5, 0)
	_run(3.0)
	if m.pose_doze < 1.0 or m.body.pos.distance_to(was) > 0.3: return "you walked past and it woke"
	player.sneaking = true
	player.position = _at(-1.5, 0)
	_run(2.0)
	if m.pose_doze < 1.0: return "you crept up and it woke"
	player.sneaking = false
	_run(1.5)
	if m.pose_doze > 0.0 or m.body.pos.distance_to(was) < 0.4: return "it slept on with you standing beside it"
	_year(22.0)
	m = mm.spawn("mossling", _at(0, 0)) as Mossling
	_run(4.0)
	return "it sleeps in summer" if m.pose_doze > 0.0 else ""

func test_ice() -> String:
	# a pond in the meadow, three deep
	_year(52.0)
	for z in range(-5, 6):
		for x in range(-5, 6):
			for y in range(-3, 1): world.set_block(c.x + x, c.y + y, c.z + z, Blocks.DIRT if y == -3 else Blocks.WATER)
	var cow := mm.spawn("cow", _at(0, 0) - Vector3(0, 1.4, 0))
	var swimmer := mm.spawn("villager", _at(2, 2) - Vector3(0, 2.5, 0))
	_run(0.2)
	for z in range(-5, 6):
		for x in range(-5, 6): world.set_block(c.x + x, c.y, c.z + z, Blocks.ICE, Frost.MARK)
	_run(1.0)
	var e := ""
	for m: Mob in [cow, swimmer]:
		if e == "" and (m.body.pos.y < c.y + 0.99 or m.body.blocked_at(m.body.pos)): e = "the %s is shut in under the ice at %s" % [m.type, m.body.pos - Vector3(c)]
	if e == "" and not _run(60.0, func() -> bool: return not cow.on_ice(world)): e = "the cow stays out on the ice"
	# and those on the bank stay off it
	if e == "":
		mm.clear()
		var herd := [mm.spawn("sheep", _at(-7, 0)), mm.spawn("pig", _at(7, 1)), mm.spawn("cow", _at(0, 7))]
		for i in 90:
			_run(1.0)
			for m: Mob in herd:
				if e == "" and m.on_ice(world): e = "a %s set out over the ice" % m.type
	# nor does one cut across a corner of it, where a step ahead is land again
	if e == "":
		mm.clear()
		var sheep := mm.spawn("sheep", _at(0, 0))
		for i in 20:
			sheep.body.pos = Vector3(c) + Vector3(-4.75 + 0.01 * i, 1.0, -5.12)
			sheep.yaw = 5.19
			for k in 40:
				if k < 4: sheep.target_yaw = 5.19
				sheep.walking = true
				sheep.ai_t = 5.0
				mm.tick(DT)
				if e == "" and sheep.on_ice(world): e = "a sheep cuts across the corner of the ice"
	for z in range(-5, 6):
		for x in range(-5, 6):
			for y in range(-3, 1): world.set_block(c.x + x, c.y + y, c.z + z, Blocks.GRASS if y == 0 else Blocks.AIR)
	return e

## the snow lands aren't empty: sheep live there, and nobody else; a Mossling doesn't
func test_sheep_on_the_snow() -> String:
	for m in mm.mobs.duplicate(): mm.remove(m)
	for z in range(-14, 15):
		for x in range(-14, 15): world.set_block(c.x + x, c.y, c.z + z, Blocks.SNOW_GRASS)
	player.position = Vector3(c.x + 0.5, c.y + 1, c.z + 0.5)
	for g: Dictionary in mm.spawner.rules.groups:
		if g.get("where", "") != "grass": continue
		var near := g.duplicate()
		near.dist = [3, 9]
		near.erase("twilight")
		for i in 12: mm.spawner.try_group(near, mm)
	var kinds := {}
	for m in mm.mobs: kinds[m.type] = true
	for m in mm.mobs.duplicate(): mm.remove(m)
	for z in range(-14, 15):
		for x in range(-14, 15): world.set_block(c.x + x, c.y, c.z + z, Blocks.GRASS)
	return "" if kinds.keys() == ["sheep"] else "on the snow there are %s" % [kinds.keys()]

func test_they_talk_about_the_year() -> String:
	var said := {}
	for yd in range(0, 60):
		_year(yd, 35.0)
		var v := mm.spawn("villager", _at(0, 0)) as Villager
		v.vi = 1
		var w := YearLife.word(v)
		if w != "":
			if not w in YearLife.WORDS[seasons.season()]: return "in %s: %s" % [seasons.date(), w]
			said[seasons.season()] = int(said.get(seasons.season(), 0)) + 1
	for s in 4:
		if int(said.get(s, 0)) < 3 or int(said.get(s, 0)) > 7: return "days with a word about the season: %s" % said
	return ""

func test_home_when_it_snows_hard() -> String:
	var v := {}
	for r in range(200, 3000, 400):
		for vil: Dictionary in world.gen.structures.villages_near(-r, -r, r, r, true):
			if v.is_empty(): v = vil
	if v.is_empty(): return "no village"
	_year(52.0)
	var res: Dictionary = world.gen.structures.residents(v)[0]
	await _load(Vector3(res.x, 80, res.z))
	var who := VillagerSpawner.one(mm, v, res) as Villager
	if who == null: return "nobody there"
	player.position = Vector3(res.x + 30, res.y + 20, res.z)
	_run(1.0)
	if who.indoors.leg != Indoors.OUT: return "indoors in fair weather"
	Game.rain = 0.9
	Game.gloom = 1.0
	if not YearLife.snows(who.body.pos): return "it doesn't snow at %s" % who.body.pos
	var home := Indoors._home(who, world)
	if home.is_empty(): return "no home for the %s" % who.prof
	if not _run(40.0, func() -> bool: return who.indoors.leg == Indoors.IN): return "didn't get in: leg %d at %s, door %s" % [who.indoors.leg, who.body.pos, home.door]
	if world.get_meta_at(home.door.x, home.door.y, home.door.z) & Blocks.DOOR_OPEN: return "left the door open in the snow"
	_run(20.0)
	if who.body.pos.distance_to(Indoors._mid(home.room)) > 1.0: return "didn't stay in"
	# opened again in the snow: still at home
	who.indoors = Indoors.new()
	_run(0.5)
	if who.indoors.leg != Indoors.IN: return "after loading they don't know they are at home"
	Game.rain = 0.0
	Game.gloom = 0.0
	if not _run(30.0, func() -> bool: return who.indoors.leg == Indoors.OUT): return "never came out: at %s" % who.body.pos
	if who.body.pos.distance_to(Indoors._mid(home.step)) > 1.0: return "came out at %s" % who.body.pos
	if world.get_meta_at(home.door.x, home.door.y, home.door.z) & Blocks.DOOR_OPEN: return "the door stands open"
	# and so can everybody else in the village
	mm.clear()
	var all := []
	for r: Dictionary in world.gen.structures.residents(v):
		var ready := true                    # (its whole house is loaded)
		for o in [Vector2(8, 8), Vector2(-8, 8), Vector2(8, -8), Vector2(-8, -8)]: ready = ready and world.is_ready_at(floori(r.x + o.x), floori(r.z + o.y))
		var one := VillagerSpawner.one(mm, v, r) as Villager if ready else null
		if one != null: all.append(one)
	Game.rain = 0.9
	Game.gloom = 1.0
	_run(70.0)
	var left := all.filter(func(o: Villager) -> bool: return o.indoors.leg != Indoors.IN)
	print("    %d of %d at home" % [all.size() - left.size(), all.size()])
	return "still out in the snow: %s" % [left.map(func(o: Villager) -> String: return "%s %d at %s" % [o.prof, o.indoors.leg, o.body.pos])] if not left.is_empty() or all.size() < 3 else ""
