extends RefCounted
## How the ember imp moves: a little furnace on wings. Its wings beat in time and its body rises on the downstroke, its
## claws reach you as it strikes, its fire flares with the blow and goes out in death, and nothing jumps between two frames.

const DT := 1.0 / 60.0
const IM := MobModel.ImpMoves

class Flier:
	var type := "imp"
	var dead := 0.0
	var yaw := 0.0
	var hspeed := 0.0
	var speed := 3.6
	var size := 2
	var vel_y := 0.0
	var on_ground := true
	var looking := false
	var look_at := Vector3(0, 1.6, 6)
	var head_y := 0.78
	var global_position := Vector3.ZERO
	var draw := 0.0
	var attack_anim := 0.0
	var sheared := false
	var sky := 1.0
	var blk := 0.0
	var hurt := 0.0
	var burn := 0.0
	var max_hp := 10.0
	var chasing := false

func _spot(b: MobModel, tag: String, p: Vector3) -> Vector3:
	return b._imp.pose[IM.PARTS.find(tag)] * p

func _make() -> Array:
	return [MobModel.new("imp", 0.3), Flier.new()]

func test_it_has_every_part() -> String:
	var b: MobModel = _make()[0]
	var said := ""
	if b._imp == null: said = "it isn't built from imp_v2"
	else:
		for i in IM.PARTS.size():
			if b._imp.bone[i] < 0: said = "no part called %s" % IM.PARTS[i]
		if b.parts.size() != IM.PARTS.size(): said = "%d parts, but %d are moved" % [b.parts.size(), IM.PARTS.size()]
	b.free()
	return said

func test_both_wings_beat_together() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Flier = r[1]
	var hi := -9.0; var lo := 9.0; var said := ""
	for n in 120:
		b.animate(m, DT)
		var pose: Array[Transform3D] = b._imp.pose
		# measured in the body's own space: the whole body leans a little from side to side
		var body := pose[IM.TORSO].affine_inverse()
		var l := body * (pose[IM.TIP_L] * Vector3(0.36, 0, 0))
		var rr := body * (pose[IM.TIP_R] * Vector3(-0.36, 0, 0))
		if absf(l.y - rr.y) > 0.02 or absf(l.x + rr.x) > 0.02: said = "the wing tips are at %s and %s" % [l, rr]
		hi = maxf(hi, l.y); lo = minf(lo, l.y)
	b.free()
	if said != "": return said
	return "" if hi - lo > 0.4 else "the tips only move %.2f" % (hi - lo)

func test_claws_reach_out_as_it_strikes() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Flier = r[1]
	for n in 60: b.animate(m, DT)
	var rest := _spot(b, "foreR", Vector3(0, -0.2, 0)).z
	var calm := b._imp.fire
	m.chasing = true
	m.attack_anim = 1.0
	var far := -9.0; var flare := 0.0
	for n in 20:
		m.attack_anim = maxf(0.0, m.attack_anim - DT * 3.0)
		b.animate(m, DT)
		far = maxf(far, _spot(b, "foreR", Vector3(0, -0.2, 0)).z)
		flare = maxf(flare, b._imp.fire)
	b.free()
	if far < rest + 0.2: return "its claws only go from %.2f to %.2f" % [rest, far]
	return "" if flare > calm + 0.25 else "its fire doesn't flare (%.2f, %.2f)" % [calm, flare]

func test_its_fire_goes_out() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Flier = r[1]
	for n in 30: b.animate(m, DT)
	for n in 40:
		m.dead += DT
		b.animate(m, DT)
	var fire := b._imp.fire; var glow := float(b.mat.get_shader_parameter("self_glow")); var flame := b._imp.flame
	b.free()
	return "" if fire < 0.01 and glow < 0.03 and flame < 0.01 else "still burning: %.2f, glow %.2f, flame %.2f" % [fire, glow, flame]

## killed in the air it turns as it drops, and stops turning, face down, once it's on the ground
func test_it_tumbles_and_lands_in_a_heap() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Flier = r[1]
	for n in 30: b.animate(m, DT)
	m.on_ground = false
	for n in 20: m.dead += DT; b.animate(m, DT)
	var turned := b._imp.spin
	m.on_ground = true
	for n in 20: m.dead += DT; b.animate(m, DT)
	var at_rest := b._imp.spin
	for n in 15: m.dead += DT; b.animate(m, DT)
	var more := b._imp.spin - at_rest; var up := b.transform.basis.y.y
	b.free()
	if turned < 1.0: return "it only turned %.1f radians as it fell" % turned
	if more > 0.01: return "it went on turning on the ground (%.2f)" % more
	return "" if up < 0.3 else "it's still upright on the ground (%.2f)" % up

func test_nothing_snaps() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Flier = r[1]
	b.animate(m, DT)
	var said := ""
	var was: Array[Transform3D] = []
	was.assign(b._imp.pose)
	for n in 900:
		m.chasing = n >= 300 and n < 700
		m.looking = m.chasing
		m.hspeed = 3.6 if n >= 300 and n < 450 else (1.0 if n > 60 and n < 200 else 0.0)
		m.vel_y = 4.0 if n >= 400 and n < 430 else 0.0
		if n == 210: b._imp._scratch_t = 0.0
		if n == 500: m.attack_anim = 1.0
		if n == 600: m.hurt = 0.4
		m.attack_anim = maxf(0.0, m.attack_anim - DT * 3.0)
		m.hurt = maxf(0.0, m.hurt - DT)
		if n >= 800: m.dead += DT
		b.animate(m, DT)
		var now := b._imp.pose
		for i in now.size():
			var d := rad_to_deg(was[i].basis.get_rotation_quaternion().angle_to(now[i].basis.get_rotation_quaternion()))
			if not now[i].is_finite(): said = "%s is nowhere in frame %d" % [IM.PARTS[i], n]
			elif d > 26.0: said = "%s turned %.0f degrees in frame %d" % [IM.PARTS[i], d, n]
		if said != "": break
		was.assign(now)
	b.free()
	return said
