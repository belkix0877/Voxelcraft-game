class_name MobModel
extends Node3D
## A creature's box model from assets/data/characters.json on the characters.png skin, animated like the
## web version (legacy-web/game/js/12_models.js poseModel): legs swing with speed, the head glances about or follows
## a target, animals graze, the body breathes, slimes squash and stretch, a red flash when hurt, and a
## tip-over with a dithered fade on death.
##
## Cheap to draw: every part of a type lives in ONE skinned ArrayMesh (one bone per part, shared by all
## mobs of that type), so a mob is one draw call; each mob has its own small Skeleton3D and material
## (light level, hurt flash, fire, fade).
##
## Model space: feet centre at the origin, facing +z (so rotation.y = yaw walks along (sin yaw, cos yaw)).
##
## Joints: a part may name another part as its "parent" (by tag, and the parent must come earlier in the list).
## Its bone then hangs off the parent's bone, so a forearm follows the upper arm when the shoulder turns and only
## needs its own bend at the elbow. Rest and pose are kept relative to the parent; models without parents are
## built and posed exactly as before.

const SKIN_PATH := "res://assets/textures/characters.png"
const SHADER_PATH := "res://entities/mob.gdshader"
const FarmMoves := preload("res://entities/farm_moves.gd")
const StalkerMoves := preload("res://entities/stalker_moves.gd")
const ImpMoves := preload("res://entities/imp_moves.gd")
const SlimeMoves := preload("res://entities/slime_moves.gd")
const BonesFall = preload("res://entities/bones_fall.gd")
const ZombieFall = preload("res://entities/zombie_fall.gd")
const KnightFall = preload("res://entities/knight_fall.gd")
const KnightLegs = preload("res://entities/knight_legs.gd")
const Tumble = preload("res://entities/tumble.gd")
const TUMBLES := ["zombie", "skeleton", "knight"]
const SpiderMoves := preload("res://entities/spider_moves.gd")

static var _chars := {}
static var _cache := {}               # model name -> {mesh, skin, parts: Array[Dictionary]}
static var _tex: Texture2D
static var _shader: Shader
## shared light settings copied from the terrain each frame by MobManager (sky ambient, brightness)
static var shared_ambient := Color(0.33, 0.37, 0.45)
static var shared_brightness := 0.5
static var shared_version := 0
## the player's body is built from "player_v2" (jointed arms and legs) when characters.json has it; false brings
## back the one-piece limbs of v1 (kept in characters.json to compare against)
static var use_player_v2 := true
## the farm animals likewise: "cow" is built from "cow_v2" and moved by FarmMoves
static var use_farm_v2 := true

var model_name := ""
var parts: Array = []
var skel: Skeleton3D
var mesh_instance: MeshInstance3D
var mat: ShaderMaterial
var _side := 1.0 if randf() < 0.5 else -1.0      # which way it falls
var half_w := 0.3                     # for lifting the body as it tips over
var _farm: FarmMoves                   # moves a farm animal's jointed model; null for everything else
var _heron: StalkerMoves               # the same for the stalker
var _imp: ImpMoves                     # and for the ember imp
var _spider: SpiderMoves               # and for the spider
var _bones: BonesFall                  # a skeleton that's coming apart
var _zfall: ZombieFall                 # a zombie going down
var _kfall: KnightFall                 # the Barrow Knight's end
var _klegs: KnightLegs                 # and its legs, when they have knees
var _tumble: Tumble                    # what falls the way it was struck
var _out := false                      # (how it falls is settled)
var _slime: SlimeMoves                 # and for the bog slime

# animation state (render side only)
var yaw_s := 0.0
var walk := 0.0
var phase := 0.0
var _foot := 0             # how many feet have come down so far (they land where the legs are furthest apart)
var t := 0.0
var look := 0.0
var look_p := 0.0
var t_look := 0.0
var t_look_p := 0.0
var look_t := 0.0
var graze := 0.0
var graze_t := 0.0
var graze_until := 0.0
var squash := 0.0
var was_ground := true
var sky_s := 1.0
var blk_s := 0.0
var _reach := 0.0                        # a zombie's arm: 0 hanging, 1 out for you
var _alert := 0.0                     # archers: 0 the bow hangs .. 1 it has seen you
var _shared_seen := -1
var _last := {}                       # last values pushed to the material

## creatures are lit like the terrain: copies its sky ambient and brightness when they change
static func share_light(world: VoxelWorld) -> void:
	var tl := world.terrain_lighting()
	var amb_v = tl.get("sky_ambient")
	var br_v = tl.get("brightness")
	var amb: Color = amb_v if amb_v is Color else shared_ambient
	var br: float = float(br_v) if br_v != null else shared_brightness
	if not amb.is_equal_approx(shared_ambient) or not is_equal_approx(br, shared_brightness):
		shared_ambient = amb
		shared_brightness = br
		shared_version += 1

static func characters() -> Dictionary:
	if _chars.is_empty():
		_chars = Data.load_json("characters.json")
	return _chars

## a float the creature may or may not have (0 when it doesn't)
static func _f(m, key: String) -> float:
	var v = m.get(key)
	return float(v) if v != null else 0.0

## a two-part blow from attack_anim (1 at the click, falling to 0): the arm comes up to `up` radians over the first
## quarter, then drives down through rest to `over` past it and settles back
static func _chop(a: float, up: float, over: float) -> float:
	if a <= 0.0:
		return 0.0
	if a > 0.75:
		return -up * (1.0 - a) / 0.25
	var u := a / 0.75
	return -up * u + over * sin(u * PI)

## how far the arm is drawn up in that blow, 0..1 (for the elbow)
static func _chop_raise(a: float) -> float:
	if a <= 0.0:
		return 0.0
	return (1.0 - a) / 0.25 if a > 0.75 else a / 0.75

## how far a zombie's arm hangs, in radians from straight ahead. Never both held out in front of it (the player's rule: ours is
## nobody else's): they hang and swing like dead weight, and one of them, always the same, comes up for you once you're near
static func zombie_arm(lead: bool, reach: float, step: float, attack: float, t: float) -> float:
	var hang := 1.38 + step * 0.38 + sin(t * 1.1 + (0.0 if lead else 1.7)) * 0.05
	if not lead: return hang - 0.22 * reach + _chop(attack, 0.25, 0.3)
	# it grabs at you: a slow reach, and a snatch every second or so
	var snatch := pow(maxf(0.0, sin(t * 5.2)), 6.0) * 0.16
	return lerpf(hang, 0.18 - snatch + step * 0.08, reach) + _chop(attack, 1.15, 1.0)

static func has_model(name: String) -> bool:
	return characters().get("geo", {}).has(name)

