extends RefCounted
## Core: data tables, block registry, settings, state machine, event bus.

func test_data_loaded() -> String:
	if Data.blocks.size() < 70: return "only %d blocks" % Data.blocks.size()
	if not Data.items.has(100): return "no stick item"
	if Data.recipes.size() < 50: return "only %d recipes" % Data.recipes.size()
	return ""

func test_block_tables() -> String:
	if Blocks.count != Data.blocks.size(): return "registry size"
	if Blocks.opaque[Blocks.STONE] != 1 or Blocks.opaque[Blocks.AIR] != 0: return "opaque flags"
	if Blocks.solid[Blocks.WATER] != 0: return "water solid"
	if Blocks.model[Blocks.TALL_GRASS] != Blocks.M_CROSS: return "plant model"
	if Blocks.emit[Blocks.TORCH] < 10: return "torch light"
	return ""

func test_event_bus() -> String:
	var got := []
	var fn := func(d): got.append(d.n)
	Events.on("t", fn)
	Events.emit_event("t", {"n": 1})
	Events.off("t", fn)
	Events.emit_event("t", {"n": 2})
	return "" if got == [1] else "got %s" % [got]

func test_state_machine() -> String:
	if Game.state != Game.State.MENU: return "not on menu"
	if Game.set_state(Game.State.PLAYING): return "menu jumped to playing"
	if not (Game.set_state(Game.State.LOADING) and Game.set_state(Game.State.PLAYING) and Game.set_state(Game.State.PAUSED) and Game.set_state(Game.State.MENU)):
		return "normal loop refused"
	return ""

func test_input_map() -> String:
	for a in ["move_forward", "jump", "attack", "use", "hotbar_9"]:
		if not InputMap.has_action(a) or InputMap.action_get_events(a).is_empty(): return "missing " + a
	return ""

func test_metal_choice_writes_a_driver_this_engine_has() -> String:
	var before := String(Settings.get_value("graphics_api"))
	Settings.set_graphics_api("metal")
	var cfg := ConfigFile.new()
	var err := cfg.load(Settings.override_path())
	var drv := String(cfg.get_value("rendering", "rendering_device/driver.macos", ""))
	var method := String(cfg.get_value("rendering", "renderer/rendering_method.macos", ""))
	Settings.set_graphics_api(before if before != "metal" else "auto")
	if err != OK: return "override not written"
	if drv != "vulkan": return "macOS driver written as '%s' (4.3 reaches Metal through Vulkan/MoltenVK)" % drv
	if method != "forward_plus": return "the macOS rendering method isn't overridden (project.godot's .macos key would win)"
	if not Settings.override_path().ends_with("graphics.cfg"): return "override file is %s" % Settings.override_path()
	return ""

func test_macos_defaults_to_opengl() -> String:
	var cfg := ConfigFile.new()
	if cfg.load("res://project.godot") != OK: return "can't read project.godot"
	if String(cfg.get_value("rendering", "renderer/rendering_method.macos", "")) != "gl_compatibility":
		return "macOS doesn't start on the Compatibility (OpenGL) renderer by default"
	return ""

func test_probe_args_drop_scripts_and_renderer_flags() -> String:
	var a := Settings.probe_args(PackedStringArray(["--headless", "--path", ".", "-s", "res://x.gd", "--rendering-driver", "opengl3",
		"--resolution", "10x10", "--", "--foo"]), "vulkan", "/tmp/a.txt")
	var want := PackedStringArray(["--headless", "--path", ".", "--rendering-driver", "vulkan", "--rendering-method", "forward_plus",
		"--resolution", "480x270", "--", "--api-probe=/tmp/a.txt"])
	if a != want: return "got %s" % [a]
	return ""

## a renderer that doesn't come up in the test launch is not stored (headless has no RenderingDevice)
func test_failed_api_probe_keeps_the_choice() -> String:
	var before := String(Settings.get_value("graphics_api"))
	var had := FileAccess.file_exists(Settings.override_path())
	var why: String = await Settings.try_graphics_api("vulkan")
	if why == "": return "a renderer that can't start was accepted"
	if String(Settings.get_value("graphics_api")) != before: return "the stored choice changed to %s" % Settings.get_value("graphics_api")
	if FileAccess.file_exists(Settings.override_path()) != had: return "the override file changed"
	return ""

class _Listener extends Node:
	var got := 0
	func hook() -> void:
		Events.on("test_dead_listener", func(_d): got += 1)

func test_freed_listener_is_dropped() -> String:
	var a := _Listener.new()
	a.hook()
	Events.emit_event("test_dead_listener", {})
	if a.got != 1: return "listener didn't run"
	a.free()
	var heard := {"n": 0}
	var fn := func(_d): heard.n += 1
	Events.on("test_dead_listener", fn)
	Events.emit_event("test_dead_listener", {})   # must not stop at the dead lambda
	Events.off("test_dead_listener", fn)
	if heard.n != 1: return "a freed listener stopped the event reaching later listeners"
	return ""

func test_audio_loaded() -> String:
	# an autoload that fails to parse is silently missing: make sure the sound system is really there
	var audio = Engine.get_main_loop().root.get_node_or_null("Audio")
	if audio == null or not audio.has_method("play"): return "Audio autoload missing or broken"
	if audio.takes.size() < 30: return "only %d sounds loaded" % audio.takes.size()
	for name in ["pop", "eat", "thunder", "bird", "villager", "gun_sidearm", "step"]:
		if name == "step":
			if audio.recording_for("step", {"mat": "stone"}).is_empty(): return "no stone footstep"
		elif audio.recording_for(name, {}).is_empty() or not audio.takes.has(audio.recording_for(name, {})[0]):
			return "sound '%s' has no recording" % name
	if not audio.takes.has("music"): return "no music"
	if audio._amb.size() != 5: return "ambient loops: %d of 5" % audio._amb.size()
	return ""
