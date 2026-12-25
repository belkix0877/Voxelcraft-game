extends RefCounted
## A fighter who can lose, against the big ones in their own places (docs/qa). By the player's own keys, at a person's pace; health, hunger and armour by the game's rules.
## FOE thornback|warden|tyrant|wyrm or creatures for the ring (zombie+spider), WEAPON item name, ARM armour name, DIFF, N, READ 1: heeds the warnings, SEED
var tree: SceneTree; var game; var main; var p; var foe := ""; var weapon := ""; var read := true; var b = null; var wob := Vector2.ZERO
var log := []; var f := 0; var danger_at := -1; var was := ""; var blows := {}; var fell := 0; var moves := {}; var shots := 0; var hold := 0.0; var clickt := 0.0; var home := Vector3.ZERO; var h: Dictionary = {}; var top := 0; var todo := []; var bt := 0.0; var used := 0; var wet_t := 0.0; var helped := 0; var clock := {}; var bv := Vector3.ZERO; var bpos := Vector3.ZERO; var rec := {}; var ate := 0; var fast := []
const KEYS := ["attack", "use", "move_forward", "move_back", "move_left", "move_right", "sprint", "jump"]
var REACT := 0.25; var phase := 0.0
func key(k: String, on: bool) -> void:
	if on and not Input.is_action_pressed(k): Input.action_press(k)
	elif not on and Input.is_action_pressed(k): Input.action_release(k)
func ticks(n: int) -> void:
	for i in n: await tree.physics_frame
func id_of(n: String) -> int:
	for i in range(1, 400): if Data.name_of(i) == n: return i
	print("NO ITEM ", n); return 0
func until(g: Callable, secs: float) -> bool:
	var a := Time.get_ticks_msec()
	while Time.get_ticks_msec() - a < secs * 1000.0:
		if g.call(): return true
		await ticks(2)
	return false
func stand(at: Vector3) -> bool:
	p.flying = true; p.spawn_at(at)
	return await until(func() -> bool:
		p.spawn_at(at)
		for x in [-28, 0, 28]:
			for z in [-28, 0, 28]: if not main.world.is_ready_at(floori(at.x) + x, floori(at.z) + z): return false
		return main.world.pending_jobs() == 0 or true, 60.0)
func _hurt(d) -> void:
	var c := String(d.cause); var a := float(d.amount)
	if not blows.has(c): blows[c] = [0, 0.0, 0.0]
	blows[c][0] += 1; blows[c][1] += a; blows[c][2] = maxf(blows[c][2], a)
	if not log.is_empty() and f - int(log[-1][0]) < 45 and String(log[-1][1]) != c: fast.append("%s then %s in %.2f s" % [log[-1][1], c, (f - int(log[-1][0])) / 60.0])
	log.append([f, c, a, main.survival.health])
func kit() -> void:
	var inv = main.inventory; inv.clear()
	inv.slots[0] = Items.mk_stack(id_of(weapon), 1); inv.slots[1] = Items.mk_stack(id_of("Bread"), 24)
	if foe == "warden": inv.slots[3] = Items.mk_stack(Blocks.COBBLE, 64); inv.slots[4] = Items.mk_stack(Blocks.COBBLE, 64)
	var am: String = {"Bow": "Arrow", "Sidearm": "Rounds", "Repeater": "Rounds", "Scattergun": "Shells"}.get(weapon, "")
	if am != "": for i in range(9, 14): inv.slots[i] = Items.mk_stack(id_of(am), 64)
	if weapon == "Bow" or am != "": inv.slots[2] = Items.mk_stack(id_of("Iron Sword"), 1)
	var arm := OS.get_environment("ARM")
	if arm != "none":
		for i in 4: inv.armor[i] = Items.mk_stack(id_of(arm + " " + ["Helmet", "Chestplate", "Leggings", "Boots"][i]), 1)
	inv.changed(); main.interaction.select(0)
func ranged() -> bool: return weapon in ["Bow", "Sidearm", "Repeater", "Scattergun"]
func left() -> Array: return main.mobs.mobs.filter(func(m): return is_instance_valid(m) and m.hostile and m.alive())
func find(t: String):
	for m in main.mobs.mobs: if is_instance_valid(m) and m.type == t and m.alive(): return m
	return null
func play() -> void:
	game.play_world(game.create_world("Ring", OS.get_environment("WORLD") if OS.get_environment("WORLD") != "" else "4242", "survival", {"difficulty": OS.get_environment("DIFF"), "keep_inventory": true}))
	await until(func(): return game.state == game.State.PLAYING, 90.0); main.mobs.spawning = false; p = main.player
