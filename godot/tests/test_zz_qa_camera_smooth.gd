extends RefCounted
## Mike's high-FPS judder find (2026-12-22), kept fixed: movement runs at 60 physics ticks a second, so above 60 fps
## the camera used to hold still on most frames and then jump (at 144 fps it didn't move on 141 of 240 frames while
## walking). Player.view_pos draws the camera and the body between the last two physics positions; teleports snap.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func test_view_pos_between_ticks_and_snaps() -> String:
	var p := Player.new()
	var err := ""
	p.position = Vector3(10, 64, 10)
	p._prev_pos = Vector3(9, 64, 10)
	var mid := p.view_pos(0.25)
	if mid.distance_to(Vector3(9.25, 64, 10)) > 1e-4:
		err = "a quarter into the tick it drew you at %s, wanted (9.25, 64, 10)" % mid
	elif p.view_pos(0.0).distance_to(p._prev_pos) > 1e-4 or p.view_pos(1.0).distance_to(p.position) > 1e-4:
		err = "the ends of the tick don't match where it started and ended"
	else:
		p._prev_pos = Vector3(10, 64, 60)   # 50 blocks in one tick: a teleport
		if p.view_pos(0.5).distance_to(p.position) > 1e-4:
			err = "a teleport was slid across (drawn at %s), not drawn at once" % p.view_pos(0.5)
		else:
			p.spawn_at(Vector3(0, 80, 0))
			if p.view_pos(0.5).distance_to(Vector3(0, 80, 0)) > 1e-4:
				err = "spawn_at didn't settle the view at the spawn point"
	p.free()
	return err

func test_camera_moves_every_frame_at_144() -> String:
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA camera smooth", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var old_fps := Engine.max_fps
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		err = await _run(main)
	Engine.max_fps = old_fps
	main.player.view_mode = 0
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return err

func _run(main: Node) -> String:
	var p: Player = main.player
	main.mobs.spawning = false
	p.flying = true
	# flying level off a hilltop you've touched: you no longer stand on it
	p.spawn_at(p.position + Vector3(0, 12, 0))
	p.vel = Vector3.ZERO
	p.on_ground = true
	for i in 3: await tree.physics_frame
	if p.on_ground: return "flying level, 12 blocks up, it still says you stand on the ground"
	Engine.max_fps = 144
	# walk east at 4.3 m/s, moved once per physics tick right after the player's own tick, as its movement is
	var scr := GDScript.new()
	scr.source_code = "extends Node\nvar p: Node3D\nfunc _physics_process(_dt: float) -> void:\n\tp.position.x += 4.3 / 60.0\n"
	scr.reload()
	var mover := Node.new()
	mover.set_script(scr)
	mover.set("p", p)
	mover.process_physics_priority = 1000
	tree.root.add_child(mover)
	var err := ""
	for vm in [0, 1]:
		p.view_mode = vm
		await _frames(20)
		var last := p.camera.global_position
		var still := 0
		var body_still := 0
		var body_last: Vector3 = main.view._body_root.global_position
		var n := 0
		var t := Time.get_ticks_msec()
		while n < 144 and Time.get_ticks_msec() - t < 10000:
			await tree.process_frame
			var now := p.camera.global_position
			if now.distance_to(last) < 1e-5: still += 1
			last = now
			var b: Vector3 = main.view._body_root.global_position
			if b.distance_to(body_last) < 1e-5: body_still += 1
			body_last = b
			n += 1
		# a frame can land exactly on a tick now and then; before the fix it was over half of them
		if still > n / 10:
			err = "view %d: the camera held still on %d of %d frames at 144 fps while walking" % [vm, still, n]
			break
		if vm == 1 and body_still > n / 10:
			err = "third person: the body held still on %d of %d frames" % [body_still, n]
			break
	mover.queue_free()
	if err != "":
		return err
	# a teleport is drawn at once: 40 blocks away, the very next frame
	p.view_mode = 0
	var to := p.position + Vector3(40, 0, 0)
	p.position = to
	await tree.physics_frame
	await tree.process_frame
	var cam_feet := p.camera.global_position - Vector3(0, p.camera.position.y, 0)
	if Vector2(cam_feet.x - to.x, cam_feet.z - to.z).length() > 0.5:
		return "after a 40-block teleport the camera was %.1f blocks from you on the next frame" % Vector2(cam_feet.x - to.x, cam_feet.z - to.z).length()
	return ""
