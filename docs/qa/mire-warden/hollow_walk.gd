extends SceneTree
var main; var p; var w; var sv; var h: Dictionary; var low := 10.0
func cell(u: int, v: int, y: int) -> Vector3i:
	var d: Vector2i = h.dir; return Vector3i(int(h.x) + d.x * u - d.y * v, y, int(h.z) + d.y * u + d.x * v)
func mid(q: Vector3i) -> Vector3: return Vector3(q.x + 0.5, q.y, q.z + 0.5)
func key(a: String, on: bool) -> void:
	if on: Input.action_press(a)
	else: Input.action_release(a)
func opn(q: Vector3i) -> bool: return Blocks.solid[w.get_block(q.x, q.y, q.z)] == 0
func stand(q: Vector3i) -> bool: return opn(q) and opn(q + Vector3i(0, 1, 0)) and not opn(q - Vector3i(0, 1, 0))
## steers the real player to a point; up: hold jump. true when within r (and, if ty is set, at that height)
func go(t: Vector3, secs: float, r := 0.35, up := false, ty := INF) -> bool:
	for i in int(secs * 60):
		low = minf(low, sv.air); sv.health = 20.0; sv.hunger = 20.0
		var d := Vector2(t.x - p.position.x, t.z - p.position.z)
		var flat := d.length() < r
		if flat and (ty == INF or absf(p.position.y - ty) < 0.6): key("move_forward", false); key("jump", false); return true
		if d.length() > 0.05: p.yaw = atan2(-d.x, -d.y)
		key("move_forward", not flat); key("jump", up)
		await physics_frame
	key("move_forward", false); key("jump", false); return false
## how high you really stand in a cell: half a block lower on a slab
func feet(q: Vector3i) -> float: return q.y - (0.5 if w.get_block(q.x, q.y - 1, q.z) == 54 else 0.0)
func path(a: Vector3i, goal: Vector3i) -> Array:
	var from := {a: null}; var q := [a]; var i := 0
	while i < q.size() and i < 60000:
		var c: Vector3i = q[i]; i += 1
		if c == goal:
			var out := []; var n = c
			while n != null: out.push_front(n); n = from[n]
			return out
		for d in [Vector3i(1,0,0), Vector3i(-1,0,0), Vector3i(0,0,1), Vector3i(0,0,-1)]:
			for dy in [0, 1, -1, -2, -3]:
				var n: Vector3i = c + d + Vector3i(0, dy, 0)
				if from.has(n) or not stand(n) or feet(n) - feet(c) > 1.25: continue
				if dy == 1 and not opn(c + Vector3i(0, 2, 0)): continue
				if dy < 0:
					var ok := true
					for y in range(n.y, c.y + 2): ok = ok and opn(Vector3i(n.x, y, n.z))
					if not ok: continue
				from[n] = c; q.append(n); break
	return []
func follow(pt: Array, n: String) -> bool:
	var t0 := Engine.get_physics_frames()
	for k in range(1, pt.size()):
		var up: bool = pt[k].y > pt[k - 1].y
		if not await go(mid(pt[k]), 2.5, 0.3, up, float(pt[k].y)):
			print("HOLLOW %s STUCK at step %d of %d: player %s wants %s" % [n, k, pt.size(), p.position, pt[k]]); return false
	print("HOLLOW %s: walked %d steps in %.1f s" % [n, pt.size(), (Engine.get_physics_frames() - t0) / 60.0]); return true
func waters() -> Dictionary:
	var inside := 0; var out := {}
	for x in range(int(h.x) - 24, int(h.x) + 25):
		for z in range(int(h.z) - 24, int(h.z) + 25):
			for y in range(int(h.y0) - 9, int(h.y0) + 18):
				if w.get_block(x, y, z) == Blocks.WATER:
					if Hollows.in_chamber(h, Vector3i(x, y, z)): inside += 1
					else: out[Vector3i(x, y, z)] = true
	return {"in": inside, "out": out}
func secs(s: float) -> void:
	for i in int(s * 60): sv.health = 20.0; await physics_frame
