extends "res://tests/beast_ground.gd"
## Named beasts in the flesh (entities/beast.gd, world/beasts.gd): it wears its name and scar, is there when you come near its
## home and gone when you've left, keeps to it, hides from the sun, each trait does what it says, and a beaten one stays beaten.

var killed: Array = []

func _out(type: String, traits := [], strength := 1, dx := 0.0, dz := 0.0) -> Beast:
	_reset()
	return rm.bring(_rec(type, traits, strength), _at(dx, dz))

func _run(secs: float) -> void:
	for i in int(secs * 60.0):
		mm.tick(1.0 / 60.0)
		rm._physics_process(1.0 / 60.0)

func test_how_it_looks() -> String:
	for type in BeastManager.KINDS:
		for strength in [1, 3]:
			var m := _out(type, [], strength)
			if m.beast_id != "%d,%d" % [sq.x, sq.y] or m.type != type: return "%s: %s" % [type, m.beast_id]
			if m._tag.text != "Grim Rattle, the One-Eyed": return "its tag: %s" % m._tag.text
			if m.save() != {}: return "it saves itself: %s" % m.save()
			if float(m.model.mat.get_shader_parameter("scar")) != float(strength): return "%s has no scar" % type
			var face: Rect2 = Beast.face_of(type)
			if face.size.x < 8 or face.size.y < 5: return "%s's face is %s" % [type, face]
	return ""

func test_comes_and_goes() -> String:
	_reset()
	var r := _rec("spider", [], 1, 5)
	player.position = _at(5 + BeastManager.COMES + 4, 0)
	rm._look()
	if not rm.out.is_empty(): return "it came from too far"
	player.position = _at(-4, 0)
	rm._look()
	rm._look()
	if rm.out.size() != 1 or mm.mobs.size() != 1: return "%d came" % mm.mobs.size()
	var m: Beast = rm.out[r.id]
	if m.body.pos.distance_to(_at(5, 0)) > 1.0: return "it came at %s" % m.body.pos
	mm.spawner.despawn(mm)
	if not m in mm.mobs: return "it despawned"
	player.position = _at(5 + BeastManager.GOES + 4, 0)
	rm._look()
	if not mm.mobs.is_empty(): return "it stayed"
	Game.world_info.rules.difficulty = "peaceful"
	player.position = _at(0, 0)
	rm._look()
	if not mm.mobs.is_empty(): return "on peaceful"
	return ""

