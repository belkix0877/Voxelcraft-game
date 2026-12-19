extends RefCounted
## The Quality preset follows the values: changing a preset's setting shows Custom, and putting it back (or
## setting everything to another preset's values) shows that preset again. Mike's Graphics tab QA found that
## Custom stayed for good after a change was undone.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_preset_returns_after_undo() -> String:
	var saved: Dictionary = Settings.values.duplicate(true)
	var err := _run()
	Settings.values = saved
	Settings.save_settings()
	return err

func _run() -> String:
	Settings.apply_preset("low")
	if Settings.values.preset != "low": return "apply_preset didn't set low"
	var was = Settings.values.render_distance
	Settings.set_value("render_distance", int(was) + 3)
	if Settings.values.preset != "custom": return "a changed preset setting still shows %s" % Settings.values.preset
	Settings.set_value("render_distance", int(was))
	if Settings.values.preset != "low": return "after undoing the change the preset is %s, not low" % Settings.values.preset
	# a slider's float render scale that equals the preset's value counts as the same
	Settings.set_value("render_scale", 0.9)
	Settings.set_value("render_scale", 0.8000001)
	if Settings.values.preset != "low": return "render scale 0.8000001 isn't treated as low's 0.8"
	# setting a non-preset key changes nothing
	Settings.set_value("water_quality", "reflective")
	if Settings.values.preset != "low": return "a setting outside the presets changed the preset"
	# every value of another preset, one by one: ends on that preset
	for k in Settings.PRESETS.medium:
		Settings.set_value(k, Settings.PRESETS.medium[k])
	if Settings.values.preset != "medium": return "all of Medium's values, but the preset is %s" % Settings.values.preset
	# picking Custom from the menu stays Custom while the values still match
	Settings.set_value("preset", "custom")
	if Settings.values.preset != "custom": return "choosing Custom didn't stick"
	if Settings.matching_preset({"render_distance": 5}) != "": return "a partial set of values matched a preset"
	return ""
