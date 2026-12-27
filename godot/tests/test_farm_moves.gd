extends RefCounted
## The farm animals' jointed models (FarmMoves): hooves on the ground and not sliding, a muzzle that reaches the grass,
## nothing that snaps, and grazing only where there is grass.

const DT := 1.0 / 60.0

class Creature:
	var type := "cow"; var dead := 0.0; var yaw := 0.0; var hspeed := 0.0; var speed := 1.3; var size := 2; var vel_y := 0.0
	var on_ground := true; var looking := false; var look_at := Vector3.ZERO; var head_y := 1.2; var global_position := Vector3.ZERO
	var draw := 0.0; var attack_anim := 0.0; var sheared := false; var sky := 1.0; var blk := 0.0; var hurt := 0.0; var burn := 0.0
	var max_hp := 10.0; var body = null; var grass := true; var bites := 0
	func can_graze() -> bool: return grass
	func graze_bite() -> void: bites += 1

static func _kinds() -> Array:
	return MobModel.FarmMoves.KINDS.keys()

static func _make(kind: String) -> Array:
	var b := MobModel.new(kind, 0.45)
	var m := Creature.new()
	m.type = kind
	b.look_t = 1e9; b.t_look = 0.0; b.t_look_p = 0.0; b.graze_t = 1e9
	return [b, m]

## the middle of a hoof's sole, in the model's space
static func _foot(b: MobModel, tag: String, height: float) -> Vector3:
	return _pose(b, tag) * Vector3(0, -height, 0)

## where a part really is now (outside the scene tree the skeleton only works that out when told to)
static func _pose(b: MobModel, tag: String) -> Transform3D:
	b.skel.force_update_all_bone_transforms()
	return b.skel.get_bone_global_pose(b.part_index(tag))

func test_every_farm_animal_uses_its_new_model() -> String:
	for kind in _kinds():
		if MobModel.source_model(kind) != kind + "_v2": return "%s is built from %s" % [kind, MobModel.source_model(kind)]
		var b := MobModel.new(kind, 0.45)
		for p in b.parts:
			if not String(p.tag) in MobModel.FarmMoves.PARTS: b.free(); return "%s has a part nothing moves: %s" % [kind, p.tag]
		for tag in MobModel.FarmMoves.PARTS.slice(0, 16 if kind != "mossling" else 19):
			if b.part_index(tag) < 0: b.free(); return "%s has no %s" % [kind, tag]
		b.free()
	return ""

## standing, walking and running: at every moment some hoof of each pair touches the ground, and none goes under it
func test_hooves_stay_on_the_ground() -> String:
	for kind in _kinds():
		var knee: float = MobModel.FarmMoves.KINDS[kind].knee
		for speed in [0.0, 0.7, 1.3, 2.5]:
			var r := _make(kind); var b: MobModel = r[0]; var m: Creature = r[1]
			m.hspeed = speed
			for n in 200:
				b.animate(m, DT)
				if n < 60: continue
				for pair in [["shinFL", "shinFR"], ["shinBL", "shinBR"]]:
					var low := minf(_foot(b, pair[0], knee).y, _foot(b, pair[1], knee).y)
					if low < -0.05 or low > 0.075: b.free(); return "%s at %.1f: a hoof is %.3f from the ground" % [kind, speed, low]
			b.free()
	return ""

## a planted hoof moves back under the body about as fast as the body moves forward
func test_planted_hooves_do_not_slide() -> String:
	for kind in _kinds():
		var knee: float = MobModel.FarmMoves.KINDS[kind].knee
		for speed in [0.8, 1.3, 2.4]:
			var r := _make(kind); var b: MobModel = r[0]; var m: Creature = r[1]
			m.hspeed = speed
			for n in 90: b.animate(m, DT)
			var travelled := 0.0; var frames := 0
			var was := _foot(b, "shinBL", knee)
			for n in 400:
				b.animate(m, DT)
				var now := _foot(b, "shinBL", knee)
				if cos(b.phase) > 0.3:               # this hoof is down
					travelled += was.z - now.z
					frames += 1
				was = now
			var back := travelled / (frames * DT)
			b.free()
			if absf(back - speed) > speed * 0.35: return "%s at %.1f blocks a second: its hooves go back at %.2f" % [kind, speed, back]
	return ""

func test_grazing_reaches_the_grass_and_bites() -> String:
	for kind in _kinds():
		var r := _make(kind); var b: MobModel = r[0]; var m: Creature = r[1]
		b.graze_t = 0.01
		var low := 9.0
		for n in 240:
			b.animate(m, DT)
			var j := _pose(b, "jaw")
			low = minf(low, (j * Vector3(0, 0, MobModel.FarmMoves.KINDS[kind].muzzle)).y)
		var bites := m.bites
		b.free()
		if low > 0.22 or low < -0.12: return "%s: the muzzle gets to %.2f above the ground" % [kind, low]
		if bites < 1: return "%s never bit off any grass" % kind
	return ""

