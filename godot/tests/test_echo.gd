extends RefCounted
## The death echo and the Second Wind charm (world/echo_manager.gd, entities/echo.gd): the fight-style notes and
## picks, which deaths make an echo (fights yes; falls, lava, the void, traps, peaceful no), the inventory going into
## the echo instead of onto the ground, one echo at a time, the echo's numbers from your gear, it waiting then
## fighting, a bulwark's guard, it never being saved with the creatures or despawning, coming back from the record,
## the reward when you beat it, and Second Wind (once a day). Same raised stone platform as test_mossling.gd.

const DT := 1.0 / 60.0
const R := 12
const SWORD := 121          # iron sword (dmg 6)
const IRON_CHEST := 155
const BOW := 165
const DIRT := 3

class FakeMain extends Node:
	var player: Player
	var survival: Survival
	var inventory: Inventory
	var world: VoxelWorld
	var mobs: MobManager
	var dims = null
	var day := 1
	var saves := 0
	func save_game() -> void:
		saves += 1

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var sv: Survival
var inv: Inventory
var em: EchoManager
var fake: FakeMain
var spawn := Vector3.ZERO
var c := Vector3i.ZERO
var drops: Array = []
var hurts: Array = []
var toasts: Array = []
var _saved_info := {}
var _saved_state := 0

func _on_drop(d: Dictionary) -> void:
	drops.append(d)

func _on_damage(d: Dictionary) -> void:
	hurts.append(d)

func _on_toast(d: Dictionary) -> void:
	toasts.append(String(d.get("text", "")))

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	_saved_state = Game.state
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	world = VoxelWorld.new(4243)
	world.render_distance = 3
	tree.root.add_child(world)
	spawn = world.gen.find_spawn()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(spawn, 50.0)
		await tree.process_frame
		if _ready_around(spawn, 3):
			break
	var cx := floori(spawn.x) + 24
	var cz := floori(spawn.z)
	var top := 0
	for z in range(cz - R - 2, cz + R + 3):
		for x in range(cx - R - 2, cx + R + 3):
			top = maxi(top, Spawner.ground_y(world, x, z))
	var h := mini(top + 7, Blocks.CH - 12)
	c = Vector3i(cx, h, cz)
	for z in range(cz - R - 2, cz + R + 3):
		for x in range(cx - R - 2, cx + R + 3):
			for y in range(h - 6, h + 8):
				var inside := absi(x - cx) <= R and absi(z - cz) <= R
				world.set_block(x, y, z, Blocks.STONE if inside and y == h else Blocks.AIR)
	player = Player.new()           # not in the tree: a stationary target
	player.position = _at(0, 0)
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	inv = Inventory.new()
	sv = Survival.new()
	sv.setup(player, inv)
	sv.spawn_point = _at(200, 0)
	fake = FakeMain.new()
	fake.player = player
	fake.survival = sv
	fake.inventory = inv
	fake.world = world
	fake.mobs = mm
	em = EchoManager.new()
	em.setup(fake)
	Events.on("spawn_drop", _on_drop)
	Events.on("player_damage", _on_damage)
	Events.on("toast", _on_toast)

func _ready_around(p: Vector3, r: int) -> bool:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if not world.is_ready_at(floori(p.x) + dx * 16, floori(p.z) + dz * 16):
				return false
	return true

func _at(dx: float, dz: float) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + 1, c.z + 0.5 + dz)

func _reset(difficulty := "normal") -> void:
	mm.clear()
	mm.spawning = false
	em.echo = null
	drops.clear()
	hurts.clear()
	toasts.clear()
	Game.world_info.erase("echo")
	Game.world_info.erase("echo_notes")
	Game.world_info.erase("second_wind_day")
	Game.world_info.rules.difficulty = difficulty
	Game.state = Game.State.PLAYING
	Game.daylight = 1.0
	player.creative = false
	player.position = _at(0, 0)
	sv.dead = false
	sv.health = Survival.MAX_HEALTH
	inv.clear()
	fake.day = 1

func _gear() -> void:
	inv.slots[0] = Items.mk_stack(SWORD, 1, 200)
	inv.slots[1] = Items.mk_stack(DIRT, 40)
	inv.slots[2] = Items.mk_stack(BOW, 1, 300)
	inv.armor[1] = Items.mk_stack(IRON_CHEST, 1, 200)

## a creature's killing blow, the way MobManager.melee sends it
func _killed_by_zombie() -> void:
	Events.emit_event("player_damage", {"amount": 500.0, "cause": "A zombie got you.", "from": player.position + Vector3(1, 0, 0)})

