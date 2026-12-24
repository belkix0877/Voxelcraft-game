extends SceneTree
## blizzards and dust storms in the real game. PART=walk (WHERE=snow|desert): out of the storm's land into the next; room: a hut with a door and a window; cost: with and without the driven flakes
var main; var game; var st; var p; var w; var we; const R := 6
func upto(f: Callable, s := 60.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: print("TIMEOUT"); return false
		await process_frame
	return true
func top(x: int, z: int) -> int:
	for y in range(200, 1, -1):
		var id: int = w.get_block(x, y, z)
		if id != 0 and (w.is_solid(x, y, z) or Blocks.model[id] == Blocks.M_LIQUID) and Blocks.opaque[id] + int(Blocks.model[id] == Blocks.M_LIQUID) > 0: return y
	return 0
func snap(n: String, yaw: float, pitch := 0.0) -> void:
	p.yaw = yaw; p.pitch = pitch; RenderingServer.render_loop_enabled = true
	for i in 6: await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); RenderingServer.render_loop_enabled = false
func env() -> Environment: return main.get_viewport().world_3d.environment if main.get_viewport().world_3d.environment != null else main.find_children("*", "WorldEnvironment", true, false)[0].environment
func name_of(b: int) -> String: return "snow" if b in [WorldGen.BIOME_SNOWY, WorldGen.BIOME_TAIGA] else ("desert" if b == WorldGen.BIOME_DESERT else ("sea" if b in [WorldGen.BIOME_OCEAN, WorldGen.BIOME_BEACH] else "land"))
## a straight line east or west, 48 blocks of the one and then 48 of the other, all dry land
func border(from: String) -> Array:
	var g = w.gen
	for ring in range(0, 3000, 48):
		for a in 24:
			var x := int(cos(a * TAU / 24) * ring); var z := int(sin(a * TAU / 24) * ring)
			if name_of(g.biome_at(x, z)) != from: continue
			for d in [1, -1]:
				var ok := true
				for s in range(0, 40, 4): ok = ok and name_of(g.biome_at(x + s * d, z)) == from
				if not ok: continue
				var e := 40
				while e < 90 and name_of(g.biome_at(x + e * d, z)) == from: e += 1
				if e >= 90: continue
				for s in range(e, e + 48, 4): ok = ok and name_of(g.biome_at(x + s * d, z)) == "land"
				if ok: return [Vector3i(x + (e - 40) * d, 0, z), d]
	return []
func go(at: Vector3i) -> void:
	p.spawn_at(Vector3(at.x + 0.5, 140, at.z + 0.5)); p.flying = true
	await upto(func() -> bool: p.vel = Vector3.ZERO; return w.is_ready_at(at.x, at.z) and w.meshed_around(p.position, 3).x >= 49, 60)
func rage() -> void:
	var s = we.storm; s.enter(Storm.GATHER); s.thunder = true; s.enter(Storm.LIGHT); s.enter(Storm.FULL); s.timer = 900.0; s.length = 900.0; s.rain = 1.0; s.gloom = 1.0
func line() -> String:
	var e := env(); return "white %.2f dust %.2f open %.2f fog %.0f to %.0f flakes %s snow %s rain %s heard %.2f" % [we.white, we.dust, we._open, e.fog_depth_begin, e.fog_depth_end, we._drift_fx.emitting, we._snow_fx.emitting, we._rain_fx.emitting, we.visible_rain()]
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); st.hold_saves = true
	st.apply_preset("medium"); st.set_value("render_distance", R); st.set_value("controls_hint", false)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	game.play_world(game.create_world("Veil", "4242", "creative", {"difficulty": "peaceful"})); await upto(func() -> bool: return game.state == game.State.PLAYING)
	p = main.player; w = main.world; we = main.weather; main.ui.visible = false; main.mobs.spawning = false; main.time_of_day = 0.42
	var part := OS.get_environment("PART"); var land := OS.get_environment("WHERE"); var b := border(land)
	if b.is_empty(): print("no border of ", land, " found"); quit(); return
	print(part, " ", land, " from ", b[0], " way ", b[1]); await go(b[0]); main.mobs.clear(); rage()
	call_deferred("run_" + part, b[0], b[1])
