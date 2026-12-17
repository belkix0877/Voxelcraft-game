class_name MobFx
extends MultiMeshInstance3D
## Little square particles for creatures: flames on burning mobs, a puff when one dies, sparks on a
## critical hit. One MultiMesh (one draw call) for all of them, simulated on the CPU into a
## preallocated buffer (no allocations per frame).

const MAX := 384
const STRIDE := 16              # floats per instance: 12 transform + 4 colour

var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _col := PackedColorArray()
var _life := PackedFloat32Array()
var _age := PackedFloat32Array()
var _size := PackedFloat32Array()
var _grav := PackedFloat32Array()
var _land := PackedByteArray()  # 1 = comes to rest on the block below (spent gun casings)
var _n := 0
## set by the mob manager; only needed for particles that land
var world: Node
var _buf := PackedFloat32Array()

func _init() -> void:
	_pos.resize(MAX); _vel.resize(MAX); _col.resize(MAX)
	_life.resize(MAX); _age.resize(MAX); _size.resize(MAX); _grav.resize(MAX); _land.resize(MAX)
	_buf.resize(MAX * STRIDE)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	multimesh = mm
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
void vertex() {
	// face the camera; the instance basis only carries the size
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	ALBEDO = COLOR.rgb;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))

func add(p: Vector3, v: Vector3, c: Color, life: float, size: float, grav: float, land := false) -> void:
	if _n >= MAX:
		return
	_pos[_n] = p; _vel[_n] = v; _col[_n] = c
	_life[_n] = life; _age[_n] = 0.0; _size[_n] = size; _grav[_n] = grav
	_land[_n] = 1 if land else 0
	_n += 1

## a spent brass casing flicked out to the right of the gun (right = the player's right-hand side)
func casing(p: Vector3, right: Vector3, shade := 1.0) -> void:
	add(p, right * (2.2 + randf() * 0.6) + Vector3(0, 2.3 + randf() * 0.5, 0),
		Color(0.8 * shade, 0.6 * shade, 0.22 * shade), 0.9, 0.035, 14.0, true)

## a small grey puff at the muzzle, drifting forward and up
func muzzle_smoke(p: Vector3, d: Vector3, shade := 1.0) -> void:
	for i in Settings.scaled_count(2, Settings.particle_density()):   # 8e
		var g := (0.48 + randf() * 0.12) * shade
		add(p + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.08,
			Vector3(d.x, 0.6, d.z), Color(g, g, g), 0.7, 0.08, -0.5)

## one flame licking up from a burning creature
func fire(p: Vector3) -> void:
	add(p, Vector3((randf() - 0.5) * 0.4, 0.6 + randf() * 0.6, (randf() - 0.5) * 0.4),
		Color(1.0, 0.45 + randf() * 0.3, 0.1), 0.35 + randf() * 0.2, 0.09 + randf() * 0.06, -3.0)

## a puff of smoke where a creature died (shade 0..1 dims it in the dark)
func poof(centre: Vector3, half: Vector3, base: Color, shade: float, count := 12) -> void:
	for i in Settings.scaled_count(count, Settings.particle_density()):   # 8e
		var o := Vector3((randf() - 0.5) * 2.0 * half.x, randf() * half.y * 2.0, (randf() - 0.5) * 2.0 * half.z)
		var g := 0.75 + randf() * 0.25
		add(centre + o, Vector3((randf() - 0.5) * 1.2, 0.6 + randf() * 0.9, (randf() - 0.5) * 1.2),
			Color(base.r * g * shade, base.g * g * shade, base.b * g * shade), 0.6 + randf() * 0.4, 0.1 + randf() * 0.08, -1.0)

## sparks from a critical hit
func sparks(p: Vector3, count := 8) -> void:
	for i in Settings.scaled_count(count, Settings.particle_density()):   # 8e
		add(p, Vector3((randf() - 0.5) * 4.0, 1.0 + randf() * 2.5, (randf() - 0.5) * 4.0),
			Color(1.0, 0.9, 0.5), 0.3 + randf() * 0.2, 0.05 + randf() * 0.03, 9.0)

func clear() -> void:
	_n = 0
	multimesh.visible_instance_count = 0

func _process(dt: float) -> void:
	if _n == 0 and multimesh.visible_instance_count == 0:
		return
	var i := 0
	while i < _n:
		_age[i] += dt
		if _age[i] >= _life[i]:
			_n -= 1
			_pos[i] = _pos[_n]; _vel[i] = _vel[_n]; _col[i] = _col[_n]
			_life[i] = _life[_n]; _age[i] = _age[_n]; _size[i] = _size[_n]; _grav[i] = _grav[_n]
			_land[i] = _land[_n]
			continue
		var v := _vel[i]
		v.y -= _grav[i] * dt
		v *= 1.0 - minf(1.0, dt * 1.5)
		var p := _pos[i] + v * dt
		# casings come to rest on the block below instead of sinking through the floor
		if _land[i] == 1 and v.y < 0.0 and world != null:
			var h := _size[i] * 0.5
			if world.is_solid(floori(p.x), floori(p.y - h), floori(p.z)):
				p.y = floorf(p.y - h) + 1.0 + h
				v = Vector3(v.x * 0.3, 0.0, v.z * 0.3)
		_vel[i] = v
		_pos[i] = p
		i += 1
	for k in _n:
		var o := k * STRIDE
		var s := _size[k] * (1.0 - 0.6 * _age[k] / _life[k])
		var p := _pos[k]
		var c := _col[k]
		# row-major 3×4 transform: basis = scale s, origin = p
		_buf[o] = s; _buf[o + 1] = 0.0; _buf[o + 2] = 0.0; _buf[o + 3] = p.x
		_buf[o + 4] = 0.0; _buf[o + 5] = s; _buf[o + 6] = 0.0; _buf[o + 7] = p.y
		_buf[o + 8] = 0.0; _buf[o + 9] = 0.0; _buf[o + 10] = s; _buf[o + 11] = p.z
		_buf[o + 12] = c.r; _buf[o + 13] = c.g; _buf[o + 14] = c.b; _buf[o + 15] = 1.0
	multimesh.buffer = _buf
	multimesh.visible_instance_count = _n
