extends RefCounted
## the skeleton comes apart when it dies: every bone on its own, down to the ground and no further, and the heap lies a while

const BonesFall = preload("res://entities/bones_fall.gd")

class Archer extends Node3D:          # what MobModel reads of a creature
	var type := "skeleton"; var yaw := 0.0; var hspeed := 0.0; var speed := 2.3; var dead := 0.0; var hurt := 0.0; var burn := 0.0
	var sheared := false; var size := 2; var vel_y := 0.0; var on_ground := true; var chasing := false; var looking := false
	var look_at := Vector3.ZERO; var head_y := 1.5; var attack_anim := 0.0; var draw := 0.0; var sky := 1.0; var blk := 0.0
	var kb := Vector2.ZERO; var lies := 4.5

## the lowest and highest corner of a part's box, in the model's space
func _span(m: MobModel, i: int) -> Vector2:
	var pose := m.skel.get_bone_pose(i)
	var o := Vector2(INF, -INF)
	for k in 8:
		var y: float = (pose * (m.parts[i].box as AABB).get_endpoint(k)).y
		o = Vector2(minf(o.x, y), maxf(o.y, y))
	return o

func test_the_bones_land_flat_and_never_sink() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	for n in 24:
		seed(n)
		var a := Archer.new()
		a.yaw = n * 0.7
		a.kb = Vector2.from_angle(n * 1.1) * 7.0
		tree.root.add_child(a)
		var m := MobModel.new("skeleton")
		a.add_child(m)
		for i in 30: m.animate(a, 1.0 / 60)
		var err := ""
		var was: Array[Transform3D] = []
		for i in m.parts.size(): was.append(m.skel.get_bone_pose(i))
		for f in 150:
			a.dead += 1.0 / 60
			m.animate(a, 1.0 / 60)
			for i in m.parts.size():
				var p := m.skel.get_bone_pose(i)
				if not p.is_finite(): err = "a bone is nowhere"
				elif f > 0 and p.origin.distance_to(was[i].origin) > 0.35: err = "%s jumps %.2f in a frame" % [m.parts[i].tag, p.origin.distance_to(was[i].origin)]
				elif f > 6 and _span(m, i).x < -0.03: err = "%s is %.2f under the ground, frame %d" % [m.parts[i].tag, -_span(m, i).x, f]
				was[i] = p
			if err != "": break
		for i in m.parts.size():
			var s := _span(m, i)
			if err == "" and s.x > 0.08: err = "%s hangs %.2f over the ground" % [m.parts[i].tag, s.x]
			if err == "" and s.y > (0.5 if m.parts[i].tag == "head" else 0.36): err = "%s doesn't lie down: it's %.2f high" % [m.parts[i].tag, s.y]
			var c: Vector3 = was[i] * (m.parts[i].box as AABB).get_center()
			if err == "" and Vector2(c.x, c.z).length() > 1.1: err = "%s goes %.2f away" % [m.parts[i].tag, Vector2(c.x, c.z).length()]
		a.free()
		if err != "": return "struck %d: %s" % [n, err]
	return ""

## it falls to the side away from the blow, wherever it's facing, and the skull to the near one
func test_it_falls_away_from_the_blow() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	for n in 8:
		var a := Archer.new()
		a.yaw = n * 0.8
		var way := Vector2(sin(a.yaw), cos(a.yaw)) * -7.0          # struck in front
		a.kb = way
		tree.root.add_child(a)
		var m := MobModel.new("skeleton")
		a.add_child(m)
		for i in 60: m.animate(a, 1.0 / 60)
		for f in 150:
			a.dead += 1.0 / 60
			m.animate(a, 1.0 / 60)
		var on := []
		for tag in ["torso", "head"]:
			var i := m.part_index(tag)
			var c: Vector3 = m.transform * m.skel.get_bone_pose(i) * (m.parts[i].box as AABB).get_center()
			on.append(Vector2(c.x, c.z).dot(way.normalized()))
		a.free()
		if on[0] < 0.15: return "facing %.1f, the ribs fall %.2f away from the blow" % [n * 0.8, on[0]]
		if on[1] > 0.0: return "facing %.1f, the skull goes with them" % (n * 0.8)
	return ""
