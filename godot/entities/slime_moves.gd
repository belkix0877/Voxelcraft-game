extends RefCounted
## How the bog slime moves: a lump of marsh that got up (slime_v2 in characters.json, each part in the model's space),
## strung together here as jelly.
##
## It's two weights on springs. The body squashes as it lands, crouches before it hops (your warning) and stretches in the
## air; the crown follows a moment later, the cattails later still, so a landing runs up through it. The marsh lights that
## are its eyes drift about in the jelly, and gather and widen when it hunts. To bite, its whole top tips back on a hinge,
## strings of jelly stretching across the gap and the light inside it showing. Dying, it goes back to being a puddle, and its lights go out. The small ones
## it splits into haven't grown cattails yet.

const PARTS := ["foot", "belly", "crown", "strings", "eyeL", "eyeR", "moss", "reedA", "reedB"]
enum {FOOT, BELLY, CROWN, STRINGS, EYE_L, EYE_R, MOSS, REED_A, REED_B}
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const TINY := 0.001

var bone := PackedInt32Array()
var at: Array[Vector3] = []
var pose: Array[Transform3D] = []       # each part's place, and apart from it its turn and its size (the bones want those)
var rot: Array[Quaternion] = []
var size: Array[Vector3] = []
var glow := 0.6                         # its lights: they breathe, flare as it bites, 0 once it's dead
var sq := 0.0                           # the body's stretch (+) or squash (-), and how fast that changes
var sq_v := 0.0
var top := 0.0                          # the crown's own, running after the body's
var top_v := 0.0
var lag := 0.0                          # how far the crown trails behind as it glides
var lag_v := 0.0
var gape := 0.0
var _hunt := 0.0
var _ground := true
var _blink_t := 2.0 + randf() * 3.0
var _seed := randf() * 50.0

func _init(parts: Array) -> void:
	for tag: String in PARTS:
		var b := -1
		for i in parts.size():
			if String(parts[i].tag) == tag:
				b = i
		bone.append(b)
		at.append(parts[b].pivot if b >= 0 else Vector3.ZERO)
		pose.append(Transform3D(Basis.IDENTITY, at[-1]))
		rot.append(Quaternion.IDENTITY)
		size.append(Vector3.ONE)

## stands still and settled (the tests compare poses from here)
func settle() -> void:
	sq = 0.0; sq_v = 0.0; top = 0.0; top_v = 0.0; lag = 0.0; lag_v = 0.0; _blink_t = 9.0; _seed = 0.0