func ring() -> void:
	var o := Vector3i(floori(p.position.x), 100, floori(p.position.z)); var R := 24 if foe == "thornback" else 14
	await stand(Vector3(o) + Vector3(.5, 3, .5))
	for x in range(-R, R + 1):
		for z in range(-R, R + 1):
			main.world.set_block(o.x + x, 99, o.z + z, Blocks.STONE)
			var post := foe == "thornback" and absi(x) == 10 and absi(z) == 10
			if absi(x) == R or absi(z) == R or post:
				for y in 4: main.world.set_block(o.x + x, 100 + y, o.z + z, Blocks.STONE)
			else:
				for y in 8: if main.world.get_block(o.x + x, 100 + y, o.z + z) != 0: main.world.set_block(o.x + x, 100 + y, o.z + z, 0)
	home = Vector3(o) + Vector3(.5, .05, .5)
var tides := []; var downs := 0; var wide := 0; var balls := {}
## the middle of the widest floor you can walk to from here, within 45 blocks
func widest() -> Vector3:
	var w = main.world; var a := Vector3i(floori(p.position.x), floori(p.position.y + .1), floori(p.position.z)); var seen := {Vector2i(a.x, a.z): a.y}; var q := [a]; var i := 0
	while i < q.size():
		var c: Vector3i = q[i]; i += 1
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var k: Vector2i = Vector2i(c.x, c.z) + o
			if seen.has(k) or absi(k.x - a.x) > 45 or absi(k.y - a.z) > 45: continue
			for y in [c.y, c.y + 1, c.y - 1, c.y - 2]:
				if Blocks.solid[w.get_block(k.x, y - 1, k.y)] == 1 and w.get_block(k.x, y, k.y) != Blocks.LAVA and Blocks.solid[w.get_block(k.x, y, k.y)] == 0 and Blocks.solid[w.get_block(k.x, y + 1, k.y)] == 0: seen[k] = y; q.append(Vector3i(k.x, y, k.y)); break
	var best := 0; var out: Vector3 = p.position
	for c in q:
		var n := 0
		for x in range(-9, 10, 3):
			for z in range(-9, 10, 3): if seen.has(Vector2i(c.x + x, c.z + z)): n += 1
		if n > best: best = n; out = Vector3(c) + Vector3(.5, .05, .5)
	wide = best; print("  floor you can walk to: %d, widest spot %d of 49" % [q.size(), best]); return out
var turn := 1.0
## brings you before the foe, fresh and fed; false: it could not
func begin() -> bool:
	b = null; todo = []; used = 0; wet_t = 0.0; hold = 0.0
	if foe == "warden":
		h = main.world.gen.structures.hollows.nearest(0, 0, 4000.0); top = int(h.y0) - 1; home = Vector3(h.x + .5, int(h.y0) + .1, h.z + .5); await stand(home + Vector3(4, 0, 0).rotated(Vector3.UP, randf() * TAU))
	elif foe == "tyrant" or foe == "wyrm":
		var to := "ember" if foe == "tyrant" else "sky"
		if main.dims.dim != to: main.dims.travel(to); await until(func(): return not main.dims.traveling and game.state == game.State.PLAYING, 60.0); main.mobs.spawning = false; await ticks(60)
		if home == Vector3.ZERO:
			home = p.position; await stand(home)
			if foe == "tyrant" and OS.get_environment("LEDGE") != "1": home = widest(); await stand(home)
		await stand(home)
	else:
		if home == Vector3.ZERO: await ring()
		await stand(home)
	for m in main.mobs.mobs.duplicate(): if not (foe == "wyrm" and m.type == "wyrm"): main.mobs.remove(m)
	kit(); main.survival.health = 20.0; main.survival.hunger = 20.0; main.survival.exhaustion = 0.0; main.survival._fire_t = 0.0; main.survival.air = 10.0
	p.flying = false; p.vel = Vector3.ZERO; p.kb = Vector3.ZERO; p.pitch = 0.0; await ticks(10)
	if foe == "thornback": b = main.dims.spawn_boss("thornback", home + Vector3(12, 0, 0).rotated(Vector3.UP, randf() * TAU))
	elif foe == "warden": await until(func(): return main.hollows.fighting(), 20.0); b = find("warden")
	elif foe == "tyrant":
		for i in 14:
			var keep = main.inventory.slots[5]; main.inventory.slots[5] = Items.mk_stack(int(Data.item_ids.EMBER_EFFIGY), 1); main.interaction.select(5); main.dims.use_item(main.interaction, main.inventory.slots[5]); await ticks(3); main.inventory.slots[5] = keep; main.interaction.select(0); b = find("tyrant")
			if b != null: break
			await stand(p.position + Vector3(20, 0, 9)); p.flying = false; await ticks(60)
		home = p.position; print("  he woke %.0f blocks off, %d steps of floor round you" % [Vector2(b.body.pos.x - p.position.x, b.body.pos.z - p.position.z).length() if b != null else 0.0, wide])
	elif foe == "wyrm": await until(func(): return find("wyrm") != null, 20.0); b = find("wyrm")
	else:
		var a0 := randf() * TAU; var ks := foe.split("+")
		for i in ks.size(): b = main.mobs.spawn(ks[i], home + Vector3(sin(a0 + i * TAU / 6.0), 0, cos(a0 + i * TAU / 6.0)) * 11.0)
	if b != null: bpos = b.body.pos
	return b != null
