class_name ViewHand
extends Node3D
## A first-person hand and its forearm. Every shape a hand can take is in assets/data/hands.json (tools/hands_model.py), drawn
## round the thing it holds: give hold() where that thing is, and the hand is on it. The guns' hands (player/gun_hands.gd) and
## the bow's (player/bow_view.gd) are these, so a change there changes them all.

static var _data := {}
static var _meshes := {}

var left := false
var shape := ""
var _wide := 0.0
var palm: MeshInstance3D
var arm: MeshInstance3D

static func data() -> Dictionary:
	if _data.is_empty(): _data = Data.load_json("hands.json")
	return _data

## this shape for the right or the left hand; `wide`: half the width of what it goes round, where that matters
static func mesh(what: String, for_left: bool, wide := 0.0) -> Mesh:
	var key := "%s %s %.4f" % [what, for_left, wide]
	if _meshes.has(key): return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := data()
	var list: Array = d.sleeve if what == "sleeve" else d.shapes[what].parts
	var turned: bool = what != "sleeve" and (String(d.shapes[what].hand) == "l") != for_left
	var out: float = 0.0 if what == "sleeve" or wide <= 0.0 else wide - float(d.shapes[what].half)
	for p in list:
		var a := GunModel._v3(p.a)
		var b := GunModel._v3(p.b)
		var aside := float(p.get("side", 0.0)) * out
		a.x += aside
		b.x += aside
		if turned:
			var x := a.x
			a.x = -b.x
			b.x = -x
		if String(p.get("s", "box")) == "bev": GunModel._bev(st, a, b, _col(String(p.c)), float(p.get("bev", 0.01)))
		else: GunModel._box(st, a, b, _col(String(p.c)))
	_meshes[key] = st.commit()
	return _meshes[key]

static func _col(name: String) -> Color:
	var look: Dictionary = MobModel.characters().get("look", {})
	var c := Color(String(look.get(String(data().colors.get(name, name)), "#d9a47c")))
	c.a = float(data().shine.get(name, 0.05))
	return c

static func wrist_of(what: String, for_left: bool) -> Vector3:
	return (_frames(what, for_left)[0] as Transform3D).origin

static func _wrist(what: String, for_left: bool) -> Vector3:
	var s: Dictionary = data().shapes[what]
	var w := GunModel._v3(s.wrist)
	return w * Vector3(-1, 1, 1) if (String(s.hand) == "l") != for_left else w

## a shape's own frame at its wrist: z the way the forearm leaves, y out of the back of the hand. Two shapes whose frames meet are the
## same hand in the same place, the fingers apart
static func frame(what: String, for_left: bool) -> Transform3D:
	return _frames(what, for_left)[0]

## ...and back
static func unframe(what: String, for_left: bool) -> Transform3D:
	return _frames(what, for_left)[1]

static var _known := [{}, {}]      # (worked out once: they're asked for every frame)
static func _frames(what: String, for_left: bool) -> Array:
	var of: Dictionary = _known[1 if for_left else 0]
	if not of.has(what):
		var t := _frame(what, for_left)
		of[what] = [t, t.affine_inverse()]
	return of[what]

static func _frame(what: String, for_left: bool) -> Transform3D:
	var s: Dictionary = data().shapes[what]
	var turned: bool = (String(s.hand) == "l") != for_left
	var z := GunModel._v3(s.to)
	var y := GunModel._v3(s.back)
	if turned:
		z.x = -z.x
		y.x = -y.x
	return Transform3D(Basis(y.cross(z), y, z), _wrist(what, for_left))

func _init(for_left: bool, mat: Material) -> void:
	left = for_left
	palm = MeshInstance3D.new()
	arm = MeshInstance3D.new()
	for m: MeshInstance3D in [palm, arm]:
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	arm.mesh = mesh("sleeve", left)

## the hand in this shape on what stands at `at`, the forearm towards `elbow` (all in this node's space)
func hold(what: String, at: Transform3D, elbow: Vector3, wide := 0.0) -> void:
	if what != shape or not is_equal_approx(wide, _wide):
		shape = what
		_wide = wide
		palm.mesh = mesh(what, left, wide)
	palm.transform = at
	var wrist := at * wrist_of(what, left)
	var z := (elbow - wrist).normalized()
	var x := at.basis.y.cross(z)
	x = x.normalized() if x.length_squared() > 0.0001 else Vector3.RIGHT
	arm.transform = Transform3D(Basis(x, z.cross(x), z), wrist)