func leak(a: Dictionary, n: String) -> void:
	var b := waters(); var new := []
	for q in b.out: if not a.out.has(q): new.append(q)
	print("HOLLOW %s: water in the chamber %d, new water outside %d %s" % [n, b["in"], new.size(), new.slice(0, 4)])
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("hol", OS.get_environment("SEED"), "survival", {"difficulty": "peaceful"}); info["gen"] = 3; game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; w = main.world; sv = main.survival
	h = w.gen.structures.hollows.nearest(0, 0, 1500.0)
	if h.is_empty(): print("HOLLOW none, gen ", w.gen_version); quit(); return
	var s: Vector2i = h.stair; var y0: int = h.y0
	print("HOLLOW seed %s at %d,%d y0 %d surface %d dir %s" % [OS.get_environment("SEED"), h.x, h.z, y0, h.top, h.dir])
	p.flying = true; p.spawn_at(Vector3(s.x + 0.5, h.stair_top + 12, s.y + 0.5)); p.vel = Vector3.ZERO
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		p.position = Vector3(s.x + 0.5, h.stair_top + 12, s.y + 0.5); p.vel = Vector3.ZERO
		var m: Vector2i = w.meshed_around(p.position, 3)
		if m.x >= m.y and w.pending_jobs() == 0: break
		await physics_frame
	p.flying = false
	# from open ground outside the shaft head down to the landing
	var land := cell(21, 0, y0); var start := Vector3i.ZERO; var way := []
	for off in [Vector2i(8, 0), Vector2i(-8, 0), Vector2i(0, 8), Vector2i(0, -8), Vector2i(8, 8), Vector2i(-8, -8)]:
		for y in range(int(h.stair_top) + 5, int(h.stair_top) - 6, -1):
			var q := Vector3i(s.x + off.x, y, s.y + off.y)
			if stand(q): start = q; break
		way = path(start, land)
		if way.size() > 0: break
	if way.is_empty(): print("HOLLOW no walkable way from the ground to the landing (landing stands: %s)" % stand(land)); way = [land]
	p.spawn_at(mid(way[0])); await secs(0.5)
	await follow(way, "surface to landing")
	p.spawn_at(mid(land)); await secs(0.5)
	# the U-bend in and out
	for lane in [0, 1]:
		sv.air = 10.0; low = 10.0; var f0 := Engine.get_physics_frames()
		var ok: bool = await go(mid(cell(20, lane, y0 - 5)), 6.0, 0.3, false, float(y0 - 5))
		ok = ok and await go(mid(cell(13, lane, y0 - 5)), 8.0, 0.3)
		ok = ok and await go(mid(cell(13, 0, y0)) , 6.0, 0.25, true, float(y0) + 0.3)
		ok = ok and await go(mid(cell(9, 0, y0)), 4.0, 0.5, true)
		print("HOLLOW in, lane %d: %s in %.1f s, air down to %.1f, player %s (floor y %d)" % [lane, "ok" if ok else "STUCK", (Engine.get_physics_frames() - f0) / 60.0, low, p.position, y0])
		p.spawn_at(mid(cell(10, 0, y0))); await secs(0.5); sv.air = 10.0; low = 10.0; f0 = Engine.get_physics_frames()
		ok = await go(mid(cell(13, lane, y0 - 5)), 8.0, 0.3, false, float(y0 - 5))
		ok = ok and await go(mid(cell(20, lane, y0 - 5)), 8.0, 0.3)
		ok = ok and await go(mid(cell(21, lane, y0)), 6.0, 0.3, true, float(y0))
		print("HOLLOW out, lane %d: %s in %.1f s, air down to %.1f, player %s" % [lane, "ok" if ok else "STUCK", (Engine.get_physics_frames() - f0) / 60.0, low, p.position])
		p.spawn_at(mid(land)); await secs(0.5)
	# back up to open ground
	var back := path(land, way[0])
	if back.is_empty(): print("HOLLOW NO WAY BACK UP")
	else:
		p.spawn_at(mid(land)); await secs(0.5); await follow(back, "landing back to surface")
	# the tide
	p.spawn_at(mid(cell(0, 0, y0))); await secs(1.0)
	var a := waters(); print("HOLLOW dry: water in the chamber %d, outside %d" % [a["in"], a.out.size()])
	var tide = load("res://world/tide.gd").new(); main.add_child(tide); tide.setup(w, main.sim); tide.hold(Hollows.chamber_centre(h), Hollows.R, Hollows.WATER_H)
	Input.action_press("jump")
	tide.rise(9, 6.0); await tide.risen; await secs(6.0); leak(a, "flooded, 6 s later")
	Input.action_release("jump")
	var lad := cell(13, 0, y0 - 1); w.set_block(lad.x, lad.y, lad.z, Blocks.AIR); await secs(5.0); leak(a, "after breaking the top ladder")
	var fl := cell(5, 5, y0 - 1)
	for k in 5: w.set_block(fl.x, fl.y - k, fl.z, Blocks.AIR)
	await secs(5.0); leak(a, "after digging 5 down through the floor")
	var pb := cell(13, 1, y0); w.set_block(pb.x, pb.y, pb.z, Blocks.STONE); await secs(1.0); w.set_block(pb.x, pb.y, pb.z, Blocks.AIR); await secs(4.0); leak(a, "after a block put over the shaft and broken")
	tide.drain(Hollows.chamber_centre(h), 6.0); await tide.drained; await secs(5.0); leak(a, "drained, 5 s later")
	tide.queue_free(); game.quit_to_menu(); await process_frame; game.delete_world(info.id); quit()
