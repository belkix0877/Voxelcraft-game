extends SceneTree
# where near land meets far land, when the near land thrives or is worn out
func _initialize() -> void:
	await process_frame
	var g = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("medium"); st.set_value("render_distance", 6); st.set_value("controls_hint", false)
	var main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	g.play_world(g.create_world("Seam", OS.get_environment("SEED"), "survival"))
	while g.state != g.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); main.ui.visible = false; var p = main.player; var c := Vector3(OS.get_environment("AT").split(",")[0].to_float(), 90, OS.get_environment("AT").split(",")[1].to_float())
	p.spawn_at(c); p.set_physics_process(false); main.time_of_day = 0.42; main.view.visible = false
	await settle(main, 25.0)
	for m in [0, -60, -100, 100]:
		main.care.land.clear(); main.care.shown.clear()
		var wide := int(OS.get_environment("WIDE"))
		for z in range(-wide, wide + 1): for x in range(-wide, wide + 1): var r := Vector2i(floori(c.x / 64), floori(c.z / 64)) + Vector2i(x, z); main.care.land[r] = [float(m), float(m), 0.0]; main.care.shown[r] = float(m)
		if main.care.has_method("draw_map"): main.care.draw_map()
		for k in main.world.chunks: main.world.chunks[k].dirty = true; if main.care.repaint.is_valid(): main.care.repaint.call(k)
		await settle(main, 14.0)
		var cam := Camera3D.new(); root.add_child(cam); cam.fov = 70; cam.far = 4000; cam.look_at_from_position(c + Vector3(0, 8, 0), c + Vector3(0, -22, -100)); cam.current = true; RenderingServer.render_loop_enabled = true
		for i in 6: await process_frame
		root.get_texture().get_image().save_png("%s/seam_%d.png" % [OS.get_environment("OUT"), m]); RenderingServer.render_loop_enabled = false; cam.queue_free(); print("shot ", m, " on ", main.far._material.get_shader_parameter("care_on"), " dot ", main.care.map.get_image().get_pixel(posmod(floori(c.x / 64), 64), posmod(floori(c.z / 64), 64)), " tiles ", main.far.tiles.size())
	quit()
func settle(main, s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0: main.time_of_day = 0.42; await process_frame
