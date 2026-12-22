extends SceneTree
## Mike's capture walk for the High/Ultra graphics plan (docs/design/GRAPHICS-HIGH-ULTRA.md), not part of the suite:
## the same views of the 7 suspected glitches before and after each fix. Seed 4242; PRESET=high|ultra (default high);
## SHOT_OUT=/some/dir/prefix (files are prefix_<name>.png). Builds a test yard at spawn: a flat 36x36 stone floor, a
## wall with a 2-block overhang, a row of log pillars, an inside corner, a leaf canopy, a snow patch and an 8x8 pool
## with a log standing in it. Run under xvfb, OpenGL:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver opengl3 --rendering-method
##   gl_compatibility --resolution 1280x720 -s res://tests/shot_gfx_glitches.gd
## or Forward+ (software Vulkan here; about 15 minutes): VK_ICD_FILENAMES=.../lvp_icd.json and
##   --rendering-driver vulkan --rendering-method forward_plus. The "before" set is in docs/qa/gfx-before/.
var main
var p
var t := 0.5
var out := ""
func _pin() -> void:
	main.time_of_day = t
	root.get_node("Game").time_of_day = t
func _frames(n: int) -> void:
	for i in n:
		_pin()
		await process_frame
func _shot(name: String) -> void:
	await _frames(30)
	root.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [out, name])
func _look(from: Vector3, at: Vector3) -> void:
	p.global_position = from - Vector3(0, 1.62, 0)
	var d := at - from
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.vel = Vector3.ZERO
func _settle() -> void:
	var quiet := 0
	var t0 := Time.get_ticks_msec()
	while quiet < 30 and Time.get_ticks_msec() - t0 < 240000:
		_pin()
		await process_frame
		quiet = 0 if main.world.pending_jobs() > 0 else quiet + 1
func _initialize() -> void:
	await process_frame
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.apply_preset(OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "high")
	settings.set_value("water_quality", "mirror")
	settings.set_value("view_bobbing", false)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var info = game.create_world("gfx7", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await process_frame
	main.mobs.spawning = false
	main.mobs.clear()
	main.weather.set("rain", 0.0)
	p = main.player
	p.flying = true
	out = OS.get_environment("SHOT_OUT")
	var w = main.world
	var cx := 0
	var cz := 0
	t = 0.5
	await _settle()
	var y0: int = w.gen.surface_height(cx, cz) + 1
	for x in range(cx - 18, cx + 18):
		for z in range(cz - 18, cz + 18):
			for y in range(y0 - 3, y0):
				w.set_block(x, y, z, Blocks.STONE)
			for y in range(y0, y0 + 12):
				w.set_block(x, y, z, Blocks.AIR)
	var B := func(x: int, y: int, z: int, b: int) -> void: w.set_block(cx + x, y0 + y, cz + z, b)
	# wall along x at z=-6, 3 high; pillars in a row at z=0; an overhang (roof slab) at z=-5..-4 off the wall top
	for x in range(-10, 11):
		for y in 3: B.call(x, y, -6, Blocks.STONE)
		B.call(x, 3, -5, Blocks.PLANKS)
		B.call(x, 3, -4, Blocks.PLANKS)
	for x in range(-10, 11, 3):
		for y in 4: B.call(x, y, 2, Blocks.LOG)
	# inside corner: a 3-high box open on two sides at x 12..15, z -6..-3
	for i in 4:
		for y in 3:
			B.call(12 + i, y, -6, Blocks.PLANKS)
			B.call(12, y, -6 + i, Blocks.PLANKS)
	# leaf canopy on a trunk at (-14, *, 8)
	for y in 4: B.call(-14, y, 8, Blocks.LOG)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for y in range(3, 6):
				if abs(dx) + abs(dz) + (y - 3) < 5: B.call(-14 + dx, y, 8 + dz, Blocks.LEAVES)
	B.call(-14, 3, 8, Blocks.LOG)
	# snow patch at x 6..14, z 8..14 (snowy grass top)
	for x in range(6, 15):
		for z in range(8, 15):
			B.call(x, -1, z, Blocks.SNOW_GRASS)
	# pool 8x8 at x -6..1, z 8..15, 2 deep, with a pillar standing in it near the camera side
	for x in range(-6, 2):
		for z in range(8, 16):
			B.call(x, -1, z, Blocks.WATER)
			B.call(x, -2, z, Blocks.WATER)
	for y in range(-2, 4): B.call(-2, y, 9, Blocks.LOG)
	await _settle()
	var c := Vector3(cx + 0.5, y0, cz + 0.5)
	# 1. cascade seams: low morning sun, standing on the floor looking long down the pillar row and out over terrain
	t = 0.33
	_look(c + Vector3(-17, 1.7, 3.5), c + Vector3(40, 0, 3.5))
	await _shot("1_cascades")
	# 2. acne and floating shadows: 45-degree-ish sun, close on the wall, its overhang and a pillar base
	t = 0.375
	_look(c + Vector3(-3, 2.2, 0.5), c + Vector3(1, 0.5, -5.5))
	await _shot("2_acne_wall")
	_look(c + Vector3(-1.5, 1.4, 4.5), c + Vector3(1, 0.0, 2.5))
	await _shot("2_acne_pillar")
	_look(c + Vector3(-6, 12, 8), c + Vector3(0, 0, 0))
	await _shot("2_top")   # from above: every pillar's shadow, where it meets the base (floating?), the wall face (acne?)
	# 3. shimmer: the same view nudged 3 cm sideways (the diff shows crawling shadow texels)
	_look(c + Vector3(-1.5 + 0.03, 1.4, 4.5), c + Vector3(1 + 0.03, 0.0, 2.5))
	await _shot("3_shimmer_b")
	# 4. SSAO halos (leaves) and double AO (inside corner), SSAO on then off
	t = 0.5
	for on in [true, false]:
		settings.set_value("ssao", on)
		var tag := "on" if on else "off"
		_look(c + Vector3(-10, 3.0, 8.5), c + Vector3(-14, 3.5, 8.5))
		await _shot("4_ssao_leaves_" + tag)
		_look(c + Vector3(16.5, 2.4, -1.5), c + Vector3(12.5, 0.2, -5.5))
		await _shot("4_ssao_corner_" + tag)
	settings.set_value("ssao", true)
	# 5. glow: noon, snow patch and a bright sky, glow on then off
	for on in [true, false]:
		settings.set_value("glow", on)
		_look(c + Vector3(10, 4.0, 2), c + Vector3(10, 1.0, 20))
		await _shot("5_glow_" + ("on" if on else "off"))
	settings.set_value("glow", true)
	# 6. Mirror water: low across the pool with the pillar in front; then turned so the pool runs to the screen edge
	t = 0.42
	_look(c + Vector3(-2.5, 1.0, 6.5), c + Vector3(-2.5, -0.5, 16))
	await _shot("6_water_ghost")
	_look(c + Vector3(3.5, 1.2, 7.5), c + Vector3(-8, -0.8, 13))
	await _shot("6_water_edge")
	# 7. far terrain band: dusk, 40 blocks up, looking at the horizon away from the sun
	t = 0.74
	var top: int = w.gen.surface_height(cx, cz)
	_look(Vector3(cx + 0.5, top + 40, cz + 0.5), Vector3(cx + 0.5 - 300, top, cz + 0.5))
	await _settle()
	await _shot("7_far_band")
	print("GFX7 done %s" % OS.get_environment("PRESET"))
	game.quit_to_menu()
	await process_frame
	game.delete_world(info.id)
	quit()
