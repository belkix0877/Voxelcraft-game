extends Node
## Game controllers (Xbox, PlayStation and Switch Pro layouts through Godot's SDL mapping).
##   - Which device was used last: `active` is true while the pad is in use and false again as soon as the
##     keyboard or mouse is; every switch is announced as "input_device_changed" {pad, family}. Prompts,
##     the mouse cursor and menu focus follow it.
##   - The triggers become the virtual buttons 120 (left) / 121 (right) with a little hysteresis, so every
##     action (fire, place, aim...) is a clean button press whatever it is bound to.
##   - Stick shaping: radial deadzone, response curve, sensitivity, invert, optional turn boost and a light
##     aim assist (looking slows over a creature, from "crosshair_on_mob"). Player asks look_delta() and
##     move_vector().
##   - Menus: the left stick and a held D-pad step through focusable controls (ui_up/down/left/right with
##     a repeat), except while a virtual-cursor screen is open (`cursor_mode`).
##   - Vibration from gameplay events (hurt, explosions, gunfire, landings, tricks, the boss's roar).
##   - Hot-plugging: "pad_connection" {device, connected, name}; losing the pad in play pauses the game.

const VIRTUAL_DEVICE := 99          # mouse events made by the virtual cursor (they don't switch to the mouse)
const BTN_LT := 120
const BTN_RT := 121
const TRIGGER_ON := 0.35
const TRIGGER_OFF := 0.2
const LOOK_YAW_DPS := 270.0         # turn rate at full tilt and 100% sensitivity
const LOOK_PITCH_RATIO := 0.72      # looking up and down is a little slower than turning
const AIM_SLOWDOWN := 0.62          # look speed over a creature with aim assist on
const TURN_BOOST := 0.6             # extra turn speed after holding the stick all the way for a moment
const OUTER_ZONE := 0.06            # the last bit of travel already counts as full tilt
const NAV_DELAY := 0.38
const NAV_REPEAT := 0.085
const CURVES := {"linear": 1.0, "standard": 1.8, "precise": 2.6}
const NAV := [["ui_up", Vector2.UP, "_dpad_u"], ["ui_down", Vector2.DOWN, "_dpad_d"], ["ui_left", Vector2.LEFT, "_dpad_l"], ["ui_right", Vector2.RIGHT, "_dpad_r"]]

var active := false                 # the pad is the device in use
var device := 0                     # the pad in use (or the first one connected)
var family := "xbox"                # its layout, from its name: xbox | ps | nintendo
var pad_name := ""
var aim_on_target := false          # the crosshair is on a creature ("crosshair_on_mob")
var cursor_mode := false            # a screen with a virtual cursor is open: the sticks don't navigate menus
var disconnected_in_play := false   # the pad went away while playing (the pause menu says so)
var last_rumble := {}               # the last vibration asked for: {weak, strong, seconds} (tests)
var _assist := 1.0
var _boost := 0.0
var _boost_hold := 0.0
var _trig := [false, false]
var _nav_dir := Vector2.ZERO
var _nav_t := 0.0
var _dpad_t := {}                   # ui action -> time until its next repeat
var _mouse_travel := 0.0
var _rumble_until := 0
var _rumble_level := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_actions()
	get_window().window_input.connect(_on_any_input)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		_set_device(int(pads[0]))
	Events.on("player_hurt", _on_hurt)
	Events.on("sfx", _on_sfx)
	Events.on("player_landed", _on_landed)
	Events.on("trick_landed", _on_trick)
	Events.on("crosshair_on_mob", func(d: Dictionary) -> void: aim_on_target = bool(d.get("on", false)))
	Events.on("setting_changed", func(d: Dictionary) -> void:
		if String(d.get("key", "")) == "pad_glyphs":
			_announce())

