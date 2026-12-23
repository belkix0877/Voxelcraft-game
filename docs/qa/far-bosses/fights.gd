extends SceneTree
## Real fights with the Cinder Tyrant / Void Wyrm, through the player's own aim, weapons and movement.
## BOSS=tyrant|wyrm  W=weapon item key  ARM=first armour id  STYLE=still|dodge|cave  DIFF
const DT := 1.0 / 60.0
var main; var p; var w; var sv; var D; var dmg := {}; var vh := 20.0; var hurt_log := []
func key(a: String, on: bool) -> void:
	if on: Input.action_press(a)
	else: Input.action_release(a)
func aim(t: Vector3) -> void:
	var d: Vector3 = (t - p.eye_position()).normalized(); p.yaw = atan2(-d.x, -d.z); p.pitch = asin(clampf(d.y, -1, 1))
func click(a: String) -> void:
	var e := InputEventAction.new(); e.action = a; e.pressed = true; main.weapons._unhandled_input(e) if main.get("weapons") != null else null
func settle(at: Vector3) -> void:
	var t0 := Time.get_ticks_msec(); await physics_frame
	while Time.get_ticks_msec() - t0 < 15000 and not (_near(at) and Time.get_ticks_msec() - t0 > 3000): p.spawn_at(at); sv.health = 20.0; await physics_frame
func _near(at: Vector3) -> bool:
	for x in [-32, -16, 0, 16, 32]: for z in [-32, -16, 0, 16, 32]:
		if not w.is_ready_at(floori(at.x) + x, floori(at.z) + z): return false
	return true
