extends Node
## Player settings, saved to user://settings.cfg. Keys and defaults live in DEFAULTS; quality presets in
## PRESETS. Changing a value emits "setting_changed" {key, value}.

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"friend_name": "", "friend_address": "",          # playing together: what you're called there, and whom you joined last
	# graphics
	"preset": "medium", "render_distance": 8, "far_terrain": "near", "sim_distance": 5, "fov": 75.0, "vsync": true, "fps_cap": 0,
	"shadows": "low", "ssao": false, "glow": true, "fog": true, "render_scale": 1.0, "smooth_lighting": true,
	"fancy_leaves": true, "clouds": true, "view_bobbing": true, "brightness": 0.5,
	"dynamic_resolution": true, "hidpi_3d": false,
	"surfaces": "flat",  # flat | rich | real: grain, wet shine and puddles on the ground near you (world.set_surfaces)
	"light_shafts": false,  # shafts of sun between the trees (world/shafts.gd)
	"meadow": "off",  # off | near | far: blades of grass round you (world/meadow.gd)
	"settings_version": 4,  # bumped when a saved file needs a one-time fix on load (see load_settings); not in the menu
	"batch_far": true,  # merge far chunks into region meshes (167 -> 36 draw calls at Low, 7d); not in the menu
	"shader_warmup": true,  # compile every shader behind the loading screen (7g); not in the menu, off only for benches
	"graphics_api": "auto",  # auto | vulkan | d3d12 | metal | opengl
	"texture_filter": "smooth",  # crisp | balanced | smooth (8b; world.set_texture_filter)
	"anisotropy": "4x",  # off | 4x | 8x | 16x (8b; for Balanced and Smooth; see set_anisotropy_override)
	"sharpen": false,  # 8a: sharpen the 3D image while it's drawn below the window's resolution (FSR 1 / sharpen pass)
	"anti_aliasing": "off",  # 8c: off | msaa2 | msaa4 | fxaa (only what the renderer has: aa_choices)
	"lighting": "natural",  # natural | classic (1.1.0's light and colours): world/natural_light.gd
	"color_look": "classic",  # 8d: classic | vivid | warm | cool | cinematic (SharpenLayer.LOOKS)
	"shadow_softness": "normal",  # 8d: sharp | normal | soft (normal is today's shadows)
	"particles": "all",  # 8e: all | decreased | minimal (rain and snow, block chips, poofs, sparks, smoke)
	"storm_monsters": false,  # monsters come out in thunderstorms as they do at night
	"battery_saver": false,  # 8e: frames capped at 30, and 15 while the window isn't focused
	"water_quality": "classic",  # 9b: classic | reflective | mirror (only what the renderer has: water_choices)
	# controls
	"sensitivity": 0.25, "invert_y": false, "toggle_sprint": false, "toggle_sneak": false, "keys": {},
	# controller (see autoload/pad.gd)
	"pad_sensitivity": 1.0, "pad_invert_y": false, "pad_deadzone": 0.15, "pad_curve": "standard", "pad_turn_boost": false,
	"pad_aim_assist": true, "pad_vibration": true, "pad_vibration_strength": 0.7, "pad_glyphs": "auto", "pad_keys": {},
	# audio (0..100)
	"master": 80, "sfx": 80, "music": 50, "ambient": 60,
	# interface
	"show_fps": false, "show_coords": false, "gui_scale": 1.0, "controls_hint": true,
	"menu_scene": "auto",  # auto | living | picture: the valley behind the main menu (auto: the picture with shadows off)
	# finding your way (compass strip, minimap: see ui/compass.gd, ui/minimap.gd)
	"compass": true, "minimap": true, "minimap_size": "medium", "minimap_rotate": false, "minimap_zoom": 2.0,
	# gameplay
	"auto_collect": true,
	"chat_filter": true,  # blocked words in chat are starred out, both in what you read and in what you type (net/names.gd)
	"slow_strike": false,  # fishing: more time to lift the line once a fish has the bait
}
## quality presets: render distance, shadows and effects
const PRESETS := {
	"low": {"light_shafts": false, "surfaces": "flat", "water_quality": "classic", "meadow": "off", "far_terrain": "off", "render_distance": 5, "sim_distance": 3, "shadows": "off", "ssao": false, "glow": false, "fancy_leaves": false, "clouds": true, "render_scale": 0.7, "smooth_lighting": true, "dynamic_resolution": true, "hidpi_3d": false},
	"medium": {"light_shafts": false, "surfaces": "flat", "water_quality": "classic", "meadow": "off", "far_terrain": "near", "render_distance": 8, "sim_distance": 5, "shadows": "low", "ssao": false, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": true, "hidpi_3d": false},
	"high": {"light_shafts": true, "surfaces": "rich", "water_quality": "mirror", "meadow": "near", "far_terrain": "far", "render_distance": 12, "sim_distance": 6, "shadows": "high", "ssao": false, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": false, "hidpi_3d": false},
	"ultra": {"light_shafts": true, "surfaces": "rich", "water_quality": "mirror", "meadow": "far", "far_terrain": "far", "render_distance": 16, "sim_distance": 8, "shadows": "ultra", "ssao": false, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": false, "hidpi_3d": true},
	# above Ultra, for strong graphics only: never picked by itself, only by the player
	"realistic": {"light_shafts": true, "surfaces": "real", "water_quality": "mirror", "meadow": "far", "far_terrain": "far", "render_distance": 16, "sim_distance": 8, "shadows": "real", "ssao": true, "glow": true, "fancy_leaves": true, "clouds": true, "render_scale": 1.0, "smooth_lighting": true, "dynamic_resolution": false, "hidpi_3d": true},
}
## actions and their default keys (rebindable). Mouse buttons are "mouse:<index>".
const ACTIONS := [
	["move_forward", "Move forward", "W"], ["move_back", "Move back", "S"], ["move_left", "Move left", "A"], ["move_right", "Move right", "D"],
	["jump", "Jump / swim up", "Space"], ["sneak", "Crouch", "C"], ["sprint", "Sprint", "Shift"],
	["attack", "Break / attack", "mouse:1"], ["use", "Place / use", "mouse:2"], ["pick", "Pick block", "mouse:3"],
	["inventory", "Inventory", "E"], ["drop", "Drop item", "Q"], ["perspective", "Change view", "F5"],
	["reload", "Reload gun / let the bow down", "R"], ["inspect", "Inspect gun", "V"], ["strike", "Shove with a gun", "G"],
	["chat", "Write to your friends", "T"], ["map", "Map", "M"], ["journal", "Field journal", "J"], ["waypoint", "Add a waypoint here", "B"], ["minimap_zoom_in", "Minimap zoom in", "Equal"], ["minimap_zoom_out", "Minimap zoom out", "Minus"],
	["hide_hud", "Hide interface", "F1"], ["screenshot", "Screenshot", "F2"], ["debug", "Debug info", "F3"], ["fly", "Toggle flying (creative)", "F"],
	["hotbar_1", "Hotbar 1", "1"], ["hotbar_2", "Hotbar 2", "2"], ["hotbar_3", "Hotbar 3", "3"], ["hotbar_4", "Hotbar 4", "4"], ["hotbar_5", "Hotbar 5", "5"],
	["hotbar_6", "Hotbar 6", "6"], ["hotbar_7", "Hotbar 7", "7"], ["hotbar_8", "Hotbar 8", "8"], ["hotbar_9", "Hotbar 9", "9"],
]
## controller buttons for the same actions (rebindable). "joy:<button>"; the triggers are the virtual buttons
## 120 (left) and 121 (right) that Pad makes from the trigger axes. The left stick moves, the right stick looks,
## Start pauses and, in menus, A accepts and B goes back: those are fixed.
const PAD_ACTIONS := [
	["jump", "Jump / swim up / fly up", "joy:0"], ["sneak", "Crouch / fly down", "joy:1"], ["sprint", "Sprint", "joy:7"],
	["attack", "Break / attack / fire", "joy:121"], ["use", "Place / use / aim / draw bow", "joy:120"],
	["hotbar_prev", "Previous hotbar slot", "joy:9"], ["hotbar_next", "Next hotbar slot", "joy:10"],
	["inventory", "Inventory", "joy:3"], ["reload", "Reload gun", "joy:2"], ["inspect", "Inspect gun", "joy:14"],
	["drop", "Drop item (hold: the stack)", "joy:12"], ["perspective", "Change view", "joy:11"], ["pick", "Pick block", "joy:13"],
	["map", "Map", "joy:4"], ["waypoint", "Add a waypoint here / shove with a gun", "joy:8"], ["journal", "Field journal", "joy:15"],
]

var values := {}
## while true nothing is written to the settings file (the benchmark changes settings as it measures; closing
## it partway must not leave the player's file with its V-Sync off and test values)
var hold_saves := false
## true on OpenGL (Compatibility); mirrored in the global shader uniform of the same name
var opengl_srgb := false

func _ready() -> void:
	# OpenGL (no RenderingDevice) works in sRGB end to end; the game's shaders use this to light the way
	# Vulkan/DirectX/Metal do (see light_curve in world/terrain_common.gdshaderinc)
	opengl_srgb = RenderingServer.get_rendering_device() == null
	mends = can_mend(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor())
	RenderingServer.global_shader_parameter_set("opengl_srgb", opengl_srgb)
	values = DEFAULTS.duplicate(true)
	if not load_settings():
		# first launch: start on the preset that suits this computer's graphics
		var pick := auto_preset_for_device(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(),
			RenderingServer.get_video_adapter_type())
		for k in PRESETS[pick]:
			values[k] = PRESETS[pick][k]
		values.preset = pick
		save_settings()
	apply_input_map()
	# a renderer choice whose file isn't there (e.g. one saved by 0.3.0 under the old file name) shows as Automatic
	if String(values.get("graphics_api", "auto")) != "auto" and not override_has_renderer():
		values.graphics_api = "auto"
	var probe := _probe_file_arg()
	if probe != "":
		_answer_probe(probe)
	# Windows: "Start with OpenGL.bat" starts the game with OpenGL, for graphics that can't run Vulkan or
	# DirectX 12 (Godot 4.3 doesn't fall back to OpenGL by itself, so the plain exe wouldn't start). Remember
	# the choice, so from then on Highloam.exe starts the same way.
	elif OS.get_name() == "Windows" and String(values.graphics_api) == "auto" and forced_opengl(OS.get_cmdline_args()):
		set_graphics_api("opengl")

func get_value(key: String):
	return values.get(key, DEFAULTS.get(key))

func set_value(key: String, value) -> void:
	values[key] = value
	if key == "anisotropy":
		set_anisotropy_override(String(value))
	if PRESETS.has(values.preset) and PRESETS[values.preset].has(key) and not _same(PRESETS[values.preset][key], value):
		values.preset = "custom"
	if values.preset == "custom" and key != "preset" and PRESETS.low.has(key):
		# a change put back: when every preset key matches a preset again, show that preset, not Custom
		var m := matching_preset(values)
		if m != "":
			values.preset = m
	save_settings()
	Events.emit_event("setting_changed", {"key": key, "value": value})

## the preset whose every value the given settings have ("" when none does, i.e. Custom)
static func matching_preset(v: Dictionary) -> String:
	for name in PRESETS:
		var ok := true
		for k in PRESETS[name]:
			if not v.has(k) or not _same(PRESETS[name][k], v[k]):
				ok = false
				break
		if ok:
			return name
	return ""

## equal settings values; numbers compare as numbers (a slider's 0.8 vs 0.80000001, 8 vs 8.0)
static func _same(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) < 0.001
	return typeof(a) == typeof(b) and a == b

func apply_preset(name: String) -> void:
	if not PRESETS.has(name):
		return
	for k in PRESETS[name]:
		values[k] = PRESETS[name][k]
		if k == "hidpi_3d" and values[k] and not draws_4k(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()):
			values[k] = false
		Events.emit_event("setting_changed", {"key": k, "value": values[k]})
	values.preset = name
	save_settings()

## can this card draw the 3D at a high-DPI screen's full density (4 times the pixels)? Ultra asks it to only then: on
## the player's GTX 960M with a 4K screen it took Ultra from about 30 fps to 16. The setting stays there for anyone.
static func draws_4k(adapter: String, vendor: String) -> bool:
	var s := _gpu_text(adapter + " " + vendor)
	return gpu_class_preset(adapter, vendor) in ["high", "ultra"] and not _gpu_any(s, GPU_NOT_4K) \
		and _gpu_match(s, "gtx\\s*(1060|16\\d\\d)|gtx\\s*9\\d\\d|rtx\\s*(2060|3050|4050)") == null
const GPU_NOT_4K := [" rx 5500", " rx 6400", " rx 6500", " rx 570", " rx 580", " rx 590"]

## reads the settings file; false when there isn't one (a first launch)
func load_settings() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return false
	for k in DEFAULTS:
		if cfg.has_section_key("settings", k):
			values[k] = cfg.get_value("settings", k)
	var ver := int(cfg.get_value("settings", "settings_version", 1))
	if ver < 2:
		# version 2: High and Ultra no longer turn on SSAO (it changed nothing you could see), so players already on
		# those presets get the pass back too. Runs once: after this, ticking it on again sticks.
		if String(values.preset) in ["high", "ultra"] and bool(values.ssao):
			values.ssao = false
	if ver < 3 and values.texture_filter == "crisp" and values.anisotropy == "off":
		# version 3 (1.2.0): blocks have twice the detail, which shimmers in the distance without these. The old defaults
		# only: whoever had chosen something keeps it
		values.texture_filter = DEFAULTS.texture_filter
		values.anisotropy = DEFAULTS.anisotropy
	if ver < 3 and String(values.preset) in ["high", "ultra"]:
		for k in ["meadow", "surfaces", "water_quality", "light_shafts"]:      # new in 1.2.0: these presets have them
			values[k] = PRESETS[values.preset][k]
	# what came later than somebody's own keys: whoever has something else on its key keeps that, and gives this one a key themselves
	for late: String in ["strike", "chat"]:
		if not values.keys.has(late) and (values.keys as Dictionary).values().has(key_for(late)): values.keys[late] = ""
	if ver < 4 and String(values.preset) == "low":
		for k in ["clouds", "smooth_lighting", "render_scale"]: values[k] = PRESETS.low[k]      # Low as it is since 1.4.0
	if ver < int(DEFAULTS.settings_version):
		values.settings_version = DEFAULTS.settings_version
		save_settings()
	return true

## GPU name rules for the first-launch preset (Stage 6c). Matched against the cleaned-up "adapter vendor" text
## (see _gpu_text), which starts and ends with a space, so a leading space means "at the start of a word".
## Software and virtual-machine graphics:
const GPU_SOFTWARE := [" llvmpipe", " lavapipe", " softpipe", " swiftshader", " software", " basic render",
	" gdi generic", " virgl", " virtio", " vmware", " svga3d", " parallels", " virtualbox", " apple paravirtual",
	" microsoft remote"]
## phone, tablet and single-board GPUs (" tegra" has its space so "integrated" doesn't match it):
const GPU_PHONE := [" mali", " immortalis", " powervr", " img ", " videocore", " v3d", " tegra", " xclipse",
	" maleoon", " vivante"]
## clearly high-end GPUs, the only ones started on Ultra (" rx 7900 xt" covers the XTX too, not the GRE):
const GPU_ULTRA := [" rtx 4080", " rtx 4090", " rtx 5080", " rtx 5090", " rtx 6000 ada", " rtx pro 6000",
	" rx 7900 xt", " rx 9070 xt"]
## 2-CU and old AMD APUs (Mesa chip names; Mesa reports Picasso as "raven", which is mostly Vega 8-11, so only
## "raven2" — Athlon Vega 3 — is here) and old Radeon families:
const GPU_AMD_LOW := [" raphael", " mendocino", " raven2", " stoney", " carrizo", " kaveri", " radeon hd",
	" radeon r2", " radeon r4", " radeon r5", " radeon r7", " r9 m", " mobility", " firegl", " radeon x"]
## Mesa names of weak Gen12 Intel graphics that don't say "UHD" (N100/N200, Jasper/Elkhart/Twin Lake, GT1 parts):
const GPU_INTEL_LOW := [" gt1", " adl-n", " twl", " jsl", " ehl"]

## A coarser picture has its edges mended as it is scaled up (sharpen_layer.gd). Not where there is no graphics chip and
## the processor draws everything: the pass costs more there than drawing fewer pixels saves
var mends := true

static func can_mend(adapter: String, vendor: String) -> bool:
	return not _gpu_any(_gpu_text(adapter + " " + vendor), GPU_SOFTWARE)

## The preset a first launch starts on, from the graphics adapter's name and vendor (Stage 6c).
## Low: software rendering, phone GPUs, old or weak integrated graphics (Intel HD/UHD/Iris/Iris Plus — the
## 2019 MacBook Pro's Iris Plus 655 —, Vega 3/6, Radeon 610M) and dedicated chips no faster than them (940MX,
## MX110/MX130, GeForce GT except the GT 1030, GTX 6xx/7xx laptop chips, Radeon 520/530/610-630, old Radeon HD/R5/R7).
## Medium: good integrated graphics (Iris Xe, Intel Arc iGPUs, Radeon Graphics/Vega 8-11/680M-890M, Apple
## M1-M5 base chips) and weak dedicated ones (MX150-MX570, GT 1030, GTX 660-780/750 Ti, GTX 850M-980M, GTX 950/960/
## 1050/1630, RTX 2050, RTX A500/500 Ada, Arc A3xx, RX 460/560/6400, Radeon 540, R9 M290X-M395X, HD 7850-7970).
## High: dedicated graphics (GTX 970/1060+/16xx, RTX, RX 470+/5000+, Arc A5xx/A7xx/B, Radeon Pro 570+/5000M+)
## and very strong integrated ones (Apple Pro/Max/Ultra, Radeon 8050S/8060S). Ultra: GPU_ULTRA only.
## A name the rules don't know gets Medium. Players can change it in Settings.
static func auto_preset_for(adapter: String, vendor: String) -> String:
	var pick := gpu_class_preset(adapter, vendor)
	return pick if pick != "" else "medium"

## auto_preset_for plus RenderingServer.get_video_adapter_type() (a RenderingDevice.DeviceType; only known on
## Vulkan/DirectX 12 — OpenGL reports DEVICE_TYPE_OTHER): CPU and virtual adapters get Low whatever their name,
## and a name the rules don't know gets High when the device says it is discrete, Medium otherwise.
static func auto_preset_for_device(adapter: String, vendor: String, device_type: int) -> String:
	if device_type == RenderingDevice.DEVICE_TYPE_CPU or device_type == RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU:
		return "low"
	var pick := gpu_class_preset(adapter, vendor)
	if pick != "":
		return pick
	return "high" if device_type == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU else "medium"

## the preset for a GPU the rules know, "" for one they don't
static func gpu_class_preset(adapter: String, vendor: String) -> String:
	var s := _gpu_text(adapter + " " + vendor)
	if s.strip_edges() == "":
		return ""
	if _gpu_any(s, GPU_SOFTWARE) or _gpu_any(s, GPU_PHONE):
		return "low"
	if _gpu_any(s, GPU_ULTRA):
		return "ultra"
	# Apple silicon (OpenGL, ANGLE or MoltenVK): base chips are good integrated GPUs, Pro/Max/Ultra very strong ones
	var m := _gpu_match(s, "apple m\\d+( pro| max| ultra)?")
	if m:
		return "high" if m.get_string(1) != "" else "medium"
	if _gpu_match(s, "apple a\\d+"):
		return "low"    # iPhone/iPad chips
	if s.contains(" adreno"):
		# Snapdragon X laptops (Adreno X1) are about a Radeon 780M; phone Adrenos are Low
		return "medium" if _gpu_match(s, "adreno x\\d") else "low"
	if _gpu_any(s, [" nvidia", " geforce", " quadro", " rtx", " gtx", " titan"]):
		return _nvidia_preset(s)
	if _gpu_any(s, [" amd", " radeon", " ati "]):
		return _amd_preset(s)
	if s.contains(" intel"):
		return _intel_preset(s)
	if s.contains(" apple"):
		return "medium"
	return ""

static func _nvidia_preset(s: String) -> String:
	if s.contains(" titan"):
		# Kepler's GTX TITAN/Black/Z are GTX 780 Ti-class; TITAN X/Xp/V/RTX are High
		return "medium" if s.contains(" gtx titan") and not s.contains(" titan x") else "high"
	var m := _gpu_match(s, "rtx\\s*(\\d{3,4})")
	if m:
		var r := m.get_string(1).to_int()
		return "medium" if r == 2050 or r < 1000 else "high"     # RTX 2050 and RTX 500 Ada are MX570-class
	m = _gpu_match(s, "rtx\\s*a(\\d{3,4})")
	if m:
		return "medium" if m.get_string(1).to_int() < 1000 else "high"     # RTX A500 laptop: the same class
	if s.contains(" rtx"):
		return "high"
	m = _gpu_match(s, "mx\\s*(\\d{3})")
	if m:
		return "medium" if m.get_string(1).to_int() >= 150 else "low"      # MX150-MX570 Medium (about Iris Xe); MX110/MX130 Low
	if _gpu_match(s, "\\d{3}mx"):
		return "low"    # 920MX/930MX/940MX (about an Iris Plus 655), iMac GTX 675MX/680MX
	m = _gpu_match(s, "gtx\\s*(\\d{3,4})(m?)")
	if m:
		var n := m.get_string(1).to_int()
		if n >= 1000:
			return "medium" if n < 1060 or n == 1630 else "high"   # 1050/1050 Ti/1630 Medium; 1060+, 1650+ High
		if m.get_string(2) == "m":
			return "medium" if n >= 850 or (n >= 770 and n < 800) else "low"   # 770M/780M, 850M-980M Medium; older Low
		if n >= 900:
			return "high" if n >= 970 else "medium"                 # 970/980 High, 950/960 Medium
		return "medium" if n >= 600 and (n % 100 >= 60 or n == 750) else "low"   # 660-690, 750/750 Ti, 760-780 Medium
	if _gpu_match(s, "\\bgt\\s*1030"):
		return "medium"   # GT 1030: about an MX250
	if s.contains(" geforce"):
		return "low"      # other GeForce GT and older: GT 750M, 940M, 9400M, 320M
	return "medium"       # Quadro, Tesla and other workstation names

static func _amd_preset(s: String) -> String:
	var m: RegExMatch
	if s.contains(" radeon pro") and not s.contains(" radeon pro graphics"):
		# Macs' and workstations' dedicated Radeon Pro (not the integrated kind)
		m = _gpu_match(s, "radeon pro\\s*wx\\s*(\\d{4})")
		if m:
			return "medium" if m.get_string(1).to_int() < 5000 else "high"
		m = _gpu_match(s, "radeon pro\\s*w?(\\d{3,4})")
		if m:
			var p := m.get_string(1).to_int()
			if m.get_string(1).length() == 3:
				return "high" if p % 100 >= 70 else "medium"   # 450-560X Medium, 570-580X High
			return "medium" if p >= 6000 and p % 1000 < 500 else "high"   # W6300/W6400 Medium like the RX 6400
		return "high"   # 5300M-5600M, 5700 XT, W5700X, W6800X, Vega 16/20/48/56, Vega II
	m = _gpu_match(s, "vega\\s*(\\d+)")
	if m:
		var cu := m.get_string(1).to_int()
		if cu >= 16:
			return "high"   # RX Vega 56/64
		return "medium" if cu >= 8 else "low"   # Vega 8/10/11 integrated Medium, Vega 3/6 Low
	if _gpu_any(s, [" rx vega", " radeon vii"]):
		return "high"
	m = _gpu_match(s, "rx\\s*(\\d{3,4})")
	if m:
		var n := m.get_string(1).to_int()
		if n >= 1000:
			# RX 6300/6400 (and x400-class 7000/8000) Medium; RX 5000, x500 and up, and all RX 9000 High
			return "medium" if n >= 6000 and n < 9000 and n % 1000 < 500 else "high"
		return "high" if n % 100 >= 70 else "medium"   # RX 470-590 High, RX 460/550/560/640 Medium
	m = _gpu_match(s, "radeon\\s*(\\d{4})s")
	if m:
		return "high" if m.get_string(1).to_int() % 100 >= 50 else "medium"   # Strix Halo 8050S/8060S High
	m = _gpu_match(s, "radeon\\s*(\\d{3})m")
	if m:
		return "low" if m.get_string(1).to_int() % 100 <= 10 else "medium"    # 610M Low; 660M-890M Medium
	m = _gpu_match(s, "radeon\\s*([56]\\d{2})x?\\b")
	if m:
		return "medium" if m.get_string(1).to_int() % 100 >= 40 else "low"    # laptop Radeon 540/540X Medium; 520/530/610-630 Low
	m = _gpu_match(s, "r9 m(\\d{3})")
	if m:
		return "medium" if m.get_string(1).to_int() % 100 >= 80 else "low"    # iMac R9 M290X-M395X Medium; MacBook Pro M370X Low
	m = _gpu_match(s, "radeon hd\\s*(\\d{4})")
	if m:
		var hd := m.get_string(1).to_int()
		return "medium" if hd >= 7800 and hd < 8000 else "low"   # HD 7850-7970 (R9 270-280X class) Medium
	if s.contains(" firepro"):
		# 2013 Mac Pro's FirePro D300/D500/D700 and W5000+ are HD 7850-7970 class
		m = _gpu_match(s, "firepro\\s*([dw])\\s*(\\d{3,4})")
		return "medium" if m and (m.get_string(1) == "d" or m.get_string(2).to_int() >= 5000) else "low"
	if _gpu_any(s, GPU_AMD_LOW):
		return "low"
	return "medium"     # "Radeon Graphics" (Ryzen 4000-8000 iGPUs), Steam Deck, R9 desktop cards, unknown Radeon

static func _intel_preset(s: String) -> String:
	var m := _gpu_match(s, "\\barc\\s*(pro\\s*)?([ab])(\\d{2,3})")
	if m:
		if m.get_string(2) == "b":
			return "high"   # Battlemage B570/B580
		var model := m.get_string(3)
		return "high" if model.length() == 3 and model.substr(0, 1).to_int() >= 5 else "medium"   # A5xx/A7xx High; A3xx, Pro A40-A60 Medium
	if _gpu_any(s, GPU_INTEL_LOW):
		return "low"
	if _gpu_any(s, [" arc", " xe", " intel graphics"]):
		return "medium"     # Iris Xe, Xe MAX, Arc iGPUs (Meteor/Lunar/Arrow Lake), Mesa's "Intel(R) Graphics (ADL GT2)"
	return "low"            # Iris Plus/Pro/Iris, UHD, HD and older

## lower case, without (R)/(TM) marks, brackets, commas, slashes and underscores as spaces, single-spaced, with
## a space at each end ("NVIDIA GeForce GTX 1660/PCIe/SSE2" → " nvidia geforce gtx 1660 pcie sse2 ")
static func _gpu_text(raw: String) -> String:
	var s := raw.to_lower()
	for mark in ["(r)", "(tm)", "®", "™"]:
		s = s.replace(mark, "")
	for sep in ["(", ")", ",", "/", "_"]:
		s = s.replace(sep, " ")
	while s.contains("  "):
		s = s.replace("  ", " ")
	return " " + s.strip_edges() + " "

static func _gpu_any(s: String, words: Array) -> bool:
	for w in words:
		if s.contains(w):
			return true
	return false

static func _gpu_match(s: String, pattern: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)

func save_settings() -> void:
	if hold_saves:
		return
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
	var second := second_crouch_key()
	var second_ev := event_for(second) if second != "" else null
	if second_ev:
		InputMap.action_add_event("sneak", second_ev)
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

## crouch also answers to the key by the player's little finger (nobody guessed C, the 1.0.10 play test): Ctrl, but Option on
## a Mac, where Ctrl + click is a right click and mining crouched would place blocks. "" when something else uses it
func second_crouch_key(mac := OS.get_name() == "macOS") -> String:
	var key := "Option" if mac else "Ctrl"
	for a in ACTIONS:
		if key_for(a[0]) == key:
			return ""
	return key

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
	if key == "":
		return null
	if key.begins_with("joy:"):
		var j := InputEventJoypadButton.new()
		j.device = -1          # any controller
		j.button_index = int(key.substr(4)) as JoyButton
		return j
	if key.begins_with("mouse:"):
		var m := InputEventMouseButton.new()
		m.button_index = int(key.substr(6))
		return m
	# Godot knows this key as "Option" on a Mac and "Alt" elsewhere, and finds it only by the name it uses there
	var code: Key = KEY_ALT if key in ["Alt", "Option"] else OS.find_keycode_from_string(key)
	if code == KEY_NONE:
		return null
	var k := InputEventKey.new()
	k.physical_keycode = code
	return k

static func key_label(key: String) -> String:
	match key:
		"": return "None"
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

## how many physical pixels the screen has per logical one (2 on Retina, 1.25 / 1.5 / 2 for Windows display
## scaling). Godot 4.3 only reports this on macOS (and Wayland, mobile): on Windows it always says 1, so the
## scale comes from the screen's DPI there (96 = 100%), rounded to Windows' 25% steps.
static func screen_scale(screen: int) -> float:
	if DisplayServer.get_name() == "headless":
		return 1.0
	if OS.get_name() == "Windows":
		return windows_scale(DisplayServer.screen_get_dpi(screen))
	return DisplayServer.screen_get_scale(screen)

static func windows_scale(dpi: int) -> float:
	return maxf(1.0, roundf(float(dpi) / 96.0 * 4.0) / 4.0)

## true when the command line asks for the OpenGL renderer (as "Start with OpenGL.bat" does)
static func forced_opengl(args: PackedStringArray) -> bool:
	for i in args.size() - 1:
		if (args[i] == "--rendering-driver" and args[i + 1] == "opengl3") or (args[i] == "--rendering-method" and args[i + 1] == "gl_compatibility"):
			return true
	return false

## the driver Godot is started with for a choice ("" for opengl/auto)
static func driver_for(api: String) -> String:
	match api:
		"metal": return "vulkan"
		"vulkan", "d3d12": return api
	return ""

## the override file's renderer keys (set_graphics_api writes them; anything else in the file is kept)
const RENDERER_KEYS := ["renderer/rendering_method", "renderer/rendering_method.macos", "renderer/rendering_method.windows",
	"rendering_device/driver", "rendering_device/driver.macos", "rendering_device/driver.windows"]
const ANISO_KEY := "textures/default_filters/anisotropic_filtering_level"
## Settings "anisotropy" -> the engine's level (0 off, 1 2x, 2 4x, 3 8x, 4 16x)
const ANISO_LEVELS := {"off": 0, "4x": 2, "8x": 3, "16x": 4}

## the settings override as it is on disk (empty when there is no file)
func _load_override() -> ConfigFile:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(override_path()):
		cfg.load(override_path())
	return cfg

## writes the override, or removes the file when nothing is left in it (so "auto" with defaults leaves no file)
func _save_override(cfg: ConfigFile) -> bool:
	var path := override_path()
	for sec in cfg.get_sections():
		if cfg.get_section_keys(sec).is_empty():
			cfg.erase_section(sec)
	if cfg.get_sections().is_empty():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return true
	return cfg.save(path) == OK

static func _erase_keys(cfg: ConfigFile, section: String, keys: Array) -> void:
	for k in keys:
		if cfg.has_section_key(section, k):
			cfg.erase_section_key(section, k)

func override_has_renderer() -> bool:
	var cfg := _load_override()
	for k in RENDERER_KEYS:
		if cfg.has_section_key("rendering", k):
			return true
	return false

## store a choice for the next start (only call with a choice that works: see try_graphics_api)
func set_graphics_api(api: String) -> bool:
	values.graphics_api = api
	save_settings()
	var cfg := _load_override()
	_erase_keys(cfg, "rendering", RENDERER_KEYS)
	if api == "auto":
		return _save_override(cfg)
	var driver := driver_for(api)
	var method := "gl_compatibility" if driver == "" else "forward_plus"
	# the platform keys too: project.godot's rendering_method.macos would otherwise win over the plain key
	for k in ["", ".macos", ".windows"]:
		cfg.set_value("rendering", "renderer/rendering_method" + k, method)
	if driver != "":
		for k in ["", ".macos", ".windows"]:
			cfg.set_value("rendering", "rendering_device/driver" + k, driver)
	return _save_override(cfg)

# ── anti-aliasing (8c) ──
# ── particles (8e) ──
const PARTICLE_DENSITY := {"all": 1.0, "decreased": 0.5, "minimal": 0.25}

static func density_for(value: String) -> float:
	return PARTICLE_DENSITY.get(value, 1.0)

## the share of particles to make for the "particles" setting (1.0 = all, today's amounts)
func particle_density() -> float:
	return density_for(String(get_value("particles")))

## n particles at a density: all of them at 1.0, otherwise fewer but never none
static func scaled_count(n: int, density: float) -> int:
	return n if density >= 1.0 else maxi(1, roundi(n * density))

## the choices the running renderer has: OpenGL (Compatibility) has MSAA only in Godot 4.3; Vulkan, DirectX 12
## and Metal (Forward+) also have FXAA and TAA. A Mac on OpenGL has neither: Godot reports "MSAA is not supported on
## this device" there (seen on an Iris Plus 655), and offering it only cost him the leaf shader made for it
static func aa_choices(compat: bool, mac := OS.get_name() == "macOS") -> Array:
	var out := [["off", "Off"]]
	if not (compat and mac):
		out.append_array([["msaa2", "MSAA 2x"], ["msaa4", "MSAA 4x"]])
	if not compat:
		out.append(["fxaa", "FXAA (fast, softer)"])
	# No TAA: Godot's motion vectors don't follow vertex-shader motion, so waving leaves and plants would smear,
	# and moving pixel art (mobs, the held item, falling blocks) ghosts. A saved "taa" acts as Off.
	return out

# ── water quality (9b) ──
## Classic is the original water. Reflective mirrors the sky on every renderer; Mirror also reflects the world
## (screen-space, so only what's on screen), on Forward+ only. A saved "mirror" acts as Reflective on OpenGL
## (world.water_mode).
static func water_choices(compat: bool) -> Array:
	var out := [["classic", "Classic"], ["reflective", "Reflective (sky)"]]
	if not compat:
		out.append(["mirror", "Mirror (sky and world)"])
	return out

## a stored choice the running renderer doesn't have (TAA saved on Vulkan, then started on OpenGL) acts as Off
static func effective_aa(value: String, compat: bool) -> String:
	for c in aa_choices(compat):
		if c[0] == value:
			return value
	return "off"

# ── anisotropic filtering (8b) ──
## Godot 4.3 reads the anisotropic level once, at startup, from the project settings. So the level goes in the
## settings override beside the renderer choice and takes effect at the next start (4x is project.godot's own: no key).
## An engine that can change it while running (Viewport.anisotropic_filtering_level, newer than 4.3) also gets
## it at once, through apply_anisotropy.
func set_anisotropy_override(level: String) -> bool:
	var cfg := _load_override()
	_erase_keys(cfg, "rendering", [ANISO_KEY])
	var n: int = ANISO_LEVELS.get(level, 0)
	if n != ANISO_LEVELS[DEFAULTS.anisotropy]:
		cfg.set_value("rendering", ANISO_KEY, n)
	return _save_override(cfg)

## true when this engine can change the level without a restart
static func anisotropy_is_live(vp: Viewport) -> bool:
	return vp != null and vp.get("anisotropic_filtering_level") != null

## the stored level on a viewport, where the engine allows it while running (see set_anisotropy_override)
func apply_anisotropy(vp: Viewport) -> void:
	if anisotropy_is_live(vp):
		vp.set("anisotropic_filtering_level", ANISO_LEVELS.get(String(get_value("anisotropy")), 0))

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
