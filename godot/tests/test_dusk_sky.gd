extends RefCounted
## Dawn and dusk: the sky's horizon glow, the clouds' warm side and the fog's sun scatter all follow
## Weather.dusk_glow, which is 0 at noon and at night, so those look exactly as before.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_dusk_glow_curve() -> String:
	for h in [0.35, 0.5, 1.0, -0.25, -0.5, -1.0]:
		if Weather.dusk_glow(h) != 0.0: return "glow %.3f at h %.2f (noon and night must be untouched)" % [Weather.dusk_glow(h), h]
	if Weather.dusk_glow(0.03) < 0.9: return "glow at sunset (h 0.03) is only %.2f" % Weather.dusk_glow(0.03)
	if Weather.dusk_glow(-0.05) <= 0.0: return "no glow just after the sun sets"
	return ""

func test_sky_uses_the_same_curve() -> String:
	var sky := FileAccess.get_file_as_string("res://world/sky.gdshader")
	if sky.find("smoothstep(-0.2, -0.02, sun_dir.y) * (1.0 - smoothstep(0.06, 0.32, sun_dir.y))") < 0:
		return "sky.gdshader's glow curve no longer matches Weather.dusk_glow"
	var main := FileAccess.get_file_as_string("res://main.gd")
	if main.find("e.fog_sun_scatter =") < 0: return "main.gd doesn't set the fog's sun scatter"
	return ""

## colours written in shader text are linear on Vulkan/DirectX (the player's renderer) but sRGB-ish on OpenGL: the dusk
## colours go through srgb() in the sky and come from code (source_color) for the clouds, or dusk turns pale on Forward+
func test_dusk_colours_right_on_every_renderer() -> String:
	var sky := FileAccess.get_file_as_string("res://world/sky.gdshader")
	if sky.find("col += srgb(warm)") < 0 or sky.find("srgb(vec3(0.85, 0.55, 0.65))") < 0: return "the sky's dusk colours aren't converted with srgb()"
	var w := FileAccess.get_file_as_string("res://world/weather.gd")
	if w.find("uniform vec3 warm_col : source_color") < 0 or w.find("mix(tint, warm_col, warm") < 0: return "the clouds' dusk colour is a literal again"
	if w.find('set_shader_parameter("warm_col"') < 0: return "the clouds' dusk colour is never set from code"
	return ""
