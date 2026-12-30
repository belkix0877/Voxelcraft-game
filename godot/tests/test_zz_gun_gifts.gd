extends RefCounted
## The one thing each gun does and no other, in a running world: the Sidearm on the run and on a ladder, the Repeater that settles
## on one foe, the Scattergun that breaks off an attack, the Long Rifle through one creature into the next,
## the Revolver that is up in a blink.

const GUNS := ["SIDEARM", "REPEATER", "SCATTERGUN", "LONG_RIFLE", "REVOLVER", "FLINTLOCK"]

var tree: SceneTree
var main
var w: Weapons
var p: Player
var inv: Inventory
var b: Vector3i
var said: Array = []

func setup(t: SceneTree) -> void: tree = t

func _frames(n: int) -> void:
	for i in n: await tree.physics_frame

func _on_toast(d: Dictionary) -> void: said.append(String(d.get("text", "")))

func test_each_has_its_own() -> String:
	var gifts := {}
	for k in GUNS:
		var g: Dictionary = Guns.spec(int(Data.item_ids[k]))
		if Guns.gift_line(g) == "" or gifts.has(g.gift): return "%s: %s" % [k, g.get("gift", "none")]
		gifts[g.gift] = k
		var tip := ""
		for l in load("res://ui/container_screen.gd").tooltip_lines(Items.mk_stack(int(Data.item_ids[k]))): tip += String(l[0]) + "|"
		if not tip.contains(Guns.gift_line(g)): return "%s's card doesn't say it: %s" % [k, tip]
	return ""

func test_in_a_world() -> String:
	Events.on("toast", _on_toast)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Gifts test", "2024", "survival")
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
		for z in range(-14, 16):
			for x in range(-4, 5): main.world.set_block(b.x + x, b.y - 1, b.z + z, Blocks.STONE)
		main.sim.clear()
		await _home()
		for part: Callable in [_run, _ladder, _focus, _throw, _through, _quick]:
			bad = await part.call()
			for a in ["move_forward", "sprint", "use", "attack", "sneak"]: Input.action_release(a)
			main.mobs.clear()
			main.beasts.out.clear()
			if bad != "": break
			await _home()
	Events.off("toast", _on_toast)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return bad

func _home() -> void:
	p.spawn_at(Vector3(b.x + 0.5, b.y, b.z + 0.5))
	p.yaw = 0.0
	p.pitch = 0.0
	await _frames(10)

## that gun in your hand, loaded and ready
func _take(k: String) -> Dictionary:
	var s := Items.mk_stack(int(Data.item_ids[k]))
	s.mag = Guns.mag_cap(s)
	inv.slots[0] = s
	main.interaction.select(0)
	inv.changed()
	await _frames(3)
	_ready_again(s)
	return s

func _ready_again(s: Dictionary) -> void:
	s.mag = Guns.mag_cap(s)
	s.erase("step")
	s.erase("jam")
	w._break_off()
	w.cd = 0.0

func _creature(type: String, dist: float) -> Mob:
	var m: Mob = null
	for i in 240:
		m = main.mobs.spawn(type, Vector3(b.x + 0.5, b.y, b.z + 0.5 - dist))
		if m != null: break
		await _frames(5)
	return m

func _aim(m: Mob, up := 0.5) -> void:
	var to: Vector3 = m.body.pos + Vector3(0, m.body.height * up, 0) - p.eye_position()
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.yaw = atan2(-to.x, -to.z)

## how far apart the shots go: the widest of many, in radians, at the wall of a creature that can't be missed
func _spread_of(s: Dictionary) -> float:
	var wide := 0.0
	var probe := _Probe.new()
	probe.into = []
	for i in 60:
		_ready_again(s)
		w.spread = float(Guns.spec(int(s.id)).spread)
		var look := p.look_dir()
		seed(i)
		probe.shoot(w, s)
		w._push = Vector2.ZERO
		for d: Vector3 in probe.into: wide = maxf(wide, look.angle_to(d))
		probe.into.clear()
	return wide

