extends RefCounted
## Saving never stalls the game (the 1.0.9 play test's stutter): the map's region PNGs and F2 screenshots are
## encoded on worker threads; a burst of screenshots shows one toast with a count; the playtest log names the
## systems behind the slowest frame.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_map_regions_save_off_the_main_thread() -> String:
	var dir := "user://test_async_map"
	var map := WorldMap.new()
	map.world_dir = dir
	map.dim = "over"
	var keys := [Vector2i(0, 0), Vector2i(-1, 2)]
	for k in keys:
		var r := WorldMap.Region.new()
		r.img = Image.create(WorldMap.RPX, WorldMap.RPX, false, Image.FORMAT_RGBA8)
		r.img.fill(Color(0.2, 0.6, 0.3))
		r.dirty = true
		map.regions[k] = r
	var t0 := Time.get_ticks_usec()
	var n := map.save()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var err := ""
	if n != 2: err = "save() handed off %d regions, expected 2" % n
	elif map.regions.values().any(func(r): return r.dirty): err = "regions still dirty after save()"
	elif not map.region_files.has(keys[1]): err = "region_files doesn't list the saved region"
	else:
		map.wait_saved()
		for k in keys:
			var img := Image.load_from_file(map.region_path(k))
			if img == null or img.get_width() != WorldMap.RPX:
				err = "region %s wasn't written" % k
				break
		# a second save with nothing changed writes nothing
		if err == "" and map.save() != 0: err = "an unchanged map was saved again"
	print("  map save handed off in %.2f ms" % ms)
	map.shutdown()
	for k in keys:
		DirAccess.remove_absolute(map.region_path(k))
	map.free()
	return err

func test_screenshot_burst_shares_one_toast() -> String:
	var ui = load("res://ui/ui_root.gd").new()
	tree.root.add_child(ui)
	await tree.process_frame
	var hud = ui.hud
	var before: int = hud.toasts.get_child_count()
	for i in 4:
		hud.toast({"text": "%d screenshots saved" % (i + 1), "key": "screenshot"})
	hud.toast({"text": "something else"})
	var n: int = hud.toasts.get_child_count() - before
	ui.queue_free()
	await tree.process_frame
	return "" if n == 2 else "%d toasts for a burst of 4 screenshots and one other (expected 2)" % n

func test_playtest_log_names_the_slow_systems() -> String:
	var keep := Perf.last
	Perf.last = {"world apply": 12.4, "far": 3.2, "hud": 0.2, "sim": 1.6, "map": 1.1, "drops": 1.0}
	var s := PlaytestCapture._top_systems()
	Perf.last = {"hud": 0.3}
	var none := PlaytestCapture._top_systems()
	Perf.last = keep
	if s != "world apply 12, far 3, sim 2, map 1": return "top systems read \"%s\"" % s
	return "" if none == "-" else "a quiet frame read \"%s\"" % none
