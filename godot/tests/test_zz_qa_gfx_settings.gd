extends RefCounted
## QA, 1.0.9 graphics settings (8a sharpen, 8b texture_filter + anisotropy, 8c anti_aliasing):
## 1. in a running world, every value of each, at render scale 1.0 and 0.8, shadows off and low: the setting
##    lands where it should and the world keeps drawing (draw calls > 0 when a real renderer runs; headless:
##    visible chunk meshes with shaders);
## 2. non-default values survive a save and load; the settings override file holds the anisotropy key only
##    when it isn't "off", and a renderer choice and the anisotropy level don't erase each other;
## 3. defaults write no override file and leave the materials, the viewport and the sharpen pass as before.
## Uses a temporary override file (never a real user file) and restores Settings afterwards.

const OVERRIDE_SETTING := "application/config/project_settings_override"
const TMP_OVERRIDE := "user://qa_gfx_override.cfg"
const KEYS := ["texture_filter", "anisotropy", "anti_aliasing", "sharpen", "render_scale", "shadows", "dynamic_resolution"]

var tree: SceneTree
var _saved_values := {}
var _saved_override = null

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func _begin() -> void:
	_saved_values = Settings.values.duplicate(true)
	_saved_override = ProjectSettings.get_setting(OVERRIDE_SETTING, null)
	ProjectSettings.set_setting(OVERRIDE_SETTING, TMP_OVERRIDE)
	_rm_override()

func _end() -> void:
	_rm_override()
	ProjectSettings.set_setting(OVERRIDE_SETTING, _saved_override)
	Settings.values = _saved_values
	Settings.save_settings()

func _rm_override() -> void:
	var p := ProjectSettings.globalize_path(TMP_OVERRIDE)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)

func _override() -> ConfigFile:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(Settings.override_path()):
		cfg.load(Settings.override_path())
	return cfg

func _has_override() -> bool:
	return FileAccess.file_exists(Settings.override_path())

# ── 2. persistence and the override file (no world needed) ──
func test_gfx_settings_persist_and_override_file() -> String:
	_begin()
	var err := _persist()
	_end()
	return err

func _persist() -> String:
	if Settings.override_path() != ProjectSettings.globalize_path(TMP_OVERRIDE): return "override_path() doesn't follow the project setting"
	# defaults write no file
	for k in ["texture_filter", "anisotropy", "anti_aliasing", "sharpen"]:
		Settings.set_value(k, Settings.DEFAULTS[k])
	if _has_override(): return "setting the defaults wrote an override file"
	# non-defaults survive save + load
	var want := {"texture_filter": "balanced", "anisotropy": "8x", "anti_aliasing": "msaa4", "sharpen": true}
	for k in want:
		Settings.set_value(k, want[k])
	Settings.save_settings()
	for k in want:
		Settings.values[k] = Settings.DEFAULTS[k]
	Settings.load_settings()
	for k in want:
		if Settings.get_value(k) != want[k]: return "%s came back as %s, saved %s" % [k, Settings.get_value(k), want[k]]
	# the override holds anisotropy only when it isn't the game's own 4x
	if int(_override().get_value("rendering", Settings.ANISO_KEY, -1)) != Settings.ANISO_LEVELS["8x"]: return "8x not in the override file"
	Settings.set_value("anisotropy", "off")
	if int(_override().get_value("rendering", Settings.ANISO_KEY, -1)) != 0: return "anisotropy off isn't in the override"
	Settings.set_value("anisotropy", "4x")
	if _override().has_section_key("rendering", Settings.ANISO_KEY): return "anisotropy 4x left its key in the override"
	if _has_override(): return "anisotropy 4x with no renderer choice left an override file"
	# a renderer choice and the anisotropy level keep each other
	Settings.set_graphics_api("vulkan")
	Settings.set_value("anisotropy", "16x")
	var cfg := _override()
	if String(cfg.get_value("rendering", "rendering_device/driver", "")) != "vulkan": return "an anisotropy change erased the renderer choice"
	if int(cfg.get_value("rendering", Settings.ANISO_KEY, -1)) != Settings.ANISO_LEVELS["16x"]: return "16x not stored next to the renderer choice"
	Settings.set_graphics_api("opengl")
	cfg = _override()
	if int(cfg.get_value("rendering", Settings.ANISO_KEY, -1)) != Settings.ANISO_LEVELS["16x"]: return "a renderer change erased the anisotropy level"
	if String(cfg.get_value("rendering", "renderer/rendering_method", "")) != "gl_compatibility": return "the OpenGL choice wasn't stored"
	Settings.set_graphics_api("auto")
	cfg = _override()
	if Settings.override_has_renderer(): return "auto left renderer keys"
	if int(cfg.get_value("rendering", Settings.ANISO_KEY, -1)) != Settings.ANISO_LEVELS["16x"]: return "going back to auto erased the anisotropy level"
	Settings.set_value("anisotropy", "4x")
	if _has_override(): return "auto + anisotropy 4x still left an override file"
	return ""

# ── 1 and 3: in a running world ──
func test_gfx_settings_in_a_running_world() -> String:
	_begin()
	for k in ["texture_filter", "anisotropy", "anti_aliasing", "sharpen"]:
		Settings.values[k] = Settings.DEFAULTS[k]
	Settings.values["dynamic_resolution"] = false     # keep the render scale where the test puts it
	Settings.values["render_scale"] = 1.0
	Settings.values["shadows"] = "low"
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA gfx settings", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		err = _defaults_untouched(main)
		if err == "":
			err = await _cycle(main)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	_end()
	await _frames(2)
	return err

