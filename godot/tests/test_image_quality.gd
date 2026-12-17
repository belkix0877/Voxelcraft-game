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
	if fp != ["off", "msaa2", "msaa4", "fxaa", "taa"]: return "Forward+ offers %s" % [fp]
	if Settings.effective_aa("taa", true) != "off": return "TAA saved on Vulkan isn't Off on OpenGL"
	if Settings.effective_aa("fxaa", true) != "off": return "FXAA isn't Off on OpenGL"
	if Settings.effective_aa("msaa4", true) != "msaa4": return "MSAA 4x was dropped on OpenGL"
	if Settings.effective_aa("taa", false) != "taa": return "TAA was dropped on Forward+"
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
	if l.layer >= 10: err = "the sharpen layer (%d) isn't under the HUD (10)" % l.layer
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
