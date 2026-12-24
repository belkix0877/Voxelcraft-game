extends SceneTree
## the real valley: ground under the heron's whole line, a shower and the drying, and pictures
func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3: await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); RenderingServer.render_loop_enabled = false
func _initialize() -> void:
	await process_frame
	var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset(OS.get_environment("PRESET")); st.set_value("menu_scene", "living")
	var main = load("res://main.tscn").instantiate(); root.add_child(main); RenderingServer.render_loop_enabled = false
	var t := Time.get_ticks_msec()
	while (main.valley == null or not main.valley.shown or main.valley._heron == null) and Time.get_ticks_msec() - t < 120000: await process_frame
	var v = main.valley; v.shower = 0; var h = v._heron; print("heron there ", h != null, " clock ", snappedf(v.clock, 0.1))
	var dry := []; var deeps := []
	for i in 111:
		var x := -582.5 + i * 0.1; for z in [-0.4, 0.0, 0.4]:
			var g: float = v._ground(x, 1098.7 + z); var w = v.world.get_block(floori(x), 62, floori(1098.7 + z)); deeps.append(snappedf(h._from.y - g, 0.1))
			if g >= h._from.y - 0.2: dry.append([x, z, g])
	var kinds := {}; for d in deeps: kinds[d] = kinds.get(d, 0) + 1
	print("water depth along its line: ", kinds, " dry places ", dry.size(), " ", dry.slice(0, 3), " made for ", snappedf(h._shins[0].get_child(0).get_aabb().size.y * 1.6, 0.01))
	var size := func(n: Node) -> int: return n.find_children("*", "MeshInstance3D", true, false).size()
	print("meshes in the bird: ", size.call(h), " casting shadows ", h.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.cast_shadow != 0).size())
	if OS.get_environment("PRESET") == "medium":
		var last := 0.0
		for c in [29.0, 33.0, 38.0, 45.0, 60.0, 66.0, 71.0, 73.0, 90.0, 120.0, 150.0, 190.0, 220.0]:
			var g := 0.0
			while v.clock < c:
				await process_frame
			print("clock %.0f: rain %.2f wet %.2f drops falling %s heron %s hour %.3f" % [v.clock, v.rain, main._wet, v._rain_fx != null and v._rain_fx.emitting, h.doing, v.hour])
			if c in [29.0, 45.0, 66.0, 90.0]: await shot("rain_%d" % int(c))
			if c == 45.0: root.size = Vector2i(640, 480); await process_frame; await shot("rain_small"); root.size = Vector2i(1280, 720)
	# the bird close up, in each pose, and what it costs
	RenderingServer.render_loop_enabled = true; await process_frame; await process_frame; await process_frame
	var a := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); h.visible = false; await process_frame; await process_frame; await process_frame
	var b := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); h.visible = true
	print("draws with the bird ", a, ", without ", b, ", size on screen: ", v.camera.unproject_position(h.global_position).distance_to(v.camera.unproject_position(h.global_position + Vector3(0, 1.7, 0))), " px of ", root.size.y)
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/bird_far.png")
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 40; cam.current = true
	for p in ["stand", "stalk", "strike", "hunch", "wade"]:
		h.doing = p; h._left = 99.0; h._tuck = p == "hunch"; h._aim = h._from; 
		for i in 90: h.live(0.033, p == "hunch"); h._left = 99.0
		var side: Vector3 = h.global_transform.basis.x.normalized(); cam.look_at_from_position(h.global_position + side * 4.2 + Vector3(0, 1.4, 0), h.global_position + Vector3(0, 0.6, 0))
		await process_frame; cam.look_at_from_position(h.global_position + side * 4.2 + Vector3(0, 1.4, 0), h.global_position + Vector3(0, 0.6, 0)); await process_frame; root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/pose_%s.png" % p)
	print("DONE"); quit()
