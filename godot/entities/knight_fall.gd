extends RefCounted
## How the Barrow Knight ends, one of three ways, and never the same one twice running.
## KNEELS: it goes down on one knee and drives its blade into the floor before it; the light goes out
## of it, its head sinks, and it crumbles to dust from the helmet down. The blade is left standing alone a moment, then
## that goes too. mob_model.gd asks for the pose and the crumbling (mob.gdshader, crumble), knight.gd for the dust.

const KNEEL := 0.55                   # seconds until it's down and the blade is in the floor
const DUST := 1.5                     # when it begins to crumble
const GONE := 3.3                     # when only the blade is left
const BLADE := 4.1                    # when that begins to go
const LAST := 4.8
const TOP := 2.3                      # over its helmet
const EDGE := -0.4                    # all but what it holds out is dust
const LOW := 0.56                     # how high its hips are, kneeling
const THIGH := 0.47
const SHIN := 0.48
const BLADE_AT := Vector2(0.06, 0.79) # x, z: where the blade stands (mob.gdshader, outlasts)
const LONGER := 2.5                   # and how much lower that counts, to go last

## FELLED: it stands swaying, stiff as a post, goes over backward its whole length and lies there; then it crumbles, helmet first.
## EMPTY: the light goes out and there's nobody in there: the helmet drops, the shield, the blade, the plate, and the legs stand
## on their own a moment before they go too. Both fall by their own weight (tumble.gd).
enum { KNEELS, FELLED, EMPTY }
static var _last := -1

var how := KNEELS
var late := 0.0                       # how much later than kneeling it begins to crumble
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
	how = randi() % 3 if _last < 0 else (_last + 1 + randi() % 2) % 3
	_last = how
	late = [0.0, 1.0, 1.3][how]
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
			"A":                                    # the knee it's on, a little behind it, and that shin along the floor
				at = hip + Vector3(_at[i].x, 0, 0)
				q = Quaternion(Vector3.RIGHT, 0.36)
			"KA": q = Quaternion(Vector3.RIGHT, 1.5)
			"B":                                    # the other foot stands flat before it, its knee up
				at = hip + Vector3(_at[i].x, 0, 0)
				q = Quaternion(Vector3.RIGHT, -acos((hip.y - SHIN) / THIGH))
			"KB": q = Quaternion.IDENTITY
			"head":
				q = lean * Quaternion(Vector3.RIGHT, 0.12 + 0.42 * bows)
			"armR":                                 # out in front, the blade straight down
				at.y -= 0.06
				q = Quaternion(Vector3.UP, -0.5) * Quaternion(Vector3.RIGHT, -PI * 0.5) * Quaternion(Vector3.UP, PI)
			"armL":                                 # the shield sinks to the floor beside it
				q = Quaternion(Vector3.BACK, 0.1) * Quaternion(Vector3.RIGHT, 0.1 - 0.1 * bows)
		var w := _was[i]
		skel.set_bone_pose_rotation(i, w.basis.get_rotation_quaternion().slerp(q, k))
		var place := w.origin.lerp(at, k)
		if _tags[i] == "KA" or _tags[i] == "KB":        # (a shin hangs on its thigh, the part before it)
			place = skel.get_bone_pose(i - 1) * (_at[i] - _at[i - 1])
		skel.set_bone_pose_position(i, place)

## sets it going: m is the Knight
func begin(fall, m) -> void:
	var ahead := Vector3(sin(m.yaw), 0, cos(m.yaw))
	if how == FELLED:
		fall.stiff = 2.6
		for p in fall.parts: p.v = -ahead * 0.62 * (p.x.y - m.body.pos.y)      # from its heels
	else:
		var side := ahead.cross(Vector3.UP)
		for p in fall.parts:
			p.wait = {"head": 0.35, "armL": 0.62, "armR": 0.8, "torso": 1.05, "A": 1.5, "B": 1.66, "KA": 1.78, "KB": 2.0}.get(p.tag, 1.0)
			match p.tag:
				"head": p.v = ahead * 1.3 + side * randf_range(-0.5, 0.5); p.w = side * -3.0
				"armL": p.v = side * -0.7
				"armR": p.v = side * 0.7 + ahead * 0.3
				"torso": p.v = -ahead * 0.5; p.w = side * 1.2
				_:                       # over like a felled post, about its foot
					var way := (ahead * randf_range(-1.0, 1.0) + side * (0.7 if p.tag.ends_with("A") else -0.7)).normalized()
					p.v = way * 0.9
					p.w = Vector3.UP.cross(way) * 3.6
	fall.bounce = 0.12
	fall.landed = func(at: Vector3, hard: float) -> void:
		if m.manager != null: m.manager.sfx("metal", at, clampf(hard * 0.14, 0.2, 0.8), {"pitch": randf_range(0.55, 0.8)})
