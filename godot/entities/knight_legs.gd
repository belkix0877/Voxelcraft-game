extends RefCounted
## The Barrow Knight's legs, a thigh (A, B) and a shin (KA, KB) each. The knee lifts the foot as it swings forward and is all but
## straight while it carries. Behind the shield, and as it swings its blade, it stands braced: the shield's foot before it, the
## other back. Stunned, both knees give. Whatever they do, the body comes down with them, so its feet are on the ground.

const THIGH := 0.47
const SHIN := 0.48
const SOLE := 0.11                    # half as long as its foot

var a := 0.0                          # each part against the upright, forward is less than nothing
var ka := 0.0
var b := 0.0
var kb := 0.0
var sinks := 0.0                      # how much lower its hips are than standing straight

static func reach(thigh: float, shin: float) -> float: return THIGH * cos(thigh) + SHIN * cos(shin) + SOLE * absf(sin(shin))

func step(phase: float, walk: float, brace: float, slump: float, crouch: float) -> void:
	brace *= 1.0 - walk
	var s := sin(phase) * 0.5 * walk
	var low := 0.3 * crouch * walk         # (it runs at you low, behind the shield)
	var up_a := maxf(0.0, -cos(phase)) * walk
	var up_b := maxf(0.0, cos(phase)) * walk
	a = lerpf(lerpf(s - 0.45 * up_a - low, 0.35, brace), -0.95, slump)
	b = lerpf(lerpf(-s - 0.45 * up_b - low, -0.75, brace), -0.85, slump)
	ka = a + lerpf(lerpf(0.06 * walk + 0.95 * up_a + low * 2.0, 0.55, brace), 1.5, slump)
	kb = b + lerpf(lerpf(0.06 * walk + 0.95 * up_b + low * 2.0, 0.8, brace), 1.35, slump)
	sinks = THIGH + SHIN - maxf(reach(a, ka), reach(b, kb))

func turn(tag: String) -> Quaternion:
	return Quaternion(Vector3.RIGHT, {"A": a, "KA": ka, "B": b, "KB": kb}[tag])

## how far a part is from where it is standing straight
func shift(tag: String) -> Vector3:
	var off := Vector3(0, -sinks, 0)
	if tag == "KA" or tag == "KB":
		var th := a if tag == "KA" else b
		off += Vector3(0, THIGH * (1.0 - cos(th)), -THIGH * sin(th))
	return off
