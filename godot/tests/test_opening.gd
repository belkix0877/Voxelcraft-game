extends RefCounted
## The picture the game opens with (ui/opening.gd).

var tree: SceneTree
var was

func setup(t: SceneTree) -> void:
	tree = t
	was = Settings.values.preset

func _open(preset := "medium") -> Opening:
	Settings.values.preset = preset
	var o := Opening.new()
	tree.root.add_child(o)
	Settings.values.preset = was
	return o

func _key(code: Key, down := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = down
	return e

func test_any_key_goes_on() -> String:
	var o := _open()
	var told := [0]
	o.gone.connect(func() -> void: told[0] += 1)
	o._input(_key(KEY_A))
	if o.going: o.free(); return "the click that started the game skips it"
	o.t = 1.0
	o._input(_key(KEY_ALT))
	o._input(_key(KEY_A, false))
	if o.going: o.free(); return "Alt, or letting a key go, skips it"
	o._input(_key(KEY_A))
	o._input(_key(KEY_B))
	if not o.going or told[0] != 1: o.free(); return "a key: going %s, told %d times" % [o.going, told[0]]
	var t0 := Time.get_ticks_msec()
	while is_instance_valid(o) and Time.get_ticks_msec() - t0 < 3000: await tree.process_frame
	if is_instance_valid(o): o.free(); return "it never goes away"
	var again := _open()
	again.t = 1.0
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	again._input(pad)
	var went := again.going
	again.free()
	return "" if went else "a controller's button does nothing"

func test_it_fills_every_window() -> String:
	for w: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(3024, 1964), Vector2(3440, 1440), Vector2(712, 420), Vector2(600, 900)]:
		var to := Opening.fit(w)
		var a := to * Vector2.ZERO
		var b := to * Opening.PIC
		if a.x > 0.01 or a.y > 0.01 or b.x < w.x - 0.01 or b.y < w.y - 0.01: return "in a window of %s it covers %s to %s" % [w, a, b]
		if absf(to.get_scale().x - to.get_scale().y) > 0.001: return "it's stretched"
	return ""

func test_low_keeps_it_still() -> String:
	var low := _open("low")
	var mid := _open("medium")
	low._process(5.0)
	mid._process(5.0)
	var ok := low.moved == 0.0 and mid.moved >= 5.0
	low.free()
	mid.free()
	return "" if ok else "Low moves, or Medium stands still"

func test_the_land_behind_rests_while_hidden() -> String:
	var o := _open()
	var view := tree.root
	var there := [false]
	o.behind = func() -> bool: return there[0]
	for i in 60: o._process(0.02)
	var early := view.disable_3d
	there[0] = true
	o._process(0.02)
	var cold := view.disable_3d
	for i in Opening.WARM: o._process(0.02)
	var rests := view.disable_3d
	o.go()
	for i in 60: o._process(0.001)
	var back := not view.disable_3d
	o.free()
	view.disable_3d = false
	if early or cold: return "it isn't drawn even once before it's seen"
	if not rests: return "it's drawn all the while behind the picture"
	return "" if back else "it isn't drawn when the picture goes"

func test_it_is_in_nobodys_way_once_a_world_opens() -> String:
	var o := _open()
	o.t = 1.0
	var before: int = Game.state
	Game.state = Game.State.LOADING
	o._input(_key(KEY_A))
	var took := o.going
	o._process(0.02)
	var left := o.going
	Game.state = before
	o.free()
	if took: return "it takes a key that was for the world"
	return "" if left else "it stays over the world"
