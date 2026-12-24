class_name Heron
extends Node3D
## The heron that fishes in the shallows of the menu's valley (world/menu_valley.gd). It wades along one line in the
## water, stands on one leg, stalks, strikes and swallows; at night and in the rain it sits hunched up. Its position is on
## the water's surface; the legs reach down to the ground, `deep` below.

const SIZE := 1.6                       # a big bird: it has to be seen from across the valley
const HIP := 0.42                       # the hips above the water (all of it times SIZE)
const THIGH := 0.24
const NECK := 0.19                      # each of three pieces
const WALK := 0.30                      # blocks a second
const TURN := 1.2                       # radians a second at most
const GREY := Color(0.44, 0.50, 0.58)
const SLATE := Color(0.23, 0.27, 0.34)
const PALE := Color(0.72, 0.71, 0.68)
const INK := Color(0.10, 0.11, 0.14)
const BILL := Color(0.88, 0.60, 0.22)
const LEG := Color(0.45, 0.40, 0.29)
## how far body, the neck's three pieces and head lean forward, each measured from upright (body and head: from level)
const POSES := {
	"stand": [-0.20, 0.95, -0.45, 0.30, 0.05],
	"look": [-0.32, 0.45, -0.05, 0.10, -0.05],
	"hunch": [-0.50, 0.55, -0.40, 0.40, 0.22],
	"stalk": [0.02, 1.15, 0.70, 0.85, 0.50],
	"strike": [0.42, 1.70, 2.25, 2.60, 1.50],
	"gulp": [-0.34, 0.35, -0.05, -0.20, -0.95],
}

var doing := "stand"
var one_leg := 0.0                      # 0 both feet down .. 1 one tucked up
var strikes := 0
var _pose := PackedFloat32Array([-0.20, 0.95, -0.45, 0.30, 0.05])
var _left := 4.0                        # seconds until it does something else
var _tuck := false
var _pulled := 0.0                      # 1: the neck drawn in between the shoulders
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _aim := Vector3.ZERO
var _face := 0.0
var _steps := 0.0
var _going := 0.0                       # 0 still .. 1 wading, for the legs
var _t := randf() * 30.0
var _rng := RandomNumberGenerator.new()
var _trunk := Node3D.new()
var _joints: Array[Node3D] = []         # the neck's three pieces, then the head
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _drops: CPUParticles3D
var _ring: MeshInstance3D
var _ring_t := 9.0

## from, to: the ends of its beat, on the water
func _init(from: Vector3, to: Vector3, deep: float, luck := 0) -> void:
	name = "Heron"
	if luck != 0: _rng.seed = luck
	else: _rng.randomize()
	_from = from
	_to = to
	position = from.lerp(to, _rng.randf_range(0.6, 0.95))
	_aim = position
	_face = _rng.randf() * TAU
	rotation.y = _face
	scale = Vector3.ONE * SIZE
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.1
	_trunk.position.y = HIP
	add_child(_trunk)
	_piece(_trunk, mat, [
		[Vector3(0, 0.02, -0.30), Vector3(0, 0.05, 0.02), Vector2(0.10, 0.09), Vector2(0.21, 0.21), GREY],
		[Vector3(0, 0.05, 0.02), Vector3(0, 0.08, 0.26), Vector2(0.21, 0.21), Vector2(0.10, 0.12), GREY],
		[Vector3(0, -0.05, 0.0), Vector3(0, 0.00, 0.27), Vector2(0.15, 0.06), Vector2(0.07, 0.05), PALE],
		[Vector3(0, 0.03, -0.26), Vector3(0, -0.02, -0.46), Vector2(0.10, 0.05), Vector2(0.07, 0.02), SLATE],
		[Vector3(0.105, 0.08, 0.18), Vector3(0.05, 0.03, -0.40), Vector2(0.035, 0.15), Vector2(0.03, 0.05), SLATE],
		[Vector3(-0.105, 0.08, 0.18), Vector3(-0.05, 0.03, -0.40), Vector2(0.035, 0.15), Vector2(0.03, 0.05), SLATE],
		[Vector3(0.112, 0.13, 0.14), Vector3(0.07, 0.10, -0.22), Vector2(0.03, 0.07), Vector2(0.03, 0.04), GREY],
		[Vector3(-0.112, 0.13, 0.14), Vector3(-0.07, 0.10, -0.22), Vector2(0.03, 0.07), Vector2(0.03, 0.04), GREY]])
	var on := _trunk
	for i in 3:
		var j := Node3D.new()
		j.position = Vector3(0, 0.08, 0.23) if i == 0 else Vector3(0, NECK, 0)
		on.add_child(j)
		var a := 0.092 - 0.012 * i
		_piece(j, mat, [
			[Vector3(0, -0.035, 0), Vector3(0, NECK + 0.03, 0), Vector2(a, a), Vector2(a - 0.012, a - 0.012), PALE.lerp(GREY, 0.25 - 0.1 * i)],
			[Vector3(0, 0.04, a * 0.49), Vector3(0, NECK - 0.03, a * 0.45), Vector2(0.022, 0.012), Vector2(0.022, 0.012), INK]])
		_joints.append(j)
		on = j
	var head := Node3D.new()
	head.position.y = NECK
	on.add_child(head)
	_piece(head, mat, [
		[Vector3(0, 0.03, -0.06), Vector3(0, 0.03, 0.09), Vector2(0.075, 0.08), Vector2(0.06, 0.06), PALE],
		[Vector3(0, 0.02, 0.08), Vector3(0, 0.005, 0.32), Vector2(0.04, 0.042), Vector2(0.012, 0.012), BILL],
		[Vector3(0, 0.055, 0.05), Vector3(0, 0.06, -0.10), Vector2(0.084, 0.03), Vector2(0.06, 0.03), INK],
		[Vector3(0, 0.06, -0.08), Vector3(0, 0.02, -0.27), Vector2(0.03, 0.018), Vector2(0.01, 0.01), INK]])
	_joints.append(head)
	for side in [0.055, -0.055]:
		var thigh := Node3D.new()
		thigh.position = Vector3(side, HIP - 0.02, -0.03)
		add_child(thigh)
		_piece(thigh, mat, [[Vector3(0, 0.04, 0), Vector3(0, -0.10, 0), Vector2(0.06, 0.07), Vector2(0.032, 0.032), GREY],
			[Vector3(0, -0.08, 0), Vector3(0, -THIGH, 0), Vector2(0.030, 0.030), Vector2(0.034, 0.034), LEG]], false)
		var shin := Node3D.new()
		shin.position.y = -THIGH
		thigh.add_child(shin)
		_piece(shin, mat, [[Vector3(0, 0.01, 0), Vector3(0, -(HIP - 0.02 - THIGH + deep / SIZE), 0), Vector2(0.034, 0.034), Vector2(0.026, 0.026), LEG]], false)
		_thighs.append(thigh)
		_shins.append(shin)
	_make_splash()