func test_no_grazing_without_grass() -> String:
	for kind in _kinds():
		var r := _make(kind); var b: MobModel = r[0]; var m: Creature = r[1]
		m.grass = false
		b.graze_t = 0.01
		for n in 200: b.animate(m, DT)
		var g := b.graze; var bites := m.bites
		b.free()
		if g > 0.05 or bites > 0: return "%s grazed on bare ground" % kind
	return ""

## through a stop, a start, a graze, a hit and its death, no part jumps in one frame
func test_nothing_snaps() -> String:
	for kind in _kinds():
		var r := _make(kind); var b: MobModel = r[0]; var m: Creature = r[1]
		b.animate(m, DT)
		var was: Array[Quaternion] = []
		for i in b.parts.size(): was.append(b.skel.get_bone_pose_rotation(i))
		for n in 600:
			m.hspeed = 1.3 if (n / 90) % 2 == 1 and n < 360 else (2.4 if n >= 420 and n < 500 else 0.0)
			if n == 180: b.graze_t = 0.0
			if n == 420: m.hurt = 0.3
			if n > 420: m.hurt = maxf(0.0, m.hurt - DT)
			if n >= 540: m.dead += DT
			b.animate(m, DT)
			for i in b.parts.size():
				var q := b.skel.get_bone_pose_rotation(i)
				var d := rad_to_deg(was[i].angle_to(q))
				# a flinch is meant to be quick, and short legs at a run patter (a leg goes back and forth once a cycle)
				var most := 32.0 if n >= 420 and n < 425 else 22.0
				if String(b.parts[i].tag).begins_with("shin"): most = maxf(most, rad_to_deg(b._farm.cadence(m.hspeed) * DT) * 1.15)   # (a fold of up to 1.1 radians)
				if d > most: 
					var said := "%s: %s turned %.0f degrees in frame %d" % [kind, b.parts[i].tag, d, n]
					b.free()
					return said
				was[i] = q
		b.free()
	return ""

## dying, it goes down on its knees first and only then topples; it ends up on its side, and stays on the ground all the way
func test_it_falls_like_something_heavy() -> String:
	for kind in _kinds():
		var r := _make(kind); var b: MobModel = r[0]; var m: Creature = r[1]
		for n in 20: b.animate(m, DT)
		var chest := _pose(b, "legFL").origin.y
		var said := ""; var knelt := 0.0; var was := 0.0; var hip: float = b._farm._hip
		for n in 60:
			m.dead += DT
			b.animate(m, DT)
			var tilt := rad_to_deg(b.transform.basis.get_rotation_quaternion().get_angle())
			if n == 7: knelt = chest - _pose(b, "legFL").origin.y
			if n == 7 and tilt > 3.0: said = "%s tipped before its knees gave" % kind
			if m.dead < 0.42 and tilt < was - 0.01: said = "%s got up again at %.2f s" % [kind, m.dead]
			if absf(tilt - was) > 16.0: said = "%s fell %.0f degrees in one frame" % [kind, tilt - was]
			was = tilt
		b.free()
		if said != "": return said
		if knelt < hip * 0.12: return "%s's forelegs only gave %.2f" % [kind, knelt]
		if absf(was - 90.0) > 1.0: return "%s came to rest at %.0f degrees" % [kind, was]
	return ""

func test_moods_ease_in_and_out() -> String:
	var r := _make("mossling"); var b: MobModel = r[0]
	var m := Moody.new()
	m.type = "mossling"
	var was: Array[Quaternion] = []
	b.animate(m, DT)
	for i in b.parts.size(): was.append(b.skel.get_bone_pose_rotation(i))
	var moods := ["pose_sit", "pose_growl", "pose_dig", "pose_happy", "pose_curious", "pose_shy", "pose_proud", "pose_shame", "pose_limp", "pose_no", "pose_point"]
	for n in 60 * moods.size() * 2:
		for k in moods.size(): m.set(moods[k], 1.0 if (n / 60) % moods.size() == k else 0.0)
		b.animate(m, DT)
		for i in b.parts.size():
			var q := b.skel.get_bone_pose_rotation(i)
			var d := rad_to_deg(was[i].angle_to(q))
			if d > 26.0:
				var said := "%s turned %.0f degrees in one frame, going into %s" % [b.parts[i].tag, d, moods[(n / 60) % moods.size()]]
				b.free()
				return said
			was[i] = q
	b.free()
	return ""

class Moody extends Creature:
	var pose_sit := 0.0; var pose_growl := 0.0; var pose_dig := 0.0; var pose_happy := 0.0; var pose_curious := 0.0; var pose_shy := 0.0; var pose_toss := 0.0
	var pose_proud := 0.0; var pose_shame := 0.0; var pose_limp := 0.0; var pose_no := 0.0; var pose_point := 0.0
