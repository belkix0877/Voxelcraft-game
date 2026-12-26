extends Node
## THE BEFORE-AND-AFTER RIG: pictures of fixed spots in one fixed world (seed 4242), the same camera, hour and weather
## every time, so two builds can be laid side by side. It asks nothing of the build but the game's own parts, and holds no
## class name, so it runs on old source too. run.sh starts it (see README.md); spots.json says where and when.
## Nothing is drawn while the world loads (drawing in software is slow), only the frames before each picture.
##   SET = name:value,... settings changed on top of the preset · FILM = pictures of a short walk (spots with "walk")
##   MEASURE = frames to time at each spot (default 0: only worth it on a real graphics card)
##   GEN = 3: the land as an older build laid it out (1.2.0 and before: 3), so that a newer one shows the very same place
##   a spot's "yd": the day of the year, 0 .. 59, in builds that have one: snow, leaves and ice as they are then
##   OUT = folder · PRESET = low, medium, high or ultra · ONLY = comma list of spots (default all) · SPOTS = another list
## Creatures, birds of passage and the interface are left out, dynamic resolution is off and the clouds are held still.
## Writes <spot>.png and <spot>.json (frame time, draw calls, triangles) and nothing else: the world is thrown away.

const SEED := "4242"          # (SEED=... looks at another world, for choosing places)

var main: Node
var game: Node
var settings: Node
var spots: Array = []
var now := {}

func env(k: String, def := "") -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else def

func begin(tree: SceneTree, list_path: String) -> void:
	game = tree.root.get_node("Game")
	settings = tree.root.get_node("Settings")
	settings.hold_saves = true
	settings.apply_preset(env("PRESET", "medium"))
	for kv in [["dynamic_resolution", false], ["view_bobbing", false], ["controls_hint", false], ["vsync", false], ["fps_cap", 0], ["fov", float(env("FOV", "75"))]]:
		settings.set_value(kv[0], kv[1])
	for kv in env("SET").split(",", false):          # SET=ssao:false,shadows:ultra: the preset with a few things changed
		var to := kv.get_slice(":", 1)
		settings.set_value(kv.get_slice(":", 0), to == "true" if to in ["true", "false"] else (int(to) if to.is_valid_int() else to))
	RenderingServer.render_loop_enabled = false
	var only := env("ONLY").split(",", false)
	for s in JSON.parse_string(FileAccess.get_file_as_string(list_path)):
		if only.is_empty() or only.has(String(s.name)):
			spots.append(s)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	var info: Dictionary = game.create_world("Looks", env("SEED", SEED), "creative", {})
	if env("GEN") != "": info.gen = int(env("GEN"))
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await tree.process_frame
	# the last word before each frame is drawn: whatever moves by the clock is put where it always is
	RenderingServer.frame_pre_draw.connect(_hold)
	main.mobs.spawning = false
	for s in spots:
		await _take(tree, s)
	RenderingServer.frame_pre_draw.disconnect(_hold)
	game.quit_to_menu()
	await tree.process_frame
	game.delete_world(info.id)
	tree.quit()

func _hold() -> void:
	if now.is_empty() or main.player == null:
		return
	var clouds = main.weather.get("_cloud_mat")
	if clouds is ShaderMaterial:
		clouds.set_shader_parameter("offset", Vector2(float(now.get("clouds", 40.0)), 0.0))
	for c in main.player.get_viewport().get_camera_3d().get_children():
		if c is Node3D: c.visible = false          # the hand and what it holds
	# your shadow, and the frame round the block you look at
	for of in [main.player, main.get("view"), main.get("player_view"), main.get("interaction")]:
		if of is Node:
			for c in of.find_children("*", "GeometryInstance3D", true, false): c.visible = false
			if of.get("_outline") is Node3D: of.get("_outline").visible = false

func _pin(s: Dictionary) -> void:
	main.time_of_day = float(s.time)
	game.time_of_day = float(s.time)
	main.weather.rain = float(s.get("rain", 0.0))
	main.weather.target = float(s.get("rain", 0.0))
	main.weather.timer = 999.0
	main.weather.flash = 0.0
	main.weather.set("_thunder_t", 99.0)
	var p: Node3D = main.player
	p.flying = true
	p.vel = Vector3.ZERO
	p.position = Vector3(s.eye[0], float(s.eye[1]) - 1.62, s.eye[2])
	p.yaw = deg_to_rad(float(s.yaw))
	p.pitch = deg_to_rad(float(s.pitch))
	main.mobs.clear()
	for l in get_tree_layers():
		l.visible = false

