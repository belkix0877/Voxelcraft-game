extends SceneTree
## land that remembers: PART = village | pen (DAYS of the real game, as fast as it goes) | ivy (a cottage and a path through save and load, with pictures)
var main; var game; var st; var p; var sv; var ev
const G := 1; const PATH := 64; const IVY := 87
func upto(f: Callable, s := 90.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: print("TIMEOUT"); return false
		await process_frame
	return true
func top(x: int, z: int) -> int:
	for y in range(110, 30, -1):
		if main.world.is_solid(x, y, z) and not main.world.get_block(x, y, z) in [8, 25, 28]: return y
	return 0
func today() -> float: return float(main.day) + main.time_of_day
func start(seed := "4242") -> void:
	game.play_world(game.create_world("Land", seed, "survival", {"difficulty": "normal", "keep_inventory": true})); await upto(func() -> bool: return game.state == game.State.PLAYING)
	p = main.player; sv = main.survival
func settle(at: Vector3) -> void:
	p.spawn_at(at); await upto(func() -> bool: return main.world.meshed_around(p.position, 3).x >= 49, 12)
	for i in 240: await process_frame
	main.mobs.spawning = false
	for m in main.mobs.mobs.duplicate():
		if m.hostile: main.mobs.remove(m)
const BURNT := 88
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); ev = root.get_node("Events"); st.hold_saves = true
	st.apply_preset("medium"); st.set_value("render_distance", 5); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	await start(OS.get_environment("SEED")); await home(); print("DONE"); quit()
## a wooden hut on the plain nearest the start, a flower bed of 9 x 5 beside it, and ordinary weather
func home() -> void:
	Engine.physics_ticks_per_second = 30; main.mobs.spawning = false; main.mobs.clear()
	var c := flat(8); p.position = Vector3(c) + Vector3(0.5, 1.05, 0.5); await settle(p.position)
	for z in range(-3, 4):
		for x in range(-3, 4):
			for h in range(1, 6): main.world.set_block(c.x + x, c.y + h, c.z + z, 4 if false else (int(root.get_node("Data").block_ids.PLANKS) if h == 5 or maxi(absi(x), absi(z)) == 3 else 0))
	var bed := []
	for z in range(-2, 3):
		for x in range(6, 15):
			var y := top(c.x + x, c.z + z); main.world.set_block(c.x + x, y, c.z + z, G)
			if main.world.set_block(c.x + x, y + 1, c.z + z, [Blocks.RED_FLOWER, Blocks.YELLOW_FLOWER, Blocks.BLUE_FLOWER][(x + z + 9) % 3]): bed.append(Vector3i(c.x + x, y + 1, c.z + z))
	var hits := []; ev.on("lightning_struck", func(d): hits.append([snappedf(today(), 0.01), Vector2(d.pos.x - c.x, d.pos.z - c.z)]))
	var begin := today(); var next := begin; var t0 := Time.get_ticks_msec(); var worst := 0; var map := ""; var burnt_ever := {}; var wet := 0; var n := 0; var rains := []
	print("bed ", bed.size(), " flowers, home at ", c)
	while today() - begin < float(OS.get_environment("DAYS")):
		await physics_frame; n += 1; main.survival.health = 20.0;
		if OS.get_environment("STORMY") != "": main.weather.storm.brews = true
		wet += int(root.get_node("Game").rain > 0.85 and main.weather.storm.thunder)
		if today() < next: continue
		next += 0.25; var b12 := 0; var b40 := 0; var m := ""
		for z in range(-40, 41):
			for x in range(-40, 41):
				var id: int = main.world.get_block(c.x + x, top(c.x + x, c.z + z), c.z + z)
				var black := id == BURNT; b40 += int(black); b12 += int(black and x * x + z * z <= 144); if black: burnt_ever[Vector2i(x, z)] = true
				m += "#" if black else ("H" if maxi(absi(x), absi(z)) < 4 else ("." if id == G else " "))
			m += "\n"
		if b40 > worst: worst = b40; map = "day %.2f\n%s" % [today() - begin, m]
		var alive := bed.filter(func(q): return Blocks.is_flower(main.world.get_block(q.x, q.y, q.z))).size()
		print("T %.2f rain %.1f %s| black within 12: %d, within 40: %d | bed %d of %d | strikes so far %d, within 40 %d, within 12 %d | known %d | %d s" % [today() - begin, root.get_node("Game").rain, "STORM " if main.weather.storm.thunder else "", b12, b40, alive, bed.size(), hits.size(), hits.filter(func(h): return h[1].length() < 40).size(), hits.filter(func(h): return h[1].length() < 12).size(), main.scars.spots.size(), (Time.get_ticks_msec() - t0) / 1000])
	print("storm time ", snappedf(wet / 30.0 / 60.0, 0.1), " min; ever black within 40: ", burnt_ever.size(), "; near strikes ", hits.filter(func(h): return h[1].length() < 40)); print("the blackest, ", map)
