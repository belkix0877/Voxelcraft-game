extends SceneTree
## the Bramble Horn in worlds from before the villages could grow: Knight beaten, and not
var main; var game
func ok(f: Callable, s := 60.0) -> void:
	var t := Time.get_ticks_msec()
	while not f.call() and Time.get_ticks_msec() - t < s * 1000: await process_frame
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 5); root.get_node("Events").on("toast", func(d): if "Knight" in d.text or "village" in d.text or "horn" in d.text or "Thornback" in d.text: print("    says: ", d.text))
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	var play := func() -> bool: return game.state == game.State.PLAYING
	for knight in [true, false]:
		game.play_world(game.create_world("Old", "777", "survival", {})); await ok(play); await ok(func() -> bool: return main.world.meshed_around(main.player.position, 3).x >= 49); game.quit_to_menu(); for i in 60: await process_frame
		var w: Dictionary = game.list_worlds()[0]; var path := ""; var dir := OS.get_user_data_dir()
		for f in DirAccess.get_directories_at(dir + "/worlds"): if f == String(w.id): path = dir + "/worlds/" + f + "/world.json"
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)); print("Knight beaten: ", knight, "; the save had towns: ", d.has("towns"), ", gen ", d.get("gen"))
		d.erase("towns"); d.erase("care"); d["bosses"] = {"knight": true} if knight else {}; var fa := FileAccess.open(path, FileAccess.WRITE); fa.store_string(JSON.stringify(d)); fa.close()
		for turn in 2:                       # opened, saved, opened again
			var info: Dictionary = game.list_worlds().filter(func(x): return x.id == w.id)[0]
			game.play_world(info); await ok(play); await ok(func() -> bool: return main.world.meshed_around(main.player.position, 3).x >= 49)
			main.inventory.slots[0] = null; var b = main.progression.use_horn({"inv": main.inventory, "selected": 0}); print("  opening ", turn + 1, ": counted as an old world ", main.towns.old, ", the horn ", "is answered" if b != null else "isn't answered")
			if b != null: main.mobs.remove(b)
			if not knight and turn == 1:
				game.world_info["bosses"] = {"knight": true}; b = main.progression.use_horn({"inv": main.inventory, "selected": 0}); print("  the Knight falls now: the horn ", "is answered" if b != null else "isn't answered")
			game.quit_to_menu(); for i in 60: await process_frame
	quit()
