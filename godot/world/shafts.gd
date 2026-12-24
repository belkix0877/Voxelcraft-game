class_name LightShafts
extends MeshInstance3D
## Shafts of sunlight between the trees (Settings "light_shafts", High and above): world/shafts.gdshader over the picture.
## main.gd tells it every frame how high the sun stands; at night, in rain and under water it isn't drawn at all.

var on := false

func _init() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://world/shafts.gdshader")
	m.render_priority = 5             # over water and portals
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0       # it's always before the eye
	visible = false

## h: the sun's height, -1..1 · clear: 1 a clear sky .. 0 rain, under water, no sky
static func strength(h: float, clear: float) -> float:
	# strongest when the light comes in low through the trees
	return smoothstep(-0.04, 0.06, h) * lerpf(0.50, 0.16, smoothstep(0.15, 0.75, h)) * clear * clear

func update(h: float, clear: float, sun: Color) -> void:
	var k := strength(h, clear) if on else 0.0
	visible = k > 0.005
	if visible:
		var c := sun.srgb_to_linear()
		(material_override as ShaderMaterial).set_shader_parameter("shine", Vector3(c.r, c.g, c.b) * k)
