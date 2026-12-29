class_name BowBody
extends RefCounted
## The bow in a body's hands, seen from outside: the player's in the views from behind and in front, the figure in the
## inventory, and an echo of someone who fought from afar. Both hands reach for the bow and the string (MobModel.reach), so
## they are where the bow is, whatever the rest of the body does. In the model's space: it faces +z, its left is +x.

const LOW := Vector3(0.13, 0.90, 0.37)          # the grip while it's carried
const LOW_TURN := Vector3(-0.42, 0.55, 0.62)    # tipped down, turned left, leaning right
const CHIN := Vector3(0.115, 1.250, 0.225)      # the end of the arrow at full draw: under the chin, in front of the chest
const PULL := 0.21                              # the arms are short: not as far back as BowModel.PULL
const CANT := 0.25
const BELT := Vector3(-0.36, 0.78, -0.06)
const FIST := 0.29                              # from the elbow to the middle of the fist

## what a moment looks like: BowView has it for the player
class Moment:
	var raised := 0.0          # 0 carried low .. 1 levelled
	var pull := 0.0            # 0..1
	var pitch := 0.0           # where it is aimed (+ up)
	var nock := 1.0            # BowView.nock
	var arrows := true
	var string := Vector3.ZERO # where the string stands (BowModel's space), if not just pulled

## where the grip goes, and how the bow is turned
static func _stands(m: Moment) -> Transform3D:
	var low := Basis(Vector3.UP, PI + LOW_TURN.y) * Basis(Vector3.RIGHT, LOW_TURN.x) * Basis(Vector3.BACK, -LOW_TURN.z)
	var full := BowModel.at_rest() + Vector3(0.0, 0.0, PULL)
	var square := Quaternion((full - BowModel.REST).normalized(), Vector3.BACK)
	var level := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, clampf(m.pitch, -1.2, 1.2)) * Basis(Vector3.BACK, -CANT) * Basis(square)
	var a := smoothstep(0.0, 1.0, m.raised)
	return Transform3D(Basis(low.get_rotation_quaternion().slerp(level.get_rotation_quaternion(), a)), LOW.lerp(CHIN - level * full, a))

static func _string(m: Moment) -> Vector3:
	if m.string != Vector3.ZERO: return m.string
	return BowModel.at_rest() + Vector3(0.0, 0.0, PULL * m.pull)

## before MobModel.animate: where the hands have to be
static func reach(body: MobModel, m: Moment) -> void:
	var t := _stands(m)
	var l := body.within_reach("armL", t.origin)
	t.origin = l
	var on := t * _string(m)
	var r := on
	if m.nock < BowView.AT_BELT: r = on.lerp(BELT, smoothstep(0.0, 1.0, m.nock / BowView.AT_BELT))
	elif m.nock < 1.0: r = BELT.bezier_interpolate(BELT + Vector3(-0.05, 0.10, 0.25), t * Vector3(0.10, 0.02, 0.16), on, smoothstep(BowView.AT_BELT, 1.0, m.nock))
	body.reach = {"armL": l, "armR": r, "drawn": smoothstep(0.0, 1.0, m.raised) if m.nock >= 1.0 else 0.0, "free": 0.0 if m.arrows or m.nock > BowView.AT_BELT else smoothstep(0.5, 1.0, m.nock / BowView.AT_BELT)}

## after it: the bow where the left hand is, the string where the right one has it
static func hold(body: MobModel, bow: BowModel, m: Moment) -> void:
	var t := _stands(m)
	t.origin = body.fist("armL")
	bow.transform = t
	bow.pull_to(_string(m))
	bow.arrow.visible = m.nock >= BowView.AT_BELT and m.arrows or m.nock > BowView.AT_BELT
	if not bow.arrow.visible: return
	var at := t.affine_inverse() * body.fist("armR") if m.nock < 1.0 else bow.nock
	bow.arrow.transform = BowModel.arrow_at(at)
