extends RefCounted
## How the spider walks: every leg joined at hip and knee, standing feet that keep their place on the ground, never fewer
## than three of them down, its belly to the wall as it climbs, and on its back when it's dead.

const DT := 1.0 / 60.0
const SM := MobModel.SpiderMoves

class Walker:
	class Block:
		var hit_wall := false
		var world = null
		var pos := Vector3(0, 0, 0.5)
		var half_w := 0.65
	var body := Block.new()
	var type := "spider"
	var dead := 0.0
	var yaw := 0.0
	var hspeed := 0.0
	var speed := 3.1
	var size := 2
	var vel_y := 0.0
	var on_ground := true
	var looking := false
	var look_at := Vector3(0, 1.6, 6)
	var head_y := 0.55
	var global_position := Vector3.ZERO
	var draw := 0.0
	var attack_anim := 0.0
	var sheared := false
	var sky := 1.0
	var blk := 0.0
	var hurt := 0.0
	var burn := 0.0
	var chasing := false

func _make() -> Array:
	return [MobModel.new("spider", 0.65), Walker.new()]

## the leg's chain: how far the knee and the foot are from where the parts before them end
func _gap(b: MobModel) -> String:
	var p: Array[Transform3D] = b._spider.pose
	for k in 8:
		var s := 1.0 if (k & 1) == 1 else -1.0
		var knee := p[SM.THIGHS + k] * Vector3(s * SM.THIGH, 0, 0)
		if knee.distance_to(p[SM.THIGHS + 8 + k].origin) > 0.002: return "leg %d comes apart at the knee" % k
		var foot := p[SM.THIGHS + 8 + k] * Vector3(0, -SM.SHIN, 0)
		if foot.distance_to(b._spider.feet[k]) > 0.03: return "leg %d ends %.2f from its foot" % [k, foot.distance_to(b._spider.feet[k])]
		var hip := (p[SM.BODY] * (b._spider.at[SM.THIGHS + k] - b._spider.at[SM.BODY]))
		if hip.distance_to(p[SM.THIGHS + k].origin) > 0.002: return "leg %d has left the body" % k
		for q in [SM.THIGHS + k, SM.THIGHS + 8 + k]:
			if absf(p[q].basis.determinant() - 1.0) > 0.01: return "leg %d is turned inside out" % k
	return ""

func test_it_has_every_part() -> String:
	var b: MobModel = _make()[0]
	var said := ""
	if b._spider == null: said = "it isn't built from spider_v2"
	else:
		for i in b._spider.bone.size():
			if b._spider.bone[i] < 0: said = "part %d is missing" % i
		if b.parts.size() != b._spider.bone.size(): said = "%d parts, but %d are moved" % [b.parts.size(), b._spider.bone.size()]
	b.free()
	return said

func test_standing_feet_keep_their_place() -> String:
	var said := ""
	for v in [1.2, 3.1]:
		var r := _make(); var b: MobModel = r[0]; var m: Walker = r[1]
		m.hspeed = v
		for n in 120: b.animate(m, DT)
		var was: Array = b._spider.feet.duplicate()
		var knees_up := true
		for n in 200:
			b.animate(m, DT)
			var down := 0
			for k in 8:
				var f: Vector3 = b._spider.feet[k]
				if f.y < 0.001:
					down += 1
					if was[k].y < 0.001:
						var slip: float = absf((f.z - was[k].z) / DT + v)      # (the ground runs back under it)
						if slip > v * 0.12 + 0.05: said = "at %.1f m/s foot %d slides %.2f m/s" % [v, k, slip]
				if b._spider.pose[SM.THIGHS + 8 + k].origin.y < b._spider.pose[SM.THIGHS + k].origin.y: knees_up = false
			if down < 3: said = "only %d feet down at %.1f m/s" % [down, v]
			if not knees_up: said = "a knee hangs below its hip"
			if said == "": said = _gap(b)
			was = b._spider.feet.duplicate()
		b.free()
	return said

func test_nothing_comes_apart() -> String:
	var said := ""
	for what in ["bite", "hurt", "leap", "climb", "dead", "turn"]:
		var r := _make(); var b: MobModel = r[0]; var m: Walker = r[1]
		for n in 40: b.animate(m, DT)
		var high := 0.0
		for n in 80:
			match what:
				"bite": m.attack_anim = maxf(0.0, 1.0 - n * DT * 3.0)
				"hurt": m.hurt = maxf(0.0, 0.35 - n * DT)
				"leap": m.on_ground = n > 40; m.vel_y = 6.0 - n * 0.4
				"climb": m.on_ground = false; m.body.hit_wall = true; m.vel_y = 3.2
				"dead": m.dead = 0.001 + n * DT
				"turn": m.yaw += DT * 3.0
			b.animate(m, DT)
			if said == "" : said = _gap(b)
			if said != "": said += " (%s)" % what; break
			if what == "turn":
				for k in 8: high = maxf(high, b._spider.feet[k].y)
		match what:
			"climb":
				for k in 8:
					if absf(b._spider.feet[k].z - SM.WALL) > 0.2: said = "climbing, foot %d is %.2f from the wall" % [k, b._spider.feet[k].z - SM.WALL]
				if b._spider.pose[SM.HEAD].origin.y < b._spider.pose[SM.ABDOMEN].origin.y + 0.2: said = "it climbs tail first"
			"dead":
				if b.transform.basis.y.y > -0.95: said = "dead, it doesn't lie on its back"
			"turn":
				if high < 0.04: said = "it turns on the spot like a statue"
		b.free()
		if said != "": return said
	return ""

class Ledge:                              # a wall so many blocks high, one block ahead
	var high := 1
	func is_solid(_x: int, y: int, z: int) -> bool: return z >= 1 and y < high

func test_it_leans_into_a_step_and_stands_up_to_a_wall() -> String:
	var said := ""
	for high in [1, 4]:
		var r := _make(); var b: MobModel = r[0]; var m: Walker = r[1]
		var on := Ledge.new()
		on.high = high
		m.body.world = on
		m.body.hit_wall = true
		m.on_ground = false
		m.vel_y = 3.2
		for n in 60: b.animate(m, DT)
		if high == 1 and (b._spider.climb < 0.2 or b._spider.climb > 0.6): said = "one step turns it %.2f of the way to a wall" % b._spider.climb
		if high == 4 and b._spider.climb < 0.99: said = "it doesn't put its belly to a wall"
		if said == "": said = _gap(b)
		b.free()
	return said
