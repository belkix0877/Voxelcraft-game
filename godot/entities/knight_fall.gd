extends RefCounted
## How the Barrow Knight ends: it goes down on one knee and drives its blade into the floor before it; the light goes out
## of it, its head sinks, and it crumbles to dust from the helmet down. The blade is left standing alone a moment, then
## that goes too. mob_model.gd asks for the pose and the crumbling (mob.gdshader, crumble), knight.gd for the dust.

const KNEEL := 0.55                   # seconds until it's down and the blade is in the floor
const DUST := 1.5                     # when it begins to crumble
const GONE := 3.3                     # when only the blade is left
const BLADE := 4.1                    # when that begins to go
const LAST := 4.8
const TOP := 2.3                      # over its helmet
const EDGE := -0.4                    # all but what it holds out is dust
const LOW := 0.5                      # how high its hips are, kneeling
const BLADE_AT := Vector2(0.06, 0.79) # x, z: where the blade stands (mob.gdshader, outlasts)
const LONGER := 2.5                   # and how much lower that counts, to go last

var _tags: Array[String] = []
var _at: Array[Vector3] = []
var _was: Array[Transform3D] = []
var _hips := Vector3(0, 0.95, 0)

## what is higher than this is dust already, `t` seconds after its death
static func crumbled(t: float) -> float:
	if t < DUST: return 9.0
	if t < GONE: return lerpf(TOP, EDGE, (t - DUST) / (GONE - DUST))
	if t < BLADE: return EDGE
	return lerpf(EDGE, -3.1, clampf((t - BLADE) / (LAST - BLADE), 0.0, 1.0))

## the glow of its plate (1 as it lived)
static func light(t: float) -> float:
	return 1.0 - smoothstep(0.2, DUST, t)

func _init(parts: Array, skel: Skeleton3D) -> void:
	for i in parts.size():
		_tags.append(String(parts[i].tag))
		_at.append(parts[i].pivot)
		_was.append(skel.get_bone_pose(i))
		if _tags[-1] == "torso": _hips = parts[i].pivot

func apply(skel: Skeleton3D, t: float) -> void:
	var k := clampf(t / KNEEL, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var jolt := sin(clampf((t - KNEEL) / 0.22, 0.0, 1.0) * PI) * 0.03
	var bows := smoothstep(KNEEL, DUST, t)
	var hip := Vector3(0, LOW - jolt, 0)
	var lean := Quaternion(Vector3.RIGHT, 0.16 + 0.1 * bows)
	for i in _tags.size():
		var at := hip + lean * (_at[i] - _hips)
		var q := lean
		match _tags[i]:
			"A":                                    # the knee it's on: that leg lies back, toes on the floor
				at = hip + Vector3(_at[i].x, 0, 0)
				q = Quaternion(Vector3.RIGHT, 1.14)
			"B":                                    # the other foot stands before it (the rest of that leg is under the floor)
				at = Vector3(_at[i].x + 0.03, LOW + 0.03, 0.24)
				q = Quaternion.IDENTITY
			"head":
				q = lean * Quaternion(Vector3.RIGHT, 0.12 + 0.42 * bows)
			"armR":                                 # out in front, the blade straight down
				q = Quaternion(Vector3.UP, -0.5) * Quaternion(Vector3.RIGHT, -PI * 0.5) * Quaternion(Vector3.UP, PI)
			"armL":                                 # the shield sinks to the floor beside it
				q = Quaternion(Vector3.BACK, 0.1) * Quaternion(Vector3.RIGHT, 0.1 - 0.1 * bows)
		var w := _was[i]
		skel.set_bone_pose_rotation(i, w.basis.get_rotation_quaternion().slerp(q, k))
		skel.set_bone_pose_position(i, w.origin.lerp(at, k))
