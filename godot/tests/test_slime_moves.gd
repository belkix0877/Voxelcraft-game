extends RefCounted
## How the bog slime moves: jelly on springs. It crouches before it hops and squashes as it lands, its base stays on the
## ground, its top tips open to bite and shuts again, the small ones have no cattails, it melts in death, and nothing jumps
## between two frames.

const DT := 1.0 / 60.0
const SM := MobModel.SlimeMoves

class Lump:
	var type := "slime"
	var dead := 0.0
	var yaw := 0.0
	var hspeed := 0.0
	var speed := 2.6
	var size := 2
	var vel_y := 0.0
	var on_ground := true
	var looking := false
	var look_at := Vector3(0, 0.6, 6)
	var head_y := 0.63
	var global_position := Vector3.ZERO
	var draw := 0.0
	var attack_anim := 0.0
	var sheared := false
	var sky := 1.0
	var blk := 0.0
	var hurt := 0.0
	var burn := 0.0
	var max_hp := 8.0
	var chasing := false
	var walking := false
	var hop_t := 1.0

## (settled: every slime starts at a random point of its breath, and the tests shouldn't depend on which)
func _make() -> Array:
	var b := MobModel.new("slime", 0.45)
	if b._slime != null: b._slime.settle()
	return [b, Lump.new()]

func _top(b: MobModel) -> float:
	return (b._slime.pose[SM.MOSS] as Transform3D).origin.y

## one hop, frame by frame, as Mob does it; calls each(frame) after every one
func _hop(b: MobModel, m: Lump, each: Callable) -> void:
	m.walking = true
	m.chasing = true
	m.hop_t = 0.4
	var y := 0.0
	for i in 120:
		if m.on_ground:
			m.hop_t -= DT
			if m.hop_t <= 0.0:
				m.vel_y = 7.2; m.on_ground = false; m.hop_t = 9.0; m.hspeed = 3.4
		else:
			y += m.vel_y * DT
			m.vel_y -= 28.0 * DT
			if y <= 0.0:
				y = 0.0; m.vel_y = 0.0; m.on_ground = true; m.hspeed = 0.0
		b.animate(m, DT)
		each.call(i)

func test_it_has_every_part() -> String:
	var b: MobModel = _make()[0]
	var said := ""
	if b._slime == null: said = "it isn't built from slime_v2"
	else:
		for i in SM.PARTS.size():
			if b._slime.bone[i] < 0: said = "no part called %s" % SM.PARTS[i]
		if b.parts.size() != SM.PARTS.size(): said = "%d parts, but %d are moved" % [b.parts.size(), SM.PARTS.size()]
	b.free()
	return said

func test_it_crouches_then_stretches_then_squashes() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Lump = r[1]
	for i in 60: b.animate(m, DT)
	var rest := 0.0          # how tall it stands: the mean of a whole breath (2.73 s), not one moment of it
	for i in 164:
		b.animate(m, DT)
		rest += _top(b) / 164.0
	# [lowest before the hop, highest in the air, lowest after landing]
	var seen := [9.0, 0.0, 9.0]
	var flown := [false]
	var foot := [0.0]
	_hop(b, m, func(_i: int) -> void:
		var h := _top(b)
		if not m.on_ground:
			flown[0] = true
			seen[1] = maxf(seen[1], h)
		else:
			var k := 2 if flown[0] else 0
			seen[k] = minf(seen[k], h)
		foot[0] = maxf(foot[0], absf((b._slime.pose[SM.FOOT] as Transform3D).origin.y)))
	b.free()
	if seen[0] > rest * 0.93: return "no crouch before the hop (%.2f of %.2f)" % [seen[0], rest]
	if seen[1] < rest * 1.04: return "it doesn't stretch in the air (%.2f of %.2f)" % [seen[1], rest]
	if seen[2] > rest * 0.85: return "it doesn't squash as it lands (%.2f of %.2f)" % [seen[2], rest]
	if foot[0] > 0.001: return "its base left the ground it stands on"
	return ""

func test_its_top_opens_to_bite() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Lump = r[1]
	for i in 60: b.animate(m, DT)
	var shut: float = b._slime.gape
	var dim: float = b._slime.glow
	m.attack_anim = 1.0
	var wide := 0.0
	var bright := 0.0
	for i in 60:
		m.attack_anim = maxf(0.0, m.attack_anim - 3.0 * DT)
		b.animate(m, DT)
		wide = maxf(wide, b._slime.gape)
		bright = maxf(bright, b._slime.glow)
	var after: float = b._slime.gape
	b.free()
	if shut > 0.02: return "its mouth hangs open at rest (%.2f)" % shut
	if wide < 0.7: return "it opens only %.2f" % wide
	if bright < dim + 0.2: return "its light doesn't flare"
	return "" if after < 0.02 else "its mouth stays open (%.2f)" % after

func test_small_ones_have_no_cattails() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Lump = r[1]
	b.animate(m, DT)
	var big: Vector3 = b._slime.size[SM.REED_A]
	m.size = 1
	b.animate(m, DT)
	var small: Vector3 = b._slime.size[SM.REED_A]
	b.free()
	return "" if big.y > 0.9 and small.y < 0.01 else "cattails: big %s, small %s" % [big, small]

func test_it_melts() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Lump = r[1]
	for i in 30: b.animate(m, DT)
	var rest := _top(b)
	for i in 50:
		m.dead += DT
		b.animate(m, DT)
	var low := _top(b)
	var glow: float = b._slime.glow
	var up := b.transform.basis.y.normalized().y
	b.free()
	if low > rest * 0.45: return "it's still %.2f of %.2f high" % [low, rest]
	if glow > 0.01: return "its light still burns"
	return "" if up > 0.99 else "it tipped over instead of melting"

func test_nothing_jumps() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Lump = r[1]
	var last := [null]
	var worst := [0.0, ""]
	var look := func(what: String) -> void:
		var now: Array = b._slime.pose.duplicate()
		if last[0] != null:
			for i in now.size():
				if i == SM.STRINGS: continue          # (it's out of sight whenever it changes length at once)
				var a: Transform3D = last[0][i]
				var c: Transform3D = now[i]
				var d := maxf(a.origin.distance_to(c.origin), (a * Vector3(0, 0.1, 0.1)).distance_to(c * Vector3(0, 0.1, 0.1)))
				if d > worst[0]: worst[0] = d; worst[1] = "%s (%s)" % [SM.PARTS[i], what]
		last[0] = now
	b._slime._blink_t = 99.0
	for i in 60:
		b.animate(m, DT); look.call("still")
	for n in 3:
		_hop(b, m, func(_i: int) -> void: look.call("hop"))
	m.attack_anim = 1.0
	for i in 40:
		m.attack_anim = maxf(0.0, m.attack_anim - 3.0 * DT)
		b.animate(m, DT); look.call("bite")
	for i in 60:
		m.dead += DT
		b.animate(m, DT); look.call("death")
	b.free()
	return "" if worst[0] < 0.15 else "%s jumps %.2f in a frame" % [worst[1], worst[0]]

## a stall (a long frame) mustn't blow the springs up
func test_a_long_frame_is_safe() -> String:
	var r := _make(); var b: MobModel = r[0]; var m: Lump = r[1]
	for i in 200:
		m.on_ground = i % 3 != 0
		m.vel_y = 7.0 if i % 3 == 0 else 0.0
		b.animate(m, 0.5 if i % 7 == 0 else 0.1)
		var h := _top(b)
		if not is_finite(h) or h < 0.2 or h > 1.6:
			b.free()
			return "its top is at %s" % h
	b.free()
	return ""