func run_walk(o: Vector3i, d: int) -> void:
	var land := OS.get_environment("WHERE"); var x := float(o.x) + 0.5; var last := -1.0; var jump := 0.0; var jump_at := 0.0; var k := 0; var yaw := -PI / 2 * d
	for i in 60 * 10: p.position = Vector3(x, top(floori(x), o.z) + 1.05, o.z + 0.5); p.vel = Vector3.ZERO; await process_frame
	print("in it: ", line()); await snap("%s_0" % land, yaw)
	var y: float = p.position.y
	for i in 60 * 19:
		x += d * 4.3 / 60.0; y = lerpf(y, top(floori(x), o.z) + 1.05, 0.15); p.position = Vector3(x, y, o.z + 0.5); p.vel = Vector3.ZERO; await process_frame
		var e := env().fog_depth_end; var gone := (x - o.x) * d
		if last > 0.0 and absf(e - last) / last > jump: jump = absf(e - last) / last; jump_at = gone
		last = e
		if i % 90 == 0: print("  %5.1f blocks on (%s): %s" % [gone, name_of(w.gen.biome_at(floori(x), o.z)), line()])
		if gone > [30, 41, 48, 60, 78][mini(k, 4)] and k < 5: k += 1; await snap("%s_%d" % [land, k], yaw)
	print("biggest change of the view in one frame: %.1f%% at %.1f blocks" % [jump * 100, jump_at]); print("DONE"); quit()
func run_room(o: Vector3i, _d: int) -> void:
	var land := OS.get_environment("WHERE"); var y := top(o.x, o.z); var c := Vector3i(o.x, y, o.z)
	for z in range(-12, 7):
		for x in range(-7, 8):
			for h in range(1, 9): w.set_block(c.x + x, y + h, c.z + z, 0)
			w.set_block(c.x + x, y, c.z + z, 80 if land == "snow" and false else w.get_block(c.x, y, c.z))
	for z in range(-4, 5):
		for x in range(-4, 5):
			w.set_block(c.x + x, y + 4, c.z + z, 4)
			if maxi(absi(x), absi(z)) == 4:
				for h in range(1, 4):
					if z == -4 and x == -2 and h < 3: continue                                   # the doorway, to the north
					w.set_block(c.x + x, y + h, c.z + z, 20 if z == -4 and x in [1, 2] and h == 2 else 4)
	for i in 120: await process_frame
	var spots := {"outside": Vector3(0, 0, -8), "in the doorway": Vector3(-2, 0, -4), "a step inside": Vector3(-2, 0, -3), "at the window": Vector3(1.5, 0, -2.6), "in the middle": Vector3(0, 0, 0), "at the back": Vector3(-2, 0, 3)}
	var k := 0
	for n in spots:
		for i in 60 * 6: p.position = Vector3(c) + Vector3(0.5, 1.05, 0.5) + spots[n]; p.vel = Vector3.ZERO; await process_frame
		var s: Vector2i = w.approx_light(p.eye_position() + Vector3(0, 1, 0)); print("  ", n, " (sky ", s.x, "): ", line()); await snap("%s_room_%d" % [land, k], 0.0 if n != "outside" else PI); k += 1
	print("DONE"); quit()
func run_trees(o: Vector3i, d: int) -> void:      # to and fro in the storm's own forest: how often do the crowns overhead clear the air
	for i in 60 * 8: p.position = Vector3(o.x + .5, top(o.x, o.z) + 1.05, o.z + .5); p.vel = Vector3.ZERO; await process_frame
	var y: float = p.position.y; var n := 0; var clear := 0; var under := 0; var flips := 0; var was := true; var far := 0.0; var row := ""
	for lane in 4:
		for i in 60 * 9:
			var x := o.x + 0.5 + d * (i * 4.3 / 60.0 if lane % 2 == 0 else 38.7 - i * 4.3 / 60.0); var z := o.z + 0.5 + lane * 5
			var g := 0
			for h in range(floori(y) + 3, floori(y) - 6, -1):
				var id: int = w.get_block(floori(x), h, floori(z))
				if id != 0 and w.is_solid(floori(x), h, floori(z)) and not Items.is_leaves(id): g = h; break
			y = lerpf(y, g + 1.05, 0.2); p.position = Vector3(x, y, z); p.vel = Vector3.ZERO; await process_frame
			n += 1; var e := env().fog_depth_end; far = maxf(far, e); clear += int(e > 40.0); var on: bool = we._drift_fx.emitting; under += int(not on); flips += int(on != was); was = on
			if i % 20 == 0: row += "%.0f " % e
	print("  ", n / 60, " s among the trees: flakes off ", snappedf(100.0 * under / n, 0.1), "% of it, on and off ", flips, " times | sees further than 40 blocks ", snappedf(100.0 * clear / n, 0.1), "%, at most ", snappedf(far, 1), "\n  ", row); print("DONE"); quit()