func run(t: SceneTree) -> void:
	tree = t; game = t.root.get_node("Game"); var st = t.root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 4)
	foe = OS.get_environment("FOE"); weapon = OS.get_environment("WEAPON"); read = OS.get_environment("READ") != "0"; var diff := OS.get_environment("DIFF"); var n := int(OS.get_environment("N"))
	main = load("res://main.tscn").instantiate(); t.root.add_child(main); await ticks(3); await play(); Events.on("player_hurt", _hurt)
	var tag := "%s | %s, %s armour, %s, %s" % [foe, weapon, OS.get_environment("ARM"), diff, "heeds" if read else "stands"]; var won := 0; var hps := []; var secs := []; var all := {}; var lost := []
	for i in n:
		seed(int(OS.get_environment("SEED")) * 100 + i)
		REACT = randf_range(.2, .4); phase = randf() * 5.0; wob = Vector2.ZERO
		if i > 0 and (foe in ["warden", "wyrm"] or (foe == "tyrant" and main.survival.dead)):
			game.quit_to_menu(); await ticks(5); home = Vector3.ZERO; await play()
		elif main.survival.dead: main.survival.respawn(); await ticks(30); game.set_state(game.State.PLAYING)
		if not await begin(): print("BOSS %s: no foe" % tag); break
		f = 0; blows = {}; log = []; fell = 0; moves = {}; shots = 0; helped = 0; was = ""; ate = 0; fast = []; balls = {}; tides = []; downs = 0; var low := 20.0; var hp0: float = b.hp; var start: Vector3 = p.position; var half := 0.0
		while f < 60 * 300:
			f += 1; var l := left(); low = minf(low, main.survival.health)
			if main.survival.dead or l.is_empty() or (foe in ["thornback", "warden", "tyrant", "wyrm"] and (not is_instance_valid(b) or not b.alive())): break
			step(l, 1.0 / 60.0); await tree.physics_frame
		for k in KEYS: key(k, false)
		var s := f / 60.0; secs.append(s); var res := "WON"
		if main.survival.dead: res = "died"; lost.append(s)
		elif f >= 60 * 300: res = "not over"
		else: won += 1; hps.append(main.survival.health)
		var sum := []
		for c in blows: sum.append("%d× %s %.1f (%.1f)" % [blows[c][0], c, blows[c][1], blows[c][2]])
		print("  tides called at %s, brought down %d" % [tides, downs])
		print("  fight %d: %s in %.0f s, health %.1f (lowest %.1f), foe %.0f of %.0f, bread %d, shots %d, blocks %d, lifted %d, bolts at you %d | %s | moves %s%s" % [i, res, s, main.survival.health, low, b.hp if is_instance_valid(b) else 0.0, hp0, 24 - main.inventory.count(id_of("Bread")), shots, used, helped, balls.size(), "; ".join(sum), moves, (" | QUICK " + "; ".join(fast.slice(0, 6))) if not fast.is_empty() else ""])
		if res == "died": print("      the end: ", log.slice(-6).map(func(e): return "%.1f s %s -%.1f, left %.1f" % [e[0] / 60.0, e[1], e[2], e[3]]))
	var mean := func(a: Array) -> float: return a.reduce(func(x, v): return x + v, 0.0) / maxf(1.0, a.size())
	print("BOSS %s: won %d of %d, health left %.1f, %.0f s a fight" % [tag, won, n, mean.call(hps), mean.call(secs)]); tree.quit()
