extends RefCounted
## How the spider moves (spider_v2 in characters.json, each part in the model's space). Its eight legs have hips and knees,
## and each foot stands where it was set down while the body goes on over it: four step while four stand, a ripple running
## from front to back. It runs up a wall with its belly to it, rears its front legs to bite, crouches when struck, draws
## its legs up in a leap, and dies on its back with its legs curled in.

const THIGH := 0.5                       # as in 12_models.js
const SHIN := 0.78
const STRIDE := 0.5                      # how far a foot goes in one step
const STAND := 0.58                      # the part of a step it stands
const STEP := 0.42                       # how far it turns to a step of one block (1: belly to the wall)
const WALL := 0.62                       # how far before the middle of it a wall is
const FOOT := [Vector2(0.60, 0.72), Vector2(0.84, 0.36), Vector2(0.84, -0.12), Vector2(0.62, -0.56)]      # x, z, front to back
enum {BODY, ABDOMEN, HEAD, THIGHS}       # and THIGHS + leg, THIGHS + 8 + leg for the shins

var bone := PackedInt32Array()
var at: Array[Vector3] = []
var pose: Array[Transform3D] = []
var feet: Array[Vector3] = []            # where each foot is, in the model's space (read by the tests)
var climb := 0.0
# the fall (read by mob_model.gd)
var rolled := 0.0
var raised := 0.0
var _own := 0.0                          # steps taken on the spot (turning) or up a wall
var _turn := 0.0
var _yaw := INF
var _flinch := 0.0
var _air := 0.0
var _hunt := 0.0

## the phase's speed (a whole step is TAU) at which standing feet keep their place at this speed. reach: how much of
## a full stride it takes (walking slowly the steps are shorter, not rarer)
static func cadence(hspeed: float, reach := 1.0) -> float:
	return maxf(3.0, hspeed * STAND * TAU / (STRIDE * maxf(reach, 0.2)))

func _init(parts: Array) -> void:
	var tags := ["body", "abdomen", "head"]
	for k in 8: tags.append("L%d" % k)
	for k in 8: tags.append("S%d" % k)
	for tag: String in tags:
		var b := -1
		for i in parts.size():
			if String(parts[i].tag) == tag: b = i
		bone.append(b)
		at.append(parts[b].pivot if b >= 0 else Vector3.ZERO)
		pose.append(Transform3D(Basis.IDENTITY, at[-1]))
	feet.resize(8)