## builds (once per model name) the skinned mesh holding every part of the model
static func _model(name: String) -> Dictionary:
	if _cache.has(name):
		return _cache[name]
	var list: Array = characters().geo[name]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var skin := Skin.new()
	var parts: Array = []
	for pi in list.size():
		var p: Dictionary = list[pi]
		var g: Dictionary = p.geo
		var pv: Array = p.pivot
		var pivot := Vector3(float(pv[0]), float(pv[1]), float(pv[2]))
		var pos: Array = g.pos
		var uv: Array = g.uv
		var nv := pos.size() / 3
		var base := verts.size()
		for vi in nv:
			verts.append(pivot + Vector3(float(pos[vi * 3]), float(pos[vi * 3 + 1]), float(pos[vi * 3 + 2])))
			# the web skin canvas was uploaded flipped (v up); Godot's v points down
			uvs.append(Vector2(float(uv[vi * 2]), 1.0 - float(uv[vi * 2 + 1])))
			bones.append_array([pi, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
			normals.append(Vector3.UP)
		# 6 faces × 4 corners per box; outward normal from the box centre, triangles wound clockwise
		for f in nv / 4:
			var b0 := base + (f / 6) * 24
			var centre := Vector3.ZERO
			for k in 24:
				centre += verts[b0 + k]
			centre /= 24.0
			var v := base + f * 4
			var fc := (verts[v] + verts[v + 1] + verts[v + 2] + verts[v + 3]) * 0.25
			var d := fc - centre
			var ad := d.abs()
			var n := Vector3(signf(d.x), 0, 0) if ad.x >= ad.y and ad.x >= ad.z else (Vector3(0, signf(d.y), 0) if ad.y >= ad.z else Vector3(0, 0, signf(d.z)))
			for k in 4:
				normals[v + k] = n
			var cr := (verts[v + 1] - verts[v]).cross(verts[v + 2] - verts[v])
			if cr.dot(n) > 0.0:
				indices.append_array([v, v + 2, v + 1, v, v + 3, v + 2])
			else:
				indices.append_array([v, v + 1, v + 2, v, v + 2, v + 3])
		skin.add_bind(pi, Transform3D(Basis.IDENTITY, pivot).affine_inverse())
		parts.append({"tag": String(p.get("tag", "")), "pivot": pivot, "wool": bool(p.get("wool", false)),
			"skin": bool(p.get("skin", false)), "side": float(p.get("side", 0)), "box": _box(pos), "ends": _ends(pos),
			"parent_tag": String(p.get("parent", "")), "parent": -1})
	_resolve_parents(parts, name)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := {"mesh": mesh, "skin": skin, "parts": parts}
	_cache[name] = m
	return m

## the box round a part, seen from its pivot
## the corners it can lie on, seen from the middle of its box: the furthest points of it in fourteen directions
static func _ends(pos: Array) -> Array[Vector3]:
	var mid := _box(pos).get_center()
	var out: Array[Vector3] = []
	for k in 27:
		var d := Vector3(k % 3 - 1, k / 3 % 3 - 1, k / 9 - 1)
		if absi(k % 3 - 1) + absi(k / 3 % 3 - 1) + absi(k / 9 - 1) in [0, 2]: continue
		var best := Vector3.ZERO
		var far := -INF
		for i in range(0, pos.size(), 3):
			var p := Vector3(float(pos[i]), float(pos[i + 1]), float(pos[i + 2])) - mid
			var f := p.dot(d) + p.length() * 0.01
			if f > far:
				far = f
				best = p
		if not out.has(best): out.append(best)
	return out

static func _box(pos: Array) -> AABB:
	var b := AABB(Vector3(float(pos[0]), float(pos[1]), float(pos[2])), Vector3.ZERO)
	for i in range(3, pos.size(), 3): b = b.expand(Vector3(float(pos[i]), float(pos[i + 1]), float(pos[i + 2])))
	return b

## fills in each part's "parent" index from its "parent_tag": a parent must be an earlier part, or it's ignored
## (with a warning) and the part stays loose
static func _resolve_parents(parts: Array, name := "") -> void:
	for i in parts.size():
		var pt: String = parts[i].get("parent_tag", "")
		if pt == "":
			continue
		var found := -1
		for j in i:
			if String(parts[j].tag) == pt:
				found = j
				break
		if found < 0:
			push_warning("model %s: part %s names parent %s, which isn't an earlier part; left loose" % [name, parts[i].tag, pt])
		parts[i].parent = found

## where a part's bone sits relative to its parent's bone (or the model, for a loose part)
func rest_origin(i: int) -> Vector3:
	var pi: int = parts[i].get("parent", -1)
	return parts[i].pivot - (parts[pi].pivot if pi >= 0 else Vector3.ZERO)

## the bone that holds things: the forearm when the model has one, else the arm
func hand_bone() -> int:
	var f := part_index("foreR")
	return f if f >= 0 else part_index("armR")

## how far the hand bone's pivot is from the shoulder: a held item placed by numbers measured from the shoulder
## (as item_in_hand is) takes this off when it hangs from the forearm; zero for a one-piece arm
func hand_offset() -> Vector3:
	var h := hand_bone()
	var a := part_index("armR")
	if h < 0 or a < 0 or h == a:
		return Vector3.ZERO
	return parts[h].pivot - parts[a].pivot

## a node that rides on the hand: items put on it are placed by numbers measured from the shoulder, along a straight
## arm (item_in_hand), and it takes the elbow's distance off itself, so it fits either kind of arm
func add_hand() -> Node3D:
	var at := BoneAttachment3D.new()
	skel.add_child(at)
	at.bone_idx = maxi(hand_bone(), 0)
	var hand := Node3D.new()
	hand.position = -hand_offset()
	at.add_child(hand)
	return hand

## how the hand is turned, in the model's space
func hand_turn() -> Quaternion:
	return skel.get_bone_global_pose(maxi(hand_bone(), 0)).basis.get_rotation_quaternion()

## the characters.json model a body of this name is built from
static func source_model(name: String) -> String:
	if name == "player" and use_player_v2 and has_model("player_v2"):
		return "player_v2"
	if name != "player" and has_model(name + "_v2") and (use_farm_v2 or not FarmMoves.has_kind(name)):
		return name + "_v2"          # (the web version keeps the first one)
	return name

func _init(name: String, hw := 0.3) -> void:
	model_name = name
	half_w = hw
	var m := _model(source_model(name))
	parts = m.parts
	if use_farm_v2 and FarmMoves.has_kind(name) and has_model(name + "_v2"):
		_farm = FarmMoves.new(name, parts)
	if name == "stalker":
		_heron = StalkerMoves.new(parts)
	if name == "imp" and source_model(name) == "imp_v2":
		_imp = ImpMoves.new(parts)
	if name == "spider" and source_model(name) == "spider_v2":
		_spider = SpiderMoves.new(parts)
	if name == "slime" and source_model(name) == "slime_v2":
		_slime = SlimeMoves.new(parts)
	if name == "knight" and source_model(name) == "knight_v2":
		_klegs = KnightLegs.new()
	if _tex == null:
		_tex = load(SKIN_PATH)
		_shader = load(SHADER_PATH)
	skel = Skeleton3D.new()
	add_child(skel)
	for i in parts.size():
		skel.add_bone("p%d" % i)
	for i in parts.size():
		var pi: int = parts[i].get("parent", -1)
		if pi >= 0:
			skel.set_bone_parent(i, pi)
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, rest_origin(i)))
	skel.reset_bone_poses()
	mat = ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("skin", _tex)
	mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = m.mesh
	mesh_instance.skin = m.skin
	mesh_instance.material_override = mat
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	skel.add_child(mesh_instance)
	mesh_instance.skeleton = NodePath("..")
	t = randf() * 10.0
	graze_t = 4.0 + randf() * 6.0

# where the player's hands have to be, in the model's space ("armL", "armR"), when what they hold says so (bow_body.gd);
# "free": how far the right one is let go again, 0..1. With a gun (gun_body.gd, "gun"): "left": how far the left arm does it, "up": the
# right one does it whatever else the body is at
var reach := {}
var reached := 1.0             # how far the last pose did it
const REACH_ELBOW := {"armL": Vector3(0.75, -0.65, -0.25), "armR": Vector3(-0.90, -0.30, -0.45)}      # the way the elbows point
const REACH_DRAWN := Vector3(-0.95, 0.35, -0.40)       # ...and the right one with a bow drawn ("drawn", 0..1)

## the nearest place to `to` that the hand can get to
func within_reach(arm: String, to: Vector3) -> Vector3:
	var s := shoulder(arm)
	return s + (to - s).limit_length(arm_length(arm))

func shoulder(arm: String) -> Vector3: return parts[part_index(arm)].pivot
func arm_length(arm: String) -> float: return (_upper_arm(arm) + BowBody.FIST) * 0.995

func _upper_arm(arm: String) -> float:
	var f := part_index("fore" + arm.right(1))
	return absf(parts[f].pivot.y - parts[part_index(arm)].pivot.y) if f >= 0 else 0.29

## the middle of the fist, as the body stands now
func fist(arm: String) -> Vector3:
	var f := part_index("fore" + arm.right(1))
	if f >= 0: return skel.get_bone_global_pose(f) * Vector3(0, -BowBody.FIST, 0)
	return skel.get_bone_global_pose(part_index(arm)) * Vector3(0, -0.29 - BowBody.FIST, 0)

## how far this arm does what `reach` says, `p` being left of the ordinary stride
func _share(right: bool, p: float, attack: float) -> float:
	if not right: return p * float(reach.get("left", 1.0))
	if reach.has("gun"): return maxf(p, float(reach.up))
	return p * (1.0 - float(reach.free)) * (1.0 - sin(attack * PI))

## how the arm has to be turned, and how far the elbow bent, for the hand to be at `to`
func _reaching(arm: String, to: Vector3) -> Dictionary:
	var a := _upper_arm(arm)
	const B := BowBody.FIST
	var way: Vector3 = to - parts[part_index(arm)].pivot
	var d := clampf(way.length(), absf(a - B) + 0.02, (a + B) * 0.9999)
	var bend := PI - acos(clampf((a * a + B * B - d * d) / (2.0 * a * B), -1.0, 1.0))
	var tip := atan2(B * sin(bend), a + B * cos(bend))
	var u := way.normalized()
	var out: Vector3 = REACH_ELBOW[arm]
	if arm == "armR": out = out.lerp(REACH_DRAWN, float(reach.get("drawn", 0.0)))
	out = (out - u * out.dot(u)).normalized()
	var b := Basis(u.cross(out), -u * cos(tip) - out * sin(tip), u * sin(tip) - out * cos(tip))
	return {"turn": b.get_rotation_quaternion(), "bend": bend}