## a home in a wood: it stands on the ground beside the tree, not in the top; and its spider doesn't climb trees, though it does walls
func test_not_up_a_tree() -> String:
	_reset()
	for y in 5:
		for d in 25: world.set_block(c.x - 2 + d % 5, c.y + 1 + y, c.z - 2 + d / 5, Blocks.LOG if d == 12 else Blocks.LEAVES if y > 1 else Blocks.AIR)
	var at := BeastManager.spot(world, c.x, c.z)
	var under := at.y == c.y + 1.0 and at.distance_to(Vector3(c.x + 0.5, c.y + 1, c.z + 0.5)) < 3.0
	# leaves down to the ground: beside them
	for d in 25:
		for y in 2: if d != 12: world.set_block(c.x - 2 + d % 5, c.y + 1 + y, c.z - 2 + d / 5, Blocks.LEAVES)
	var beside := BeastManager.spot(world, c.x, c.z)
	var bad := ""
	if not under: bad = "under the tree: %s, c %s" % [at, c]
	elif beside.y != c.y + 1.0 or maxf(absf(beside.x - c.x - 0.5), absf(beside.z - c.z - 0.5)) != 4.0: bad = "beside the tree: %s, c %s" % [beside, c]
	# a gap one block wide in the leaves is too narrow for a spider: it would be pushed up to the top
	for y in 5:
		for d in 25: world.set_block(c.x - 2 + d % 5, c.y + 1 + y, c.z - 2 + d / 5, Blocks.AIR if d == 12 else Blocks.LEAVES)
	rm._put_away(_rec("spider").id)
	rm._look()
	player.creative = true
	_run(2.0)
	if bad == "" and (rm.out.size() != 1 or rm.out.values()[0].body.pos.y > c.y + 1.5): bad = "put in a narrow gap: %s" % [rm.out.values().map(func(m) -> Vector3: return m.body.pos)]
	player.creative = false
	mm.clear()
	rm.out.clear()
	for what in [Blocks.LEAVES, Blocks.LOG, Blocks.STONE]:
		for d in 25:
			for y in 5: world.set_block(c.x - 2 + d % 5, c.y + 1 + y, c.z - 2 + d / 5, what if d / 5 == 2 else Blocks.AIR)
		var m := rm.bring(_rec("spider", [], 1), _at(0, -2))
		player.position = _at(0, 5)
		var top := 0.0
		for i in 90:
			m.angry = 5.0
			_run(1.0 / 30.0)
			top = maxf(top, m.body.pos.y - c.y - 1.0)
		if bad == "" and (top > 2.5) != (what == Blocks.STONE): bad = "%.1f up %s" % [top, Data.name_of(what)]
		mm.clear()
		rm.out.clear()
	# a pine's branches are stairs: neither of them hops up while you stand at its foot, and one that's up there comes down
	for d in 25:
		for y in 5: world.set_block(c.x - 2 + d % 5, c.y + 1 + y, c.z - 2 + d / 5, Blocks.LEAVES if y <= d % 5 else Blocks.AIR)
	for type in ["zombie", "spider"]:
		for high in [0, 5]:
			var m := rm.bring(_rec(type, [], 1), _at(-4 if high == 0 else 2, 0) + Vector3(0, high, 0))
			player.position = _at(4, 0)
			var top := 0.0
			for i in 240:
				m.angry = 5.0
				sv.health = 20.0
				_run(1.0 / 30.0)
				top = maxf(top, m.body.pos.y - c.y - 1.0)
			if bad == "" and high == 0 and top > 1.6: bad = "a %s went %.1f up the branches" % [type, top]
			if bad == "" and high > 0 and m.body.pos.y > c.y + 1.5: bad = "a %s stays up there" % type
			mm.clear()
			rm.out.clear()
	# with its middle past the edge of a branch and only a rim on it, it is still up there, and comes down
	var edge := rm.bring(_rec("spider", [], 1), _at(2, 0) + Vector3(0.75, 5, 0))
	player.position = _at(4, 0)
	for i in 120:
		edge.angry = 5.0
		sv.health = 20.0
		_run(1.0 / 30.0)
	if bad == "" and edge.body.pos.y > c.y + 1.5: bad = "a spider stays on the edge of a branch"
	mm.clear()
	rm.out.clear()
	# in a hollow of the treetops there's no way down: the branches give way under it, but leaves somebody put there hold
	for planted in [true, false]:
		for d in 25:
			for y in 5: world.set_block(c.x - 2 + d % 5, c.y + 1 + y, c.z - 2 + d / 5, Blocks.AIR if y < 2 or (y > 2 and maxi(absi(d % 5 - 2), absi(d / 5 - 2)) < 2) else Blocks.LEAVES, Blocks.LEAF_PLAYER if planted else 0)
		var m := rm.bring(_rec("spider", [], 1), _at(0, 0) + Vector3(0, 3, 0))
		player.position = _at(6, 0)
		var held := 0
		for i in 270:
			m.angry = 5.0
			sv.health = 20.0
			_run(1.0 / 30.0)
		for d in 25: held += int(world.get_block(c.x - 2 + d % 5, c.y + 3, c.z - 2 + d / 5) == Blocks.LEAVES)
		if bad == "" and planted and held < 25: bad = "it broke %d planted leaves" % (25 - held)
		if bad == "" and not planted and m.body.pos.y > c.y + 1.5: bad = "a spider stays in the treetops, at %s" % (m.body.pos - Vector3(c))
		mm.clear()
		rm.out.clear()
	for d in 25:
		for y in 5: world.set_block(c.x - 2 + d % 5, c.y + 1 + y, c.z - 2 + d / 5, Blocks.AIR)
	return bad

