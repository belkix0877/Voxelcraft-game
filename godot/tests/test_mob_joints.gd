extends RefCounted
## Joints in creature models (MobModel): a part that names a "parent" hangs off that part's bone, so a forearm
## follows the upper arm and bends only at its own elbow. Checked on a small made-up arm (put into the loaded
## characters for the test and taken out again), and on the real models, which have no joints and must stay
## exactly as they were.

const NAME := "_test_jointed_arm"
const NAME_BAD := "_test_loose_arm"

## one box of size `s`, centred `c` from its pivot, in the export's layout (6 faces x 4 corners)
static func _box(c: Vector3, s: Vector3) -> Dictionary:
	var h := s * 0.5
	var pos := []
	var uv := []
	var faces := [
		[Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(1, -1, 1)],
		[Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1), Vector3(-1, -1, -1)],
		[Vector3(-1, 1, -1), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1)],
		[Vector3(-1, -1, 1), Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1)],
		[Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
		[Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)],
	]
	for f in faces:
		for k in 4:
			var v: Vector3 = c + f[k] * h
			pos.append_array([v.x, v.y, v.z])
			uv.append_array([0.0, 0.0])
	return {"pos": pos, "uv": uv}

static func _part(tag: String, pivot: Vector3, parent := "") -> Dictionary:
	var p := {"tag": tag, "pivot": [pivot.x, pivot.y, pivot.z], "geo": _box(Vector3(0, -0.25, 0), Vector3(0.25, 0.5, 0.25))}
	if parent != "":
		p["parent"] = parent
	return p

func setup(_tree) -> void:
	var geo: Dictionary = MobModel.characters().geo
	# shoulder at 1.5, elbow half a block lower; the hand hangs from the forearm
	geo[NAME] = [_part("torso", Vector3(0, 1.0, 0)), _part("armR", Vector3(0.4, 1.5, 0)),
		_part("foreR", Vector3(0.4, 1.0, 0), "armR")]
	# a parent that comes after its child can't be used: the part stays loose
	geo[NAME_BAD] = [_part("foreR", Vector3(0.4, 1.0, 0), "armR"), _part("armR", Vector3(0.4, 1.5, 0))]

func _done(mm: MobModel) -> void:
	mm.free()

func _cleanup() -> void:
	var geo: Dictionary = MobModel.characters().geo
	geo.erase(NAME)
	geo.erase(NAME_BAD)
	MobModel._cache.erase(NAME)
	MobModel._cache.erase(NAME_BAD)

static func _global_origin(skel: Skeleton3D, i: int) -> Vector3:
	if skel.has_method("force_update_all_bone_transforms"):
		skel.call("force_update_all_bone_transforms")
	return skel.get_bone_global_pose(i).origin

func test_forearm_hangs_off_the_arm() -> String:
	var mm := MobModel.new(NAME)
	var arm := mm.part_index("armR")
	var fore := mm.part_index("foreR")
	var err := ""
	if arm < 0 or fore < 0: err = "the test arm has no armR or foreR"
	elif mm.skel.get_bone_parent(fore) != arm: err = "foreR's bone hangs off %d, not the arm (%d)" % [mm.skel.get_bone_parent(fore), arm]
	elif mm.skel.get_bone_parent(arm) != -1: err = "the arm has a parent it shouldn't"
	elif not mm.skel.get_bone_rest(fore).origin.is_equal_approx(Vector3(0, -0.5, 0)):
		err = "foreR rests at %s from the arm, not half a block down" % mm.skel.get_bone_rest(fore).origin
	elif not _global_origin(mm.skel, fore).is_equal_approx(Vector3(0.4, 1.0, 0)):
		err = "unbent, the elbow sits at %s, not where the model put it" % _global_origin(mm.skel, fore)
	_done(mm)
	return err

func test_turning_the_shoulder_carries_the_forearm() -> String:
	var mm := MobModel.new(NAME)
	var arm := mm.part_index("armR")
	var fore := mm.part_index("foreR")
	# raise the arm straight forward: the elbow swings from below the shoulder to in front of it
	mm.skel.set_bone_pose_rotation(arm, Quaternion(Vector3.RIGHT, -PI * 0.5))
	var want := Vector3(0.4, 1.5, 0) + Quaternion(Vector3.RIGHT, -PI * 0.5) * Vector3(0, -0.5, 0)
	var got := _global_origin(mm.skel, fore)
	var err := ""
	if not got.is_equal_approx(want): err = "with the arm raised the elbow is at %s, want %s" % [got, want]
	_done(mm)
	return err

