extends RefCounted
## The flintlock pistol (docs/design/FLINTLOCK.md): one shot a moment after the trigger, loaded in five movements that are each kept, a flash
## in the pan now and then, nothing under water; its smoke, whom that hides you from and what they do then; and what a friend's game
## is told and shows of it.

var tree: SceneTree
var main: Node
var inv: Inventory
var w: Weapons
var p: Player
var b: Vector3i
var heard := []

func setup(t: SceneTree) -> void: tree = t

func _frames(n: int) -> void:
	for i in n: await tree.physics_frame

func _on_sfx(d: Dictionary) -> void: heard.append(String(d.name))

func _spec() -> Dictionary: return Data.tables.guns.FLINTLOCK
func _id(k: String) -> int: return int(Data.item_ids[k])

func test_in_a_world() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Flintlock test", "2024", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000: await _frames(1)
	var bad := "never reached PLAYING"
	Events.on("sfx", _on_sfx)
	if Game.state == Game.State.PLAYING:
		w = main.weapons
		p = main.player
		inv = main.inventory
		main.mobs.spawning = false
		main.mobs.clear()
		b = Vector3i(floori(p.position.x), 118, floori(p.position.z))
		for z in range(-26, 10):
			for x in range(-8, 9): main.world.set_block(b.x + x, b.y - 1, b.z + z, Blocks.STONE)
		main.sim.clear()
		main.time_of_day = 0.9
		for part: Callable in [_a_shot, _loading, _kept, _flash_in_the_pan, _next_gun, _under_water, _told_first, _hidden, _imp_too, _forgets, _bows_and_bosses, _a_friend]:
			Weapons.dice = 1.0
			p.spawn_at(Vector3(b.x + 0.5, b.y, b.z + 0.5))
			p.yaw = 0.0
			p.pitch = 0.0
			await _frames(8)
			bad = await part.call()
			for a in ["use", "attack"]: Input.action_release(a)
			main.mobs.clear()
			if bad != "":
				bad = "%s: %s" % [part.get_method(), bad]
				break
	Weapons.dice = 1.0      # (as run_tests.gd has it: no gun in a later test jams by chance)
	Events.off("sfx", _on_sfx)
	Game.quit_to_menu()
	for i in 10: await tree.process_frame
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return bad

func _take(mag: int, pack := 20) -> Dictionary:
	inv.clear()
	var s := Items.mk_stack(_id("FLINTLOCK"))
	s.mag = mag
	inv.slots[0] = s
	if pack > 0: inv.add(_id("ROUNDS"), pack)
	main.interaction.select(0)
	inv.changed()
	await _frames(2)
	w.cd = 0.0
	w._trigger = false
	heard.clear()
	return s

func _pull() -> void:
	w._trigger = true
	await _frames(1)

## the trigger, the pan, and three ticks later the shot; and it hits as the page says
func _a_shot() -> String:
	var s := await _take(1)
	await _pull()
	if w.struck == 0 or not "flint_strike" in heard: return "no flint falls: %s" % [heard]
	if int(s.mag) != 1: return "it's off at once"
	await _frames(4)
	if int(s.mag) != 0 or heard.count("gun_flintlock") != 1: return "no shot: %d in it, %s" % [s.mag, heard]
	if main.mobs.smoke.banks.size() != 1: return "%d banks of smoke" % main.mobs.smoke.banks.size()
	await _pull()
	await _frames(10)
	if heard.count("gun_flintlock") != 1: return "it shoots twice"
	for e: Array in [[5.0, 20.0], [12.0, 20.0], [18.5, 15.0], [25.0, 10.0], [60.0, 10.0]]:
		var does := 20.0 * Guns.left_at(_spec(), e[0])
		if absf(does - float(e[1])) > 0.01: return "%.1f damage at %.1f blocks" % [does, e[0]]
	if absf(Guns.fall_at(_spec(), 12.0).x) > 0.01: return "the sights aren't set for 12 blocks"
	return ""