## rain and storms seen from under cover: each view twice in the same frozen moment, with what falls and without; what differs is painted red
func fx(on: bool) -> void:
	for f in [we._rain_fx, we._snow_fx, we._drift_fx]: f.visible = on
func frame() -> Image:
	for i in 3: await process_frame
	return root.get_texture().get_image()
func pair(n: String, yaw: float, pitch := 0.0) -> float:
	p.yaw = yaw; p.pitch = pitch
	for i in 3: await process_frame
	paused = true; Engine.time_scale = 0.0; RenderingServer.render_loop_enabled = true
	var a: Image = await frame(); fx(false); var b: Image = await frame(); fx(true); RenderingServer.render_loop_enabled = false; paused = false; Engine.time_scale = 1.0
	var hits := 0; var m := a.duplicate() as Image; m.convert(Image.FORMAT_RGB8); a.convert(Image.FORMAT_RGB8); b.convert(Image.FORMAT_RGB8); var da := a.get_data(); var db := b.get_data()
	for i in range(0, da.size(), 3):
		if absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2]) > 12: hits += 1; m.set_pixel((i / 3) % m.get_width(), (i / 3) / m.get_width(), Color.RED)
	a.save_png("%s/%s.png" % [OS.get_environment("OUT"), n]); m.save_png("%s/%s_red.png" % [OS.get_environment("OUT"), n])
	return 100.0 * hits / (da.size() / 3.0)
func clear_ground(c: Vector3i) -> void:
	for z in range(-14, 11):
		for x in range(-9, 10):
			for h in range(-6, 10): w.set_block(c.x + x, c.y + h, c.z + z, 0 if h > 0 else (2 if h == 0 else 3))
func hut(c: Vector3i, roof: int) -> void:
	for z in range(-4, 5):
		for x in range(-4, 5):
			w.set_block(c.x + x, c.y + 4, c.z + z, roof)
			if maxi(absi(x), absi(z)) == 4:
				for h in range(1, 4):
					if z == -4 and x == -2 and h < 3: continue
					w.set_block(c.x + x, c.y + h, c.z + z, 20 if z == -4 and x in [1, 2] and h == 2 else 4)
func run_cover(o: Vector3i, d: int) -> void:
	var at := o + Vector3i(d * int(OS.get_environment("ON") if OS.get_environment("ON") != "" else "12"), 0, 0); await go(at); var c := Vector3i(at.x, top(at.x, at.z), at.z); var land := OS.get_environment("WHERE")
	var tag := land + OS.get_environment("ON")
	var sites := {
		"hut": [["door", Vector3(-2, 0, -2.5), 0.0, 0.0], ["window", Vector3(1.5, 0, -2.6), 0.0, 0.0], ["back", Vector3(0, 0, 3), 0.0, 0.0], ["wall", Vector3(0, 0, -1), PI, 0.3]],
		"glass": [["roof", Vector3(0, 0, 0), 0.0, 1.1]],
		"porch": [["under", Vector3(0, 0, 0), 0.0, 0.1]],
		"cellar": [["below", Vector3(0, -4, 1.5), 0.0, 0.35]],
		"cave": [["mouth", Vector3(0, 0, 3), 0.0, 0.0], ["deep", Vector3(0, 0, 7), PI, 0.0]]}
	var only := OS.get_environment("SITES")
	for site in sites:
		if only != "" and not site in only: continue
		clear_ground(c)
		match site:
			"hut": hut(c, 4)
			"glass": hut(c, 20)
			"porch":
				for z in range(-3, 4):
					for x in range(-3, 4):
						w.set_block(c.x + x, c.y + 4, c.z + z, 4)
						if absi(x) == 3 and absi(z) == 3:
							for h in range(1, 4): w.set_block(c.x + x, c.y + h, c.z + z, 4)
			"cellar":
				for z in range(-2, 4):
					for x in range(-2, 3):
						for h in range(-3, 0): w.set_block(c.x + x, c.y + h, c.z + z, 0)
				for k in 4:
					for h in range(-3 + k, 2): w.set_block(c.x, c.y + h, c.z - 3 - k, 0)
			"cave":
				for z in range(-2, 11):
					for x in range(-8, 9):
						for h in range(1, 9): w.set_block(c.x + x, c.y + h, c.z + z, 0 if absi(x) < 2 and h < 4 and z < 10 else 1)
		for v in sites[site]:
			for i in 60 * 5: p.position = Vector3(c) + Vector3(0.5, 1.05, 0.5) + v[1]; p.vel = Vector3.ZERO; await process_frame
			var share := await pair("%s_%s_%s" % [tag, site, v[0]], v[2], v[3])
			print("  ", tag, " ", site, " ", v[0], ": falls in ", snappedf(share, 0.001), "% of the picture | open columns ", we.cover.open, " | ", line())
	print("DONE"); quit()