func test_a_shared_shift_isnt_taken_twice() -> String:
	var mm := MobModel.new(NAME)
	var arm := mm.part_index("armR")
	var fore := mm.part_index("foreR")
	# crouching shifts every part down by the same amount: the forearm already gets it through the arm
	var dip := Vector3(0, -0.2, 0.05)
	mm._offs.resize(mm.parts.size())
	mm._offs[arm] = dip
	var err := ""
	if not mm.pose_origin(arm, dip).is_equal_approx(Vector3(0.4, 1.5, 0) + dip): err = "the arm doesn't take its shift"
	elif not mm.pose_origin(fore, dip).is_equal_approx(Vector3(0, -0.5, 0)): err = "the forearm takes the shift again: %s" % mm.pose_origin(fore, dip)
	elif not mm.pose_origin(fore, dip + Vector3(0, 0, 0.1)).is_equal_approx(Vector3(0, -0.5, 0.1)): err = "the forearm loses its own extra shift"
	_done(mm)
	return err

func test_hand_bone_and_offset() -> String:
	var mm := MobModel.new(NAME)
	var err := ""
	if mm.hand_bone() != mm.part_index("foreR"): err = "hand_bone isn't the forearm on a jointed arm"
	elif not mm.hand_offset().is_equal_approx(Vector3(0, -0.5, 0)): err = "hand_offset is %s, not the elbow's drop from the shoulder" % mm.hand_offset()
	_done(mm)
	if err != "": return err
	for name in ["player", "warden", "villager"]:
		if not MobModel.has_model(name):
			continue
		var one := MobModel.new(name)
		if one.part_index("armR") >= 0 and one.part_index("foreR") < 0:
			if one.hand_bone() != one.part_index("armR"): err = "%s: hand_bone isn't armR on a one-piece arm" % name
			elif one.hand_offset() != Vector3.ZERO: err = "%s: hand_offset isn't zero on a one-piece arm" % name
		_done(one)
		if err != "": return err
	return ""

## what the hand holds sits in the same place on an arm with an elbow (unbent) as on one without, and follows the elbow
func test_the_hand_holds_things_alike() -> String:
	var mm := MobModel.new(NAME)
	var item := Node3D.new()
	item.position = Vector3(0, -0.6, 0.12)      # as PlayerView.item_in_hand: from the shoulder, along a straight arm
	var hand := mm.add_hand()
	hand.add_child(item)
	var fore := mm.part_index("foreR")
	var err := ""
	# (outside the tree a BoneAttachment3D doesn't follow its bone, so its place is worked out from the bone's)
	var place := func() -> Vector3:
		_global_origin(mm.skel, fore)
		return mm.skel.get_bone_global_pose((hand.get_parent() as BoneAttachment3D).bone_idx) * (hand.transform * item.position)
	if (hand.get_parent() as BoneAttachment3D).bone_idx != fore: err = "the hand isn't on the forearm"
	elif not (place.call() as Vector3).is_equal_approx(Vector3(0.4, 0.9, 0.12)): err = "unbent, the item is at %s" % place.call()
	mm.skel.set_bone_pose_rotation(fore, Quaternion(Vector3.RIGHT, -PI * 0.5))
	if err == "" and not (place.call() as Vector3).is_equal_approx(Vector3(0.4, 1.12, 0.1)): err = "with the elbow bent the item is at %s" % place.call()
	if err == "" and not mm.hand_turn().is_equal_approx(Quaternion(Vector3.RIGHT, -PI * 0.5)): err = "hand_turn doesn't see the elbow"
	_done(mm)
	return err

