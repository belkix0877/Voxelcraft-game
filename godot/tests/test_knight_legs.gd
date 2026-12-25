extends RefCounted
## The Barrow Knight's knees: whatever it does, one foot is on the ground and neither is in it, the shins stay on their thighs,
## the knees bend one way only, and nothing jerks as it goes from one thing to the next.

class Stand extends Node3D:
	var type := "knight"
	var dead := 0.0
	var yaw := 0.0
	var hspeed := 0.0
	var speed := 2.2
	var hurt := 0.0
	var attack_anim := 0.0
	var looking := false
	var look_at := Vector3.ZERO
	var head_y := 1.7
	var on_ground := true
	var vel_y := 0.0
	var size := 1
	var sky := 1.0
	var sheared := false
	var raise := 0.0
	var guard := 0.0
	var slump := 0.0
	var draw := 0.0
	var blk := 0.0
	var burn := 0.0
	var chasing := false

func _low(m: MobModel, tag: String) -> float:
	var i := m.part_index(tag)
	var low := INF
	for e: Vector3 in m.parts[i].ends: low = minf(low, (m.skel.get_bone_pose(i) * ((m.parts[i].box as AABB).get_center() + e)).y)
	return low

func test_its_feet_are_on_the_ground() -> String:
	var m := MobModel.new("knight")
	if m.part_index("KA") < 0: return "no knees"
	var s := Stand.new()
	var was := {}
	var err := ""
	var bent := 0.0
	# [seconds, speed, shield, blade up, stunned]
	for act: Array in [[1.0, 0.0, 0, 0, 0], [2.0, 2.2, 0, 0, 0], [1.0, 2.2, 1, 0, 0], [1.0, 0.0, 1, 0, 0], [1.0, 8.0, 1, 0, 0], [1.5, 0.0, 0, 0, 1], [1.0, 0.0, 0, 1, 0], [0.5, 0.0, 0, 0, 0]]:
		s.hspeed = act[1]
		for f in int(float(act[0]) * 60):
			s.guard = move_toward(s.guard, act[2], 0.08)
			s.raise = move_toward(s.raise, act[3], 0.05)
			s.slump = move_toward(s.slump, act[4], 0.066)
			m.animate(s, 1.0 / 60)
			var foot := m.position.y + minf(_low(m, "KA"), _low(m, "KB"))
			if foot < -0.02 or foot > 0.03: err = "%s: its lower foot is %.3f high" % [act, foot]
			for k: Array in [["A", "KA"], ["B", "KB"]]:
				var th := m.skel.get_bone_pose(m.part_index(k[0]))
				var sh := m.skel.get_bone_pose(m.part_index(k[1]))
				if (th * Vector3(0, -0.47, 0)).distance_to(sh.origin) > 0.002: err = "%s: the shin comes off" % [act]
				var bend := (th.basis.inverse() * sh.basis).get_euler().x
				if bend < -0.01: err = "%s: the knee bends the wrong way, %.2f" % [act, bend]
				bent = maxf(bent, bend)
				if was.has(k[1]) and (m.walk < 0.5 or s.hspeed < 3.0 and s.hspeed > 0.0) and (was[k[1]] as Vector3).distance_to(sh.origin) > 0.09: err = "%s: the knee jumps %.2f in a frame" % [act, (was[k[1]] as Vector3).distance_to(sh.origin)]
				was[k[1]] = sh.origin
			if err != "": break
		if err != "": break
	m.free()
	s.free()
	if err != "": return err
	return "" if bent > 0.7 else "its knees hardly bend: %.2f" % bent
