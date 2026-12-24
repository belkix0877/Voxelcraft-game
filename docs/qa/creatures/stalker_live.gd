extends SceneTree
## OUT=folder: a live stalker on a grass platform: a gust frame by frame (gust.png), then SECS of it hunting you
var main; var game; var hits := []; var t := 0.0
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); var se = root.get_node("Settings"); se.apply_preset("medium"); se.set_value("render_distance", 3)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("st_live", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); var p = main.player; var w = main.world; var c := Vector3i(floori(p.position.x), 100, floori(p.position.z))
	for i in 120: await process_frame
	for x in range(-12, 13): for z in range(-12, 13): w.set_block(c.x + x, 99, c.z + z, 2)
	p.spawn_at(Vector3(c) + Vector3(0.5, 0, 7.5)); p.yaw = 0.0; p.pitch = -0.05
	for i in 60: main.time_of_day = 0.4; await process_frame
	var b = main.mobs.spawn("stalker", Vector3(c) + Vector3(-3.5, 0, 1.5))
	for i in 30: main.time_of_day = 0.4; await process_frame
	b.gust = 0.0
	var shots: Array[Image] = []
	for n in root.find_children("*", "CanvasLayer", true, false): n.visible = false
	if OS.get_environment("ONLY") != "x": await _hunt(c, p, b); return
	var from: Vector3 = b.body.pos
	var hide = main.get_node_or_null("HUD")
	# a gust from the left to the right of the view
	b.gust = 0.65; b.attack_cd = 9.0; b.place(Vector3(c) + Vector3(3.5, 0, 2.5)); b._feathers(from, b.body.pos); main.mobs.sfx("stalker_gust", from, 1.0)
	for k in 8:
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
		for i in 6: main.time_of_day = 0.4; await process_frame
	var W := shots[0].get_width(); var H := shots[0].get_height()
	var sheet := Image.create(W * 2, H * 4, false, shots[0].get_format())
	for k in 8: sheet.blit_rect(shots[k], Rect2i(0, 0, W, H), Vector2i((k % 2) * W, (k / 2) * H))
	sheet.save_png(OS.get_environment("OUT") + "/gust.png")
	quit()
func _hunt(c, p, b) -> void:
	root.get_node("Events").on("player_damage", func(d): hits.append([snappedf(t, 0.01), d.get("cause")]))
	var gusts := []; var was := 0.0
	p.spawn_at(Vector3(c) + Vector3(0.5, 0, 0.5))
	while t < 25.0:
		main.survival.health = 20.0; main.time_of_day = 0.4
		if fposmod(t, 6.0) < 0.016 and t > 1.0: b.hp = 30.0; main.mobs.hit(b, 2.0, p.position, false)
		if Vector2(p.position.x - c.x, p.position.z - c.z).length() > 4.0: p.spawn_at(Vector3(c) + Vector3(0.5, 0, 0.5))
		if b.gust > was: gusts.append(snappedf(t, 0.01))
		was = b.gust; t += 1.0 / 60.0; await process_frame
	printerr("farm_moves LIVE gusts %s hits %s at %s, player at %s" % [gusts, hits, b.body.pos - Vector3(c), p.position - Vector3(c)]); quit()
