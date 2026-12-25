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

## Windows display scaling comes from the screen's DPI (Godot 4.3's screen_get_scale is always 1 there)
func test_windows_scale_from_dpi() -> String:
	for pair in [[96, 1.0], [120, 1.25], [144, 1.5], [168, 1.75], [192, 2.0], [288, 3.0], [72, 1.0], [110, 1.25]]:
		var got := Settings.windows_scale(pair[0])
		if not is_equal_approx(got, pair[1]): return "%d dpi gave %.2f, not %.2f" % [pair[0], got, pair[1]]
	return ""

## Windows "Start with OpenGL.bat" asks for OpenGL in a way forced_opengl recognises (the game then keeps it)
func test_opengl_launcher_is_recognised() -> String:
	if not Settings.forced_opengl(PackedStringArray(["--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3"])):
		return "the launcher's arguments aren't seen as OpenGL"
	if Settings.forced_opengl(PackedStringArray(["--rendering-driver", "vulkan", "--", "--bench=low"])):
		return "a Vulkan launch was taken for OpenGL"
	if Settings.forced_opengl(PackedStringArray(["--rendering-driver"])):
		return "a dangling flag was taken for OpenGL"
	var bat := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../platform/godot/Start with OpenGL.bat"))
	if bat == "": return "platform/godot/Start with OpenGL.bat is missing"
	var line := ""
	for l in bat.split("\n"):
		if l.begins_with("start "):
			line = l.strip_edges()
	var args := PackedStringArray()
	for w in line.split(" ", false):
		args.append(w)
	if not Settings.forced_opengl(args): return "the .bat's start line doesn't ask for OpenGL: %s" % line
	if not bat.contains("\r\n"): return "the .bat needs Windows line endings"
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
	for n in audio.LOOPS:
		if not audio._amb.has(n): return "no ambient loop '%s'" % n
	# 1.0.2 play test: breaking wood was too loud next to the other materials
	var wood: Array = audio.recording_for("break", {"mat": "wood"})
	var stone: Array = audio.recording_for("break", {"mat": "stone"})
	if wood.is_empty() or float(wood[2]) > 0.6 or float(wood[2]) >= float(stone[2]): return "breaking wood is still as loud as stone"
	return ""

## every named game sound has recordings; creatures with their own hurt/death voices use them, the rest
## fall back to a shared sound that exists
func test_every_sound_name_has_recordings() -> String:
	var audio = Engine.get_main_loop().root.get_node_or_null("Audio")
	if audio == null: return "no Audio autoload"
	for name in audio.map.get("names", {}):
		if not audio.has_sound(name): return "sound '%s' has no recording" % name
	for d in audio.map.get("doors", {}).values():
		if not audio.takes.has(d): return "door sound '%s' has no recording" % d
	for kind in audio.map.get("materials", {}):
		for rec in audio.map.materials[kind].values():
			if not audio.takes.has(rec): return "%s sound '%s' has no recording" % [kind, rec]
	var mm := MobManager.new()
	for t in ["zombie", "skeleton", "spider", "imp", "stalker"]:
		if mm.voice(t, "hurt") != t + "_hurt" or mm.voice(t, "death") != t + "_death": return "%s doesn't use its own voice" % t
	if mm.voice("pig", "death") != "pig_hurt": return "a pig's death should fall back to its hurt squeal"
	if mm.voice("sheep", "death") != "sheep_hurt": return "a sheep's death should fall back to its cry"
	for pair in [["sheep", 4], ["spider", 5], ["spider_attack", 2], ["spider_leap", 2], ["stalker", 4], ["stalker_clatter", 3]]:      # not one take over and over
		if audio.takes.get(pair[0], []).size() < int(pair[1]): return "%s has %d takes" % [pair[0], audio.takes.get(pair[0], []).size()]
	if mm.voice("cow", "hurt") != "cow" or mm.voice("villager", "hurt") != "hurt": return "fallback voices wrong"
	for t in Data.tables.mobs:
		for kind in ["hurt", "death"]:
			if not audio.has_sound(mm.voice(t, kind)): return "%s has no %s sound" % [t, kind]
	mm.free()
	# no synthesized stand-ins left for sounds that have recordings
	for rec in audio.takes:
		if String(rec).begins_with("syn_") and not String(rec) in ["syn_slide"]: return "synthesized '%s' is still shipped" % rec
	return ""

