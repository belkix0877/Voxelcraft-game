extends Node
## Player settings, saved to user://settings.cfg. Keys and defaults live in DEFAULTS; quality presets
## come from assets/data/presets.json. Changing a value emits "setting_changed" {key, value}.

const PATH := "user://settings.cfg"
const DEFAULTS := {
	# graphics
	"preset": "medium", "render_distance": 8, "sim_distance": 5, "fov": 75.0, "vsync": true, "fps_cap": 0,
	"shadows": "high", "ssao": false, "glow": true, "fog": true, "render_scale": 1.0, "smooth_lighting": true,
	"fancy_leaves": true, "clouds": true, "view_bobbing": true, "brightness": 0.5,
	"dynamic_resolution": true, "hidpi_3d": false,
	"graphics_api": "auto",  # auto | vulkan | d3d12 | metal | opengl
	# controls
	"sensitivity": 0.25, "invert_y": false, "toggle_sprint": false, "toggle_sneak": false, "keys": {},
	# audio (0..100)
	"master": 80, "sfx": 80, "music": 50, "ambient": 60,
	# interface
	"show_fps": false, "show_coords": false, "gui_scale": 1.0,
	# gameplay
	"auto_collect": true,
}
## quality presets: render distance, shadows and effects
const PRESETS := {
	"low": {"render_distance": 5, "sim_distance": 3, "shadows": "off", "ssao": false, "glow": false, "fancy_leaves": false, "clouds": false, "render_scale": 0.8, "smooth_lighting": false, "dynamic_resolution": true, "hidpi_3d": false},
	"medium": {"render_distance": 8, "sim_distance": 5, "shadows": "low", "ssao": false, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": true, "hidpi_3d": false},
	"high": {"render_distance": 12, "sim_distance": 6, "shadows": "high", "ssao": true, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": false, "hidpi_3d": false},
	"ultra": {"render_distance": 16, "sim_distance": 8, "shadows": "ultra", "ssao": true, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": false, "hidpi_3d": true},
}
## actions and their default keys (rebindable). Mouse buttons are "mouse:<index>".
const ACTIONS := [
	["move_forward", "Move forward", "W"], ["move_back", "Move back", "S"], ["move_left", "Move left", "A"], ["move_right", "Move right", "D"],
	["jump", "Jump / swim up", "Space"], ["sneak", "Sneak", "C"], ["sprint", "Sprint", "Shift"],
	["attack", "Break / attack", "mouse:1"], ["use", "Place / use", "mouse:2"], ["pick", "Pick block", "mouse:3"],
	["inventory", "Inventory", "E"], ["drop", "Drop item", "Q"], ["perspective", "Change view", "F5"],
	["reload", "Reload gun", "R"], ["inspect", "Inspect gun", "V"],
	["hide_hud", "Hide interface", "F1"], ["screenshot", "Screenshot", "F2"], ["debug", "Debug info", "F3"], ["fly", "Toggle flying (creative)", "F"],
	["hotbar_1", "Hotbar 1", "1"], ["hotbar_2", "Hotbar 2", "2"], ["hotbar_3", "Hotbar 3", "3"], ["hotbar_4", "Hotbar 4", "4"], ["hotbar_5", "Hotbar 5", "5"],
	["hotbar_6", "Hotbar 6", "6"], ["hotbar_7", "Hotbar 7", "7"], ["hotbar_8", "Hotbar 8", "8"], ["hotbar_9", "Hotbar 9", "9"],
]

var values := {}

func _ready() -> void:
	values = DEFAULTS.duplicate(true)
	load_settings()
	apply_input_map()

func get_value(key: String):
	return values.get(key, DEFAULTS.get(key))

func set_value(key: String, value) -> void:
	values[key] = value
	if PRESETS.has(values.preset) and PRESETS[values.preset].has(key) and PRESETS[values.preset][key] != value:
		values.preset = "custom"
	save_settings()
	Events.emit_event("setting_changed", {"key": key, "value": value})

func apply_preset(name: String) -> void:
	if not PRESETS.has(name):
		return
	for k in PRESETS[name]:
		values[k] = PRESETS[name][k]
		Events.emit_event("setting_changed", {"key": k, "value": values[k]})
	values.preset = name
	save_settings()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in DEFAULTS:
		if cfg.has_section_key("settings", k):
			values[k] = cfg.get_value("settings", k)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in values:
		cfg.set_value("settings", k, values[k])
	cfg.save(PATH)

# ── input map: built from ACTIONS plus the player's rebinds ──
func key_for(action: String) -> String:
	var keys: Dictionary = values.keys
	if keys.has(action):
		return keys[action]
	for a in ACTIONS:
		if a[0] == action:
			return a[2]
	return ""

func bind(action: String, key: String) -> void:
	# swap with any action already using this key
	for a in ACTIONS:
		if a[0] != action and key_for(a[0]) == key:
			values.keys[a[0]] = key_for(action)
	values.keys[action] = key
	save_settings()
	apply_input_map()

func reset_keys() -> void:
	values.keys = {}
	save_settings()
	apply_input_map()

func apply_input_map() -> void:
	for a in ACTIONS:
		var action: String = a[0]
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action)
		var ev := event_for(key_for(action))
		if ev:
			InputMap.action_add_event(action, ev)

static func event_for(key: String) -> InputEvent:
	if key.begins_with("mouse:"):
		var m := InputEventMouseButton.new()
		m.button_index = int(key.substr(6))
		return m
	var code := OS.find_keycode_from_string(key)
	if code == KEY_NONE:
		return null
	var k := InputEventKey.new()
	k.physical_keycode = code
	return k

static func key_label(key: String) -> String:
	match key:
		"mouse:1": return "Left click"
		"mouse:2": return "Right click"
		"mouse:3": return "Middle click"
	return key

# ── graphics API ──
## Godot picks its renderer when it starts. We store the choice in user://graphics_override.cfg, which
## project.godot names as its settings override (application/config/project_settings_override), so Godot
## reads it at startup; then restart. It lives in the user data folder, never inside the app (a signed
## macOS bundle must not change). "auto" removes the override.
func api_choices() -> Array:
	match OS.get_name():
		"Windows": return [["auto", "Automatic"], ["d3d12", "DirectX 12"], ["vulkan", "Vulkan"], ["opengl", "OpenGL"]]
		# this engine version reaches Metal through Vulkan (MoltenVK), so "metal" writes the vulkan driver
		"macOS": return [["auto", "Automatic"], ["metal", "Metal (via Vulkan)"], ["opengl", "OpenGL"]]
		_: return [["auto", "Automatic"], ["vulkan", "Vulkan"], ["opengl", "OpenGL"]]

func current_api_name() -> String:
	# no RenderingDevice means the OpenGL (Compatibility) renderer
	if RenderingServer.get_rendering_device() == null:
		return "OpenGL"
	var driver := String(ProjectSettings.get_setting_with_override("rendering/rendering_device/driver"))
	var args := OS.get_cmdline_args()
	var i := args.find("--rendering-driver")
	if i >= 0 and i + 1 < args.size():
		driver = args[i + 1]
	match driver:
		"d3d12": return "DirectX 12"
		"vulkan": return "Metal (via Vulkan)" if OS.get_name() == "macOS" else "Vulkan"
		"metal": return "Metal"
	return driver.capitalize()

func override_path() -> String:
	return ProjectSettings.globalize_path(String(ProjectSettings.get_setting("application/config/project_settings_override", "user://graphics_override.cfg")))

func set_graphics_api(api: String) -> bool:
	values.graphics_api = api
	save_settings()
	var path := override_path()
	if api == "auto":
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return true
	var cfg := ConfigFile.new()
	var driver := "vulkan" if api == "metal" else api
	if api == "opengl":
		cfg.set_value("rendering", "renderer/rendering_method", "gl_compatibility")
	else:
		cfg.set_value("rendering", "renderer/rendering_method", "forward_plus")
		cfg.set_value("rendering", "rendering_device/driver", driver)
		cfg.set_value("rendering", "rendering_device/driver.windows", driver)
		cfg.set_value("rendering", "rendering_device/driver.macos", driver)
	return cfg.save(path) == OK

func restart_game() -> void:
	OS.create_process(OS.get_executable_path(), OS.get_cmdline_args())
	get_tree().quit()