func update(mm, m, dt: float) -> void:
	dt = minf(dt, 0.05)
	var t: float = mm.t + _seed
	var dead: float = m.dead
	var gone := smoothstep(0.0, 0.5, dead)
	var alive := 1.0 - gone
	var on_ground: bool = m.on_ground
	_hunt += ((1.0 if m.get("chasing") == true and dead <= 0.0 else 0.0) - _hunt) * minf(1.0, dt * 4.0)
	var a := clampf(m.attack_anim, 0.0, 1.0) if dead <= 0.0 else 0.0
	var bite := sin(a * PI)

	# the springs: landing throws the body down, taking off throws it up; it crouches just before a hop
	if on_ground and not _ground:
		sq_v -= 5.5
	elif _ground and not on_ground and float(m.vel_y) > 2.0:
		sq_v += 3.5
	_ground = on_ground
	var want := 0.0
	if not on_ground:
		want = clampf(float(m.vel_y) * 0.035, -0.08, 0.2)
	elif dead <= 0.0 and m.get("walking") == true and m.get("hop_t") != null:
		want = -0.26 * smoothstep(0.22, 0.0, float(m.hop_t))
	var steps := ceili(dt / 0.017)
	var h := dt / steps
	for i in steps:
		sq_v += ((want - sq) * 210.0 - sq_v * 11.0) * h
		sq = clampf(sq + sq_v * h, -0.42, 0.34)
		top_v += ((sq - top) * 170.0 - top_v * 9.0) * h
		top = clampf(top + top_v * h, -0.45, 0.4)
		var pull := clampf(float(m.hspeed) * 0.045, 0.0, 0.14) if not on_ground else 0.0
		lag_v += ((pull - lag) * 90.0 - lag_v * 7.0) * h
		lag = clampf(lag + lag_v * h, -0.13, 0.17)

	var breath := sin(t * 2.3) * 0.025 * alive
	var tall := (1.0 + sq + breath + bite * 0.1) * lerpf(1.0, 0.24, gone)
	var wide := lerpf(1.0 / sqrt(maxf(0.4, 1.0 + sq + breath)), 1.3, gone)
	var tall2 := (1.0 + top * 0.9 + sin(t * 2.3 - 0.8) * 0.02 * alive) * lerpf(1.0, 0.3, gone)
	var wide2 := lerpf(1.0 / sqrt(maxf(0.4, 1.0 + top * 0.9)), 1.12, gone)
	var ripple := sin(t * 3.1) * 0.012 * alive
	# the skirt stays on the ground and spreads as the weight comes down on it
	_put(FOOT, Quaternion.IDENTITY, Vector3(wide * (1.0 + ripple), clampf(tall, 0.2, 1.3), wide * (1.0 - ripple)), Vector3.ZERO)
	var by := at[BELLY].y * clampf(tall, 0.2, 1.3) - 0.004
	var lunge := bite * 0.1
	_put(BELLY, Quaternion.IDENTITY, Vector3(wide * (1.0 - ripple), tall, wide * (1.0 + ripple)), Vector3(0, by, lunge * 0.5 - lag * 0.35))
	# the crown: a lid hinged at the back
	gape = bite * 0.95 + _hunt * (0.05 + sin(t * 5.0) * 0.03) * alive
	var cy := by + (at[CROWN].y - at[BELLY].y) * tall          # (it only tips back: forward, its eyes would sink into the belly)
	var sway := sin(t * 1.4) * 0.03 * alive * (1.0 - _hunt)
	var turn: float = mm.look * 0.22 * alive
	_put(CROWN, Quaternion(Y, turn) * Quaternion(Z, sway) * Quaternion(X, -gape - maxf(0.0, lag) * 0.7), Vector3(wide2, tall2, wide2),
		Vector3(0, cy, at[CROWN].z * wide2 + lunge - lag * 0.8))
	# strings of jelly from lip to lip, thinning as it opens
	var lip := pose[CROWN] * (at[STRINGS] - at[CROWN])
	var low := Vector3(0, cy - 0.01, lip.z * 0.55 + (at[STRINGS].z * wide + lunge * 0.5) * 0.45)
	var gap := lip - low
	var thin := clampf(1.15 - gap.length() * 1.1, 0.3, 1.0) if gape > 0.12 else TINY
	_put(STRINGS, Quaternion(X, atan2(gap.z, gap.y)), Vector3(1.0, maxf(TINY, gap.length()) if gape > 0.12 else TINY, thin), low)

	# the marsh lights: adrift when it's idle, side by side and wide when it hunts; now and then one blinks
	_blink_t -= dt
	if _blink_t < -0.16:
		_blink_t = 2.0 + randf() * 4.0
	var shut := (1.0 - absf(_blink_t + 0.08) / 0.08) if _blink_t < 0.0 else 0.0
	var idle := (1.0 - _hunt) * alive
	var glance := Vector3(mm.look * 0.1, -mm.look_p * 0.07, 0) * alive
	var open := (1.0 + _hunt * 0.18 + bite * 0.2) * alive
	var l := Vector3(sin(t * 0.7) * 0.03, sin(t * 1.1) * 0.03, 0) * idle + glance + Vector3(gone * 0.1, -gone * 0.1, 0)
	var r := Vector3(sin(t * 0.6 + 2.0) * 0.035, cos(t * 0.9) * 0.035, 0) * idle + glance + Vector3(-gone * 0.12, -gone * 0.1, 0) + Vector3(0, 0.02, 0) * _hunt
	_on_crown(EYE_L, l, Vector3(open, open * maxf(0.12, 1.0 - shut), maxf(alive, TINY)), Quaternion(Z, -_hunt * 0.25))
	_on_crown(EYE_R, r, Vector3(open, open * maxf(0.12, 1.0 - shut), maxf(alive, TINY)), Quaternion(Z, _hunt * 0.25))
	glow = (0.55 + sin(t * 2.3) * 0.12 + _hunt * 0.2 + bite * 0.35) * alive

	# the moss rides on top; the cattails whip after everything
	_on_crown(MOSS, Vector3(0, (top - sq) * 0.03, 0), Vector3.ONE, Quaternion.IDENTITY)
	var grown := 1.0 if int(m.size) >= 2 else TINY
	var whip := clampf(lag_v * 0.22 + (top_v - sq_v) * 0.02, -0.5, 0.5)
	var wind := sin(t * 1.7) * 0.06
	_reed(REED_A, grown, Quaternion(X, -0.08 - whip - lag * 1.5 + gone * 0.5) * Quaternion(Z, 0.1 + wind + gone * 0.9))
	_reed(REED_B, grown, Quaternion(X, -0.16 - whip * 1.2 - lag * 1.8 - gone * 0.4) * Quaternion(Z, -0.12 + wind * 1.3 - gone * 0.7))

func _put(i: int, q: Quaternion, s: Vector3, p: Vector3) -> void:
	rot[i] = q
	size[i] = s
	pose[i] = Transform3D(Basis(q) * Basis.from_scale(s), p)

## a part that sits in or on the crown and goes with it; `off` in the crown's own space
func _on_crown(i: int, off: Vector3, s: Vector3, q: Quaternion) -> void:
	_put(i, rot[CROWN] * q, size[CROWN] * s, pose[CROWN] * (at[i] - at[CROWN] + off))

## a cattail: it goes with the crown but isn't squashed by it
func _reed(i: int, grown: float, q: Quaternion) -> void:
	_put(i, rot[CROWN] * q, Vector3.ONE * grown, pose[CROWN] * (at[i] - at[CROWN]))

func apply(skel: Skeleton3D) -> void:
	for i in PARTS.size():
		if bone[i] >= 0:
			skel.set_bone_pose_position(bone[i], pose[i].origin)
			skel.set_bone_pose_rotation(bone[i], rot[i])
			skel.set_bone_pose_scale(bone[i], size[i])
