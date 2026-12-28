class_name BowModel
extends Node3D
## The bow, its string and the arrow on it, as one thing that bends: the limbs turn joint by joint, so far that the string
## (which never gets longer or shorter) just reaches the fingers. For the first person (player/bow_view.gd), the body seen from
## outside (PlayerView) and the figure in the inventory. In metres at true size: the grip at the origin, up the bow +y, the
## arrow flying along -z, the string on your side of it. Colours and the hands: assets/data/bow_model.json, in the guns'
## format (gun_model.gd).

const RISER := 0.10            # the stiff middle, to each side
const SEG := 0.060             # one piece of a limb
# how far each piece leans back towards you, with the string on and at rest: a flat bow, its tips curled away again
const LEAN: PackedFloat32Array = [0.02, 0.12, 0.24, 0.36, 0.48, 0.54, 0.34, 0.02]
# ...and how much further it leans as the bow is drawn: the bend is in the middle of the limb, the tips are stiff
const GIVE: PackedFloat32Array = [0.10, 0.32, 0.60, 0.86, 1.06, 1.18, 1.22, 1.22]
const WIDE: PackedFloat32Array = [0.019, 0.022, 0.0225, 0.0215, 0.0195, 0.017, 0.014, 0.011, 0.008]     # half across, at each joint
const THICK: PackedFloat32Array = [0.015, 0.0115, 0.0105, 0.0098, 0.0092, 0.0086, 0.0080, 0.0076, 0.0070]
const REST_Y := 0.050          # the arrow lies on the shelf over the hand...
const REST := Vector3(-0.0255, REST_Y, -0.004)     # ...on the left side of the bow
const PULL := 0.34             # how far back a full draw brings the string
const ARROW_LONG := 0.66

static var _data := {}
static var _meshes := {}
static var _string_long := 0.0
static var _brace := 0.0       # how far behind the grip the string stands at rest

var nock := Vector3.ZERO       # where the string is held or stands, in the bow's space
var arrow: MeshInstance3D
var _skel: Skeleton3D
var _limbs: MeshInstance3D
var _strings: Array = []
var _bend := -1.0
var _tips := [Vector3.ZERO, Vector3.ZERO]

static func data() -> Dictionary:
	if _data.is_empty(): _data = Data.load_json("bow_model.json")
	return _data

## the string's middle, where the arrow goes on, when nobody pulls
static func at_rest() -> Vector3:
	if _string_long == 0.0:
		var tip: Vector3 = _joints(0.0)[LEAN.size()]
		_brace = tip.z
		_string_long = tip.y * 2.0
	return Vector3(0.0, REST_Y, _brace)

## the joints of the upper limb, from the riser to the tip, bent by `bend`
static func _joints(bend: float) -> Array:
	var p := Vector3(0.0, RISER, 0.0)
	var out := [p]
	for i in LEAN.size():
		var a := LEAN[i] + GIVE[i] * bend
		p += Vector3(0.0, cos(a), sin(a)) * SEG
		out.append(p)
	return out

## how far the limbs must bend for the string to reach `at`
static func bend_for(at: Vector3) -> float:
	at_rest()
	var lo := 0.0
	var hi := 1.2
	for i in 16:
		var mid := (lo + hi) * 0.5
		var tip: Vector3 = _joints(mid)[LEAN.size()]
		if tip.distance_to(at) + Vector3(tip.x, -tip.y, tip.z).distance_to(at) > _string_long: lo = mid
		else: hi = mid
	return (lo + hi) * 0.5

func _init(mat: Material = null) -> void:
	if mat == null: mat = GunModel.flat_material(true)
	_skel = Skeleton3D.new()
	add_child(_skel)
	for side in 2:
		for i in LEAN.size() + 1:
			_skel.add_bone("%s%d" % ["ul"[side], i])
	_limbs = _mi("limbs", mat)
	_skel.add_child(_limbs)
	_limbs.skeleton = NodePath("..")
	_limbs.skin = _skel.create_skin_from_rest_transforms()
	_limbs.custom_aabb = AABB(Vector3(-0.1, -0.8, -0.2), Vector3(0.2, 1.6, 0.9))
	add_child(_mi("riser", mat))
	for i in 2:
		var s := _mi("string", mat)
		add_child(s)
		_strings.append(s)
	arrow = _mi("arrow", mat)
	add_child(arrow)
	pull_to(at_rest())

func _mi(what: String, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh(what)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

## does it cast a shadow, or only that (GeometryInstance3D.SHADOW_CASTING_SETTING_*)
var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
func cast(how: GeometryInstance3D.ShadowCastingSetting) -> void:
	shadow = how
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false): m.cast_shadow = how