## the way each pellet took, read by a stand-in for the creatures
class _Probe:
	var into: Array = []
	var fx = null
	var smoke = null
	var bullets = self
	func loose(_from: Vector3, way: Vector3, _shot, _side) -> void: into.append(way)
	func off(_shot) -> void: pass
	func shoot(weapons: Weapons, s: Dictionary) -> void:
		var real = weapons.mobs
		weapons.mobs = self
		var spec := Guns.spec(int(s.id))
		weapons.fire(s, spec)
		if weapons.lit >= 0.0:      # (a flintlock goes off a moment later)
			weapons.lit = -1.0
			weapons._go_off(s, spec)
		weapons.mobs = real

func _run() -> String:
	for k in GUNS:
		await _home()
		p.position.z += 13.0
		var s := await _take(k)
		var still := _spread_of(s)
		p.hands_full = 0.0
		Input.action_press("move_forward")
		Input.action_press("sprint")
		await _frames(25)
		if not p.sprinting: return "%s: not sprinting" % k
		var wide := _spread_of(s)
		await _frames(3)
		if p.sprinting != (k == "SIDEARM"): return "%s fired at a sprint: sprinting %s" % [k, p.sprinting]
		if k == "SIDEARM":
			if absf(wide - still) > 0.0005: return "the Sidearm on the run: %.4f, still %.4f" % [wide, still]
			if not w.shooting_on_the_run(): return "the view doesn't know it"
		elif wide < still * 1.15: return "%s is as true running as standing" % k
		await _frames(70)
		if not p.sprinting: return "%s: never sprints again" % k
		Input.action_release("move_forward")
		Input.action_release("sprint")
		await _frames(10)
	return ""

func _ladder() -> String:
	var at := Vector3i(b.x, b.y, b.z + 6)
	for y in 8:
		main.world.set_block(at.x, at.y + y, at.z - 1, Blocks.STONE)
		main.world.set_block(at.x, at.y + y, at.z, Blocks.LADDER)
	p.spawn_at(Vector3(at.x + 0.5, at.y + 5.0, at.z + 0.5))
	await _frames(20)      # (sliding down a little, then holding on)
	Input.action_press("sneak")
	await _frames(10)
	if not p.on_ladder or p.on_ground: return "not on the ladder: %s, block %d, ladder %s ground %s sneaking %s" % [p.position - Vector3(at), main.world.get_block(at.x, at.y + 3, at.z), p.on_ladder, p.on_ground, p.sneaking]
	for k in GUNS:
		var s := await _take(k)
		said.clear()
		w._full_ms = -100000
		var had := Guns.mag_of(s)
		w.fire(s, Guns.spec(int(s.id)))
		if (Guns.mag_of(s) < had) != (k == "SIDEARM"): return "%s on a ladder: %d of %d left" % [k, Guns.mag_of(s), had]
		if (said.is_empty()) != (k == "SIDEARM"): return "%s on a ladder says %s" % [k, said]
	return ""

func _focus() -> String:
	var s := await _take("REPEATER")
	var m: Mob = await _creature("zombie", 5.0)
	m.max_hp = 9999.0
	m.hp = 9999.0
	var loose := _spread_of(s)
	for i in Guns.FOCUS_HITS + 3:
		_aim(m)
		_ready_again(s)
		w.spread = 0.0
		w.fire(s, Guns.spec(int(s.id)))
	if w._focus != Guns.FOCUS_HITS: return "after all those hits: %d" % w._focus
	await _frames(2)
	if absf(main.ui.hud.crosshair.focus - 1.0) > 0.01: return "the crosshair shows %.2f" % main.ui.hud.crosshair.focus
	var close := _spread_of(s)
	if absf(close / loose - Guns.FOCUS_BEST) > 0.03: return "from %.4f to %.4f" % [loose, close]
	# another creature, and it starts again
	m.body.pos.x += 3.0
	var n: Mob = await _creature("zombie", 5.0)
	n.hp = 9999.0
	_aim(n)
	_ready_again(s)
	w.spread = 0.0
	w.fire(s, Guns.spec(int(s.id)))
	if w._focus != 1 or w._focus_on != n: return "on another: %d" % w._focus
	await _frames(int(Guns.FOCUS_HOLDS * 60.0) + 5)
	if w._focus != 0 or main.ui.hud.crosshair.focus != 0.0: return "it never lets go"
	# no other gun has it
	s = await _take("SIDEARM")
	_aim(n)
	w.fire(s, Guns.spec(int(s.id)))
	return "the Sidearm has it too" if w._focus != 0 else ""

