extends RefCounted
## Villages that grow because you help them (world/towns.gd).

var tree: SceneTree
var world: VoxelWorld
var player: Player
var v: Dictionary
var id := ""
var at := Vector3i.ZERO                  # the corner of the plot the homes stand on
var toasts: Array = []
var told: Array = []
var _info := {}

func setup(t: SceneTree) -> void:
	tree = t
	_info = Game.world_info
	Game.world_info = {"gen": 2}
	world = VoxelWorld.new(4242)
	world.render_distance = 5             # (with 4 the corners never come, and it waits all 90 s for them)
	tree.root.add_child(world)
	v = world.gen.structures.nearest_village(0, 0)
	id = String(v.id)
	var mid := Vector3(float(v.x), 70, float(v.z))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000 and world.meshed_around(mid, 3).x < 49:
		world.update(mid, 50.0)
		await tree.process_frame
	player = Player.new()
	player.position = Vector3(mid.x + 6.0, 100, mid.z)
	at = Vector3i(int(v.x) + 8, 100, int(v.z) + 8)      # (in the air over the village, clear of its houses, on ground of its own)
	for z in range(-6, 12):
		for x in range(-6, 24):
			for y in range(-1, 8): world.set_block(at.x + x, at.y + y, at.z + z, Blocks.STONE if y == -1 else Blocks.AIR)
	Events.on("toast", _toast)
	Events.on("town", _town)

func _toast(d: Dictionary) -> void: toasts.append(String(d.text))
func _town(d: Dictionary) -> void: told.append(String(d.what))

## a hut of planks, 5 x 5 with a door in front. Gives back where the bed is
func _hut(dx: int, thing := 0) -> Vector3i:
	var o := at + Vector3i(dx, 0, 0)
	for z in 5:
		for x in 5:
			world.set_block(o.x + x, o.y + 3, o.z + z, Blocks.PLANKS)
			for y in 3:
				var wall := x == 0 or z == 0 or x == 4 or z == 4
				world.set_block(o.x + x, o.y + y, o.z + z, Blocks.PLANKS if wall else Blocks.AIR)
	world.set_block(o.x + 2, o.y, o.z, Structures.DOOR, 0)
	world.set_block(o.x + 2, o.y + 1, o.z, Structures.DOOR, Structures.DOOR_TOP)
	world.set_block(o.x + 1, o.y, o.z + 1, Blocks.TORCH)
	if thing > 0: world.set_block(o.x + 3, o.y, o.z + 1, thing)
	var bed := o + Vector3i(1, 0, 3)
	world.set_block(bed.x, bed.y, bed.z, Blocks.BED)
	return bed

func _towns(saved = null) -> Towns:
	var t := Towns.new(world, saved)
	t.player = player
	return t

func _look(t: Towns, secs := 40.0) -> void:
	for i in int(secs / 0.25): t.update(0.25, t.today if t.today > 0.0 else 5.5)

func test_what_makes_a_home() -> String:
	var bed := _hut(0, Blocks.FURNACE)
	var h := Towns.home(world, bed)
	if h.lacks != "": return "a hut with a door, a light and a bed lacks %s" % h.lacks
	if h.prof != "smith": return "a furnace draws a %s" % h.prof
	if h.door.z >= at.z: return "whoever lives there stands inside: %s" % h.door
	var o := at
	world.set_block(o.x + 1, o.y, o.z + 1, Blocks.AIR)
	if Towns.home(world, bed).lacks != "light": return "in the dark: %s" % Towns.home(world, bed).lacks
	world.set_block(o.x + 1, o.y, o.z + 1, Blocks.TORCH)
	world.set_block(o.x + 2, o.y + 3, o.z + 2, Blocks.AIR)
	if Towns.home(world, bed).lacks != "walls": return "a hole in the roof: %s" % Towns.home(world, bed).lacks
	world.set_block(o.x + 2, o.y + 3, o.z + 2, Blocks.PLANKS)
	for y in 2: world.set_block(o.x + 2, o.y + y, o.z, Blocks.PLANKS)
	if Towns.home(world, bed).lacks != "door": return "walled in: %s" % Towns.home(world, bed).lacks
	_hut(0)
	for x in range(-1, 6):
		for z in range(-5, 0): world.set_block(o.x + x, o.y, o.z + z, Blocks.STONE)
	var way := String(Towns.home(world, bed).lacks)
	for x in range(-1, 6):
		for z in range(-5, 0): world.set_block(o.x + x, o.y, o.z + z, Blocks.AIR)
	return "" if way == "way" else "the door opens onto a wall: %s" % way

