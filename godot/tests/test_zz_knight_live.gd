extends RefCounted
## The Barrow Knight in the real game (main.tscn, a survival world, seed 4242's Barrow near spawn): stepping into the
## arena wakes it and seals the door; its raised blade comes down on you if you stay in front; its shield takes a
## blow from the front while it guards; a charge into a pillar stuns it (and a stunned Knight takes more); at half
## health two archers climb out; leaving resets the fight and opens the door; beating it opens the vault for good.

var tree: SceneTree
var main: Node

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if cond.call():
			return true
		await tree.physics_frame
	return cond.call()

func test_knight_in_play() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Knight test", "4242", "survival", {"difficulty": "normal"})
	Game.play_world(info)
	var r := ""
	if not await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120.0):
		r = "never reached PLAYING"
	else:
		main.mobs.spawning = false
		main.mobs.clear()
		r = await _fight()
	if Game.state != Game.State.MENU:
		Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return r

func _knight() -> Mob:
	for m: Mob in main.mobs.mobs:
		if m.type == "knight" and m.alive():
			return m
	return null

func _gate_is(fl: Dictionary, which: String, id: int) -> bool:
	for q: Vector3i in Barrows.gate(fl, which):
		if main.world.get_block(q.x, q.y, q.z) != id:
			return false
	return true

