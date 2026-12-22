extends SceneTree
## The live Warden in its flooded hall on Medium: V=deck (from a platform) or under (in the water), one picture per mode it reaches
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); var main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	root.get_node("Settings").apply_preset("medium"); root.get_node("Settings").set_value("controls_hint", false)
	var info = game.create_world("wh", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); var p = main.player; var w = main.world; var hm = main.hollows; var sv = main.survival
	var h: Dictionary = w.gen.structures.hollows.nearest(0, 0, 4000.0); var y0 := int(h.y0); var mid := Vector3(int(h.x) + 0.5, y0, int(h.z) + 0.5)
	p.flying = true; var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and not (hm._loaded(h) and w.pending_jobs() == 0): p.position = mid + Vector3(0, 14, 0); p.vel = Vector3.ZERO; await physics_frame
	p.flying = false; p.spawn_at(mid)
	for i in 300:
		if hm.fighting(): break
		await physics_frame
	var b = hm._fight.boss; var under := OS.get_environment("V") == "under"
	hm.stage = 3; hm.tide.rise(6 if under else 3, 1.0); while hm.tide.busy(): sv.health = 20.0; await physics_frame
	var top := y0 + (3 if not under else 1)
	var thrown := 0; var tries := 0; var stuck := ""
	for rep in 6:
		for dy in 4:
			if not is_instance_valid(b): break
			b.body.pos = mid + Vector3(4.0, 0.0, 0); b.body.vel = Vector3.ZERO; b.mode = "walk"; b.big = 99.0
			for i in 4 + rep * 3: sv.health = 20.0; sv.air = 10.0; p.position = mid + Vector3(-4, 4.2, rep - 2.5); p.vel = Vector3.ZERO; await physics_frame
			var from: Vector3 = b.body.pos; var q := Vector3i(floori(from.x), floori(from.y) + dy, floori(from.z)); var old: int = w.get_block(q.x, q.y, q.z); var vy: float = b.body.vel.y
			if Blocks.solid[old] == 1: continue
			w.set_block(q.x, q.y, q.z, Blocks.COBBLE); tries += 1; var low := 0.0
			for i in 60: sv.health = 20.0; sv.air = 10.0; p.position = mid + Vector3(-4, 4.2, rep - 2.5); p.vel = Vector3.ZERO; b.big = 99.0; await physics_frame; low = minf(low, b.body.pos.y - y0)
			var bad: bool = low < -2.0
			if bad: thrown += 1
			print("WF one block %d up in the swimming Warden (vel y %+.2f): lowest %+.1f, now %+.1f and %.1f away%s" % [dy, vy, low, b.body.pos.y - y0, Vector2(b.body.pos.x - from.x, b.body.pos.z - from.z).length(), "  <<< OUT OF THE HALL" if bad else ""])
			w.set_block(q.x, q.y, q.z, Blocks.WATER if q.y < y0 + hm.tide.level else 0)
			if bad and stuck == "":
				for i in 300: sv.health = 20.0; sv.air = 10.0; p.position = mid + Vector3(-4, 4.2, 0); p.vel = Vector3.ZERO; await physics_frame
				stuck = "5 s after the first throw: boss %.1f under the floor, fighting %s, sealed %s" % [y0 - b.body.pos.y, hm.fighting(), w.get_block(Hollows.at_uv(h, 13, 0).x, y0 - 1, Hollows.at_uv(h, 13, 0).y) == Blocks.BARROW_SEAL]
	print("WF thrown out %d of %d. %s" % [thrown, tries, stuck])
	game.quit_to_menu(); await process_frame; game.delete_world(info.id); quit()
