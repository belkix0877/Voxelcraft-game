extends SceneTree
## Mike's Graphics tab QA (1.0.9), driven through the real settings screen. Not part of the suite: run it three
## times on one profile (same HOME), QA_PHASE=A, then B, then C, e.g. under xvfb OpenGL:
##   QA_PHASE=A xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver opengl3 \
##     --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/qa_graphics_tab.gd
## Lines starting "QA FAIL" are findings. QA_PHASE:
##  A: fresh profile. Every row (but the Graphics API, which needs a restart) set to each of its values and back;
##     after each row, every setting must equal what it was before. Then every row set to a non-default value.
##  B: relaunch. Those non-default values must be loaded; then every row set back to its first-launch value.
##  C: relaunch. Every setting must be the first-launch value again.
const STATE := "user://qa_graphics_tab_state.json"   # kept in the profile between the three launches
var S
var fails := []

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _controls(n: Node, out: Dictionary) -> void:
	for c in n.get_children():
		if (c is OptionButton or c is CheckButton or c is HSlider) and String(c.name) != "graphics_api":
			out[String(c.name)] = c
		_controls(c, out)

## the values a control can take, as UI actions (index for options, bool for checks, slider value)
func _choices(c: Control) -> Array:
	if c is OptionButton:
		return range(c.item_count)
	if c is CheckButton:
		return [not c.button_pressed, c.button_pressed]
	var s := c as HSlider
	return [s.min_value, s.max_value, snappedf((s.min_value + s.max_value) / 2.0, s.step)]

func _act(c: Control, v) -> void:
	if c is OptionButton:
		c.select(int(v))
		c.item_selected.emit(int(v))
	elif c is CheckButton:
		c.button_pressed = bool(v)
	else:
		c.value = float(v)

## the UI action that shows a stored value again
func _ui_of(c: Control, key: String, value):
	if c is OptionButton:
		for i in c.item_count:
			var m = c.get_item_metadata(i)
			if typeof(m) == typeof(value) and m == value: return i
			if (m is float or m is int) and (value is float or value is int) and absf(float(m) - float(value)) < 0.001: return i
		return -1
	if c is CheckButton:
		return bool(value)
	return null   # sliders: set by reading the value back through the screen's refresh

func _same(a, b) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) < 0.001
	return typeof(a) == typeof(b) and a == b

func _diff(before: Dictionary, after: Dictionary, skip := []) -> Array:
	var out := []
	for k in before:
		if k in skip: continue
		if not _same(before[k], after.get(k)):
			out.append("%s %s -> %s" % [k, before[k], after.get(k)])
	return out

func _initialize() -> void:
	await _frames(2)
	S = root.get_node("Settings")
	var game = root.get_node("Game")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	var info = game.create_world("gfx qa", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await _frames(1)
	main.mobs.spawning = false
	var ss = load("res://ui/settings_screen.gd").new()
	root.add_child(ss)
	await _frames(2)
	var ctl := {}
	_controls(ss.pages[0], ctl)
	var phase := OS.get_environment("QA_PHASE")
	print("QA phase %s, renderer %s, %d Graphics rows: %s" % [phase, "OpenGL" if S.opengl_srgb else "Forward+", ctl.size(), ", ".join(ctl.keys())])
	var state := {}
	if FileAccess.file_exists(STATE):
		state = JSON.parse_string(FileAccess.get_file_as_string(STATE))
	if phase == "A":
		var first: Dictionary = S.values.duplicate(true)
		state.first = first
		for key in ctl:
			var c: Control = ctl[key]
			if c.disabled if c is BaseButton else false:
				print("  (%s is disabled on this renderer; skipped)" % key)
				continue
			var before: Dictionary = S.values.duplicate(true)
			var restore = _ui_of(c, key, before.get(key))
			if c is HSlider: restore = c.value
			for v in _choices(c):
				_act(c, v)
				await _frames(3)
			_act(c, restore)
			await _frames(3)
			ss.refresh()
			var d := _diff(before, S.values)
			if not d.is_empty():
				fails.append("row %s changed and back left: %s" % [key, "; ".join(d)])
		# the file on disk must hold the same as memory
		var cfg := ConfigFile.new()
		cfg.load("user://settings.cfg")
		for k in S.values:
			if cfg.has_section_key("settings", k) and not _same(cfg.get_value("settings", k), S.values[k]):
				fails.append("settings.cfg %s = %s, in the game %s" % [k, cfg.get_value("settings", k), S.values[k]])
		# now every row to a value other than its first-launch one (presets last, so it doesn't undo the rest)
		for key in ctl:
			var c: Control = ctl[key]
			if key == "preset" or (c is BaseButton and c.disabled): continue
			if c is OptionButton:
				_act(c, (c.selected + 1) % c.item_count)
			elif c is CheckButton:
				_act(c, not c.button_pressed)
			else:
				_act(c, c.min_value if absf(c.value - c.min_value) > 0.001 else c.max_value)
			await _frames(3)
		state.changed = S.values.duplicate(true)
		print("QA changed: ", JSON.stringify(_diff(first, S.values)))
	elif phase == "B":
		var d := _diff(state.changed, S.values)
		if not d.is_empty(): fails.append("after relaunch the changed settings weren't kept: " + "; ".join(d))
		# back to the first-launch values through the screen, row by row
		var first: Dictionary = state.first
		for key in ctl:
			var c: Control = ctl[key]
			if key == "preset" or (c is BaseButton and c.disabled): continue
			if c is HSlider:
				var want := float(first[key])
				# the slider shows the stored value through its own to_ui (render scale and brightness are x100)
				var probe: Variant = S.values[key]
				S.values[key] = first[key]
				ss.refresh()
				var ui_v: float = c.value
				S.values[key] = probe
				ss.refresh()
				_act(c, ui_v)
			else:
				_act(c, _ui_of(c, key, first[key]))
			await _frames(3)
		print("QA after restore, differences from first launch: ", JSON.stringify(_diff(first, S.values)))
	elif phase == "C":
		var d := _diff(state.first, S.values, ["preset"])
		if not d.is_empty(): fails.append("after the round trip and a relaunch, settings differ from first launch: " + "; ".join(d))
		print("QA preset now %s, at first launch %s" % [S.values.preset, state.first.preset])
	var f := FileAccess.open(STATE, FileAccess.WRITE)
	f.store_string(JSON.stringify(state))
	f.close()
	for x in fails: print("QA FAIL ", x)
	print("QA phase %s: %d failures" % [phase, fails.size()])
	ss.queue_free()
	game.quit_to_menu()
	await _frames(5)
	game.delete_world(info.id)
	quit()