func _throw() -> String:
	var s := await _take("SCATTERGUN")
	var spec := Guns.spec(int(s.id))
	# an archer about to loose
	var m: Mob = await _creature("skeleton", 3.0)
	m.max_hp = 9999.0
	m.hp = 9999.0
	m.draw_t = 0.3
	m.draw = 0.7
	m.attack_cd = 0.0
	_aim(m)
	w.fire(s, spec)
	if m.draw_t >= 0.0 or m.attack_cd < 1.0: return "its bow is still drawn (%.2f, %.2f)" % [m.draw_t, m.attack_cd]
	if m.kb.length() < Guns.THROW_HARD - 0.1 or m.kb.y > 0.0: return "it isn't thrown back: %s" % m.kb
	# not again at once, or it could never do a thing
	m.draw_t = 0.3
	_aim(m)
	_ready_again(s)
	w.fire(s, spec)
	if m.draw_t < 0.0: return "broken off twice in a row"
	# from further off it's a blow like any other
	main.mobs.clear()
	m = await _creature("skeleton", 8.0)
	m.hp = 9999.0
	m.draw_t = 0.3
	_aim(m)
	_ready_again(s)
	w.fire(s, spec)
	if m.draw_t < 0.0: return "broken off from eight blocks"
	# a beast: its move is gone, and it is thrown further than anything else can shove it
	main.mobs.clear()
	var rec: Dictionary = {}
	for r in main.beasts.around(p.position.x, p.position.z, 3000.0): if r.type == "zombie": rec = r; break
	if rec.is_empty(): return "no zombie among the named beasts near here"
	var far := []
	for k in ["SIDEARM", "SCATTERGUN"]:
		s = await _take(k)
		main.mobs.clear()
		main.beasts.out.clear()
		var beast: Beast = main.beasts.bring(rec, Vector3(b.x + 0.5, b.y, b.z + 0.5 - 3.0))
		beast.home = beast.body.pos
		beast.hp = 9999.0
		beast._begin("tell")
		_aim(beast)
		w.fire(s, Guns.spec(int(s.id)))
		if (beast.move == "") != (k == "SCATTERGUN"): return "%s on a beast about to charge: '%s'" % [k, beast.move]
		var from := beast.body.pos
		await _frames(20)
		far.append(from.z - beast.body.pos.z)
	if far[1] < 1.0 or far[1] < far[0] + 0.8: return "a beast is thrown %.2f, by the Sidearm %.2f" % [far[1], far[0]]
	# winded it stays winded, and no boss is broken off
	main.mobs.clear()
	main.beasts.out.clear()
	var tired: Beast = main.beasts.bring(rec, Vector3(b.x + 0.5, b.y, b.z - 2.5))
	tired._begin("winded")
	if not tired.break_off() or tired.move != "winded": return "a winded beast: '%s'" % tired.move
	tired.def = tired.def.duplicate()
	tired.def.boss = true
	tired._reeled = 0.0
	return "a boss is broken off" if tired.break_off() else ""

## one round from the chest, along there
func _send(way: Vector3, spec: Dictionary) -> void:
	main.mobs.bullets.loose(p.eye_position() - Vector3(0, 0.6, 0), way, Bullets.Shot.new(w, spec, p.position))