func _run(seconds: float, until := Callable()) -> bool:
	for i in int(seconds / DT):
		mm.tick(DT)
		em._physics_process(DT)
		if until.is_valid() and until.call():
			return true
	return false

func _echo() -> Mob:
	for m in mm.mobs:
		if m.type == "echo" and m.alive():
			return m
	return null

func test_styles_from_notes() -> String:
	if EchoManager.style_for({}) != "brawler": return "no notes should be a brawler"
	if EchoManager.style_for({"melee": 2.0, "ranged": 1.0}) != "brawler": return "too few blows should still be a brawler"
	if EchoManager.style_for({"melee": 3.0, "ranged": 9.0}) != "marksman": return "mostly ranged should be a marksman"
	if EchoManager.style_for({"melee": 10.0, "build": 5.0}) != "bulwark": return "building a lot in fights should be a bulwark"
	if EchoManager.style_for({"melee": 10.0, "hitrun": 5.0}) != "skirmisher": return "hit and back off should be a skirmisher"
	if EchoManager.style_for({"melee": 10.0, "hitrun": 2.0, "build": 1.0}) != "brawler": return "plain melee should be a brawler"
	return ""

func test_notes_are_taken_and_stay_small() -> String:
	_reset()
	var z := mm.spawn("zombie", _at(2, 0))
	if z == null: return "no zombie"
	mm.hit(z, 1.0, player.position, false)          # close: melee
	z.place(_at(10, 0))
	mm.hit(z, 1.0, player.position, false)          # from 10 blocks: ranged
	var n := EchoManager.notes()
	if float(n.melee) != 1.0 or float(n.ranged) != 1.0: return "notes after two blows: %s" % n
	# back off after a close blow: a hit-and-run
	z.place(_at(2, 0))
	mm.hit(z, 1.0, player.position, false)
	player.position = _at(-3, 0)
	em._physics_process(1.1)                        # a second later (the zombie isn't ticked, so it stays put)
	if float(EchoManager.notes().hitrun) != 1.0: return "backing off wasn't noted: %s" % EchoManager.notes()
	# a block placed with a monster close by
	Events.emit_event("block_placed", {})
	if float(EchoManager.notes().build) != 1.0: return "building in a fight wasn't noted"
	for i in 200:
		EchoManager.note("melee")
	var total := 0.0
	for k in EchoManager.notes(): total += float(EchoManager.notes()[k])
	if total > EchoManager.NOTES_CAP: return "notes grew past the cap (%.1f)" % total
	return ""

func test_which_deaths_make_an_echo() -> String:
	_reset()
	for cause in ["That was too far to fall.", "The lava closed over you.", "You fell, and there was no ground.",
			"You went hungry for too long.", "You ran out of air.", "A dart trap got you."]:
		if em.is_fight(cause): return "'%s' counted as a fight" % cause
	if not em.is_fight("A zombie got you.") or not em.is_fight("The Cinder Tyrant got you."): return "a creature's blow isn't a fight"
	em._last_fight_ms = -1000000
	if em.is_fight("The fire got the better of you."): return "burning with no fight counted"
	em._last_fight_ms = Time.get_ticks_msec()
	if not em.is_fight("The fire got the better of you."): return "burning right after an imp hit didn't count"
	# a fall: things drop as before
	_gear()
	sv.damage(100.0, "That was too far to fall.", {"raw": true})
	if EchoManager.has_echo() or drops.size() != 4: return "a fall made an echo or didn't drop (%d drops)" % drops.size()
	# peaceful: no echo
	_reset("peaceful")
	_gear()
	_killed_by_zombie()
	if EchoManager.has_echo(): return "an echo on peaceful"
	return ""

