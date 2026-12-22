extends SceneTree
## Mike's look check for the models and UI plan (not part of the suite): each gun nose-to-a-wall (hip and aimed), in a
## dark stone hut lit by one torch (facing it and facing away), and in third person (behind and in front), on a yard
## built at spawn (seed 4242). SHOT_DIR=/some/dir/ (with the slash); PRESET (default medium). Run under xvfb OpenGL:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver opengl3 --rendering-method
##   gl_compatibility --resolution 1280x720 -s res://tests/shot_gun_models.gd
## The "before" set is in docs/qa/models-before/.
var main
var p
var t := 0.45
var out := ""
func _pin() -> void:
	main.time_of_day = t
	root.get_node("Game").time_of_day = t
func _frames(n: int) -> void:
	for i in n:
		_pin()
		await process_frame
func _shot(name: String) -> void:
	await _frames(25)
	root.get_viewport().get_texture().get_image().save_png(out + name + ".png")
func _initialize() -> void:
	out = OS.get_environment("SHOT_DIR")
	await process_frame
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.apply_preset(OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "medium")
	settings.set_value("view_bobbing", false)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var info = game.create_world("gunm", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await process_frame
	main.mobs.spawning = false
	main.mobs.clear()
	p = main.player
	var w = main.world
	p.flying = true
	var quiet := 0
	while quiet < 30:
		_pin()
		await process_frame
		quiet = 0 if w.pending_jobs() > 0 else quiet + 1
	var y0: int = w.gen.surface_height(0, 0) + 1
	for x in range(-8, 9):
		for z in range(-8, 9):
			w.set_block(x, y0 - 1, z, Blocks.STONE)
			for y in range(y0, y0 + 8): w.set_block(x, y, z, Blocks.AIR)
	# a wall at z = -3, and a closed dark hut at x 4..8, z 2..6 with a torch inside
	for x in range(-8, 4):
		for y in 4: w.set_block(x, y0 + y, -3, Blocks.STONE)
	for x in range(3, 9):
		for z in range(1, 8):
			for y in range(0, 5):
				var edge: bool = x == 3 or x == 8 or z == 1 or z == 7 or y == 4
				if edge: w.set_block(x, y0 + y, z, Blocks.STONE)
	w.set_block(7, y0, 6, Blocks.TORCH)
	quiet = 0
	while quiet < 30:
		_pin()
		await process_frame
		quiet = 0 if w.pending_jobs() > 0 else quiet + 1
	p.flying = false
	var ids = root.get_node("Data").item_ids
	var inv = main.inventory
	var sel: int = main.interaction.selected
	for gun in ["SIDEARM", "REPEATER", "SCATTERGUN"]:
		var tag := String(gun).to_lower()
		inv.slots[sel] = {"id": int(ids[gun]), "count": 1, "att": []}
		inv.changed()
		# nose against the wall (0.35 blocks from its face), straight on
		p.global_position = Vector3(-2.5, y0, -3 + 1 + 0.35 + 0.3)
		p.yaw = 0.0
		p.pitch = 0.0
		p.view_mode = 0
		await _shot(tag + "_wall_hip")
		Input.action_press("use")
		await _shot(tag + "_wall_ads")
		Input.action_release("use")
		await _frames(10)
		# in the dark hut, facing the torch corner, then facing away from it
		p.global_position = Vector3(4.6, y0, 2.6)
		for side in [["torch", atan2(-(7.5 - 4.6), -(6.5 - 2.6))], ["away", atan2(-(7.5 - 4.6), -(6.5 - 2.6)) + PI]]:
			p.yaw = side[1]
			p.pitch = -0.15
			await _shot(tag + "_hut_" + side[0])
		# third person, outside in daylight
		p.global_position = Vector3(-3.5, y0, 3.5)
		p.yaw = 0.6
		p.pitch = -0.1
		for vm in [1, 2]:
			p.view_mode = vm
			await _shot(tag + "_third%d" % vm)
		p.view_mode = 0
	print("GUNM done")
	game.quit_to_menu()
	await process_frame
	game.delete_world(info.id)
	quit()