## houses as people build them: [what, floor's height, what's put up or taken away, bed]. All of them are homes
func test_real_houses_are_homes() -> String:
	var o := at
	for k in ["one step up", "a deep porch", "a bedroom", "two floors"]:
		_clear()
		var up := int(k == "one step up")
		var long := 11 if k == "a bedroom" else 9
		var high := 7 if k == "two floors" else 3
		_box(0, 0, 0, long - 1, high + up, 8, Blocks.PLANKS)
		_box(1, up, 1, long - 2, high + up - 1, 7, Blocks.AIR)
		if k == "a deep porch": _box(0, 3, -4, 8, 3, -1, Blocks.PLANKS)
		if k == "a bedroom":
			_box(5, 0, 1, 5, 2, 7, Blocks.PLANKS)
			_door(5, 0, 4, 1)
		if k == "two floors":
			_box(1, 3, 1, 7, 3, 7, Blocks.PLANKS)
			_box(1, 0, 1, 1, 3, 1, Blocks.LADDER)
		_door(2, up, 0, 0)
		_box(3, up, 1, 3, up, 1, Blocks.TORCH)
		_box(3, up, 2, 3, up, 2, 23)                    # a furnace with a fire in it
		var bed := o + Vector3i(long - 3, 4 if k == "two floors" else up, 6)
		world.set_block(bed.x, bed.y, bed.z, Blocks.BED)
		var h := Towns.home(world, bed)
		if h.lacks != "": return "%s: it lacks %s" % [k, h.lacks]
		if h.prof != "smith": return "%s: with a fire in the furnace it draws a %s" % [k, h.prof]
		if h.door.z >= o.z: return "%s: they'd stand inside, at %s" % [k, h.door - o]
	_clear()
	return ""

func _box(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, id: int) -> void:
	for y in range(y0, y1 + 1):
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1): world.set_block(at.x + x, at.y + y, at.z + z, id)

func _door(x: int, y: int, z: int, way: int) -> void:
	world.set_block(at.x + x, at.y + y, at.z + z, Structures.DOOR, way)
	world.set_block(at.x + x, at.y + y + 1, at.z + z, Structures.DOOR, way | Structures.DOOR_TOP)

func _clear() -> void: _box(-6, 0, -6, 23, 7, 11, Blocks.AIR)

func test_a_hut_full_of_beds_is_one_home() -> String:
	var bed := _hut(0)
	for p in [Vector3i(2, 0, 3), Vector3i(3, 0, 3), Vector3i(3, 0, 2)]: world.set_block(at.x + p.x, at.y, at.z + p.z, Blocks.BED)
	var t := _towns()
	_look(t)
	Events.emit_event("villager_trade", {"count": 1, "village": id})
	var free := t.free_homes(id)
	for i in 5: t.dawn()
	var n: int = t.known[id].people.size()
	# and a night in their bed doesn't put them out
	var said := ""
	if free.size() != 1 or n != 1: said = "%d homes, %d people for one small hut" % [free.size(), n]
	else:
		var theirs: Vector3i = t.known[id].people[0].bed
		t.survival = {"bed_spawn": true, "spawn_point": Vector3(theirs) + Vector3(0.5, 1.0, 0.5)}
		_look(t, 5.0)
		t.dawn()
		if t.known[id].people.size() != 1: said = "you slept in their bed and they've lost their home"
	t.stop()
	_clear()
	return said if said != "" or bed != Vector3i.ZERO else "no hut"