## a damaged chunk file (huge sizes in its header, or cut short) is ignored, not trusted
func test_damaged_chunk_file_is_ignored() -> String:
	var dir := "user://test_damaged_chunk"
	var sv := WorldSave.new(dir)
	var c := Chunk.new(3, -2)
	c.set_block(1, 10, 1, Blocks.STONE)
	if not sv.save_chunk(c): return "couldn't save"
	var back := Chunk.new(3, -2)
	if not sv.load_chunk(back) or back.get_block(1, 10, 1) != Blocks.STONE: return "a good chunk didn't load"
	for bad in [[WorldSave.MAGIC, WorldSave.FORMAT, 0x7fffffff, 0x7fffffff], [WorldSave.MAGIC, WorldSave.FORMAT, Blocks.VOL * 2, 999999]]:
		var f := FileAccess.open(sv.chunk_path(3, -2), FileAccess.WRITE)
		for v in bad: f.store_32(v)
		f.store_buffer(PackedByteArray([1, 2, 3]))
		f.close()
		if sv.load_chunk(Chunk.new(3, -2)): return "a damaged chunk (%s) loaded" % [bad]
	DirAccess.remove_absolute(sv.chunk_path(3, -2))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/chunks"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	return ""

## save files are written to a .tmp and renamed: the result is whole, replaces the old file and leaves no .tmp
func test_write_text_atomic() -> String:
	var path := "user://atomic_test.txt"
	if not WorldSave.write_text_atomic(path, "first"): return "first write failed"
	if not WorldSave.write_text_atomic(path, "second, longer text"): return "overwrite failed"
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return "file missing"
	var got := f.get_as_text()
	f.close()
	var tmp_left := FileAccess.file_exists(path + ".tmp")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if got != "second, longer text": return "read back '%s'" % got
	if tmp_left: return ".tmp left behind"
	return ""

## a full disk cuts a file short: then the old one stays, whole, and you're told. (/dev/full takes nothing: a disk as full as can
## be. Only Linux has one, elsewhere this can't be tried)
func test_a_full_disk_keeps_the_old_save() -> String:
	if OS.get_name() != "Linux": return ""
	var dir := ProjectSettings.globalize_path("user://test_full_disk")
	var sv := WorldSave.new(dir)
	var c := Chunk.new(3, -2)
	c.set_block(1, 10, 1, Blocks.STONE)
	c.save_dirty = true
	if not sv.save_chunk(c): return "couldn't save"
	sv.save_json("world.json", {"name": "Old", "seed": 7})
	var there := DirAccess.open(dir)
	var err := ""
	for f in [dir + "/world.json", sv.chunk_path(3, -2)]:
		if there.create_link("/dev/full", f + ".tmp") != OK: err = "no link to /dev/full"
	WorldSave.failed = false
	if WorldSave.write_text_atomic(dir + "/world.json", JSON.stringify({"name": "New", "seed": 7})): err = "it says the new world.json was written"
	if not WorldSave.failed: err = "nobody hears of it"
	WorldSave.failed = false
	c.set_block(1, 10, 1, Blocks.DIRT)
	c.save_dirty = true
	if sv.save_chunk(c): err = "it says the chunk was written"
	if not WorldSave.failed or not c.save_dirty: err = "the chunk is taken for saved"
	var old = sv.load_json("world.json")
	var back := Chunk.new(3, -2)
	if not old is Dictionary or old.get("name") != "Old": err = "the old world.json is lost: %s" % [old]
	elif not sv.load_chunk(back) or back.get_block(1, 10, 1) != Blocks.STONE: err = "the old chunk is lost"
	# and when there's room again
	elif not sv.save_chunk(c) or not sv.load_chunk(back) or back.get_block(1, 10, 1) != Blocks.DIRT: err = "it can't be saved once there's room"
	elif not WorldSave.write_text_atomic(dir + "/world.json", JSON.stringify({"name": "New"})) or sv.load_json("world.json").name != "New": err = "world.json can't be saved once there's room"
	WorldSave.failed = false
	for f in ["/world.json", "/world.json.tmp", "/chunks/3_-2.bin", "/chunks/3_-2.bin.tmp", "/chunks", ""]: DirAccess.remove_absolute(dir + f)
	return err

## 5f: the night sky: the moon's 8-day cycle, and the sky material passing its values to the shader
func test_sky_moon_phases_and_material() -> String:
	var want := {1: 1.0, 3: 0.5, 5: 0.0, 7: -0.5, 9: 1.0, 0: -0.75}
	for d in want:
		if absf(VoxelSky.phase_for_day(int(d)) - float(want[d])) > 0.001:
			return "day %d phase %.2f, want %.2f" % [d, VoxelSky.phase_for_day(int(d)), want[d]]
	var m := VoxelSky.new()
	if m.shader == null: return "no shader"
	m.star_alpha = 0.7
	m.sky_top_color = Color(0.1, 0.2, 0.3)
	if absf(float(m.get_shader_parameter("star_alpha")) - 0.7) > 0.001: return "star_alpha not passed on"
	if m.get_shader_parameter("sky_top_color") != Color(0.1, 0.2, 0.3): return "sky colour not passed on"
	# the starfield cover only shows while it has a texture
	m.cover_alpha = 0.9
	if float(m.get_shader_parameter("cover_alpha")) != 0.0: return "cover shows without a texture"
	m.sky_cover = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGB8))
	if absf(float(m.get_shader_parameter("cover_alpha")) - 0.9) > 0.001: return "cover hidden with a texture"
	m.sky_cover = null
	if float(m.get_shader_parameter("cover_alpha")) != 0.0: return "cover still shows after removal"
	return ""