## internal actions the pad reads (raw strengths), and menu navigation without the sticks' own events
## (Pad repeats them at a steady pace instead of on every tiny stick movement)
func _setup_actions() -> void:
	var axes := {
		"_pad_lt": [JOY_AXIS_TRIGGER_LEFT, 1.0], "_pad_rt": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
		"_ls_l": [JOY_AXIS_LEFT_X, -1.0], "_ls_r": [JOY_AXIS_LEFT_X, 1.0], "_ls_u": [JOY_AXIS_LEFT_Y, -1.0], "_ls_d": [JOY_AXIS_LEFT_Y, 1.0],
		"_rs_l": [JOY_AXIS_RIGHT_X, -1.0], "_rs_r": [JOY_AXIS_RIGHT_X, 1.0], "_rs_u": [JOY_AXIS_RIGHT_Y, -1.0], "_rs_d": [JOY_AXIS_RIGHT_Y, 1.0],
	}
	for a in axes:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.05)
		InputMap.action_erase_events(a)
		var e := InputEventJoypadMotion.new()
		e.device = -1
		e.axis = axes[a][0]
		e.axis_value = axes[a][1]
		InputMap.action_add_event(a, e)
	var buttons := {"_dpad_u": JOY_BUTTON_DPAD_UP, "_dpad_d": JOY_BUTTON_DPAD_DOWN, "_dpad_l": JOY_BUTTON_DPAD_LEFT, "_dpad_r": JOY_BUTTON_DPAD_RIGHT}
	for a in buttons:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		InputMap.action_erase_events(a)
		var b := InputEventJoypadButton.new()
		b.device = -1
		b.button_index = buttons[a]
		InputMap.action_add_event(a, b)
	for a in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)
	# A accepts and B cancels in every menu and popup list
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var has := false
		for e in InputMap.action_get_events(String(pair[0])):
			if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == pair[1]:
				has = true
		if not has:
			var jb := InputEventJoypadButton.new()
			jb.device = -1
			jb.button_index = pair[1]
			InputMap.action_add_event(String(pair[0]), jb)

# ── which device ──
func _on_any_input(e: InputEvent) -> void:
	if e is InputEventJoypadButton:
		if (e as InputEventJoypadButton).pressed:
			_use_pad(e.device)
	elif e is InputEventJoypadMotion:
		var m := e as InputEventJoypadMotion
		var lim := 0.45 if m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT else maxf(0.4, deadzone() + 0.2)
		if absf(m.axis_value) > lim:
			_use_pad(e.device)
	elif e is InputEventKey:
		if (e as InputEventKey).pressed:
			_use_kbm()
	elif e is InputEventMouseButton:
		if e.device != VIRTUAL_DEVICE and (e as InputEventMouseButton).pressed:
			_use_kbm()
	elif e is InputEventMouseMotion:
		if e.device != VIRTUAL_DEVICE and active:
			# a bump of the desk isn't a switch: the mouse has to really move
			_mouse_travel += (e as InputEventMouseMotion).relative.length()
			if _mouse_travel > 24.0:
				_use_kbm()

func _use_pad(dev: int) -> void:
	_mouse_travel = 0.0
	if dev != device and dev >= 0:
		_set_device(dev)
	if not active:
		active = true
		_announce()

func _use_kbm() -> void:
	_mouse_travel = 0.0
	if active:
		active = false
		_announce()

func _set_device(dev: int) -> void:
	device = dev
	pad_name = Input.get_joy_name(dev)
	var before := family
	family = detect_family(pad_name)
	if active and before != family:
		_announce()

func _announce() -> void:
	Events.emit_event("input_device_changed", {"pad": active, "family": glyph_family()})

## the layout a pad's name suggests
static func detect_family(joy_name: String) -> String:
	var n := joy_name.to_lower()
	for k in ["xbox", "xinput", "microsoft"]:
		if n.contains(k): return "xbox"
	for k in ["playstation", "dualshock", "dualsense", "ps3", "ps4", "ps5", "sony", "wireless controller"]:
		if n.contains(k): return "ps"
	for k in ["nintendo", "switch", "pro controller", "joy-con", "joycon"]:
		if n.contains(k): return "nintendo"
	return "xbox"

## the button prompts to draw: the setting, or the connected pad's layout
func glyph_family() -> String:
	var s := String(Settings.get_value("pad_glyphs"))
	return s if s == "xbox" or s == "ps" or s == "nintendo" else family

func is_connected_pad() -> bool:
	return not Input.get_connected_joypads().is_empty()

## for tests and the settings screen: pretend the pad (or the keyboard) was just used
func set_active(on: bool) -> void:
	if on: _use_pad(device)
	else: _use_kbm()

# ── hot-plugging ──
func _on_joy_connection_changed(dev: int, connected: bool) -> void:
	var joy_name := Input.get_joy_name(dev) if connected else pad_name
	if connected:
		if Input.get_connected_joypads().size() <= 1 or not active:
			_set_device(dev)
		disconnected_in_play = false
		Events.emit_event("toast", {"text": "Controller connected: %s" % (joy_name if joy_name != "" else "controller")})
	else:
		var was_in_use := active and dev == device
		var pads := Input.get_connected_joypads()
		pads.erase(dev)
		if not pads.is_empty():
			_set_device(int(pads[0]))
		elif active:
			_use_kbm()
		if was_in_use and Game.state == Game.State.PLAYING:
			disconnected_in_play = true
			Game.set_state(Game.State.PAUSED)
		Events.emit_event("toast", {"text": "Controller disconnected", "kind": "warn"})
	Events.emit_event("pad_connection", {"device": dev, "connected": connected, "name": joy_name})