## one body part: [from, to, width and thickness there, width and thickness here, colour] for each tapered beam of it
static func _piece(on: Node3D, mat: Material, beams: Array, shadow := true) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in beams:
		var a: Vector3 = b[0]; var z: Vector3 = b[1]; var wa: Vector2 = b[2]; var wz: Vector2 = b[3]
		var across := (z - a).normalized().cross(Vector3.RIGHT).normalized()
		var p := PackedVector3Array()
		for end in [[a, wa], [z, wz]]:
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				p.append(end[0] + Vector3.RIGHT * c.x * end[1].x * 0.5 + across * c.y * end[1].y * 0.5)
		var mid := (a + z) * 0.5
		for f in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
			var n := (p[f[2]] - p[f[0]]).cross(p[f[3]] - p[f[1]]).normalized()
			var out := n.dot((p[f[0]] + p[f[2]]) * 0.5 - mid) > 0.0
			if not out: n = -n
			for i in ([0, 2, 1, 0, 3, 2] if out else [0, 1, 2, 0, 2, 3]):
				st.set_color(b[4])
				st.set_normal(n)
				st.add_vertex(p[f[i]])
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mat
	if not shadow: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(m)

func _make_splash() -> void:
	_drops = CPUParticles3D.new()
	_drops.emitting = false
	_drops.one_shot = true
	_drops.explosiveness = 0.95
	_drops.amount = 16
	_drops.lifetime = 0.6
	_drops.direction = Vector3.UP
	_drops.spread = 38.0
	_drops.gravity = Vector3(0, -7.0, 0)
	_drops.initial_velocity_min = 0.9
	_drops.initial_velocity_max = 2.0
	_drops.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.04, 0.04)
	q.material = _wet(BaseMaterial3D.BILLBOARD_ENABLED)
	_drops.mesh = q
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drops)
	var t := TorusMesh.new()
	t.inner_radius = 0.90
	t.outer_radius = 1.0
	t.rings = 28
	t.ring_segments = 4
	_ring = MeshInstance3D.new()
	_ring.mesh = t
	_ring.material_override = _wet(BaseMaterial3D.BILLBOARD_DISABLED)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_ring.top_level = true
	add_child(_ring)

static func _wet(facing: BaseMaterial3D.BillboardMode) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.86, 0.92, 1.0, 0.7)
	m.roughness = 0.4
	m.billboard_mode = facing
	return m

## the tip of its bill, in its own space
func bill_tip() -> Vector3:
	var at := transform_of(_joints[3])
	return at * Vector3(0, 0.005, 0.32)

func transform_of(n: Node3D) -> Transform3D:
	var t := n.transform
	var up := n.get_parent() as Node3D
	while up != self:
		t = up.transform * t
		up = up.get_parent() as Node3D
	return t

