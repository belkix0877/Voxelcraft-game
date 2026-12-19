extends SceneTree
## Mike's look check (not part of the suite): one view, seed 4242, time pinned: two shots 30 frames apart (the second is the noise control). Works on 1.0.8 too.
## SHOT_OUT=/some/path/name writes name_a.png and name_b.png. Compare builds on fresh profiles (a new HOME each).
var main
func _pin() -> void:
	main.time_of_day = 0.4
	root.get_node("Game").time_of_day = 0.4
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var info = game.create_world("look", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await process_frame
	main.mobs.spawning = false
	main.mobs.clear()
	var p = main.player
	p.flying = true
	var top: int = main.world.gen.surface_height(0, 0)
	p.spawn_at(Vector3(0.5, top + 6, 0.5))
	p.yaw = 0.6
	p.pitch = -0.25
	var w = main.world
	var quiet := 0
	var t0 := Time.get_ticks_msec()
	while quiet < 30 and Time.get_ticks_msec() - t0 < 180000:
		_pin()
		await process_frame
		quiet = 0 if w.pending_jobs() > 0 else quiet + 1
	for i in 60:
		_pin()
		await process_frame
	var out := OS.get_environment("SHOT_OUT")
	root.get_viewport().get_texture().get_image().save_png(out + "_a.png")
	for i in 30:
		_pin()
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out + "_b.png")
	var s = root.get_node("Settings")
	print("SHOT ", out, " preset=", s.values.get("preset"), " values=", JSON.stringify(s.values))
	game.quit_to_menu()
	await process_frame
	game.delete_world(info.id)
	quit()