func update(mm, m, dt: float) -> void:
	var t: float = mm.t
	var dead: float = m.dead
	var gone := smoothstep(0.0, 0.5, dead)
	var alive := 1.0 - gone
	var strike := sin(clampf(float(m.attack_anim), 0.0, 1.0) * PI) * alive
	_flinch = move_toward(_flinch, clampf((float(m.hurt) - 0.1) * 4.0, 0.0, 1.0) * alive, dt * 12.0)
	_hunt += ((1.0 if m.get("chasing") == true and dead <= 0.0 else 0.0) - _hunt) * minf(1.0, dt * 4.0)
	var b = m.get("body")
	var up: bool = dead <= 0.0 and b != null and b.hit_wall and float(m.vel_y) > 1.0
	climb = move_toward(climb, (1.0 if _tall(b, mm.yaw_s) else STEP) if up else 0.0, dt * (6.0 if up else 4.0))
	_air = move_toward(_air, 1.0 if not bool(m.on_ground) and climb < 0.1 and dead <= 0.0 else 0.0, dt * 8.0)
	# turning on the spot it steps round, too
	var turning := absf(wrapf(mm.yaw_s - _yaw, -PI, PI)) / maxf(dt, 0.001) if _yaw != INF else 0.0
	_yaw = mm.yaw_s
	_turn += (clampf(turning * 0.5, 0.0, 1.0) - _turn) * minf(1.0, dt * 8.0)
	_own = fposmod(_own + dt * (_turn * 13.0 * (1.0 - mm.walk) + (cadence(float(m.vel_y)) if up else 0.0)), TAU)
	var stride: float = maxf(mm.walk, climb) * alive
	var stepping: float = maxf(stride, _turn * 0.6) * alive
	var ph: float = mm.phase + _own

	# the body rides on its legs: down when struck, up in front to bite, a little sway with the steps
	var breath := sin(t * 1.9) * 0.012 * alive
	var body := Transform3D(Basis(Quaternion(Vector3.RIGHT, -strike * 0.32 - _air * 0.15) * Quaternion(Vector3.BACK, sin(ph) * 0.025 * stepping)),
		at[BODY] + Vector3(0, breath + absf(sin(ph)) * 0.015 * stepping - _flinch * 0.14 - _hunt * 0.05 + strike * 0.1, strike * 0.14))
	pose[BODY] = body
	_on(ABDOMEN, body, Quaternion(Vector3.RIGHT, sin(t * 1.9 - 0.6) * 0.03 * alive + strike * 0.22 - _flinch * 0.15) * Quaternion(Vector3.UP, -sin(ph) * 0.05 * stepping))
	_on(HEAD, body, Quaternion(Vector3.UP, mm.look * 0.45 * alive) * Quaternion(Vector3.RIGHT, mm.look_p * 0.4 * alive + strike * 0.05 + gone * 0.4))

	for k in 8:
		var i := k >> 1
		var s := 1.0 if (k & 1) == 1 else -1.0
		var home: Vector2 = FOOT[i]
		var foot := Vector3(s * home.x, 0.0, home.y)
		# its place in the step: neighbours and opposite legs take turns
		var u := fposmod(ph / TAU + 0.5 * ((i + (k & 1)) & 1) + i * 0.06, 1.0)
		if u < STAND:
			foot.z += STRIDE * (0.5 - u / STAND) * stride
		else:
			var v := (u - STAND) / (1.0 - STAND)
			foot.z += STRIDE * (smoothstep(0.0, 1.0, v) - 0.5) * stride
			foot.y += sin(v * PI) * 0.13 * stepping
		if i == 0:                       # the front pair: up and forward for the bite; left alone, one now and then feels ahead
			foot = foot.lerp(Vector3(s * 0.34, 0.78, 1.0), strike)
			var feel := maxf(0.0, sin(t * 0.7 + (k & 1) * 2.4) - 0.8) * 5.0 * (1.0 - stepping) * (1.0 - _hunt) * alive * (1.0 - strike)
			foot += Vector3(0, 0.12 + 0.05 * sin(t * 9.0), 0.08) * feel
		if _air > 0.0:                   # reaching ahead with the front, trailing the back
			foot = foot.lerp(Vector3(s * home.x * 0.85, 0.16, home.y * 1.15 + 0.1), _air)
		if gone > 0.0:                   # curled in
			foot = foot.lerp(Vector3(s * 0.12, -0.12, at[THIGHS + k].z * 1.3), gone)
		feet[k] = foot
		_leg(k, s, body * (at[THIGHS + k] - at[BODY]), foot, Vector3.UP.lerp(Vector3(s, 0.0, 0.0), gone))

	if climb > 0.0:                      # all of that, turned with its belly to the wall
		var c := climb * climb * (3.0 - 2.0 * climb)
		var pin := Vector3(0, 0, WALL)
		var onto := Transform3D(Basis(Vector3.RIGHT, -c * PI * 0.5), Vector3.ZERO)
		onto.origin = pin - onto.basis * pin + Vector3(0, c * WALL, 0)
		for j in pose.size(): pose[j] = onto * pose[j]
		for k in 8: feet[k] = onto * feet[k]
	# over it goes, onto its back
	rolled = PI * smoothstep(0.0, 0.55, dead)
	raised = 0.34 * sin(rolled) + maxf(0.0, -0.87 * cos(rolled))

## the wall ahead goes on above it. A single step it only leans into, front feet first; and so it does over the top of a wall
static func _tall(b, yaw: float) -> bool:
	if b.get("world") == null: return true
	var at: Vector3 = b.pos + Vector3(sin(yaw), 0, cos(yaw)) * (b.half_w + 0.35)
	return b.world.is_solid(floori(at.x), floori(at.y + 1.3), floori(at.z))

func _on(i: int, body: Transform3D, q: Quaternion) -> void:
	pose[i] = body * Transform3D(Basis(q), at[i] - at[BODY])

## bends leg k from its hip so that it ends in this foot, the knee towards `out`
func _leg(k: int, s: float, hip: Vector3, foot: Vector3, out: Vector3) -> void:
	var to := foot - hip
	var r := clampf(to.length(), SHIN - THIGH + 0.02, THIGH + SHIN - 0.02)
	var d := to.normalized()
	var n := out - d * d.dot(out)
	n = n.normalized() if n.length_squared() > 0.0001 else Vector3(s, 0, 0)
	var c := clampf((THIGH * THIGH + r * r - SHIN * SHIN) / (2.0 * THIGH * r), -1.0, 1.0)
	var along := d * c + n * sqrt(1.0 - c * c)
	var knee := hip + along * THIGH
	var side := d.cross(n).normalized()  # square to the leg's own plane
	var x := along * s
	pose[THIGHS + k] = Transform3D(Basis(x, (side * s).cross(x), side * s), hip)
	var y := -(hip + d * r - knee).normalized()
	pose[THIGHS + 8 + k] = Transform3D(Basis(y.cross(side * s), y, side * s), knee)

func apply(skel: Skeleton3D) -> void:
	for i in pose.size():
		if bone[i] >= 0:
			skel.set_bone_pose_position(bone[i], pose[i].origin)
			skel.set_bone_pose_rotation(bone[i], pose[i].basis.get_rotation_quaternion())
