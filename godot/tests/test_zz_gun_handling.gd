extends RefCounted
## How the guns handle, in a running world: the view is thrown up by a shot and settles, never lower than your own hand put it; the
## same way every time; a block under the barrel steadies it; the shove; and letting the bowstring down.

var tree: SceneTree
var main
var w: Weapons
var p: Player
var inv: Inventory
var b: Vector3i
var heard: Array = []

func setup(t: SceneTree) -> void: tree = t

func _frames(n: int) -> void:
	for i in n: await tree.physics_frame

func _id(k: String) -> int: return int(Data.item_ids.get(k, 0))

func _on_sfx(d: Dictionary) -> void:
	var n := String(d.get("name", ""))
	# (the tap of a gun laid on a block, not the steps of some creature about)
	if n == "step" and d.get("pos") is Vector3 and p != null and (d.pos as Vector3).distance_to(p.eye_position()) < 1.1: n = "laid"
	heard.append(n)

## the new key leaves what a player has put on G alone
func test_the_key() -> String:
	if Settings.ACTIONS.filter(func(a): return a[0] == "strike")[0][2] != "G": return "the shove isn't on G"
	var were: Array = Settings.ACTIONS.map(func(a): return a[2])
	for key in were:
		if were.count(key) > 1: return "%s is on two things" % key
	var kept = Settings.values.keys.duplicate()
	Settings.values.keys = {"strike": ""}
	Settings.apply_input_map()
	var none := InputMap.action_get_events("strike").filter(func(e): return e is InputEventKey).is_empty()
	Settings.values.keys = kept
	Settings.apply_input_map()
	if not none: return "without a key it still has one"
	if Settings.key_label("") != "None": return "no key reads '%s'" % Settings.key_label("")
	return ""

func test_in_a_world() -> String:
	Events.on("sfx", _on_sfx)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Handling test", "2024", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000: await _frames(1)
	var bad := "never reached PLAYING"
	if Game.state == Game.State.PLAYING:
		w = main.weapons
		p = main.player
		inv = main.inventory
		main.mobs.spawning = false
		main.mobs.clear()
		b = Vector3i(floori(p.position.x), 118, floori(p.position.z))
		for z in range(-5, 4):
			for x in range(-3, 4): main.world.set_block(b.x + x, b.y - 1, b.z + z, Blocks.STONE)
		main.sim.clear()
		bad = ""
		for f in [_up, _settles, _same_way, _rest, _shove, _bow]:
			_stand()
			await _frames(10)
			bad = await f.call()
			for a in ["use", "attack"]: Input.action_release(a)
			if bad != "": break
	Events.off("sfx", _on_sfx)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return bad

func _stand() -> void:
	p.spawn_at(Vector3(b.x + 0.5, b.y, b.z + 0.5))
	p.yaw = 0.0
	p.pitch = 0.0

func _hold(key: String, ready := true) -> Dictionary:
	inv.clear()
	var s := Items.mk_stack(_id(key))
	inv.slots[0] = s
	main.interaction.select(0)
	inv.changed()
	await _frames(1)
	if ready:
		w.cd = 0.0
		await _frames(30)
	w._trigger = false
	w._push = Vector2.ZERO
	w._owed = Vector2.ZERO
	p.yaw = 0.0
	p.pitch = 0.0
	w._seen = Vector2.ZERO
	heard.clear()
	return s

## taken in hand, each is ready to shoot no later than it always was
func _up() -> String:
	for key in Data.tables.guns:
		var s: Dictionary = await _hold(key, false)
		var n := 1
		while w.cd > 0.0 and n < 100:
			await _frames(1)
			n += 1
		if n > 23: return "%s is up after %d ticks" % [key, n]
	return ""

func _settles() -> String:
	for key in Data.tables.guns:
		var spec: Dictionary = Data.tables.guns[key]
		var s: Dictionary = await _hold(key)
		w.fire(s, spec)
		var top := 0.0
		for i in 12:
			await _frames(1)
			top = maxf(top, p.pitch)
		var want := float(spec.recoil) * float(spec.kick.first)
		if top < want * 0.7 or top > want * 1.02: return "%s throws the view up %.4f, wanted about %.4f" % [key, top, want]
		await _frames(120)
		var left := want * (1.0 - float(spec.kick.back))
		if absf(p.pitch - left) > want * 0.06: return "%s settled at %.4f, wanted %.4f" % [key, p.pitch, left]
		# pulled down yourself, by more than it threw: it stays where your hand left it
		s = await _hold(key)
		w.fire(s, spec)
		await _frames(5)
		p.pitch = -0.2
		await _frames(1)
		var mine := p.pitch
		await _frames(90)
		if p.pitch < -0.2 - 0.002: return "%s went on down to %.4f after your own hand had it at %.4f" % [key, p.pitch, mine]
		# pulled down half of it: only the rest settles
		s = await _hold(key)
		w.fire(s, spec)
		await _frames(6)
		p.pitch -= want * 0.5
		await _frames(120)
		if p.pitch < -want * 0.12 or p.pitch > left + want * 0.1: return "%s, half pulled down, came to %.4f of %.4f" % [key, p.pitch, want]
	return ""

## a burst goes the same way every time, and the first shot throws hardest
func _same_way() -> String:
	var ways := []
	for n in 2:
		var s: Dictionary = await _hold("REPEATER")
		var spec := Guns.spec(int(s.id))
		var way := []
		for i in 10:
			w.fire(s, spec)
			var threw := w._push
			await _frames(6)
			way.append(threw)
		ways.append(way)
		await _frames(60)
	for i in 10:
		if not ways[0][i].is_equal_approx(ways[1][i]) and (ways[0][i] - ways[1][i]).length() > 0.0005: return "shot %d went %s, then %s" % [i, ways[0][i], ways[1][i]]
	if ways[0][0].y <= ways[0][5].y * 1.1: return "the first shot isn't the hardest: %s" % [ways[0]]
	return ""

