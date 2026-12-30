extends RefCounted
## Saved settings get one-time fixes on load (Settings.load_settings, "settings_version"):
## version 2 turns SSAO off for players already on High or Ultra, once; ticking it on again afterwards sticks.
## Writes a stand-in settings file and puts the player's real one (if any) back afterwards.

var tree: SceneTree
var _saved_values := {}
var _saved_file := ""
var _had_file := false

func setup(t: SceneTree) -> void:
	tree = t

func _begin() -> void:
	_saved_values = Settings.values.duplicate(true)
	_had_file = FileAccess.file_exists(Settings.PATH)
	_saved_file = FileAccess.get_file_as_string(Settings.PATH) if _had_file else ""

func _end() -> void:
	Settings.values = _saved_values
	if _had_file:
		var f := FileAccess.open(Settings.PATH, FileAccess.WRITE)
		f.store_string(_saved_file)
		f.close()
	elif FileAccess.file_exists(Settings.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))

func _write_old(preset: String, ssao: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "preset", preset)
	cfg.set_value("settings", "ssao", ssao)
	cfg.save(Settings.PATH)   # an older file: no settings_version

func _saved_version() -> int:
	var cfg := ConfigFile.new()
	cfg.load(Settings.PATH)
	return int(cfg.get_value("settings", "settings_version", 1))

func test_old_high_and_ultra_files_lose_ssao_once() -> String:
	_begin()
	var r := _run()
	_end()
	return r

func test_old_files_get_smooth_textures_once() -> String:
	_begin()
	var r := ""
	_write_old("medium", false)
	Settings.values.texture_filter = "crisp"; Settings.values.anisotropy = "off"
	var cfg := ConfigFile.new()
	cfg.load(Settings.PATH)
	cfg.set_value("settings", "texture_filter", "crisp"); cfg.set_value("settings", "anisotropy", "off")
	cfg.save(Settings.PATH)
	Settings.load_settings()
	if Settings.values.texture_filter != "smooth" or Settings.values.anisotropy != "4x": r = "an older file kept the shimmer"
	Settings.values.texture_filter = "crisp"; Settings.values.anisotropy = "off"      # chosen afterwards: it sticks
	Settings.save_settings()
	Settings.load_settings()
	if r == "" and Settings.values.texture_filter != "crisp": r = "Crisp chosen again was switched off"
	_end()
	return r

## Low got clouds, smooth light and rounder trees in 1.4.0: whoever plays on it gets them, a choice of their own stays
func test_old_low_files_get_the_new_low() -> String:
	_begin()
	var r := ""
	for preset in ["low", "custom", "medium"]:
		Settings.values.clouds = false; Settings.values.render_scale = 0.8
		var cfg := ConfigFile.new()
		for k in {"preset": preset, "settings_version": 3, "clouds": false, "render_scale": 0.8}: cfg.set_value("settings", k, {"preset": preset, "settings_version": 3, "clouds": false, "render_scale": 0.8}[k])
		cfg.save(Settings.PATH)
		Settings.load_settings()
		var got: bool = Settings.values.clouds and Settings.values.render_scale == Settings.PRESETS.low.render_scale
		if got != (preset == "low"): r = "an older %s file: clouds %s, scale %s" % [preset, Settings.values.clouds, Settings.values.render_scale]
	_end()
	return r

func _run() -> String:
	for preset in ["high", "ultra"]:
		_write_old(preset, true)
		Settings.load_settings()
		if bool(Settings.values.ssao): return "an older %s file kept SSAO on" % preset
		if _saved_version() != int(Settings.DEFAULTS.settings_version): return "the fixed %s file wasn't saved with the new version" % preset
		# turning it back on afterwards sticks
		Settings.values.ssao = true
		Settings.save_settings()
		Settings.load_settings()
		if not bool(Settings.values.ssao): return "SSAO turned back on was switched off again on %s" % preset
	# other presets and custom choices are left alone
	for preset in ["custom", "medium"]:
		_write_old(preset, true)
		Settings.load_settings()
		if not bool(Settings.values.ssao): return "an older %s file lost SSAO it chose" % preset
	return ""

## a key that comes with a new version doesn't sit down on one of your own
func test_new_keys_leave_yours_alone() -> String:
	_begin()
	var err := ""
	for one: Array in [["G", "", "T"], ["T", "G", ""], ["K", "G", "T"]]:
		var cfg := ConfigFile.new()
		cfg.set_value("settings", "keys", {"map": one[0]})
		cfg.save(Settings.PATH)
		Settings.values = Settings.DEFAULTS.duplicate(true)
		Settings.load_settings()
		var got := [Settings.key_for("map"), Settings.key_for("strike"), Settings.key_for("chat")]
		if got != one: err = "the map on %s: map, shove and chat are on %s" % [one[0], got]
	_end()
	return err
