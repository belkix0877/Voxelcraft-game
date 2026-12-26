extends RefCounted
## the zombie's death: knees first, then its whole length onto its face, the arm it reached with last

class Walker extends Node3D:          # what MobModel reads of a creature
	var type := "zombie"; var yaw := 0.0; var hspeed := 0.0; var speed := 2.3; var dead := 0.0; var hurt := 0.0; var burn := 0.0
	var sheared := false; var size := 2; var vel_y := 0.0; var on_ground := true; var chasing := false; var looking := false
	var look_at := Vector3.ZERO; var head_y := 1.6; var attack_anim := 0.0; var draw := 0.0; var sky := 1.0; var blk := 0.0
	var lies := 3.0; var body := {"pos": Vector3.ZERO}

func _span(m: MobModel, tag: String) -> Vector2:
	var i := m.part_index(tag)
	var o := Vector2(INF, -INF)
	for k in 8:
		var y: float = (m.skel.get_bone_pose(i) * (m.parts[i].box as AABB).get_endpoint(k)).y
		o = Vector2(minf(o.x, y), maxf(o.y, y))
	return o

func test_knees_then_face_then_arm() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	for side in [-1.0, 1.0]:
		for hunts in [false, true]:
			var a := Walker.new()
			tree.root.add_child(a)
			var m := MobModel.new("zombie")
			a.add_child(m)
			m._side = side
			a.chasing = hunts
			a.looking = hunts
			a.look_at = Vector3(0, 1.6, 2)
			for i in 90: m.animate(a, 1.0 / 60)
			a.looking = false
			var lead := "armR" if side > 0.0 else "armL"
			var err := ""
			var knees := -1.0
			var face := -1.0
			var arm := -1.0
			var was := []
			for tag in ["A", "B", "torso", "head", "armL", "armR"]: was.append(m.skel.get_bone_pose_position(m.part_index(tag)))
			for f in 170:
				a.dead += 1.0 / 60
				m.animate(a, 1.0 / 60)
				var k := 0
				for tag in ["A", "B", "torso", "head", "armL", "armR"]:
					var at := m.skel.get_bone_pose_position(m.part_index(tag))
					if err == "" and at.distance_to(was[k]) > 0.3: err = "%s jumps %.2f in frame %d" % [tag, at.distance_to(was[k]), f]
					was[k] = at
					var low := _span(m, tag).x
					if err == "" and low < (-0.06 if a.dead > 0.02 else -1.0): err = "%s is %.2f under the ground at %.2f s" % [tag, -low, a.dead]
					k += 1
				if knees < 0.0 and m.skel.get_bone_pose_position(m.part_index("torso")).y < 0.42: knees = a.dead
				if face < 0.0 and _span(m, "torso").y < 0.45: face = a.dead
				if _span(m, lead).y > 0.45: arm = a.dead          # (the last moment it's up)
			for tag in ["torso", "head", lead]:
				if err == "" and _span(m, tag).y > 0.62: err = "%s doesn't lie: %.2f high" % [tag, _span(m, tag).y]
			a.free()
			if err != "": return err
			if knees < 0.0 or face < knees + 0.3 or arm < face: return "knees %.2f, face %.2f, arm %.2f s" % [knees, face, arm]
	return ""