## is there ground to walk on that way?
func ok(d: Vector2) -> bool:
	for k in [0.8, 1.6]:
		var x := floori(p.position.x + d.x * k); var z := floori(p.position.z + d.y * k); var y := floori(p.position.y + .1); var g := false
		for j in range(1, 5):
			var id: int = main.world.get_block(x, y - j, z)
			if id == Blocks.LAVA: return false
			if Blocks.solid[id] == 1: g = true; break
		if main.world.get_block(x, y, z) == Blocks.LAVA or not g: return false
	return true
func go(d: Vector2, run: bool, jump := false) -> void:
	if d.length() < .1: for k in ["move_forward", "move_back", "move_left", "move_right", "sprint"]: key(k, false)
	if d.length() >= .1:
		d = d.normalized()
		if foe in ["tyrant", "wyrm"]:
			for a in [0.0, .8, -.8, 1.6, -1.6, 2.4, -2.4, 3.14]:
				if ok(d.rotated(a * turn)): d = d.rotated(a * turn); turn = turn if a >= 0.0 else -turn; break
		var fw: float = d.dot(Vector2(-sin(p.yaw), -cos(p.yaw))); var rt: float = d.dot(Vector2(cos(p.yaw), -sin(p.yaw)))
		key("move_forward", fw > .38); key("move_back", fw < -.38); key("move_right", rt > .38); key("move_left", rt < -.38); key("sprint", run and fw > .38)
		var c := Vector3i(floori(p.position.x + d.x * .8), floori(p.position.y + .1), floori(p.position.z + d.y * .8))
		if Blocks.solid[main.world.get_block(c.x, c.y, c.z)] == 1 and Blocks.solid[main.world.get_block(c.x, c.y + 1, c.z)] == 0: jump = true
	key("jump", jump)
func look(at: Vector3, dt: float) -> float:
	wob = wob.lerp(Vector2(randf() - .5, randf() - .5) * 1.2, dt * 3.0)
	var d: Vector3 = at + Vector3(wob.x, wob.y, wob.x) * .4 - p.eye_position(); var y := atan2(-d.x, -d.z); var q := atan2(d.y, Vector2(d.x, d.z).length())
	p.yaw += clampf(wrapf(y - p.yaw, -PI, PI), -7.0 * dt, 7.0 * dt); p.pitch += clampf(q - p.pitch, -5.0 * dt, 5.0 * dt)
	return absf(wrapf(y - p.yaw, -PI, PI)) + absf(q - p.pitch)
func face(d: Vector2, dt: float) -> void:
	p.yaw += clampf(wrapf(atan2(-d.x, -d.y) - p.yaw, -PI, PI), -9.0 * dt, 9.0 * dt)