func _rest() -> String:
	for e in [["SIDEARM", false], ["REPEATER", true], ["LONG_RIFLE", true]]:
		main.world.set_block(b.x, b.y, b.z - 1, Blocks.STONE)
		p.position.z = b.z + 0.35
		var s: Dictionary = await _hold(e[0])
		var spec := Guns.spec(int(s.id))
		await _frames(20)
		if w.rested > 0.0: return "%s rests though you don't aim" % e[0]
		Input.action_press("use")
		await _frames(60)
		if (w.rested > 0.9) != e[1]: return "%s behind a block: rested %.2f" % [e[0], w.rested]
		if e[1] and heard.count("laid") != 1: return "%s was set down with %s" % [e[0], heard]
		w.fire(s, spec)
		var steady := w._push.y
		# no block: no rest, and a harder kick
		main.world.set_block(b.x, b.y, b.z - 1, Blocks.AIR)
		await _frames(60)
		if w.rested > 0.0: return "%s rests on air" % e[0]
		s.mag = 1
		w._break_off()
		w.cd = 0.0
		w._push = Vector2.ZERO
		w.fire(s, spec)
		if e[1] and steady > w._push.y * 0.5: return "%s kicks %.4f on a block, %.4f without" % [e[0], steady, w._push.y]
		# a wall in front of your face is no rest, nor is the floor
		for y in 2: main.world.set_block(b.x, b.y + y, b.z - 1, Blocks.STONE)
		await _frames(30)
		if w.rested > 0.0: return "%s rests on a wall higher than it" % e[0]
		for y in 2: main.world.set_block(b.x, b.y + y, b.z - 1, Blocks.AIR)
		Input.action_release("use")
	return ""

func _shove() -> String:
	var s: Dictionary = await _hold("SIDEARM")
	s.mag = 0
	inv.add(_id("ROUNDS"), 20)
	var m: Mob = null
	for i in 240:
		m = main.mobs.spawn("zombie", Vector3(b.x + 0.5, b.y, b.z + 0.5 - 1.6))
		if m != null: break
		await _frames(5)
	w.start_reload()
	while Guns.step_of(s) != 1: await _frames(1)
	var to: Vector3 = m.body.pos + Vector3(0, m.body.height * 0.6, 0) - p.eye_position()
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.yaw = atan2(-to.x, -to.z)
	var had := m.hp
	w.strike()
	if w.reload > 0.0 or Guns.step_of(s) != 1: return "a shove in the middle of a reload: %s" % s
	await _frames(12)
	if absf(had - m.hp - Weapons.STRIKE_DMG) > 0.01: return "it took %.1f, from %.1f away" % [had - m.hp, to.length()]
	if m.kb.length() < 0.5 and m.body.vel.length() < 0.5: return "it wasn't pushed"
	# not twice at once, and no shot while both hands are at it
	w.strike()
	w._trigger = true
	await _frames(12)
	if heard.count("hitmark") != 1 or heard.has("gun_sidearm"): return "a second one straight after"
	# on a controller the waypoint button does it, while a gun is in hand
	main.mobs.clear()
	await _frames(60)
	var ways: int = main.nav.waypoints.list.size() if "list" in main.nav.waypoints else -1
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_RIGHT_STICK
	e.pressed = true
	main.nav._unhandled_input(e)
	if w.strike_t <= 0.0: return "the right stick's click doesn't shove"
	if ways >= 0 and main.nav.waypoints.list.size() != ways: return "and it left a waypoint"
	# empty-handed there's none
	await _frames(60)
	main.interaction.select(5)
	await _frames(2)
	w.strike()
	if w.strike_t > 0.0: return "a shove with nothing in hand"
	return ""

func _bow() -> String:
	inv.clear()
	inv.slots[0] = Items.mk_stack(_id("BOW"))
	inv.add(_id("ARROW"), 5)
	main.interaction.select(0)
	inv.changed()
	await _frames(20)
	var flying: int = main.mobs.arrows.size()
	Input.action_press("use")
	await _frames(55)
	if w.draw < 0.95: return "the bow isn't drawn: %.2f" % w.draw
	var pv: PlayerView = main.view
	var hands: BowView = pv._bow
	if not hands.visible or pv._fp_item.visible or pv._fp_arm.visible: return "the bow isn't in both hands"
	if not hands.ready() or hands.string_back() < 0.8: return "drawn, the string is only %.2f back" % hands.string_back()
	w.let_down()
	await tree.process_frame
	if hands.string_back() < 0.3: return "let down, the string is home at once"
	await _frames(20)
	if w.draw > 0.0: return "let down, it draws itself again"
	Input.action_release("use")
	await _frames(3)
	if main.mobs.arrows.size() != flying or inv.count(_id("ARROW")) != 5: return "letting it down shot an arrow"
	Input.action_press("use")
	await _frames(20)
	if w.draw <= 0.0: return "it can't be drawn again"
	if hands.loosed != w.loosed: return "the hands have shot %d, not %d" % [hands.loosed, w.loosed]
	Input.action_release("use")
	await _frames(4)
	if main.mobs.arrows.size() != flying + 1: return "no arrow flew"
	if hands.bow.arrow.visible: return "it's still on the string"
	await _frames(70)
	if not hands.ready(): return "no next arrow on the string"
	return ""
