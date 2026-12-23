extends SceneTree
## The Thornback on real ground, called with the horn. SC = plains | hill | forest | shore | swim | pole.
## The player walks a wide circle round it (swim: treads water 8 blocks out; pole: stands on a 9-high dirt pole) and
## strikes for 7 whenever it is within 3 blocks. Prints how it copes: its moves, stuck time, and what it did to you.
var main; var p; var sv; var w; var dmg := {}
func key(a: String, on: bool) -> void:
	if on: Input.action_press(a)
	else: Input.action_release(a)
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("rg", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; sv = main.survival; w = main.world; var g = w.gen; var sc := OS.get_environment("SC")
	var best := Vector2i.ZERO; var bs := -1e9; var o := Vector2i(int(p.position.x), int(p.position.z))
	for i in range(-40, 41): for j in range(-40, 41):
		var q := o + Vector2i(i * 14, j * 14); var h: int = g.surface_height(q.x, q.y); var lo := h; var hi := h; var wet := 0
		if h <= 47 and sc != "swim": continue
		for a in 12:
			var r := Vector2(cos(a * PI / 6), sin(a * PI / 6)); for k in [6, 12]:
				var hh: int = g.surface_height(q.x + int(r.x * k), q.y + int(r.y * k)); lo = mini(lo, hh); hi = maxi(hi, hh); if hh < 45: wet += 1
		var b: int = g.biome_at(q.x, q.y); var s := -0.01 * Vector2(i, j).length()
		match sc:
			"plains", "pole": s += (10.0 if b == 2 else 0.0) - (hi - lo) - wet * 5
			"hill": s += (hi - lo) - wet * 5 - (100 if hi - lo > 26 else 0)
			"forest": s += (30.0 if b == 3 else 0.0) - (hi - lo) - wet * 5
			"shore": s += 20.0 - absf(wet - 11) * 2 - (hi - lo) * 0.3
			"swim": s += 20.0 - absf(wet - 12) * 2 + (6.0 if h < 44 else -20.0)
		if s > bs: bs = s; best = q
	var gy: int = g.surface_height(best.x, best.y); var at := Vector3(best.x + 0.5, maxi(gy, 46) + 1.2, best.y + 0.5); p.flying = true; p.spawn_at(at + Vector3(0, 20, 0)); var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		p.position = at + Vector3(0, 20, 0); p.vel = Vector3.ZERO; sv.health = 20.0
		var m: Vector2i = w.meshed_around(p.position, 3); if m.x >= m.y and w.pending_jobs() == 0: break
		await physics_frame
	p.flying = false; p.spawn_at(at)
	if sc == "pole":
		for y in range(gy + 1, gy + 10): w.set_block(best.x, y, best.y, 3)
	for i in 60: sv.health = 20.0; await physics_frame
	root.get_node("Events").on("player_hurt", func(d): dmg[String(d.cause)] = snappedf(float(dmg.get(String(d.cause), 0.0)) + float(d.amount), 0.1))
	main.dims.bosses_beaten()["knight"] = true; main.inventory.add(int(root.get_node("Data").item_ids["BRAMBLE_HORN"]), 1); var tried := 0; var b = main.progression.use_horn(main.interaction)
	if b == null:   # no room: what the player would do, walk off a little and try again
		for a in 16:
			tried += 1; var r := Vector2(cos(a * 0.9), sin(a * 0.9)) * (8 + a * 2); var x := best.x + int(r.x); var z := best.y + int(r.y)
			p.spawn_at(Vector3(x + 0.5, maxi(g.surface_height(x, z), 46) + 1.2, z + 0.5)); for i in 30: await physics_frame
			b = main.progression.use_horn(main.interaction); if b != null: break
	if b == null: printerr("RG %s: THE HORN FOUND NO ROOM after %d places" % [sc, tried]); quit(); return
	if sc == "pole": p.spawn_at(Vector3(best.x + 0.5, gy + 10.1, best.y + 0.5))
	if sc == "swim": p.spawn_at(at)
	dmg.clear(); var modes := {}; var last := ""; var stuck := 0.0; var worst := 0.0; var cur := 0.0; var wetb := 0.0; var swing := 0.0; var el := 0.0; var hits := 0; var far := 0.0; var walls := 0; var c0: Vector3 = b.body.pos; var ylo: float = c0.y; var yhi: float = c0.y; var quiet := 0.0; var wq := 0.0; var ld := 0.0
	while el < 75.0 and is_instance_valid(b) and b.alive():
		el += 1.0 / 60; swing -= 1.0 / 60; sv.health = 20.0; sv.hunger = 20.0; sv.air = 10.0
		var d := Vector2(b.body.pos.x - p.position.x, b.body.pos.z - p.position.z); var dist := d.length()
		if b.mode != last: last = b.mode; modes[last] = int(modes.get(last, 0)) + 1
		if b.mode == "walk" and dist > 3.4 and b.hspeed < 0.4: cur += 1.0 / 60; stuck += 1.0 / 60; worst = maxf(worst, cur)
		else: cur = 0.0
		var tot := 0.0; for k in dmg: tot += dmg[k]
		if tot > ld: ld = tot; quiet = 0.0
		quiet += 1.0 / 60; wq = maxf(wq, quiet); far = maxf(far, dist); ylo = minf(ylo, b.body.pos.y); yhi = maxf(yhi, b.body.pos.y)
		if b.body.in_liquid: wetb += 1.0 / 60
		if dist < 3.0 and absf(b.body.pos.y - p.position.y) < 3.0 and swing <= 0.0: swing = 0.6; hits += 1; main.mobs.hit(b, 7.0, p.position, false)
		if sc in ["swim"]: key("jump", true); key("move_forward", false)
		elif sc == "pole": pass
		else:   # a circle about 7 blocks out: turn along it, in when too far, out when too near
			var side := Vector2(-d.y, d.x).normalized(); var go := (side + d.normalized() * clampf((dist - 5.0) * 0.4, -1.0, 1.0)).normalized()
			p.yaw = atan2(-go.x, -go.y); key("move_forward", true); key("jump", Vector2(p.vel.x, p.vel.z).length() < 1.5 or p.in_water)
		await physics_frame
	printerr("RG %s hp at end %.0f, rests %d" % [sc, b.hp if is_instance_valid(b) else 0.0, int(modes.get("rest", 0))]); key("move_forward", false); key("jump", false); var ok: bool = is_instance_valid(b) and b.alive()
	printerr("RG %s at %s ground %d biome %d, horn tries %d: %s in %.0f s, %d blows, moves %s, stuck %.1f s (longest %.1f), in water %.1f s, height %.0f to %.0f, farthest %.0f, it hurt you %s, longest quiet %.0f s" % [sc, best, gy, g.biome_at(best.x, best.y), tried, "STILL UP with %.0f hp" % b.hp if ok else "beaten", el, hits, modes, stuck, worst, wetb, ylo, yhi, far, dmg, wq])
	quit()
