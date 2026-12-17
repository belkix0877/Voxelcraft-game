extends SceneTree
## Draw calls and primitives at 3 spots (surface at spawn, a pocket 20 below it, 100 up looking down), seed 4242,
## render distance 8, Medium shadows, batch_far on. Not part of the suite (no test_ prefix). Headless reports 0, so:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver opengl3 \
##   --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/measure_draw_calls.gd

var main: Node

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

func _measure(label: String) -> void:
	await _settle(main.world)
	await _frames(30)
	var dc := 0
	var prim := 0
	for i in 10:
		await process_frame
		dc = maxi(dc, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		prim = maxi(prim, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("MEASURE %s: draw calls %d, primitives %d, chunks %d, regions %d" % [label, dc, prim, main.world.chunks.size(), main.world._regions.size()])

func _initialize() -> void:
	await _frames(2)
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.values["render_distance"] = 8
	settings.values["batch_far"] = true
	settings.values["shadows"] = settings.PRESETS["medium"]["shadows"]
	settings.values["far_terrain"] = "near"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	var info = game.create_world("draw call measure", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await _frames(1)
	var p = main.player
	var w = main.world
	p.flying = true
	var x := floori(p.position.x)
	var z := floori(p.position.z)
	var top: int = w.gen.surface_height(x, z)
	print("MEASURE settings: shadows %s, rd %d, batch_far %s, spawn %d,%d surface y %d" % [settings.values["shadows"], w.render_distance, w.batch_far, x, z, top])
	p.yaw = 0.0
	p.pitch = -0.15
	p.spawn_at(Vector3(x + 0.5, top + 1, z + 0.5))
	await _measure("surface at spawn")
	var cy := top - 20
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for dy in range(0, 3):
				w.set_block(x + dx, cy + dy, z + dz, Blocks.AIR)
	p.pitch = 0.0
	p.spawn_at(Vector3(x + 0.5, cy, z + 0.5))
	await _measure("cave 20 below spawn (3x3x3 pocket)")
	p.pitch = -1.4
	p.spawn_at(Vector3(x + 0.5, top + 100, z + 0.5))
	await _measure("100 up looking down")
	game.quit_to_menu()
	await _frames(10)
	game.delete_world(info.id)
	quit()