func step(l: Array, dt: float) -> void:
	var t = null; var bd := 1e9; var at := Vector3.ZERO
	for m in l:
		for bx in (m.hit_boxes() if m.type == "wyrm" else [m.body.aabb()]):
			var c: Vector3 = bx.get_center(); var e: Vector3 = p.eye_position(); var near: Vector3 = Vector3(clampf(e.x, bx.position.x, bx.end.x), clampf(e.y, bx.position.y, bx.end.y), clampf(e.z, bx.position.z, bx.end.z)); var d: float = near.distance_to(e)
			if m == b and l.size() > 1 and foe in ["tyrant", "warden"]: d += 2.5           # (what comes with it first)
			if d < bd: bd = d; t = m; at = c
	if not is_instance_valid(b): b = t
	bv = bv.lerp((b.body.pos - bpos) / dt, .2); bpos = b.body.pos
	var mode: String = b.mode if foe in ["thornback", "warden", "knight"] else (b.boss_state if foe in ["tyrant", "wyrm"] else ""); var mt: float = b.mode_t if "mode_t" in b else 0.0
	for a in main.mobs.arrows: if "kind" in a: balls[a.get_instance_id()] = 1
	if foe == "warden" and main.hollows.stage > tides.size(): tides.append(snappedf(f / 60.0, .1))
	if mode != was: was = mode; downs += 1 if mode == "down" else 0; moves[mode] = int(moves.get(mode, 0)) + 1
	var to := Vector2(t.body.pos.x - p.position.x, t.body.pos.z - p.position.z); var d := to.length(); var n := to.normalized() if d > .01 else Vector2.RIGHT; var g := Vector2.ZERO; var run := false; var jump := false; var danger := false
	if OS.get_environment("TRACE") == "1" and f % 60 == 0: print("  %3d s hp %.0f hun %.0f foe %.0f %s at %.1f,%.1f up | near %s %.1f | you %s | l %d eating %.1f keys %s" % [f / 60, main.survival.health, main.survival.hunger, b.hp, mode, Vector2(b.body.pos.x - p.position.x, b.body.pos.z - p.position.z).length(), b.body.pos.y - p.position.y, t.type, bd, Vector3i(p.position), l.size(), main.interaction.eating, KEYS.filter(func(k): return Input.is_action_pressed(k))])
	if foe == "wyrm" and mode == "dive" and weapon == "Bow": at = b.body.pos + Vector3(0, .8, 0); t = b
	var want := 2.3 if not ranged() else 9.0
	if not ranged(): g = n if d > want else (-n if d < 1.5 else Vector2.ZERO); run = d > 5.0
	else: g = -n if d < want - 2.0 else (n if d > want + 8.0 and foe != "wyrm" else Vector2.ZERO)
	var hm := Vector2(home.x - p.position.x, home.z - p.position.z)
	match foe:
		"thornback":
			if read:
				if mode == "gore_down" and mt > REACT: g = -n; danger = true
				elif mode == "charge" and mt > REACT: g = Vector2(-b.charge_dir.y, b.charge_dir.x); danger = true
				elif mode == "stamp_up" and mt > REACT: g = n if d < 4.5 else -n; danger = d >= 4.5
				elif not b.ring.is_empty() and b.on_ring(p.position): g = n if d < 4.5 else -n
				elif mode in ["paw", "charge", "gore"]: g = Vector2.ZERO
		"warden":
			jump = _hall(dt, mode, mt, n, d); g = _hallgo; danger = _halldanger
		"tyrant":
			if read and mode in ["slam_up", "slam_down"]: g = -n if d > .3 else Vector2(1, 0); run = true; danger = true; face(g, dt)
			elif read:
				var bolt = null
				for a in main.mobs.arrows: if "kind" in a and a.kind == "fire" and a.pos.distance_to(p.position) < 11.0 and Vector3(a.vel).dot(p.position + Vector3(0, 1, 0) - a.pos) > 0.0: bolt = a
				if bolt != null:                         # out of the fireball's way
					var bvv := Vector2(bolt.vel.x, bolt.vel.z).normalized(); var off: Vector2 = Vector2(p.position.x - bolt.pos.x, p.position.z - bolt.pos.z); var sd := Vector2(-bvv.y, bvv.x); g = sd if off.dot(sd) >= 0.0 else -sd
				elif ranged(): g = Vector2(-n.y, n.x) * (1.0 if fmod(f / 60.0 + phase, 5.0) < 2.5 else -1.0) if d > 5.0 else -n
		"wyrm":
			var hd := Vector3(b.body.pos.x, b.body.pos.y + .8, b.body.pos.z)
			if hm.length() > 5.0: g = hm; run = false
			else: g = Vector2.ZERO
			if read and mode == "dive" and hd.distance_to(p.eye_position()) < (7.5 if weapon == "Bow" and float(b.get("wary")) <= 0.0 else 11.0): g = Vector2(-bv.z, bv.x) if hm.dot(Vector2(-bv.z, bv.x)) >= 0.0 else Vector2(bv.z, -bv.x); run = true; danger = true; face(g, dt)
			elif read and mode != "dive" and hm.length() <= 5.0: g = Vector2(sin(f / 70.0), cos(f / 70.0))
		"knight":
			if read and mode in ["cleave_up", "cleave"] and mt > .2: g = -n; danger = true
			elif read and mode in ["guard", "rush"] and mt > REACT: g = Vector2(-n.y, n.x); danger = true
	var hun: float = main.survival.hunger; var eat: bool = not danger and (main.interaction.eating >= 0.0 or ((hun <= 14.0 or (main.survival.health < 17.0 and hun < 18.0)) and (bd > 5.0 or foe in ["tyrant", "wyrm"] or mode in ["winded", "back_off", "reel", "slam"])))
	if eat:
		main.interaction.select(1); key("attack", false); key("use", true); go(g if ranged() else -n, false, jump); return
	if foe == "wyrm" and mode == "down": g = n if bd > 2.2 else Vector2.ZERO; run = bd > 5.0; danger = false
	var close: bool = ranged() and (t != b or mode == "down") and bd < 4.5       # a sword for what comes close
	main.interaction.select(2 if close else 0)
	if close: key("use", false); look(at, dt); key("attack", bd < 3.6); go(g, run, jump); return
	if weapon != "Bow": key("use", false)
	var err := 9.0
	if not (danger and foe in ["tyrant", "wyrm"]):
		var aim := at
		if weapon == "Bow": var tm: float = at.distance_to(p.eye_position()) / 34.0; aim += (bv * tm if t == b else Vector3.ZERO) + Vector3(0, 10.0 * tm * tm, 0)
		err = look(aim, dt)
	clickt -= dt
	if weapon == "Bow":
		var full: bool = main.weapons.draw >= 1.0
		if danger and foe in ["tyrant", "wyrm"]: pass
		elif full and err < .09: key("use", false); shots += 1
		else: key("use", true)
	elif ranged():
		var fire := err < .2 and bd < 60.0
		key("attack", fire)
		if fire and weapon != "Repeater" and clickt <= 0.0: main.weapons._trigger = true; clickt = .25; shots += 1
	else: key("attack", bd < 4.8)
	go(g, run, jump)
