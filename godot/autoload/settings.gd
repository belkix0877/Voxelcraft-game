extends Node
## Player settings, saved to user://settings.cfg. Keys and defaults live in DEFAULTS; quality presets in
## PRESETS. Changing a value emits "setting_changed" {key, value}.

const PATH := "user://settings.cfg"
const DEFAULTS := {
	# graphics
	"preset": "medium", "render_distance": 8, "far_terrain": "near", "sim_distance": 5, "fov": 75.0, "vsync": true, "fps_cap": 0,
	"shadows": "low", "ssao": false, "glow": true, "fog": true, "render_scale": 1.0, "smooth_lighting": true,
	"fancy_leaves": true, "clouds": true, "view_bobbing": true, "brightness": 0.5,
	"dynamic_resolution": true, "hidpi_3d": false,
	"graphics_api": "auto",  # auto | vulkan | d3d12 | metal | opengl
	# controls
	"sensitivity": 0.25, "invert_y": false, "toggle_sprint": false, "toggle_sneak": false, "keys": {},
	# controller (see autoload/pad.gd)
	"pad_sensitivity": 1.0, "pad_invert_y": false, "pad_deadzone": 0.15, "pad_curve": "standard", "pad_turn_boost": false,
	"pad_aim_assist": true, "pad_vibration": true, "pad_vibration_strength": 0.7, "pad_glyphs": "auto", "pad_keys": {},
	# audio (0..100)
	"master": 80, "sfx": 80, "music": 50, "ambient": 60,
	# interface
	"show_fps": false, "show_coords": false, "gui_scale": 1.0, "controls_hint": true,
	# finding your way (compass strip, minimap: see ui/compass.gd, ui/minimap.gd)
	"compass": true, "minimap": true, "minimap_size": "medium", "minimap_rotate": false, "minimap_zoom": 2.0,
	# gameplay
	"auto_collect": true,
}
## quality presets: render distance, shadows and effects
const PRESETS := {
	"low": {"far_terrain": "off", "render_distance": 5, "sim_distance": 3, "shadows": "off", "ssao": false, "glow": false, "fancy_leaves": false, "clouds": false, "render_scale": 0.8, "smooth_lighting": false, "dynamic_resolution": true, "hidpi_3d": false},
	"medium": {"far_terrain": "near", "render_distance": 8, "sim_distance": 5, "shadows": "low", "ssao": false, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": true, "hidpi_3d": false},
	"high": {"far_terrain": "far", "render_distance": 12, "sim_distance": 6, "shadows": "high", "ssao": true, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": false, "hidpi_3d": false},
	"ultra": {"far_terrain": "far", "render_distance": 16, "sim_distance": 8, "shadows": "ultra", "ssao": true, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": false, "hidpi_3d": true},
}
## actions and their default keys (rebindable). Mouse buttons are "mouse:<index>".
const ACTIONS := [
	["move_forward", "Move forward", "W"], ["move_back", "Move back", "S"], ["move_left", "Move left", "A"], ["move_right", "Move right", "D"],
	["jump", "Jump / swim up", "Space"], ["sneak", "Sneak", "C"], ["sprint", "Sprint", "Shift"],
	["attack", "Break / attack", "mouse:1"], ["use", "Place / use", "mouse:2"], ["pick", "Pick block", "mouse:3"],
	["inventory", "Inventory", "E"], ["drop", "Drop item", "Q"], ["perspective", "Change view", "F5"],
	["reload", "Reload gun", "R"], ["inspect", "Inspect gun", "V"],
	["map", "Map", "M"], ["journal", "Field journal", "J"], ["waypoint", "Add a waypoint here", "B"], ["minimap_zoom_in", "Minimap zoom in", "Equal"], ["minimap_zoom_out", "Minimap zoom out", "Minus"],
	["hide_hud", "Hide interface", "F1"], ["screenshot", "Screenshot", "F2"], ["debug", "Debug info", "F3"], ["fly", "Toggle flying (creative)", "F"],
	["hotbar_1", "Hotbar 1", "1"], ["hotbar_2", "Hotbar 2", "2"], ["hotbar_3", "Hotbar 3", "3"], ["hotbar_4", "Hotbar 4", "4"], ["hotbar_5", "Hotbar 5", "5"],
	["hotbar_6", "Hotbar 6", "6"], ["hotbar_7", "Hotbar 7", "7"], ["hotbar_8", "Hotbar 8", "8"], ["hotbar_9", "Hotbar 9", "9"],
]
## controller buttons for the same actions (rebindable). "joy:<button>"; the triggers are the virtual buttons
## 120 (left) and 121 (right) that Pad makes from the trigger axes. The left stick moves, the right stick looks,
## Start pauses and, in menus, A accepts and B goes back: those are fixed.
const PAD_ACTIONS := [
	["jump", "Jump / swim up / fly up", "joy:0"], ["sneak", "Sneak / fly down", "joy:1"], ["sprint", "Sprint", "joy:7"],
	["attack", "Break / attack / fire", "joy:121"], ["use", "Place / use / aim / draw bow", "joy:120"],
	["hotbar_prev", "Previous hotbar slot", "joy:9"], ["hotbar_next", "Next hotbar slot", "joy:10"],
	["inventory", "Inventory", "joy:3"], ["reload", "Reload gun", "joy:2"], ["inspect", "Inspect gun", "joy:14"],
	["drop", "Drop item (hold: the stack)", "joy:12"], ["perspective", "Change view", "joy:11"], ["pick", "Pick block", "joy:13"],
	["map", "Map", "joy:4"], ["waypoint", "Add a waypoint here", "joy:8"], ["journal", "Field journal", "joy:15"],
]

var values := {}

func _ready() -> void:
	values = DEFAULTS.duplicate(true)
	if not load_settings():
		# first launch: start on the preset that suits this computer's graphics
		var pick := auto_preset_for(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor())
		for k in PRESETS[pick]:
			values[k] = PRESETS[pick][k]
		values.preset = pick
		save_settings()
	apply_input_map()
	# a renderer choice whose file isn't there (e.g. one saved by 0.3.0 under the old file name) shows as Automatic
	if String(values.get("graphics_api", "auto")) != "auto" and not FileAccess.file_exists(override_path()):
		values.graphics_api = "auto"
	var probe := _probe_file_arg()
	if probe != "":
		_answer_probe(probe)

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

## reads the settings file; false when there isn't one (a first launch)
func load_settings() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return false
	for k in DEFAULTS:
		if cfg.has_section_key("settings", k):
			values[k] = cfg.get_value("settings", k)
	return true

## the preset a first launch starts on: Low for software rendering and Intel integrated graphics, Medium for
## everything else (dedicated graphics, Apple silicon). Dynamic resolution keeps either smooth; players can
## raise it in Settings.
static func auto_preset_for(adapter: String, vendor: String) -> String:
	var a := (adapter + " " + vendor).to_lower()
	for weak in ["llvmpipe", "softpipe", "swiftshader", "software", "basic render", "intel", "iris", "uhd graphics", "hd graphics"]:
		if a.contains(weak):
			return "low"
	return "medium"

func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in values:
		cfg.set_value("settings", k, values[k])
	WorldSave.write_text_atomic(PATH, cfg.encode_to_text())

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
	Events.emit_event("setting_changed", {"key": "keys", "value": values.keys})

func reset_keys() -> void:
	values.keys = {}
	save_settings()
	apply_input_map()
	Events.emit_event("setting_changed", {"key": "keys", "value": values.keys})

func apply_input_map() -> void:
	var names: Array[String] = []
	for a in ACTIONS + PAD_ACTIONS:
		if not names.has(String(a[0])):
			names.append(String(a[0]))
	for action in names:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action)
	for a in ACTIONS:
		var ev := event_for(key_for(a[0]))
		if ev:
			InputMap.action_add_event(a[0], ev)
	for a in PAD_ACTIONS:
		var ev := event_for(pad_key_for(a[0]))
		if ev:
			InputMap.action_add_event(a[0], ev)
	# the left stick walks, with its own radial deadzone (Pad.move_vector)
	for m in [["move_forward", JOY_AXIS_LEFT_Y, -1.0], ["move_back", JOY_AXIS_LEFT_Y, 1.0], ["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0]]:
		var jm := InputEventJoypadMotion.new()
		jm.device = -1
		jm.axis = m[1]
		jm.axis_value = m[2]
		InputMap.action_add_event(String(m[0]), jm)
	# a button held while it was rebound would release into its new action and leave the old one held
	for action in names:
		if Input.is_action_pressed(action):
			Input.action_release(action)

# ── controller buttons ──
func pad_key_for(action: String) -> String:
	var keys: Dictionary = values.get("pad_keys", {}) if values.get("pad_keys", {}) is Dictionary else {}
	if keys.has(action):
		return String(keys[action])
	for a in PAD_ACTIONS:
		if a[0] == action:
			return a[2]
	return ""

func bind_pad(action: String, key: String) -> void:
	if not (values.get("pad_keys") is Dictionary):
		values.pad_keys = {}
	# swap with any action already using this button
	for a in PAD_ACTIONS:
		if a[0] != action and pad_key_for(a[0]) == key:
			values.pad_keys[a[0]] = pad_key_for(action)
	values.pad_keys[action] = key
	save_settings()
	apply_input_map()

func reset_pad_keys() -> void:
	values.pad_keys = {}
	save_settings()
	apply_input_map()

static func event_for(key: String) -> InputEvent:
	if key.begins_with("joy:"):
		var j := InputEventJoypadButton.new()
		j.device = -1          # any controller
		j.button_index = int(key.substr(4)) as JoyButton
		return j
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
		"Equal": return "="
		"Minus": return "-"
	return key

# ── graphics API ──
## Godot picks its renderer when it starts. We store the choice in user://graphics.cfg, which project.godot
## names as its settings override (application/config/project_settings_override), so Godot reads it at
## startup; then restart. It lives in the user data folder, never inside the app (a signed macOS bundle must
## not change). "auto" removes the override: OpenGL on macOS (project.godot rendering_method.macos — the safe
## choice for older Macs), Vulkan/DirectX on Windows.
## A choice that needs a RenderingDevice (Vulkan, DirectX 12, Metal via Vulkan) is tried first in a short
## second launch of the game (try_graphics_api): Godot 4.3 can crash at startup when such a driver doesn't
## work on the machine, and a stored choice would then crash every launch. (0.3.0 used graphics_override.cfg;
## that name is no longer read, so a bad choice saved by it is left behind.)
const PROBE_ARG := "--api-probe="
const PROBE_SECONDS := 30.0

func api_choices() -> Array:
	match OS.get_name():
		"Windows": return [["auto", "Automatic"], ["d3d12", "DirectX 12"], ["vulkan", "Vulkan"], ["opengl", "OpenGL"]]
		# this engine version reaches Metal through Vulkan (MoltenVK), so "metal" writes the vulkan driver
		"macOS": return [["auto", "Automatic (OpenGL)"], ["metal", "Metal (via Vulkan)"], ["opengl", "OpenGL"]]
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
	return driver.capitalize()

func override_path() -> String:
	return ProjectSettings.globalize_path(String(ProjectSettings.get_setting("application/config/project_settings_override", "user://graphics.cfg")))

## the driver Godot is started with for a choice ("" for opengl/auto)
static func driver_for(api: String) -> String:
	match api:
		"metal": return "vulkan"
		"vulkan", "d3d12": return api
	return ""

## store a choice for the next start (only call with a choice that works: see try_graphics_api)
func set_graphics_api(api: String) -> bool:
	values.graphics_api = api
	save_settings()
	var path := override_path()
	if api == "auto":
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return true
	var cfg := ConfigFile.new()
	var driver := driver_for(api)
	var method := "gl_compatibility" if driver == "" else "forward_plus"
	# the platform keys too: project.godot's rendering_method.macos would otherwise win over the plain key
	for k in ["", ".macos", ".windows"]:
		cfg.set_value("rendering", "renderer/rendering_method" + k, method)
	if driver != "":
		for k in ["", ".macos", ".windows"]:
			cfg.set_value("rendering", "rendering_device/driver" + k, driver)
	return cfg.save(path) == OK

## Start the game a second time with `api`, wait for it to report that it got a working renderer, and only
## then store the choice. Returns "" when it worked, otherwise why not (the stored choice is unchanged).
func try_graphics_api(api: String) -> String:
	var driver := driver_for(api)
	if driver == "":
		return "" if set_graphics_api(api) else "couldn't save the choice"
	var answer := ProjectSettings.globalize_path("user://api_probe.txt")
	if FileAccess.file_exists(answer):
		DirAccess.remove_absolute(answer)
	var base := OS.get_cmdline_args()
	if not OS.has_feature("template"):
		base = PackedStringArray(["--path", ProjectSettings.globalize_path("res://")]) + base   # a development run
	if DisplayServer.get_name() == "headless":
		base = PackedStringArray(["--headless"]) + base
	var args := probe_args(base, driver, answer)
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		return "couldn't start the test"
	var t0 := Time.get_ticks_msec()
	while OS.is_process_running(pid) and Time.get_ticks_msec() - t0 < PROBE_SECONDS * 1000.0:
		await get_tree().create_timer(0.25, true, false, true).timeout
	if OS.is_process_running(pid):
		OS.kill(pid)
		return "the test didn't finish"
	var got := FileAccess.get_file_as_string(answer).strip_edges() if FileAccess.file_exists(answer) else ""
	if FileAccess.file_exists(answer):
		DirAccess.remove_absolute(answer)
	if got != "ok":
		return "it didn't start on this computer" if got == "" else "it isn't supported here (%s)" % got
	return "" if set_graphics_api(api) else "couldn't save the choice"

## this launch's arguments, minus renderer flags, scripts and user arguments, plus the probe's
static func probe_args(base: PackedStringArray, driver: String, answer: String) -> PackedStringArray:
	var out := PackedStringArray()
	var skip_next := false
	for a in base:
		if skip_next:
			skip_next = false
			continue
		if a == "--":
			break
		if a in ["--rendering-driver", "--rendering-method", "--resolution", "-s", "--script"]:
			skip_next = true
			continue
		out.append(a)
	out.append_array(["--rendering-driver", driver, "--rendering-method", "forward_plus", "--resolution", "480x270",
		"--", PROBE_ARG + answer])
	return out

func _probe_file_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with(PROBE_ARG):
			return String(a).substr(PROBE_ARG.length())
	return ""

## in the test launch: say whether a RenderingDevice came up, then quit
func _answer_probe(path: String) -> void:
	AudioServer.set_bus_mute(0, true)
	await get_tree().process_frame
	await get_tree().process_frame
	var ok := RenderingServer.get_rendering_device() != null
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string("ok" if ok else "no RenderingDevice")
		f.close()
	get_tree().quit()

func restart_game() -> void:
	OS.create_process(OS.get_executable_path(), OS.get_cmdline_args())
	get_tree().quit()
