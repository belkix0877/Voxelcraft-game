extends SceneTree
## storms, lightning and fire in a real world, faster than life. PART = long | village | save
var main; var game; var st; var p; var sv; var ev
func upto(f: Callable, s := 90.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: print("TIMEOUT"); return false
		await process_frame
	return true
func playing() -> bool: return game.state == game.State.PLAYING
func wait(sim: float, each := Callable()) -> void:         # seconds of the world
	var n := int(sim * 60)
	for i in n:
		await physics_frame
		if each.is_valid() and i % 60 == 0: each.call()
func force(stage: int, thunder: bool, secs: float) -> void:
	var s = main.weather.storm; s.thunder = thunder; s.enter(stage); s.thunder = thunder; s.timer = secs; s.length = secs
	if stage == 3: s.target = 1.0 if thunder else 0.7
func count(only := {}) -> Dictionary:        # leaves in the chunks that are there
	var out := {}
	for k in main.world.chunks:
		var c = main.world.chunks[k]
		if c == null or c.stage != 2 or c.blocks.is_empty(): continue
		if only.size() and not only.has(k): continue
		var n := 0; var b: PackedByteArray = c.blocks
		for id in range(1, 256):
			if load("res://items/items.gd").is_leaves(id): n += b.count(id)
		out[k] = n
	return out
func mb() -> float: return snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); ev = root.get_node("Events"); st.hold_saves = true
	st.apply_preset(OS.get_environment("PRESET")); st.set_value("render_distance", 6); st.set_value("far_terrain", "off")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("Storm", "4242", "survival", {"difficulty": "normal", "keep_inventory": true})); await upto(playing)
	p = main.player; sv = main.survival; Engine.max_physics_steps_per_frame = 40
	match OS.get_environment("PART"):
		"long": await long()
		"village": await village()
		"save": await saving()
		"parts": await parts()
		"look": await pictures()
		"fire": await fire()
	print("DONE"); quit()