## you hear of it once, when you see it, and it's in the world's save from then on
func test_found_on_sight() -> String:
	_reset()
	var r := _rec("spider", [], 1, 0, -6)
	rm._look()
	if not toasts.is_empty() or Game.world_info.has("beasts"): return "known before it was seen: %s" % [toasts]
	rm.out[r.id].seen_now = true
	rm._look()
	rm._look()
	if toasts != ["You have found Grim Rattle, the One-Eyed · noted in your Journal"]: return "told: %s" % [toasts]
	return "" if BeastManager.note_of(r.id) == {"found": 4} else "noted: %s" % Game.world_info.beasts

func test_the_sun() -> String:
	_reset()
	Game.daylight = 1.0
	_rec("zombie")
	rm._look()
	if not rm.out.is_empty(): return "it came out by day"
	var r := _rec("zombie", ["sunproof"])
	rm._look()
	if rm.out.size() != 1: return "the helmed one didn't"
	var m: Beast = rm.out[r.id]
	if m._helmet == null or m._helmet.mesh == null: return "no helmet"
	player.creative = true
	_run(4.0)
	if m.hp != m.max_hp or m.leaving: return "the helmed one burns"
	m = _out("skeleton")
	player.creative = true
	player.position = _at(0, 12)
	Game.daylight = 1.0
	_run(0.5)
	if not m.leaving or m.hp != m.max_hp: return "day broke and it stands there"
	_run(3.0)
	if not mm.mobs.is_empty() or not rm.out.is_empty(): return "it's still out"
	return ""

func test_leash_and_healing() -> String:
	var m := _out("zombie")
	player.position = _at(8, 0)
	_run(1.0)
	if not m.chasing: return "it doesn't come for you"
	m.hp = 5.0
	m.place(_at(11, 0))
	player.position = _at(Beast.LEASH + 3.0, 0)
	_run(1.0)
	if m.chasing or not m.going_home: return "it followed you off"
	_run(6.0)
	if m._off(m.body.pos) > Beast.WANDER: return "it's %.0f from home" % m._off(m.body.pos)
	_run(12.0)
	if m.hp != m.max_hp: return "healed to %.0f of %.0f" % [m.hp, m.max_hp]
	if m._off(m.body.pos) > Beast.WANDER + 3.0: return "it strayed %.0f" % m._off(m.body.pos)
	return ""

## it won't come after you out there, so it can't be shot down from out there either; and it says so, once
func test_not_shot_from_afar() -> String:
	for keen in [false, true]:
		var far := Beast.KEEN_LEASH if keen else Beast.LEASH
		var m := _out("zombie", ["keen"] if keen else [], 3)
		for at in [[far + 1.0, 6.0 * Beast.SHRUG], [far - 1.0, 6.0]]:
			player.position = _at(at[0], 0)
			for i in 2:
				var was := m.hp
				mm.hit(m, 6.0, player.position, false)
				if absf(was - m.hp - at[1]) > 0.01: return "keen %s: a blow from %.0f off took %.1f" % [keen, at[0], was - m.hp]
		if toasts.size() != 1 or not toasts[0].begins_with("Grim Rattle shrugs"): return "told: %s" % [toasts]
	return ""

## a slime that leaps into a lake comes down on no ground: its leap is over all the same, and it goes home
func test_leap_into_water() -> String:
	_reset()
	for z in range(-R, R + 1):
		for x in range(-R, R + 1):
			for y in range(1, 5): world.set_block(c.x + x, c.y + y, c.z + z, Blocks.STONE if maxi(absi(x), absi(z)) == R or x < -5 else Blocks.WATER)
	var m := rm.bring(_rec("slime", [], 3, -9), _at(-9, 0) + Vector3(0, 4, 0))
	player.position = _at(0, 0) + Vector3(0, 3.6, 0)
	_run(0.5)
	m._begin("tell")
	var leapt := false
	var wet := 0              # ticks it went on leaping in the water
	var bad := ""
	for i in 240:
		_run(1.0 / 60.0)
		leapt = leapt or m.move == "leap"
		if leapt and m.body.in_liquid: wet += 1
		if leapt and m.move == "": break
	if not leapt or wet == 0: bad = "it didn't leap into the water (%s, %d)" % [leapt, wet]
	elif m.move != "" or wet > 3: bad = "it went on leaping in the water for %d ticks" % wet
	for z in range(-R, R + 1):
		for x in range(-R, R + 1):
			for y in range(1, 5): world.set_block(c.x + x, c.y + y, c.z + z, Blocks.AIR)
	return bad