func test_a_fight_death_makes_an_echo() -> String:
	_reset()
	_gear()
	for i in 6: EchoManager.note("melee")
	_killed_by_zombie()
	if not sv.dead: return "the blow didn't kill"
	if not drops.is_empty(): return "things dropped on the ground (%d)" % drops.size()
	if not inv.is_empty(): return "the inventory wasn't cleared"
	var rec := EchoManager.record()
	if rec.is_empty(): return "no echo record"
	if rec.slots.size() != Inventory.SIZE or rec.armor_stacks.size() != 4: return "the record lost slots"
	if rec.style != "brawler" or int(rec.weapon) != SWORD: return "style %s, weapon %d" % [rec.style, int(rec.weapon)]
	if int(rec.armor[1]) != IRON_CHEST: return "it isn't wearing your chestplate: %s" % [rec.armor]
	if float(rec.hp) <= 20.0 or float(rec.dmg) > 6.0: return "numbers off: hp %.1f dmg %.1f" % [float(rec.hp), float(rec.dmg)]
	var e := _echo()
	if e == null: return "no echo rose"
	if e.body.pos.distance_to(_at(0, 0)) > 1.5: return "it rose away from where you fell"
	if e.save().size() != 0: return "the echo would be saved with the creatures"
	await tree.process_frame
	if fake.saves == 0: return "the game wasn't saved after the echo rose"
	# one at a time: the next fight death drops as before
	sv.dead = false
	sv.health = 20.0
	Game.state = Game.State.PLAYING
	inv.slots[0] = Items.mk_stack(DIRT, 5)
	_killed_by_zombie()
	if drops.size() != 1: return "a second death made another echo (%d drops)" % drops.size()
	return ""

## over the void (the Skyreach): a blow that kills you in the air leaves no echo that falls for ever and keeps the next one
## from rising. What you carried falls. One that was left out there earlier comes ashore
func test_no_echo_over_the_void() -> String:
	_reset()
	var hole := Vector3i(c.x + R + 7, c.y, c.z)
	for x in range(hole.x - 4, hole.x + 5):
		for z in range(hole.z - 4, hole.z + 5):
			for y in c.y + 8: world.set_block(x, y, z, Blocks.AIR)
	var over := Vector3(hole) + Vector3(0.5, 3, 0.5)
	if EchoManager.has_ground(world, over): return "there's ground under the hole"
	_gear()
	player.position = over
	player.world = world
	var told := {}
	var cb := func(d: Dictionary) -> void: told.merge(d, true)
	Events.on("player_died", cb)
	_killed_by_zombie()
	Events.off("player_died", cb)
	player.world = null
	if EchoManager.has_echo() or _echo() != null: return "an echo rose over the void"
	if drops.size() != 4: return "%d of 4 things fell" % drops.size()
	if not told.get("lost", false): return "nobody says that your things are lost"
	_reset()
	_gear()
	_killed_by_zombie()
	var rec := EchoManager.record()
	mm.remove(_echo())
	em.echo = null
	rec.x = over.x
	rec.y = over.y
	rec.z = over.z
	em._ensure()
	var e := _echo()
	if e == null: return "the echo out there never came ashore"
	if not EchoManager.has_ground(world, e.body.pos) or Vector2(e.body.pos.x - over.x, e.body.pos.z - over.z).length() > 12.0: return "it came ashore at %s" % e.body.pos
	# struck over the edge, it rises again where it was
	var home := Vector3(rec.x, rec.y, rec.z)
	e.place(Vector3(over.x, 0.0, over.z))
	em._ensure()
	if _echo() == null or _echo().body.pos.distance_to(home) > 0.1: return "over the edge, it stayed there"
	return ""

func test_marksman_holds_your_bow() -> String:
	_reset()
	_gear()
	for i in 10: EchoManager.note("ranged")
	_killed_by_zombie()
	var rec := EchoManager.record()
	if rec.style != "marksman" or int(rec.weapon) != BOW: return "a marksman with %d" % int(rec.weapon)
	return ""

func test_waits_then_fights() -> String:
	_reset()
	_gear()
	_killed_by_zombie()
	var e := _echo()
	if e == null: return "no echo"
	sv.dead = false
	Game.state = Game.State.PLAYING
	hurts.clear()
	player.position = _at(-12, -12) + Vector3(-12, 0, 0)   # ~27 blocks away: it waits
	_run(3.0)
	if e.get("engaged") == true or not hurts.is_empty(): return "it fought you from far away"
	if e.body.pos.distance_to(_at(0, 0)) > 5.0: return "it wandered off its spot"
	player.position = _at(-6, 0)
	if not _run(10.0, func(): return not hurts.is_empty()): return "it never landed a blow"
	if e.get("engaged") != true: return "not engaged"
	if String(hurts[0].cause) != "Your echo got you.": return "cause: %s" % hurts[0].cause
	if e.persistent() != true: return "it can despawn"
	return ""