## the whole of it, by hand: as long as it says, heard in order, one round gone
func _loading() -> String:
	var s := await _take(0, 5)
	w.start_reload()
	var n := 0
	var steps := []
	while int(s.mag) == 0 and n < 600:
		await _frames(1)
		n += 1
		if Guns.step_of(s) > 0 and (steps.is_empty() or steps[-1] != Guns.step_of(s)): steps.append(Guns.step_of(s))
	await _frames(20)
	if steps != [1, 2, 3, 4]: return "its steps: %s" % [steps]
	if n < 230 or n > 262: return "loaded after %d ticks" % n
	if inv.count(_id("ROUNDS")) != 4 or s.has("step"): return "%d rounds left, step %s" % [inv.count(_id("ROUNDS")), s.get("step")]
	var want := ["flint_half", "flint_powder", "flint_rod", "flint_ram", "flint_ram", "flint_rod_in", "flint_prime", "flint_lid", "flint_cock"]
	var got := heard.filter(func(x): return String(x).begins_with("flint"))
	if got != want: return "heard %s" % [got]
	if w.work != "" or w.progress() >= 0.0: return "it goes on loading"
	w.start_reload()
	await _frames(3)
	if w.work != "": return "a loaded one is loaded again"
	s = await _take(0, 0)
	w.start_reload()
	await _frames(5)
	if w.work != "": return "it's loaded with nothing"
	return ""

## broken off anywhere it goes on from the last thing that was done, and no round is lost
func _kept() -> String:
	var acts: Array = (_spec().work as Dictionary).keys()
	for k in 5:
		var s := await _take(0, 3)
		w.start_reload()
		for i in 400:
			if w.work == acts[k] and w.work_t > 0.1: break
			await _frames(1)
		if w.work != acts[k]: return "never at %s" % acts[k]
		w.strike()
		var step := Guns.step_of(s)
		if step != k: return "broken off at %s it's at step %d" % [acts[k], step]
		if inv.count(_id("ROUNDS")) != (3 if k < 3 else 2): return "at %s: %d rounds" % [acts[k], inv.count(_id("ROUNDS"))]
		await _frames(60)
		if w.work != "" or Guns.step_of(s) != k: return "it went on by itself from %s" % acts[k]
		w.start_reload()
		await _frames(2)
		if w.work != acts[k]: return "it goes on at %s, not %s" % [w.work, acts[k]]
		for i in 300:
			if int(s.mag) == 1: break
			await _frames(1)
		if int(s.mag) != 1 or inv.count(_id("ROUNDS")) != 2: return "from %s: %d in it, %d rounds" % [acts[k], s.mag, inv.count(_id("ROUNDS"))]
		var saved = Inventory._clean({"id": s.id, "count": 1, "mag": 0, "step": k})
		if Guns.step_of(saved) != k: return "a save forgets step %d" % k
	return ""

func _flash_in_the_pan() -> String:
	var s := await _take(1, 3)
	Weapons.dice = 0.0
	await _pull()
	await _frames(5)
	Weapons.dice = 1.0
	if not Guns.jammed(s) or int(s.mag) != 1 or not main.mobs.smoke.banks.is_empty() or "gun_flintlock" in heard: return "a flash in the pan: jammed %s, %d in it, %s" % [Guns.jammed(s), s.mag, heard]
	if not "flint_fizz" in heard: return "it isn't heard"
	await _frames(25)
	w.start_reload()
	for i in 100:
		await _frames(1)
		if not Guns.jammed(s): break
	if Guns.jammed(s) or int(s.mag) != 1 or inv.count(_id("ROUNDS")) != 3: return "fresh powder: jammed %s, %d in it, %d rounds" % [Guns.jammed(s), s.mag, inv.count(_id("ROUNDS"))]
	if w.work != "": return "it's loaded again though the ball's still in it"
	w.cd = 0.0
	await _pull()
	await _frames(5)
	return "" if int(s.mag) == 0 else "it still doesn't shoot"

## taken right after the shot, the next gun comes up later, and draws nothing of the pan; a while after it, no later than ever
func _next_gun() -> String:
	for wait: int in [0, 40]:
		await _take(1)
		inv.slots[2] = Items.mk_stack(_id("SIDEARM"))
		inv.slots[2].mag = 5
		await _pull()
		await _frames(4 + wait)
		if int(inv.slots[0].mag) != 0: return "no shot"
		main.interaction.select(2)
		await _frames(2)
		var own := float(Data.tables.guns.SIDEARM.up)
		var late := w.cd - own + 0.03
		if (late < 0.25) == (wait == 0): return "%d ticks after the shot the Sidearm is %.2f s late" % [wait, late]
		if wait == 0 and main.view._pan_flash.visible: return "the pan burns on the Sidearm"
	return ""