## takes the string to `at` (the bow's space), and the limbs with it
func pull_to(at: Vector3) -> void:
	nock = at
	var bend := bend_for(at)
	if absf(bend - _bend) > 0.0002:
		_bend = bend
		var js := _joints(bend)
		for i in js.size():
			var a := LEAN[mini(i, LEAN.size() - 1)] + GIVE[mini(i, LEAN.size() - 1)] * bend
			if i > 0 and i < LEAN.size(): a = (a + LEAN[i - 1] + GIVE[i - 1] * bend) * 0.5
			var p: Vector3 = js[i]
			_skel.set_bone_pose_position(i, p)
			_skel.set_bone_pose_rotation(i, Quaternion(Vector3.RIGHT, a))
			var k := i + js.size()
			_skel.set_bone_pose_position(k, Vector3(p.x, -p.y, p.z))
			_skel.set_bone_pose_rotation(k, Quaternion(Vector3.RIGHT, -a))
		_tips = [js[js.size() - 1], js[js.size() - 1] * Vector3(1, -1, 1)]
	for i in 2:
		var way: Vector3 = _tips[i] - at
		var y := way.normalized()
		var x := y.cross(Vector3.BACK).normalized() * (1.0 if i == 0 else -1.0)
		(_strings[i] as Node3D).transform = Transform3D(Basis(x, way, x.cross(y)), at)

func tips() -> Array:
	return _tips

## an arrow held at its end at `at`, the shaft on the shelf (both in the bow's space)
static func arrow_at(at: Vector3) -> Transform3D:
	var z := (at - REST).normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x), z), at)

# ── the meshes ──
static func mesh(what: String) -> Mesh:
	if _meshes.has(what): return _meshes[what]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match what:
		"limbs": _limb_mesh(st)
		"string":      # one block long, stretched to where it goes; bound with thread where the arrow and fingers sit
			var c := _col("string")
			GunModel._box(st, Vector3(-0.0022, 0.0, -0.0022), Vector3(0.0022, 1.0, 0.0022), c)
			GunModel._box(st, Vector3(-0.0032, 0.0, -0.0032), Vector3(0.0032, 0.11, 0.0032), _col("thread"))
		_:
			for p in data().get(what, []): _part(st, p)
	var m := st.commit()
	_meshes[what] = m
	return m

static func _col(name: String) -> Color:
	var look: Dictionary = MobModel.characters().get("look", {})
	var c := Color(String(data().colors.get(name, look.get({"cuff": "shirtDark"}.get(name, name), "#808080"))))
	c.a = float(data().shine.get(name, 0.08))
	return c

static func _part(st: SurfaceTool, p: Dictionary) -> void:
	var a := GunModel._v3(p.a)
	var b := GunModel._v3(p.b)
	if String(p.get("s", "box")) == "bev": GunModel._bev(st, a, b, _col(String(p.c)), float(p.get("bev", 0.006)))
	else: GunModel._box(st, a, b, _col(String(p.c)))

## both limbs in one skinned mesh: at every joint a ring of four corners that moves with it
static func _limb_mesh(st: SurfaceTool) -> void:
	var n := WIDE.size()
	var face := func(pts: Array, bones: Array, normal: Vector3, c: Color) -> void:
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(c)
			st.set_normal(normal)
			st.set_bones(PackedInt32Array([bones[k], 0, 0, 0]))
			st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
			st.add_vertex(pts[k])
	for side in 2:
		for i in n - 1:
			var w := [WIDE[i], WIDE[i + 1]]
			var t := [THICK[i], THICK[i + 1]]
			var bound: bool = i == 0 or i == n - 3      # thread wound round it, root and tip
			var horn: bool = i == n - 2
			var b := [side * n + i, side * n + i + 1]
			var back := _col("horn") if horn else (_col("sinew") if bound else _col("back"))
			var belly := _col("horn") if horn else (_col("sinew") if bound else _col("belly"))
			var edge := _col("hornDark") if horn else (_col("sinewDark") if bound else _col("edge"))
			var q := func(x0: float, z0: float, x1: float, z1: float, normal: Vector3, c: Color) -> void:
				face.call([Vector3(x0 * w[0], 0, z0 * t[0]), Vector3(x1 * w[0], 0, z1 * t[0]), Vector3(x1 * w[1], 0, z1 * t[1]), Vector3(x0 * w[1], 0, z0 * t[1])], [b[0], b[0], b[1], b[1]], normal, c)
			# the belly (your side) is rounded: two slopes and a ridge
			q.call(-1.0, -1.0, 1.0, -1.0, Vector3.FORWARD, back)
			q.call(1.0, -1.0, 1.0, 0.35, Vector3.RIGHT, edge)
			q.call(-1.0, -1.0, -1.0, 0.35, Vector3.LEFT, edge)
			q.call(-1.0, 0.35, -0.4, 1.0, Vector3(-0.6, 0, 0.8), belly)
			q.call(-0.4, 1.0, 0.4, 1.0, Vector3.BACK, belly)
			q.call(0.4, 1.0, 1.0, 0.35, Vector3(0.6, 0, 0.8), belly)
