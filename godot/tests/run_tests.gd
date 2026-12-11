extends SceneTree
## Headless tests: godot --headless --path godot -s res://tests/run_tests.gd
## Every test file in res://tests/test_*.gd has functions named test_*; each returns "" on success
## or a failure message. Set TEST_FILTER=items,ui to run only test files whose name contains one of the words.

var passed := 0
var failed := 0

func _initialize() -> void:
	# autoloads are ready one frame after start
	await process_frame
	var dir := DirAccess.open("res://tests")
	var files := []
	for f in dir.get_files():
		var base := f.trim_suffix(".remap")
		if base.begins_with("test_") and base.ends_with(".gd"):
			files.append(base)
	files.sort()
	var filt := OS.get_environment("TEST_FILTER")
	if filt != "":
		var words := Array(filt.split(","))
		files = files.filter(func(f): return words.any(func(w): return f.contains(w)))
	for f in files:
		var script = load("res://tests/" + f)
		var t = script.new()
		if t.has_method("setup"):
			await t.setup(self)
		for m in t.get_method_list():
			if String(m.name).begins_with("test_"):
				var r = await t.call(m.name)
				if r is String and r == "":
					passed += 1
				else:
					failed += 1
					print("FAIL %s.%s: %s" % [f, m.name, r if r != null else "(runtime error — see the log above)"])
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
