class_name Campfire
extends Node3D
## A small fire on the ground: a ring of stones, crossed logs, flames, sparks and a light that moves on the land round it.
## Its middle, at ground height, is its position.

const WARM := Color(1.0, 0.56, 0.22)
var light := OmniLight3D.new()
var _t := randf() * 50.0

func _init() -> void:
	name = "Campfire"
	var stone := _matt(Color(0.36, 0.35, 0.35))
	var wood := _matt(Color(0.21, 0.13, 0.08))
	var coal := StandardMaterial3D.new()
	coal.albedo_color = Color(0.10, 0.05, 0.04)
	coal.emission_enabled = true
	coal.emission = Color(1.0, 0.25, 0.05)
	coal.emission_energy_multiplier = 0.9
	for i in 9:
		var a := TAU * i / 9.0
		var s := 0.15 + 0.05 * float((i * 5) % 3)
		_box(Vector3(s * 1.2, s, s), stone, Vector3(cos(a) * 0.52, s * 0.4, sin(a) * 0.52), Vector3(0.1 * i, -a + 0.3, 0.07 * i))
	for i in 4:
		var a := PI * i / 4.0 + 0.3
		_box(Vector3(0.13, 0.13, 0.78), wood, Vector3(0, 0.12 + 0.045 * i, 0), Vector3(0.22 * (1 if i % 2 == 0 else -1), a, 0.0))
	_box(Vector3(0.42, 0.06, 0.42), coal, Vector3(0, 0.05, 0), Vector3(0, 0.6, 0))
	var card := QuadMesh.new()
	card.size = Vector2(1.0, 1.0)
	card.center_offset = Vector3(0, 0.5, 0)
	for i in 3:
		var m := MeshInstance3D.new()
		m.mesh = card
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://world/flame.gdshader")
		sm.set_shader_parameter("seed", 3.7 * i + 1.3)
		sm.set_shader_parameter("strength", [1.0, 0.8, 0.8][i])
		m.material_override = sm
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = [Vector3(0, 0.1, 0), Vector3(0.14, 0.08, 0.10), Vector3(-0.15, 0.08, -0.06)][i]
		m.scale = Vector3.ONE * float([1.15, 0.75, 0.68][i])
		add_child(m)
	add_child(_sparks())
	light.light_color = WARM
	light.omni_range = 9.0
	light.omni_attenuation = 1.3
	light.shadow_enabled = false
	light.position = Vector3(0, 0.9, 0)
	add_child(light)

static func _matt(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.metallic_specular = 0.1
	return m

func _box(size: Vector3, mat: Material, at: Vector3, turn: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	var m := MeshInstance3D.new()
	m.mesh = b
	m.material_override = mat
	m.position = at
	m.rotation = turn
	add_child(m)

func _sparks() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 2.2
	p.preprocess = 2.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.18
	p.position = Vector3(0, 0.35, 0)
	p.direction = Vector3.UP
	p.spread = 16.0
	p.gravity = Vector3(0.25, 0.5, 0.12)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.3
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1)); fade.add_point(Vector2(0.6, 0.7)); fade.add_point(Vector2(1, 0))
	p.scale_amount_curve = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.62, 0.22)
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func _process(dt: float) -> void:
	_t += dt
	var flicker := sin(_t * 9.1) * 0.10 + sin(_t * 14.7 + 1.0) * 0.07 + sin(_t * 3.3) * 0.08
	# by day a fire hardly lights the land; at dusk and in the night it carries
	light.light_energy = (1.0 + flicker) * lerpf(2.6, 0.5, Game.daylight)
	light.position = Vector3(sin(_t * 7.0) * 0.05, 0.9 + sin(_t * 5.3) * 0.05, cos(_t * 6.1) * 0.05)