func long() -> void:
	await wait(5.0); await upto(func() -> bool: return main.world.meshed_around(p.position, 5).x >= 100, 60)
	var before := count(); var total := 0
	for k in before: total += before[k]
	var hits := [0, 0, 0, {}]            # strikes near enough to see, of them lit something, on the player; causes
	ev.on("lightning_struck", func(d): hits[0] += 1; hits[1] += int(main.weather.fire.fires.size() > 0))
	ev.on("player_damage", func(d): hits[3][d.cause] = hits[3].get(d.cause, 0) + 1)
	force(3, true, 1200.0); main.weather.storm.rain = 1.0
	var most := [0, 0.0]; print("leaves about ", total, " in ", before.size(), " chunks, memory ", mb())
	main.set_process(false); main.mobs.spawning = false; main.mobs.clear(); var cost := 0; var worst := 0; var alight := 0; var trees := 0; var had := 0
	for m in 21:
		for i in 600:
			var t := Time.get_ticks_usec(); main.weather.update(0.1, true); t = Time.get_ticks_usec() - t
			var n: int = main.weather.fire.fires.size(); most[0] = maxi(most[0], n)
			if n > 0: cost += t; alight += 1; worst = maxi(worst, t)
			if n > had + 20: trees += 1
			had = n
			sv.health = 20.0
			if i % 10 == 0: await process_frame
		if m % 5 == 0 or m == 20: print("minute ", m + 1, " stage ", main.weather.storm.stage, " rain ", snappedf(main.weather.rain, .01), " strikes ", hits[0], " lit ", hits[1], " crowns ", trees, " memory ", mb(), " nodes ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print("a weather step while something burns: mean ", cost / maxi(alight, 1), " us, worst ", worst, " us; ", alight / 10, " s of fire")
	var after := count(before); var left := 0; var bare := 0
	for k in before: left += after.get(k, 0)
	print("leaves ", total, " -> ", left, " = ", snappedf(100.0 * (total - left) / total, 0.1), "% gone; most alight at once ", most[0], "; damage ", hits[3])
func village() -> void:
	p.spawn_at(Vector3(142.5, 52, -102.5)); await wait(3.0); await upto(func() -> bool: return main.world.meshed_around(p.position, 5).x >= 100, 90); await wait(4.0)
	var place := p.position as Vector3; main.time_of_day = 0.45; main.mobs.spawning = false
	for i in 8: 
		for t in ["cow", "sheep", "pig"]:
			var a := place + Vector3(randf_range(-22, 22), 0, randf_range(-22, 22)); a.y = 0.0
			for y in range(75, 40, -1):
				if Blocks_solid(floori(a.x), y, floori(a.z)): a.y = y + 1; break
			if main.world.get_block(floori(a.x), int(a.y), floori(a.z)) == 0: main.mobs.spawn(t, a)
	await wait(20.0)
	var cov = load("res://entities/cover.gd"); var log := {}
	var look := func(tag: String) -> void:
		var row := {"villagers": [0, 0, 0], "animals": [0, 0, 0]}
		for m in main.mobs.mobs:
			if not m.alive() or m.hostile: continue
			var k := "villagers" if String(m.type).begins_with("villager") else "animals"
			row[k][0] += 1; row[k][1] += int(cov.covered(main.world, m.body.pos)); row[k][2] += int(m.body.in_liquid)
			if tag.begins_with("storm") and not log.has(m): log[m] = m.body.pos
		print("  ", tag, " [all, under cover, in water] ", row, " gloom ", snappedf(main.weather.storm.gloom, .01), " rain ", snappedf(main.weather.rain, .01))
	look.call("fair"); await wait(20.0); look.call("fair")
	var died := [0]; ev.on("lightning_struck", func(d): died[0] += 1)
	var keep := func() -> void: sv.health = 20.0; main.time_of_day = 0.45
	force(1, true, 80.0)
	for i in 4: await wait(20.0, keep); look.call("gathering %d s" % (i * 20 + 20))
	force(2, true, 40.0); await wait(40.0, keep); look.call("light rain")
	force(3, true, 180.0)
	for i in 3: await wait(60.0, keep); look.call("storm %d min" % (i + 1))
	force(4, true, 60.0); await wait(60.0, keep); look.call("breaking"); force(0, false, 600.0); await wait(40.0, keep); look.call("fair again"); await wait(60.0, keep); look.call("fair again")
	print("strikes ", died[0])
func Blocks_solid(x: int, y: int, z: int) -> bool: return main.world.is_solid(x, y, z)
func saving() -> void:
	var id: String = game.world_info.id; await wait(2.0)
	for s in 5:
		force(s, true, 90.0); main.weather.storm.rain = [0.0, 0.0, 0.35, 1.0, 0.8][s]; main.weather.storm.gloom = [0.0, 0.5, 1.0, 1.0, 0.7][s]; await wait(2.0)
		var lit := false
		if s == 3:
			# leave in the middle of a fire
			var f = main.weather.fire; var at: Vector3 = p.position
			for dz in range(-30, 31):
				for dx in range(-30, 31):
					if lit: break
					var t: Vector3i = load("res://world/lightning.gd").top(main.world, floori(at.x) + dx, floori(at.z) + dz)
					if t.y > 0 and f.burns(main.world.get_block(t.x, t.y, t.z)) == "leaf": lit = f.touch(t)
			await wait(3.0); print("  alight as it's left: ", f.fires.size())
		if s == 4:
			var f = main.weather.fire; f.fires.clear(); f.light(Vector3i(p.position) + Vector3i(0, -1, 0)); f.visible = true; f._smoke.emitting = true; await wait(0.3)     # its smoke still hanging
		var a: Dictionary = main.weather.to_dict(); game.quit_to_menu(); await upto(func() -> bool: return game.state == game.State.MENU, 30)
		await create_timer(7.0).timeout
		for w in game.list_worlds():
			if w.id == id: game.play_world(w)
		await upto(playing); p = main.player; await process_frame
		print("stage ", s, " saved ", a, "\n        back ", main.weather.to_dict(), " wind ", snappedf(main.weather.storm.wind, .01), " fires ", main.weather.fire.fires.size())
	# sleeping through a storm
	force(3, true, 300.0); main.weather.storm.rain = 1.0; main.time_of_day = 0.9; game.time_of_day = 0.9; await wait(1.0)
	main.mobs.clear(); var bed := Vector3i(p.position) ; print("before sleep: hour ", snappedf(main.time_of_day, .01), " timer ", snappedf(main.weather.storm.timer, 1))
	for y in 4: main.world.set_block(bed.x, bed.y + y, bed.z, 0)
	ev.emit_event("sleep_requested", {"pos": bed}); await wait(5.0); print("after sleep: hour ", snappedf(main.time_of_day, .01), " stage ", main.weather.storm.stage, " timer ", snappedf(main.weather.storm.timer, 1), " rain ", snappedf(main.weather.rain, .01))

func leafy(reach: int, close := 0) -> Vector3i:        # the top of the nearest crown
	var best := Vector3i(0, -1, 0); var far := 1e9
	for dz in range(-reach, reach + 1, 2):
		for dx in range(-reach, reach + 1, 2):
			var t: Vector3i = load("res://world/lightning.gd").top(main.world, floori(p.position.x) + dx, floori(p.position.z) + dz); var d := Vector2(dx, dz).length()
			if t.y > 0 and d > close and d < far and main.weather.fire.burns(main.world.get_block(t.x, t.y, t.z)) == "leaf": best = t; far = d
	return best
func parts() -> void:
	await wait(5.0); await upto(func() -> bool: return main.world.meshed_around(p.position, 5).x >= 100, 60); main.set_process(false); main.mobs.spawning = false; main.mobs.clear()
	main.weather.storm.rain = 1.0; game.rain = 1.0; var f = main.weather.fire; var names := {"strike": [], "burn": [], "draw": [], "world": []}; var spread := []
	for k in 12:
		var at := leafy(70, 8 + k * 5); if at.y < 0: continue
		var t := Time.get_ticks_usec(); var ok: bool = f.touch(at); names.strike.append(Time.get_ticks_usec() - t); spread.append(f.fires.size())
		var tick := 0
		while f.fires.size() > 0 and tick < 2000:
			tick += 1
			for q in f.fires: f.fires[q].t += 1.0 / 60
			if tick % 30 == 0: t = Time.get_ticks_usec(); f._burn(); names.burn.append(Time.get_ticks_usec() - t)
			t = Time.get_ticks_usec(); f._draw(); names.draw.append(Time.get_ticks_usec() - t)
			if tick % 30 < 4: t = Time.get_ticks_usec(); main.world.update(p.position, 4.0); names.world.append(Time.get_ticks_usec() - t)
			if tick % 5 == 0: await process_frame
	print("leaves in each struck crown ", spread)
	for n in names:
		var a: Array = names[n]; a.sort(); print("  ", n, ": ", a.size(), " times, median ", a[a.size() / 2], " us, 95% ", a[int(a.size() * .95)], ", worst ", a[-1])
func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3: await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); print("  ", n, ": draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)); RenderingServer.render_loop_enabled = false
func face(at: Vector3) -> void:
	var to: Vector3 = at - p.eye_position(); p.yaw = atan2(-to.x, -to.z); p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
func pictures() -> void:
	await wait(3.0); await upto(func() -> bool: return main.world.meshed_around(p.position, 5).x >= 100, 90); main.mobs.spawning = false; main.mobs.clear(); main.ui.visible = false
	var w = main.weather; var s = w.storm; var crown := leafy(60, 14); var up := Vector3(crown) + Vector3(.5, -1, .5); print("crown ", crown, " me ", p.position)
	var hold := func(stage: int, rain: float, gloom: float, hour: float, through := 0.5) -> void:
		force(stage, true, 100.0); s.timer = 100.0 * (1.0 - through); s.rain = rain; s.target = rain; s.gloom = gloom; s.wind = s.blow(); w._thunder_t = 99.0; main.time_of_day = hour; game.time_of_day = hour
	hold.call(0, 0.0, 0.0, 0.42); face(up + Vector3(0, 6, 0)); await wait(1.0); hold.call(0, 0.0, 0.0, 0.42); await shot("a_fair")
	hold.call(1, 0.0, 0.55, 0.42); await wait(1.0); hold.call(1, 0.0, 0.55, 0.42); await shot("b_gathers")
	hold.call(3, 1.0, 1.0, 0.42); await wait(2.0); hold.call(3, 1.0, 1.0, 0.42); await shot("c_storm")
	w.lightning.strike(crown); w.flash = 1.0; await shot("d_strike"); w.lightning._left = 0.0; w.lightning._bolt.visible = false
	hold.call(3, 1.0, 1.0, 0.42); face(up); await wait(3.0); await shot("e_burns"); print("  alight ", w.fire.fires.size())
	await wait(9.0); hold.call(3, 1.0, 1.0, 0.42); await shot("f_later"); print("  alight ", w.fire.fires.size())
	await wait(14.0); hold.call(4, 0.25, 0.45, 0.31, 0.5); face(p.eye_position() + Vector3(-10, 4, 0)); await wait(1.0); hold.call(4, 0.25, 0.45, 0.31, 0.5); await shot("g_rainbow"); face(up); await shot("h_trunk")
	hold.call(3, 1.0, 1.0, 0.0); var two := leafy(60, 14); w.lightning.strike(two); w.lightning._left = 0.0; w.lightning._bolt.visible = false; face(Vector3(two)); await wait(3.5); hold.call(3, 1.0, 1.0, 0.0); await shot("i_night")

func clear_view(far: float, skip: Array) -> Array:       # [a crown's top, where to stand with nothing between]
	var L = load("res://world/lightning.gd"); var home: Vector3 = p.position
	for r in range(6, 80, 3):
		for a in 24:
			var t: Vector3i = L.top(main.world, floori(home.x + cos(a * TAU / 24) * r), floori(home.z + sin(a * TAU / 24) * r))
			if t.y < 0 or main.weather.fire.burns(main.world.get_block(t.x, t.y, t.z)) != "leaf" or skip.any(func(q): return Vector3(q).distance_to(Vector3(t)) < 14): continue
			for b in 16:
				var at := Vector3(t) + Vector3(cos(b * TAU / 16) * far, 0, sin(b * TAU / 16) * far); var g: Vector3i = L.top(main.world, floori(at.x), floori(at.z))
				if g.y < 0 or main.weather.fire.burns(main.world.get_block(g.x, g.y, g.z)) != "": continue
				var eye := Vector3(g) + Vector3(.5, 2.6, .5); var ok := true
				for low in [0.0, -4.0]:
					var to := Vector3(t) + Vector3(.5, low, .5) - eye
					for k in range(1, int((to.length() - 4.0) * 2)):
						var q := (eye + to.normalized() * k * 0.5).floor()
						if main.world.is_solid(int(q.x), int(q.y), int(q.z)): ok = false; break
				if ok: return [t, Vector3(g) + Vector3(.5, 1.02, .5)]
	return []
func near_leaves(c: Vector3i) -> int:
	var n := 0
	for y in range(-12, 6):
		for z in range(-7, 8):
			for x in range(-7, 8): n += int(main.weather.fire.burns(main.world.get_block(c.x + x, c.y + y, c.z + z)) == "leaf")
	return n
func fire() -> void:
	await wait(3.0); await upto(func() -> bool: return main.world.meshed_around(p.position, 5).x >= 100, 90); main.mobs.spawning = false; main.mobs.clear(); main.ui.visible = false
	var w = main.weather; var s = w.storm; var done := []; var cam := Camera3D.new(); root.add_child(cam); cam.fov = 60
	for hour in [0.42, 0.0]:
		var v := clear_view(15.0, done); if v.is_empty(): print("no view"); continue
		done.append(v[0]); p.position = v[1]; p.vel = Vector3.ZERO; var tag := "day" if hour > 0 else "night"
		var hold := func() -> void:
			force(3, true, 100.0); s.rain = 1.0; s.gloom = 1.0; s.wind = 0.85; w._thunder_t = 99.0; main.time_of_day = hour; game.time_of_day = hour
			cam.position = p.position + Vector3(0, 1.6, 0); cam.look_at(Vector3(v[0]) + Vector3(.5, -2.5, .5)); cam.current = true
		hold.call(); await wait(1.0); hold.call(); print(tag, " crown ", v[0], " leaves about it ", near_leaves(v[0]), " logs above its top? ", main.world.get_block(v[0].x, v[0].y - 1, v[0].z)); await shot(tag + "_0")
		w.lightning.strike(v[0]); w.lightning._left = 0.0; w.lightning._bolt.visible = false; print("  alight ", w.fire.fires.size())
		for t in [2.5, 3.0, 5.0, 14.0]:
			await wait(t); hold.call(); await shot("%s_%d" % [tag, done.size() * 0 + int(t * 10)]); print("  alight ", w.fire.fires.size(), " flames ", w.fire._flames.multimesh.visible_instance_count, " leaves left ", near_leaves(v[0]))