func test_away_and_homeless_is_not_waited_for() -> String:
	var bed := _hut(0)
	var t := _towns()
	var c := Care.new(world)
	t.care = c; c.towns = t
	_look(t)
	Events.emit_event("villager_trade", {"count": 1, "village": id})
	t.dawn()
	var base := int(t.known[id].base)
	c.gone[id] = [1, Towns.NEW]
	var away := t.people(id)
	world.set_block(bed.x, bed.y, bed.z, Blocks.AIR)
	Events.emit_event("block_broken", {"id": Blocks.BED, "pos": bed})
	_look(t, 3.0)
	t.dawn()
	var n := t.people(id)
	var said := ""
	if away != base: said = "%d people with the newcomer away, not %d" % [away, base]
	elif n != base or c.gone.has(id): said = "%d people, still away: %s" % [n, c.gone]
	c.stop(); t.stop()
	_clear()
	return said

## the same grove counts the same, wherever the well lies between the regions
func test_the_land_counts_where_you_tended_it() -> String:
	var c := Care.new(world)
	c.stop()
	c.shown[Vector2i(0, 0)] = 60.0
	for p in [Vector2(32, 32), Vector2(60, 32), Vector2(62, 62)]:
		if absf(c.tended(p.x, p.y) - 60.0) > 0.1: return "at %s it's %.1f" % [p, c.tended(p.x, p.y)]
	c.shown[Vector2i(1, 0)] = -60.0
	if absf(c.tended(64, 32)) > 0.1: return "what you ruined next to it doesn't count"
	return "" if c.tended(600, 600) == 0.0 else "far away it counts too"

func test_somebody_moves_in_and_out() -> String:
	var bed := _hut(0)
	var t := _towns()
	var said := _moves(t, bed)
	t.stop()
	return said

func _moves(t: Towns, bed: Vector3i) -> String:
	_look(t)
	if not t.known.has(id): return "you stand in it and don't know it"
	if t.known[id].name == "" or t.known[id].name != Towns.name_of(id): return "it has no name"
	var base := t.people(id)
	if t.free_homes(id) != [bed]: return "free homes: %s, the hut's bed is at %s" % [t.free_homes(id), bed]
	t.dawn()
	if t.people(id) != base: return "somebody moves in where nobody knows you"
	Events.emit_event("villager_trade", {"count": 1, "village": id})
	if t.rank(id) != 1: return "you've traded and it's no hamlet"
	var c := Care.new(world)
	t.care = c; c.towns = t
	c.land[Care.region(v.x, v.z)] = [-60.0, -60.0, 0.0]
	c.shown[Care.region(v.x, v.z)] = -60.0
	t.dawn()
	if t.people(id) != base:
		c.stop()
		return "somebody moves into a land that's wearing out"
	c.shown.clear(); c.land.clear()
	t.dawn(); t.dawn()
	c.stop()
	if t.people(id) != base + 1: return "%d people after one home, not %d" % [t.people(id), base + 1]
	var there: Array = world.gen.structures.residents(v)
	var who: Dictionary = there.back()
	if there.size() != base + 1 or int(who.vi) < Towns.NEW: return "the village doesn't know its new neighbour"
	if c._back.size() != 1: return "nobody will be standing at the door"
	# saved and opened again
	t.stop()
	if not (world.gen.structures.newcomers as Dictionary).is_empty(): return "they stay behind when the world closes"
	var again := _towns(JSON.parse_string(JSON.stringify(t.to_dict())))
	again.care = c; c.towns = again
	_look(again)
	var n := again.people(id)
	if n != base + 1 or again.rank(id) != 1: 
		again.stop()
		return "after loading %d people, rank %d" % [n, again.rank(id)]
	# and with the bed gone they move on
	world.set_block(bed.x, bed.y, bed.z, Blocks.AIR)
	Events.emit_event("block_broken", {"id": Blocks.BED, "pos": bed})
	_look(again, 2.0)
	again.dawn()
	n = again.people(id)
	var left := c.left(id, int(who.vi))
	again.stop()
	if n != base: return "without a bed they stay"
	return "" if left else "whoever lost their home doesn't leave"

