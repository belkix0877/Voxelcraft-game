extends "res://tests/rival_ground.gd"
## Named rivals in the flesh (entities/rival.gd, world/rivals.gd): it takes the place of what killed you, wears its name and
## scar, is put away and brought back at its lair, keeps to it, hides from the sun, each trait does what it says, and beating
## it closes its record.

var killed: Array = []

func _rec(type: String, traits := [], rank := 1) -> Dictionary:
	var r := {"id": 1, "type": type, "name": "Grim Rattle", "epithet": "the One-Eyed", "traits": traits, "rank": rank, "kills": 1,
		"x": c.x, "z": c.z, "from_x": 0, "from_z": 0, "day": 1, "hp": 1.0, "seen": false}
	RivalManager.book().append(r)
	return r

func _out(type: String, traits := [], rank := 1, dx := 0.0, dz := 0.0) -> Rival:
	_reset()
	rm.out.clear()
	rm._venom = 0
	return rm.bring(_rec(type, traits, rank), _at(dx, dz))

func _run(secs: float) -> void:
	for i in int(secs * 60.0):
		mm.tick(1.0 / 60.0)
		rm._physics_process(1.0 / 60.0)

func test_takes_its_place() -> String:
	for type in ["zombie", "skeleton", "spider", "slime"]:
		_reset()
		rm.out.clear()
		var was := _killed_by(type)
		if mm.mobs.size() != 1 or not mm.mobs[0] is Rival: return "%s: %s" % [type, mm.mobs]
		var m: Rival = mm.mobs[0]
		if m.rival_id != 1 or m.type != type or m.body.pos != was.body.pos or not m.alive(): return "%s: not where it stood" % type
		if m._tag.text != RivalManager.title(RivalManager.find(1)): return "its tag: %s" % m._tag.text
		if m.save() != {}: return "it saves itself: %s" % m.save()
		if float(m.model.mat.get_shader_parameter("scar")) != 1.0: return "%s has no scar" % type
		var face: Rect2 = Rival.face_of(type)
		if face.size.x < 8 or face.size.y < 5: return "%s's face is %s" % [type, face]
		sv.respawn()
		if rm.out.size() != 0 or not mm.mobs.is_empty(): return "it's still there when you get up"
	return ""

func test_comes_and_goes() -> String:
	_reset()
	rm.out.clear()
	var r := _rec("spider")
	r.x = c.x + 5
	player.position = _at(5 + RivalManager.COMES + 4, 0)
	rm._look()
	if not rm.out.is_empty(): return "it came from too far"
	player.position = _at(-4, 0)
	rm._look()
	rm._look()
	if rm.out.size() != 1 or mm.mobs.size() != 1: return "%d came" % mm.mobs.size()
	var m: Rival = rm.out[1]
	if m.body.pos.distance_to(_at(5, 0)) > 1.0: return "it came at %s" % m.body.pos
	mm.spawner.despawn(mm)
	if not m in mm.mobs: return "it despawned"
	m.hp = m.max_hp * 0.5
	rm.note_health()
	if r.hp != 0.5: return "saved as %s" % r.hp
	player.position = _at(5 + RivalManager.GOES + 4, 0)
	rm._look()
	if not mm.mobs.is_empty() or r.hp != 1.0: return "it stayed"
	Game.world_info.rules.difficulty = "peaceful"
	player.position = _at(0, 0)
	rm._look()
	if not mm.mobs.is_empty(): return "on peaceful"
	return ""

func test_never_all_three() -> String:
	_reset()
	rm.out.clear()
	for i in 3:
		var r := _rec("spider")
		r.id = i + 1
		r.x = c.x + i * 4 - 4
	rm._look()
	if rm.out.size() != 2: return "%d at once" % rm.out.size()
	return ""

func test_the_sun() -> String:
	_reset()
	rm.out.clear()
	Game.daylight = 1.0
	var r := _rec("zombie")
	rm._look()
	if not rm.out.is_empty(): return "it came out by day"
	r.traits = ["sunproof"]
	rm._look()
	if rm.out.size() != 1: return "the helmed one didn't"
	var m: Rival = rm.out[1]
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
	player.position = _at(Rival.LEASH + 3.0, 0)
	_run(1.0)
	if m.chasing or not m.going_home: return "it followed you off"
	_run(6.0)
	if m._off(m.body.pos) > Rival.WANDER: return "it's %.0f from home" % m._off(m.body.pos)
	_run(12.0)
	if m.hp != m.max_hp: return "healed to %.0f of %.0f" % [m.hp, m.max_hp]
	if m._off(m.body.pos) > Rival.WANDER + 3.0: return "it strayed %.0f" % m._off(m.body.pos)
	return ""

func test_numbers() -> String:
	var plain: Dictionary = MobManager.defs()["zombie"]
	var m := _out("zombie", ["quick"])
	if m.max_hp != plain.hp * 1.75 or not is_equal_approx(m.speed, plain.speed * 1.3) or m.sight != Mob.SENSE_RANGE: return "quick"
	m = _out("zombie", ["tough"])
	if m.max_hp != roundf(plain.hp * 2.5) or m.speed != plain.speed: return "tough: %s" % m.max_hp
	m = _out("zombie", ["tough", "sunproof"], 3)
	if m.max_hp != roundf(Rival.hp_times(3, true) * plain.hp): return "rank 3: %s" % m.max_hp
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
		RivalManager.records().clear()
		var after := sv.health
		_run(RivalManager.VENOM_EVERY * (Rival.VENOM_BITES + 2))
		if sv.health != after - (Rival.VENOM_BITES if how != "" else 0): return "%s: %s from %s" % [how, sv.health, after]
	sv.health = 2.5
	rm._bitten()
	_run(RivalManager.VENOM_EVERY * (Rival.VENOM_BITES + 1))
	if sv.health != 1.5 or sv.dead: return "venom leaves you %s" % sv.health
	return ""

