class_name GunBody
extends RefCounted
## A gun in a body's hands, seen from outside: the player's in the views from behind and in front, and the figure in the inventory.
## The hands do there what they do in first person: GunHands says where they are on the gun, and the arms reach for that
## (MobModel.reach), so a reload seen from behind is the same reload. In the model's space: it faces +z, its left is +x.

const PISTOLS := ["sidearm", "revolver", "flintlock"]
# where the grip is, and how far the barrel is turned left and tipped down, while it's carried
const CARRY := Vector3(-0.17, 1.02, 0.20)
const CARRY_TURN := Vector2(0.72, 0.22)
const CARRY_PISTOL := Vector3(-0.17, 1.02, 0.34)
const CARRY_PISTOL_TURN := Vector2(0.12, 0.30)
const LOADED_AT := Vector3(-0.08, 0.90, 0.22)
const AIMED := Vector3(-0.08, 1.45, 0.20)            # the grip with the sights at the eye
const AIMED_PISTOL := Vector3(-0.05, 1.44, 0.42)
const AIMED_LONE := Vector3(-0.21, 1.37, 0.53)       # a flintlock: held out at arm's length in one hand, below the eyes, and canted
const LONE_CANT := -0.35
const LONE_TURNS := Vector3(-0.28, 1.31, 0.02)       # (about the shoulder, so the arm stays straight)
const HIP_SHOT := 0.26                               # so much lower for a shot from the hip
const NECK := Vector3(0.0, 1.38, 0.04)               # what it turns about, looking up and down
const QUICKEST := 6.0        # metres a second
const EYE := Vector3(0.0, 1.60, 0.08)

class Moment:
	var kind := ""
	var aimed := 0.0           # 0 carried .. 1 at the eye
	var low := 0.0             # 1: ...or in front of the chest, for a shot from the hip
	var pitch := 0.0           # where it is aimed (+ up)
	var moved := Transform3D() # how the hands move it about
	var kick := 0.0
	var l := Vector3.ZERO      # what the hands have hold of, on the gun...
	var r := Vector3.ZERO
	var gripped := true        # the right one has it by the grip
	var l_at := Vector3.ZERO   # ...or where they are by the body...
	var r_at := Vector3.ZERO
	var l_on := 1.0            # ...and which of the two, 1 the gun
	var r_on := 1.0
	var left := 1.0            # 0: the left arm swings as it likes
	var was := {}              # where the hands were
	var up := 0.0              # 1: held out, whatever the rest of the body does (on a ladder)

## where a gun stands that nobody is busy with
## (fore: null for a pistol, which has none)
static func at_rest(m: Moment, fore) -> void:
	m.l = fore if not (m.kind in PISTOLS) else Vector3.ZERO
	m.left = 0.0 if m.kind in PISTOLS else 1.0

static func _carried(kind: String) -> Quaternion:
	var turn := CARRY_PISTOL_TURN if kind in PISTOLS else CARRY_TURN
	return Quaternion(Vector3.UP, PI + turn.x) * Quaternion(Vector3.RIGHT, -turn.y)

static func stands(m: Moment) -> Transform3D:
	var pistol := m.kind in PISTOLS
	var tip := clampf(m.pitch, -1.2, 1.2)
	var level := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, tip)
	var a := smoothstep(0.0, 1.0, m.aimed)
	var lone := m.kind == "flintlock"
	if lone: level = level * Basis(Vector3.BACK, LONE_CANT)
	var about := LONE_TURNS if lone else NECK
	var at := about + Basis(Vector3.RIGHT, -tip) * ((AIMED_LONE if lone else AIMED_PISTOL if pistol else AIMED) - Vector3(0.0, HIP_SHOT * m.low, 0.0) - about)
	var by := _carried(m.kind)
	var from := CARRY_PISTOL if pistol else CARRY
	if lone:      # loaded from the front: nearer, and steeper, or the short arms don't reach its muzzle
		var up := clampf(-m.moved.basis.z.y / 0.80, 0.0, 1.0)
		by = by * Quaternion(Vector3.UP, -0.30 * up) * Quaternion(Vector3.RIGHT, 0.55 * up)
		from = from.lerp(LOADED_AT, up)
	var t := Transform3D(Basis(by.slerp(level.get_rotation_quaternion(), a)), from.lerp(at, a))
	return t * Transform3D(Basis(Vector3.RIGHT, 0.10 * m.kick), Vector3(0.0, 0.0, 0.05 * m.kick)) * m.moved

## a place in front of the eyes, as first person has it, by this body
static func by_body(rig: Vector3) -> Vector3:
	return EYE + Vector3(-rig.x, rig.y, -rig.z)

## before MobModel.animate: where the hands have to be
static func reach(body: MobModel, m: Moment, dt := 0.0) -> void:
	var t := stands(m)
	var r := m.r_at.lerp(t * m.r, m.r_on)
	# the arms are short: a hand that can't get so far along the barrel takes it nearer
	var to := t * m.l
	var from := body.shoulder("armL")
	var far := body.arm_length("armL")
	for i in 10:
		if to.distance_squared_to(from) <= far * far: break
		to = to.lerp(t.origin, 0.12)
	var now := {"armL": body.within_reach("armL", m.l_at.lerp(to, m.l_on)), "armR": body.within_reach("armR", r)}
	for arm: String in now:      # (no arm is quicker than this, however short its way is in first person)
		if dt > 0.0 and m.was.has(arm): now[arm] = (m.was[arm] as Vector3).move_toward(now[arm], QUICKEST * dt)
	m.was = now
	body.reach = {"armL": now.armL, "armR": now.armR, "gun": true, "left": m.left, "up": m.up, "lone": m.kind == "flintlock"}

## after it: the gun, where the hands have it; in the right fist, across the body, while the arms do something else (climbing, riding)
static func hold(body: MobModel, gun: Node3D, m: Moment) -> void:
	var t := stands(m)
	var by_right := m.r_on if m.gripped else 0.0
	var share := maxf(body.reached, m.up)
	t.origin += (body.fist("armR") - t * m.r) * maxf(by_right, 1.0 - share)
	gun.transform = Transform3D(Basis((_carried(m.kind) if share < 0.99 else t.basis.get_rotation_quaternion()).slerp(t.basis.get_rotation_quaternion(), share)), t.origin)
