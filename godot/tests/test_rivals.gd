extends "res://tests/rival_ground.gd"
## Named rivals, the records (world/rivals.gd): which deaths make one, whose arrow it was, at most three, where the lairs
## lie, names, epithets and traits, what a rival gains by getting you again and how far your bosses let it, and that all of
## it survives world.json. The creature itself: test_rival_creature.gd.

class FakeLand extends RefCounted:
	var h := func(_x: int, _z: int) -> int: return 60
	var village := {}
	func surface_height(x: int, z: int) -> int: return h.call(x, z)
	func nearest_village(_x: float, _z: float, _far: float) -> Dictionary: return village

func test_the_four_that_can_and_what_cannot() -> String:
	for type in ["zombie", "skeleton", "spider", "slime"]:
		_reset()
		var m := _killed_by(type)
		if deaths.size() != 1 or deaths[0].killer != m: return "%s: the death doesn't say who" % type
		var all := RivalManager.living()
		if all.size() != 1: return "%s: %d rivals" % [type, all.size()]
		var r: Dictionary = all[0]
		if r.type != type or r.rank != 1 or r.kills != 1 or r.day != 4 or r.seen or r.traits.size() != 1: return "%s: %s" % [type, r]
		if not r.traits[0] in RivalManager.TRAITS[type]: return "%s is %s" % [type, r.traits]
	_reset()
	var small := mm.spawn("slime", _at(1, 0))
	small.set_size(1)
	sv.health = 1.0
	mm._fill_ctx()
	mm.melee(small)
	if deaths.size() != 1: return "the small slime didn't get you"
	if not RivalManager.living().is_empty(): return "a small slime"
	_reset()
	var guard := mm.spawn("zombie", _at(1, 0))
	guard.barrow = "a room"
	sv.health = 1.0
	mm._fill_ctx()
	mm.melee(guard)
	if not RivalManager.living().is_empty(): return "a Barrow's guard"
	_reset()
	mm.spawn("knight", _at(6, 0))
	_killed_by("skeleton")
	if not RivalManager.living().is_empty(): return "one of the Knight's archers"
	return ""

func test_other_deaths_and_peaceful() -> String:
	_reset()
	mm.spawn("zombie", _at(1, 0))
	sv.damage(50.0, "That was too far to fall.", {"raw": true})
	if deaths.size() != 1 or deaths[0].killer != null: return "a fall: %s" % [deaths]
	if not RivalManager.living().is_empty(): return "a rival from a fall"
	_reset("peaceful")
	var m := mm.spawn("zombie", _at(1, 0))
	Events.emit_event("player_damage", {"amount": 50.0, "cause": "x", "mob": m})
	if not RivalManager.living().is_empty(): return "a rival on peaceful"
	return ""

## the arrow says whose it was, as "shooter" (Thornhide pricks "mob"), and not once the archer is dead or gone
func test_whose_arrow() -> String:
	for fate in ["lives", "dead", "gone"]:
		_reset()
		var m := mm.spawn("skeleton", _at(9, 0))
		m.yaw = -PI / 2
		sv.health = 1.0
		mm._fill_ctx()
		var a := mm.launch_arrow(_at(0, 0) + Vector3(0, 1, 0), Vector3(-1, 0, 0), "mob", 3.0)
		mm.shoot_at_player(m)
		if mm.arrows[1].by != m: return "the arrow doesn't know its archer"
		a.by = m
		if fate == "dead": m.dead = 0.5
		if fate == "gone":
			mm.mobs.erase(m)
			m.free()
		if not mm.arrow_hits_player(a): return "it missed"
		if hurts.size() != 1 or hurts[0].has("mob") or hurts[0].has("shooter") != (fate == "lives"): return "%s: %s" % [fate, hurts]
		if deaths.size() != 1: return "%s: no death" % fate
		if RivalManager.living().size() != (1 if fate == "lives" else 0): return "%s: %d rivals" % [fate, RivalManager.living().size()]
	return ""