var _hallgo := Vector2.ZERO; var _halldanger := false
## the Warden's hall: keep a floor of your own over the water, wait on it, step out from under the lantern
func _hall(dt: float, mode: String, mt: float, n: Vector2, d: float) -> bool:
	var hm = main.hollows; var y0 := int(h.y0); var pm: Vector2 = Vector2(home.x - p.position.x, home.z - p.position.z); _hallgo = Vector2.ZERO; _halldanger = false; var wet: bool = hm.tide.wet(p.position); var jump := false
	var want: int = y0 - 1 + (3 * hm.stage + 1 if hm.stage > 0 else 0); bt -= dt
	if read and want > top: top = want; todo = []
	if read and top >= y0 and bt <= 0.0:                      # three blocks a second, from the middle outwards, out of your own pack
		var best := Vector3i.ZERO; var bs := 1e9; var need := false
		for y in range(y0, top + 1):
			for x in range(-2, 3):
				for z in range(-2, 3):
					if y < top and (x != 0 or z != 0): continue
					var c := Vector3i(int(h.x) + x, y, int(h.z) + z); var s := Vector2(x, z).length() + (0.0 if y == top else -9.0 + y * .01)
					if Blocks.solid[main.world.get_block(c.x, c.y, c.z)] == 0 and s < bs and (Vector3(c) + Vector3(.5, .5, .5)).distance_to(p.eye_position()) < 5.0:
						var body := AABB(p.position - Vector3(.3, 0, .3), Vector3(.6, 1.8, .6))
						if body.intersects(AABB(Vector3(c), Vector3.ONE)): need = true; continue
						bs = s; best = c
		if bs < 1e8 and main.inventory.count(Blocks.COBBLE) > 0 and mode != "hold": main.world.set_block(best.x, best.y, best.z, Blocks.COBBLE); main.inventory.take(Blocks.COBBLE, 1); used += 1; bt = .33
	var up: bool = top >= y0 and p.position.y > top + .6
	if read and top >= y0 and not up:
		_hallgo = pm if pm.length() > .5 else Vector2.ZERO; jump = true; wet_t += dt
		if wet_t > 6.0 and pm.length() < 4.0 and mode != "hold": helped += 1; wet_t = 0.0; p.spawn_at(Vector3(home.x, top + 1.05, home.z))   # (counted: a person finds the way out of the water)
	else:
		wet_t = 0.0
		if not up:
			_hallgo = n if d > 2.6 else Vector2.ZERO
			if not read and wet: jump = p.position.y < b.body.pos.y + 1.0
			if read and mode == "swipe_up" and mt > REACT: _hallgo = -n; _halldanger = true
		elif mode in ["lunge_up", "smash_up"] and mt > .5 + REACT:
			var away := Vector2(p.position.x - b.aim.x, p.position.z - b.aim.z); _hallgo = pm if pm.length() > 1.0 else (away if away.length() > .1 else Vector2(-n.y, n.x)); _halldanger = true
		elif mode == "hang": _hallgo = n if d > 2.8 and pm.length() < 2.0 else Vector2.ZERO
		elif pm.length() > 1.6: _hallgo = pm
		elif pm.length() < 1.0: _hallgo = n
		if not b.wave.is_empty():
			var s: float = (Vector2(p.position.x, p.position.z) - b.wave.o).dot(b.wave.d) - float(b.wave.s)
			if s > 0.0 and s < 2.6: jump = true
	return jump
