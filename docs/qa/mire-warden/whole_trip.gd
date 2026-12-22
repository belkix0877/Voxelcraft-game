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
			printerr("HOLLOW %s STUCK at step %d of %d: player %s wants %s" % [n, k, pt.size(), p.position, pt[k]]); return false
	printerr("HOLLOW %s: walked %d steps in %.1f s" % [n, pt.size(), (Engine.get_physics_frames() - t0) / 60.0]); return true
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
	printerr("HOLLOW %s: water in the chamber %d, new water outside %d %s" % [n, b["in"], new.size(), new.slice(0, 4)])
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("hol", OS.get_environment("SEED"), "survival", {"difficulty": "normal"}); info["gen"] = 3; game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; w = main.world; sv = main.survival
	h = w.gen.structures.hollows.nearest(0, 0, 1500.0)
	if h.is_empty(): printerr("HOLLOW none, gen ", w.gen_version); quit(); return
	var s: Vector2i = h.stair; var y0: int = h.y0
	printerr("HOLLOW seed %s at %d,%d y0 %d surface %d dir %s" % [OS.get_environment("SEED"), h.x, h.z, y0, h.top, h.dir])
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
	if way.is_empty(): printerr("HOLLOW no walkable way from the ground to the landing (landing stands: %s)" % stand(land)); way = [land]
	p.spawn_at(mid(way[0])); await secs(0.5)
	await follow(way, "surface to landing")
	p.spawn_at(mid(land)); await secs(0.5)
	var before := ground(); printerr("HOLLOW marsh before: ", before)
	# in by the first lane, like a player
	var ok: bool = await go(mid(cell(20, 0, y0 - 5)), 6.0, 0.3, false, float(y0 - 5))
	ok = ok and await go(mid(cell(13, 0, y0 - 5)), 8.0, 0.3)
	ok = ok and await go(mid(cell(13, 0, y0)), 6.0, 0.25, true, float(y0) + 0.3)
	ok = ok and await go(mid(cell(9, 0, y0)), 4.0, 0.5, true)
	var hm = main.hollows; ok = ok and await go(mid(cell(4, 0, y0)), 6.0, 0.5)
	for q in 180:
		if hm.fighting(): break
		await physics_frame
	printerr("HOLLOW swam in %s, woke by walking in: %s" % ["ok" if ok else "STUCK", hm.fighting()])
	if not hm.fighting(): quit(); return
	var b = hm._fight.boss; b.hp = b.max_hp * 0.2
	var gd := 0
	while hm.tide.level < 9 and gd < 3600: gd += 1; sv.health = 20.0; sv.air = 10.0; key("jump", true); await physics_frame
	printerr("HOLLOW flood state: level %d, stage %d, fighting %s, dead %s, guard %d" % [hm.tide.level, hm.stage, hm.fighting(), sv.dead, gd])
	printerr("HOLLOW at full flood, player %.1f up" % (p.position.y - y0))
	var n := 0
	while is_instance_valid(b) and b.alive() and n < 200:
		n += 1; sv.health = 20.0; sv.air = 10.0
		if b.body.pos.distance_to(p.position) < 5.0: main.mobs.hit(b, 6.0, p.position, false)
		for q in 30: sv.health = 20.0; await physics_frame
	printerr("HOLLOW beaten after %d looks, %s" % [n, not (is_instance_valid(b) and b.alive())])
	key("jump", false); await secs(12.0)
	printerr("HOLLOW drained: water %d, tide held %s, player %.1f up, %.1f from the middle" % [waters()["in"], hm.tide.held, p.position.y - y0, Vector2(p.position.x - int(h.x) - 0.5, p.position.z - int(h.z) - 0.5).length()])
	var got := {}
	for st in main.inventory.slots: if st != null: got[root.get_node("Data").name_of(int(st.id))] = int(got.get(root.get_node("Data").name_of(int(st.id)), 0)) + int(st.count)
	printerr("HOLLOW carrying: ", got, "  still lying about: ", main.drops.get_child_count())
	# out again
	var here := Vector3i(floori(p.position.x), y0, floori(p.position.z)); var o1 := path(here, cell(11, 1, y0))
	if o1.size() > 1: await follow(o1, "hall to the shaft")
	ok = await go(mid(cell(13, 1, y0 - 5)), 8.0, 0.3, false, float(y0 - 5)); ok = ok and await go(mid(cell(20, 1, y0 - 5)), 8.0, 0.3); ok = ok and await go(mid(cell(21, 1, y0)), 6.0, 0.3, true, float(y0))
	printerr("HOLLOW swam out: ", "ok" if ok else "STUCK")
	var back := path(Vector3i(floori(p.position.x), y0, floori(p.position.z)), way[0])
	if back.is_empty(): printerr("HOLLOW NO WAY BACK UP")
	else: await follow(back, "landing back to surface")
	await secs(4.0); printerr("HOLLOW marsh after:  ", ground())
	game.quit_to_menu(); await process_frame; printerr("HOLLOW saved as ", info.id); quit()
func ground() -> Dictionary:
	var c := {}
	for dx in range(-11, 12):
		for dz in range(-11, 12):
			if dx * dx + dz * dz > 121: continue
			for y in range(int(h.pool_top) + 9, int(h.pool_top) - 5, -1):
				var id: int = w.get_block(int(h.pool.x) + dx, y, int(h.pool.y) + dz)
				if id != 0: var nm: String = root.get_node("Data").name_of(id); c[nm] = int(c.get(nm, 0)) + 1; break
	return c