func _through() -> String:
	for k in ["LONG_RIFLE", "SIDEARM"]:
		var s := await _take(k)
		var spec := Guns.spec(int(s.id))
		main.mobs.clear()
		var row := []
		for d in [5.0, 7.0, 9.0]:
			var m: Mob = await _creature("zombie", d)
			m.max_hp = 9999.0
			m.hp = 9999.0
			row.append(m)
		_aim(row[1])      # (level with all three: they stand in line, on one floor)
		p.pitch = -0.02
		var d := p.look_dir()
		_send(d, spec)
		var took := row.map(func(m): return 9999.0 - m.hp)
		var want := [float(spec.dmg), float(spec.dmg) if k == "LONG_RIFLE" else 0.0, 0.0]
		for i in 3:
			if absf(took[i] - want[i]) > 0.01: return "%s through three in line: %s, wanted %s" % [k, took, want]
	# a boss stops it, and so does a wall
	var gun := Guns.spec(int(Data.item_ids.LONG_RIFLE))
	for stop in ["boss", "wall"]:
		main.mobs.clear()
		var first: Mob = await _creature("zombie", 5.0)
		var second: Mob = await _creature("zombie", 9.0)
		first.hp = 9999.0
		second.hp = 9999.0
		if stop == "boss":
			first.def = first.def.duplicate()
			first.def.boss = true
		else: for x in range(-1, 2): for y in 3: main.world.set_block(b.x + x, b.y + y, b.z - 7, Blocks.STONE)
		p.yaw = 0.0
		p.pitch = -0.02
		_send(p.look_dir(), gun)
		if first.hp >= 9999.0 or second.hp < 9999.0: return "a %s doesn't stop it" % stop
	return ""

## pull(): the button down for a moment, as a hand does it
func _pull() -> void:
	var e := InputEventAction.new()
	e.action = "attack"
	e.pressed = true
	Input.parse_input_event(e)
	Input.action_press("attack")

func _let_go() -> void: Input.action_release("attack")

## taken in hand with the trigger pulled at once: how many ticks until it goes off, and how far beside the crosshair
func _drawn(stack: Dictionary) -> Vector2:
	var probe := _Probe.new()
	inv.slots[0] = stack
	inv.slots[1] = Items.mk_stack(int(Data.item_ids.STICK))
	main.interaction.select(1)
	inv.changed()
	await _frames(4)
	var had := Guns.mag_of(stack)
	var real = w.mobs
	w.mobs = probe
	main.interaction.select(0)
	_pull()
	var n := 0
	var look := Vector3.ZERO
	while Guns.mag_of(stack) == had and n < 60:
		look = p.look_dir()
		await _frames(1)
		n += 1
		if n == 2: _let_go()
	_let_go()
	w.mobs = real
	return Vector2(n, look.angle_to(probe.into[0]) if not probe.into.is_empty() else 9.0)

func _quick() -> String:
	var old: float = Weapons.dice
	Weapons.dice = 1.0
	var bad := await _quick_draws()
	Weapons.dice = old
	return bad

func _quick_draws() -> String:
	await _frames(120)
	var s := Items.mk_stack(int(Data.item_ids.REVOLVER))
	s.mag = 6
	# at a run, in one go: off at once, and exactly where you look
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(25)
	var got := await _drawn(s)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	if got.x > Guns.QUICK_UP * 60.0 + 4.0: return "drawn and shot after %d ticks" % got.x
	if got.y > 0.0005: return "the first shot goes %.4f beside" % got.y
	# out and in again for every shot is no quicker than the gun itself
	got = await _drawn(s)
	if got.x < 60.0: return "swapped out and in it shoots again after %d ticks" % got.x
	if w._quick_t > 0.0: return "a blink again, so soon"
	# after a while it does it again; the crosshair shows it, and lets go
	await _frames(int(Guns.QUICK_AGAIN * 60.0) + 5)
	main.interaction.select(1)
	await _frames(3)
	main.interaction.select(0)
	await _frames(12)
	if w._quick_t <= 0.0 or main.ui.hud.crosshair.focus < 0.99: return "not again after a while (%.2f)" % w._quick_t
	await _frames(int((Guns.QUICK_UP + Guns.QUICK_HOLDS) * 60.0))
	if w._quick_t > 0.0 or main.ui.hud.crosshair.focus > 0.01: return "it never lets go"
	# empty, stuck or half loaded it comes up like any gun; and no other gun does it
	for state: Dictionary in [{"mag": 0}, {"mag": 3, "jam": true}, {"mag": 3, "step": 1}]:
		var t := Items.mk_stack(int(Data.item_ids.REVOLVER))
		t.merge(state, true)
		if w.quick_hand(t): return "up in a blink with %s" % [state]
	for k in GUNS:
		if w.quick_hand(Items.mk_stack(int(Data.item_ids[k]))) != (k == "REVOLVER"): return "%s: up in a blink" % k
	return ""