# ── every frame: triggers, menu navigation, aim assist ──
func _process(dt: float) -> void:
	_update_triggers()
	_update_nav(dt)
	var want := AIM_SLOWDOWN if (aim_on_target and bool(Settings.get_value("pad_aim_assist")) and Game.is_playing()) else 1.0
	_assist = lerpf(_assist, want, 1.0 - exp(-12.0 * dt))

func _update_triggers() -> void:
	for i in 2:
		var v := Input.get_action_raw_strength("_pad_lt" if i == 0 else "_pad_rt")
		if not _trig[i] and v >= TRIGGER_ON:
			_trig[i] = true
			_send_button(BTN_LT + i, true, v)
		elif _trig[i] and v <= TRIGGER_OFF:
			_trig[i] = false
			_send_button(BTN_LT + i, false, v)

func _send_button(index: int, pressed: bool, pressure: float) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = index as JoyButton
	e.pressed = pressed
	e.pressure = pressure
	Input.parse_input_event(e)

func nav_allowed() -> bool:
	return active and not cursor_mode and Game.state != Game.State.PLAYING

func _update_nav(dt: float) -> void:
	if not nav_allowed():
		_nav_dir = Vector2.ZERO
		_dpad_t.clear()
		return
	# left stick: the stronger axis steps, then repeats while held
	var v := Input.get_vector("_ls_l", "_ls_r", "_ls_u", "_ls_d", 0.0)
	var dir := Vector2.ZERO
	var on_lim := 0.3 if _nav_dir != Vector2.ZERO else 0.55
	if v.length() > on_lim:
		dir = Vector2(signf(v.x), 0) if absf(v.x) > absf(v.y) else Vector2(0, signf(v.y))
	if dir != _nav_dir:
		_nav_dir = dir
		_nav_t = NAV_DELAY
		if dir != Vector2.ZERO:
			_send_nav_dir(dir)
	elif dir != Vector2.ZERO:
		_nav_t -= dt
		if _nav_t <= 0.0:
			_nav_t = NAV_REPEAT
			_send_nav_dir(dir)
	# a held D-pad repeats (its first press already navigated through ui_*)
	for n in NAV:
		var a := String(n[0])
		if Input.is_action_pressed(String(n[2])):
			if not _dpad_t.has(a):
				_dpad_t[a] = NAV_DELAY
			else:
				_dpad_t[a] = float(_dpad_t[a]) - dt
				if float(_dpad_t[a]) <= 0.0:
					_dpad_t[a] = NAV_REPEAT
					send_nav(a)
		else:
			_dpad_t.erase(a)

func _send_nav_dir(dir: Vector2) -> void:
	for n in NAV:
		if n[1] == dir:
			send_nav(String(n[0]))

## one step of menu navigation (ui_up/down/left/right)
func send_nav(action: String) -> void:
	for pressed in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = pressed
		Input.parse_input_event(e)

# ── sticks ──
func deadzone() -> float:
	return clampf(float(Settings.get_value("pad_deadzone")), 0.02, 0.6)

## a stick with a radial deadzone and a response curve: direction kept, magnitude 0..1
static func shape(v: Vector2, dz: float, expo: float) -> Vector2:
	var m := v.length()
	if m <= dz:
		return Vector2.ZERO
	var k := clampf((m - dz) / maxf(0.05, 1.0 - dz - OUTER_ZONE), 0.0, 1.0)
	var out := v / m * pow(k, expo)
	# pushing almost straight along one axis shouldn't drift along the other
	if absf(v.x) < dz * 0.5: out.x = 0.0
	if absf(v.y) < dz * 0.5: out.y = 0.0
	return out

func right_stick() -> Vector2:
	return Input.get_vector("_rs_l", "_rs_r", "_rs_u", "_rs_d", 0.0)

func left_stick() -> Vector2:
	return Input.get_vector("_ls_l", "_ls_r", "_ls_u", "_ls_d", 0.0)

## walking: keyboard and left stick together; x strafe (right +), y forward (+). Partial tilt walks slower.
func move_vector() -> Vector2:
	var v := Input.get_vector("move_left", "move_right", "move_back", "move_forward", deadzone())
	var l := v.length()
	if l > 0.0:
		v = v / l * minf(1.0, l / (1.0 - OUTER_ZONE))
	return v