## 3: the defaults: smooth textures, plain cut-out shaders, no MSAA/FXAA, no sharpen
func _defaults_untouched(main: Node) -> String:
	var w: VoxelWorld = main.world
	if _has_override(): return "starting a world with default settings wrote an override file"
	for i in VoxelWorld.ATLAS_MATERIALS:
		var m := w._materials[i] as ShaderMaterial
		if _filter(m) != 2: return "material %d isn't smooth by default" % i
		if m.get_shader_parameter("atlas_smooth") == null: return "material %d has no smooth atlas by default" % i
	if w.alpha_coverage: return "alpha-to-coverage shaders on by default"
	for i in 2:
		var path: String = (w._materials[i] as ShaderMaterial).shader.resource_path
		if path.contains("a2c"): return "material %d uses %s by default" % [i, path]
	var vp: Viewport = main.get_viewport()
	if vp.msaa_3d != Viewport.MSAA_DISABLED: return "MSAA on by default"
	if vp.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED: return "FXAA on by default"
	if main.sharpen.visible: return "the sharpen pass draws by default"
	return ""

## a material's texture_filter uniform; never set = the shader's default, 0 (crisp)
static func _filter(m: ShaderMaterial) -> int:
	var v = m.get_shader_parameter("texture_filter")
	return 0 if v == null else int(v)

## "" if the world still draws: visible chunk meshes with shaders, and draw calls when a renderer runs
func _drawing(main: Node, what: String) -> String:
	var w: VoxelWorld = main.world
	var shown := 0
	for c in w.chunks.values():
		var n = (c as Chunk).node
		if n != null and n.visible and (n as MeshInstance3D).mesh != null:
			shown += 1
	if shown == 0 and w._regions.is_empty(): return "%s: no chunk or region drawn" % what
	for i in VoxelWorld.ATLAS_MATERIALS:
		if (w._materials[i] as ShaderMaterial).shader == null: return "%s: material %d lost its shader" % [what, i]
	if DisplayServer.get_name() != "headless":
		if RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME) <= 0:
			return "%s: 0 draw calls" % what
	return ""

func _cycle(main: Node) -> String:
	var w: VoxelWorld = main.world
	var vp: Viewport = main.get_viewport()
	var changes := 0
	for shadows in ["off", "low"]:
		Settings.set_value("shadows", shadows)
		for scale in [1.0, 0.8]:
			Settings.set_value("render_scale", scale)
			await _frames(3)
			if absf(vp.scaling_3d_scale - scale) > 0.01: return "render scale %.2f, set %.2f" % [vp.scaling_3d_scale, scale]
			var where := "shadows %s, scale %.1f" % [shadows, scale]
			for f in ["balanced", "smooth", "crisp"]:
				Settings.set_value("texture_filter", f)
				await _frames(4)
				changes += 1
				for i in VoxelWorld.ATLAS_MATERIALS:
					if _filter(w._materials[i]) != VoxelWorld.FILTER_MODES[f]:
						return "%s: texture_filter %s didn't reach material %d" % [where, f, i]
				var e := _drawing(main, "%s, texture_filter %s" % [where, f])
				if e != "": return e
			for a in ["4x", "8x", "16x", "off"]:
				Settings.set_value("anisotropy", a)
				await _frames(4)
				changes += 1
				var lvl := int(_override().get_value("rendering", Settings.ANISO_KEY, Settings.ANISO_LEVELS["4x"]))
				if lvl != int(Settings.ANISO_LEVELS[a]): return "%s: anisotropy %s stored as %d" % [where, a, lvl]
				var e := _drawing(main, "%s, anisotropy %s" % [where, a])
				if e != "": return e
			for c in Settings.aa_choices(Settings.opengl_srgb) + [["off", "Off"]]:
				var v: String = c[0]
				Settings.set_value("anti_aliasing", v)
				await _frames(4)
				changes += 1
				var want_msaa := Viewport.MSAA_2X if v == "msaa2" else (Viewport.MSAA_4X if v == "msaa4" else Viewport.MSAA_DISABLED)
				if vp.msaa_3d != want_msaa: return "%s: anti_aliasing %s gave MSAA %d" % [where, v, vp.msaa_3d]
				if w.alpha_coverage != (want_msaa != Viewport.MSAA_DISABLED): return "%s: anti_aliasing %s left alpha-to-coverage %s" % [where, v, w.alpha_coverage]
				var e := _drawing(main, "%s, anti_aliasing %s" % [where, v])
				if e != "": return e
			for s in [true, false]:
				Settings.set_value("sharpen", s)
				await _frames(4)
				changes += 1
				var want_pass: bool = scale < 0.999 and (Settings.opengl_srgb or not s) and (s or Settings.mends)
				if main.sharpen.visible != want_pass: return "%s: sharpen %s, pass drawing %s" % [where, s, main.sharpen.visible]
				if not Settings.opengl_srgb:
					# Forward+: sharpening is FSR 1, used only below 100% with sharpen on
					var fsr: bool = vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR
					if fsr != (s and scale < 0.999): return "%s: sharpen %s, FSR %s" % [where, s, fsr]
				var e := _drawing(main, "%s, sharpen %s" % [where, s])
				if e != "": return e
	if changes < 40: return "only %d changes were tried" % changes
	return ""
