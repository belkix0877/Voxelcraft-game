extends RefCounted
## How the skeleton dies: nothing holds it up any more. The skull goes first, the arms after it, then the legs give way under
## the ribs, and every bone comes down on its own: it falls, bounces a little, rocks and lies flat. The skull drops at your
## side of the heap, tips over onto its ear, and goes on looking at you until its eyes are out. The bow lies by the arm that
## held it. mob_model.gd asks apply() for the pose; places are the model's (its feet at y 0, facing +z).

const G := 20.0                       # blocks a second, a second
const BOUNCE := 0.26                  # of the speed it lands with
const HEAP := 1.7                     # seconds until everything lies still
const EYES := 1.9                     # and until its eyes are out

class Bone:
	var i := 0                        # which part
	var half := Vector3.ONE           # half its box, and the box's middle seen from the part's pivot
	var mid := Vector3.ZERO
	var from := Vector3.ZERO          # (all places are of the box's middle)
	var turned := Quaternion.IDENTITY
	var to := Vector2.ZERO            # x, z
	var rest := Quaternion.IDENTITY
	var on := 0.0                     # what it comes to lie on
	var wait := 0.0
	var falls := 0.3                  # seconds in the air
	var rock := Vector3.RIGHT
	var rolls := 0.0                  # the skull: which way it tips over, -1 or 1
	var at := Vector3.ZERO            # where it is now, and how it's turned
	var q := Quaternion.IDENTITY

var bones: Array[Bone] = []
var _t := 0.0

## half the height of a box turned like this
static func tall(half: Vector3, q: Quaternion) -> float:
	var b := Basis(q)
	return absf(b.x.y) * half.x + absf(b.y.y) * half.y + absf(b.z.y) * half.z

## a turn that lays the part's own axes along these
static func lain(x: Vector3, y: Vector3) -> Quaternion:
	return Basis(x, y, x.cross(y)).get_rotation_quaternion()

## parts, skel: the model's; blow: the way it was struck, seen by the model
func _init(parts: Array, skel: Skeleton3D, blow: Vector2) -> void:
	var back := Vector3(blow.x, 0, blow.y).normalized() if blow.length() > 0.3 else Vector3.FORWARD
	back = back.rotated(Vector3.UP, randf_range(-0.35, 0.35))
	var over := back.cross(Vector3.UP)                      # to one side
	var hand := 1.0 if randf() < 0.5 else -1.0
	for i in parts.size():
		var tag := String(parts[i].tag)
		var box: AABB = parts[i].box
		var pose := skel.get_bone_pose(i)
		var b := Bone.new()
		b.i = i
		b.half = box.size * 0.5
		b.mid = box.get_center()
		b.turned = pose.basis.get_rotation_quaternion()
		b.from = pose.origin + b.turned * b.mid
		var side := signf(parts[i].pivot.x)
		match tag:
			"head":
				# it drops on the near side and tips over sideways, so it's still facing the way it did
				b.wait = 0.0
				b.rolls = hand
				var face := clampf(atan2(-back.x, -back.z), -1.2, 1.2)
				b.rest = Quaternion(Vector3.UP, face + randf_range(-0.2, 0.2))
				var way := b.rest * Vector3.RIGHT * hand
				b.to = _flat(-back * 0.34 - way * 0.1)
				b.rock = b.rest * Vector3.BACK
			"armL", "armR":
				b.wait = 0.07 if side == hand else 0.13
				var out := (Vector3.RIGHT * side).rotated(Vector3.UP, randf_range(-0.5, 0.5))
				var along := Vector3.BACK.rotated(Vector3.UP, side * randf_range(0.2, 1.1))
				# the long way flat on the ground, and the bow with it
				var up := Vector3.UP * side
				b.rest = lain(up, along.cross(up))
				b.to = _flat(out * randf_range(0.42, 0.55) + along * 0.12)
				b.rock = along
			"torso":
				b.wait = 0.2
				b.rest = lain(over * (-1.0 if back.z > 0.0 else 1.0), back)      # on its back, or on its face
				b.to = _flat(back * 0.34)
				b.on = 0.05                                 # (its own legs are under it)
				b.rock = over
			_:
				b.wait = 0.15 if side == hand else 0.19
				var knee := (-back).rotated(Vector3.UP, side * randf_range(0.5, 1.2) * signf(over.x + 0.001))
				b.rest = lain(Vector3.UP * side, knee)
				b.to = _flat(Vector3(side * 0.16, 0, 0) - knee * 0.12)
				b.rock = knee
		b.at = b.from
		b.q = b.turned
		b.falls = sqrt(2.0 * maxf(0.02, b.from.y - tall(b.half, b.rest) - b.on) / G)
		bones.append(b)

static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

## how bright its eyes still are, 0..1
static func eyes_at(t: float) -> float:
	return clampf(1.0 - (t - 0.5) / (EYES - 0.5), 0.0, 1.0) if t < EYES else 0.0

func still() -> bool:
	return _t >= HEAP

## on_ground: struck into the air it holds together until it lands
func step(dt: float, on_ground: bool) -> void:
	if _t >= EYES: return
	_t += dt * (1.0 if on_ground or _t > 0.12 else 0.2)
	for b in bones: _fall(b, _t - b.wait)

func _fall(b: Bone, u: float) -> void:
	if u <= 0.0: return
	var flown := minf(1.0, u / b.falls)
	var after := maxf(0.0, u - b.falls)                     # since it landed
	# along the ground: most of the way in the air, the rest sliding
	var gone := flown * 0.72 + 0.28 * (1.0 - exp(-after * 7.0)) * (1.0 if after > 0.0 else 0.0)
	b.q = b.turned.slerp(b.rest, smoothstep(0.0, 1.0, minf(1.0, u / (b.falls * 1.15))))
	var where := Vector2(b.from.x, b.from.z).lerp(b.to, gone)
	if after > 0.0:
		b.q = Quaternion(b.rock, 0.16 * exp(-after * 7.0) * sin(after * 24.0)) * b.q
	if b.rolls != 0.0 and after > 0.12:
		# up on its edge, over it, and down on its ear
		var r := clampf((after - 0.12) / 0.5, 0.0, 1.0)
		r = r * r * (3.0 - 2.0 * r)
		r += 0.07 * sin(clampf((after - 0.62) / 0.3, 0.0, 1.0) * PI) * -1.0
		b.q = Quaternion(b.rock, -b.rolls * r * PI * 0.5) * b.q
		var way := b.rest * Vector3.RIGHT * b.rolls
		where += _flat(way) * r * (b.half.x + b.half.y)
	var ground := tall(b.half, b.q) + b.on * flown
	var y := b.from.y - 0.5 * G * u * u
	if after > 0.0:
		# two bounces, each lower
		var v := BOUNCE * G * b.falls
		var w := after
		y = 0.0
		for k in 2:
			var up := 2.0 * v / G
			if w < up:
				y = ground + v * w - 0.5 * G * w * w
				break
			w -= up
			v *= BOUNCE
	b.at = Vector3(where.x, maxf(y, ground), where.y)

func apply(skel: Skeleton3D) -> void:
	for b in bones:
		skel.set_bone_pose_rotation(b.i, b.q)
		skel.set_bone_pose_position(b.i, b.at - b.q * b.mid)
