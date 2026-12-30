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

## drawn coarser by render scale or dynamic resolution: the edges are smoothed, whatever the Sharpen setting says; not at 100%,
## not for the screen's own density, and not where the processor does the drawing
func test_a_coarse_picture_is_mended() -> String:
	var l := SharpenLayer.new()
	l.update(false, 0.7, true)
	var got := l.coarse()
	l.update(false, 1.0, true)
	var whole := l.coarse()
	l.update(false, 0.5, false)
	var dense := l.coarse()
	l.free()
	if absf(got - 1.0 / 0.7) > 1e-4: return "at 70%% a drawn pixel is %s of the window's" % got
	if whole != 0.0 or dense != 0.0: return "a picture nobody made coarser is smoothed"
	if Settings.PRESETS.medium.render_scale != 1.0: return "Medium isn't drawn whole"
	if Settings.can_mend("llvmpipe (LLVM 17.0.6, 256 bits)", "Mesa") or not Settings.can_mend("Mesa Intel(R) UHD Graphics 620", "Intel"): return "the wrong computers do it"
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

## 8d: the colour look and shadow softness default to today's picture and shadows
func test_8d_defaults_keep_todays_look() -> String:
	if Settings.DEFAULTS.color_look != "classic": return "the colour look is %s by default" % Settings.DEFAULTS.color_look
	if Settings.DEFAULTS.shadow_softness != "normal": return "shadow softness is %s by default" % Settings.DEFAULTS.shadow_softness
	for p in Settings.PRESETS:
		if Settings.PRESETS[p].has("color_look") or Settings.PRESETS[p].has("shadow_softness"):
			return "preset %s sets the colour look or shadow softness" % p
	var classic: Dictionary = SharpenLayer.LOOKS.classic
	if classic.saturation != 1.0 or classic.contrast != 1.0 or classic.tint_shadow != Vector3.ONE or classic.tint_high != Vector3.ONE:
		return "Classic changes the colour"
	return ""

## each look sets its values on the pass and turns it on; Classic with nothing to sharpen turns it off; the
## tints keep the overall brightness (luminance within 3%), so a look changes colour, not exposure
func test_color_looks() -> String:
	var l := SharpenLayer.new()
	tree.root.add_child(l)
	var err := ""
	var mat := (l.get_child(0) as ColorRect).material as ShaderMaterial
	if l.visible or l.look() != "classic": err = "a new pass isn't Classic and hidden"
	for name in SharpenLayer.LOOKS:
		if err != "": break
		l.set_look(name)
		var want: Dictionary = SharpenLayer.LOOKS[name]
		for k in want:
			if mat.get_shader_parameter(k) != want[k]: err = "%s: %s is %s, expected %s" % [name, k, mat.get_shader_parameter(k), want[k]]
		if err == "" and l.visible != (name != "classic"): err = "%s: the pass is %s" % [name, "drawn" if l.visible else "hidden"]
		for t in ["tint_shadow", "tint_high"]:
			var v: Vector3 = want[t]
			var lum := v.x * 0.2126 + v.y * 0.7152 + v.z * 0.0722
			if err == "" and absf(lum - 1.0) > 0.03: err = "%s: %s changes brightness by %d%%" % [name, t, roundi((lum - 1.0) * 100.0)]
	if err == "":
		l.set_look("warm")
		l.update(false, 1.0)
		if not l.visible: err = "a look was hidden by the sharpen setting being off"
		elif l.strength() != 0.0: err = "sharpening at 100% scale"
	if err == "":
		l.update(true, 0.8)
		l.set_look("nonsense")
		if l.look() != "classic": err = "an unknown look isn't Classic"
		elif not l.visible: err = "Classic hid the pass while it still sharpens"
		else:
			l.update(false, 0.8)
			if l.visible: err = "Classic with sharpen off still draws the pass"
	if err == "" and not (load("res://world/sharpen.gdshader") is Shader): err = "sharpen.gdshader didn't load"
	l.queue_free()
	await tree.process_frame
	return err

