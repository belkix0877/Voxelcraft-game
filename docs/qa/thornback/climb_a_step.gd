extends SceneTree
## Can it climb? A flat stone floor with a wall of STEP blocks 5 blocks ahead, you standing 5 blocks beyond on top.
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); var main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("st", "4242", "survival", {"difficulty": "normal"}); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; var p = main.player; var w = main.world; var c := Vector3i(int(p.position.x), 100, int(p.position.z))
	for i in 200: await physics_frame
	for kind in [OS.get_environment("K")]   # K = a creature, like thornback:
		for step in [1, 2]:
			main.mobs.clear()
			for x in range(-7, 13): for z in range(-3, 4): for y in range(0, 4): w.set_block(c.x + x, c.y + y, c.z + z, 3 if (y < 1 or (x >= 2 and y < 1 + step)) else 0)
			var you := Vector3(c.x + 9.5, c.y + 1 + step, c.z + 0.5); p.spawn_at(you); await physics_frame
			var b = main.mobs.spawn(kind, Vector3(c.x - 3.5, c.y + 1, c.z + 0.5))
			if b == null: printerr("ST %s did not spawn" % kind); continue
			var up := -1.0; var top := 0.0; var jumps := 0; var was := false
			for i in 60 * 8:
				main.survival.health = 20.0; p.position = you; p.vel = Vector3.ZERO
				if "stamp_cd" in b: b.stamp_cd = 9.0; b.charge_cd = 9.0
				await physics_frame
				top = maxf(top, b.body.pos.y - c.y - 1)
				if b.body.vel.y > 5.0 and not was: jumps += 1
				was = b.body.vel.y > 5.0
				if b.body.pos.x > c.x + 3.5 and b.body.pos.y >= c.y + 1 + step - 0.05: up = i / 60.0; break
			printerr("ST %s, %d-block step: %s (hops %d, highest it got %.2f)" % [kind, step, "up in %.1f s" % up if up >= 0 else "NEVER in 8 s", jumps, top])
	quit()
