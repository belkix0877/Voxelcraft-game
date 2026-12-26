extends RefCounted
## A fighter who can lose (docs/qa): walks, looks round at a person's pace, swings by holding the button, eats when hungry, and is hurt by the game's own rules.
## DIFF normal|hard, SET what to fight, N how often, DODGE 1: steps back from a raised blade
var tree: SceneTree; var game; var main; var hits := 0; var aim := Vector2.ZERO; var wob := Vector2.ZERO; var react := 0.0; var back_t := 0.0
const Y := 100
const KEYS := ["attack", "use", "move_forward", "move_back", "move_left", "move_right", "sprint", "jump"]
func key(k: String, on: bool) -> void:
	if on and not Input.is_action_pressed(k): Input.action_press(k)
	elif not on and Input.is_action_pressed(k): Input.action_release(k)
func ticks(n: int) -> void:
	for i in n: await tree.physics_frame
func _hurt(_d) -> void: hits += 1
func kit() -> void:
	var inv = main.inventory
	inv.clear()
	var poor := OS.get_environment("KIT") == "first"
	inv.slots[0] = Items.mk_stack(stone if poor else 121, 1); inv.slots[1] = Items.mk_stack(109, 16)
	if not poor:
		for i in 4: inv.armor[i] = Items.mk_stack(iron[i], 1)
	inv.changed(); main.interaction.select(0)
var iron := []
var webs := 0
var tells := 0
var snar := 0.0
var was_move := ""
func best_move(m) -> String:
	for r in m.rivals.out.values(): return r.move if is_instance_valid(r) else ""
	return ""
var after := 0.0
var stone := 0
func run(t: SceneTree) -> void:
	tree = t; game = t.root.get_node("Game"); var st = t.root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 3)
	var caught := OS.get_environment("CAUGHT") == "1"
	var diff := OS.get_environment("DIFF"); var dodge := OS.get_environment("DODGE") == "1"
	for k in ["Iron Helmet", "Iron Chestplate", "Iron Leggings", "Iron Boots"]:
		for i in range(1, 400):
			if Data.name_of(i) == k: iron.append(i)
	for i in range(1, 400):
		if Data.name_of(i) == "Stone Sword": stone = i
	if iron.size() != 4 or stone == 0: print("ARMOUR? ", iron); tree.quit(); return
	main = load("res://main.tscn").instantiate(); t.root.add_child(main); await ticks(3)
	game.play_world(game.create_world("Ring", "4242", "survival", {"difficulty": diff, "keep_inventory": true}))
	for i in 5000:
		if game.state == game.State.PLAYING: break
		await ticks(1)
	main.mobs.spawning = false; var p = main.player; var o := Vector3i(floori(p.position.x), Y, floori(p.position.z))
	for i in 3000:
		p.flying = true; p.spawn_at(Vector3(o) + Vector3(.5, 3, .5))
		if range(-1, 2).all(func(a): return range(-1, 2).all(func(b): return main.world.is_ready_at(o.x + a * 14, o.z + b * 14))): break
		await ticks(1)
	for x in range(-13, 14):
		for z in range(-13, 14):
			main.world.set_block(o.x + x, Y - 1, o.z + z, Blocks.STONE)
			if absi(x) == 13 or absi(z) == 13:
				for y in 4: main.world.set_block(o.x + x, Y + y, o.z + z, Blocks.STONE)
	if OS.get_environment("SET").begins_with("knight"):      # his hall: 17 by 17, five high, four pillars
		for x in range(-9, 10):
			for z in range(-9, 10):
				main.world.set_block(o.x + x, Y + 5, o.z + z, Blocks.STONE)
				if absi(x) == 9 or absi(z) == 9 or (absi(x) == 4 and absi(z) == 4):
					for y in 5: main.world.set_block(o.x + x, Y + y, o.z + z, 22 if absi(x) == 4 and absi(z) == 4 else Blocks.STONE)
	p.flying = false; Events.on("player_hurt", _hurt); seed(int(OS.get_environment("SEED")))
	for what in OS.get_environment("SET").split(","):
		var kinds: PackedStringArray = what.split("+"); var won := 0; var hp := []; var secs := []; var took := []; var slow := 0; var low := []
		for n in int(OS.get_environment("N")):
			for m in main.mobs.mobs.duplicate(): main.mobs.remove(m)
			main.rivals.out.clear()
			for k in KEYS: key(k, false)
			if main.survival.dead: main.survival.respawn()
			game.set_state(game.State.PLAYING); main.time_of_day = 0.0
			p.spawn_at(Vector3(o) + Vector3(.5, 0.05, .5)); p.vel = Vector3.ZERO; p.kb = Vector3.ZERO; p.pitch = 0.0; kit()
			main.survival.health = 20.0; main.survival.hunger = 20.0; main.survival.exhaustion = 0.0; main.survival._fire_t = 0.0
			await ticks(5)
			var foes := []; var a0 := randf() * TAU
			for i in kinds.size():
				var a := a0 + (TAU / 6.0) * i; var d := 2.6 if caught else (7.0 if kinds[0] == "knight" else 9.0)
				var at := Vector3(o) + Vector3(.5 + sin(a) * d, 0.05, .5 + cos(a) * d)
				var bits: PackedStringArray = kinds[i].split(":"); var m = null
				if bits.size() == 1:
					m = main.mobs.spawn(kinds[i], at)
				else:
					main.rivals.out.clear(); Game.world_info["rivals"] = []
					var r := {"id": 1, "type": bits[0], "name": "X", "epithet": "", "traits": Array(bits[2].split("/", false)), "rank": int(bits[1]), "kills": 1, "x": o.x, "z": o.z, "day": 1, "hp": 1.0, "seen": false}
					RivalManager.book().append(r); m = main.rivals.bring(r, at)
				if m == null: print("NO ", kinds[i]); tree.quit(); return
				foes.append(m)
			hits = 0; var f := 0; var least := 20.0
			while f < 60 * 120:
				f += 1
				var left: Array = main.mobs.mobs.filter(func(m): return is_instance_valid(m) and m.hostile and m.alive())
				least = minf(least, main.survival.health)
				if main.survival.dead or left.is_empty(): break
				if caught and f == 1: p.yaw = a0 if kinds.size() == 1 else a0 + TAU / 6.0
				if not caught or f > 60: step(left, 1.0 / 60.0, dodge)
				if p.snared > snar: webs += 1
				snar = p.snared
				if best_move(main) == "tell" and was_move != "tell": tells += 1
				was_move = best_move(main)
				await tree.physics_frame
			for k in KEYS: key(k, false)
			secs.append(f / 60.0); took.append(hits); low.append(least)
			if main.survival.dead: pass
			elif f >= 60 * 120: slow += 1
			else: won += 1; hp.append(main.survival.health)
		var mean := func(a: Array) -> float: return a.reduce(func(s, v): return s + v, 0.0) / maxf(1.0, a.size())
		print("RESULT " + OS.get_environment("KIT") + " %-6s %-24s won %d of %s%s, health left %.1f (worst %.0f), hurt %.1f times, %.0f s" % [diff, what + (" dodge" if dodge else "") + (" caught" if caught else ""), won, OS.get_environment("N"), ", %d not over in 2 min" % slow if slow > 0 else "", mean.call(hp), 0.0 if won < low.size() else low.min(), mean.call(took), mean.call(secs)])
	print("MOVES tells %d, webs that held %d" % [tells, webs])
	tree.quit()