## the index of the part (and bone) with this tag, or -1
func part_index(tag: String) -> int:
	if _index.is_empty():
		for i in range(parts.size() - 1, -1, -1): _index[String(parts[i].tag)] = i
	return _index.get(tag, -1)
var _index := {}

## a mesh of the armour pieces in `ids` (one per slot, 0 = none) fitted to `mm`'s skeleton, from characters.json
static func armor_mesh(mm: MobModel, ids: Array) -> ArrayMesh:
	var chars := characters()
	var bone_of := {}
	for i in mm.parts.size():
		bone_of[String(mm.parts[i].tag)] = i
	# jointed limbs (the v2 player): armour made for a one-piece limb goes with the part it covers: boots on the
	# shin, a piece that ends just past the joint (the chestplate's sleeve) whole on the upper part, and one across
	# the joint (leggings over the knee) cut in two there
	var lower_of := {}
	for i in mm.parts.size():
		var pi: int = mm.parts[i].get("parent", -1)
		if pi >= 0:
			lower_of[pi] = i
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	var pieces: Array = []
	var worn: Array[int] = []
	for slot in mini(ids.size(), 4):
		var id := int(ids[slot])
		if id <= 0:
			continue
		worn.append(slot)
		var mat := mini(int(Items.info(id).get("armor", {}).get("mat", 0)), (chars.armor as Array).size() - 1)
		pieces.append_array(chars.armor[mat][slot])
	# what sticks out of the body's plain outline (a pouch, a tuft of hair, boot cuffs) is drawn with the armour, so
	# armour worn over it takes its place: characters.json "player_extras", [{tag, geo, under: [armour slots]}]
	for e in chars.get("player_extras", []):
		if not (e.under as Array).any(func(sl) -> bool: return worn.has(int(sl))):
			pieces.append(e)
	for piece in pieces:
		var tag := String(piece.tag)
		if not bone_of.has(tag):
			continue
		var bi: int = bone_of[tag]
		var pivot: Vector3 = mm.parts[bi].pivot
		var lower: int = lower_of.get(bi, -1)
		var joint_y: float = (mm.parts[lower].pivot.y - pivot.y) if lower >= 0 else -INF
		var g: Dictionary = piece.geo
		var pos: Array = g.pos
		var uv: Array = g.uv
		var nv := pos.size() / 3
		# the piece as quads in its limb's space, each with its outward normal (from the whole box's centre)
		var pts: Array[Vector3] = []
		var tex: Array[Vector2] = []
		var centre := Vector3.ZERO
		var lo := INF
		var hi := -INF
		for i in nv:
			var p := Vector3(float(pos[i * 3]), float(pos[i * 3 + 1]), float(pos[i * 3 + 2]))
			pts.append(p)
			tex.append(Vector2(float(uv[i * 2]), 1.0 - float(uv[i * 2 + 1])))
			centre += p
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		centre /= float(nv)
		var spans := lower >= 0 and lo < joint_y - ARMOR_JOINT_SLACK and hi > joint_y + ARMOR_JOINT_SLACK
		for f in nv / 4:
			var q4: Array[Vector3] = [pts[f * 4], pts[f * 4 + 1], pts[f * 4 + 2], pts[f * 4 + 3]]
			var t4: Array[Vector2] = [tex[f * 4], tex[f * 4 + 1], tex[f * 4 + 2], tex[f * 4 + 3]]
			var d := (q4[0] + q4[1] + q4[2] + q4[3]) * 0.25 - centre
			var n := Vector3(signf(d.x), 0, 0) if absf(d.x) >= absf(d.y) and absf(d.x) >= absf(d.z) else (Vector3(0, signf(d.y), 0) if absf(d.y) >= absf(d.z) else Vector3(0, 0, signf(d.z)))
			if not spans:
				var b4: Array[int] = []
				for k in 4: b4.append(armor_bone(bi, lower, joint_y, q4[k].y))
				_armor_quad(verts, normals, uvs, bones, weights, idx, pivot, q4, t4, n, b4)
				continue
			# a piece across the joint (leggings over a knee) is cut in two there, like the limb: the top half on the
			# upper part, the bottom half on the lower part, reaching ARMOR_TUCK up inside the top and a hair thinner
			if n.y > 0.5:
				_armor_quad(verts, normals, uvs, bones, weights, idx, pivot, q4, t4, n, [bi, bi, bi, bi])
				continue
			if n.y < -0.5:
				_armor_quad(verts, normals, uvs, bones, weights, idx, pivot, _armor_inset(q4, centre), t4, n, [lower, lower, lower, lower])
				continue
			# the top half's front and sides run a little past the joint, over the corner a bent knee pushes out
			var up := _armor_cut(q4, t4, joint_y - (0.0 if n.z < -0.5 else ARMOR_LIP), INF)
			var dn := _armor_cut(q4, t4, -INF, joint_y + ARMOR_TUCK)
			_armor_quad(verts, normals, uvs, bones, weights, idx, pivot, up[0], up[1], n, [bi, bi, bi, bi])
			_armor_quad(verts, normals, uvs, bones, weights, idx, pivot, _armor_inset(dn[0], centre), dn[1], n, [lower, lower, lower, lower])
	if verts.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

var _air := 0.0                         # the player: eased 0 on the ground .. 1 in the air
var _offs: Array[Vector3] = []          # each part's shift this frame, so a child doesn't take its parent's twice

## a part's bone position for a shift `off` (in the model's space): a child sits at its rest place under its
## parent, plus only the part of its shift that its parent doesn't already carry
func pose_origin(i: int, off: Vector3) -> Vector3:
	var pi: int = parts[i].get("parent", -1)
	if pi < 0:
		return parts[i].pivot + off
	var poff: Vector3 = _offs[pi] if pi < _offs.size() else Vector3.ZERO
	return rest_origin(i) + off - poff

## the bone an armour corner `y` (from its limb's pivot) rides on: the lower part of a jointed limb when the corner is
## clearly past the joint, else the limb's own bone
const ARMOR_JOINT_SLACK := 0.05
const ARMOR_TUCK := 0.03                # the bottom half of cut armour reaches this far up inside the top half
const ARMOR_INSET := 0.004              # and is this much thinner, so the two never fight over a pixel
const ARMOR_LIP := 0.03                 # the top half's front and sides reach this far past the joint

## one armour quad, in its limb's space, into the mesh arrays: placed at the limb's pivot, wound to face `n`
static func _armor_quad(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, bones: PackedInt32Array,
		weights: PackedFloat32Array, idx: PackedInt32Array, pivot: Vector3, q4: Array, t4: Array, n: Vector3, b4: Array) -> void:
	var v := verts.size()
	for k in 4:
		verts.append(pivot + q4[k])
		uvs.append(t4[k])
		bones.append_array([int(b4[k]), 0, 0, 0])
		weights.append_array([1.0, 0.0, 0.0, 0.0])
		normals.append(n)
	var cr := (verts[v + 1] - verts[v]).cross(verts[v + 2] - verts[v])
	if cr.dot(n) > 0.0:
		idx.append_array([v, v + 2, v + 1, v, v + 3, v + 2])
	else:
		idx.append_array([v, v + 1, v + 2, v, v + 2, v + 3])

## a side quad kept between heights y0 and y1: corners outside move to the edge, their texture slid with them
static func _armor_cut(q4: Array, t4: Array, y0: float, y1: float) -> Array:
	var out_q: Array[Vector3] = []
	var out_t: Array[Vector2] = []
	for k in 4:
		var p: Vector3 = q4[k]
		var y := clampf(p.y, y0, y1)
		if y == p.y:
			out_q.append(p)
			out_t.append(t4[k])
			continue
		# its partner straight above or below it on the same quad
		var m := k
		for j in 4:
			var c: Vector3 = q4[j]
			if j != k and absf(c.x - p.x) < 1e-5 and absf(c.z - p.z) < 1e-5:
				m = j
				break
		var o: Vector3 = q4[m]
		var t := 0.0 if m == k or absf(o.y - p.y) < 1e-6 else (y - p.y) / (o.y - p.y)
		out_q.append(Vector3(p.x, y, p.z))
		out_t.append((t4[k] as Vector2).lerp(t4[m], t))
	return [out_q, out_t]