func survey(c: Vector3i, r: int) -> Dictionary:
	var n := {"grass": 0, "path": 0}; var where := {}
	for z in range(c.z - r, c.z + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var id: int = main.world.get_block(x, top(x, z), z)
			if id == G: n.grass += 1
			elif id == PATH: n.path += 1; where[Vector2i(x, z)] = true
	n.where = where; return n
var seenr := {}
func days(c: Vector3i, r: int, kind: String) -> void:
	Engine.physics_ticks_per_second = 30
	var first := survey(c, r); var walked := {}; var was := {}; var t0 := Time.get_ticks_msec(); var d0: int = main.day; main.time_of_day = 0.26
	print(kind, " ", main.mobs.mobs.filter(func(m): return m.type == kind).size(), " | day 0: grass ", first.grass, " path ", first.path)
	var seen: int = main.day; var frames := 0; var begin := today()
	while today() - begin < float(OS.get_environment("DAYS")):
		await physics_frame; frames += 1; sv.health = 20.0
		for m in main.mobs.mobs:
			if m.type != kind: continue
			var r3 = m.rounds; var o = seenr.get(m, [0, 0, [], 0, 9.0, null])
			if r3._way != null and r3._way != o[5]: print("   look %s from %s to %s near %d" % [m.prof, r3._way._from.size() if false else r3._way._cost.keys()[0], r3._way._to, r3._way._near])
			if o[0] != 0 and r3.leg == 0:
				var at: Vector3i = o[2][mini(o[3], o[2].size() - 1)] if not o[2].is_empty() else Vector3i.ZERO
				var b := Vector3i(m.body.pos.floor())
				print("  %s ends leg %d, way left %.1f, at %d of %d: he %s, next %s (%s under %d, on it %d, above %d) wall %s hold %.1f | looked %d found %s" % [m.prof, o[0], o[4], o[3], o[2].size(), m.body.pos.snapped(Vector3.ONE * .1), at, Rounds.Way.stands(main.world, at), main.world.get_block(at.x, at.y - 1, at.z), main.world.get_block(at.x, at.y, at.z), main.world.get_block(at.x, at.y + 1, at.z), m.body.hit_wall, m.hold, o[5]._looked if o[5] != null else -1, o[5].found.size() if o[5] != null else -1])
			seenr[m] = [r3.leg, 0, r3._walk, r3._at, r3._left, r3._way if r3._way != null else (o[5] if r3.leg == 0 else null)]
		if frames % 10 == 0:
			for m in main.mobs.mobs:
				if m.type != kind: continue
				if was.has(m): walked[m] = walked.get(m, 0.0) + Vector2(m.body.pos.x - was[m].x, m.body.pos.z - was[m].z).length()
				was[m] = m.body.pos
		if kind == "villager" and frames % 3000 == 0:
			var t := ""
			for m in main.mobs.mobs:
				if m.type == kind: t += " %s:%d line %d d%.0f" % [m.prof.left(4), m.rounds.leg, m.rounds.line.size(), m.body.pos.distance_to(p.position)]
			print("  t %.2f gloom %.1f%s" % [today() - begin, root.get_node("Game").gloom, t])
		if main.day != seen:
			seen = main.day; var n := survey(c, r); var fresh := 0; var healed := 0
			for q in n.where: fresh += int(not first.where.has(q))
			for q in first.where: healed += int(not n.where.has(q))
			var far := 0.0
			for m in walked: far += walked[m]
			if kind == "villager": print(plan(c, r, first.where))
			print("day ", seen - d0, ": grass ", n.grass, " worn since ", fresh, " (", snappedf(100.0 * fresh / maxf(1, first.grass), 0.1), "%), old paths gone ", healed, " | remembered ", main.trails.spots.size(), " | ", kind, " ", main.mobs.mobs.filter(func(m): return m.type == kind).size(), " walked each ", int(far / maxi(walked.size(), 1)), " blocks | ", (Time.get_ticks_msec() - t0) / 1000, " s real")
	var n := survey(c, r); var s := ""
	for z in range(c.z - r, c.z + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var q := Vector2i(x, z); s += ("=" if first.where.has(q) else "#") if n.where.has(q) else ("." if main.world.get_block(x, top(x, z), z) == G else " ")
		s += "\n"
	print("map (= path before, # worn, . grass)\n", s)
func plan(c: Vector3i, r: int, old: Dictionary) -> String:
	var s := ""
	for z in range(c.z - r, c.z + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var id: int = main.world.get_block(x, top(x, z), z)
			s += ("=" if old.has(Vector2i(x, z)) or absi(x - c.x) > r else "#") if id == PATH else ("." if id == G else ("," if id == 48 else " "))
		s += "\n"
	return s
func flat(r: int) -> Vector3i:
	for ring in range(0, 90, 4):
		for a in 16:
			var x := floori(p.position.x + cos(a * TAU / 16) * ring); var z := floori(p.position.z + sin(a * TAU / 16) * ring); var y := top(x, z); var ok: bool = y > 62 or main.world.get_block(x, y, z) == G
			for dz in range(-r, r + 1, 2):
				for dx in range(-r, r + 1, 2):
					if absi(top(x + dx, z + dz) - y) > 2: ok = false
			if ok: return Vector3i(x, y, z)
	return Vector3i(p.position)
func lay(c: Vector3i, r: int) -> void:
	for z in range(c.z - r, c.z + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			for y in range(c.y + 1, c.y + 16): main.world.set_block(x, y, z, 0)
			main.world.set_block(x, c.y, z, G); main.world.set_block(x, c.y - 1, z, 2)
func pen() -> void:
	await settle(p.position); var c := flat(13); lay(c, 14)
	for k in [[-7, 5, 8], [7, 3, 6]]:                 # [middle, half its size, sheep]: 9 x 9 with eight, 5 x 5 with six
		var m := c + Vector3i(k[0], 0, 0)
		for z in range(-k[1], k[1] + 1):
			for x in range(-k[1], k[1] + 1):
				if maxi(absi(x), absi(z)) == k[1]: main.world.set_block(m.x + x, c.y + 1, m.z + z, 4); main.world.set_block(m.x + x, c.y + 2, m.z + z, 4)
		for i in k[2]: main.mobs.spawn("sheep", Vector3(m) + Vector3(0.5 + (i % 3) - 1, 1.0, 0.5 + i / 3 - 1))
	p.position = Vector3(c) + Vector3(.5, 1, 11.5)
	await days(c, 13, "sheep")
func put(id: int, x: int, y: int, z: int, meta := 0) -> void:
	main.world.set_block(x, y, z, id, meta); ev.emit_event("block_placed", {"id": id, "pos": Vector3i(x, y, z)})
func cottage(o: Vector3i, wall: int, roof: int) -> void:
	for y in range(1, 5):
		for z in range(-3, 4):
			for x in range(-3, 4):
				if maxi(absi(x), absi(z)) < 3: continue
				if y < 3 and x == 0 and z == 3: continue                 # a doorway to the south
				if y == 2 and (absi(x) == 3 and absi(z) < 2 or z == -3 and x == 0): main.world.set_block(o.x + x, o.y + y, o.z + z, 20); continue
				put(wall, o.x + x, o.y + y, o.z + z)
	for z in range(-4, 5):
		for x in range(-3, 4): put(roof, o.x + x, o.y + 5, o.z + z)
func all_ivy(c: Vector3i, r: int) -> Dictionary:
	var out := {}
	for y in range(c.y, c.y + 12):
		for z in range(c.z - r, c.z + r + 1):
			for x in range(c.x - r, c.x + r + 1):
				var id: int = main.world.get_block(x, y, z)
				if id == IVY: out[Vector3i(x, y, z)] = [id, main.world.get_meta_at(x, y, z)]
				elif id == PATH: out[Vector3i(x, y, z)] = [id, 0]
	return out
func kinds(d: Dictionary) -> String:
	var i := 0
	for k in d: i += int(d[k][0] == IVY)
	return "ivy %d path %d" % [i, d.size() - i]
func grow_to(day: int) -> void:
	main.day = day; main.time_of_day = 0.4
	for i in 1200: await process_frame
func shot(n: String, c: Vector3i) -> void:
	if DisplayServer.get_name() == "headless": return
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 60; cam.look_at_from_position(Vector3(c) + Vector3(2.0, 6.0, 14.5), Vector3(c) + Vector3(0, 1.6, 0)); cam.current = true
	main.ui.visible = false; main.time_of_day = 0.42; main.weather.storm.enter(0); main.weather.storm.rain = 0.0; main.weather.storm.gloom = 0.0
	for i in 40: await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3: await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); RenderingServer.render_loop_enabled = false; cam.queue_free(); await process_frame
func reload(id: String) -> void:
	game.quit_to_menu(); await upto(func() -> bool: return game.state == game.State.MENU, 30)
	for i in 30: await process_frame
	for w in game.list_worlds():
		if w.id == id: game.play_world(w)
	await upto(func() -> bool: return game.state == game.State.PLAYING); p = main.player; sv = main.survival; main.mobs.spawning = false; main.mobs.clear()
	await upto(func() -> bool: return main.world.meshed_around(p.position, 3).x >= 40, 60)
func ivy() -> void:
	var id: String = game.world_info.id; await settle(p.position); var c := flat(10); lay(c, 12); p.position = Vector3(c) + Vector3(.5, 1.1, 10.5); main.day = 1
	cottage(c + Vector3i(-6, 0, 0), 4, 9); cottage(c + Vector3i(6, 0, 0), 9, 4)
	# somebody walks from one doorway to the other, as feet do, fourteen times and back
	var way := []
	for z in range(4, 8): way.append(Vector3i(-6, 0, z))
	for x in range(-5, 7): way.append(Vector3i(x, 0, 7))
	for z in range(6, 3, -1): way.append(Vector3i(6, 0, z))
	for k in 28:
		var w := way.duplicate(); if k % 2: w.reverse()
		for i in w.size(): var d: Vector3i = (w[i] - w[maxi(i - 1, 0)]); main.trails.tread(c + w[i], Vector2i(d.x, d.z), today())
	var a := all_ivy(c, 13); print("walked 28 times: ", kinds(a), " remembered ", main.trails.spots.size(), " corners ", main.overgrowth.corners.size()); await shot("day1", c)
	await reload(id); print("back: the same ", all_ivy(c, 13) == a, " remembered ", main.trails.spots.size(), " corners ", main.overgrowth.corners.size())
	var rows := []
	for d in [15, 25, 39, 60, 100]:
		await grow_to(d); a = all_ivy(c, 13); var inside := 0; var door := 0; var glass := 0; var by := {4: 0, 9: 0}
		for q in a:
			if a[q][0] != IVY: continue
			for h in [-6, 6]:
				var r: Vector3i = q - c - Vector3i(h, 0, 0)
				if absi(r.x) < 3 and absi(r.z) < 3 and r.y < 5: inside += 1
				if r.x == 0 and r.z == 4 and r.y < 3: door += 1
			var f: Vector2i = load("res://world/blocks.gd").FACING_DIR[a[q][1] & 3]; var behind: int = main.world.get_block(q.x - f.x, q.y, q.z - f.y); by[behind] = by.get(behind, 0) + 1
		print("day ", d, ": ", kinds(a), " hanging on ", by, " indoors ", inside, " in a doorway ", door); await shot("day%d" % d, c)
		await reload(id); var b := all_ivy(c, 13); print("   back: the same ", a == b, "" if a == b else " (%s then %s)" % [kinds(a), kinds(b)], " day ", main.day)
	# a shovel, and a wall that goes
	var some = null
	for q in a:
		if a[q][0] == IVY: some = q
	var n0 := all_ivy(c, 13).size(); ev.emit_event("ivy_scraped", {"pos": some}); await process_frame; print("scraped: ", n0 - all_ivy(c, 13).size(), " gone")
	await grow_to(main.day + 5); print("five days on: ivy within 1 of there ", all_ivy(c, 13).keys().filter(func(q): return (q - some).length() < 1.8 and main.world.get_block(q.x, q.y, q.z) == IVY).size())
	for q in all_ivy(c, 13):
		if main.world.get_block(q.x, q.y, q.z) != IVY: continue
		var f: Vector2i = load("res://world/blocks.gd").FACING_DIR[main.world.get_meta_at(q.x, q.y, q.z) & 3]; main.world.set_block(q.x - f.x, q.y, q.z - f.y, 0); await process_frame; print("its wall taken away: the ivy is ", "still there" if main.world.get_block(q.x, q.y, q.z) == IVY else "gone too"); break
