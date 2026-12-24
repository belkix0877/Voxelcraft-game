extends RefCounted
## How the ember imp flies: a little furnace on wings, whose loose parts (imp_v2 in characters.json, each in the model's
## space) are strung together here.
##
## Hovering: the wings beat in two joints, the tips trailing the arms; each downstroke lifts the body, and the legs and the
## tail swing after it. Flying at you it leans in, tucks its legs and beats faster, with its ears back, its mouth open and its
## claws out; the blow is both arms swiped across as it lunges. Left alone it looks about, ears turning, and now and then
## scratches the soot off its chest. Struck, it tumbles back. Dying, its fire goes out, it
## tumbles out of the air and ends in a heap, its wings fallen over it.

const PARTS := ["torso", "head", "jaw", "earL", "earR", "armL", "foreL", "armR", "foreR", "legL", "legR", "tailA", "tailB", "flame", "wingL", "tipL", "wingR", "tipR"]
const ON := [-1, 0, 1, 1, 1, 0, 5, 0, 7, 0, 0, 0, 11, 12, 0, 14, 0, 16]
enum {TORSO, HEAD, JAW, EAR_L, EAR_R, ARM_L, FORE_L, ARM_R, FORE_R, LEG_L, LEG_R, TAIL_A, TAIL_B, FLAME, WING_L, TIP_L, WING_R, TIP_R}
const LIE := 0.2                         # half as thick as it is, lying down
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

var bone := PackedInt32Array()
var at: Array[Vector3] = []
var pose: Array[Transform3D] = []
var fire := 1.0                          # how brightly it burns: about half, a flare as it strikes, 0 once it's dead
var flame := 1.0                         # the tail flame's height
var _beat := randf() * TAU
var _hunt := 0.0
var _lean := 0.0
var _flinch := 0.0
var _scratch := 0.0
var _scratch_t := 3.0 + randf() * 6.0
var _drag := 0.0                         # the legs and tail lag behind a turn or a rise
var _rise := 0.0

# the fall (read by mob_model.gd): how far it has turned, how far it has pitched over, and how far it's raised so it lies on the
# ground, not in it
var spin := 0.0
var pitched := 0.0
var raised := 0.0
var _heap := 0.0                         # 0 in the air .. 1 crumpled on the ground

func tumble(dead: float, landed: bool, dt: float) -> void:
	_heap = move_toward(_heap, 1.0 if landed else 0.0, dt * (6.0 if landed else 2.0))
	var h := _heap * _heap * (3.0 - 2.0 * _heap)
	spin += dt * 9.0 * smoothstep(0.0, 0.12, dead) * (1.0 - h)
	pitched = lerpf(0.9 * smoothstep(0.0, 0.3, dead), 1.45, h) - sin(h * PI) * 0.18
	raised = LIE * h + 0.3 * smoothstep(0.0, 0.3, dead) * (1.0 - h)

func _init(parts: Array) -> void:
	for tag: String in PARTS:
		var b := -1
		for i in parts.size():
			if String(parts[i].tag) == tag:
				b = i
		bone.append(b)
		at.append(parts[b].pivot if b >= 0 else Vector3.ZERO)
		pose.append(Transform3D(Basis.IDENTITY, at[-1]))

