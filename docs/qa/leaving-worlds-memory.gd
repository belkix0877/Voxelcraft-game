extends SceneTree
## opens and leaves a world N times and prints what stays. CASE = world | valley
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("medium"); st.set_value("controls_hint", false)
	var how := OS.get_environment("CASE")
	if st.DEFAULTS.has("menu_scene"): st.set_value("menu_scene", "living" if how == "valley" else "picture")
	RenderingServer.render_loop_enabled = false
	var main = load("res://main.tscn").instantiate(); root.add_child(main)
	var w: Dictionary = game.create_world("Leak", "77", "creative", {}); var last := 0.0
	for r in int(OS.get_environment("N")):
		if how == "world":
			game.play_world(w)
			while game.state != game.State.PLAYING: await process_frame
			for i in 30: await process_frame
			game.quit_to_menu()
		else:
			st.set_value("menu_scene", "living")
			while main.valley == null or not main.valley.shown: await process_frame
			st.set_value("menu_scene", "picture")
		for i in 20: await process_frame
		var mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		print("LEAK %s %d: %.2f MB (%+.2f) objects %d resources %d nodes %d" % [how, r, mb, mb - last, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]); last = mb
	quit()
