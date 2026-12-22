extends RefCounted
## The Mire Warden's body (legacy-web 12_models.js LATER_MODELS.warden, exported to characters.json): every part the
## animation drives is there, the head and the lantern stay above the water while it floats (2.7 of its 4 blocks
## under), it stands on the ground, and mobs.json has its entry.

const FLOAT_DEPTH := 2.7

func _parts() -> Array:
	var f := FileAccess.open("res://assets/data/characters.json", FileAccess.READ)
	var j: Dictionary = JSON.parse_string(f.get_as_text())
	return j.geo.get("warden", [])

## lowest and highest y of a part, in the creature's own space (its boxes plus its pivot)
static func _span(p: Dictionary) -> Vector2:
	var pos: Array = p.geo.pos
	var lo := INF
	var hi := -INF
	for i in range(1, pos.size(), 3):
		var y := float(pos[i]) + float(p.pivot[1])
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return Vector2(lo, hi)

func test_parts() -> String:
	var parts := _parts()
	if parts.is_empty(): return "no warden model in characters.json"
	var tags := {}
	for p: Dictionary in parts:
		tags[p.tag] = true
	for want in ["legL", "legR", "torso", "head", "lantern", "armL", "armR"]:
		if not tags.has(want): return "no %s part" % want
	if not MobModel.has_model("warden"): return "MobModel doesn't know the warden"
	return ""

func test_head_and_lantern_above_the_water() -> String:
	for p: Dictionary in _parts():
		if p.tag == "head" or p.tag == "lantern":
			var s := _span(p)
			if s.x < FLOAT_DEPTH - 0.4: return "%s reaches down to %.2f, under the water when it floats" % [p.tag, s.x]
			if p.tag == "lantern" and s.x < FLOAT_DEPTH: return "the lantern hangs to %.2f, under the float line %.1f" % [s.x, FLOAT_DEPTH]
	return ""

func test_stands_on_the_ground() -> String:
	var lo := INF
	var hi := -INF
	for p: Dictionary in _parts():
		var s := _span(p)
		lo = minf(lo, s.x)
		hi = maxf(hi, s.y)
	if absf(lo) > 0.05: return "its feet are at %.2f, not on the ground" % lo
	if hi < 3.3 or hi > 4.3: return "it is %.2f tall, the design says about 4" % hi
	return ""

func test_mobs_entry() -> String:
	var d: Dictionary = MobManager.defs().get("warden", {})
	if d.is_empty(): return "no warden in mobs.json"
	if int(d.hp) != 420 or not bool(d.get("boss", false)): return "warden entry: %s" % d
	if absf(float(d.h) - 4.0) > 0.01: return "warden height %s" % d.h
	return ""
