extends RefCounted
## OpenGL (Compatibility) draws a shadow-casting sun in a pass of its own that converts its light to sRGB itself
## and adds it on top, so the shaders' OpenGL sun term must be linearised there (global "sun_additive"), or
## shadowed sides glow (seen at sunset with shadows on). See terrain_common.gdshaderinc's sun_add.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_sun_additive_is_a_declared_global() -> String:
	if not ProjectSettings.has_setting("shader_globals/sun_additive"):
		return "project.godot doesn't declare the sun_additive shader global"
	var g: Variant = ProjectSettings.get_setting("shader_globals/sun_additive")
	if typeof(g) != TYPE_DICTIONARY or g.get("type") != "bool" or g.get("value") != false:
		return "sun_additive should be a bool global, false by default (got %s)" % [g]
	return ""

func test_shaders_use_it() -> String:
	for p in ["res://world/terrain_common.gdshaderinc", "res://entities/mob.gdshader"]:
		var src := FileAccess.get_file_as_string(p)
		if src.find("global uniform bool sun_additive;") < 0: return "%s doesn't declare sun_additive" % p
		if src.find("sun_additive") == src.rfind("sun_additive"): return "%s declares sun_additive but never uses it" % p
	return ""

func test_only_the_sun_is_linearised() -> String:
	# the muzzle flash and bolt (omni lights, no shadows) stay in the base pass, so the flag needs LIGHT_IS_DIRECTIONAL
	var common := FileAccess.get_file_as_string("res://world/terrain_common.gdshaderinc")
	if common.find("(sun_additive && directional)") < 0: return "sun_add doesn't check the light is directional"
	for p in ["res://world/terrain.gdshader", "res://world/terrain_cutout.gdshader", "res://world/terrain_cutout_a2c.gdshader",
			"res://world/water_common.gdshaderinc"]:
		if FileAccess.get_file_as_string(p).find("LIGHT_IS_DIRECTIONAL") < 0: return "%s doesn't pass LIGHT_IS_DIRECTIONAL" % p
	if FileAccess.get_file_as_string("res://entities/mob.gdshader").find("sun_additive && LIGHT_IS_DIRECTIONAL") < 0:
		return "mob.gdshader linearises the flash and bolt too"
	return ""

func test_main_sets_it_with_the_shadows_setting() -> String:
	var src := FileAccess.get_file_as_string("res://main.gd")
	var at := src.find("\"shadows\":")
	var set_at := src.find("global_shader_parameter_set(\"sun_additive\", Settings.opengl_srgb and v != \"off\")")
	if at < 0 or set_at < 0: return "main.gd doesn't set sun_additive from the shadows setting"
	if set_at < at or set_at > src.find("world.set_lite(v == \"off\")"):
		return "sun_additive is set outside the shadows setting's branch"
	return ""
