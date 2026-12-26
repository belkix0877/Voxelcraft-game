extends RefCounted
## 9b water quality: Classic (the original water, the default), Reflective (the sky's colours with a Fresnel
## falloff, every renderer) and Mirror (also screen-space reflections of the world, Forward+ only).

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

const CLASSIC := "res://world/water.gdshader"
const SSR := "res://world/water_ssr.gdshader"

func test_water_defaults_classic() -> String:
	if Settings.DEFAULTS.water_quality != "classic": return "water quality is %s by default" % Settings.DEFAULTS.water_quality
	for p in Settings.PRESETS:      # tracing what's on screen is for stronger graphics only
		var want := "classic" if p in ["low", "medium"] else "mirror"
		if Settings.PRESETS[p].water_quality != want: return "preset %s has %s water" % [p, Settings.PRESETS[p].water_quality]
	var world := VoxelWorld.new(1)
	tree.root.add_child(world)
	var m := world._materials[2] as ShaderMaterial
	var err := ""
	if m.shader.resource_path != CLASSIC: err = "a new world's water uses %s" % m.shader.resource_path
	elif m.get_shader_parameter("reflect_mode") != null: err = "classic water had reflect_mode set"
	elif m.get_shader_parameter("sky_top") != null: err = "classic water had the sky colours set"
	if err == "":
		# (with natural light the water always mirrors the sky; only the classic light keeps the classic water as it was)
		var light: String = Settings.get_value("lighting")
		Settings.values.lighting = "classic"
		world.set_sky_colors(Color(0.1, 0.2, 0.3), Color(0.4, 0.5, 0.6))
		Settings.values.lighting = light
		if m.get_shader_parameter("sky_top") != null: err = "the sky colours reached classic water"
	world.queue_free()
	await tree.process_frame
	return err

func test_water_choices_follow_the_renderer() -> String:
	var gl := Settings.water_choices(true).map(func(c): return c[0])
	var fp := Settings.water_choices(false).map(func(c): return c[0])
	if gl != ["classic", "reflective"]: return "OpenGL offers %s" % [gl]
	if fp != ["classic", "reflective", "mirror"]: return "Forward+ offers %s" % [fp]
	var cases := [["classic", false, 0], ["reflective", false, 1], ["mirror", false, 2],
		["classic", true, 0], ["reflective", true, 1], ["mirror", true, 1], ["nonsense", false, 0]]
	for c in cases:
		var got := VoxelWorld.water_mode(c[0], c[1])
		if got != c[2]: return "water_mode(%s, compat %s) = %d, expected %d" % [c[0], c[1], got, c[2]]
	return ""

func test_water_quality_swaps_the_water_shader() -> String:
	var world := VoxelWorld.new(1)
	tree.root.add_child(world)
	var m := world._materials[2] as ShaderMaterial
	var err := ""
	world.set_sky_colors(Color(0.1, 0.2, 0.3), Color(0.4, 0.5, 0.6))
	for step in [["reflective", false, CLASSIC, 1], ["mirror", false, SSR, 2], ["mirror", true, CLASSIC, 1],
			["mirror", false, SSR, 2], ["classic", false, CLASSIC, 0]]:
		world.set_water_quality(step[0], step[1])
		var when := "%s (compat %s)" % [step[0], step[1]]
		if m.shader.resource_path != step[2]: err = "%s: water uses %s" % [when, m.shader.resource_path]
		elif m.get_shader_parameter("reflect_mode") != step[3]: err = "%s: reflect_mode %s" % [when, m.get_shader_parameter("reflect_mode")]
		elif step[3] > 0 and m.get_shader_parameter("sky_top") != Color(0.1, 0.2, 0.3): err = "%s: the sky colour set earlier didn't reach the water" % when
		if err != "": break
	if err == "" and m.get_shader_parameter("atlas") == null: err = "the water lost its atlas across the swaps"
	if err == "" and world._materials[2].render_priority != 1: err = "the water's draw order changed"
	if err == "" and (world._materials[0] as ShaderMaterial).shader.resource_path != "res://world/terrain.gdshader":
		err = "the solid terrain shader changed"
	world.queue_free()
	await tree.process_frame
	if err == "":
		world = VoxelWorld.new(1)
		world.water_quality = "mirror"
		tree.root.add_child(world)
		m = world._materials[2] as ShaderMaterial
		if m.shader.resource_path != SSR or m.get_shader_parameter("reflect_mode") != 2: err = "mirror set before _ready wasn't applied"
		world.queue_free()
		await tree.process_frame
	return err

## both water shaders are the same water: same render mode, same body (water_common.gdshaderinc)
func test_water_shaders_stay_in_step() -> String:
	var a := FileAccess.get_file_as_string(CLASSIC)
	var b := FileAccess.get_file_as_string(SSR)
	var mode := RegEx.create_from_string("render_mode[^;]*;")
	var ma := mode.search(a)
	var mb := mode.search(b)
	if ma == null or mb == null: return "a water shader has no render_mode"
	if ma.get_string() != mb.get_string(): return "the two water shaders' render modes differ"
	var inc := "#include \"res://world/water_common.gdshaderinc\""
	if not a.contains(inc) or not b.contains(inc): return "a water shader doesn't include water_common"
	if a.contains("WATER_SSR"): return "water.gdshader turns on the screen-space reflections"
	if not b.contains("#define WATER_SSR"): return "water_ssr.gdshader doesn't define WATER_SSR"
	if b.find("#define WATER_SSR") > b.find(inc): return "WATER_SSR is defined after the include"
	return ""