func _initialize() -> void:
	await process_frame
	D = root.get_node("Data"); var game = root.get_node("Game"); root.get_node("Settings").set_value("render_distance", 4); var T0 := Time.get_ticks_msec(); main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var boss := OS.get_environment("BOSS"); var wp := OS.get_environment("W"); var style := OS.get_environment("STYLE")
	var info = game.create_world("ty", OS.get_environment("SEED") if OS.get_environment("SEED") != "" else "4242", "survival", {"difficulty": OS.get_environment("DIFF")}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	p = main.player; w = main.world; sv = main.survival
	main.dims.travel("ember" if boss == "tyrant" else "sky"); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; sv.health = 20.0; await settle(p.position)
	var base: Vector3 = p.position; var ix = main.interaction
	if boss == "tyrant" and not style.begins_with("cave"):   # a flat basalt floor, 49 wide, 14 high
		var c := Vector3i(floori(base.x), 110, floori(base.z))
		for x in range(-24, 25): for z in range(-24, 25):
			for y in range(-1, 14): w.set_block(c.x + x, c.y + y, c.z + z, Blocks.STONE if y < 0 or absi(x) == 24 or absi(z) == 24 else Blocks.AIR)
		base = Vector3(c) + Vector3(0.5, 0, 0.5); p.spawn_at(base); await settle(base)
	elif boss == "wyrm" and style != "natural":
		p.spawn_at(Vector3(6.5, 100, 6.5)); var sy: int = w.gen.surface_height(6, 6); base = Vector3(6.5, sy + 1, 6.5); p.spawn_at(base); await settle(base)
	printerr("TY %d ms base %s ground %d" % [Time.get_ticks_msec() - T0, base, w.get_block(floori(base.x), floori(base.y) - 1, floori(base.z))])
	for i in 9: main.inventory.slots[i] = null
	main.inventory.slots[0] = Items.mk_stack(int(D.item_ids[wp]) if D.item_ids.has(wp) else {"IRONSWORD":121,"DIAMONDSWORD":125}[wp], 1); main.inventory.slots[1] = null
	var gun := wp in ["REPEATER", "SIDEARM", "SCATTERGUN"]
	if gun: for i in range(9, 14): main.inventory.slots[i] = Items.mk_stack(int(D.item_ids["SHELLS" if wp == "SCATTERGUN" else "ROUNDS"]), 64)
	if wp == "BOW": for i in range(9, 14): main.inventory.slots[i] = Items.mk_stack(int(D.item_ids["ARROW"]), 64)
	for i in 4: main.inventory.armor[i] = Items.mk_stack(int(OS.get_environment("ARM")) + i, 1)
	main.inventory.changed(); ix.selected = 0
	var ammo0: int = main.inventory.count(int(D.item_ids["ARROW"])) if wp == "BOW" else 320
	root.get_node("Events").on("player_hurt", func(d): dmg[String(d.cause)] = snappedf(float(dmg.get(String(d.cause), 0.0)) + float(d.amount), 0.1); vh -= float(d.amount))
	var b = null; aim(base + Vector3(0, 1.6, -8))
	if boss == "tyrant":
		main.inventory.slots[2] = Items.mk_stack(int(D.item_ids["EMBER_EFFIGY"]), 1); ix.selected = 2; b = main.dims.use_effigy(ix); ix.selected = 0
	else:
		for i in 400:
			for m in main.mobs.mobs: if m.type == "wyrm": b = m
			if b != null: break
			await physics_frame
	if b == null: printerr("TY no boss"); quit(); return
	printerr("TY state %s playing %s dead %s ctx %s held %s bow %s mana %s" % [game.state, game.is_playing(), sv.dead, main.mobs.ctx.can_target, ix.held_id(), main.weapons.holding_bow(), Time.get_ticks_msec() - T0]); dmg.clear(); vh = 20.0; var el := 0.0; var deaths := []; var hold := 0.0; var slams := 0; var shit := 0; var last := ""; var kills := 0; var near := 999.0; var reachable := 0.0; var falls := 0; var half := -1.0; var pv: Vector3 = b.body.pos; var vv := Vector3.ZERO; var imps_max := 0; var dists := []
	if style.begins_with("slam"):
		b.enraged = true; var n := 0; var land := []; var ran := []; var o := Vector3.ZERO; var prev := "idle"; b.slam_cd = 2.0; var ty := 0.0; var ft := 0.0
		while n < 10 and el < 200.0:
			el += DT; sv.health = 20.0; b.hp = 200.0; b.fire_cd = 99.0; b.sum_cd = 99.0; b.attack_cd = 99.0; b.slam_cd = minf(b.slam_cd, 2.5)
			var st: String = b.boss_state
			if st == "slam_up" and prev == "idle": o = p.position; vh = 20.0; dmg.clear()
			if st == "slam_down": ft += DT
			if st == "idle" and prev == "slam_down": n += 1; land.append(snappedf(Vector2(p.position.x - b.body.pos.x, p.position.z - b.body.pos.z).length(), 0.1)); ran.append(1 if dmg.size() > 0 else 0); ty = ft / n; o = p.position
			prev = st; var g := Vector2(p.position.x - b.body.pos.x, p.position.z - b.body.pos.z)
			var run: bool = (style == "slam_run" and st in ["slam_up", "slam_down"]) or (style == "slam_late" and st == "slam_down") or (style == "slam_through" and (st == "slam_down" or (st == "slam_up" and b.st < 0.7)))
			if run:
				if style == "slam_run": g = Vector2(1, 0) if o.x < base.x else Vector2(-1, 0)
				if style == "slam_through": g = Vector2(0, 1) if o.z < base.z else Vector2(0, -1)
				p.yaw = atan2(-g.x, -g.y); p.pitch = 0.0
			key("sprint", run); key("move_forward", run)
			if st == "idle" and prev == "idle" and not run and (p.position - base).length() > 14.0: p.spawn_at(base)
			await physics_frame
		printerr("TY SLAM %s: crushed %d of %d, distance when it lands %s, falls for %.2f s, %.0f health points a hit bare" % [style, ran.reduce(func(a, c): return a + c, 0), n, land, ty, 8.0]); quit(); return
	while el < (60.0 if style.begins_with("cave") else 150.0) and is_instance_valid(b) and b.alive():
		el += DT; sv.hunger = 17.0; sv.health = 20.0; sv.air = 10.0
		if half < 0 and b.hp < b.max_hp * 0.5: half = el
		vv = vv.lerp((b.body.pos - pv) / DT, 0.2); pv = b.body.pos
		# whom to hit: an imp close by first, else the boss (its nearest box)
		var tgt = b; var tp: Vector3 = b.body.pos + Vector3(0, b.body.height * 0.5, 0); var best := 999.0; var ic := 0
		for bx in b.hit_boxes():
			var q: Vector3 = bx.get_center(); var dd: float = q.distance_to(p.eye_position())
			if dd < best: best = dd; tp = q
		near = minf(near, best); if best < 5.0: reachable += DT
		for m in main.mobs.mobs:
			if m.type == "imp" and m.alive():
				ic += 1; var q: Vector3 = m.body.pos + Vector3(0, m.body.height * 0.5, 0)
				if q.distance_to(p.eye_position()) < 4.0: tgt = m; tp = q
		imps_max = maxi(imps_max, ic)
		if wp == "BOW": var tm: float = tp.distance_to(p.eye_position()) / 34.0; tp += (vv * tm if tgt == b else Vector3.ZERO) + Vector3(0, 10.0 * tm * tm, 0)
		var st: String = b.boss_state
		if st != last:
			if st in ["slam_up", "dive"]: slams += 1; hurt_log = [vh]
			last = st
		var fwd := false; var jump := false; var away := Vector2(p.position.x - b.body.pos.x, p.position.z - b.body.pos.z)
		key("sprint", false)
		if style == "dodge" and boss == "tyrant" and st in ["slam_up", "slam_down"]:
			var g := away.normalized() if away.length() > 0.2 else Vector2(1, 0); var home := Vector2(base.x - p.position.x, base.z - p.position.z)
			if home.length() > 12.0: g = home.normalized()
			p.yaw = atan2(-g.x, -g.y); p.pitch = 0.0; key("sprint", true); fwd = true; key("attack", false); key("use", false)
		else:
			aim(tp)
			if wp.ends_with("SWORD"):
				if boss == "tyrant" and away.length() > 1.6: fwd = true; key("sprint", away.length() > 2.5)
				key("attack", true)
			elif gun:
				key("attack", true); if wp != "REPEATER": main.weapons._trigger = true
				if wp == "REPEATER" and false: pass
			elif wp == "BOW":
				hold += DT; key("use", hold < 1.1); if hold > 1.15: hold = 0.0
			if style == "dodge" and not wp.ends_with("SWORD"):   # strafes
				key("move_left", fmod(el, 4.0) < 2.0); key("move_right", fmod(el, 4.0) >= 2.0)
		if boss == "wyrm" and b.boss_state != "dive" and Vector2(p.position.x - base.x, p.position.z - base.z).length() > 8.0:   # walks back to the middle
			key("move_left", false); key("move_right", false); p.yaw = atan2(-(base.x - p.position.x), -(base.z - p.position.z)); fwd = true
		key("move_forward", fwd); key("jump", jump)
		if p.position.y < base.y - 25.0: falls += 1; p.spawn_at(base)
		if vh <= 0.0: deaths.append([snappedf(el, 0.1), st]); vh = 20.0
		dists.append(best)
		if style == "cave" or style == "cavewalk":
			if fmod(el, 10.0) < DT: printerr("TY cave t %.0f hp %.0f boss %s %s you %s, imps %d, slams %d, damage %s" % [el, b.hp, Vector3i(b.body.pos), st, Vector3i(p.position), ic, slams, dmg])
			var bp: Vector3 = b.body.pos + Vector3(0, 1.7, 0); if w.get_block(floori(bp.x), floori(bp.y), floori(bp.z)) != 0: set_meta("inside", get_meta("inside", 0) + 1)
		await physics_frame
	for a in ["move_forward", "move_left", "move_right", "attack", "use", "sprint"]: key(a, false)
	var tot := 0.0; for k in dmg: tot += dmg[k]
	printerr("TY frames with the boss inside a block: %d" % get_meta("inside", 0)); dists.sort()
	printerr("TY %s %s %s arm %d %s: %s in %.1f s (half at %.1f), damage %.1f %s, bars emptied %s, big moves %d, nearest %.1f, median %.1f, within reach %.1f s, imps at most %d, fell off %d, ammo %d" % [boss, wp, style, main.inventory.armor_points(), OS.get_environment("DIFF"), "WON" if not (is_instance_valid(b) and b.alive()) else "NOT BEATEN hp %.0f" % b.hp, el, half, tot, dmg, deaths, slams, near, dists[dists.size() / 2], reachable, imps_max, falls, (ammo0 - main.inventory.count(int(D.item_ids["ARROW"]))) if wp == "BOW" else (320 - main.inventory.count(int(D.item_ids["ROUNDS"])) if gun else 0)])
	game.quit_to_menu(); await process_frame; game.delete_world(info.id); quit()