## between you and it stands a wall with arms, like the trunks in a wood: it comes round, whatever it is; and a search is quick
func test_ways_round() -> String:
	var bad := ""
	var worst := 0
	for type: String in BeastManager.KINDS:
		_reset()
		for d in range(-3, 4):
			for y in 3:
				world.set_block(c.x, c.y + 1 + y, c.z + d, Blocks.LOG)
				if absi(d) == 3: for k in [1, 2]: world.set_block(c.x + k, c.y + 1 + y, c.z + d, Blocks.LOG)
		var m := rm.bring(_rec(type, [], 1), _at(1.0 if type != "spider" else 1.5, 0))
		player.position = _at(-6, 0)
		var round_it := false
		for i in 60 * 14:
			sv.health = 20.0
			m.angry = 5.0
			m.memory = 5.0
			mm.tick(1.0 / 60.0)
			round_it = m.body.pos.x < c.x or absf(m.body.pos.z - c.z - 0.5) > 3.5       # (past the arms, or before the wall)
			if round_it: break
		if bad == "" and not round_it: bad = "a %s stays behind the wall, at %s" % [type, m.body.pos - Vector3(c)]
		# too far for one search: it ends, and no part of it is long
		m.body.pos = _at(5, 0)
		var far := WayRound.new(m.body, _at(-200, 0))
		for i in 60:
			var t0 := Time.get_ticks_usec()
			var done := far.go_on(12)
			worst = maxi(worst, Time.get_ticks_usec() - t0)
			if done: break
			if i == 59 and bad == "": bad = "a search without an end"
		for d in range(-3, 4):
			for y in 3:
				for k in 3: world.set_block(c.x + k, c.y + 1 + y, c.z + d, Blocks.AIR)
	print("  the longest part of a search: %.1f ms" % (worst / 1000.0))
	return bad

func test_numbers() -> String:
	var plain: Dictionary = MobManager.defs()["zombie"]
	var m := _out("zombie", ["quick"])
	if m.max_hp != plain.hp * 1.75 or not is_equal_approx(m.speed, plain.speed * 1.3) or m.sight != Mob.SENSE_RANGE: return "quick"
	m = _out("zombie", ["tough"])
	if m.max_hp != roundf(plain.hp * 2.5) or m.speed != plain.speed: return "tough: %s" % m.max_hp
	m = _out("zombie", ["tough", "sunproof"], 3)
	if m.max_hp != roundf(Beast.hp_times(3, true) * plain.hp): return "strength 3: %s" % m.max_hp
	if m.body.height > 1.96 or m.hit_boxes()[0].size.y < 2.2: return "%s tall, a target of %s" % [m.body.height, m.hit_boxes()[0].size.y]
	m = _out("slime")
	if m.max_hp != roundf(14.0 * 1.75) or m.size != 2 or m.body.half_w < 0.5: return "slime: %s hp, size %s" % [m.max_hp, m.size]
	return ""

## a keen one makes for you from 13 blocks and more past what the others can see
func test_keen() -> String:
	for keen in [false, true]:
		var m := _out("zombie", ["keen"] if keen else [], 1, -R + 1.0)
		m.home = m.body.pos
		player.position = _at(R - 1.0, 0)
		_run(0.6)
		if m.chasing != keen: return "keen %s, chasing %s" % [keen, m.chasing]
	return ""