## killed at home: you get up beside your echo with nothing in your hands. It used to strike you down there again and again
func test_lets_you_be_where_you_wake() -> String:
	_reset()
	_gear()
	_killed_by_zombie()
	sv.dead = false
	sv.health = 20.0
	Game.state = Game.State.PLAYING
	hurts.clear()
	var e := _echo()
	player.position = _at(5, 0)
	if not _run(6.0, func() -> bool: return not hurts.is_empty()): return "far from your bed it doesn't fight"
	sv.spawn_point = _at(5, 0)
	Events.emit_event("got_up", {"pos": sv.spawn_point})
	sv.health = 20.0
	hurts.clear()
	if _run(12.0, func() -> bool: return not hurts.is_empty()): return "it struck you where you woke"
	if bool(e.get("engaged")): return "it's still after you"
	if mm.hostiles_near(player.position, 10.0) != 0: return "it keeps you from sleeping, though it only waits"
	mm.hit(e, 1.0, player.position, false)
	var struck := _run(8.0, func() -> bool: return not hurts.is_empty())
	var near := mm.hostiles_near(e.body.pos, 10.0)
	sv.spawn_point = _at(200, 0)
	if near == 0: return "in the middle of a fight with it you could sleep"
	return "" if struck else "it doesn't fight back once you strike it"

## near a living boss it bides (two fights at once would be a trap), until you strike it
func test_bides_near_a_boss() -> String:
	_reset()
	_gear()
	_killed_by_zombie()
	var e := _echo()
	if e == null: return "no echo"
	sv.dead = false
	Game.state = Game.State.PLAYING
	var boss := mm.spawn("cow", _at(9, 9))
	if boss == null: return "no stand-in boss"
	boss.def = boss.def.duplicate()
	boss.def.boss = true
	player.position = _at(-6, 0)
	hurts.clear()
	_run(5.0)
	if e.get("engaged") == true or not hurts.is_empty(): return "it fought you beside a living boss"
	mm.hit(e, 1.0, player.position, false)
	if not _run(1.0, func(): return e.get("engaged") == true): return "it didn't fight back when struck"
	_reset()
	return ""

func test_bulwark_guard() -> String:
	_reset()
	_gear()
	for i in 10: EchoManager.note("melee")
	for i in 6: EchoManager.note("build")
	_killed_by_zombie()
	var e := _echo()
	if e == null or e.get("style") != "bulwark": return "not a bulwark"
	e.set("guarding", true)
	e.yaw = 0.0                                   # facing +z
	var front := e.damage_taken(e.body.pos + Vector3(0, 0, 3))
	var side := e.damage_taken(e.body.pos + Vector3(3, 0, 0))
	if front >= 0.5 or side != 1.0: return "guard: front %.2f side %.2f" % [front, side]
	e.set("guarding", false)
	if e.damage_taken(e.body.pos + Vector3(0, 0, 3)) != 1.0: return "no guard should take the whole blow"
	return ""

func test_comes_back_from_the_record() -> String:
	_reset()
	_gear()
	_killed_by_zombie()
	var e := _echo()
	mm.remove(e)
	em.echo = null
	em._ensure()
	var again := _echo()
	if again == null: return "it didn't come back"
	if again.get("weapon") != SWORD: return "it came back without your sword"
	# out of range: not made
	mm.remove(again)
	em.echo = null
	player.position = _at(0, 0) + Vector3(200, 0, 0)
	em._ensure()
	if _echo() != null: return "made while you were far away"
	return ""

## you hit something and were gone the next moment (home from the Emberdeep, or through a portal): the creature is freed
## before the second is over in which the blow is judged. The echo has to come back all the same.
func test_comes_back_when_what_you_hit_is_gone() -> String:
	_reset()
	_gear()
	_killed_by_zombie()
	mm.remove(_echo())
	em.echo = null
	var z := mm.spawn("zombie", _at(0, 0))
	em._checks = [[z, 1.0, 0.1]]
	mm.mobs.erase(z)
	z.free()
	em._ensure_t = 0.1
	for i in 10: em._physics_process(0.1)
	if not em._checks.is_empty(): return "it's still judging the blow"
	return "" if _echo() != null else "your echo, and all you carried, doesn't come back"

