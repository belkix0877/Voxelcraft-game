extends SceneTree
## The Thornback dropped in a lake DEEP blocks deep, you standing on the bank 3 blocks from the edge. Does it get out?
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); var main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("sk", "4242", "survival", {"difficulty": "normal"}); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; var p = main.player; var w = main.world; var c := Vector3i(int(p.position.x), 100, int(p.position.z)); for i in 200: await physics_frame
	for deep in [1, 2, 4]:
		main.mobs.clear()
		for x in range(-9, 13): for z in range(-5, 6): for y in range(-5, 4):
			var pool: bool = x > -9 and x < 4 and absi(z) < 5 and y > -1 - deep and y <= -1; w.set_block(c.x + x, c.y + y, c.z + z, Blocks.WATER if pool else (3 if y <= -1 else 0))
		var you := Vector3(c.x + 7.5, c.y, c.z + 0.5); p.spawn_at(you); for i in 20: await physics_frame
		var b = main.mobs.spawn("thornback", Vector3(c.x - 3.5, c.y - deep, c.z + 0.5)); var out := -1.0; var rams := 0; var last := ""; var top := -9.0
		for i in 60 * 14:
			main.survival.health = 20.0; p.position = you; p.vel = Vector3.ZERO; await physics_frame
			if b.mode != last: last = b.mode; if last == "ram": rams += 1
			top = maxf(top, b.body.pos.y - c.y)
			if b.body.pos.y >= c.y - 0.05 and b.body.pos.x > c.x + 4: out = i / 60.0; break
		printerr("SINK %d deep: %s, rams %d, highest its feet got %.2f, now %s at x %.1f" % [deep, "out in %.1f s" % out if out >= 0 else "STILL IN after 14 s", rams, top, last, b.body.pos.x - c.x])
	quit()