func _under_water() -> String:
	var s := await _take(1)
	for y in 3: main.world.set_block(b.x, b.y + y, b.z, Blocks.WATER)
	await _frames(3)
	w.cd = 0.0
	await _pull()
	var under: bool = p.head_in_water
	await _frames(6)
	for y in 4: main.world.set_block(b.x, b.y + y, b.z, 0)
	main.sim.clear()
	await _frames(3)
	if not under: return "(your head isn't under)"
	return "" if int(s.mag) == 1 and not "gun_flintlock" in heard else "it fires under water"

func _shoot_at(kind: String, far: float) -> Mob:
	var m: Mob = main.mobs.spawn(kind, Vector3(b.x + 0.5, b.y, b.z + 0.5 - far))
	m.hp = 200.0
	m.max_hp = 200.0
	await _frames(20)
	await _take(1)
	var to := m.body.pos + Vector3(0, m.body.height * 0.5, 0) - p.eye_position()
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	await _pull()
	await _frames(20)
	return m

## the one you hit loses you, comes to where it saw you, doesn't strike there, and gives up
## up close the ball lands in the moment it goes off; whoever plays with us must be told of the shot before the hit, or it's paid for twice
func _told_first() -> String:
	await _take(1)
	var z := main.mobs.spawn("zombie", p.position + Vector3(0, 0, -3)) as Mob
	z.speed = 0.0
	z.max_hp = 100.0
	z.hp = 100.0
	var told := []
	var on := func(_d: Dictionary) -> void: told.append(z.hp)
	Events.on("gun_smoke", on)
	_pull()
	for i in 60:
		if z.hp < 100.0: break
		await _frames(1)
	Events.off("gun_smoke", on)
	if z.hp >= 100.0: return "a zombie 3 blocks off isn't hit"
	if told != [100.0]: return "told of the shot when it had %s left, not before the hit" % [told]
	return ""

func _hidden() -> String:
	var m := await _shoot_at("zombie", 9.0)
	if m.hp > 185.0: return "missed: %.0f" % m.hp
	if not m.fooled or m.sees: return "it sees you through the smoke"
	var was := m.lost_at
	if was.distance_to(p.position) > 0.5: return "it goes %.1f blocks beside where you were" % was.distance_to(p.position)
	return ""

## an imp strikes by a rule of its own (it burns): at where it saw you last it finds nobody, and nobody is burnt
func _imp_too() -> String:
	var struck := []
	var from := [null]
	var on := func(d: Dictionary) -> void:
		if d.get("mob") == from[0]: struck.append(from[0].body.pos.distance_to(p.position))
	Events.on("player_damage", on)
	var m := await _shoot_at("imp", 6.0)
	from[0] = m
	var was_fooled := m.fooled
	p.spawn_at(p.position + Vector3(0, 0, 5))      # back from the smoke
	for i in 120:
		await _frames(1)
		was_fooled = was_fooled or m.fooled
		if not m.fooled and was_fooled: break
	Events.off("player_damage", on)
	if not was_fooled: return "an imp sees you through the smoke"
	for far: float in struck: if far > 2.5: return "an imp that lost you burns you from %.1f blocks away" % far
	return ""

func _forgets() -> String:
	var m := await _shoot_at("zombie", 5.0)
	if not m.fooled: return "not fooled"
	main.mobs.smoke.banks[0].lasts = 60.0      # (it hangs, for the test)
	main.mobs.smoke.banks[0].drift = Vector3.ZERO
	var health: float = main.survival.health
	p.spawn_at(p.position + Vector3(0, 0, 7.5))
	var at := Vector3(b.x + 0.5, b.y, b.z + 0.5)
	var nearest := 99.0
	for i in 400:
		await _frames(1)
		nearest = minf(nearest, Vector2(m.body.pos.x - at.x, m.body.pos.z - at.z).length())
		if not m.fooled: break
	if m.fooled or nearest > 1.6: return "it came within %.1f of where you were" % nearest
	if m.sees or m.angry > 0.0 or m.chasing: return "it still wants you (sees %s, angry %.1f)" % [m.sees, m.angry]
	if main.survival.health < health: return "you were hurt from there"
	# another shot out of the smoke, and it knows again where from
	m.fooled = true
	main.mobs.hit(m, 1.0, p.position, false)
	if m.lost_at.distance_to(p.position) > 0.1: return "a second shot tells it nothing"
	return ""