func test_three_at_most() -> String:
	_reset()
	for i in 3:
		_killed_by("zombie", 1.0 + i)
		sv.respawn()
	if RivalManager.living().size() != 3: return "%d of three" % RivalManager.living().size()
	var said := toasts.filter(func(t) -> bool: return t.begins_with("The zombie that killed you has a name now: "))
	if said.size() != 3: return "told: %s" % [toasts]
	toasts.clear()
	_killed_by("spider", 4.0)
	sv.respawn()
	if RivalManager.living().size() != 3: return "a fourth"
	if not "The spider that got you looks pleased with itself." in toasts: return "it doesn't gloat: %s" % [toasts]
	RivalManager.living()[0]["beaten"] = 5
	_killed_by("spider", 4.0)
	if RivalManager.living().size() != 3 or RivalManager.records().size() != 4: return "no room after one is beaten"
	var ids := RivalManager.records().map(func(r) -> int: return r.id)
	if ids != [1, 2, 3, 4]: return "ids %s" % [ids]
	return ""

## far enough from where you fell, your bed and each other that you never meet all three, and on dry land
func test_lairs() -> String:
	for round_ in 8:
		_reset()
		rm.rng.seed = 100 + round_
		sv.spawn_point = _at(90, 0)
		for i in 3: _killed_by("zombie", 1.0 + i)
		var all := RivalManager.living()
		if all.size() != 3: return "round %d: %d found a lair" % [round_, all.size()]
		for i in 3:
			var at := Vector2(all[i].x, all[i].z)
			for p in [player.position, sv.spawn_point, sv.world_spawn]:
				if at.distance_to(Vector2(p.x, p.z)) < 58.0: return "a lair %.0f from %s" % [at.distance_to(Vector2(p.x, p.z)), p]
			if world.gen.surface_height(int(at.x), int(at.y)) <= WorldGen.SEA: return "a lair in the water"
			if not world.gen.nearest_village(at.x, at.y, RivalManager.VILLAGE_FREE - 2.0).is_empty(): return "a lair by a village"
			for j in i:
				if at.distance_to(Vector2(all[j].x, all[j].z)) < 118.0: return "two lairs %.0f apart" % at.distance_to(Vector2(all[j].x, all[j].z))
	return ""

func test_good_land() -> String:
	var land := FakeLand.new()
	if not RivalManager.good_land(land, 0, 0): return "a meadow"
	land.village = {"x": 10}
	if RivalManager.good_land(land, 0, 0): return "a village"
	land.village = {}
	for bad: Array in [["a pond", func(x, z): return 40 if x == 0 and z == 0 else 47], ["a rock in the sea", func(x, z): return 48 if x == 0 and z == 0 else 40],
			["a cliff", func(x, _z): return 60 if x < 3 else 75], ["a peak", func(_x, _z): return 120], ["the sea", func(_x, _z): return 30]]:
		land.h = bad[1]
		if RivalManager.good_land(land, 0, 0): return bad[0]
	return ""

func test_names() -> String:
	var by := RandomNumberGenerator.new()
	by.seed = 3
	for type in RivalManager.NAMES:
		var taken := []
		for i in 20:
			var n := RivalManager.name_for(type, by, taken)
			if taken.any(func(r) -> bool: return r.name == n): return "%s twice" % n
			if n.length() < 5 or n.length() > 16: return "\"%s\"" % n
			taken.append({"name": n})
	if RivalManager.title({"name": "Grim Rattle", "epithet": "the One-Eyed"}) != "Grim Rattle, the One-Eyed": return "with the"
	if RivalManager.title({"name": "Mossgut", "epithet": "Stormborn"}) != "Mossgut Stormborn": return "without"
	return ""

