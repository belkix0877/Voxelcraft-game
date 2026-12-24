extends RefCounted
## How the stalker (a storm heron) moves: planted feet don't slide or sink, every joint stays joined, nothing jumps
## between two frames, its neck goes out to strike, it's out of sight while it's only feathers, and it folds down in death.
## (Its hunting and its gusts are in test_boss.gd.)

const DT := 1.0 / 60.0
const SM := MobModel.StalkerMoves

class Bird:
	var type := "stalker"
	var dead := 0.0
	var yaw := 0.0
	var hspeed := 0.0
	var speed := 3.2
	var size := 2
	var vel_y := 0.0
	var on_ground := true
	var looking := false
	var look_at := Vector3(0, 1.6, 6)
	var head_y := 2.1
	var global_position := Vector3.ZERO
	var draw := 0.0
	var attack_anim := 0.0
	var sheared := false
	var sky := 1.0
	var blk := 0.0
	var hurt := 0.0
	var burn := 0.0
	var max_hp := 30.0
	var chasing := false
	var gust := 0.0
	func unfolded() -> float: return clampf(1.0 - gust / 0.35, 0.0, 1.0)

func _spot(b: MobModel, tag: String, p: Vector3) -> Vector3:
	return b._heron.pose[SM.PARTS.find(tag)] * p

func test_it_has_every_part() -> String:
	var b := MobModel.new("stalker", 0.3)
	var missing := []
	for i in SM.PARTS.size():
		if b._heron.bone[i] < 0: missing.append(SM.PARTS[i])
	var n := b.parts.size()
	b.free()
	if not missing.is_empty(): return "no part called %s" % [missing]
	if n != SM.PARTS.size(): return "%d parts, but %d are moved" % [n, SM.PARTS.size()]
	return ""

func test_feet_hold_the_ground() -> String:
	for speed: float in [0.8, 1.6, 3.2, 4.0]:
		var b := MobModel.new("stalker", 0.3); var m := Bird.new()
		m.hspeed = speed
		for n in 90: b.animate(m, DT)
		var back := 0.0; var frames := 0; var low := 9.0; var high := -9.0
		var was := _spot(b, "footL", Vector3.ZERO)
		for n in 400:
			b.animate(m, DT)
			var now := _spot(b, "footL", Vector3.ZERO)
			var c := fposmod(b.phase / TAU - 0.25, 1.0)
			if c > 0.08 and c < 0.45:
				back += was.z - now.z
				frames += 1
				low = minf(low, now.y); high = maxf(high, now.y)
			was = now
		b.free()
		var v := back / (frames * DT)
		if absf(v - speed) > speed * 0.12: return "at %.1f blocks a second a planted foot goes back at %.2f" % [speed, v]
		if low < 0.02 or high > 0.075: return "at %.1f blocks a second a planted foot is %.3f to %.3f up" % [speed, low, high]
	return ""

func test_nothing_snaps_or_comes_apart() -> String:
	var b := MobModel.new("stalker", 0.3); var m := Bird.new()
	b.animate(m, DT)
	var said := ""
	var was: Array[Transform3D] = []
	was.assign(b._heron.pose)
	for n in 900:
		m.hspeed = 1.2 if n > 60 and n < 200 else (3.2 if n >= 420 and n < 560 else 0.0)
		m.chasing = n >= 400 and n < 800
		m.looking = m.chasing
		if n == 600: m.attack_anim = 1.0
		if n == 700: m.hurt = 0.5
		m.attack_anim = maxf(0.0, m.attack_anim - DT * 3.0)
		m.hurt = maxf(0.0, m.hurt - DT)
		if n >= 840: m.dead += DT
		b.animate(m, DT)
		var now := b._heron.pose
		for i in now.size():
			var d := rad_to_deg(was[i].basis.get_rotation_quaternion().angle_to(now[i].basis.get_rotation_quaternion()))
			if not now[i].is_finite(): said = "%s is nowhere in frame %d" % [SM.PARTS[i], n]
			elif d > 24.0: said = "%s turned %.0f degrees in frame %d" % [SM.PARTS[i], d, n]
		for side: String in ["L", "R"]:
			var knee := _spot(b, "leg" + side, Vector3(0, -SM.THIGH, 0)).distance_to(_spot(b, "shin" + side, Vector3.ZERO))
			var ankle := _spot(b, "shin" + side, Vector3(0, -SM.SHIN, 0)).distance_to(_spot(b, "foot" + side, Vector3.ZERO))
			if knee > 0.01 or ankle > 0.01: said = "leg %s came apart in frame %d (%.2f, %.2f)" % [side, n, knee, ankle]
		if said != "": break
		was.assign(now)
	b.free()
	return said

func test_the_joint_bends_backward() -> String:
	var b := MobModel.new("stalker", 0.3); var m := Bird.new()
	m.chasing = true
	for n in 90: b.animate(m, DT)
	var knee := _spot(b, "shinL", Vector3.ZERO).z
	var foot := _spot(b, "footL", Vector3.ZERO).z
	b.free()
	return "" if knee < foot - 0.05 else "the joint is at %.2f, the foot at %.2f: a person's knee" % [knee, foot]

func test_it_strikes_with_its_beak() -> String:
	var b := MobModel.new("stalker", 0.3); var m := Bird.new()
	m.chasing = true
	for n in 120: b.animate(m, DT)
	var coiled := _spot(b, "head", Vector3(0, 0, 0.5)).z
	m.attack_anim = 1.0
	var far := coiled
	for n in 20:
		m.attack_anim = maxf(0.0, m.attack_anim - DT * 3.0)
		b.animate(m, DT)
		far = maxf(far, _spot(b, "head", Vector3(0, 0, 0.5)).z)
	b.free()
	return "" if far > coiled + 0.3 else "the beak only goes from %.2f to %.2f" % [coiled, far]

func test_out_of_sight_as_feathers() -> String:
	var b := MobModel.new("stalker", 0.3); var m := Bird.new()
	m.gust = 0.6
	b.animate(m, DT)
	var hidden := not b.mesh_instance.visible
	m.gust = 0.1
	b.animate(m, DT)
	var part := b.mesh_instance.visible and b.transform.basis.get_scale().y < 0.99
	m.gust = 0.0
	b.animate(m, DT)
	var whole := b.mesh_instance.visible and b.transform.basis.get_scale().is_equal_approx(Vector3.ONE)
	b.free()
	if not hidden: return "still drawn while it's only feathers"
	if not part: return "it doesn't unfold"
	return "" if whole else "it never gets back to its full size"

func test_it_folds_down_in_death() -> String:
	var b := MobModel.new("stalker", 0.3); var m := Bird.new()
	for n in 30: b.animate(m, DT)
	var up := _spot(b, "torso", Vector3.ZERO).y
	for n in 45:
		m.dead += DT
		b.animate(m, DT)
	var down := _spot(b, "torso", Vector3.ZERO).y
	b.free()
	return "" if down < up - 0.7 and down > 0.15 else "the body goes from %.2f to %.2f" % [up, down]
