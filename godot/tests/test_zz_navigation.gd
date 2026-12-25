extends RefCounted
## Finding your way (stage 4b), end to end in the real game (main.tscn, a survival world): the compass and
## minimap show once the world is up and the explored map fills in; the waypoint key drops a waypoint at
## your feet; M opens the map screen (the HUD hides, the world keeps going), right-click adds a waypoint
## there, Escape closes it; dying leaves a death point; saving writes waypoints.json and the map regions;
## and after quitting and loading the world again everything is back.

var tree: SceneTree
var main: Node
var ui: UIRoot
var saved_settings := {}

func setup(t: SceneTree) -> void:
	tree = t
	saved_settings = Settings.values.duplicate(true)

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func _action(a: String) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	Input.parse_input_event(e)
	await _frames(2)
	e = InputEventAction.new()
	e.action = a
	e.pressed = false
	Input.parse_input_event(e)
	await _frames(2)

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if cond.call():
			return true
		await _frames(1)
	return cond.call()

func test_find_your_way() -> String:
	Settings.set_value("compass", true)
	Settings.set_value("minimap", true)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Nav test", "777", "survival")
	Game.play_world(info)
	if not await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120.0): return "never reached PLAYING"
	var r := await _play(info)
	if Game.state != Game.State.MENU:
		if Game.state != Game.State.PLAYING and Game.state != Game.State.MENU:
			Game.set_state(Game.State.PLAYING)
		Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	Settings.values = saved_settings
	Settings.save_settings()
	await _frames(2)
	return r

func _play(info: Dictionary) -> String:
	ui = main.ui
	main.mobs.clear()
	main.mobs.spawning = false
	var nav: Navigation = main.nav
	if nav == null: return "no Navigation in the world"
	if ui.hud.compass.nav != nav or ui.hud.minimap.nav != nav: return "the HUD didn't get the Navigation"
	await _frames(3)
	if not ui.hud.compass.visible or not ui.hud.minimap.visible: return "compass %s, minimap %s" % [ui.hud.compass.visible, ui.hud.minimap.visible]
	if not await _until(func() -> bool: return nav.map.tiles_made >= 20, 30.0): return "only %d map tiles after 30 s" % nav.map.tiles_made
	print("  map: %d tiles, %d regions" % [nav.map.tiles_made, nav.map.regions.size()])
	# the waypoint key: one at your feet
	await _action("waypoint")
	if nav.waypoints.list.size() != 1: return "%d waypoints after the key" % nav.waypoints.list.size()
	var feet := Vector3i(floori(main.player.position.x), floori(main.player.position.y), floori(main.player.position.z))
	if Vector3i(nav.waypoints.list[0].pos) != feet: return "waypoint at %s, feet at %s" % [nav.waypoints.list[0].pos, feet]
	if nav.markers().size() < 2: return "markers: %s" % [nav.markers()]   # the spawn and the waypoint
	# the map screen
	await _action("map")
	if ui.current_screen() != "map" or not ui.map_screen.is_open: return "the map didn't open (%s)" % ui.current_screen()
	if Game.state != Game.State.INVENTORY: return "state %d with the map open" % Game.state
	if ui.hud.visible: return "the HUD shows over the map"
	await _frames(3)
	var ms = ui.map_screen
	if ms.list.get_child_count() < 1: return "the waypoint list is empty"
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = ms.canvas.size * 0.5 + Vector2(40, 0)
	ms._on_canvas_input(right)
	if nav.waypoints.list.size() != 2: return "right-click on the map didn't add a waypoint"
	var want := ms.to_world(right.position)
	if Vector2(nav.waypoints.list[1].pos.x, nav.waypoints.list[1].pos.z).distance_to(want) > 1.5: return "the map waypoint landed at %s, not %s" % [nav.waypoints.list[1].pos, want]
	ms.zoom_at(ms.canvas.size * 0.5, 2.0)
	if absf(ms.scale_px - 4.0) > 0.01: return "zoom %.2f" % ms.scale_px
	ui.handle_escape()
	if ui.map_screen.is_open or Game.state != Game.State.PLAYING: return "Escape didn't close the map"
	await _frames(2)
	if not ui.hud.visible: return "the HUD didn't come back"
	# a death point
	main.survival.die("Test")
	await _frames(2)
	if not nav.waypoints.death_in("over"): return "no death point after dying"
	# you respawn right beside where you fell here, and being back clears it: move it away, so only saving is tested below
	nav.waypoints.set_death(nav.waypoints.death.pos + Vector3i(40, 0, 40), "over")
	main.survival.respawn()
	await _frames(5)
	# saving
	main.save_game()
	var dir := Game.world_dir()
	if not FileAccess.file_exists(dir + "/waypoints.json"): return "no waypoints.json"
	# the map's PNGs are written on a worker thread (no hitch at autosave): wait for that job, without letting
	# frames pass (they would clear the death point the player respawned next to)
	nav.map.wait_saved()
	var pngs := DirAccess.get_files_at(dir + "/map/over")
	if pngs.is_empty(): return "no map regions saved"
	# quit and come back
	Game.quit_to_menu()
	if not await _until(func() -> bool: return Game.state == Game.State.MENU, 20.0): return "didn't get to the menu"
	await _frames(5)
	if ui.hud.compass.nav != null: return "the compass kept a closed world's Navigation"
	Game.play_world(info)
	if not await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120.0): return "didn't load again"
	nav = main.nav
	if nav.waypoints.list.size() != 2: return "%d waypoints after loading" % nav.waypoints.list.size()
	if not nav.waypoints.death_in("over"): return "the death point was lost"
	if nav.map.region_files.is_empty(): return "the saved map regions weren't found"
	return ""
