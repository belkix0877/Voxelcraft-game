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
