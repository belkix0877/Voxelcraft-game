extends RefCounted
## How the stalker moves: a gaunt storm heron in a ragged mantle of feathers. Its parts are loose in characters.json
## (each in the model's space), and this strings them together: the torso leans, and the neck, head, mantle and legs
## follow it.
##
## Walking: long wading strides on legs that bend backward at the joint, each foot planted until the body has passed over
## it, while the head holds still in the air and then darts ahead, as a heron's does. Standing: it draws one leg up.
## Seeing you: it leans in, coils its neck and throws its mantle open; the blow is the neck going straight, beak first.
## Vanishing (Stalker.gust, 1 .. 0): gone while its feathers fly, then it unfolds with the mantle spread.
## Death: the legs fold and it sinks into its own feathers.

const HIP := Vector3(0.11, 1.26, 0.0)
const THIGH := 0.62
const SHIN := 0.6
const ANKLE := 0.04
const STANCE := 0.6                      # the part of a step a foot spends on the ground
const PARTS := ["torso", "capeL", "capeR", "train", "neckA", "neckB", "head", "jaw", "crest", "legL", "shinL", "footL", "legR", "shinR", "footR"]
const ON := [-1, 0, 0, 0, 0, 4, 5, 6, 6]     # what each hangs from (the legs are worked out from the feet)
enum {TORSO, CAPE_L, CAPE_R, TRAIN, NECK_A, NECK_B, HEAD, JAW, CREST, LEG_L}

var bone := PackedInt32Array()           # each of PARTS' bone
var at: Array[Vector3] = []              # each one's place at rest
var pose: Array[Transform3D] = []        # where each is now, in the model's space
var _hunt := 0.0
var _flare := 0.0
var _flare_t := 0.0
var _was_hunting := false
var _stride := 0.0
var _one := 0.0                          # standing on one leg
var _still := 0.0
var _flinch := 0.0
var _side := 1

func _init(parts: Array) -> void:
	for tag: String in PARTS:
		var b := -1
		for i in parts.size():
			if String(parts[i].tag) == tag:
				b = i
		bone.append(b)
		at.append(parts[b].pivot if b >= 0 else Vector3.ZERO)
		pose.append(Transform3D(Basis.IDENTITY, at[-1]))

## how fast the legs go round (radians a second) at this speed, and how long the stride is then: the two always
## multiply out to the real speed, so a planted foot doesn't slide
static func stride_at(speed: float) -> float:
	return clampf(0.34 + 0.2 * speed, 0.34, 1.0)

static func cadence(speed: float) -> float:
	return maxf(2.5, speed * TAU * STANCE / stride_at(speed))