func run_roof(o: Vector3i, d: int) -> void:         # a roof put on while it rains, and what the cover map costs
	var at := o + Vector3i(d * 70, 0, 0); await go(at); var c := Vector3i(at.x, top(at.x, at.z), at.z); clear_ground(c)
	var times := []
	for turn in 8:
		clear_ground(c)
		for i in 150 + turn * 7: p.position = Vector3(c) + Vector3(0.5, 1.05, 0.5); p.vel = Vector3.ZERO; await process_frame
		hut(c, 4); var n := 0
		while we.cover.top(c.x, c.z) < c.y + 4 and n < 400: p.position = Vector3(c) + Vector3(0.5, 1.05, 0.5); await process_frame; n += 1
		times.append(n)
	times.sort(); print("  frames until the roof keeps it out: ", times, " (at 60 a second ", snappedf(times[-1] / 60.0, 0.01), " s at most, at 30 ", snappedf(times[-1] / 30.0, 0.01), " s)")
	var one := []
	for i in 440:
		var t := Time.get_ticks_usec(); we.cover.update(w, p.eye_position()); one.append(Time.get_ticks_usec() - t)
	one.sort(); print("  a row: ", one[220], " us, slowest twentieth ", one[418], " us, worst ", one[439]); print("DONE"); quit()
func run_shut(o: Vector3i, _d: int) -> void:      # a hut with no opening at all, and a cave 12 down
	var y := top(o.x, o.z); var c := Vector3i(o.x, y, o.z)
	for z in range(-4, 5):
		for x in range(-4, 5):
			for h in range(1, 8): w.set_block(c.x + x, y + h, c.z + z, 4 if h == 4 or h < 4 and maxi(absi(x), absi(z)) == 4 else 0)
	for z in range(-2, 3):
		for x in range(-2, 3):
			for h in range(-14, -10): w.set_block(c.x + x, y + h, c.z + z, 0)
	for at in [1.05, -13.95]:
		for i in 60 * 6: p.position = Vector3(c) + Vector3(0.5, at, 0.5); p.vel = Vector3.ZERO; await process_frame
		print("  shut in at ", at, ": sky ", w.approx_light(p.eye_position() + Vector3(0, 1, 0)).x, " true light ", w.approx_light(p.eye_position()).x, " | ", line()); await snap("shut_%d" % int(at), 0.0)
	print("DONE"); quit()
func run_cost(o: Vector3i, _d: int) -> void:
	for i in 60 * 8: p.position = Vector3(o.x + .5, top(o.x, o.z) + 1.05, o.z + .5); p.vel = Vector3.ZERO; await process_frame
	print(line())
	var got := {"with": [], "without": []}
	for turn in 10:
		var on := turn % 2 == 0; we._drift_fx.visible = on; we._drift_fx.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		for i in 90:
			var t := Time.get_ticks_usec(); await process_frame
			if i >= 30: got["with" if on else "without"].append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			p.position = Vector3(o.x + .5, top(o.x, o.z) + 1.05, o.z + .5); p.vel = Vector3.ZERO
	for k in got: got[k].sort(); print("  ", k, " the driven flakes: ", snappedf(got[k][got[k].size() / 2], 0.01), " ms of game time in a frame, draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("DONE"); quit()
