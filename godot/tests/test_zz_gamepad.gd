extends RefCounted
## End to end on a controller (stage 4d): the real game (main.tscn, a creative world) driven only by
## synthetic joypad events, as a pad would send them: look with the right stick, walk at full and half
## tilt, jump, double-tap A to fly and hold it to rise, dig with RT and place with LT, cycle the hotbar
## with the bumpers, open the inventory with Y and move an item with the virtual cursor, pause with Start,
## change a setting from the menus with the D-pad (and see it saved), switch prompts between pad and
## keyboard, and pull the cable out mid-game.

var tree: SceneTree
var main: Node
var ix: Interaction
var w: VoxelWorld
var p: Player
var ui: UIRoot
var base := Vector3i.ZERO
var saved_settings := {}

func setup(t: SceneTree) -> void:
	tree = t
	saved_settings = Settings.values.duplicate(true)

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _button(b: int, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = b as JoyButton
	e.pressed = pressed
	Input.parse_input_event(e)

func _axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = a as JoyAxis
	e.axis_value = v
	Input.parse_input_event(e)

## parsed input reaches the game on the next process frame; physics frames can come several to one
## process frame when the engine catches up, so waits on input count process frames
func _flush() -> void:
	await tree.process_frame
	await tree.process_frame

func _tap(b: int) -> void:
	_button(b, true)
	await _flush()
	await _frames(1)
	_button(b, false)
	await _flush()

func _focus() -> Control:
	return tree.root.get_viewport().gui_get_focus_owner()

func _slot_rect(kind: String, i: int) -> Rect2:
	for v in ui.container.slot_views:
		if String(v.ref.get("k", "")) == kind and int(v.ref.get("i", -1)) == i:
			return ui.container._vp_rect(v)
	return Rect2()

## walk forward for n physics frames from the middle of the pad; the horizontal distance covered
func _walk(tilt: float, n: int) -> float:
	p.spawn_at(Vector3(base.x + 0.5, base.y, base.z + 4.5))
	p.yaw = 0.0
	await _frames(6)
	var start := Vector2.ZERO
	_axis(JOY_AXIS_LEFT_Y, -tilt)
	await _flush()
	start = Vector2(p.position.x, p.position.z)
	await _frames(n)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	var d := Vector2(p.position.x, p.position.z).distance_to(start)
	await _frames(10)
	return d

func test_pad_plays_the_game() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Pad test", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	if Game.state != Game.State.PLAYING: return "never reached PLAYING"
	var r := await _play(info)
	# clean up whatever happened
	if Game.state != Game.State.MENU:
		if Game.state == Game.State.INVENTORY or Game.state == Game.State.PAUSED:
			Game.set_state(Game.State.PLAYING)
		Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	Pad.set_active(false)
	Settings.values = saved_settings
	Settings.save_settings()
	Settings.apply_input_map()
	await _frames(2)
	return r

func _play(_info: Dictionary) -> String:
	ix = main.interaction
	w = main.world
	p = main.player
	ui = main.ui
	main.mobs.clear()
	await _frames(10)
	# a stone pad high above the terrain, open sky over it
	base = Vector3i(floori(p.position.x), floori(p.position.y) + 14, floori(p.position.z))
	for z in range(-7, 8):
		for x in range(-7, 8):
			w.set_block(base.x + x, base.y - 1, base.z + z, Blocks.STONE)
			for y in range(0, 7):
				w.set_block(base.x + x, base.y + y, base.z + z, Blocks.AIR)
	main.sim.clear()
	p.spawn_at(Vector3(base.x + 0.5, base.y, base.z + 0.5))
	p.flying = false
	await _frames(20)

	# ── the first stick nudge switches the game to the controller ──
	_axis(JOY_AXIS_RIGHT_X, 0.9)
	await _flush()
	await _frames(2)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _flush()
	await _frames(2)
	if not Pad.active: return "the pad never became the active device"

	# ── look: right stick right turns right (yaw falls), down looks down ──
	var yaw0 := p.yaw
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _flush()
	await _frames(20)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _flush()
	await _frames(2)
	if p.yaw > yaw0 - 0.3: return "right stick right turned %.2f rad" % (yaw0 - p.yaw)
	var pitch0 := p.pitch
	_axis(JOY_AXIS_RIGHT_Y, 1.0)
	await _flush()
	await _frames(12)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _flush()
	await _frames(2)
	if p.pitch > pitch0 - 0.2: return "right stick down pitched %.2f rad" % (p.pitch - pitch0)
	p.pitch = 0.0

	# ── walk: half tilt walks slower than full tilt ──
	var full := await _walk(1.0, 40)
	var half := await _walk(0.5, 40)
	print("  pad walk: full tilt %.2f, half tilt %.2f blocks in 40 ticks" % [full, half])
	if full < 1.5: return "full tilt walked only %.2f blocks" % full
	if half > full * 0.75 or half < full * 0.2: return "half tilt walked %.2f vs %.2f at full tilt" % [half, full]

	# ── jump on A ──
	p.spawn_at(Vector3(base.x + 0.5, base.y, base.z + 0.5))
	await tree.create_timer(0.35).timeout   # well clear of a double tap
	await _frames(4)
	var y0 := p.position.y
	var top := y0
	_button(JOY_BUTTON_A, true)
	for i in 12:
		await _frames(1)
		top = maxf(top, p.position.y)
	_button(JOY_BUTTON_A, false)
	await _flush()
	await _frames(40)
	if top - y0 < 0.6: return "A jumped only %.2f blocks" % (top - y0)
	if p.flying: return "a single tap started flying"

	# ── creative: double-tap A to fly, hold A to rise, double-tap again to stop ──
	await tree.create_timer(0.35).timeout
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_A)
	if not p.flying: return "double-tapping A didn't start flying"
	await tree.create_timer(0.35).timeout   # (a third quick tap would be another double tap)
	y0 = p.position.y
	_button(JOY_BUTTON_A, true)
	await _flush()
	await _frames(30)
	_button(JOY_BUTTON_A, false)
	await _flush()
	await _frames(2)
	if p.position.y - y0 < 1.5: return "holding A rose only %.2f blocks" % (p.position.y - y0)
	await tree.create_timer(0.35).timeout
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_A)
	if p.flying: return "double-tapping A again didn't stop flying"
	await _frames(60)

	# ── RT digs the block in front, LT places one ──
	var front := base + Vector3i(0, 0, -2)
	w.set_block(front.x, front.y, front.z, Blocks.STONE)
	p.spawn_at(Vector3(base.x + 0.5, base.y, base.z + 0.5))
	p.yaw = 0.0
	p.pitch = -0.5
	ix.select(0)
	ix.inv.slots[0] = null
	await _frames(6)
	if ix.target.is_empty() or (ix.target.pos as Vector3i) != front: return "not looking at the test block (%s)" % ix.target
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _flush()
	await _frames(4)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _flush()
	await _frames(4)
	if w.get_block(front.x, front.y, front.z) != Blocks.AIR: return "RT didn't break the block"
	ix.inv.slots[0] = Items.mk_stack(Blocks.COBBLE, 16)
	ix.select(0)
	await _frames(4)
	if ix.target.is_empty(): return "nothing to place against"
	var at: Vector3i = (ix.target.pos as Vector3i) + (ix.target.normal as Vector3i)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _flush()
	await _frames(3)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _flush()
	await _frames(4)
	if w.get_block(at.x, at.y, at.z) != Blocks.COBBLE: return "LT didn't place cobblestone at %s" % at

	# ── the bumpers cycle the hotbar (and wrap) ──
	ix.select(0)
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	if ix.selected != 1: return "RB selected slot %d" % ix.selected
	await _tap(JOY_BUTTON_LEFT_SHOULDER)
	await _tap(JOY_BUTTON_LEFT_SHOULDER)
	if ix.selected != 8: return "LB from slot 0 went to %d, expected 8" % ix.selected

	# ── Y opens the inventory; the virtual cursor carries an item from the palette to the hotbar ──
	ix.inv.slots[7] = null
	await _tap(JOY_BUTTON_Y)
	await _frames(3)
	var c = ui.container
	if not c.is_open or Game.state != Game.State.INVENTORY: return "Y didn't open the inventory"
	if not c.vcursor.visible: return "no virtual cursor in the inventory"
	var pal = null
	for v in c.palette_views:
		if (v as Control).is_visible_in_tree() and c._vp_rect(c.palette_scroll).has_point(c._vp_rect(v).get_center()):
			pal = v
			break
	if pal == null: return "no palette item showing"
	c.vcursor.place(c._vp_rect(pal).get_center())
	await _frames(2)
	await _tap(JOY_BUTTON_A)
	if c.logic.cursor == null: return "A on the palette took nothing"
	c.vcursor.place(_slot_rect("inv", 7).get_center())
	await _frames(2)
	await _tap(JOY_BUTTON_A)
	if ix.inv.slots[7] == null or int(ix.inv.slots[7].id) != int(pal.ref.i): return "the item didn't land in hotbar slot 8: %s" % ix.inv.slots[7]
	await _tap(JOY_BUTTON_B)
	if c.is_open or Game.state != Game.State.PLAYING: return "B didn't close the inventory"
	if Input.is_action_pressed("attack") or Input.is_action_pressed("use"): return "a click was left held after closing"

	# ── Start pauses; the D-pad reaches the settings; a slider moves and is saved; B backs out ──
	await _tap(JOY_BUTTON_START)
	if Game.state != Game.State.PAUSED: return "Start didn't pause"
	if _focus() != ui.pause_resume: return "pause menu focus is on %s" % _focus()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	# (the journal's own button, Share, isn't on every controller)
	if _focus() == null or _focus().name != "JournalButton": return "D-pad down went to %s" % _focus()
	await _tap(JOY_BUTTON_A)
	await _frames(2)
	if not ui.journal_screen.is_open: return "A on Field journal didn't open it"
	await _tap(JOY_BUTTON_B)
	if ui.journal_screen.is_open or Game.state != Game.State.PLAYING: return "B didn't close the journal"
	await _tap(JOY_BUTTON_START)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	if _focus() == null or _focus().name != "Friends": return "D-pad down twice went to %s" % _focus()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	if _focus() == null or _focus().name != "SettingsButton": return "D-pad down three times went to %s" % _focus()
	await _tap(JOY_BUTTON_A)
	await _frames(2)
	if ui.current_screen() != "settings": return "A didn't open the settings"
	var s = ui.settings
	for i in 4:
		if s.tabs.current_tab == 1:
			break
		await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	if s.tabs.current_tab != 1: return "RB never reached the Controls tab"
	var f := _focus()
	if f == null or not s.pad_block.is_ancestor_of(f): return "the controller section isn't first on the Controls tab"
	if not (f is HSlider) or f.name != "pad_sensitivity": return "first control is %s" % f
	var sens0 := float(Settings.get_value("pad_sensitivity"))
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	var sens1 := float(Settings.get_value("pad_sensitivity"))
	if sens1 <= sens0: return "D-pad right didn't raise the sensitivity (%.2f → %.2f)" % [sens0, sens1]
	var cfg := ConfigFile.new()
	if cfg.load(Settings.PATH) != OK or not is_equal_approx(float(cfg.get_value("settings", "pad_sensitivity", 0.0)), sens1):
		return "the new sensitivity wasn't saved"
	await _tap(JOY_BUTTON_B)
	if ui.current_screen() != "pause": return "B from the settings went to %s" % ui.current_screen()
	if _focus() == null or _focus().name != "SettingsButton": return "focus not back on Settings (%s)" % _focus()
	await _tap(JOY_BUTTON_B)
	if Game.state != Game.State.PLAYING: return "B on the pause menu didn't resume"

	# ── prompts follow the last device used ──
	Events.emit_event("toast", {"text": "{inventory} to open your bag"})
	await _frames(2)
	if ui.hud.toasts.get_child_count() == 0: return "no toast"
	var last: Node = ui.hud.toasts.get_child(ui.hud.toasts.get_child_count() - 1)
	if last.find_child("Glyph_joy_3", true, false) == null: return "the toast doesn't show the Y glyph"
	var e := InputEventKey.new()
	e.keycode = KEY_KP_9
	e.physical_keycode = KEY_KP_9
	e.pressed = true
	Input.parse_input_event(e)
	var e2 := e.duplicate() as InputEventKey
	e2.pressed = false
	Input.parse_input_event(e2)
	await _frames(2)
	if Pad.active: return "a key press didn't switch back to the keyboard"
	Events.emit_event("toast", {"text": "{inventory} to open your bag"})
	await _frames(2)
	last = ui.hud.toasts.get_child(ui.hud.toasts.get_child_count() - 1)
	if last.find_child("Glyph_joy_3", true, false) != null or last.find_child("Key_*", true, false) == null:
		return "the keyboard toast still shows a pad glyph"

	# ── pulling the cable out mid-game pauses; plugging it back in says so ──
	_axis(JOY_AXIS_RIGHT_X, 0.9)
	await _flush()
	await _frames(2)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _flush()
	await _frames(2)
	if not Pad.active: return "the pad didn't come back"
	Input.joy_connection_changed.emit(0, false)
	await _frames(2)
	if Game.state != Game.State.PAUSED: return "unplugging didn't pause"
	if not Pad.disconnected_in_play: return "the disconnect wasn't noted"
	if not ui.pause_info.text.contains("Controller disconnected"): return "pause menu says %s" % ui.pause_info.text
	Input.joy_connection_changed.emit(0, true)
	await _frames(2)
	if Game.state != Game.State.PAUSED: return "plugging back in unpaused by itself"
	await _tap(JOY_BUTTON_START)
	if Game.state != Game.State.PLAYING: return "Start didn't resume after reconnecting"
	if Pad.disconnected_in_play: return "the disconnect flag stayed set"
	return ""
