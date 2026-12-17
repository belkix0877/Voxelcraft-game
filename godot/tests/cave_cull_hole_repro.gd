extends SceneTree
## 7c repro (Mike): seed 4242, camera in a dip at (48.5, 60.6, 0.5) looking toward chunk (2, 4). Renders with cave_cull
## on, then off, saves both PNGs to the user folder and prints how many pixels differ (0 = no popping). Run on
## claude/duet-render under xvfb, OpenGL: same command as tests/measure_draw_calls.gd, with -s res://tests/cave_cull_hole_repro.gd

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _settle(w) -> void:
	var quiet := 0
	var t0 := Time.get_ticks_msec()
	while quiet < 20 and Time.get_ticks_msec() - t0 < 180000:
		await process_frame
		var busy: bool = w.pending_jobs() > 0 or not w._region_dirty.is_empty() or not w._region_jobs.is_empty()
		if not busy:
			for p in w.chunks:
				var c = w.chunks[p]
				if w.in_view(p.x, p.y) and (c.meshing or c.dirty or c.node == null):
					busy = true
					break
		quiet = 0 if busy else quiet + 1

func _initialize() -> void:
	await _frames(2)
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.values["render_distance"] = 8
	settings.values["batch_far"] = true
	settings.values["shadows"] = "low"
	settings.values["cave_cull"] = true
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	var info = game.create_world("hole check", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await _frames(1)
	var p = main.player
	var w = main.world
	p.flying = true
	p.spawn_at(Vector3(48.5, 59.0, 0.5))
	var to := Vector3(40, 56, 72) - Vector3(48.5, 60.6, 0.5)
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	await _settle(w)
	await _frames(30)
	var c = w.chunks.get(Vector2i(2, 4))
	print("HOLE bits %d upper vis %s shadow %s" % [w.call("_cave_bits", c), c.node.visible, (c.node as MeshInstance3D).cast_shadow])
	var on: Image = root.get_viewport().get_texture().get_image()
	on.save_png("user://cull_on.png")
	w.call("set_cave_cull", false)
	await _frames(30)
	var off: Image = root.get_viewport().get_texture().get_image()
	off.save_png("user://cull_off.png")
	var diff := 0
	for y in range(0, on.get_height(), 2):
		for x in range(0, on.get_width(), 2):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.15:
				diff += 1
	print("HOLE differing pixels (every 2nd): %d of %d" % [diff, (on.get_width() / 2) * (on.get_height() / 2)])
	game.quit_to_menu()
	await _frames(10)
	game.delete_world(info.id)
	quit()