## the quad pulled in toward the piece's centre line by ARMOR_INSET
static func _armor_inset(q4: Array, centre: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: Vector3 in q4:
		out.append(Vector3(p.x - signf(p.x - centre.x) * ARMOR_INSET, p.y, p.z - signf(p.z - centre.z) * ARMOR_INSET))
	return out
static func armor_bone(bi: int, lower: int, joint_y: float, y: float) -> int:
	return lower if lower >= 0 and y < joint_y - ARMOR_JOINT_SLACK else bi

const FLASH := 0.22
var _flash := 0.0
var _hurt_was := 0.0
var _recoil := 0.0                       # 1 at a blow, easing to 0: every creature's flinch (head and chest jerk back)

func _param(key: StringName, v: float, eps := 0.004) -> void:
	if absf(float(_last.get(key, -99.0)) - v) > eps:
		_last[key] = v
		mat.set_shader_parameter(key, v)

static func _wrap(a: float) -> float:
	return wrapf(a, -PI, PI)

## a villager's arm: x = how far the upper arm swings forward, y = how far the elbow bends, z = how far it opens to
## the side. The farmer and shepherd carry a staff-long tool upright; the others let theirs hang. Working, the right
## arm follows its trade's stroke (Villager.lift: 1 raised, 0 at the blow) and the left holds the piece or helps; talking,
## the left hand goes along with the words.
func _villager_arm(m, right: bool, sw: float, wk: float) -> Vector3:
	var prof := model_name.trim_prefix("villager_").trim_suffix("_v2")
	var staff := prof == "farmer" or prof == "shepherd"
	var work: float = _f(m, "work")
	var lift: float = _f(m, "lift")
	var idle := sin(t * 1.7) * 0.03
	var a: Vector3
	var b: Vector3
	if right:
		a = (Vector3(0.1 + sw * 0.12, 1.1 - sw * 0.12, 0.16) if prof == "farmer" else Vector3(0.28 + sw * 0.12, 1.29 - sw * 0.12, 0.0)) if staff else Vector3(sw + idle, 0.3 + wk * 0.2, 0.06)
		match prof:
			"smith": b = Vector3(0.55 + lift * 1.0, 0.1 + lift * 1.5, -0.1)
			"builder": b = Vector3(0.6 + lift * 0.8, 0.12 + lift * 1.35, -0.16)
			"butcher": b = Vector3(0.12 + lift * 0.5, 1.3 - lift * 0.5, -0.3 + lift * 0.2)
			"farmer": b = Vector3(0.25 + lift * 0.75, 0.5 + lift * 0.35, -0.1)
			"mapmaker": b = Vector3(0.72 + lift * 0.12, 1.12 + lift * 0.18, -0.42 + lift * 0.34)      # a line drawn across
			_: b = Vector3(0.28, 1.29, 0.12)          # the shepherd leans on the crook
	else:
		a = Vector3(-sw + idle, 0.14 + wk * 0.22, 0.06)
		match prof:
			"farmer": b = Vector3(0.6 + lift * 0.6, 0.55 + lift * 0.2, -0.55)      # the second hand on the hoe
			"butcher": b = Vector3(0.12, 1.1, -0.25)
			"shepherd": b = Vector3(2.75, 0.55 - lift * 0.45, -0.15 + lift * 0.95)     # waving the flock in
			"mapmaker": b = Vector3(0.62, 1.2, -0.42)          # the board it's drawn on
			_: b = Vector3(0.45, 1.05, -0.25)
		var talk: float = _f(m, "talking")
		a = a.lerp(Vector3(0.45 + sin(t * 2.3) * 0.16, 1.15 + sin(t * 3.1 + 0.8) * 0.28, 0.1 + sin(t * 1.9) * 0.12), talk)
	return a.lerp(b, work)

## an archer's arms (each one straight bone, held out ahead when nothing turns it). The bow hangs at its side, comes up
## half-way once it has seen you, and to draw it is levelled at you: the free hand takes the string, then pulls it back
## to the chest. So the shot can be read from afar.
func _archer_arm(right: bool, pitch: float, draw: float, sw: float) -> Quaternion:
	var up := smoothstep(0.0, 0.45, draw)
	var pull := smoothstep(0.4, 1.0, draw)
	var sway := sin(t * 1.1 + (0.0 if right else 2.0)) * 0.04
	if right:
		var rest := Quaternion(Vector3.UP, 0.06) * Quaternion(Vector3.RIGHT, 1.35 - _alert * 0.35 + sway + sw * 0.5)
		return rest.slerp(Quaternion(Vector3.RIGHT, pitch * (1.0 - pull * 0.4)) * Quaternion(Vector3.UP, -0.84 - pull * 0.28), up)
	var low := Quaternion(Vector3.UP, -0.12) * Quaternion(Vector3.RIGHT, 1.2 - _alert * 0.55 + sway - sw * 0.25)
	return low.slerp(Quaternion(Vector3.RIGHT, pitch) * Quaternion(Vector3.UP, sway * 0.3), up)

## does it fall by its own weight, the way it was struck? Settled once, as it dies. Not when nothing struck it (the sun, a fire,
## a long way down), nor when so many fall already that it would cost too much: then it goes down as zombie_fall.gd,
## bones_fall.gd and knight_fall.gd have it
func _tumbles(m, kind: String) -> bool:
	if _out: return _tumble != null
	_out = true
	if not kind in TUMBLES or not is_inside_tree() or m.get("manager") == null or m.manager.get("world") == null: return false
	var world: VoxelWorld = m.manager.world
	if kind == "knight":
		_kfall = KnightFall.new(parts, skel)
		if _kfall.how == KnightFall.KNEELS: return false
		_tumble = Tumble.new(world, parts, skel, _kfall.how == KnightFall.FELLED)
		_in_water(m)
		_kfall.begin(_tumble, m)
		return true
	var s: Dictionary = m.get("struck") if m.get("struck") != null else {}
	if s.is_empty() or Time.get_ticks_msec() - int(s.ms) > 700 or not Tumble.room(): return false
	_tumble = Tumble.new(world, parts, skel, kind == "zombie")
	_in_water(m)
	_tumble.stiff = randf_range(0.12, 0.6)
	_tumble.bounce = 0.0 if kind == "zombie" else 0.3
	_tumble.strike(s.at, s.way, s.hard, Vector3(s.moving.x, 0.0, s.moving.z) * 0.8)
	return true

## what a river does to the body
func _in_water(m) -> void:
	if not m.has_method("floats"): return
	_tumble.floats = m.floats()
	var sim = m.manager.get("sim")
	if sim != null: _tumble.current = func(at: Vector3) -> Vector3: return sim.flow_at(at) * Vector3(1, 0, 1) * 1.8 if is_instance_valid(sim) else Vector3.ZERO

## eases the render-side state toward what the mob is doing and poses the skeleton.
## m is a Mob (untyped to keep this file free of a cycle): reads yaw, hspeed, speed, dead, hurt, burn,
## sheared, size, vel_y, on_ground, chasing, look_at, looking, attack_anim, draw, sky, blk, kind.
func animate(m, dt: float) -> void:
	t += dt
	var kind: String = m.type
	var dead: float = m.dead
	yaw_s += _wrap(float(m.yaw) - yaw_s) * minf(1.0, dt * 14.0)
	var moving: float = clampf(float(m.hspeed) / maxf(float(m.speed) * 0.6, 0.3), 0.0, 1.0) if dead <= 0.0 else 0.0
	var small: float = m.small if m.get("small") != null else 1.0      # a young one (over 1: a beast)
	walk += (moving - walk) * minf(1.0, dt * 8.0)
	# legs cycle faster the faster it goes
	var rate := 8.0 + 2.0 * float(m.hspeed) if kind == "spider" else 5.0 + 2.6 * float(m.hspeed)
	if _farm != null:
		rate = _farm.cadence(float(m.hspeed) / small)
	if _spider != null:
		rate = SpiderMoves.cadence(float(m.hspeed), walk)
	if _heron != null:
		rate = StalkerMoves.cadence(float(m.hspeed))
	if walk > 0.02:
		phase += dt * rate
	else:
		phase = lerpf(phase, roundf(phase / PI) * PI, minf(1.0, dt * 6.0))   # settle the legs together
	var foot := floori(phase / PI - 0.5)
	if foot > _foot and walk > 0.35 and m.has_method("footfall"):
		m.footfall()             # a sound exactly when the foot comes down
	_foot = foot
	# glances: random looks about, grazing heads for sheep and cows
	look_t -= dt
	if look_t <= 0.0:
		look_t = 1.5 + randf() * 3.0
		t_look = (randf() - 0.5) * 1.3
		t_look_p = (randf() - 0.5) * 0.5
	var walking_now := float(m.hspeed) > 0.3
	if kind == "sheep" or kind == "cow" or _farm != null:
		graze_t -= dt
		if graze_t <= 0.0:
			graze_t = 6.0 + randf() * 10.0
			if _farm == null:
				graze_until = t + 2.0 + randf() * 2.0
			elif not m.has_method("can_graze") or m.can_graze():      # only where there's grass to eat
				graze_until = t + 5.0 + randf() * 5.0
	var grazing := graze_until > t and not walking_now and not bool(m.looking)
	graze += ((1.0 if grazing else 0.0) - graze) * minf(1.0, dt * 4.0)
	var want_look := t_look
	var want_look_p := t_look_p
	if bool(m.looking) and dead <= 0.0:
		# follow the target (the player) with the head, within the neck's reach
		var to: Vector3 = m.look_at - (m.global_position + Vector3(0, float(m.head_y), 0))
		want_look = clampf(_wrap(atan2(to.x, to.z) - yaw_s), -1.1, 1.1)
		want_look_p = clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.6)
	look += (want_look - look) * minf(1.0, dt * (6.0 if bool(m.looking) else 3.0))
	look_p += (want_look_p - look_p) * minf(1.0, dt * (6.0 if bool(m.looking) else 3.0))

	# whole body: bob with the stride, face the heading, tip over when dead, slimes squash and stretch
	var sw := sin(phase) * 0.75 * walk
	var breathe := sin(t * 2.1) * 0.012
	var basis := Basis(Vector3.UP, yaw_s)
	var lift := absf(cos(phase)) * 0.035 * walk
	# strikes for the creatures that had none (the spider's bite, the imp's claws, the slime's lunge): each reads
	# attack_anim, set to 1 at the blow and falling to 0, so the pose peaks halfway through
	var strike := sin(clampf(float(m.attack_anim), 0.0, 1.0) * PI) if dead <= 0.0 else 0.0
	if kind == "imp" and _imp == null:
		basis = basis * Basis(Vector3.RIGHT, strike * 0.35)   # it leans into the swipe
	if _slime != null:
		basis = basis * Basis.from_scale(Vector3.ONE * float(m.size) / 2.0)
	elif kind == "slime":
		var on_ground: bool = m.on_ground
		if on_ground and not was_ground:
			squash = 1.0
		was_ground = on_ground
		squash = maxf(0.0, squash - dt * 4.0)
		var st := clampf(float(m.vel_y) * 0.04, -0.25, 0.3)
		var wob := sin(t * 3.0) * 0.03
		var sy := 1.0 + st - squash * 0.35 + wob + strike * 0.22
		var sxz := 1.0 - st * 0.5 + squash * 0.25 - wob * 0.5 - strike * 0.1
		var sz := float(m.size) / 2.0
		basis = basis * Basis(Vector3.RIGHT, strike * 0.2) * Basis.from_scale(Vector3(sxz, sy, sxz) * sz)   # it stretches up and forward at you
	if kind == "thornback" and dead <= 0.0:
		# the Thornback rears up on its hind legs for the stamp (pivoting at its back feet), and leans into a charge
		var rr: float = m.get("raise")
		var lw: float = m.get("lower")
		basis = basis * Basis(Vector3.RIGHT, -rr * 0.42 + lw * 0.06)
		lift += sin(rr * 0.42) * 1.0
	if kind == "warden" and dead <= 0.0:
		# the Mire Warden leans forward as it swims (its head stays up: it floats 2.7 blocks deep), and rocks a little
		# as it wades; hanging over your platform it leans further in
		var swm: float = _f(m, "swim")
		var stn := clampf(_f(m, "stun"), 0.0, 1.0)
		basis = basis * Basis(Vector3.RIGHT, swm * 0.12 + stn * 0.18 + sin(t * 1.1) * 0.03 * (1.0 - swm))
	# the player's moves (PlayerView.Proxy; each eases 0..1): crouching lowers the hips and leans the chest, riding and
	# the grab crouch over the board, swimming lays the body out flat (turning about its middle, so it stays where it is)
	var p_crouch := 0.0
	var p_ride := 0.0
	var p_grab := 0.0
	var p_swim := 0.0
	var p_climb := 0.0
	var p_eat := 0.0
	var p_fall := 0.0
	var p_sit := 0.0             # sitting on the ground, knees up, arms on the knees (the menu's campfire)
	var p_lean := 0.0
	var p_climb_ph := 0.0
	var p_reach := 1.0           # how far the hands do what `reach` says
	var p_walky := 1.0           # how much of the ordinary stride is left under the other moves
	var shift := Vector3.ZERO
	reached = 1.0
	if kind == "player" and dead <= 0.0:
		p_crouch = _f(m, "crouch")
		p_ride = _f(m, "ride")
		p_grab = _f(m, "grab")
		p_swim = _f(m, "swim")
		p_climb = _f(m, "climb")
		p_eat = _f(m, "eat")
		p_fall = _f(m, "fall")
		p_sit = _f(m, "sit")
		p_lean = 0.3 * p_crouch + 0.12 * p_ride + 0.45 * p_grab + 0.15 * p_sit
		p_climb_ph = _f(m, "climb_y") * PI * 1.6
		p_walky = clampf(1.0 - p_swim - p_climb - p_ride - p_sit, 0.0, 1.0)
		p_reach = p_walky
		reached = p_reach
		lift -= 0.09 * p_crouch + 0.03 * p_ride + 0.14 * p_grab + 0.58 * p_sit
		if p_swim > 0.001:
			var centre := Vector3(0, 0.9, 0)
			var lay := Basis(Vector3.RIGHT, p_swim * 1.25)
			shift = Basis(Vector3.UP, yaw_s) * (centre - lay * centre)
			basis = basis * lay
	# every creature flinches at a blow (farm animals and the heron do it in their own moves)
	if dead <= 0.0 and float(m.hurt) > _hurt_was + 0.001:
		_recoil = 1.0
	_recoil = maxf(0.0, _recoil - dt * 4.0)
	var rc := _recoil * _recoil
	if _klegs != null: lift = 0.0    # its feet are kept on the ground (knight_legs.gd)
	if _farm != null:
		_farm.update(self, m, dt)
		lift = 0.0                   # its hooves are kept on the ground there
	if _imp != null:
		_imp.update(self, m, dt)
		lift = 0.0
		_param(&"self_glow", _imp.fire, 0.02)
	if kind == "tyrant":
		_param(&"cooled", _f(m, "closed"), 0.01)
		_param(&"self_glow", 1.0 + _f(m, "flare") * 1.6, 0.02)
	if _spider != null:
		_spider.update(self, m, dt)
		lift = 0.0
	if _slime != null:
		_slime.update(self, m, dt)
		lift = 0.0
		_param(&"self_glow", _slime.glow, 0.02)
	if _heron != null:
		_heron.update(self, m, dt)
		lift = 0.0
		var there: float = m.unfolded() if m.has_method("unfolded") else 1.0      # it unfolds out of the gust
		mesh_instance.visible = there > 0.0
		basis = basis * Basis.from_scale(Vector3(0.35 + 0.65 * there, 0.15 + 0.85 * sin(there * PI * 0.5), 0.35 + 0.65 * there))
	elif dead > 0.0 and _farm != null:           # its knees give, then it topples to one side and settles
		var over := FarmMoves.toppled(dead) * PI * 0.5
		basis = basis * Basis(Vector3.BACK, over * _side)
		lift += half_w * sin(over)
	elif dead > 0.0 and _imp != null:            # it tumbles out of the air and lands in a heap, face down
		_imp.tumble(dead, bool(m.on_ground), dt)
		basis = basis * Basis(Vector3.UP, _imp.spin * _side) * Basis(Vector3.RIGHT, _imp.pitched)
		lift += _imp.raised
	elif dead > 0.0 and _spider != null:         # onto its back, its legs curled in
		basis = basis * Basis(Vector3.BACK, _spider.rolled * _side)
		lift += _spider.raised
	elif dead > 0.0 and _tumbles(m, kind):           # the way it was struck
		_tumble.step(dt)
		# it doesn't go while it still rolls or a river has it
		if kind != "knight" and not _tumble.still and m.get("lies") != null: m.lies = maxf(m.lies, minf(dead + 2.0, 14.0 if _tumble.wet() else 7.0))
		if kind == "knight": _param(&"crumble", KnightFall.crumbled(dead - _kfall.late))
	elif dead > 0.0 and kind == "skeleton":      # every bone falls on its own
		if _bones == null:
			var kb: Vector2 = m.kb if m.get("kb") != null else Vector2.ZERO
			_bones = BonesFall.new(parts, skel, Vector2(kb.x, kb.y).rotated(yaw_s))
		_bones.step(dt, bool(m.on_ground))
	elif dead > 0.0 and kind == "zombie":        # onto its knees, then onto its face
		if _zfall == null: _zfall = ZombieFall.new(parts, skel, "armR" if _side > 0.0 else "armL")
		_zfall.step(dt, bool(m.on_ground))
	elif dead > 0.0 and kind == "knight":        # on one knee, then dust
		if _kfall == null: _kfall = KnightFall.new(parts, skel)
		mat.set_shader_parameter(&"outlasts", KnightFall.BLADE_AT)      # (the blade stands alone a moment)
		_param(&"crumble", KnightFall.crumbled(dead))
	elif dead > 0.0 and _slime == null:          # (the slime melts instead)
		var tip := minf(1.0, dead * 3.0)
		tip = tip * tip * (3.0 - 2.0 * tip)
		basis = basis * Basis(Vector3.BACK, tip * PI * 0.5)
		lift += half_w * sin(tip * PI * 0.5)
	if small != 1.0:
		basis = basis * Basis.from_scale(Vector3.ONE * small)
		lift *= small
	transform = Transform3D(basis, Vector3(0, lift, 0) + shift)

	if kind == "player":
		# off the ground for more than a moment: the knees tuck (eased, so a step down doesn't twitch them)
		var og = m.get("on_ground")
		_air += ((0.0 if (og == null or bool(og)) else 1.0) - _air) * minf(1.0, dt * 6.0)
	var sheared: bool = m.sheared
	var attack: float = m.attack_anim
	var draw: float = m.draw
	if kind == "skeleton":
		_alert = move_toward(_alert, float(bool(m.chasing) and dead <= 0.0), dt * 2.5)
		_param(&"cold_glow", (0.8 + 1.4 * draw) if dead <= 0.0 else 0.8 * BonesFall.eyes_at(dead), 0.02)      # its eyes; they flare as it draws
	if kind == "zombie":
		var near := 0.0
		if bool(m.chasing) and bool(m.looking) and dead <= 0.0: near = 1.0 - smoothstep(4.0, 7.0, Vector3(m.look_at).distance_to(m.body.pos))
		_reach = move_toward(_reach, near, dt * 1.8)
	if _offs.size() != parts.size():
		_offs.resize(parts.size())
	if _farm != null:
		_farm.pose(skel, sheared, float(m.fleece) if m.get("fleece") != null else 0.0, small)
	if _heron != null:
		_heron.apply(skel)
	if _imp != null:
		_imp.apply(skel)
	if _slime != null:
		_slime.apply(skel)
	if _spider != null:
		_spider.apply(skel)
	if _bones != null:
		_bones.apply(skel)
	if _zfall != null:
		_zfall.apply(skel)
	if _tumble != null: _tumble.apply(skel)
	elif _kfall != null:
		_kfall.apply(skel, dead)
	if _klegs != null and dead <= 0.0:
		_klegs.step(phase, walk, maxf(maxf(m.guard, float(m.raise) * 0.5), sin(attack * PI) * 0.9), m.slump, m.guard)
	for i in (parts.size() if _farm == null and _heron == null and _imp == null and _slime == null and _spider == null and _bones == null and _zfall == null and _kfall == null and _tumble == null else 0):
		_offs[i] = Vector3.ZERO
		var p: Dictionary = parts[i]
		var pivot: Vector3 = p.pivot
		var tag: String = p.tag
		if (p.wool and sheared) or (p.skin and not sheared):
			skel.set_bone_pose_scale(i, Vector3(0.001, 0.001, 0.001))
			continue
		skel.set_bone_pose_scale(i, Vector3.ONE)
		var q := Quaternion.IDENTITY
		var off := Vector3.ZERO
		match tag:
			"A", "B", "KA", "KB" when _klegs != null:
				q = _klegs.turn(tag)
				off = _klegs.shift(tag)
			"A":
				q = Quaternion(Vector3.RIGHT, sw)
				if kind == "thornback" and pivot.z > 0.0:
					# the front leg scrapes at the ground: the charge's tell
					var pw: float = m.get("paw")
					q = q * Quaternion(Vector3.RIGHT, -absf(sin(t * 9.0)) * 0.8 * pw)
			"B":
				q = Quaternion(Vector3.RIGHT, -sw)
			"legL", "legR":
				# two-legged models (villagers, the player's body) stride like the web version's poseModel
				q = Quaternion(Vector3.RIGHT, (sw if tag == "legL" else -sw) * 1.05)
				if kind == "player":
					# the stride gives way to the other moves: thighs forward to crouch or ride, a flutter kick
					# swimming, a knee lifted to the next rung, one leg ahead of the other in a fall
					var lft := tag == "legL"
					var kick := sin(t * 7.0 + (0.0 if lft else PI)) * 0.35
					var rung := maxf(0.0, sin(p_climb_ph + (0.0 if lft else PI)))
					var a := (sw if lft else -sw) * 1.05 * p_walky - 0.5 * p_crouch - 0.25 * p_ride - 0.55 * p_grab \
						+ kick * p_swim - 0.7 * rung * p_climb + (0.12 if lft else -0.18) * p_fall - 2.0 * p_sit
					q = Quaternion(Vector3.BACK, (0.12 if lft else -0.12) * p_ride) * Quaternion(Vector3.RIGHT, a)
				if kind == "warden":
					# a heavy, shorter stride; slow kicks while it swims
					var swl: float = _f(m, "swim")
					var kick := sin(t * 3.2 + (0.0 if tag == "legL" else PI)) * 0.45
					q = Quaternion(Vector3.RIGHT, (sw if tag == "legL" else -sw) * 0.7 * (1.0 - swl) + kick * swl)
			"body":
				off.y = breathe + (strike * 0.05 if kind == "spider" else 0.0)
			"torso":
				off.y = breathe * 0.6
				if kind == "player":
					# leans into a crouch or over the board, and turns a little into an overhead blow
					var tw := sin(clampf(attack, 0.0, 1.0) * PI) if (m.get("tool") == "pickaxe" or m.get("tool") == "axe") else 0.0
					q = Quaternion(Vector3.RIGHT, p_lean) * Quaternion(Vector3.UP, -0.18 * tw)

			"head":
				if kind == "warden":
					# it follows you slowly; it bows its head as the lantern gathers light for the pulse, and looks up
					# before a lunge (raise)
					var cst := clampf(_f(m, "cast"), 0.0, 1.0)
					var rse := clampf(_f(m, "raise"), 0.0, 1.0)
					q = Quaternion(Vector3.UP, look * 0.55) * Quaternion(Vector3.RIGHT, look_p * 0.35 + cst * 0.3 - rse * 0.25 + sin(t * 0.9) * 0.03)
				elif kind == "thornback":
					# head down for a gore or a charge, up as it rears; it follows you only a little
					var lw2: float = m.get("lower")
					var rr2: float = m.get("raise")
					q = Quaternion(Vector3.UP, look * 0.45) * Quaternion(Vector3.RIGHT, look_p * 0.4 + lw2 * 0.5 - rr2 * 0.35 + sin(attack * PI) * -0.9)
				elif kind == "spider":
					# the bite: the head rears up and the fangs come forward
					q = Quaternion(Vector3.UP, look * 0.6) * Quaternion(Vector3.RIGHT, look_p * 0.5 - strike * 0.55)
					off.y += strike * 0.08
				elif kind == "zombie" and not bool(m.looking):
					q = Quaternion(Vector3.UP, look * 0.4) * Quaternion(Vector3.RIGHT, -0.1)
				else:
					# four-legged animals nod with their stride
					var nod := sin(phase * 2.0) * 0.06 * walk if (kind == "pig" or kind == "cow" or kind == "sheep") else 0.0
					if kind == "villager":
						# a nod to you; eyes on the work unless it's watching you
						nod = sin(_f(m, "nod") * TAU) * 0.24 + (0.0 if bool(m.looking) else _f(m, "work") * 0.32)
					q = Quaternion(Vector3.UP, look) * Quaternion(Vector3.RIGHT, look_p + nod + graze * 0.9 + sin(t * 9.0) * 0.04 * graze)
			"armL", "armR":
				var right := tag == "armR"
				var side := -1.0 if right else 1.0
				if kind == "warden":
					# long arms that drag: the right one is drawn back or raised for the swipe, the sweep and the lunge
					# (raise), then swings through (attack_anim); hanging over your platform (stun) both reach forward.
					# Swimming, they pull in long slow strokes.
					var rse2 := clampf(_f(m, "raise"), 0.0, 1.0)
					var stn2 := clampf(_f(m, "stun"), 0.0, 1.0)
					var swa: float = _f(m, "swim")
					# no stroke while it hangs over your platform: both arms reach forward together
					var stroke := sin(t * 2.4 + (0.0 if right else PI)) * 0.9 * swa * (1.0 - stn2)
					var hang := sin(t * 1.2 + (0.0 if right else 1.4)) * 0.05
					q = Quaternion(Vector3.RIGHT, -sw * side * 0.5 * (1.0 - swa) + hang - stroke - stn2 * 1.25) * Quaternion(Vector3.BACK, side * (0.12 + swa * 0.25))
					if right:
						# from a raised arm the blow comes down; from a lowered one (breaking your wall) it thrusts forward
						var through := sin(attack * PI) * (1.6 * rse2 - 1.1 * (1.0 - rse2))
						q = Quaternion(Vector3.RIGHT, -rse2 * 2.3 + through) * q
				elif kind == "tyrant":
					# arms sway; raised overhead while casting (fireballs, calling imps)
					var cast: float = m.get("cast") if m.get("cast") != null else 0.0
					q = Quaternion(Vector3.RIGHT, -0.15 + sin(t * 1.4 + (0.0 if right else 1.0)) * 0.12 - cast * 1.6 - sin(attack * PI) * 0.8) \
						* Quaternion(Vector3.BACK, side * (0.18 + cast * 0.3))
					# its plates shut: both arms fold across its chest, the right one outside
					var folded := smoothstep(0.0, 1.0, _f(m, "closed"))
					if folded > 0.0:
						q = q.slerp(Quaternion(Vector3.UP, -side * (0.92 if right else 0.8)) * Quaternion(Vector3.RIGHT, -0.95 if right else -1.35), folded)
				elif kind == "knight":
					# the shield arm swings round to hold the shield in front while it guards or charges; the blade arm
					# lifts the blade high for the cleave (the tell), then brings it down; stunned, both arms hang
					var raise: float = m.get("raise")
					var guard: float = m.get("guard")
					var slump: float = m.get("slump")
					if right:
						var swing := sin(attack * PI) * 0.9
						q = Quaternion(Vector3.RIGHT, -0.35 - sw * 0.25 - raise * 2.7 + swing + slump * 0.5 + sin(t * 1.3) * 0.03) \
							* Quaternion(Vector3.BACK, -0.06 - raise * 0.25)
					else:
						q = Quaternion(Vector3.UP, guard * PI * 0.5) * Quaternion(Vector3.RIGHT, sw * 0.3 - guard * 0.55 + slump * 0.4) \
							* Quaternion(Vector3.BACK, 0.08 + guard * 0.1)
				elif kind == "skeleton":
					q = _archer_arm(right, look_p, draw, sw)
				elif kind == "zombie":
					# the arms swing a little behind the legs, each against its own
					var lead := right == (_side > 0.0)
					q = Quaternion(Vector3.RIGHT, zombie_arm(lead, _reach, sin(phase - 0.7) * walk * side, attack, t)) \
						* Quaternion(Vector3.UP, side * (0.10 - (0.22 * _reach if lead else 0.0)))
				elif kind == "player":
					# the right arm holds what's in hand a little forward and swings down to dig or hit
					var hold := -0.3 if (right and bool(m.holding)) else 0.0
					# each tool has its own blow: a pickaxe or axe comes up over the shoulder and drives down, a shovel
					# scoops forward low, anything else (a sword, a block, a bare hand) swings down and across
					var tool: String = String(m.get("tool")) if m.get("tool") != null else ""
					var hit_swing := 0.0
					var across := 0.0
					if right:
						if tool == "pickaxe" or tool == "axe":
							hit_swing = _chop(attack, 2.5, 0.5)
						elif tool == "shovel" or tool == "hoe":
							hit_swing = -sin(attack * PI) * 1.0
						else:
							hit_swing = -sin(attack * PI) * 1.3
							across = sin(attack * PI) * 0.45
					var balance := (0.7 * p_ride + 0.5 * p_fall + (0.9 * p_grab if not right else 0.0)) * side
					q = Quaternion(Vector3.UP, across) * Quaternion(Vector3.RIGHT, -sw * side * (0.4 if (right and bool(m.holding)) else 1.0) * p_walky + hold + hit_swing \
						+ sin(t * 1.7) * 0.03 - 0.25 * p_crouch - 0.2 * p_ride - 0.35 * p_fall - (0.4 * p_grab if right else 0.0) \
						+ sin(t * 1.6 + side) * 0.08 * p_ride) * Quaternion(Vector3.BACK, side * 0.05 + balance)
					if p_swim > 0.001:
						# breaststroke: reach ahead together, sweep out and back
						var stroke := sin(t * 3.2)
						var sq := Quaternion(Vector3.RIGHT, -1.8 + stroke * 0.9) * Quaternion(Vector3.BACK, side * (0.35 + 0.3 * stroke))
						q = q.slerp(sq, clampf(p_swim, 0.0, 1.0))
					if p_climb > 0.001:
						# hand over hand up the ladder, as fast as you actually climb
						var cq := Quaternion(Vector3.RIGHT, -2.5 + sin(p_climb_ph + (0.0 if right else PI)) * 0.45) * Quaternion(Vector3.BACK, side * 0.1)
						q = q.slerp(cq, clampf(p_climb, 0.0, 1.0))
					if p_sit > 0.001:
						# sitting: forearms resting across the knees, a slow breath
						q = q.slerp(Quaternion(Vector3.RIGHT, -1.0 + sin(t * 1.3) * 0.03) * Quaternion(Vector3.BACK, side * 0.12), clampf(p_sit, 0.0, 1.0))
					if right and p_eat > 0.001:
						# the food up to the mouth
						q = q.slerp(Quaternion(Vector3.UP, 0.45) * Quaternion(Vector3.RIGHT, -1.3), clampf(p_eat, 0.0, 1.0))
					var aim: float = m.get("aim") if m.get("aim") != null else 0.0
					if aim > 0.01 and (right or not reach.get("lone", false)):      # (lone: a flintlock is held out in one hand)
						# aiming: both arms up to the eye line, following the look up and down, the left hand
						# reaching across to support the gun or hold the bow
						var ap: float = m.get("aim_pitch") if m.get("aim_pitch") != null else 0.0
						var up := Quaternion(Vector3.UP, 0.12 if right else -0.45) * Quaternion(Vector3.RIGHT, -PI * 0.5 - ap)
						q = q.slerp(up, clampf(aim, 0.0, 1.0))
				elif kind == "villager":
					var vp := _villager_arm(m, right, sw, walk)
					q = Quaternion(Vector3.RIGHT, -vp.x) * Quaternion(Vector3.BACK, side * vp.z)
				elif kind == "imp":
					# both claws thrust forward and out for the swipe
					q = Quaternion(Vector3.RIGHT, -sw * side * 0.3 + sin(t * 1.7) * 0.03 - strike * 1.5) * Quaternion(Vector3.BACK, side * (0.05 + strike * 0.25))
				else:
					q = Quaternion(Vector3.RIGHT, -sw * side + sin(t * 1.7) * 0.03) * Quaternion(Vector3.BACK, side * 0.05)
				if not reach.is_empty():
					var share := _share(right, p_reach, attack)
					if share > 0.0: q = q.slerp(_reaching(tag, reach[tag]).turn, share)
			"tail":
				# tails swish, faster and wider while walking; hanging tails (cow, sheep) swing sideways
				var swish := sin(t * (2.2 + walk * 3.0) + 0.7) * (0.22 + walk * 0.25)
				if kind == "cow" or kind == "sheep":
					q = Quaternion(Vector3.BACK, swish) * Quaternion(Vector3.RIGHT, -0.12 - walk * 0.15)
				else:
					q = Quaternion(Vector3.UP, swish * 1.4) * Quaternion(Vector3.RIGHT, -0.1 + sin(t * 1.3) * 0.08)
			"lantern":
				# the Mire Warden's lantern swings on its chain, turns a little with its head, and lifts forward while
				# it gathers light for the pulse (cast) so you can see it coming
				var cst2 := clampf(_f(m, "cast"), 0.0, 1.0)
				q = Quaternion(Vector3.UP, look * 0.45) * Quaternion(Vector3.RIGHT, sin(t * 1.7) * 0.22 * (1.0 - cst2) - cst2 * 0.7) \
					* Quaternion(Vector3.BACK, sin(t * 1.3 + 0.6) * 0.15)
			"foreL", "foreR":
				# the player's elbows (v2): a little bent standing, more as the arms swing, well bent to hold something
				# forward; the arm straightens into a blow and lies straight along a raised gun or drawn bow
				var right_e := tag == "foreR"
				if kind == "villager":
					q = Quaternion(Vector3.RIGHT, -_villager_arm(m, right_e, sw, walk).y)
					skel.set_bone_pose_rotation(i, q)
					skel.set_bone_pose_position(i, pose_origin(i, off))
					continue
				var bend := 0.12 + walk * 0.22 + sin(t * 1.7 + 1.0) * 0.02
				if right_e and m.get("holding") == true:
					bend = 0.42 + walk * 0.08
				if right_e:
					bend *= 1.0 - sin(attack * PI) * 0.85
					if m.get("tool") == "pickaxe" or m.get("tool") == "axe":
						bend += 0.9 * _chop_raise(attack) * (1.0 if attack > 0.75 else 0.3)   # drawn back over the shoulder
					bend = lerpf(bend, 1.45, clampf(p_eat, 0.0, 1.0))                   # food to the mouth
				bend += 0.25 * p_crouch + 0.3 * p_ride
				bend = lerpf(bend, 0.55 + 0.35 * maxf(0.0, -sin(p_climb_ph + (0.0 if right_e else PI))), clampf(p_climb, 0.0, 1.0))
				bend = lerpf(bend, 0.45 + 0.35 * sin(t * 3.2 + 0.6), clampf(p_swim, 0.0, 1.0))
				bend = lerpf(bend, 0.55, clampf(p_sit, 0.0, 1.0))
				var aim_e: float = m.get("aim") if m.get("aim") != null else 0.0
				if right_e or not reach.get("lone", false): bend *= 1.0 - clampf(aim_e, 0.0, 1.0)
				if not reach.is_empty():
					var share := _share(right_e, p_reach, attack)
					var arm := "armR" if right_e else "armL"
					if share > 0.0: bend = lerpf(bend, _reaching(arm, reach[arm]).bend, share)
				q = Quaternion(Vector3.RIGHT, -bend)
			"prop":
				# a villager's tool: the farmer walks with the hoe blade down, like a stick, and swings it out to work
				if kind == "villager" and model_name.begins_with("villager_farmer"):
					q = Quaternion(Vector3.RIGHT, lerpf(2.77, 1.95, _f(m, "work")))
			"piece":
				# what the left hand holds, only while it works
				skel.set_bone_pose_scale(i, Vector3.ONE if _f(m, "work") > 0.35 else Vector3(0.001, 0.001, 0.001))
				if not model_name.begins_with("villager_butcher"):
					q = Quaternion(Vector3.RIGHT, 1.5) * Quaternion(Vector3.UP, -1.0)   # laid level across the front, under the blow
			"shinL", "shinR":
				# the player's knees (v2): each bends as its leg swings forward (lifting the foot), stays nearly
				# straight while it carries you, and both tuck up in the air
				var lift_k := maxf(0.0, -cos(phase)) if tag == "shinL" else maxf(0.0, cos(phase))
				var still := clampf(1.0 - p_swim - p_climb, 0.0, 1.0)   # swimming or on a ladder, the knees have their own work
				var rung_k := maxf(0.0, sin(p_climb_ph + (0.0 if tag == "shinL" else PI)))
				q = Quaternion(Vector3.RIGHT, (walk * (0.08 + 0.85 * lift_k) + _air * 0.45) * still + 1.0 * p_crouch + 0.5 * p_ride + 1.1 * p_grab \
					+ (0.2 + 0.25 * sin(t * 7.0 + (0.6 if tag == "shinL" else 0.6 + PI))) * p_swim + (0.25 + 0.9 * rung_k) * p_climb + 2.71 * p_sit)
			"wingL", "wingR":
				# imp wings beat fast
				q = Quaternion(Vector3.UP, (-1.0 if tag == "wingL" else 1.0) * (0.5 - strike * 0.45 + sin(t * 16.0) * 0.55))
			_:
				if tag.begins_with("L"):
					# spider legs: fanned out, stepping in a wave
					var li := tag.substr(1).to_int()
					var s: float = p.side
					var lp := sin(phase + li * 1.3) * 0.35 * maxf(walk, 0.15)
					var rear := strike * 1.2 if li <= 1 else 0.0   # the front pair rears up for the bite
					if li <= 1: lp *= 1.0 - strike
					q = Quaternion(Vector3.UP, ((li >> 1) - 1.5) * -0.35 * s + lp * s) * Quaternion(Vector3.BACK, s * (-0.45 + absf(lp) * 0.3 + rear))
		if p_lean > 0.0001 and (tag == "head" or tag == "armL" or tag == "armR"):
			# the head and arms don't hang off the chest, so they move forward and down with its lean
			var reach := 0.66 if tag == "head" else 0.6
			off.z += sin(p_lean) * reach
			off.y -= (1.0 - cos(p_lean)) * reach
		if tag == "head" and p_eat > 0.001:
			q = q * Quaternion(Vector3.RIGHT, sin(t * 14.0) * 0.07 * p_eat)   # chewing
		if rc > 0.001:
			# the flinch: the head snaps back, the chest jerks back, the arms come up
			match tag:
				"head":
					q = q * Quaternion(Vector3.RIGHT, -0.4 * rc)
				"torso":
					q = q * Quaternion(Vector3.RIGHT, -0.18 * rc)
					off.z -= 0.03 * rc
				"body":
					off.z -= 0.06 * rc
					off.y += 0.02 * rc
				"armL", "armR":
					q = Quaternion(Vector3.RIGHT, -0.3 * rc) * q
		if kind == "knight" and not tag in ["A", "B", "KA", "KB"]:
			# a crouch behind the shield, a slump when stunned: the parts don't hang off each other, so the head and
			# arms move down and forward with the leaning chest
			var g: float = m.get("guard")
			var sl: float = m.get("slump")
			var tilt := g * 0.18 + sl * 0.35
			off.y -= _klegs.sinks if _klegs != null else g * 0.12 + sl * 0.22
			if tag == "torso":
				q = Quaternion(Vector3.RIGHT, tilt)
			else:
				off.z += sin(tilt) * 0.86
				if tag == "head":
					q = q * Quaternion(Vector3.RIGHT, sl * 0.55)
		_offs[i] = off
		skel.set_bone_pose_position(i, pose_origin(i, off))
		skel.set_bone_pose_rotation(i, q)

	# material: light level, hurt flash, fire, death fade
	sky_s += (float(m.sky) - sky_s) * minf(1.0, dt * 4.0)
	blk_s += (float(m.blk) - blk_s) * minf(1.0, dt * 4.0)
	_param(&"sky_light", sky_s)
	_param(&"block_light", blk_s)
	if kind == "warden":
		# its own lantern lights it, and flares with the pulse; both go out as it dies
		var alive := maxf(0.0, 1.0 - dead)
		_param(&"block_light", maxf(blk_s, (0.5 + 0.2 * clampf(_f(m, "cast"), 0.0, 1.0)) * alive))
		_param(&"green_glow", (0.9 + 1.4 * clampf(_f(m, "cast"), 0.0, 1.0)) * alive)
	var hurt: float = m.hurt
	# a blow flashes red and fades within FLASH seconds; the next one only once that has mostly faded, so quick hits
	# (a repeater, fire) flicker instead of painting the creature solid red
	_flash = maxf(0.0, _flash - dt / FLASH)
	if hurt > _hurt_was + 0.001 and _flash < 0.25:
		_flash = 0.55 if m.get("max_hp") != null and float(m.max_hp) >= 150.0 else 1.0
	_hurt_was = hurt
	_param(&"hurt", 0.8 if dead > 0.0 and dead < 0.45 else _flash * _flash, 0.02)
	_param(&"burn", float(m.burn), 0.02)
	var lies: float = m.lies if m.get("lies") != null else 1.0
	_param(&"fade", 1.0 - clampf((dead - lies + 0.55) / 0.45, 0.0, 1.0), 0.02)
	if _shared_seen != shared_version:
		_shared_seen = shared_version
		mat.set_shader_parameter(&"sky_ambient", shared_ambient)
		mat.set_shader_parameter(&"brightness", shared_brightness)
