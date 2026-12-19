extends RefCounted
## Playtest builds save a screenshot every 10 s; normal builds (and this test run) never do.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_off_in_normal_builds() -> String:
	if PlaytestCapture.enabled(): return "the playtest feature is on outside a playtest export"
	if not FileAccess.get_file_as_string("res://main.gd").contains("if PlaytestCapture.enabled():"):
		return "main.gd no longer gates the capture on the playtest feature"
	return ""

func test_names_and_sizes() -> String:
	var f := PlaytestCapture.session_folder("My: World/1", 0)
	if not f.begins_with("user://playtest_shots/1970-01-01_"): return "folder %s" % f
	if f.contains(":") and f.find(":", 6) >= 0: return "a ':' from the world name got into %s" % f
	if not f.ends_with("My_ World_1"): return "world name not made safe: %s" % f
	if PlaytestCapture.session_folder("   ", 0).get_file().ends_with("_") : return "an empty name gives no folder name"
	if PlaytestCapture.shot_name(7) != "shot_0007.jpg": return "shot name %s" % PlaytestCapture.shot_name(7)
	if PlaytestCapture.saved_size(1280, 720) != Vector2i(1280, 720): return "1280x720 was resized"
	if PlaytestCapture.saved_size(3200, 1800) != Vector2i(1600, 900): return "3200x1800 -> %s" % PlaytestCapture.saved_size(3200, 1800)
	return ""