func test_beating_it() -> String:
	var m := _out("skeleton")
	Events.on("rival_beaten", _on_beaten)
	killed.clear()
	mm.hit(m, 999.0, player.position, false)
	if killed != [1] or RivalManager.find(1).get("beaten") != 4 or not "You beat Grim Rattle, the One-Eyed" in toasts: return "%s %s" % [killed, toasts]
	_run(8.0)
	if not mm.mobs.is_empty(): return "it came back"
	# into the lava by itself: it's back another time. With you after it: that's a win
	for angry in [0.0, 5.0]:
		m = _out("zombie")
		m.angry = angry
		killed.clear()
		mm.kill(m, false)
		if killed.size() != (1 if angry > 0.0 else 0): return "angry %s: %s" % [angry, killed]
	Events.off("rival_beaten", _on_beaten)
	return ""

func _on_beaten(d: Dictionary) -> void: killed.append(int(d.id))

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

## from rank 2: the move is always shown first (it stands still, a light grows in it, and it can't hurt you), then it comes.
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

func test_blows_are_forgotten() -> String:
	var m := _out("zombie")
	rm._blows = [[1, Time.get_ticks_msec() - RivalManager.FIGHT_MS - 1000], [2, Time.get_ticks_msec()]]
	rm._on_player_damage({"mob": m, "amount": 1.0})
	return "" if rm._blows.size() == 2 and rm._blows[0][0] == 2 else "it keeps %s" % [rm._blows]

func test_moves_by_rank() -> String:
	for rank in [1, 2, 3]:
		var m := _out("skeleton", [], rank, 0.0, -6.0)
		m.home = m.body.pos
		player.position = _at(0, 3)
		var arrows := 0
		for i in 60 * 14:
			sv.health = 20.0
			mm.tick(1.0 / 60.0)
			if m.move == "volley" and m._shots > arrows: arrows = m._shots
		if arrows != [0, 3, 5][rank - 1]: return "rank %d: a volley of %d" % [rank, arrows]
	return ""

func test_web_and_charge() -> String:
	var m := _out("zombie", [], 2)
	m._let_go(mm.ctx, Vector3(0, 0, 5), 5.0)
	if not is_equal_approx(m.damage_amount(), 3.0 * Rival.HITS[1] * Rival.CHARGE_HARD): return "a charge hits for %s" % m.damage_amount()
	m._end()
	if m.damage_amount() != 3.0 * Rival.HITS[1] or m._speed() > m.speed: return "it stays that strong"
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
	if Game.world_info.has("rivals"): return "looking wrote in the world's save"
	var a := _rec("skeleton", ["sharpshooter"], 2)
	a.x = c.x + 100
	a.z = c.z - 100
	a.kills = 3
	var b := _rec("zombie", ["quick"])
	b.id = 2
	b.name = "Old Marrow"
	b["beaten"] = 9
	var j := JournalScript.new()
	j.player = player
	j.inv = Inventory.new()
	var s: Control = JournalScreen.new()
	s.theme = UITheme.build()
	tree.root.add_child(s)
	s.open(j)
	s.select_chapter(chapters)
	await tree.process_frame
	var bad := ""
	var one: Control = s.quest_list.get_node_or_null("Rival_1")
	var two: Control = s.quest_list.get_node_or_null("Rival_2")
	if s.heading.text != "Rivals" or one == null or two == null: bad = "the page: %s, %s, %s" % [s.heading.text, one, two]
	elif one.get_index() > two.get_index(): bad = "the beaten one comes first"
	elif one.find_child("Through", true, false) != null or two.find_child("Through", true, false) == null: bad = "a line through the wrong one"
	elif (s.chapter_buttons[-1].find_child("Count", true, false) as Label).text != "1/2": bad = "it counts %s" % (s.chapter_buttons[-1].find_child("Count", true, false) as Label).text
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
	var r := _rec("skeleton", ["sharpshooter"], 2)
	r.kills = 3
	var says := " ".join(RivalManager.told(r, Vector2(c.x, c.z + 140)))
	for part in ["a bolder one", "It got you on day 1, and twice more since.", "to the north, some 140 blocks", "only comes out after dark", "two arrows", "blue light"]:
		if not says.contains(part): return "no \"%s\": %s" % [part, says]
	r.traits = ["sunproof"]
	r.rank = 1
	says = " ".join(RivalManager.told(r, Vector2(c.x, c.z)))
	if says.contains("after dark") or says.contains("blue light") or not says.contains("right about here"): return says
	r["beaten"] = 6
	says = " ".join(RivalManager.told(r, Vector2.ZERO))
	if not says.ends_with("You beat it on day 6.") or says.contains("Last seen"): return says
	for type in RivalManager.TRAITS:
		if not RivalManager.MOVES.has(type): return "nothing on how a %s fights" % type
		for t in RivalManager.TRAITS[type]:
			if not RivalManager.WAYS.has(t): return "nothing on %s" % t
	return ""

func test_the_worst_drops_a_breath() -> String:
	for rank in [2, 3]:
		var m := _out("spider", [], rank)
		var got := []
		var on := func(d: Dictionary) -> void: got.append(int(d.id))
		Events.on("spawn_drop", on)
		mm.hit(m, 999.0, player.position, false)
		Events.off("spawn_drop", on)
		if (int(Data.item_ids.LOST_BREATH) in got) != (rank == 3): return "rank %d drops %s" % [rank, got]
	return ""

func test_zz_cleanup() -> String:
	await _put_back()
	return ""
