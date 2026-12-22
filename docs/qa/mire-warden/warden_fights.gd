extends SceneTree
## Fights the real Mire Warden. SC = careful | careless | swim | niche. Damage is counted after armour; no healing between hits.
const DT := 1.0 / 60.0
var main; var p; var w; var sv; var hm; var h: Dictionary; var dmg := {}; var vh := 20.0; var used := 0
func key(a: String, on: bool) -> void:
	if on: Input.action_press(a)
	else: Input.action_release(a)
func at(u: float, v: float, y: float) -> Vector3:
	var d: Vector2i = h.dir; return Vector3(int(h.x) + d.x * u - d.y * v + 0.5, y, int(h.z) + d.y * u + d.x * v + 0.5)
func deck(y: int) -> int:
	var n := 0
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			if w.get_block(int(h.x) + dx, y, int(h.z) + dz) != Blocks.COBBLE and w.set_block(int(h.x) + dx, y, int(h.z) + dz, Blocks.COBBLE): n += 1
	used += n; return n
func holes(y: int) -> int:
	var n := 0
	for dx in range(-2, 3):
		for dz in range(-2, 3): if w.get_block(int(h.x) + dx, y, int(h.z) + dz) == 0: n += 1
	return n
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	if not MobManager.defs().has("warden"): MobManager.defs()["warden"] = {"w": 1.8, "h": 4.0, "hp": 420, "speed": 2.0, "hostile": true, "dmg": 6, "boss": true, "name": "The Mire Warden", "drops": []}
	var info = game.create_world("wd", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; w = main.world; sv = main.survival; hm = main.hollows
	h = w.gen.structures.hollows.nearest(0, 0, 4000.0); var sc := OS.get_environment("SC"); var y0 := int(h.y0); var mid := at(0, 0, y0)
	root.get_node("Events").on("player_hurt", func(d): dmg[String(d.cause)] = snappedf(float(dmg.get(String(d.cause), 0.0)) + float(d.amount), 0.1); vh -= float(d.amount))
	p.flying = true; var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000 and not (hm._loaded(h) and w.pending_jobs() == 0): p.position = mid + Vector3(0, 14, 0); p.vel = Vector3.ZERO; await physics_frame
	p.flying = false
	for i in 4: main.inventory.armor[i] = Items.mk_stack(154 + i, 1)
	main.inventory.changed(); p.spawn_at(mid); for i in 300:
		if hm.fighting(): break
		await physics_frame
	if not hm.fighting(): print("WD never woke"); quit(); return
	var b = hm._fight.boss; vh = 20.0; dmg.clear(); var el := 0.0; var cd := 0.0; var deaths := []; var last := ""; var modes := {}; var hits := 0; var hang_hits := 0; var stood := 0; var build_t := -1.0; var dead_air := 0.0; var hp_at := []
	print("WD %s armour %d hp %.0f" % [sc, main.inventory.armor_points(), b.hp])
	if sc == "niche":   # a hole in the mossy wall above the seal, three deep, two high
		b.hp = b.max_hp * 0.2; while hm.tide.level < 9: sv.health = 20.0; await physics_frame
		for u in [15, 16]: for y in [y0 + 10, y0 + 11]: var q := at(u, 6, y); w.set_block(floori(q.x), y, floori(q.z), 0)
		var u0 := 12
		while u0 < 16: var q := at(u0, 6, y0 + 10); if w.get_block(floori(q.x), y0 + 10, floori(q.z)) != 0: break
		else: u0 += 1
		for u in range(u0, u0 + 2): for y in [y0 + 10, y0 + 11]: var q := at(u, 6, y); w.set_block(floori(q.x), y, floori(q.z), 0)
		p.spawn_at(at(u0 + 1, 6, y0 + 10)); vh = 20.0; dmg.clear()
		for i in 60 * 60:
			sv.health = 20.0; sv.hunger = 20.0; el += DT
			if not is_instance_valid(b): break
			if b.mode != last: last = b.mode; modes[last] = int(modes.get(last, 0)) + 1
			await physics_frame
		print("WD niche: 60 s in it, damage %s, moves %s, player %.1f above the water, %.1f from the middle, still fighting %s, warden %.1f away" % [dmg, modes, p.position.y - hm.tide.surface(), Vector2(p.position.x - mid.x, p.position.z - mid.z).length(), hm.fighting(), b.body.pos.distance_to(p.position) if is_instance_valid(b) else -1.0])
	else:
		var top := y0
		while el < 260.0 and is_instance_valid(b) and b.alive():
			el += DT; cd -= DT; sv.hunger = 20.0; sv.health = 20.0
			var m: String = b.mode
			if m != last: last = m; modes[m] = int(modes.get(m, 0)) + 1; if m in ["lunge_up", "swipe_up"]: stood += 1
			var to := Vector2(b.body.pos.x - p.position.x, b.body.pos.z - p.position.z); var d := to.length(); var n := to.normalized() if d > 0.01 else Vector2.RIGHT
			var wet: bool = hm.tide.wet(p.position); var go := Vector2.ZERO; var jump := false
			var pm := Vector2(mid.x - p.position.x, mid.z - p.position.z)
			if sc != "swim":   # a 5 x 5 deck one block over each tide, up 4 s after its warning
				var want: int = y0 + 3 * hm.stage
				if hm.stage > 0 and want != top and build_t < 0.0: build_t = 4.0
				if build_t >= 0.0:
					build_t -= DT
					if build_t < 0.0: top = want; deck(top); p.spawn_at(Vector3(mid.x, top + 1, mid.z))
				if top > y0 and build_t < 0.0:
					if holes(top) > 8 and m == "hang": deck(top)
					if wet or p.position.y < top: # fell: climbs back out over 2 s
						dead_air += DT; jump = true; go = pm.normalized()
						if dead_air > 2.0: dead_air = 0.0; deck(top); p.spawn_at(Vector3(mid.x, top + 1, mid.z))
					else: dead_air = 0.0
			var up: bool = top > y0 and p.position.y >= top + 0.5
			if sc == "swim" and hm.tide.surface() > y0 + 1.0: jump = true
			if sc == "careful":
				if m == "swipe_up" and b.mode_t > 0.35: go = -n
				elif m in ["lunge_up", "smash_up"]:
					if b.mode_t > 0.62 and up: # out from under it, along the side with room
						var away := Vector2(p.position.x - b.aim.x, p.position.z - b.aim.z); go = pm.normalized() if pm.length() > 1.0 else (away.normalized() if away.length() > 0.1 else Vector2(-n.y, n.x))
				elif m == "hang": go = n if d > 3.2 else Vector2.ZERO
				elif up and pm.length() < 1.2: go = n   # waits near an edge, so there is room behind
				elif not up and d > 2.8: go = n
				if not b.wave.is_empty():
					var s: float = (Vector2(p.position.x, p.position.z) - b.wave.o).dot(b.wave.d) - float(b.wave.s)
					if s > 0.0 and s < 2.6: jump = true
			else:
				if not up and d > 2.4: go = n
				elif up and d > 3.0 and pm.length() < 1.8: go = n
			if go.length() > 0.1: p.yaw = atan2(-go.x, -go.y)
			key("move_forward", go.length() > 0.1); key("jump", jump)
			var dy: float = clampf(p.position.y + 1.6, b.body.pos.y, b.body.pos.y + b.body.height) - (p.position.y + 1.6)
			if Vector2(maxf(0.0, d - 0.9), dy).length() <= 3.0 and cd <= 0.0:
				cd = 0.8; hits += 1; if m == "hang": hang_hits += 1
				main.mobs.hit(b, 6.0, p.position, false)
			if vh <= 0.0: deaths.append([snappedf(el, 0.1), "tide %d" % hm.stage]); vh = 20.0
			await physics_frame
			if not hm.fighting() and is_instance_valid(b) and b.alive(): print("WD the fight ended at %.1f s, player %.1f from middle, %.1f up" % [el, pm.length(), p.position.y - y0]); break
		key("move_forward", false); key("jump", false); var tot := 0.0
		for k in dmg: tot += dmg[k]
		print("WD %s: %s in %.1f s, total damage %.1f, would have died at %s, by %s, hits %d (%d while hanging), moves %s, blocks %d, least air now %.1f" % [sc, "WON" if not (is_instance_valid(b) and b.alive()) else "not beaten, hp %.0f" % b.hp, el, tot, deaths, dmg, hits, hang_hits, modes, used, sv.air])
	game.quit_to_menu(); await process_frame; game.delete_world(info.id); quit()