func test_a_hamlet_becomes_a_village() -> String:
	for i in 3: _hut(i * 7)
	var t := _towns()
	_look(t)
	Events.emit_event("villager_trade", {"count": 1, "village": id})
	for i in 6: t.dawn()
	var said := ""
	if t.people(id) != int(t.known[id].base) + 3: said = "three huts, %d newcomers" % (t.people(id) - int(t.known[id].base))
	var c := Care.new(world)
	t.care = c
	_look(t, 1.0)
	if said == "" and (t.rank(id) != 1 or t.grown() or t.safe(v.x, v.z)): said = "it grew with the Knight awake"
	Game.world_info["bosses"] = {"knight": true}
	c.shown[Care.region(v.x, v.z)] = 90.0
	told.clear()
	_look(t, 1.0)
	var open := t.needs(id)
	if said == "" and t.rank(id) != 2: said = "it still lacks %s" % [open]
	if said == "" and not told.has("village"): said = "nobody hears of it"
	if said == "" and (not t.safe(v.x + 10.0, v.z) or t.safe(v.x + 60.0, v.z)): said = "its streets aren't the safe ones"
	Game.world_info["bosses"] = {}
	c.stop()
	t.stop()
	if said != "": return said
	var few := StructureLoot.villager_trades("farmer", id, 1)
	var more := StructureLoot.villager_trades("farmer", id, 1, 1)
	if more.slice(0, few.size()) != few: return "the trades they had are other ones now"
	return "" if more.size() == few.size() + 1 or few.size() >= StructureLoot.trade_list("farmer").size() else "no more to trade"

## on Peaceful the Barrow Knight never wakes, so no village waits for him to be beaten
func test_peaceful_does_not_wait_for_the_knight() -> String:
	var t := _towns()
	t._meet(v)
	t.known[id].rank = 1
	var asks := func() -> bool: return t.needs(id).any(func(n: Array) -> bool: return String(n[0]).contains("Knight"))
	var gen := world.gen_version
	world.gen_version = 2
	var was: bool = asks.call()
	Game.world_info["rules"] = {"difficulty": "peaceful"}
	var now: bool = asks.call()
	Game.world_info.erase("rules")
	world.gen_version = gen
	t.stop()
	if not was: return "on Normal nobody asks for the Knight"
	return "on Peaceful they ask for the Knight, who sleeps" if now else ""

func test_you_are_told_what_a_bed_lacks() -> String:
	var bed := _hut(0)
	world.set_block(at.x + 1, at.y, at.z + 1, Blocks.AIR)
	var t := _towns()
	toasts.clear()
	Events.emit_event("block_placed", {"id": Blocks.BED, "pos": bed})
	_look(t, 1.5)
	var first: String = toasts.back() if not toasts.is_empty() else ""
	world.set_block(at.x + 1, at.y, at.z + 1, Blocks.TORCH)
	Events.emit_event("block_placed", {"id": Blocks.TORCH, "pos": at})
	_look(t, 1.5)
	var then: String = toasts.back() if not toasts.is_empty() else ""
	var n := toasts.size()
	_look(t, 20.0)
	t.stop()
	if not first.contains("light"): return "it says: %s" % first
	if not then.contains("standing free"): return "then it says: %s" % then
	return "" if toasts.size() == n else "and goes on: %s" % [toasts]

func test_every_village_has_its_own_name() -> String:
	var names := {}
	for i in 60: names[Towns.name_of("%d:%d" % [i * 251 - 4000, i * 97])] = true
	return "" if names.size() >= 54 else "only %d names for 60 villages" % names.size()

func test_zz_cleanup() -> String:
	Events.off("toast", _toast)
	Events.off("town", _town)
	Game.world_info = _info
	player.free()
	world.queue_free()
	await tree.process_frame
	return ""