func _bows_and_bosses() -> String:
	var s := await _shoot_at("skeleton", 10.0)
	s.attack_cd = 0.0
	for i in 60:
		await _frames(1)
		if s.fooled and s.draw_t >= 0.0 and s.draw_t < 0.10: return "a skeleton shoots at what it can't see"
	if main.mobs.arrows.size() > 0: return "an arrow through the smoke"
	main.mobs.clear()
	var k: SmokeBanks = main.mobs.smoke
	k.put(p.eye_position() + Vector3(0, 0, -0.5), Vector3.FORWARD)
	k.tick(0.5)
	var eye := p.eye_position()
	if not k.hides(eye + Vector3(0, 0, -9), eye): return "no smoke before you"
	if k.hides(eye + Vector3(0, 0, 9), eye): return "smoke behind you"
	if k.hides(eye + Vector3(0, 0, -1.5), eye): return "hidden from who stands before you"
	if k.hides(eye + Vector3(9, 0, 0), eye): return "smoke beside you"
	k.tick(SmokeBanks.LASTS)
	if k.hides(eye + Vector3(0, 0, -9), eye) or not k.banks.is_empty(): return "it never goes"
	for i in 7: k.put(eye, Vector3.FORWARD)
	if k.banks.size() != SmokeBanks.MOST: return "%d banks" % k.banks.size()
	k.clear()
	# (a wall right before you: it stays on your side)
	eye = Vector3(b.x + 0.5, b.y + 1.62, b.z + 0.5)
	for y in 3: main.world.set_block(b.x, b.y + y, b.z - 2, Blocks.STONE)
	k.put(eye + Vector3(0, 0, -0.5), Vector3.FORWARD)
	var far: float = k.banks[0].far
	for y in 3: main.world.set_block(b.x, b.y + y, b.z - 2, 0)
	k.clear()
	if far > 0.5: return "smoke in a wall, %.1f in" % far
	for t in ["tyrant", "wyrm", "knight", "thornback", "warden", "echo", "zombie", "skeleton", "spider", "stalker"]:
		var m: Mob = main.mobs.spawn(t, Vector3(b.x + 0.5, b.y + 1.0, b.z - 9.5))
		if m == null: return "no %s" % t
		var fooled := m.smoke_fools()
		# (what it sees, with the smoke between you)
		m.angry = 5.0
		m.see_t = 0.0
		k.clear()
		k.put(p.eye_position() + Vector3(0, 0, -0.5), Vector3.FORWARD)
		k.tick(0.5)
		await _frames(3)
		var lost := m.fooled
		main.mobs.clear()
		if fooled != (t in ["zombie", "skeleton", "spider", "stalker"]): return "%s: %s" % [t, "fooled" if fooled else "not fooled"]
		if lost and not fooled: return "the smoke hides you from the %s" % t
	return ""