func update(mm, m, dt: float) -> void:
	var t: float = mm.t
	var walk: float = mm.walk
	var dead: float = m.dead
	var sink := clampf(dead * 1.7, 0.0, 1.0)
	sink = sink * sink * (3.0 - 2.0 * sink)
	var alive := 1.0 - sink
	var gust: float = m.gust if "gust" in m else 0.0
	var hunting: bool = m.get("chasing") == true and dead <= 0.0
	if hunting and not _was_hunting:
		_flare_t = 1.0
	_was_hunting = hunting
	_flare_t -= dt
	_hunt += ((1.0 if hunting else 0.0) - _hunt) * minf(1.0, dt * 4.0)
	_flare += ((1.0 if _flare_t > 0.0 or gust > 0.0 else 0.0) - _flare) * minf(1.0, dt * 7.0)
	if gust > 0.0:
		_flare = 1.0
	var speed: float = m.hspeed if dead <= 0.0 else 0.0
	_stride += (speed * TAU * STANCE / cadence(speed) - _stride) * minf(1.0, dt * 14.0)
	_still = _still + dt if walk < 0.05 and not hunting and dead <= 0.0 else 0.0
	if _still == 0.0 and _one < 0.02:
		_side = 1 if sin(t * 7.0) > 0.0 else -1
	_one += ((1.0 if _still > 2.5 else 0.0) - _one) * minf(1.0, dt * 2.5)
	var a := clampf(m.attack_anim, 0.0, 1.0) if dead <= 0.0 else 0.0
	var strike := sin(a * PI)
	_flinch = move_toward(_flinch, clampf((float(m.hurt) - 0.15) * 4.0, 0.0, 1.0), dt * 14.0)
	var hurt := _flinch * alive

	# the torso
	var sway := sin(mm.phase) * 0.05 * walk
	var drop := 0.035 + _hunt * 0.07 + (1.0 - sqrt(maxf(0.0, 1.0 - _stride * _stride * 0.25 / 1.44))) * 1.2 + sink * 0.92 \
		- absf(cos(mm.phase)) * 0.02 * walk + sin(t * 1.6) * 0.006
	var lean := 0.12 + _hunt * 0.24 + walk * 0.06 + strike * 0.2 - hurt * 0.3 - _flare * 0.12 + sink * 0.25
	pose[TORSO] = Transform3D(Basis(Quaternion(Vector3.RIGHT, lean) * Quaternion(Vector3.BACK, sway)), at[TORSO] + Vector3(-_one * _side * 0.05, -drop, 0))

	# the neck: an S at rest, coiled back to strike, straight in the blow. The head keeps its place in the air while the
	# body moves on, then darts ahead: twice a cycle, once for each foot
	var u := fposmod(mm.phase / PI - 0.5, 1.0)
	var hold := (0.5 - u / 0.72) if u < 0.72 else (smoothstep(0.72, 1.0, u) - 0.5)
	var dart := hold * minf(_stride * 0.8, 0.55) * walk
	var na := lerpf(0.42, -0.42, _hunt) + dart
	var nb := lerpf(-0.6, 0.5, _hunt) + dart * 0.4 + sin(t * 1.1) * 0.03
	na = lerpf(na, 1.0, strike) - hurt * 0.5 + sink * 1.0
	nb = lerpf(nb, 0.35, strike) - hurt * 0.3 + sink * 0.5
	var up := -(lean + na + nb)          # what brings the beak level again
	_hang(NECK_A, Quaternion(Vector3.UP, mm.look * 0.15 * alive) * Quaternion(Vector3.RIGHT, na))
	_hang(NECK_B, Quaternion(Vector3.UP, mm.look * 0.25 * alive) * Quaternion(Vector3.RIGHT, nb))
	_hang(HEAD, Quaternion(Vector3.RIGHT, up) * Quaternion(Vector3.UP, mm.look * 0.6 * alive) * Quaternion(Vector3.RIGHT, 0.1 + mm.look_p * 0.8 * alive + strike * 0.12 + sink * 0.5))
	var clatter := absf(sin(t * 28.0)) * 0.22 - 0.2 if _flare_t > 0.0 and gust <= 0.0 else 0.0          # the beak knocks, as you hear it
	_hang(JAW, Quaternion(Vector3.RIGHT, 0.02 + _flare * (0.35 + clatter) * alive + (0.4 if a > 0.55 else 0.0) * strike + hurt * 0.4))
	_hang(CREST, Quaternion(Vector3.RIGHT, 0.12 + _flare * 0.75 + _hunt * 0.2 - absf(dart) * 0.4 + sin(t * 2.3) * 0.03))      # raised when it means it

	# the mantle: hangs close, stirs in the wind of the heights, streams behind as it goes, and is thrown open
	var wind := sin(t * 1.9) * 0.04 + sin(t * 3.7 + 1.0) * 0.025
	var open := 0.07 + _flare * 1.15 + strike * 0.45 + hurt * 0.5 + sink * 0.85
	var beat := sin(t * 13.0) * 0.12 * _flare * alive
	var face := maxf(_flare, strike * 0.5) * 1.25 * alive          # and turned broad side on, like wings
	_hang(CAPE_L, Quaternion(Vector3.RIGHT, -lean * 0.75 + speed * 0.06 + wind + sin(mm.phase) * 0.1 * walk) * Quaternion(Vector3.BACK, open + wind + beat) * Quaternion(Vector3.UP, face))
	_hang(CAPE_R, Quaternion(Vector3.RIGHT, -lean * 0.75 + speed * 0.06 - wind - sin(mm.phase) * 0.1 * walk) * Quaternion(Vector3.BACK, -open + wind - beat) * Quaternion(Vector3.UP, -face))
	_hang(TRAIN, Quaternion(Vector3.RIGHT, -lean * 0.7 + 0.06 + speed * 0.11 + _flare * 0.4 + wind + sink * 0.9))

	# the legs, from where the feet are
	for i in 2:
		var side := 1 if i == 0 else -1
		var c := fposmod(mm.phase / TAU - 0.25 + i * 0.5, 1.0)          # 0: this foot has just come down
		var z: float
		var y := 0.0
		var toe := 0.0
		if c < STANCE:
			z = _stride * (0.5 - c / STANCE)
			toe = smoothstep(0.75, 1.0, c / STANCE) * 0.35 * walk
		else:
			var s := (c - STANCE) / (1.0 - STANCE)
			z = _stride * (smoothstep(0.0, 1.0, s) - 0.5)
			y = sin(s * PI) * (0.16 + 0.16 * minf(1.0, speed * 0.4)) * walk
			toe = sin(minf(1.0, s * 1.25) * PI) * 0.8 * walk + (1.0 - s) * 0.35 * walk
		if side == _side:
			y = lerpf(y, 0.55, _one)
			z = lerpf(z, 0.05, _one)
			toe = lerpf(toe, 1.1, _one)
		z += 0.02 - sink * 0.1
		y += (1.0 - cos(toe)) * 0.05
		var hip := Vector3(HIP.x * side - _one * _side * 0.05, HIP.y - drop, HIP.z)
		var dz := z - hip.z
		var dy := hip.y - (ANKLE + y)
		var d := clampf(sqrt(dz * dz + dy * dy), 0.1, THIGH + SHIN - 0.002)
		var line := atan2(dz, dy)
		var up_a := line - acos(clampf((THIGH * THIGH + d * d - SHIN * SHIN) / (2.0 * THIGH * d), -1.0, 1.0))     # the joint goes back
		var knee := hip + Vector3(0, -cos(up_a), sin(up_a)) * THIGH
		var ankle := hip + Vector3(0, -cos(line), sin(line)) * d
		var lo_a := atan2(ankle.z - knee.z, knee.y - ankle.y)
		var n := LEG_L + i * 3
		pose[n] = Transform3D(Basis(Vector3.RIGHT, -up_a), hip)
		pose[n + 1] = Transform3D(Basis(Vector3.RIGHT, -lo_a), knee)
		pose[n + 2] = Transform3D(Basis(Vector3.RIGHT, toe), ankle)

func _hang(i: int, q: Quaternion) -> void:
	var p: int = ON[i]
	pose[i] = pose[p] * Transform3D(Basis(q), at[i] - at[p])

func apply(skel: Skeleton3D) -> void:
	for i in PARTS.size():
		if bone[i] >= 0:
			skel.set_bone_pose_position(bone[i], pose[i].origin)
			skel.set_bone_pose_rotation(bone[i], pose[i].basis.get_rotation_quaternion())
