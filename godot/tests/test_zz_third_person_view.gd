extends RefCounted
## Third person (F5): behind you the camera stands over your shoulder and the crosshair is drawn over what your aim
## line meets; in the front view there's no crosshair; back in first person it's in the middle again. A long gun is
## carried across the body, not hanging muzzle-down, and lies along the aim when you raise it.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func test_crosshair_and_carried_gun() -> String:
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Third person", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := "never reached PLAYING"
	if Game.state == Game.State.PLAYING:
		err = await _run(main)
	Input.action_release("use")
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
	p.position.y += 12.0
	p.yaw = 0.6
	p.pitch = -0.7      # down at the ground, so the aim line meets something
	main.inventory.slots[0] = Items.mk_stack(int(Data.item_ids.REPEATER))
	main.inventory.changed()
	main.interaction.select(0)
	var sent: Array = [Vector2.INF]
	var on_cross := func(d: Dictionary) -> void: sent[0] = d.at
	Events.on("crosshair", on_cross)
	p.view_mode = 1
	await _frames(60)
	var err := _behind(main, p, sent[0])
	if err == "":
		p.view_mode = 2
		await _frames(5)
		if (sent[0] as Vector2).x >= 0.0: err = "the front view still shows a crosshair"
	if err == "":
		p.view_mode = 0
		await _frames(5)
		if sent[0] != Vector2(0.5, 0.5): err = "first person: the crosshair is at %s, not the middle" % sent[0]
	Events.off("crosshair", on_cross)
	return err

func _behind(main: Node, p: Player, cross: Vector2) -> String:
	var eye := p.eye_position()
	var hit: Dictionary = main.world.raycast(eye, p.look_dir(), Player.AIM_FAR)
	if hit.is_empty(): return "the aim line met nothing: the check needs ground"
	var at: Vector3 = eye + p.look_dir() * float(hit.dist)
	var size: Vector2 = p.camera.get_viewport().get_visible_rect().size
	if (cross * size).distance_to(p.camera.unproject_position(at)) > 12.0:
		return "behind: the crosshair is at %s, what you'd hit is at %s" % [cross * size, p.camera.unproject_position(at)]
	# to the right of you, by most of SHOULDER (less if a wall is close)
	var right := Vector3(cos(p.yaw), 0, -sin(p.yaw))
	if (p.camera.global_position - eye).dot(right) < Player.SHOULDER * 0.8: return "the camera isn't over your shoulder"
	# the barrel (+z in the aimed pose's frame): forward and across, never hanging down
	var gun: Node3D = main.view._tp_gun
	if gun == null: return "no gun in the hand"
	var base := PlayerView.TP_GUN_BASE.basis
	var barrel := (gun.global_basis * (base.inverse() * Vector3.DOWN)).normalized()   # along the arm (-y) when aimed
	var ahead := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	if barrel.y < -0.6: return "the carried gun hangs muzzle-down (%s)" % barrel
	if barrel.dot(ahead) < 0.5: return "the carried gun doesn't point ahead (%s)" % barrel
	if barrel.dot(right) > -0.3: return "the carried gun isn't across the body (%s)" % barrel
	return ""