## sleepy: night, or rain falling on it
func live(dt: float, sleepy: bool) -> void:
	_t += dt
	_left -= dt
	if sleepy and doing != "hunch" and doing != "strike": _begin("hunch", 8.0)
	elif not sleepy and doing == "hunch": _left = minf(_left, 2.0)
	if _left <= 0.0: _next(sleepy)
	var speed: float = {"strike": 16.0, "gulp": 5.0, "hunch": 0.9}.get(doing, 1.8)
	var want: Array = POSES["stand" if doing == "wade" else doing]
	for i in 5: _pose[i] = lerpf(_pose[i], want[i], 1.0 - exp(-speed * dt))
	# wading: slow steps, each foot lifted out and set down again
	var to := _aim - position
	to.y = 0.0
	var walking := doing == "wade" and to.length() > 0.05
	_going = move_toward(_going, float(walking), dt * 1.5)
	if walking:
		_face = atan2(to.x, to.z)
		if absf(wrapf(_face - rotation.y, -PI, PI)) < 0.6: position += to.normalized() * minf(to.length(), WALK * _going * dt)
	var turn := wrapf(_face - rotation.y, -PI, PI)
	rotation.y += clampf(turn * (1.0 - exp(-1.6 * dt)), -TURN * dt, TURN * dt)
	_steps += dt * 2.3 * _going
	one_leg = move_toward(one_leg, float(_tuck and _going <= 0.0), dt * 0.9)
	_pulled = move_toward(_pulled, float(doing == "hunch"), dt * 0.7)
	_show(dt)

func _next(sleepy: bool) -> void:
	match doing:
		"strike": return _begin("gulp", 1.6)
		"stalk":
			strikes += 1
			_begin("strike", 0.55)
			_splash()
			return
	if sleepy: return _begin("hunch", 8.0)
	var r := _rng.randf()
	if r < 0.30: _begin("wade", 14.0)
	elif r < 0.55: _begin("stalk", _rng.randf_range(2.5, 5.0))
	elif r < 0.75: _begin("look", _rng.randf_range(3.0, 7.0))
	else: _begin("stand", _rng.randf_range(6.0, 13.0))

func _begin(what: String, seconds: float) -> void:
	doing = what
	_left = seconds
	_tuck = what == "hunch" or (what == "stand" and _rng.randf() < 0.65)
	if what == "wade": _aim = _from.lerp(_to, _rng.randf())
	elif what == "stalk" or what == "look": _face += _rng.randf_range(-0.7, 0.7)

func _splash() -> void:
	_ring_t = -0.12

func _show(dt: float) -> void:
	var breath := sin(_t * 1.7) * 0.012
	_trunk.position.y = HIP + sin(_steps * 2.0) * 0.012 * _going - 0.05 * clampf(_pose[0], 0.0, 1.0)
	_trunk.rotation.x = _pose[0] + breath
	var turned := _pose[0]
	var short := 1.0 - 0.45 * smoothstep(0.0, 1.0, _pulled)
	for i in 3: (_joints[i].get_child(0) as Node3D).scale.y = short
	for i in 4:
		# each lean is measured from upright, so take off what the part below already leans; a wading neck nods
		var lean := _pose[i + 1] + (sin(_steps * 2.0 + 0.6) * 0.10 * _going if i < 2 else 0.0)
		_joints[i].rotation.x = lean - turned
		if i > 0: _joints[i].position.y = NECK * short
		else: _joints[i].position = Vector3(0, 0.08 - 0.04 * _pulled, 0.23 - 0.05 * _pulled)
		turned = lean
	_joints[3].rotation.y = (sin(_t * 0.37) + sin(_t * 0.23 + 1.0)) * 0.42 * (1.0 if doing in ["stand", "look", "wade"] else 0.1)
	for i in 2:
		var s := _steps + PI * i
		var lift := maxf(0.0, cos(s)) * _going
		var tuck := one_leg if i == 0 else 0.0
		_thighs[i].rotation.x = -sin(s) * 0.30 * _going - lift * 0.35 - tuck * 0.95
		_shins[i].rotation.x = sin(s) * 0.12 * _going + lift * 0.75 + tuck * 1.9
		_shins[i].scale.y = lerpf(1.0, 0.24, tuck)      # (a tucked foot is up under the belly; the rest is out of sight)
	_ring_t += dt
	var showing := _ring_t >= 0.0 and _ring_t < 1.8
	if showing and not _ring.visible:
		var at := bill_tip()
		at.y = 0.0
		_drops.position = at
		_drops.restart()
		if is_inside_tree(): _ring.global_position = to_global(at) + Vector3(0, 0.02, 0)
	_ring.visible = showing
	if showing:
		var k := _ring_t / 1.8
		_ring.scale = Vector3(1, 0.05, 1) * SIZE * (0.10 + 0.85 * sqrt(k))
		(_ring.material_override as StandardMaterial3D).albedo_color.a = 0.45 * (1.0 - k)