## the first-person arm keeps its forearm and hand when the arm has an elbow
func test_first_person_arm_is_whole() -> String:
	var whole := PlayerView.arm_mesh([_part("armR", Vector3(0.4, 1.5, 0))]).get_aabb()
	var split := PlayerView.arm_mesh([_part("armR", Vector3(0.4, 1.5, 0)), _part("foreR", Vector3(0.4, 1.0, 0), "armR")]).get_aabb()
	if absf(whole.position.y + 0.5) > 0.001: return "a one-piece arm reaches %.2f down" % whole.position.y
	if absf(split.position.y + 1.0) > 0.001 or absf(split.end.y) > 0.001: return "a jointed arm spans %.2f to %.2f" % [split.position.y, split.end.y]
	if absf(split.size.x - whole.size.x) > 0.001: return "the forearm is out of line"
	return ""

func test_a_later_parent_leaves_the_part_loose() -> String:
	var mm := MobModel.new(NAME_BAD)
	var fore := mm.part_index("foreR")
	var err := ""
	if mm.skel.get_bone_parent(fore) != -1: err = "a part whose parent comes after it was still hung off it"
	elif not mm.skel.get_bone_rest(fore).origin.is_equal_approx(Vector3(0.4, 1.0, 0)): err = "the loose part doesn't rest at its own pivot"
	_done(mm)
	return err

## every real model is still loose parts, built as before: bone rests at the pivots, no parents
func test_existing_models_unchanged() -> String:
	var geo: Dictionary = MobModel.characters().geo
	var err := ""
	for name in geo.keys():
		if String(name).begins_with("_test_"):
			continue
		var mm := MobModel.new(name)
		for i in mm.parts.size():
			if mm.skel.get_bone_parent(i) != -1 and String(mm.parts[i].get("parent_tag", "")) == "":
				err = "%s part %s got a parent" % [name, mm.parts[i].tag]
			elif String(mm.parts[i].get("parent_tag", "")) == "" and not mm.skel.get_bone_rest(i).origin.is_equal_approx(mm.parts[i].pivot):
				err = "%s part %s no longer rests at its pivot" % [name, mm.parts[i].tag]
			if err != "": break
		_done(mm)
		if err != "": break
	_cleanup()
	return err

## the player's v2 body: jointed arms and legs, every joint hanging off the right part, and straight it fills exactly
## the space v1 did (per limb and overall), with the hand half an arm down from the shoulder
func test_player_v2_unbent_matches_v1() -> String:
	if not MobModel.has_model("player_v2"): return "characters.json has no player_v2"
	if MobModel.source_model("player") != "player_v2": return "the player isn't built from player_v2"
	var v2 := MobModel.new("player")
	var want_parent := {"shinL": "legL", "shinR": "legR", "foreL": "armL", "foreR": "armR"}
	var err := ""
	for child in want_parent:
		var c := v2.part_index(child)
		var pa := v2.part_index(want_parent[child])
		if c < 0 or pa < 0: err = "player v2 has no %s or %s" % [child, want_parent[child]]
		elif v2.skel.get_bone_parent(c) != pa: err = "%s doesn't hang off %s" % [child, want_parent[child]]
		if err != "": break
	if err == "" and not v2.hand_offset().is_equal_approx(Vector3(0, -0.29, 0)): err = "the hand is %s from the shoulder" % v2.hand_offset()
	v2.free()
	if err != "": return err
	var geo: Dictionary = MobModel.characters().geo
	var v1_box := {}
	for p: Dictionary in geo.player:
		v1_box[p.tag] = _bounds([p])
	for tag in ["legL", "legR", "armL", "armR"]:
		var group := []
		for p: Dictionary in geo.player_v2:
			if p.tag == tag or String(p.get("parent", "")) == tag:
				group.append(p)
		var b := _bounds(group)
		if not b.position.is_equal_approx(v1_box[tag].position) or not b.size.is_equal_approx(v1_box[tag].size):
			return "straight, the v2 %s spans %s, v1's %s" % [tag, b, v1_box[tag]]
	var all1 := _bounds(geo.player)
	var all2 := _bounds(geo.player_v2)
	if not all1.position.is_equal_approx(all2.position) or not all1.size.is_equal_approx(all2.size):
		return "the whole v2 body spans %s, v1 %s" % [all2, all1]
	return ""

## the space a set of parts takes (their boxes placed at their pivots)
static func _bounds(list: Array) -> AABB:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for p: Dictionary in list:
		var pv := Vector3(float(p.pivot[0]), float(p.pivot[1]), float(p.pivot[2]))
		var pos: Array = p.geo.pos
		for i in range(0, pos.size(), 3):
			var v := pv + Vector3(float(pos[i]), float(pos[i + 1]), float(pos[i + 2]))
			lo = lo.min(v)
			hi = hi.max(v)
	return AABB(lo, hi - lo)