func update(mm, m, dt: float) -> void:
	var t: float = mm.t
	var dead: float = m.dead
	var gone := smoothstep(0.0, 0.45, dead)
	var alive := 1.0 - gone
	var speed: float = m.hspeed
	_hunt += ((1.0 if m.get("chasing") == true and dead <= 0.0 else 0.0) - _hunt) * minf(1.0, dt * 4.0)
	_lean += (clampf(speed / 3.6, 0.0, 1.0) - _lean) * minf(1.0, dt * 5.0)
	_rise += (clampf(float(m.vel_y) * 0.25, -1.0, 1.0) - _rise) * minf(1.0, dt * 5.0)
	_flinch = move_toward(_flinch, clampf((float(m.hurt) - 0.1) * 4.0, 0.0, 1.0) * alive, dt * 12.0)
	var a := clampf(m.attack_anim, 0.0, 1.0) if dead <= 0.0 else 0.0
	var strike := sin(a * PI)
	# now and then, left alone, it scratches at its ribs
	_scratch_t -= dt
	if _scratch_t < -1.6:
		_scratch_t = 6.0 + randf() * 9.0
	_scratch += ((1.0 if _scratch_t < 0.0 and _hunt < 0.1 and dead <= 0.0 else 0.0) - _scratch) * minf(1.0, dt * 6.0)

	# the beat: quicker flying and climbing; the down stroke is the strong one
	_beat += dt * (13.0 + _lean * 5.0 + _hunt * 2.0 + maxf(0.0, _rise) * 2.5) * alive
	var w := sin(_beat)
	var lag := sin(_beat - 0.95)
	var bob := -cos(_beat - 0.3) * 0.022 * alive
	fire = (0.5 + sin(t * 11.0) * 0.05 + sin(t * 17.3 + 1.0) * 0.05 + strike * 0.45 + _hunt * 0.1) * alive
	flame = (1.0 + sin(t * 15.0) * 0.16 + sin(t * 23.7 + 2.0) * 0.12 + strike * 0.6 + _hunt * 0.2) * alive

	var lean := 0.08 + _lean * 0.55 + strike * 0.35 - _flinch * 0.75 + gone * 0.5
	_hang_root(Quaternion(X, lean) * Quaternion(Z, sin(t * 1.3) * 0.05 * alive + _flinch * 0.3), Vector3(0, bob - gone * 0.14, strike * 0.12))
	_hang(HEAD, Quaternion(Y, mm.look * 0.9 * alive) * Quaternion(X, -lean * 0.8 + mm.look_p * 0.8 * alive - strike * 0.1 + gone * 0.9) * Quaternion(Z, sin(t * 0.9) * 0.1 * (1.0 - _hunt) * alive + _scratch * 0.15))
	_hang(JAW, Quaternion(X, 0.05 + _hunt * (0.28 + sin(t * 7.0) * 0.05) * alive + strike * 0.35 + _flinch * 0.5))
	var ear_l := maxf(0.0, sin(t * 0.83)) * maxf(0.0, sin(t * 5.1)) * 0.3 * (1.0 - _hunt)
	var ear_r := maxf(0.0, sin(t * 0.71 + 2.0)) * maxf(0.0, sin(t * 4.7)) * 0.3 * (1.0 - _hunt)
	var back := -0.1 - _lean * 0.35 - _hunt * 0.25 - _flinch * 0.5 - gone * 0.6
	_hang(EAR_L, Quaternion(X, back + bob * 3.0) * Quaternion(Z, -0.12 - ear_l - gone * 0.6))
	_hang(EAR_R, Quaternion(X, back + bob * 3.0) * Quaternion(Z, 0.12 + ear_r + gone * 0.6))

	# arms: loose at its sides, out in front as it hunts, thrown back and then swiped across
	var wind := smoothstep(1.0, 0.8, a) * smoothstep(0.35, 0.8, a) if a > 0.0 else 0.0        # the reach back at the start of the blow
	var reach := 0.15 + _hunt * 0.75 + strike * 0.75 - wind * 0.5 - _lean * 0.3 * (1.0 - _hunt)
	var rub := sin(t * 19.0) * 0.18 * _scratch
	var hang := sin(t * 2.1) * 0.05
	_hang(ARM_L, Quaternion(X, -reach * alive + hang) * Quaternion(Z, 0.16 + _hunt * 0.25 - strike * 0.35 + _flinch * 0.7))
	_hang(FORE_L, Quaternion(X, -0.35 - _hunt * 0.55 * (1.0 - strike) - hang))
	_hang(ARM_R, Quaternion(X, -reach * alive - hang - _scratch * 0.45) * Quaternion(Z, -0.16 - _hunt * 0.25 + strike * 0.35 - _flinch * 0.7 + _scratch * 0.1))
	_hang(FORE_R, Quaternion(X, -0.35 - _hunt * 0.55 * (1.0 - strike) + hang - _scratch * 1.1 + rub) * Quaternion(Z, _scratch * 0.7))

	# what hangs swings after the body
	_drag += (_lean * 0.75 + _rise * 0.35 - _drag) * minf(1.0, dt * 6.0)
	_hang(LEG_L, Quaternion(X, 0.12 + _drag + sin(_beat - 1.2) * 0.07 * alive - _flinch * 0.7) * Quaternion(Z, 0.08))
	_hang(LEG_R, Quaternion(X, 0.28 + _drag + sin(_beat - 1.6) * 0.07 * alive - _flinch * 0.5) * Quaternion(Z, -0.08))
	var sway := sin(t * 2.6) * 0.3 * alive
	_hang(TAIL_A, Quaternion(Y, sway) * Quaternion(X, 0.35 - _lean * 0.5 - _rise * 0.3 + bob * 4.0 - gone * 0.7))
	_hang(TAIL_B, Quaternion(Y, sin(t * 2.6 - 0.9) * 0.45 * alive) * Quaternion(X, 0.45 - _lean * 0.35 + sin(t * 1.7) * 0.15 * alive))
	# a flame always burns upward
	pose[FLAME] = pose[TAIL_B] * Transform3D(Basis.IDENTITY, at[FLAME] - at[TAIL_B])
	pose[FLAME].basis = Basis(Quaternion(X, -_lean * 0.7) * Quaternion(Z, -sway * 0.5))

	# wings: swept back a little, beating at the shoulder, the tip folding on the way up and snapping flat on the way down
	var amp := (0.62 + _hunt * 0.1) * alive * (1.0 - strike * 0.5)
	var up := 0.22 + w * amp + strike * 0.5 + _flinch * 0.4 - gone * 1.0
	var tip := -0.18 + lag * 0.6 * alive - maxf(0.0, w) * 0.35 * alive - gone * 1.1
	var sweep := 0.35 + _lean * 0.25 + gone * 0.7
	_hang(WING_L, Quaternion(Y, sweep) * Quaternion(Z, up) * Quaternion(X, 0.25 + w * 0.15 * alive))
	_hang(TIP_L, Quaternion(Z, tip) * Quaternion(Y, 0.25))
	_hang(WING_R, Quaternion(Y, -sweep) * Quaternion(Z, -up) * Quaternion(X, 0.25 + w * 0.15 * alive))
	_hang(TIP_R, Quaternion(Z, -tip) * Quaternion(Y, -0.25))

func _hang_root(q: Quaternion, off: Vector3) -> void:
	pose[TORSO] = Transform3D(Basis(q), at[TORSO] + off)

func _hang(i: int, q: Quaternion) -> void:
	var p: int = ON[i]
	pose[i] = pose[p] * Transform3D(Basis(q), at[i] - at[p])

func apply(skel: Skeleton3D) -> void:
	for i in PARTS.size():
		if bone[i] >= 0:
			skel.set_bone_pose_position(bone[i], pose[i].origin)
			skel.set_bone_pose_rotation(bone[i], pose[i].basis.get_rotation_quaternion())
	if bone[FLAME] >= 0:
		skel.set_bone_pose_scale(bone[FLAME], Vector3(0.7 + 0.3 * minf(flame, 1.3), maxf(flame, 0.01), 0.7 + 0.3 * minf(flame, 1.3)))
