extends RefCounted
## What High and above add (Settings "surfaces", "light_shafts"): the detailed ground, wet ground that dries slowly, and
## shafts of sun. Medium and Low must never load any of it.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_only_strong_presets_have_it() -> String:
	for p in Settings.PRESETS:
		var strong: bool = not p in ["low", "medium"]
		if (Settings.PRESETS[p].surfaces != "flat") != strong: return "%s has %s ground" % [p, Settings.PRESETS[p].surfaces]
		if bool(Settings.PRESETS[p].light_shafts) != strong: return "%s: light shafts %s" % [p, Settings.PRESETS[p].light_shafts]
	if Settings.DEFAULTS.surfaces != "flat" or Settings.DEFAULTS.light_shafts: return "on by default"
	return ""

func test_the_ground_swaps_its_shader() -> String:
	const PLAIN := "res://world/terrain.gdshader"
	const LITE := "res://world/terrain_lite.gdshader"
	var w := VoxelWorld.new(1)
	w.surfaces = "rich"
	tree.root.add_child(w)
	var m := w._materials[0] as ShaderMaterial
	var err := ""
	if m.shader.resource_path != VoxelWorld.RICH_SHADER: err = "set before _ready: the ground uses %s" % m.shader.resource_path
	elif m.get_shader_parameter("atlas_smooth") == null: err = "the detailed ground has no texture to read its grain from"
	if err == "":
		w.set_lite(true)
		if m.shader.resource_path != LITE: err = "shadows off: the ground uses %s" % m.shader.resource_path
		w.set_lite(false)
		if m.shader.resource_path != VoxelWorld.RICH_SHADER: err = "shadows on again: %s" % m.shader.resource_path
		w.set_surfaces("real")
		if m.shader.resource_path != VoxelWorld.REAL_SHADER: err = "Realistic: %s" % m.shader.resource_path
		w.set_wet(1.0)
		if m.next_pass == null: err = "no mirror in Realistic's puddles"
		w.set_wet(0.0)
		if m.next_pass != null: err = "dry, and the ground is still drawn twice"
		w.set_wet(1.0)
		w.set_surfaces("flat")
		if m.next_pass != null: err = "plain ground is drawn twice"
		if m.shader.resource_path != PLAIN: err = "switched off: %s" % m.shader.resource_path
	w.free()
	return err

func test_shafts_need_a_clear_low_sun() -> String:
	if LightShafts.strength(-0.3, 1.0) > 0.0: return "shafts at night"
	if LightShafts.strength(0.2, 0.0) > 0.0: return "shafts in rain"
	if LightShafts.strength(0.12, 1.0) <= LightShafts.strength(0.9, 1.0): return "noon has stronger shafts than morning"
	var s := LightShafts.new()
	s.update(0.12, 1.0, Color.WHITE)
	var err := "drawn while the setting is off" if s.visible else ""
	s.on = true
	s.update(0.12, 1.0, Color.WHITE)
	if not s.visible: err = "not drawn on a clear morning"
	s.update(-0.5, 1.0, Color.WHITE)
	if s.visible: err = "still drawn at night"
	s.free()
	return err
