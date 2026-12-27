extends SceneTree
## Headless tests: godot --headless --path godot -s res://tests/run_tests.gd
## Every test file in res://tests/test_*.gd has functions named test_*; each returns "" on success
## or a failure message. A test in which a script stopped on an error fails too, whatever it returned: a function
## that stops halfway hands back "", which reads like a pass. Set TEST_FILTER=items,ui to run only test files whose name contains one of the words.

var passed := 0
var failed := 0
var _log := ""                   # the engine's own log of this run, where script errors are written
var _read := 0                   # how far it has been read

func _initialize() -> void:
	# autoloads are ready one frame after start
	await process_frame
	if not _watching():
		failed += 1
		print("FAIL run_tests.gd: can't read the engine's log, so script errors would go unseen")
	var dir := DirAccess.open("res://tests")
	var files := []
	for f in dir.get_files():
		var base := f.trim_suffix(".remap")
		if base.begins_with("test_") and base.ends_with(".gd"):
			files.append(base)
	files.sort()
	load("res://player/weapons.gd").dice = 1.0      # no gun jams by chance in a test; one about jams says when
	var filt := OS.get_environment("TEST_FILTER")
	if filt != "":
		var words := Array(filt.split(","))
		files = files.filter(func(f): return words.any(func(w): return f.contains(w)))
	for f in files:
		var script = load("res://tests/" + f)
		# a file that doesn't parse fails (instead of stopping the whole run)
		if script == null or not script.can_instantiate():
			failed += 1
			print("FAIL %s: doesn't load (parse error — see the log above)" % f)
			continue
		var t = script.new()
		if t.has_method("setup"):
			await t.setup(self)
			var broke := _script_errors()
			if broke != "":
				failed += 1
				print("FAIL %s.setup: %s" % [f, broke])
		for m in t.get_method_list():
			if String(m.name).begins_with("test_"):
				if OS.get_environment("TEST_VERBOSE") != "": print("RUN ", f, ".", m.name)
				var r = await t.call(m.name)
				var broke := _script_errors()
				if r is String and r == "" and broke == "":
					passed += 1
				else:
					failed += 1
					print("FAIL %s.%s: %s" % [f, m.name, broke if broke != "" else (r if r != null else "(it returned nothing)")])
	var late := _script_errors()
	if late != "":
		failed += 1
		print("FAIL after the last test: %s" % late)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)

## finds the engine's log and makes sure that what is printed as an error can be read back from it
func _watching() -> bool:
	_log = String(ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log"))
	var mark := "run_tests: watching for script errors (%d)" % OS.get_process_id()
	printerr(mark)
	return _new_lines().contains(mark)

func _new_lines() -> String:
	var f := FileAccess.open(_log, FileAccess.READ)
	if f == null: return ""
	f.seek(mini(_read, f.get_length()))
	var out := f.get_buffer(f.get_length() - f.get_position()).get_string_from_utf8()
	_read = f.get_length()
	return out

## the script errors since the last look, the first one with its place; "" if there were none
func _script_errors() -> String:
	var lines := _new_lines().split("\n")
	var first := ""
	var n := 0
	for i in lines.size():
		if not lines[i].trim_prefix("USER ").begins_with("SCRIPT ERROR:"): continue      # (not our own FAIL line about one)
		n += 1
		if first == "": first = lines[i].strip_edges() + (" " + lines[i + 1].strip_edges() if i + 1 < lines.size() else "")
	return first if n < 2 else "%s (and %d more)" % [first, n - 1]
