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

## A GDScript copy of sun_pass_light: the sun pass plus the base pass must give what the base pass alone gives
## with the sun in it, from bright noon down to moonlight (a plain pow 2.2 was far too dark in the dark).
func _l2s(c: float) -> float:
	return maxf(1.055 * pow(maxf(c, 0.0), 0.416666667) - 0.055, 0.0)
func _s2l(c: float) -> float:
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878)
func _undo(v: float) -> float:
	return pow((maxf(v, 0.0) + 0.055) / 1.055, 2.4) if v > 1e-7 else 0.0
func _curve(x: float) -> float:
	return pow(maxf(x, 0.0), 1.0 / 2.2)

func test_sun_pass_light_matches_the_base_pass() -> String:
	for c in [[0.5, 0.5, 0.7], [0.5, 0.03, 0.34], [0.3, 0.03, 0.12], [0.5, 0.05, 0.02], [0.4, 0.01, 0.01], [0.6, 0.2, 0.0]]:
		var alb_srgb: float = c[0]
		var glow: float = c[1]
		var s: float = c[2]
		var a := _s2l(alb_srgb)
		var d := _curve(glow + s) - _curve(glow)
		var e := _s2l(alb_srgb * _curve(glow))               # what the engine makes of block_glow's emission
		var target := _l2s(a * d + e)                          # sun in the base pass
		var e2 := _s2l(_l2s(a) * _curve(glow))                 # sun_pass_light's estimate of e
		var big_d := _undo(_l2s(a * d + e2) - _l2s(e2)) / maxf(a, 1e-4)
		var got := _l2s(e) + _l2s(a * big_d)                   # base pass without the sun + the sun pass
		if absf(got - target) * 255.0 > 1.0:
			return "albedo %.2f glow %.2f sun %.2f: %.1f, base pass gives %.1f (of 255)" % [alb_srgb, glow, s, got * 255.0, target * 255.0]
	var src := FileAccess.get_file_as_string("res://world/terrain_common.gdshaderinc")
	if src.find("sun_pass_light(d, glow, albedo)") < 0: return "sun_add doesn't use sun_pass_light"
	if FileAccess.get_file_as_string("res://entities/mob.gdshader").find("sun_pass_light(s, g, ALBEDO)") < 0:
		return "mob.gdshader doesn't use sun_pass_light"
	return ""

func test_main_sets_it_with_the_shadows_setting() -> String:
	var src := FileAccess.get_file_as_string("res://main.gd")
	var at := src.find("\"shadows\":")
	var set_at := src.find("global_shader_parameter_set(\"sun_additive\", Settings.opengl_srgb and v != \"off\")")
	if at < 0 or set_at < 0: return "main.gd doesn't set sun_additive from the shadows setting"
	if set_at < at or set_at > src.find("world.set_lite(v == \"off\")"):
		return "sun_additive is set outside the shadows setting's branch"
	return ""
