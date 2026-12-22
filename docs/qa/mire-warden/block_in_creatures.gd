extends SceneTree
## one block put into each creature at each height, two seconds later: where is it?
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); var main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("em", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); var p = main.player; var w = main.world; p.flying = true; var home: Vector3 = p.position
	var c := Vector3i(floori(home.x), 100, floori(home.z))
	for x in range(-9, 10):
		for z in range(-9, 10): w.set_block(c.x + x, 99, c.z + z, Blocks.STONE)
	for t in ["zombie", "pig", "slime", "thornback", "knight", "tyrant", "warden"]:
		if not MobManager.has_type(t): print("EM no ", t); continue
		for dy in 4:
			for off in [Vector2(0, 0), Vector2(0.45, 0.2)]:
				var o := Vector3(c.x + 0.5 + off.x, 100, c.z + 0.5 + off.y); var b = main.mobs.spawn(t, o)
				if b == null or dy >= b.body.height: main.mobs.clear(); continue
				for i in 6: main.survival.health = 20.0; p.position = o + Vector3(5, 1, 0); p.vel = Vector3.ZERO; await physics_frame
				var q := Vector3i(floori(b.body.pos.x), 100 + dy, floori(b.body.pos.z)); w.set_block(q.x, q.y, q.z, Blocks.COBBLE); var from: Vector3 = b.body.pos; var far := 0.0; var after := []
				for i in 120:
					main.survival.health = 20.0; p.position = o + Vector3(5, 1, 0); p.vel = Vector3.ZERO; await physics_frame
					if is_instance_valid(b):
						far = maxf(far, b.body.pos.distance_to(from)); if i in [0, 5, 119]: after.append("%.1f,%.1f,%.1f" % [b.body.pos.x - from.x, b.body.pos.y - from.y, b.body.pos.z - from.z])
				print("EM %-9s block %d up, off %s: moved at most %.1f  %s%s" % [t, dy, off, far, after, "   <<< THROWN" if far > 12.0 else ""])
				for y in 5: w.set_block(q.x, 100 + y, q.z, 0)
				main.mobs.clear(); await physics_frame
	game.quit_to_menu(); await process_frame; game.delete_world(info.id); quit()