func test_sharpshooter() -> String:
	var took := []
	for trait_ in [[], ["sharpshooter"]]:
		var m := _out("skeleton", trait_)
		player.position = _at(8, 0)
		player.creative = false
		var t := 0
		while m.draw_t < 0.0 and t < 600:
			mm.tick(1.0 / 60.0)
			t += 1
		var n := 0
		while m.draw_t >= 0.0 and n < 120:
			mm.tick(1.0 / 60.0)
			n += 1
		took.append(n)
		if trait_.is_empty(): continue
		mm.arrows.clear()
		m._again = 0.1
		m.sees = true
		m._second_arrow(0.2)
		if mm.arrows.size() != 1 or m._again >= 0.0: return "no second arrow"
		m._second_arrow(0.2)
		if mm.arrows.size() != 1: return "a third"
	if took[1] > took[0] * 0.7: return "%d against %d ticks to draw" % [took[1], took[0]]
	return ""

func test_venom() -> String:
	for how in ["venomous", ""]:
		var m := _out("spider", [how])
		mm._fill_ctx()
		mm.melee(m)
		mm.clear()
		rm.out.clear()
		rm._known.clear()
		var after := sv.health
		_run(BeastManager.VENOM_EVERY * (Beast.VENOM_BITES + 2))
		if sv.health != after - (Beast.VENOM_BITES if how != "" else 0): return "%s: %s from %s" % [how, sv.health, after]
	sv.health = 2.5
	rm._bitten()
	_run(BeastManager.VENOM_EVERY * (Beast.VENOM_BITES + 1))
	if sv.health != 1.5 or sv.dead: return "venom leaves you %s" % sv.health
	return ""

func test_beating_it() -> String:
	var m := _out("skeleton")
	var id := m.beast_id
	Events.on("beast_beaten", _on_beaten)
	killed.clear()
	mm.hit(m, 999.0, player.position, false)
	if killed != [id] or BeastManager.note_of(id) != {"found": 4, "beaten": 4} or not "You beat Grim Rattle, the One-Eyed" in toasts: return "%s %s" % [killed, toasts]
	_run(8.0)
	if not mm.mobs.is_empty(): return "it came back"
	# into the lava by itself: it's back another time. With you after it: that's a win
	for angry in [0.0, 5.0]:
		m = _out("zombie")
		m.angry = angry
		killed.clear()
		mm.kill(m, false)
		if killed.size() != (1 if angry > 0.0 else 0) or BeastManager.is_beaten(id) != (angry > 0.0): return "angry %s: %s" % [angry, killed]
	Events.off("beast_beaten", _on_beaten)
	return ""

func _on_beaten(d: Dictionary) -> void: killed.append(d.id)

func test_splitter() -> String:
	for how in ["splitter", "tough"]:
		var m := _out("slime", [how])
		mm.hit(m, 999.0, player.position, false)
		var small := mm.mobs.filter(func(s) -> bool: return s != m)
		if small.size() < 2: return "%s: split into %d" % [how, small.size()]
		for s in small:
			if s.size != 1 or s.damage_amount() != (2.0 if how == "splitter" else 1.0): return "%s: a small one hits for %s" % [how, s.damage_amount()]
			if s.save().get("type") != "slime" or s.has_method("persistent") and s.persistent(): return "%s: a small one stays for good" % how
	return ""