func get_tree_layers() -> Array:
	return main.get_tree().root.find_children("*", "CanvasLayer", true, false)

func _frames(tree: SceneTree, s: Dictionary, n: int) -> void:
	for i in n:
		_pin(s)
		await tree.process_frame

func _take(tree: SceneTree, s: Dictionary) -> void:
	now = s
	var dim := String(s.get("dim", "over"))
	if main.dims.dim != dim:
		main.dims.travel(dim)
		while main.dims.traveling or game.state != game.State.PLAYING:
			await tree.process_frame
		main.mobs.spawning = false
	if String(s.get("up", "")) != "":          # (while choosing spots: so many blocks above the ground there)
		s.eye[1] = maxf(main.world.gen.surface_height(floori(s.eye[0]), floori(s.eye[2])), 46.0) + float(s.up)
	var year = main.get("seasons")
	if year != null and s.has("yd"):
		_pin(s)
		year.from = int(s.yd)
		main.day = 1
		year.move(1.0 + float(s.time), main.player.position, dim == "over")
		year.settle()
	await _settle(tree, s)
	if year != null and s.has("yd"): await _frames(tree, s, 400)          # (lakes freeze a few chunks at a time)
	for b in s.get("blocks", []):
		main.world.set_block(int(b[0]), int(b[1]), int(b[2]), int(b[3]))
	# torches: [blocks ahead, blocks to the right], each on the floor it finds there
	var yaw := deg_to_rad(float(s.yaw))
	for t in s.get("torches", []):
		var at := Vector3(s.eye[0], s.eye[1], s.eye[2]) + Vector3(-sin(yaw), 0, -cos(yaw)) * float(t[0]) + Vector3(cos(yaw), 0, -sin(yaw)) * float(t[1])
		var c := Vector3i(at.floor())
		if main.world.is_solid(c.x, c.y, c.z): continue
		while c.y > 2 and not main.world.is_solid(c.x, c.y - 1, c.z): c.y -= 1
		if main.world.get_block(c.x, c.y, c.z) == 0: main.world.set_block(c.x, c.y, c.z, 38)
	if s.has("blocks") or s.has("torches"):
		await _settle(tree, s)
	await _frames(tree, s, 90 if float(s.get("rain", 0.0)) > 0.0 else 30)          # (rain needs a moment to fall)
	RenderingServer.render_loop_enabled = true
	await _frames(tree, s, 6)
	var vp := main.get_tree().root
	vp.get_texture().get_image().save_png(env("OUT", ".") + "/%s.png" % s.name)
	# FILM=n: n pictures more while walking "walk" blocks ahead, for what only shows in motion (shimmer, swimming depth)
	var film := int(env("FILM", "0")) if s.has("walk") else 0
	# ("aside": while walking you look so many degrees off the way you go, as along a wall)
	var from: Array = s.eye.duplicate()
	var way := yaw + deg_to_rad(float(s.get("aside", 0.0)))
	for i in film:
		s.eye = [from[0] - sin(way) * float(s.walk) * (i + 1) / film, from[1], from[2] - cos(way) * float(s.walk) * (i + 1) / film]
		await _frames(tree, s, 1)
		vp.get_texture().get_image().save_png(env("OUT", ".") + "/%s_%03d.png" % [s.name, i])
	s.eye = from
	var measure := int(env("MEASURE", "0"))
	var t0 := Time.get_ticks_usec()
	await _frames(tree, s, measure)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / maxi(measure, 1)
	var note := {"spot": s.name, "preset": env("PRESET", "medium"), "ms": snappedf(ms, 0.01), "eye": s.eye,
		"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"on": RenderingServer.get_video_adapter_name(), "version": ProjectSettings.get_setting("application/config/version")}
	var f := FileAccess.open(env("OUT", ".") + "/%s.json" % s.name, FileAccess.WRITE)
	f.store_string(JSON.stringify(note))
	RenderingServer.render_loop_enabled = false
	print("LOOK %s %.1f ms, %d draws, %d triangles" % [s.name, ms, note.draws, note.triangles])

func _settle(tree: SceneTree, s: Dictionary) -> void:
	var t0 := Time.get_ticks_msec()
	await _frames(tree, s, 20)
	while Time.get_ticks_msec() - t0 < 150000:
		var m: Vector2i = main.world.meshed_around(main.player.position, main.world.render_distance - 1, true)
		var far_jobs: int = main.far.pending_jobs() if main.far != null else 0
		if m.x >= m.y and main.world.pending_jobs() == 0 and far_jobs == 0:
			break
		await _frames(tree, s, 5)
	await _frames(tree, s, 20)
