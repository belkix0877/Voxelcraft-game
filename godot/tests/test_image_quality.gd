extends RefCounted
## 8a sharpening below 100% render scale, and 8c anti-aliasing choices. Both default off, so the picture is
## unchanged until the player picks them.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_defaults_off() -> String:
	if Settings.DEFAULTS.sharpen != false: return "sharpen is on by default"
	if Settings.DEFAULTS.anti_aliasing != "off": return "anti-aliasing is %s by default" % Settings.DEFAULTS.anti_aliasing
	for p in Settings.PRESETS:
		if Settings.PRESETS[p].has("sharpen") or Settings.PRESETS[p].has("anti_aliasing"):
			return "preset %s sets sharpen or anti-aliasing (they stay off until the player picks)" % p
	return ""

func test_aa_choices_follow_the_renderer() -> String:
	var gl: Array = Settings.aa_choices(true).map(func(c): return c[0])
	var fp: Array = Settings.aa_choices(false).map(func(c): return c[0])
	if gl != ["off", "msaa2", "msaa4"]: return "OpenGL offers %s" % [gl]
	if fp != ["off", "msaa2", "msaa4", "fxaa"]: return "Forward+ offers %s (TAA smears waving plants, so it's left out)" % [fp]
	if Settings.effective_aa("taa", true) != "off": return "TAA saved on Vulkan isn't Off on OpenGL"
	if Settings.effective_aa("fxaa", true) != "off": return "FXAA isn't Off on OpenGL"
	if Settings.effective_aa("msaa4", true) != "msaa4": return "MSAA 4x was dropped on OpenGL"
	if Settings.effective_aa("taa", false) != "off": return "a saved TAA isn't Off on Forward+"
	if Settings.effective_aa("fxaa", false) != "fxaa": return "FXAA was dropped on Forward+"
	if Settings.effective_aa("nonsense", false) != "off": return "an unknown value isn't Off"
	return ""

func test_sharpen_strength_follows_the_scale() -> String:
	for pair in [[1.0, 0.0], [0.9, 0.2], [0.8, 0.4], [0.5, 1.0], [0.25, 1.0]]:
		var got := SharpenLayer.strength_for(pair[0])
		if absf(got - pair[1]) > 1e-4: return "scale %s: strength %s, expected %s" % [pair[0], got, pair[1]]
	return ""

func test_sharpen_layer_only_when_needed() -> String:
	var l := SharpenLayer.new()
	tree.root.add_child(l)
	var err := ""
	var hud := UIRoot.new()   # only its layer is read; it isn't added to the tree
	if l.layer >= hud.layer: err = "the sharpen layer (%d) isn't under the HUD (%d), so it would sharpen menus" % [l.layer, hud.layer]
	hud.free()
	if err == "":
		l.update(false, 0.5)
		if l.visible: err = "drawn with the setting off"
	if err == "":
		l.update(true, 1.0)
		if l.visible: err = "drawn at 100% scale (nothing to sharpen, and it would cost a full-screen pass)"
	if err == "":
		l.update(true, 0.8)
		if not l.visible: err = "not drawn at 80% with the setting on"
		elif absf(l.strength() - 0.4) > 1e-4: err = "strength %s at 80%%, expected 0.4" % l.strength()
	if err == "":
		l.update(true, 1.0)
		if l.visible: err = "still drawn after going back to 100%"
	if err == "" and not (load("res://world/sharpen.gdshader") is Shader): err = "sharpen.gdshader didn't load"
	l.queue_free()
	await tree.process_frame
	return err

## the alpha-to-coverage cut-out shaders (used only while MSAA is on) match their originals line for line,
## apart from the render mode and the alpha lines, so a later change to one shows up here until both match
func test_a2c_shaders_match_the_originals() -> String:
	for pair in VoxelWorld.A2C_SHADERS.keys().map(func(k): return [k, VoxelWorld.A2C_SHADERS[k]]):
		var a := _code_lines(pair[0])
		var b := _code_lines(pair[1])
		if not (load(pair[1]) is Shader): return "%s didn't load" % pair[1]
		var only_b := b.filter(func(x): return not a.has(x))
		var only_a := a.filter(func(x): return not b.has(x))
		var allowed_b := func(x: String) -> bool:
			return x.begins_with("render_mode") or x.begins_with("ALPHA") or x.begins_with("uniform sampler2D atlas_cover")
		for x in only_b:
			if not allowed_b.call(x): return "%s has a line its original doesn't: %s" % [pair[1], x]
		for x in only_a:
			if not (x.begins_with("render_mode") or x.begins_with("ALPHA")): return "%s is missing: %s" % [pair[1], x]
		if not String("\n".join(b)).contains("alpha_to_coverage"): return "%s has no alpha-to-coverage" % pair[1]
	return ""

func _code_lines(path: String) -> Array:
	var out := []
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var t := line.strip_edges()
		var c := t.find("//")
		if c >= 0: t = t.substr(0, c).strip_edges()
		if t != "": out.append(t)
	return out

## MSAA on swaps the cut-out materials (near and far) to the alpha-to-coverage shaders and back, also across
## the shadows-off (lite) swap; MSAA off leaves today's shaders
func test_alpha_coverage_swaps_cutout_shaders() -> String:
	var world := VoxelWorld.new(1)
	tree.root.add_child(world)
	var err := _expect_cutouts(world, "res://world/terrain_cutout.gdshader", "res://world/terrain_cutout_lite.gdshader", "default")
	if err == "":
		world.set_alpha_coverage(true)
		err = _expect_cutouts(world, "res://world/terrain_cutout_a2c.gdshader", "res://world/terrain_cutout_lite_a2c.gdshader", "MSAA on")
		if err == "" and (world._materials[1] as ShaderMaterial).get_shader_parameter("atlas_cover") == null:
			err = "MSAA on: the cut-out material has no coverage atlas"
	if err == "":
		world.set_lite(true)
		err = _expect_cutouts(world, "res://world/terrain_cutout_lite_a2c.gdshader", "res://world/terrain_cutout_lite_a2c.gdshader", "MSAA on, shadows off")
		world.set_lite(false)
	if err == "":
		world.set_alpha_coverage(false)
		err = _expect_cutouts(world, "res://world/terrain_cutout.gdshader", "res://world/terrain_cutout_lite.gdshader", "MSAA off again")
	if err == "" and (world._materials[0] as ShaderMaterial).shader.resource_path != "res://world/terrain.gdshader":
		err = "the solid terrain shader changed"
	world.queue_free()
	await tree.process_frame
	if err == "":
		world = VoxelWorld.new(1)
		world.alpha_coverage = true
		tree.root.add_child(world)
		err = _expect_cutouts(world, "res://world/terrain_cutout_a2c.gdshader", "res://world/terrain_cutout_lite_a2c.gdshader", "set before _ready")
		world.queue_free()
		await tree.process_frame
	return err

func _expect_cutouts(world: VoxelWorld, near: String, far: String, when: String) -> String:
	var n: String = (world._materials[1] as ShaderMaterial).shader.resource_path
	var f: String = (world._materials[VoxelWorld.FAR_LITE + 1] as ShaderMaterial).shader.resource_path
	if n != near: return "%s: near cut-outs use %s, expected %s" % [when, n, near]
	if f != far: return "%s: far cut-outs use %s, expected %s" % [when, f, far]
	return ""