## armour hangs off the bones of the body it's worn on: each piece ends up round its own limb, bound the way the body is
func test_armor_uses_the_bodys_own_bones() -> String:
	var bad := ""
	var world := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	var pv: Node = load("res://ui/player_preview.gd").new()
	world.add_child(pv)
	if pv._armor.skin != pv.body.mesh_instance.skin: bad = "the armour in the inventory is bound to another body's bones"
	elif pv.body.mesh_instance.skin.get_bind_count() != pv.body.parts.size(): bad = "%d binds for %d parts" % [pv.body.mesh_instance.skin.get_bind_count(), pv.body.parts.size()]
	world.free()
	return bad

## what the body animation reads from the player (like player_view.gd's Proxy)
class _Body:
	var type := "player"
	var dead := 0.0
	var yaw := 0.0
	var hspeed := 0.0
	var speed := 4.3
	var size := 1
	var vel_y := 0.0
	var on_ground := true
	var looking := false
	var look_at := Vector3.ZERO
	var head_y := 1.5
	var global_position := Vector3.ZERO
	var draw := 0.0
	var attack_anim := 0.0
	var sheared := false
	var sky := 1.0
	var blk := 0.0
	var hurt := 0.0
	var burn := 0.0
	var holding := false
	var aim := 0.0
	var aim_pitch := 0.0

## the bend of a joint: how far it turns forward (+) about the model's x axis, in radians
static func _bend(mm: MobModel, tag: String) -> float:
	var q := mm.skel.get_bone_pose_rotation(mm.part_index(tag))
	return -q.get_euler().x

static func _run(mm: MobModel, b: _Body, secs: float) -> void:
	var n := int(secs * 60.0)
	for i in n:
		mm.animate(b, 1.0 / 60.0)

func test_player_v2_elbows_and_knees() -> String:
	if not MobModel.has_model("player_v2"): return "characters.json has no player_v2"
	var mm := MobModel.new("player")
	var b := _Body.new()
	var err := ""
	_run(mm, b, 1.0)
	# standing: knees straight, elbows only a little bent (forward, never backward)
	if absf(_bend(mm, "shinL")) > 0.02 or absf(_bend(mm, "shinR")) > 0.02: err = "standing, the knees are bent"
	elif _bend(mm, "foreR") < 0.05 or _bend(mm, "foreR") > 0.25: err = "standing, the right elbow bends %.2f" % _bend(mm, "foreR")
	if err == "":
		# walking: over a stride each knee bends well (backward: the foot lifts behind), the elbows bend more
		b.hspeed = 4.3
		var most_l := 0.0
		var most_r := 0.0
		for i in 120:
			mm.animate(b, 1.0 / 60.0)
			most_l = maxf(most_l, -_bend(mm, "shinL"))
			most_r = maxf(most_r, -_bend(mm, "shinR"))
		if most_l < 0.5 or most_r < 0.5: err = "walking, the knees bend only %.2f and %.2f" % [most_l, most_r]
		elif _bend(mm, "shinL") > 0.01 or _bend(mm, "shinR") > 0.01: err = "a knee bends forward"
	if err == "":
		b.hspeed = 0.0
		b.holding = true
		_run(mm, b, 1.0)
		if _bend(mm, "foreR") < 0.35: err = "holding something, the right elbow bends only %.2f" % _bend(mm, "foreR")
	if err == "":
		# aiming: the arm lies straight, so the barrel points along it as before
		b.aim = 1.0
		_run(mm, b, 0.5)
		if absf(_bend(mm, "foreR")) > 0.01 or absf(_bend(mm, "foreL")) > 0.01: err = "aiming, an elbow is still bent"
	if err == "":
		b.aim = 0.0
		b.on_ground = false
		_run(mm, b, 1.0)
		if -_bend(mm, "shinL") < 0.35: err = "in the air, the knees don't tuck"
	mm.free()
	return err