## from strength 2: the move is always shown first (it stands still, a light grows in it, and it can't hurt you), then it comes.
## Stand there and it gets you; step aside in good time and it doesn't
func test_moves() -> String:
	var at := {"skeleton": 9.0, "zombie": 7.0, "spider": 7.0, "slime": 5.0}
	for type in at:
		for aside in [false, true]:
			var m := _out(type, [], 2, 0.0, -6.0)
			m.home = m.body.pos
			player.position = _at(0, -6.0 + at[type])
			m.yaw = 0.0
			m.sees = true
			m.on_ground = true
			m.angry = 5.0
			m._move_cd = 0.0
			mm._fill_ctx()
			m.chasing = true
			m._begin("tell")
			var told := 0.0
			var from := m.body.pos
			while m.move == "tell" and told < 3.0:
				mm.tick(1.0 / 60.0)
				told += 1.0 / 60.0
			if told < 0.75: return "%s tells for %.2f s" % [type, told]
			if not hurts.is_empty(): return "%s hurts you while it tells" % type
			if Vector2(m.body.pos.x - from.x, m.body.pos.z - from.z).length() > 0.3: return "%s walks while it tells" % type
			if m._light == null or m._light.light_energy < (0.0 if type == "spider" else 1.3): return "%s: no light" % type
			for i in 75:
				if aside and i > 8: player.position.x = minf(player.position.x + 4.3 / 60.0, c.x + 0.5 + 4.0)      # (after a moment, at a walk)
				mm.tick(1.0 / 60.0)
			var got := hurts.size() > 0 or player.snared > 0.0
			player.snared = 0.0
			if got == aside: return "%s, %s: %s" % [type, "stepping aside" if aside else "standing there", hurts]
			if m.move not in ["", "winded"]: return "%s is still at it: %s" % [type, m.move]
	return ""

## all that comes after one warning, on hard and with no armour, hurts a lot and never kills from full health
func test_one_warning_never_kills() -> String:
	for type in ["zombie", "skeleton", "spider", "slime"]:
		var m := _out(type, [], 3, 0.0, -6.0)
		Game.world_info.rules.difficulty = "hard"
		m.home = m.body.pos
		player.position = _at(0, -6.0 + (9.0 if type == "skeleton" else 5.0))
		m.sees = true
		m.on_ground = true
		m.angry = 5.0
		m._move_cd = 0.0
		mm._fill_ctx()
		m.chasing = true
		m._begin("tell")
		for i in 60 * 5:
			mm.tick(1.0 / 60.0)
			if m.move in ["", "winded"] and mm.arrows.is_empty(): break
		var all: float = hurts.reduce(func(s, d): return s + float(d.amount), 0.0)
		if all <= 0.0: return "%s: it never hit" % type
		if all > 16.5: return "%s: %.1f of 20 (%d hits)" % [type, all, hurts.size()]
	return ""

func test_names_go_with_the_interface() -> String:
	var m := _out("zombie", [], 1, 0.0, -5.0)
	player.position = _at(0, 0)
	for hidden in [false, true, false]:
		Events.emit_event("hud_hidden", {"hidden": hidden})
		m._name_tag(0.0)
		if not m.seen_now: return "it isn't in sight"
		if m._tag.visible == hidden: return "hidden %s, its name shows: %s" % [hidden, m._tag.visible]
	return ""

func test_moves_by_strength() -> String:
	for strength in [1, 2, 3]:
		var m := _out("skeleton", [], strength, 0.0, -6.0)
		m.home = m.body.pos
		player.position = _at(0, 3)
		var arrows := 0
		for i in 60 * 14:
			sv.health = 20.0
			mm.tick(1.0 / 60.0)
			if m.move == "volley" and m._shots > arrows: arrows = m._shots
		if arrows != [0, 3, 5][strength - 1]: return "strength %d: a volley of %d" % [strength, arrows]
	return ""

func test_web_and_charge() -> String:
	var m := _out("zombie", [], 2)
	m._let_go(mm.ctx, Vector3(0, 0, 5), 5.0)
	if not is_equal_approx(m.damage_amount(), 3.0 * Beast.HITS[1] * Beast.CHARGE_HARD): return "a charge hits for %s" % m.damage_amount()
	m._end()
	if m.damage_amount() != 3.0 * Beast.HITS[1] or m._speed() > m.speed: return "it stays that strong"
	player.snared = 1.0
	sv.dead = true
	rm._on_got_up({})
	if player.snared != 0.0: return "you get up in the web"
	return ""