func _fight() -> String:
	var w: VoxelWorld = main.world
	var b: Dictionary = w.gen.structures.barrows.barrow_at(floori(-95 / 160.0), floori(66 / 160.0))
	if b.is_empty(): return "seed 4242's Barrow near spawn is gone"
	var fl: Dictionary = b.floors[2]
	var ar: Dictionary = fl.rooms[fl.arena]
	var dir: Vector2i = fl.dir
	var c := Vector3(ar.cx + 0.5, fl.y, ar.cz + 0.5)
	var p: Player = main.player
	var sv = main.survival
	var key := BarrowManager.barrow_key(b)
	p.flying = false
	# 1. step in: the Knight wakes, the door seals
	p.spawn_at(c + Vector3(dir.x, 0, dir.y) * 5.0)
	if not await _until(func() -> bool: return main.barrows.room_loaded(ar), 60.0): return "the arena never loaded"
	if not await _until(func() -> bool: return _knight() != null, 10.0): return "no Knight woke in the arena"
	if not _gate_is(fl, "door", Blocks.BARROW_SEAL): return "the arena door didn't seal"
	var k = _knight()
	# 2. the cleave: stand right in front of it
	k.place(c)
	k.yaw = atan2(float(dir.x), float(dir.y))
	k.rush_cd = 99.0
	sv.health = Survival.MAX_HEALTH
	var cause := [""]
	var cb := func(d: Dictionary) -> void: cause[0] = String(d.get("cause", ""))
	Events.on("player_damage", cb)
	p.spawn_at(c + Vector3(dir.x, 0, dir.y) * 2.0)
	var hit := await _until(func() -> bool: return sv.health < Survival.MAX_HEALTH, 4.0)
	Events.off("player_damage", cb)
	if not hit: return "the cleave never landed on a player standing in front"
	if cause[0] != "The Barrow Knight cut you down.": return "hurt by \"%s\"" % cause[0]
	# 3. the shield: guarding, it takes a quarter of a blow from the front, all of it from behind
	k._mode("guard")
	var fwd := Vector3(sin(k.yaw), 0, cos(k.yaw))
	if absf(k.damage_taken(k.body.pos + fwd * 3.0) - 0.25) > 0.01: return "the shield didn't take a blow from the front"
	if absf(k.damage_taken(k.body.pos - fwd * 3.0) - 1.0) > 0.01: return "the shield took a blow from behind"
	# 4. the charge (Mike's fun pass). You behind a pillar: no charge, and it walks round the pillar to you
	sv.health = Survival.MAX_HEALTH
	k._mode("walk")
	k.place(Vector3(ar.cx + 5.0, fl.y, ar.cz + 1.5))    # straight behind the (+x, +z) pillar from you: the case that stuck
	k.rush_cd = 0.0
	k.cleave_cd = 99.0
	p.spawn_at(Vector3(ar.cx + 5.0, fl.y, ar.cz + 8.5))
	var charged := [false]
	var got_round := await _until(func() -> bool:
		if k.mode == "guard" or k.mode == "rush": charged[0] = true
		return Vector2(k.body.pos.x - p.position.x, k.body.pos.z - p.position.z).length() < 3.0, 9.0)
	if charged[0]: return "it charged at a player hidden behind a pillar"
	if not got_round: return "it got stuck on the pillar between you (at %s)" % k.body.pos
	sv.health = Survival.MAX_HEALTH
	# a charge into a pillar: it hits stone and reels
	k.place(Vector3(ar.cx + 5.0, fl.y, ar.cz - 1.5))
	k.rush_dir = Vector2(0, 1)
	k.yaw = 0.0
	k._mode("rush")
	p.spawn_at(Vector3(ar.cx - 6.5, fl.y, ar.cz - 6.5))
	if not await _until(func() -> bool: return k.mode != "rush", 3.0) or k.mode != "stunned": return "the charge didn't end in a stun against the pillar (mode %s at %s)" % [k.mode, k.body.pos]
	if absf(k.damage_taken(p.global_position) - 1.6) > 0.01: return "a stunned Knight doesn't take extra damage"
	# a charge at the arena wall: it pulls up short, no stun
	k.place(Vector3(ar.cx + 0.5, fl.y, ar.cz + 2.5))
	k.rush_dir = Vector2(0, 1)
	k._mode("rush")
	var stunned := [false]
	await _until(func() -> bool:
		if k.mode == "stunned": stunned[0] = true
		return k.mode != "rush", 3.0)
	if stunned[0] or k.mode != "walk": return "a charge at the wall should brake, not stun (mode %s)" % k.mode
	# in the open, from 8 blocks with a clear line, it charges
	k.place(c)
	k.rush_cd = 0.0
	p.spawn_at(Vector3(ar.cx + 0.5, fl.y, ar.cz + 8.0))
	if not await _until(func() -> bool: return k.mode == "guard" or k.mode == "rush", 3.0): return "it never charged in the open (mode %s)" % k.mode
	k.rush_cd = 99.0
	k._mode("walk")
	# 5. half health: two archers climb out
	k.rush_cd = 99.0
	k.hp = k.max_hp * 0.45
	await _until(func() -> bool: return k.mode == "walk", 3.0)
	if not await _until(func() -> bool: return main.mobs.count(true) >= 3, 4.0): return "no archers at half health (%d hostile)" % main.mobs.count(true)
	# 6. walk away: the fight resets and the door opens
	p.flying = true
	p.spawn_at(c + Vector3(0, 20, 0))
	if not await _until(func() -> bool: return _knight() == null, 5.0): return "the Knight stayed after the player left"
	if not _gate_is(fl, "door", Blocks.AIR): return "the door stayed shut after the player left"
	# (dead in there: he doesn't wake again and again while you look at the death screen)
	p.flying = false
	p.spawn_at(c + Vector3(dir.x, 0, dir.y) * 5.0)
	if not await _until(func() -> bool: return _knight() != null, 10.0): return "the Knight didn't wake for the one who dies"
	sv.dead = true
	if not await _until(func() -> bool: return _knight() == null, 3.0): return "the Knight stayed with the dead"
	var woke := [0]
	var tb := func(d: Dictionary) -> void: if String(d.get("text", "")).contains("Knight wakes"): woke[0] += 1
	Events.on("toast", tb)
	await _until(func() -> bool: return false, 1.5)
	Events.off("toast", tb)
	if woke[0] > 0: return "the Knight woke %d times for the dead" % woke[0]
	if not _gate_is(fl, "door", Blocks.AIR): return "the door shut on the dead"
	sv.dead = false
	p.flying = true
	p.spawn_at(c + Vector3(0, 20, 0))
	# 7. come back and win: the vault's seal crumbles, and it stays beaten
	p.flying = false
	p.spawn_at(c + Vector3(dir.x, 0, dir.y) * 5.0)
	if not await _until(func() -> bool: return _knight() != null, 10.0): return "the Knight didn't wake again"
	k = _knight()
	if k.hp < k.max_hp: return "the Knight came back hurt (%.0f)" % k.hp
	var reached := [""]
	var rb := func(d: Dictionary) -> void: reached[0] = String(d.get("where", ""))
	Events.on("barrow_reached", rb)
	main.mobs.hit(k, 9999.0, p.global_position, false)
	if not await _until(func() -> bool: return main.barrows.knights_down.has(key), 5.0): return "beating the Knight wasn't recorded"
	if not _gate_is(fl, "seal", Blocks.AIR): return "the vault's seal didn't crumble"
	if not _gate_is(fl, "door", Blocks.AIR): return "the arena door stayed shut after the win"
	if not main.barrows.to_dict().knights.has(key): return "the win isn't saved"
	# 8. into the vault: the Journal hears of it
	var vt: Dictionary = fl.rooms[fl.vault]
	p.spawn_at(Vector3(vt.cx + 0.5 + dir.x, fl.y, vt.cz + 0.5 + dir.y))
	var got := await _until(func() -> bool: return reached[0] == "vault", 3.0)
	Events.off("barrow_reached", rb)
	if not got: return "stepping into the vault wasn't noticed"
	await _until(func() -> bool: return false, 1.0)
	if _knight() != null: return "a beaten Knight woke again"
	return ""