func test_traits_and_epithets() -> String:
	var by := RandomNumberGenerator.new()
	by.seed = 5
	if RivalManager.first_trait("skeleton", {"far": true, "day": true}, by) != "sharpshooter": return "shot from afar"
	if RivalManager.first_trait("zombie", {"day": true}, by) != "sunproof": return "a zombie by day"
	if RivalManager.first_trait("spider", {"cave": true}, by) != "keen": return "in a cave"
	for type in RivalManager.TRAITS:
		for i in 12:
			var has := [RivalManager.first_trait(type, {}, by)]
			while true:
				var t := RivalManager.next_trait(type, has, by)
				if t == "": break
				if t in has: return "%s twice" % t
				has.append(t)
			if has.filter(func(t) -> bool: return t in RivalManager.NUMBERS).size() != 1: return "%s: %s" % [type, has]
	for type in RivalManager.TRAITS:
		for t in RivalManager.TRAITS[type]:
			if not RivalManager.EPITHETS.has(t): return "no epithet for %s" % t
	if RivalManager.epithet_for({"rain": true, "far": true}, "quick", by, []) != "Stormborn": return "in the rain"
	if RivalManager.epithet_for({"rain": true, "far": true}, "quick", by, [{"epithet": "Stormborn"}]) != "the Far-Shot": return "a second in the rain"
	return ""

## what kind of death it was: the open platform by night and by day, in the rain, under a roof, by a thief of the last blow
func test_how_it_was() -> String:
	_reset()
	var m := mm.spawn("skeleton", _at(13, 0))
	var how := rm.how_it_was(m)
	if not how.far or not how.night or how.day or how.rain or how.cave or how.one_blow: return "by night: %s" % how
	m.place(_at(3, 0))
	Game.daylight = 1.0
	Game.rain = 1.0
	how = rm.how_it_was(m)
	if how.far or how.night or not how.day or not how.rain: return "by day in the rain: %s" % how
	var other := mm.spawn("zombie", _at(1, 0))
	Events.emit_event("player_damage", {"amount": 1.0, "cause": "x", "mob": other})
	if not rm.how_it_was(m).one_blow: return "it did steal the last blow"
	Events.emit_event("player_damage", {"amount": 1.0, "cause": "x", "shooter": m})
	if rm.how_it_was(m).one_blow: return "it had hit you before"
	return ""

func test_getting_you_again() -> String:
	_reset()
	_killed_by("skeleton")
	var r: Dictionary = RivalManager.living()[0]
	r.hp = 0.4
	sv.respawn()
	toasts.clear()
	rm.bested_by(r.id)
	if r.rank != 1 or r.kills != 2 or r.hp != 1.0 or r.traits.size() != 1: return "before the Knight: %s" % r
	rm._on_got_up({})
	if toasts != ["%s has bested you 2 times" % r.name]: return "told: %s" % [toasts]
	fake.progression.down = ["thornback"]
	if rm.rank_cap() != 1: return "the Thornback alone lets it to %d" % rm.rank_cap()
	fake.progression.down = ["knight"]
	rm.bested_by(r.id)
	rm.bested_by(r.id)
	if r.rank != 2 or r.traits.size() != 2: return "after the Knight: %s" % r
	fake.progression.down = ["knight", "thornback"]
	rm.bested_by(r.id)
	rm.bested_by(r.id)
	if r.rank != 3 or r.traits.size() != 3 or r.kills != 6: return "after the Thornback: %s" % r
	rm.beaten(r.id)
	if not RivalManager.living().is_empty() or r.beaten != 4: return "beaten: %s" % r
	rm.bested_by(r.id)
	if r.kills != 6: return "it got you after its end"
	return ""

## through world.json and back every number is a float: everything still works
func test_saved_and_read() -> String:
	_reset()
	_killed_by("zombie")
	Game.world_info["rivals"] = JSON.parse_string(JSON.stringify(Game.world_info.rivals))
	fake.progression.down = ["knight"]
	rm.bested_by(1)
	var r := RivalManager.find(1)
	if r.is_empty() or int(r.rank) != 2 or int(r.kills) != 2 or r.traits.size() != 2: return "%s" % r
	_killed_by("spider", 2.0)
	if RivalManager.living().size() != 2 or RivalManager.living()[1].id != 2: return "the next one: %s" % [RivalManager.living()]
	Game.world_info["rivals"] = "broken"
	if not RivalManager.living().is_empty(): return "a broken record"
	return ""

func test_zz_cleanup() -> String:
	await _put_back()
	return ""
