extends RefCounted
## QA, third-person aim pose (player_view.gd _pose_body + mob_model.gd "player" arms): in the behind and
## front views, with a gun aimed the right arm (and so the gun in the fist), with a bow drawn the arrow, points
## where the player looks, looking up, level and down. Carried at the hip it isn't raised all the way.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _id(k: String) -> int:
	return int(Data.item_ids[k])

## the right arm's direction in the world, shoulder to fist (the arm hangs along -Y at rest)
func _arm_dir(view: PlayerView) -> Vector3:
	var body: MobModel = view._body
	for i in body.parts.size():
		if i == body.hand_bone():
			var b: Basis = body.skel.global_transform.basis * body.skel.get_bone_global_pose(i).basis
			return (b * Vector3.DOWN).normalized()
	return Vector3.ZERO

func test_arm_follows_the_aim_in_third_person() -> String:
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA aim pose", "5150", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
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
	var view: PlayerView = main.view
	var inv: Inventory = main.inventory
	p.flying = true
	main.mobs.clear()
	inv.slots[0] = Items.mk_stack(_id("SIDEARM"))
	inv.slots[1] = Items.mk_stack(_id("BOW"))
	inv.add(_id("ARROW"), 16)
	var report: Array = []
	for vm in [1, 2]:
		p.view_mode = vm
		for item in [0, 1]:
			main.interaction.select(item)
			await _frames(10)
			for pitch in [-0.9, 0.0, 0.9]:
				p.pitch = pitch
				p.yaw = 0.7
				Input.action_press("use")
				await _frames(60)
				# (the bow is in the left hand, and the right one pulls: there it's the arrow that has to point)
				var arm := _arm_dir(view) if item == 0 else -view._tp_bow.arrow.global_basis.z.normalized()
				if item == 1 and not view._tp_bow.arrow.is_visible_in_tree(): return "no arrow on the bow in the body's hands"
				var ang := rad_to_deg(arm.angle_to(p.look_dir()))
				var what := "%s, %s view, pitch %.1f" % ["gun aimed" if item == 0 else "bow drawn", "behind" if vm == 1 else "front", pitch]
				report.append("%s: %.0f°" % [what, ang])
				if arm == Vector3.ZERO:
					return "no right arm bone found"
				if ang > (20.0 if item == 0 else 8.0):
					return "%s: it points %.0f° away from where you look (arm %s, look %s)" % [what, ang, arm, p.look_dir()]
				Input.action_release("use")
				await _frames(30)
				if item == 0 and pitch >= 0.0:
					# at the hip: carried half raised, clearly lower than the aim
					var hip := rad_to_deg(_arm_dir(view).angle_to(p.look_dir()))
					if hip < ang + 10.0:
						return "%s: at the hip the arm is still raised (%.0f° from the look, %.0f° aimed)" % [what, hip, ang]
	print("  QA aim pose: ", ", ".join(report))
	return ""
