class_name ContactShade
extends MeshInstance3D
## Contact shading (Settings "ssao"): world/contact.gdshader over the land. The engine's own ambient occlusion darkens only
## the light it adds itself, and this game's blocks light themselves, so it showed nothing; this one does.

func _init() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://world/contact.gdshader")
	m.render_priority = -10           # before the water and everything else you can see through
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0       # it's always before the eye