func step(left: Array, dt: float, dodge: bool) -> void:
	var p = main.player; var best = null; var bd := 1e9
	for m in left:
		var d: float = m.body.pos.distance_to(p.position)
		if m.type == "knight": d += 4.0        # (his guards first)
		if d < bd: bd = d; best = m
	bd = Vector2(best.body.pos.x - p.position.x, best.body.pos.z - p.position.z).length()
	# a hand that isn't steady: the point it aims for wanders, and it turns no faster than a person does
	wob = wob.lerp(Vector2(randf() - .5, randf() - .5) * 1.2, dt * 3.0)
	var at: Vector3 = best.body.pos + Vector3(wob.x * .5, best.body.height * .6 + wob.y * .4, wob.x * .5) - p.eye_position()
	var yaw := atan2(-at.x, -at.z); var pitch := atan2(at.y, Vector2(at.x, at.z).length())
	p.yaw += clampf(wrapf(yaw - p.yaw, -PI, PI), -7.0 * dt, 7.0 * dt); p.pitch += clampf(pitch - p.pitch, -4.0 * dt, 4.0 * dt)
	var hungry: bool = main.survival.hunger <= 15.0 and bd > 6.0 or main.interaction.eating >= 0.0
	if hungry:
		main.interaction.select(1); key("attack", false); key("use", true); key("move_forward", false); key("sprint", false); key("move_back", true); return
	key("use", false); main.interaction.select(0); key("attack", bd < 5.0)
	# step back from the knight's raised blade, a fifth of a second after it goes up, and aside from his rush
	var danger := false
	if best.type == "knight" and dodge:
		danger = best.mode == "cleave_up" or best.mode == "cleave"
		var rush: bool = best.mode == "guard" or best.mode == "rush"
		react = react + dt if danger or rush else 0.0
		key("move_left", rush and react > 0.25); danger = danger and react > 0.2
	if best is Rival: after = 0.6 if best.move in ["tell", "charge", "volley", "leap"] else after - dt
	if dodge and best is Rival and after > 0.0:
		react += dt
		key("move_left", react > 0.25 and (best.move != "tell" or react > 0.5)); key("sprint", false); key("move_forward", false); key("move_back", false); return
	elif best is Rival: react = 0.0; key("move_left", false)
	key("move_back", danger or bd < 1.6); key("move_forward", not danger and bd > 2.4); key("sprint", not danger and bd > 5.0)