func test_helmet_fits() -> String:
	for type in ["zombie", "skeleton"]:
		var m := _out(type, ["sunproof"])
		var arr: Array = m._helmet.mesh.surface_get_arrays(0)
		if arr[Mesh.ARRAY_INDEX].size() < 36: return "%s: nothing on its head" % type
		var h := AABB(arr[Mesh.ARRAY_VERTEX][arr[Mesh.ARRAY_INDEX][0]], Vector3.ZERO)
		for k in arr[Mesh.ARRAY_INDEX]: h = h.expand(arr[Mesh.ARRAY_VERTEX][k])
		var i := m.model.part_index("head")
		var b: AABB = m.model.parts[i].box
		b.position += m.model.parts[i].pivot
		if h.size.y > 0.8 or h.end.z < b.end.z or h.end.y < b.end.y or h.position.z > b.position.z or h.end.x < b.end.x: return "%s: helmet %s, head %s" % [type, h, b]
	return ""

const JournalScreen := preload("res://ui/journal_screen.gd")
const JournalScript := preload("res://world/journal.gd")
const UITheme := preload("res://ui/theme.gd")

func test_journal_page() -> String:
	_reset()
	var chapters := JournalScript.chapters().size()
	if JournalScreen.pages().size() != chapters: return "a page before there's anyone to put on it"
	if Game.world_info.has("beasts"): return "looking wrote in the world's save"
	var a := _rec("skeleton", ["sharpshooter", "keen"], 2, 100, -100)
	var b := _rec("zombie", ["quick"], 1, 0, 0, "Old Marrow", 1)
	var c_ := _rec("slime", ["quick"], 1, 0, 0, "Mossgut", 2)
	Game.world_info["beasts"] = {b.id: {"found": 5, "beaten": 9}, a.id: {"found": 3}, c_.id: {"told": 2}}
	var j := JournalScript.new()
	j.player = player
	j.inv = Inventory.new()
	j.beasts = rm
	var s: Control = JournalScreen.new()
	s.theme = UITheme.build()
	tree.root.add_child(s)
	s.open(j)
	s.select_chapter(chapters)
	await tree.process_frame
	var bad := ""
	var cards := []
	for r in [a, c_, b]: cards.append(s.quest_list.get_node_or_null("Beast_" + r.id.replace(",", "_")))
	if s.heading.text != "Named Beasts" or null in cards: bad = "the page: %s, %s" % [s.heading.text, cards]
	elif cards[0].get_index() > cards[2].get_index() or cards[1].get_index() > cards[2].get_index(): bad = "the beaten one comes first"
	elif cards[0].find_child("Through", true, false) != null or cards[2].find_child("Through", true, false) == null: bad = "a line through the wrong one"
	elif (s.chapter_buttons[-1].find_child("Count", true, false) as Label).text != "1/3": bad = "it counts %s" % (s.chapter_buttons[-1].find_child("Count", true, false) as Label).text
	elif s.summary.text.contains("of 0") : bad = s.summary.text
	s.cycle_chapter(1)
	if bad == "" and s.chapter != 0: bad = "after it comes page %d" % s.chapter
	s.close()
	s.free()
	j.free()
	return bad

## from close by it springs back first: a web from arm's length couldn't be dodged
func test_spider_springs_back() -> String:
	var m := _out("spider", [], 2, 0.0, -2.0)
	m.home = m.body.pos
	player.position = _at(0, 0.0)
	m.yaw = 0.0
	m.sees = true
	m.on_ground = true
	m.angry = 5.0
	m._move_cd = 0.0
	mm._fill_ctx()
	m.chasing = true
	var told := false
	for i in 200:
		mm.tick(1.0 / 60.0)
		told = told or m.move == "tell"
		if told and m.move == "":
			var far := Vector2(m.body.pos.x - player.position.x, m.body.pos.z - player.position.z).length()
			return "" if far > 4.5 else "it spits from %.1f blocks" % far
	return "it never spat"