## armour on the v2 player: boots ride wholly on the shins, leggings are cut in two at the knee, the chestplate's
## sleeves stay on the upper arms
func test_player_v2_armour_follows_the_joints() -> String:
	if not MobModel.has_model("player_v2"): return "characters.json has no player_v2"
	var mm := MobModel.new("player")
	var leg := mm.part_index("legL")
	var shin := mm.part_index("shinL")
	var arm := mm.part_index("armL")
	var knee_y: float = mm.parts[shin].pivot.y - mm.parts[leg].pivot.y
	var err := ""
	# corners from the armour data's own numbers (from the limb's pivot)
	if MobModel.armor_bone(leg, shin, knee_y, -0.72) != shin or MobModel.armor_bone(leg, shin, knee_y, -0.42) != shin: err = "a boot corner isn't on the shin"
	elif MobModel.armor_bone(leg, shin, knee_y, 0.02) != leg or MobModel.armor_bone(leg, shin, knee_y, -0.5) != shin: err = "leggings don't span thigh to shin"
	elif MobModel.armor_bone(arm, mm.part_index("foreL"), -0.29, -0.32) != arm: err = "the sleeve's lower edge left the upper arm"
	if err == "":
		# a real mesh: Mireplate boots (slot 3) are skinned only to the two shins
		var boots := int(Data.item_ids.get("MIREPLATE_BOOTS", 0))
		if boots <= 0: err = "no MIREPLATE_BOOTS id"
		else:
			# (without the player's extras, which are drawn with the armour and sit all over the body)
			var chars := MobModel.characters()
			var extras: Variant = chars.get("player_extras", [])
			chars["player_extras"] = []
			var mesh := MobModel.armor_mesh(mm, [0, 0, 0, boots])
			chars["player_extras"] = extras
			if mesh == null: err = "no mesh for Mireplate boots"
			else:
				var b: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES]
				var ok := {mm.part_index("shinL"): true, mm.part_index("shinR"): true}
				for i in range(0, b.size(), 4):
					if not ok.has(b[i]):
						err = "a boot corner rides on bone %d, not a shin" % b[i]
						break
	if err == "":
		# Mireplate leggings (slot 2) are cut at the knee: the thigh carries only what's above it, the shin only what's
		# below it (plus the short tuck up inside), and the knee can't push through a plate that crosses the bend
		var legs := int(Data.item_ids.get("MIREPLATE_LEGGINGS", 0))
		if legs <= 0: err = "no MIREPLATE_LEGGINGS id"
		else:
			var a: Array = MobModel.armor_mesh(mm, [0, 0, legs, 0]).surface_get_arrays(0)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var knee: float = mm.parts[shin].pivot.y
			var on_thigh := 0
			var on_shin := 0
			for i in vs.size():
				if bs[i * 4] == leg:
					on_thigh += 1
					if vs[i].y < knee - MobModel.ARMOR_LIP - 0.001: err = "a legging corner on the thigh hangs below its lip (%.3f)" % vs[i].y
				elif bs[i * 4] == shin:
					on_shin += 1
					if vs[i].y > knee + MobModel.ARMOR_TUCK + 0.001: err = "a legging corner on the shin reaches above the tuck (%.3f)" % vs[i].y
				if err != "": break
			if err == "" and (on_thigh == 0 or on_shin == 0): err = "the leggings aren't on both thigh (%d) and shin (%d)" % [on_thigh, on_shin]
	mm.free()
	return err

## strike poses: the spider, the imp and the slime had none; now each moves when it strikes (attack_anim), the
## spider's front legs rear up, and every pose settles back once the blow is over
func test_strike_poses() -> String:
	var err := ""
	for kind in ["spider", "imp", "slime"]:
		var mm := MobModel.new(kind)
		var b := _Body.new()
		b.type = kind
		b.size = 2
		b.speed = 3.0
		mm.look_t = 100.0   # no glances about, so the head settles and holds still
		mm.t_look = 0.0
		mm.t_look_p = 0.0
		_run(mm, b, 2.0)
		var rest := _snap(mm, b)
		b.attack_anim = 0.5
		var mid := _snap(mm, b)
		if _pose_gap(rest, mid) < 0.15: err = "the %s barely moves when it strikes (%.3f)" % [kind, _pose_gap(rest, mid)]
		elif kind == "spider" and _lift_of(mm, "L0") <= 0.0: err = "the spider's front legs don't rear up for the bite"
		if err == "":
			b.attack_anim = 0.0
			_run(mm, b, 0.5)
			if _pose_gap(rest, _snap(mm, b)) > 0.05: err = "the %s doesn't settle back after its strike" % kind
		mm.free()
		if err != "": break
	return err

