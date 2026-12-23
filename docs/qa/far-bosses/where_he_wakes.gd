extends SceneTree
## Where the Ember Effigy puts the Tyrant: seen from where you stand? reachable through open air? 60 spots a world.
var main; var p; var w; var D; var game
func open_at(x: int, y: int, z: int) -> bool: return Blocks.solid[w.get_block(x, y, z)] == 0
func sees(a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b) / 0.1) + 1
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		if not open_at(floori(q.x), floori(q.y), floori(q.z)): return false
	return true
func steps(a: Vector3i, b: Vector3i) -> int:   # shortest way through open air for something one block wide and two high, within 40 blocks; -1 none
	var q := [a]; var seen := {a: 0}; var i := 0
	while i < q.size() and q.size() < 40000:
		var c: Vector3i = q[i]; i += 1
		if (c - b).length_squared() <= 6: return seen[c]
		for d in [Vector3i(1,0,0), Vector3i(-1,0,0), Vector3i(0,1,0), Vector3i(0,-1,0), Vector3i(0,0,1), Vector3i(0,0,-1)]:
			var e: Vector3i = c + d
			if seen.has(e) or (e - a).length_squared() > 1600 or not open_at(e.x, e.y, e.z) or not open_at(e.x, e.y + 1, e.z): continue
			seen[e] = seen[c] + 1; q.append(e)
	return -1
func _initialize() -> void:
	await process_frame
	D = root.get_node("Data"); game = root.get_node("Game"); root.get_node("Settings").set_value("render_distance", 5); seed(1)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("ef", OS.get_environment("SEED"), "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	p = main.player; w = main.world; main.dims.travel("ember"); while main.dims.traveling or game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; p.creative = true; p.flying = true; var o: Vector3 = p.position; var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000 and not (w.is_ready_at(floori(o.x) + 48, floori(o.z) + 48) and w.is_ready_at(floori(o.x) - 48, floori(o.z) - 48) and w.is_ready_at(floori(o.x) + 48, floori(o.z) - 48) and w.is_ready_at(floori(o.x) - 48, floori(o.z) + 48)): p.spawn_at(o); await physics_frame
	var n := 0; var none := 0; var hid := 0; var cut := 0; var far := 0; var ex := []; var tries := 0
	while n < 60 and tries < 20000:
		tries += 1
		var x := floori(o.x) + randi_range(-34, 34); var z := floori(o.z) + randi_range(-34, 34); var y := randi_range(20, 80)
		if not w.is_ready_at(x, z) or open_at(x, y - 1, z) or not open_at(x, y, z) or not open_at(x, y + 1, z) or w.get_block(x, y, z) != 0: continue
		p.spawn_at(Vector3(x + 0.5, y, z + 0.5)); p.yaw = randf() * TAU; p.pitch = 0.0
		var b = main.dims.use_effigy(main.interaction); n += 1
		if b == null: none += 1; continue
		var feet := Vector3i(x, y, z); var at := Vector3i(b.body.pos.floor())
		var see := false
		for hy in [0.6, 1.7, 3.0]: if sees(p.position + Vector3(0, 1.6, 0), b.body.pos + Vector3(0, hy, 0)): see = true
		if not see:
			hid += 1; var s := steps(feet, at)
			if s < 0: cut += 1
			elif s > 25: far += 1
			if ex.size() < 4: ex.append("%s to %s: %d" % [feet, at, s])
		main.mobs.remove(b)
	printerr("EF seed %s: %d spots, no room %d, woke out of sight %d, of those no open way at all %d, over 25 blocks round %d | %s" % [OS.get_environment("SEED"), n, none, hid, cut, far, ex]); quit()
