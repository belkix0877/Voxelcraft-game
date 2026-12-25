extends RefCounted
## the Barrow Knight's end: down on one knee with its blade in the floor, then dust from the helmet down, the blade last

const KnightFall = preload("res://entities/knight_fall.gd")

func test_it_kneels_on_its_blade() -> String:
	var m := MobModel.new("knight")
	var f := KnightFall.new(m.parts, m.skel)
	for i in 90: f.apply(m.skel, i / 60.0)
	var low := {}
	for i in m.parts.size():
		low[m.parts[i].tag] = INF
		for k in 8: low[m.parts[i].tag] = minf(low[m.parts[i].tag], (m.skel.get_bone_pose(i) * (m.parts[i].box as AABB).get_endpoint(k)).y)
	var near := INF
	for tag in ["B", "KB"]:
		var i := m.part_index(tag)
		var box: AABB = m.parts[i].box
		for k in 125:
			var at := m.skel.get_bone_pose(i) * (box.position + box.size * Vector3(k % 5, k / 5 % 5, k / 25) * 0.25)
			near = minf(near, Vector2(at.x, at.z).distance_to(KnightFall.BLADE_AT))
	var arm := m.skel.get_bone_pose(m.part_index("armR"))
	var tip := arm * Vector3(0, -0.76, 1.45)
	var hand := arm * Vector3(0, -0.76, 0.0)
	var hips := m.skel.get_bone_pose(m.part_index("torso")).origin.y
	m.free()
	if near < 0.18: return "a bit of its shin would outlast it with the blade: %.2f from it" % near
	if hips > 0.6: return "it doesn't go down: hips at %.2f" % hips
	if low.KA < -0.06 or low.KB < -0.06 or low.KB > 0.05: return "its shins are %.2f and %.2f high" % [low.KA, low.KB]
	if low.A < -0.06 or low.torso < 0.2: return "its knee is %.2f, its plate %.2f high" % [low.A, low.torso]
	if tip.y > 0.0 or tip.y < -0.5: return "the blade's tip is %.2f high" % tip.y
	if hand.y - tip.y < 1.4: return "the blade leans"
	if Vector2(tip.x, tip.z).distance_to(KnightFall.BLADE_AT) > 0.08: return "the blade stands at %s" % tip
	return ""

## as mob.gdshader reckons it
func _left(at: Vector3, t: float, grain: float) -> bool:
	var there := Vector2(at.x, at.z).distance_to(KnightFall.BLADE_AT) < 0.18 and at.y < 1.33
	return KnightFall.crumbled(t) >= 8.0 or KnightFall.crumbled(t) + grain * 0.3 >= at.y - (KnightFall.LONGER if there else 0.0)

func test_dust_from_the_top_and_the_blade_last() -> String:
	var helmet := Vector3(0, 1.9, 0.2)
	var crest := Vector3(0, 1.45, 0.6)
	var belt := Vector3(0, 0.6, 0.1)
	var foot := Vector3(0.1, 0.0, 0.3)
	var hilt := Vector3(0.1, 1.3, 0.8)
	var tip := Vector3(0.1, 0.0, 0.8)
	for p in [helmet, crest, belt, foot, hilt, tip]:
		if not _left(p, KnightFall.DUST - 0.01, 0.0): return "it crumbles before it kneels"
		if _left(p, KnightFall.LAST, 1.0): return "something is left of it: %s" % p
	if _left(helmet, 2.2, 1.0) or not _left(belt, 2.2, 0.0): return "it doesn't go from the top"
	if _left(crest, 2.8, 1.0): return "its crest hangs in the air"
	if _left(foot, KnightFall.GONE, 1.0): return "its foot is still there"
	if not _left(hilt, KnightFall.BLADE, 0.0): return "the blade doesn't outlast it"
	if Mob.LIES.get("knight", 1.0) < KnightFall.LAST: return "it's taken away too early"
	var sh := FileAccess.get_file_as_string("res://entities/mob.gdshader")
	return "" if sh.contains("left += %.1f;" % KnightFall.LONGER) else "the shader reckons it differently"