func test_beating_it_gives_everything_back() -> String:
	_reset()
	_gear()
	_killed_by_zombie()
	var e := _echo()
	sv.dead = false
	Game.state = Game.State.PLAYING
	drops.clear()
	toasts.clear()
	var tries := 0
	while e.alive() and tries < 100:
		mm.hit(e, 6.0, player.position, false)
		tries += 1
	if e.alive(): return "it can't be beaten"
	if EchoManager.has_echo(): return "the record wasn't cleared"
	var ids := drops.map(func(d): return int(d.id))
	for want in [SWORD, DIRT, BOW, IRON_CHEST, int(Data.item_ids.LOST_BREATH)]:
		if not ids.has(want): return "missing %d in %s" % [want, ids]
	var dirt: Array = drops.filter(func(d): return int(d.id) == DIRT)
	if int(dirt[0].count) != 40: return "the dirt came back as %d" % int(dirt[0].count)
	var sword: Array = drops.filter(func(d): return int(d.id) == SWORD)
	if int(sword[0].get("dur", 0)) != 200: return "the sword lost its wear"
	if not toasts.any(func(t): return t.contains("Lost Breath")): return "no toast"
	# and a new echo can rise after
	sv.health = 20.0
	inv.slots[0] = Items.mk_stack(DIRT, 2)
	_killed_by_zombie()
	if not EchoManager.has_echo(): return "no new echo after the first was beaten"
	return ""

## beaten beside lava, everything it threw that way burnt (seen in the Emberdeep: the leggings and the gold)
func test_beaten_beside_lava_nothing_burns() -> String:
	_reset()
	_gear()
	_killed_by_zombie()
	var e := _echo()
	sv.dead = false
	Game.state = Game.State.PLAYING
	drops.clear()
	if not EchoManager.firm(world, _at(0, 0)): return "the bare platform counts as unsafe"
	world.set_block(c.x + 2, c.y, c.z, Blocks.LAVA)
	if EchoManager.firm(world, _at(0, 0)): return "lava two blocks off counts as safe"
	e.body.pos = _at(0, 0)
	player.position = _at(-6, 0)
	for i in 100:
		if not e.alive(): break
		mm.hit(e, 6.0, player.position, false)
		e.body.pos = _at(0, 0)
	world.set_block(c.x + 2, c.y, c.z, Blocks.STONE)
	if drops.size() < 5: return "only %d things came back" % drops.size()
	for d in drops:
		if (d.pos as Vector3).distance_to(player.position) > 1.0 or d.vel != Vector3.ZERO: return "thrown at %s, going %s" % [d.pos, d.vel]
	return ""

func test_second_wind() -> String:
	_reset()
	inv.slots[4] = Items.mk_stack(int(Data.item_ids.SECOND_WIND), 1)
	_killed_by_zombie()
	if sv.dead or sv.health != 2.0: return "the charm didn't hold (dead %s, health %.1f)" % [sv.dead, sv.health]
	_killed_by_zombie()
	if not sv.dead: return "it held twice in one day"
	_reset()
	inv.slots[4] = Items.mk_stack(int(Data.item_ids.SECOND_WIND), 1)
	sv.damage(1000.0, "You fell, and there was no ground.", {"raw": true})
	if not sv.dead: return "it held against the void"
	_reset()
	inv.slots[4] = Items.mk_stack(int(Data.item_ids.SECOND_WIND), 1)
	Game.world_info["second_wind_day"] = 1
	fake.day = 2
	_killed_by_zombie()
	if sv.dead: return "it didn't come back the next day"
	return ""

func test_items_and_recipe() -> String:
	var breath := int(Data.item_ids.get("LOST_BREATH", -1))
	var charm := int(Data.item_ids.get("SECOND_WIND", -1))
	if Items.info(breath).get("name") != "Lost Breath" or Items.info(charm).get("name") != "Second Wind": return "item names"
	# worlds save an item by its number: these two were renamed in 1.1.0 and must stay what they were in older saves
	if breath != 202 or Items.info(170).get("name") != "Storm Plume": return "a renamed item lost its number"
	if Data.icon_tile(breath) != 245 or Data.icon_tile(charm) != 246: return "icon tiles"
	var found := false
	for r in Data.recipes:
		if int(r.out[0]) == charm and int(r.key.E) == breath:
			found = true
	if not found: return "no Second Wind recipe"
	if EchoManager.bonus(0).back()[0] != breath or EchoManager.bonus(4).size() < 3: return "bonus"
	var conv: Dictionary = EchoManager.ints({"a": 3.0, "b": [1.0, 2.5]})
	if not (conv.a is int) or not (conv.b[1] is float): return "ints() didn't convert right"
	return ""

func test_zz_cleanup() -> String:
	mm.clear()
	mm.queue_free()
	world.shutdown()
	world.queue_free()
	em.free()
	fake.free()
	sv.free()
	player.free()
	Events.off("spawn_drop", _on_drop)
	Events.off("player_damage", _on_damage)
	Events.off("toast", _on_toast)
	Game.world_info = _saved_info
	Game.state = _saved_state
	Game.daylight = 1.0
	return ""