## 5f: camera shake: hurt, guns, explosions (by distance), roars and thunder add trauma, which decays;
## view bobbing off keeps the camera still
func test_camera_shake() -> String:
	var bob = Settings.get_value("view_bobbing")
	Settings.set_value("view_bobbing", true)
	var cs := CameraShake.new(func() -> Vector3: return Vector3.ZERO)
	var err := ""
	Events.emit_event("player_hurt", {"amount": 4.0, "cause": "test"})
	if absf(cs.trauma - 0.35) > 0.001: err = "hurt for 4 gave trauma %.3f, want 0.35" % cs.trauma
	if err == "" and cs.step(0.016) == Vector4.ZERO: err = "no offset while shaking"
	cs.trauma = 0.0
	Events.emit_event("sfx", {"name": "gun_scatter", "vol": 1.0})
	if err == "" and absf(cs.trauma - 0.225) > 0.001: err = "scattergun gave %.3f, want 0.225" % cs.trauma
	cs.trauma = 0.0
	Events.emit_event("sfx", {"name": "boom", "pos": Vector3(100, 0, 0)})
	if err == "" and cs.trauma != 0.0: err = "an explosion 100 blocks away shook the camera"
	Events.emit_event("sfx", {"name": "boom", "pos": Vector3(3, 0, 0)})
	if err == "" and cs.trauma < 0.4: err = "an explosion 3 blocks away barely shook (%.2f)" % cs.trauma
	Events.emit_event("sfx", {"name": "thunder"})
	Events.emit_event("sfx", {"name": "roar"})
	if err == "" and cs.trauma != 1.0: err = "trauma should cap at 1 (%.2f)" % cs.trauma
	# view bobbing off: no movement, but the trauma still wears off
	Settings.set_value("view_bobbing", false)
	if err == "" and cs.step(0.016) != Vector4.ZERO: err = "shook with view bobbing off"
	Settings.set_value("view_bobbing", true)
	for i in 70:
		cs.step(0.016)
	if err == "" and cs.trauma > 0.0: err = "trauma didn't wear off (%.2f)" % cs.trauma
	if err == "" and cs.step(0.016) != Vector4.ZERO: err = "still shaking after it wore off"
	cs.stop()
	Events.emit_event("player_hurt", {"amount": 4.0, "cause": "test"})
	if err == "" and cs.trauma != 0.0: err = "still listening after stop()"
	Settings.set_value("view_bobbing", bob)
	return err

## crouch has a second key: Ctrl, but Option on a Mac (Ctrl + click is a right click there)
func test_second_crouch_key() -> String:
	if Settings.second_crouch_key(false) != "Ctrl" or Settings.second_crouch_key(true) != "Option": return "keys %s and %s" % [Settings.second_crouch_key(false), Settings.second_crouch_key(true)]
	# both names must find the key: Godot calls it Option on a Mac only, and Alt everywhere else
	for name in ["Option", "Alt"]:
		var ev := Settings.event_for(name) as InputEventKey
		if ev == null or ev.physical_keycode != KEY_ALT: return "no key behind %s" % name
	var e := InputEventKey.new()
	e.physical_keycode = KEY_CTRL if OS.get_name() != "macOS" else KEY_ALT
	if not InputMap.action_has_event("sneak", e): return "the second key doesn't crouch"
	# each name must give a real key on every system (a Mac calls Alt "Option", and "Alt" gave nothing there)
	for k: String in ["Alt", "Option", "Ctrl"]:
		var ev := Settings.event_for(k) as InputEventKey
		if ev == null or ev.physical_keycode != (KEY_CTRL if k == "Ctrl" else KEY_ALT): return "%s isn't a key" % k
	var keys: Dictionary = Settings.values.get("keys", {})
	Settings.values["keys"] = {"sprint": "Ctrl"}
	var got := Settings.second_crouch_key(false)
	Settings.values["keys"] = keys
	return "" if got == "" else "Ctrl still crouches after you gave it to sprint"