## what your game tells a friend's, and what that makes of it: the lock, the rod and the arms move as in your own eyes
func _a_friend() -> String:
	var f := Friend.new()
	f.setup(main.world, 7, "Fern")
	main.add_child(f)
	var ms := [1000]
	var say := func(act: String, far: float, step: int, rounds: int, swings: int, jam := false) -> void:
		var s := Wire.Step.new()
		ms[0] += 50
		s.ms = ms[0]
		s.pos = p.position + Vector3(0, 0, -4)
		s.flags = Wire.GROUND
		s.held = _id("FLINTLOCK")
		s.act = act; s.far = far; s.step = step; s.rounds = rounds; s.swings = swings; s.jam = jam
		var back: Wire.Step = Wire.to_step(Wire.step(s))
		if back.act != act or absf(back.far - far) > 0.01 or back.step != step or back.rounds != rounds or back.jam != jam: heard.append("LOST")
		f.hear(back)
	heard.clear()
	var bad := ""
	for i in 20:
		say.call("", 0.0, 0, 1, 0)
		await tree.create_timer(0.03).timeout
	var h: GunHands = f._hands
	if h == null or float(h._now.hammer) < 0.95: bad = "it isn't cocked in their hands"
	for i in 6:
		say.call("", 0.0, 0, 0, 1)
		await tree.create_timer(0.05).timeout
	if bad == "" and (h.shots != 1 or float(h._now.hammer) > 0.05 or float(h._now.lid) < 0.9): bad = "their shot isn't seen: %d, cock %.2f, lid %.2f" % [h.shots, h._now.hammer, h._now.lid]
	var out := 0.0
	var high := -9.0
	for i in 34:
		say.call("ram", i / 34.0, 2, 0, 1)
		await tree.create_timer(0.045).timeout
		out = maxf(out, float(h._now.rod))
		high = maxf(high, f._body.fist("armL").y)
	if bad == "" and out < 2.5: bad = "the rod isn't seen (%.2f)" % out
	if bad == "" and high < 1.1: bad = "nor the arm that moves it (%.2f)" % high
	if bad == "" and "LOST" in heard: bad = "something is lost on the way"
	# nonsense from somebody else's game is nothing
	var s := Wire.Step.new()
	s.held = _id("SIDEARM"); s.act = "ram"; s.step = 7; s.rounds = 250
	var got: Wire.Step = Wire.to_step(Wire.step(s))
	if bad == "" and (got.act != "" or got.step > 2 or got.rounds > 18): bad = "a Sidearm is rammed: %s, %d, %d" % [got.act, got.step, got.rounds]
	s.held = 0
	got = Wire.to_step(Wire.step(s))
	if bad == "" and (got.act != "" or got.rounds != 0): bad = "bare hands load"
	f.queue_free()
	return bad

## every movement of every gun has a word on the wire, and fits its half byte
## aimed, you look at its barrel and not at the back of its lock: the front sight at the crosshair, the breech lower and to the right.
## Seen by others it's held out at arm's length, below the eyes, wherever you look
func test_held_out() -> String:
	var id := _id("FLINTLOCK")
	var g := GunModel.meshes(id)
	var t := GunModel.at_eye(id)
	var front: Vector3 = t * Vector3(0, g.sight, (g.muzzle as Vector3).z)
	var back: Vector3 = t * Vector3(0, g.sight, 0)
	if absf(front.x / front.z) > 0.002 or front.y > 0.0 or front.y / front.z > 0.01: return "the front sight stands at %s" % front
	if back.y / back.z < tan(deg_to_rad(4.0)) or back.x < 0.02: return "the barrel can't be seen: the breech at %s" % back
	for k in ["SIDEARM", "REVOLVER", "REPEATER", "SCATTERGUN", "LONG_RIFLE"]:
		var o := GunModel.meshes(_id(k))
		if not GunModel.at_eye(_id(k)).is_equal_approx(Transform3D(Basis(Vector3.RIGHT, o.ads_pitch), Vector3(0, -o.ads_sight, o.ads_z))): return "the %s is aimed otherwise than before" % k
	var body := MobModel.new("player", 0.3)
	var m := GunBody.Moment.new()
	m.kind = "flintlock"
	m.aimed = 1.0
	for up: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		m.pitch = up
		var at := GunBody.stands(m)
		var far := at.origin.distance_to(body.shoulder("armR"))
		var way := -at.basis.z
		if far < 0.49 or far > body.arm_length("armR"): return "looking %.1f up the hand is %.2f from the shoulder" % [up, far]
		if absf(way.y - sin(up)) > 0.01 or absf(way.x) > 0.01 or way.z < 0.0: return "looking %.1f up it points %s" % [up, way]
	body.free()
	return ""

func test_the_words() -> String:
	if Wire.ACTS.size() > 16: return "%d movements" % Wire.ACTS.size()
	for k: String in Data.tables.guns:
		for act in Guns.moves(Data.tables.guns[k]):
			if not act in Wire.ACTS: return "%s: no word for %s" % [k, act]
			if act != "" and Guns.takes_long(Data.tables.guns[k], act) <= 0.0: return "%s: %s takes no time" % [k, act]
	return ""