## Normal softness is exactly today's shadow (the blur _build_sky sets, the project's filter quality)
func test_shadow_softness() -> String:
	var M = load("res://main.gd")
	var base := int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"))
	if M.shadow_blur("normal") != 1.5: return "Normal blur is %s, today's is 1.5" % M.shadow_blur("normal")
	if not (M.shadow_blur("sharp") < 1.5 and M.shadow_blur("soft") > 1.5): return "Sharp and Soft don't bracket Normal"
	if M.shadow_blur("nonsense") != 1.5: return "an unknown softness isn't Normal"
	for compat in [true, false]:
		if M.shadow_filter_quality("normal", compat) != base: return "Normal changes the filter quality"
	if M.shadow_filter_quality("sharp", false) != base: return "Sharp changes the filter quality on Forward+"
	if M.shadow_filter_quality("sharp", true) != RenderingServer.SHADOW_QUALITY_HARD: return "Sharp does nothing on OpenGL, which knows no blur"
	if M.shadow_filter_quality("soft", true) < RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM: return "Soft does nothing on OpenGL, which knows no blur"
	if M.shadow_filter_quality("soft", false) < RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM: return "Soft doesn't raise the filter quality on Forward+"
	if not FileAccess.get_file_as_string("res://main.gd").contains("sun.shadow_blur = 1.5"):
		return "_build_sky no longer sets blur 1.5; update shadow_blur's Normal to match"
	return ""

## 8e: particles and the battery saver default to today's game
func test_8e_defaults_keep_todays_game() -> String:
	if Settings.DEFAULTS.particles != "all": return "particles are %s by default" % Settings.DEFAULTS.particles
	if Settings.DEFAULTS.battery_saver != false: return "the battery saver is on by default"
	for p in Settings.PRESETS:
		if Settings.PRESETS[p].has("particles") or Settings.PRESETS[p].has("battery_saver"):
			return "preset %s sets particles or the battery saver" % p
	if Settings.density_for("all") != 1.0: return "All isn't every particle"
	for n in [1, 2, 8, 12, 14, 520]:
		if Settings.scaled_count(n, 1.0) != n: return "All changes %d particles to %d" % [n, Settings.scaled_count(n, 1.0)]
	return ""

## fewer particles at each step down, never none, and the effects use the setting
func test_particle_density() -> String:
	var dec := Settings.density_for("decreased")
	var mini := Settings.density_for("minimal")
	if not (mini < dec and dec < 1.0): return "Minimal (%s) < Decreased (%s) < All doesn't hold" % [mini, dec]
	if Settings.density_for("nonsense") != 1.0: return "an unknown value isn't All"
	for n in [1, 2, 8, 12, 14, 520]:
		var a := Settings.scaled_count(n, dec)
		var b := Settings.scaled_count(n, mini)
		if b < 1 or a < b or a > n: return "%d particles: Decreased %d, Minimal %d" % [n, a, b]
	if Settings.scaled_count(520, mini) > 140: return "Minimal rain still has %d streaks" % Settings.scaled_count(520, mini)
	var saved = Settings.values.get("particles")
	var fx := MobFx.new()
	var err := ""
	for pair in [["all", 12], ["decreased", 6], ["minimal", 3]]:
		Settings.values["particles"] = pair[0]
		fx.clear()
		fx.poof(Vector3.ZERO, Vector3.ONE, Color.WHITE, 1.0, 12)
		if fx._n != pair[1]: err = "%s: a 12-puff poof made %d" % [pair[0], fx._n]; break
		fx.clear()
		fx.casing(Vector3.ZERO, Vector3.RIGHT)
		if fx._n != 1: err = "%s: a casing was dropped (they stay on every setting)" % pair[0]; break
	Settings.values["particles"] = saved
	fx.free()
	return err

## the battery saver's frame caps
func test_battery_saver_caps() -> String:
	var M = load("res://main.gd")
	var cases := [
		# cap, saver, focused, expected
		[0, false, true, 0], [0, false, false, 0], [144, false, false, 144],
		[0, true, true, 30], [60, true, true, 30], [24, true, true, 24], [0, true, false, 15], [24, true, false, 15],
	]
	for c in cases:
		var got: int = M.frame_cap(c[0], c[1], c[2])
		if got != c[3]: return "cap %d, saver %s, focused %s: %d fps, expected %d" % [c[0], c[1], c[2], got, c[3]]
	# the world keeps its 60 Hz tick in the background: the frames there need no more physics steps than allowed
	var ticks := int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"))
	var steps := int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame"))
	if ceili(float(ticks) / M.frame_cap(0, true, false)) > steps:
		return "at %d fps the %d Hz world needs more than %d steps a frame and would slow down" % [M.frame_cap(0, true, false), ticks, steps]
	# dynamic resolution aims at the capped rate, so it doesn't lower the scale chasing 60
	if M.dyn_res_ceiling(M.frame_cap(0, true, true), false, 60.0) != 30.0: return "dynamic resolution still aims at 60 with the saver on"
	return ""