## one frame at a fixed moment with no glance under way, so the wing beat, breathing and looks about are the same
## every time and only the strike differs
static func _snap(mm: MobModel, b: _Body) -> PackedFloat32Array:
	mm.t = 10.0
	mm.look_t = 100.0
	mm.t_look = 0.0
	mm.t_look_p = 0.0
	if mm._imp != null:            # the imp keeps its own wing beat
		mm._imp._beat = 1.0
		mm._imp._scratch_t = 99.0
	if mm._slime != null:          # and the slime its wobble
		mm._slime.settle()
	mm.animate(b, 1.0 / 60.0)
	return _pose_of(mm)

## the whole pose as numbers: the body's transform, then each bone's rotation and position
static func _pose_of(mm: MobModel) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var nums: Array[float] = []
	for v: Vector3 in [mm.transform.basis.x, mm.transform.basis.y, mm.transform.basis.z]:
		nums.append_array([v.x, v.y, v.z])
	for i in mm.parts.size():
		var q := mm.skel.get_bone_pose_rotation(i)
		var o := mm.skel.get_bone_pose_position(i)
		nums.append_array([q.x, q.y, q.z, q.w, o.x, o.y, o.z])
	for n in nums:
		out.append(n)
	return out

static func _pose_gap(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var most := 0.0
	for i in mini(a.size(), b.size()):
		most = maxf(most, absf(a[i] - b[i]))
	return most

## how far a leg's tip sits above its root, in the model's space
static func _lift_of(mm: MobModel, tag: String) -> float:
	var i := mm.part_index(tag)
	var q := mm.skel.get_bone_pose_rotation(i)
	var side: float = mm.parts[i].get("side", 1.0)
	return (q * Vector3(side, 0, 0)).y

## a box outside the body's outline (characters.json "player_extras") shows until armour covers its place
func test_extras_give_way_to_armour() -> String:
	var mm := MobModel.new("player", 0.3)
	var chars := MobModel.characters()
	var had: Variant = chars.get("player_extras")
	var helmet := int(Data.item_ids.get("IRON_HELMET", 0))
	var boots := int(Data.item_ids.get("IRON_BOOTS", 0))
	for id in Data.items:       # any helmet and boots will do
		var a: Dictionary = Data.items[id].get("armor", {})
		if a.is_empty(): continue
		if int(a.get("slot", -1)) == 0: helmet = int(id)
		if int(a.get("slot", -1)) == 3: boots = int(id)
	var count := func(ids: Array) -> int:
		var m := MobModel.armor_mesh(mm, ids)
		return 0 if m == null else (m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	chars.erase("player_extras")
	var plain_helmet: int = count.call([helmet, 0, 0, 0])
	var plain_boots: int = count.call([0, 0, 0, boots])
	var none: int = count.call([0, 0, 0, 0])
	var tuft: Dictionary = (chars.armor[0][0][0] as Dictionary).duplicate()
	tuft["under"] = [0]
	chars["player_extras"] = [tuft]
	var n := (tuft.geo.pos as Array).size() / 3
	var err := ""
	if helmet <= 0 or boots <= 0: err = "no helmet or boots to try"
	elif none != 0: err = "bare skin has %d armour corners" % none
	elif count.call([0, 0, 0, 0]) != n: err = "the tuft isn't there on a bare head"
	elif count.call([helmet, 0, 0, 0]) != plain_helmet: err = "the tuft shows through the helmet"
	elif count.call([0, 0, 0, boots]) != plain_boots + n: err = "boots took the tuft away"
	if had == null: chars.erase("player_extras")
	else: chars["player_extras"] = had
	mm.free()
	return err

## a body that also does the player's moves (PlayerView.Proxy's fields)
class _Moves extends _Body:
	var tool := ""
	var crouch := 0.0
	var ride := 0.0
	var grab := 0.0
	var swim := 0.0
	var climb := 0.0
	var climb_y := 0.0
	var eat := 0.0
	var fall := 0.0
	var sit := 0.0

## the player's moves: each one shows in the body, and standing still with all of them off looks as before
func test_player_moves() -> String:
	if not MobModel.has_model("player_v2"): return "characters.json has no player_v2"
	var mm := MobModel.new("player")
	var b := _Moves.new()
	var err := ""
	mm.look_t = 100.0   # no glances about, so the head holds still
	mm.t_look = 0.0
	mm.t_look_p = 0.0
	_run(mm, b, 2.0)
	var stand_y := mm.transform.origin.y
	# crouching: knees well bent, the hips lower, the chest leaning forward
	b.crouch = 1.0
	_run(mm, b, 0.2)
	if -_bend(mm, "shinL") < 0.8: err = "crouching, the knees bend only %.2f" % -_bend(mm, "shinL")
	elif mm.transform.origin.y > stand_y - 0.05: err = "crouching, the body isn't lower"
	elif mm.skel.get_bone_pose_rotation(mm.part_index("torso")).get_euler().x < 0.2: err = "crouching, the chest doesn't lean"
	b.crouch = 0.0
	# swimming: the body lies out flat
	if err == "":
		b.swim = 1.0
		_run(mm, b, 0.2)
		if mm.transform.basis.y.dot(Vector3.UP) > 0.5: err = "swimming, the body still stands upright"
		b.swim = 0.0
	# on a ladder: both hands up above the shoulders
	if err == "":
		b.climb = 1.0
		_run(mm, b, 0.2)
		if _raised(mm, "armR") < 1.8 or _raised(mm, "armL") < 1.8: err = "climbing, the arms aren't up (%.2f, %.2f)" % [_raised(mm, "armR"), _raised(mm, "armL")]
		b.climb = 0.0
	# eating: the right elbow folds to bring the food up
	if err == "":
		b.eat = 1.0
		_run(mm, b, 0.2)
		if _bend(mm, "foreR") < 1.2: err = "eating, the right elbow bends only %.2f" % _bend(mm, "foreR")
		b.eat = 0.0
	# sitting: the hips come down near the ground, the knees fold up
	if err == "":
		b.sit = 1.0
		_run(mm, b, 0.2)
		if mm.transform.origin.y > stand_y - 0.45: err = "sitting, the body isn't down on the ground"
		elif mm.skel.get_bone_pose_rotation(mm.part_index("shinL")).get_angle() < 2.0: err = "sitting, the knees don't fold"
		b.sit = 0.0
	# a pickaxe comes up over the shoulder before it drives down; a sword doesn't go overhead
	if err == "":
		b.tool = "pickaxe"
		b.attack_anim = 0.76
		mm.animate(b, 1.0 / 60.0)
		var up_pick := _raised(mm, "armR")
		b.tool = "sword"
		mm.animate(b, 1.0 / 60.0)
		var up_sword := _raised(mm, "armR")
		if up_pick < 2.0: err = "the pickaxe isn't drawn up over the shoulder (%.2f)" % up_pick
		elif up_sword > 1.6: err = "a sword swing goes overhead like a pickaxe (%.2f)" % up_sword
		b.attack_anim = 0.0
		b.tool = ""
	# a blow: the head snaps back, then settles
	if err == "":
		_run(mm, b, 0.5)
		var head_was := _bend(mm, "head")
		b.hurt = 1.0
		mm.animate(b, 1.0 / 60.0)
		if _bend(mm, "head") < head_was + 0.2: err = "the head doesn't flinch back at a blow"
		else:
			_run(mm, b, 1.0)
			if absf(_bend(mm, "head") - head_was) > 0.05: err = "the head doesn't settle after the flinch"
	# all off again: the body is back where it stood
	if err == "" and absf(mm.transform.origin.y - stand_y) > 0.05: err = "with every move off, the body doesn't come back to standing height"
	mm.free()
	return err

## how far an arm is raised from hanging straight down, in radians (0 hanging, PI straight up), whichever way it turns
static func _raised(mm: MobModel, tag: String) -> float:
	var q := mm.skel.get_bone_pose_rotation(mm.part_index(tag))
	return acos(clampf(-(q * Vector3.DOWN).y, -1.0, 1.0))