## how far to turn this frame, in radians: x yaw (right +), y pitch (down +, invert applied).
## `zoom` is the field-of-view factor (aiming down sights turns slower).
func look_delta(dt: float, zoom := 1.0) -> Vector2:
	var expo := float(CURVES.get(String(Settings.get_value("pad_curve")), 1.8))
	var s := shape(right_stick(), deadzone(), expo)
	if s == Vector2.ZERO:
		_boost = 0.0
		_boost_hold = 0.0
		return Vector2.ZERO
	# turn boost (setting): holding the stick all the way sideways speeds the turn up after a moment
	if bool(Settings.get_value("pad_turn_boost")) and absf(s.x) > 0.95:
		_boost_hold += dt
		if _boost_hold > 0.18:
			_boost = minf(1.0, _boost + dt / 0.35)
	else:
		_boost_hold = 0.0
		_boost = maxf(0.0, _boost - dt / 0.12)
	var rate := deg_to_rad(LOOK_YAW_DPS) * float(Settings.get_value("pad_sensitivity")) * _assist * clampf(zoom, 0.3, 1.0)
	var inv := -1.0 if bool(Settings.get_value("pad_invert_y")) else 1.0
	return Vector2(s.x * rate * (1.0 + TURN_BOOST * _boost) * dt, s.y * rate * LOOK_PITCH_RATIO * inv * dt)

## 1 normally, lower while aim assist is slowing the look down
func assist_factor() -> float:
	return _assist

# ── vibration ──
## a rumble on the pad in use (only while it is the device in use, and if the setting allows)
func rumble(weak: float, strong: float, seconds: float) -> void:
	if not active or not bool(Settings.get_value("pad_vibration")):
		return
	var k := clampf(float(Settings.get_value("pad_vibration_strength")), 0.0, 1.0)
	if k <= 0.0:
		return
	var level := maxf(weak, strong) * k
	var now := Time.get_ticks_msec()
	# a weaker buzz doesn't cut a stronger one short
	if now < _rumble_until and level < _rumble_level * 0.8:
		return
	_rumble_until = now + int(seconds * 1000.0)
	_rumble_level = level
	last_rumble = {"weak": clampf(weak * k, 0.0, 1.0), "strong": clampf(strong * k, 0.0, 1.0), "seconds": seconds}
	if Input.get_connected_joypads().has(device):
		Input.start_joy_vibration(device, last_rumble.weak, last_rumble.strong, seconds)

func stop_rumble() -> void:
	Input.stop_joy_vibration(device)
	_rumble_until = 0

func _on_hurt(d: Dictionary) -> void:
	var a := clampf(float(d.get("amount", 1.0)) / 8.0, 0.2, 1.0)
	rumble(0.3 + 0.45 * a, 0.2 + 0.7 * a, 0.12 + 0.2 * a)

func _on_landed(d: Dictionary) -> void:
	var fall := float(d.get("fall", 0.0))
	if fall > 3.2:
		rumble(0.15, minf(0.6, fall * 0.05), 0.09)

func _on_trick(d: Dictionary) -> void:
	if bool(d.get("bailed", false)):
		rumble(0.5, 0.6, 0.25)
	else:
		rumble(0.35, 0.12, 0.1)

func _on_sfx(d: Dictionary) -> void:
	if not active:
		return
	var n := String(d.get("name", ""))
	if n.begins_with("gun_"):
		var vol := float(d.get("vol", 1.0))
		var heavy := n == "gun_scatter" or n == "gun_longrifle"
		rumble(0.3 * vol, (0.45 if heavy else 0.18) * vol, 0.08 if not heavy else 0.14)
	elif n == "boom":
		var k := _nearness(d, 30.0)
		if k > 0.05:
			rumble(0.6 * k, k, 0.3 + 0.3 * k)
	elif n == "roar":
		var k := _nearness(d, 45.0)
		if k > 0.05:
			rumble(0.35 * k, 0.1 * k, 0.6)

## 1 at the camera, 0 at `reach` blocks or more (sounds without a position count as close)
func _nearness(d: Dictionary, reach: float) -> float:
	if not d.has("pos"):
		return 0.8
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var p := Vector3(d.pos) if (d.pos is Vector3 or d.pos is Vector3i) else cam.global_position
	return clampf(1.0 - cam.global_position.distance_to(p) / reach, 0.0, 1.0)