func test_told() -> String:
	_reset()
	var r := _rec("skeleton", ["sharpshooter", "keen"], 2)
	Game.world_info["beasts"] = {r.id: {"told": 2}}
	var says := " ".join(BeastManager.told(r, Vector2(c.x, c.z + 140)))
	if not says.contains("only heard of it") or not says.contains("to the north, some 140 blocks") or says.contains("skeleton") or says.contains("arrows"): return "hearsay: %s" % says
	# hearsay goes by the circle on the map, never by the home itself
	var aside := r.duplicate()
	aside["off"] = Vector2(0, -40)
	says = " ".join(BeastManager.told(aside, Vector2(c.x, c.z + 140)))
	if not says.contains("some 180 blocks") or BeastManager.about(aside) != BeastManager.home_of(r) + Vector2(0, -40): return "the journal gives the home away: %s" % says
	Game.world_info.beasts[r.id]["found"] = 3
	if BeastManager.about(aside) != BeastManager.home_of(r) or not " ".join(BeastManager.told(aside, Vector2(c.x, c.z + 140))).contains("some 140 blocks"): return "found, and still told as hearsay"
	says = " ".join(BeastManager.told(r, Vector2(c.x, c.z + 140)))
	for part in ["A skeleton, and a strong one. You found it on day 3.", "to the north, some 140 blocks", "only comes out after dark", "two arrows", "blue light"]:
		if not says.contains(part): return "no \"%s\": %s" % [part, says]
	r = _rec("skeleton", ["sunproof"], 1)
	says = " ".join(BeastManager.told(r, Vector2(c.x, c.z)))
	if says.contains("after dark") or says.contains("blue light") or not says.contains("right about here"): return says
	Game.world_info.beasts[r.id]["beaten"] = 6
	says = " ".join(BeastManager.told(r, Vector2.ZERO))
	if says != "A skeleton. You beat it on day 6.": return says
	for type in BeastManager.TRAITS:
		if not BeastManager.MOVES.has(type): return "nothing on how a %s fights" % type
		for t in BeastManager.TRAITS[type]:
			if not BeastManager.WAYS.has(t): return "nothing on %s" % t
	return ""

## past the polar circle "after dark" says too little: the sun doesn't set there in summer, and doesn't rise in winter
func test_told_far_north() -> String:
	_reset()
	var w := VoxelWorld.new(1, 4)
	var was := Seasons.current
	var s := Seasons.new(w)
	s.today = 1.0
	var said := {}
	for place: Array in [["home", 0], ["pole", -4500], ["south pole", 12500]]:
		for day: int in [15, 45]:
			s.from = day
			var r := _rec("zombie", [], 1).duplicate(true)
			r.z = place[1]
			Game.world_info["beasts"] = {r.id: {"found": 1}}
			said["%s %d" % [place[0], day]] = " ".join(BeastManager.told(r, Vector2(r.x, r.z)))
			r.traits = ["sunproof"]
			if " ".join(BeastManager.told(r, Vector2(r.x, r.z))).contains("sun doesn't"): said["helmet"] = "one with a helmet waits for the sun"
	var dimmest := smoothstep(-0.08, 0.25, Seasons.on_sky(Seasons.SUN_LIMIT, PI, Seasons.TILT).y)      # (as main.gd has the daylight)
	s.stop()
	Seasons.current = was
	Game.world_info.erase("beasts")
	if said.has("helmet"): return said.helmet
	for k: String in said:
		var want := "only comes out after dark"
		if k in ["pole 15", "south pole 45"]: want = "around midnight"
		elif k in ["pole 45", "south pole 15"]: want = "at any hour"
		if not said[k].contains(want): return "%s, no \"%s\": %s" % [k, want, said[k]]
	return "" if dimmest <= BeastManager.NEW_DAWN else "it says midnight, and at midnight it isn't out: light %.2f" % dimmest

func test_the_worst_drops_a_breath() -> String:
	for strength in [2, 3]:
		var m := _out("spider", [], strength)
		var got := []
		var on := func(d: Dictionary) -> void: got.append(int(d.id))
		Events.on("spawn_drop", on)
		mm.hit(m, 999.0, player.position, false)
		Events.off("spawn_drop", on)
		if (int(Data.item_ids.LOST_BREATH) in got) != (strength == 3): return "strength %d drops %s" % [strength, got]
	return ""

func test_zz_cleanup() -> String:
	await _put_back()
	return ""
