extends RefCounted
## How the zombie dies: whatever drove it lets go. Its knees give and it drops onto them, it sways there a moment with its
## head on its chest, then it falls forward its whole length onto its face; the arm that was out for you comes down last.
## Every part is worked out from the hips, in the model's space (its feet at y 0, facing +z). mob_model.gd asks for the pose.

const KNEEL := 0.34                   # seconds until it's on its knees
const FALL := 0.62                    # when it begins to go over
const DOWN := 0.98                    # and is on its face
const SLAP := 1.22                    # and its arm lies too
const THICK := 0.16                   # from its toes, or its chest, to the middle of it

var hips := Vector3.ZERO              # the point everything hangs from, standing
var _tags: Array[String] = []
var _at: Array[Vector3] = []
var _was: Array[Quaternion] = []
var _lead := "armL"
var _t := 0.0

func _init(parts: Array, skel: Skeleton3D, lead: String) -> void:
	_lead = lead
	for i in parts.size():
		_tags.append(String(parts[i].tag))
		_at.append(parts[i].pivot)
		_was.append(skel.get_bone_pose_rotation(i))
		if _tags[-1] == "torso": hips = parts[i].pivot

## how far over it leans, 0 upright .. 1 on its face: slowly at first, faster and faster, and a little back up as it lands
static func over(t: float) -> float:
	var f := (t - FALL) / (DOWN - FALL)
	if f <= 0.0: return 0.0
	if f < 1.0: return f * f * (0.3 + 0.7 * f)
	return 1.0 - 0.05 * sin(clampf((t - DOWN) / 0.16, 0.0, 1.0) * PI)

func step(dt: float, on_ground: bool) -> void:
	_t += dt * (1.0 if on_ground or _t > 0.1 else 0.2)

func apply(skel: Skeleton3D) -> void:
	var knees := clampf(_t / KNEEL, 0.0, 1.0)
	knees *= knees                                                    # it drops, it doesn't sit down
	var jolt := sin(clampf((_t - KNEEL) / 0.2, 0.0, 1.0) * PI) * 0.05
	var sway := sin(clampf((_t - KNEEL) / (FALL - KNEEL), 0.0, 1.0) * PI) * 0.12
	var o := over(_t)
	# the legs fold away behind it, toes on the ground, and the hips come down as far as that lets them
	var fold := lerpf(knees * 1.43, PI * 0.5, o)
	var h := hips.y * cos(fold) + THICK * sin(fold) + jolt * (1.0 - o)
	var hip := Vector3(0, h, lerpf(0.0, 0.10, knees))
	var lean := Quaternion(Vector3.RIGHT, lerpf(0.10 * knees - sway, PI * 0.5, o))
	var loose := smoothstep(0.0, 0.25, _t)
	for i in _tags.size():
		var q := Quaternion.IDENTITY
		var off := _at[i] - hips
		match _tags[i]:
			"A", "B":
				q = _was[i].slerp(Quaternion(Vector3.UP, 0.12 * signf(off.x)) * Quaternion(Vector3.RIGHT, fold), loose)
				skel.set_bone_pose_position(i, hip + Vector3(off.x, 0, 0))
				skel.set_bone_pose_rotation(i, q)
				continue
			"head":
				# on its chest while it kneels; lying, it's turned to one side
				q = Quaternion(Vector3.RIGHT, 0.55 * knees * (1.0 - o)) * Quaternion(Vector3.UP, 1.25 * o * (1.0 if _lead == "armL" else -1.0))
				off.z -= 0.14 * o                        # (its cheek is on the ground, not in it)
			"armL", "armR":
				var side := signf(off.x)
				off.z -= 0.05 * o
				if _tags[i] == _lead:
					# flung up as it goes over, then it drops: out past its head, flat on the ground
					var drop := clampf((_t - DOWN) / (SLAP - DOWN), 0.0, 1.0)
					var up := lerpf(0.25, -2.3, smoothstep(FALL, DOWN - 0.06, _t))    # from straight ahead, up past its head
					q = Quaternion(Vector3.UP, -0.12 * side) * Quaternion(Vector3.RIGHT, lerpf(up, -1.57, drop * drop))
				else:
					q = Quaternion(Vector3.BACK, 0.18 * side) * Quaternion(Vector3.RIGHT, lerpf(1.5, 1.62, o))
			_: pass
		var at := hip + lean * off
		q = _was[i].slerp(q, loose) if _t < 0.3 else q
		skel.set_bone_pose_rotation(i, lean * q)
		skel.set_bone_pose_position(i, at)
