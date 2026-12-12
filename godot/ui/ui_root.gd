class_name UIRoot
extends CanvasLayer
## The whole user interface: title, world list, create world, loading, pause, settings, HUD, container
## screens (inventory, crafting table, furnace, chest, creative), the death screen and confirm dialogs.
## The main scene only does `var ui := UIRoot.new(); add_child(ui)`.
## It follows Game.state ("state_changed"), sets the mouse mode, owns the Escape key, and reads the HUD
## events "hud_hotbar", "hud_vitals", "player_hurt", "hud_debug", "hud_info", "hud_hidden", "toast" and
## "loading_progress", plus "open_container", "inventory_changed" and "player_died". It sends
## "container_closed", "drop_stack" and "respawn_requested" (see PLAN.md, contracts between systems).

const ThemeBuilder := preload("res://ui/theme.gd")
const W := preload("res://ui/widgets.gd")
const HudScript := preload("res://ui/hud.gd")
const SettingsScript := preload("res://ui/settings_screen.gd")
const BackdropScript := preload("res://ui/backdrop.gd")
const LogoScript := preload("res://ui/logo.gd")
const ItemIcon := preload("res://ui/item_icon.gd")
const ContainerScript := preload("res://ui/container_screen.gd")
const DeathScript := preload("res://ui/death_screen.gd")

const TAGLINE := "Dig down, build up, last the night."
## screens drawn over a dimmed background
const DIMMED := ["worlds", "create", "settings", "pause", "container"]
const DIFFICULTY_NAMES := {"peaceful": "Peaceful", "easy": "Easy", "normal": "Normal", "hard": "Hard"}
const DIFFICULTY_HINTS := {
	"peaceful": "No monsters. Health comes back on its own.",
	"easy": "Fewer, weaker monsters. Hunger never takes your last hearts.",
	"normal": "The night is dangerous. Starving can bring you to half a heart.",
	"hard": "Monsters hit hard and starving can kill you.",
}

## draw the scrolling block landscape behind the menus (turn off if the main scene renders a world there)
var show_backdrop := true:
	set(v):
		show_backdrop = v
		_update_layers()

var root: Control
var backdrop: BackdropScript
var hud: HudScript
var dim: ColorRect
var screens := {}                    # name -> Control
var stack: Array[String] = []        # open screens, top = visible
var settings: SettingsScript
var hud_hidden := false
var gui_scale := 1.0

# title
var logo: LogoScript
# world list
var world_list: VBoxContainer
var world_empty: Label
var worlds: Array = []
var selected_world := -1
var world_group := ButtonGroup.new()
var btn_play: Button
var btn_delete: Button
var worlds_panel: PanelContainer
# create
var create_name: LineEdit
var create_seed: LineEdit
var create_mode := "survival"
var mode_hint: Label
var mode_buttons := {}
var create_difficulty := "normal"
var difficulty_buttons := {}
var difficulty_hint: Label
var keep_inventory: CheckButton
# container screens and death
var container: ContainerScript
var death: DeathScript
# loading
var load_bar: ProgressBar
var load_text: Label
var load_title: Label
# pause
var pause_info: Label
var info := {}                       # last "hud_info"
# modal
var modal: Control
var modal_text: Label
var modal_ok: Button
var modal_cancel: Button
var _modal_ok_cb := Callable()
var _modal_cancel_cb := Callable()

var _listeners := {}

func _init() -> void:
	name = "UIRoot"
	layer = 10

func _ready() -> void:
	root = Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = ThemeBuilder.build()
	add_child(root)

	backdrop = BackdropScript.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	hud = HudScript.new()
	root.add_child(hud)
	dim = ColorRect.new()
	dim.color = Color(0.055, 0.05, 0.043, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	_add_screen("title", _build_title())
	_add_screen("worlds", _build_worlds())
	_add_screen("create", _build_create())
	_add_screen("loading", _build_loading())
	_add_screen("pause", _build_pause())
	settings = SettingsScript.new()
	settings.confirm = confirm
	settings.back_requested.connect(back)
	_add_screen("settings", settings)
	container = ContainerScript.new()
	container.close_requested.connect(close_container)
	_add_screen("container", container)
	death = DeathScript.new()
	death.respawn_pressed.connect(_on_respawn)
	death.title_pressed.connect(_on_death_title)
	_add_screen("death", death)
	_build_modal()

	_listen("state_changed", _on_state_changed)
	_listen("loading_progress", _on_loading_progress)
	_listen("hud_hotbar", func(d: Dictionary) -> void: hud.on_hotbar(d))
	_listen("hud_debug", func(d: Dictionary) -> void: hud.on_debug(d))
	_listen("hud_info", _on_hud_info)
	_listen("hud_hidden", func(d: Dictionary) -> void:
		hud_hidden = bool(d.get("hidden", false))
		_update_layers())
	_listen("toast", func(d: Dictionary) -> void: hud.toast(d))
	_listen("item_picked_up", func(d: Dictionary) -> void: hud.pickup(d))
	_listen("hud_fade", func(d: Dictionary) -> void: hud.fade(d))
	_listen("hud_ammo", func(d: Dictionary) -> void: hud.ammo(d))
	_listen("hud_vitals", func(d: Dictionary) -> void:
		hud.on_vitals(d)
		container.set_vitals(d))
	_listen("player_hurt", func(d: Dictionary) -> void: hud.on_hurt(d))
	_listen("open_container", open_container)
	_listen("inventory_changed", _on_inventory_changed)
	_listen("player_died", _on_player_died)
	_listen("setting_changed", _on_setting_changed)

	gui_scale = float(Settings.get_value("gui_scale"))
	get_viewport().size_changed.connect(_layout)
	_layout()
	_enter_state(Game.state)

func _exit_tree() -> void:
	for ev in _listeners:
		Events.off(ev, _listeners[ev])
	_listeners.clear()

func _listen(ev: String, fn: Callable) -> void:
	_listeners[ev] = fn
	Events.on(ev, fn)

func _add_screen(id: String, s: Control) -> void:
	s.visible = false
	screens[id] = s
	root.add_child(s)

# ── layout and GUI scale ──
func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var k := gui_scale * dpi_scale()
	scale = Vector2(k, k)
	root.position = Vector2.ZERO
	root.size = vp / k
	var area := root.size
	if logo:
		logo.px = clampi(int(minf(area.x - 80.0, 900.0) / 59.0), 5, 15)
	if worlds_panel:
		worlds_panel.custom_minimum_size = Vector2(minf(640.0, area.x - 32.0), minf(560.0, area.y - 32.0))
	settings.fit(area)
	container.fit(area)

## a Retina / high-DPI screen has 2× the pixels: menus grow with it so they keep their size
static func dpi_scale() -> float:
	if DisplayServer.get_name() == "headless":
		return 1.0
	return maxf(1.0, DisplayServer.screen_get_scale(DisplayServer.window_get_current_screen()))

func set_gui_scale(s: float) -> void:
	gui_scale = clampf(s, 0.5, 2.0)
	_layout()

func _on_setting_changed(d: Dictionary) -> void:
	var key := String(d.get("key", ""))
	if key == "gui_scale":
		set_gui_scale(float(d.get("value", 1.0)))
	elif key == "show_fps" or key == "show_coords":
		hud.update_readouts()

# ── screen stack ──
func current_screen() -> String:
	return stack[-1] if not stack.is_empty() else ""

func is_screen_visible(id: String) -> bool:
	return screens.has(id) and (screens[id] as Control).visible

func show_screen(id: String) -> void:
	_set_stack([id])

## open a screen on top of the current one (Back returns to it)
func push_screen(id: String) -> void:
	if current_screen() == id:
		return
	stack.append(id)
	_on_screen_opened(id)
	_update_layers()

## back one screen; from the pause menu this resumes the game
func back() -> void:
	if current_screen() == "settings":
		settings.cancel_capture()
	if stack.size() > 1:
		stack.pop_back()
		_on_screen_opened(current_screen())
		_update_layers()
	elif current_screen() == "pause":
		Game.set_state(Game.State.PLAYING)

func _set_stack(ids: Array) -> void:
	stack.clear()
	for id in ids:
		stack.append(String(id))
	if not stack.is_empty():
		_on_screen_opened(current_screen())
	_update_layers()

func _on_screen_opened(id: String) -> void:
	match id:
		"worlds": refresh_worlds()
		"create": _reset_create()
		"settings": settings.refresh()
		"pause": _refresh_pause()

func _update_layers() -> void:
	if root == null:
		return
	var top := current_screen()
	for id in screens:
		(screens[id] as Control).visible = id == top
	var menu_state := Game.state == Game.State.MENU or Game.state == Game.State.LOADING
	backdrop.visible = show_backdrop and menu_state
	backdrop.set_process(backdrop.visible)
	dim.visible = DIMMED.has(top)
	hud.visible = not hud_hidden and (Game.state == Game.State.PLAYING or Game.state == Game.State.INVENTORY)
	hud.set_overlaid(top == "container")
	if modal and modal.visible and top == "":
		modal.visible = false
	# drop focus left on a hidden screen (Tab / arrow keys pick it up again on the visible one)
	var owner_focus := root.get_viewport().gui_get_focus_owner() if root.is_inside_tree() else null
	if owner_focus and not owner_focus.is_visible_in_tree():
		owner_focus.release_focus()

func _focus_later(c: Control) -> void:
	_grab_focus_safe.call_deferred(c)

func _grab_focus_safe(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
		c.grab_focus()

# ── game state ──
func _on_state_changed(d: Dictionary) -> void:
	_enter_state(int(d.get("to", Game.state)))

func _enter_state(to: int) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if to == Game.State.PLAYING else Input.MOUSE_MODE_VISIBLE
	_close_modal()
	settings.cancel_capture()
	# leaving the inventory any other way (death, quitting) still puts the grid and cursor back
	if to != Game.State.INVENTORY and container.is_open:
		_finish_close()
	match to:
		Game.State.MENU:
			show_screen("title")
		Game.State.LOADING:
			_reset_loading()
			show_screen("loading")
		Game.State.PAUSED:
			show_screen("pause")
		Game.State.INVENTORY:
			_set_stack(["container"] if container.is_open else [])
		Game.State.DEAD:
			if not is_screen_visible("death"):
				death.set_info("", null, Game.keep_inventory())
				show_screen("death")
				death.begin()
		_:
			_set_stack([])

# ── input: Escape and key capture ──
func _input(event: InputEvent) -> void:
	if settings and settings.is_capturing() and is_screen_visible("settings"):
		if settings.capture_event(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE):
			if handle_escape():
				get_viewport().set_input_as_handled()

## what Escape does in the current state; returns true if it was used
func handle_escape() -> bool:
	if modal.visible:
		_modal_answer(false)
		return true
	match Game.state:
		Game.State.PLAYING:
			Game.set_state(Game.State.PAUSED)
			return true
		Game.State.INVENTORY:
			if container.is_open:
				close_container()
			else:
				Game.set_state(Game.State.PLAYING)
			return true
		Game.State.DEAD:
			return true   # no pause menu while dead: the death screen has the choices
		Game.State.PAUSED:
			back()
			return true
		Game.State.MENU:
			if container.is_open:
				close_container()
				return true
			if stack.size() > 1:
				W.click()
				back()
				return true
	return false

func _notification(what: int) -> void:
	# alt-tab while playing opens the pause menu instead of leaving the game running uncaptured
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and Game.state == Game.State.PLAYING:
		Game.set_state(Game.State.PAUSED)

# ── title ──
func _build_title() -> Control:
	var s := W.screen("Title")
	var col := W.vbox(6)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	W.center_in(s, col)
	logo = LogoScript.new()
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(logo)
	var tag := W.label(TAGLINE, "BoneLabel", HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(tag)
	col.add_child(W.spacer(16))
	var p := W.panel()
	p.custom_minimum_size.x = 400
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(p)
	var v := W.vbox(10)
	p.add_child(v)
	var play := W.button("Singleplayer", "PrimaryButton", func() -> void: push_screen("worlds"), 54)
	play.name = "Singleplayer"
	play.add_theme_font_size_override("font_size", 21)
	v.add_child(play)
	var set_b := W.button("Settings", "", open_settings)
	set_b.name = "SettingsButton"
	v.add_child(set_b)
	var quit := W.button("Quit game", "", func() -> void: get_tree().quit())
	quit.name = "Quit"
	v.add_child(quit)

	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	var foot := W.label("Voxelcraft %s" % version, "BoneHint")
	foot.name = "Version"
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	foot.offset_left = 14
	foot.offset_bottom = -10
	s.add_child(foot)
	var keys := W.label("WASD move  ·  Space jump  ·  E inventory  ·  Esc menu", "BoneHint", HORIZONTAL_ALIGNMENT_RIGHT)
	keys.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	keys.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	keys.offset_right = -14
	keys.offset_bottom = -10
	s.add_child(keys)
	return s

func open_settings() -> void:
	push_screen("settings")

# ── world list ──
func _build_worlds() -> Control:
	var s := W.screen("Worlds")
	worlds_panel = W.panel()
	W.center_in(s, worlds_panel)
	var v := W.vbox(12)
	worlds_panel.add_child(v)
	v.add_child(W.label("Select world", "HeadingLabel"))
	var inset := W.panel("InsetPanel")
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(inset)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inset.add_child(sc)
	var holder := W.vbox(0)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(holder)
	world_list = W.vbox(6)
	world_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(world_list)
	world_empty = W.label("No worlds yet.\nCreate one to start playing!", "RowSub", HORIZONTAL_ALIGNMENT_CENTER)
	world_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	world_empty.add_theme_font_size_override("font_size", 17)
	holder.add_child(world_empty)

	btn_play = W.button("Play selected world", "PrimaryButton", play_selected, 50)
	btn_play.name = "PlayWorld"
	v.add_child(btn_play)
	var row := W.hbox(10)
	v.add_child(row)
	var create := W.button("Create new world", "", func() -> void: push_screen("create"))
	create.name = "CreateWorld"
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(create)
	btn_delete = W.button("Delete", "DangerButton", _ask_delete)
	btn_delete.name = "DeleteWorld"
	btn_delete.custom_minimum_size.x = 150
	row.add_child(btn_delete)
	var back_b := W.button("Back", "", back)
	back_b.name = "Back"
	back_b.custom_minimum_size.x = 150
	row.add_child(back_b)
	return s

func refresh_worlds() -> void:
	worlds = Game.list_worlds()
	for c in world_list.get_children():
		world_list.remove_child(c)
		c.queue_free()
	world_group = ButtonGroup.new()
	for i in worlds.size():
		world_list.add_child(_world_row(i, worlds[i]))
	world_empty.visible = worlds.is_empty()
	select_world(0 if not worlds.is_empty() else -1)

func _world_row(i: int, w: Dictionary) -> Button:
	var b := Button.new()
	b.name = "World%d" % i
	b.theme_type_variation = "RowButton"
	b.toggle_mode = true
	b.button_group = world_group
	b.custom_minimum_size.y = 68
	b.focus_mode = Control.FOCUS_ALL
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void:
		W.click()
		select_world(i))
	b.gui_input.connect(func(e: InputEvent) -> void:
		var m := e as InputEventMouseButton
		if m and m.double_click and m.button_index == MOUSE_BUTTON_LEFT:
			select_world(i)
			play_selected())
	var h := W.hbox(14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -12
	b.add_child(h)
	var mode := String(w.get("mode", "survival"))
	var icon: Control = ItemIcon.new()
	icon.custom_minimum_size = Vector2(44, 44)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.item_id = 1 if mode != "creative" else 60
	h.add_child(icon)
	var txt := W.vbox(2)
	txt.alignment = BoxContainer.ALIGNMENT_CENTER
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(txt)
	var title := W.label(String(w.get("name", "World")), "RowTitle")
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	txt.add_child(title)
	var played := W.time_ago(int(w.get("last_played", 0)))
	var rules: Dictionary = w.get("rules", {}) if w.get("rules", {}) is Dictionary else {}
	var parts: Array[String] = [mode.capitalize(), DIFFICULTY_NAMES.get(String(rules.get("difficulty", "normal")), "Normal")]
	if bool(rules.get("keep_inventory", false)):
		parts.append("Keep inventory")
	parts.append("Last played %s" % played)
	var sub := W.label("  ·  ".join(parts), "RowSub")
	sub.name = "Sub"
	txt.add_child(sub)
	return b

func select_world(i: int) -> void:
	selected_world = i if i >= 0 and i < worlds.size() else -1
	var rows := world_list.get_children()
	for r in rows.size():
		(rows[r] as Button).set_pressed_no_signal(r == selected_world)
	btn_play.disabled = selected_world < 0
	btn_delete.disabled = selected_world < 0

func play_selected() -> void:
	if selected_world < 0 or selected_world >= worlds.size():
		return
	var w: Dictionary = worlds[selected_world]
	Game.play_world(w)

func _ask_delete() -> void:
	if selected_world < 0:
		return
	var w: Dictionary = worlds[selected_world]
	var do_delete := func() -> void:
		Game.delete_world(String(w.get("id", "")))
		refresh_worlds()
	confirm("Delete \"%s\"?\nIt will be gone forever (a long time!)." % String(w.get("name", "World")), "Delete", do_delete, true)

# ── create world ──
func _build_create() -> Control:
	var s := W.screen("Create")
	var p := W.panel()
	p.custom_minimum_size.x = 500
	W.center_in(s, p)
	var v := W.vbox(8)
	p.add_child(v)
	v.add_child(W.label("Create new world", "HeadingLabel"))
	v.add_child(W.spacer(4))
	v.add_child(W.label("WORLD NAME", "FieldLabel"))
	create_name = LineEdit.new()
	create_name.name = "WorldName"
	create_name.max_length = 40
	create_name.custom_minimum_size.y = 42
	create_name.text_submitted.connect(func(_t: String) -> void: create_world())
	v.add_child(create_name)
	v.add_child(W.spacer(4))
	v.add_child(W.label("SEED", "FieldLabel"))
	create_seed = LineEdit.new()
	create_seed.name = "Seed"
	create_seed.max_length = 40
	create_seed.placeholder_text = "Leave blank for a random world"
	create_seed.custom_minimum_size.y = 42
	create_seed.text_submitted.connect(func(_t: String) -> void: create_world())
	v.add_child(create_seed)
	v.add_child(W.spacer(4))
	v.add_child(W.label("GAME MODE", "FieldLabel"))
	var seg := W.hbox(0)
	v.add_child(seg)
	var group := ButtonGroup.new()
	for m in [["survival", "Survival"], ["creative", "Creative"]]:
		var mode_key := String(m[0])
		var b := W.button(String(m[1]), "SegButton", func() -> void: set_create_mode(mode_key), 44)
		b.name = String(m[1])
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.add_child(b)
		mode_buttons[mode_key] = b
	mode_hint = W.label("", "HintLabel")
	mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_hint.custom_minimum_size = Vector2(440, 40)
	v.add_child(mode_hint)
	v.add_child(W.spacer(2))
	v.add_child(W.label("DIFFICULTY", "FieldLabel"))
	var dseg := W.hbox(0)
	v.add_child(dseg)
	var dgroup := ButtonGroup.new()
	for key in Game.DIFFICULTIES:
		var dkey := String(key)
		var db := W.button(String(DIFFICULTY_NAMES[dkey]), "SegButton", func() -> void: set_create_difficulty(dkey), 42)
		db.name = "Difficulty_" + dkey
		db.toggle_mode = true
		db.button_group = dgroup
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.add_theme_font_size_override("font_size", 16)
		dseg.add_child(db)
		difficulty_buttons[dkey] = db
	difficulty_hint = W.label("", "HintLabel")
	difficulty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	difficulty_hint.custom_minimum_size = Vector2(440, 0)
	v.add_child(difficulty_hint)
	keep_inventory = CheckButton.new()
	keep_inventory.name = "KeepInventory"
	keep_inventory.text = "Keep inventory after dying"
	keep_inventory.focus_mode = Control.FOCUS_ALL
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		keep_inventory.add_theme_color_override(c, UITheme.INK)
	keep_inventory.toggled.connect(func(_on: bool) -> void: W.click())
	v.add_child(keep_inventory)
	v.add_child(W.spacer(4))
	var row := W.hbox(10)
	v.add_child(row)
	var go := W.button("Create world", "PrimaryButton", create_world, 50)
	go.name = "CreateGo"
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	var cancel := W.button("Cancel", "", back, 50)
	cancel.name = "Cancel"
	cancel.custom_minimum_size.x = 140
	row.add_child(cancel)
	return s

func _reset_create() -> void:
	create_name.text = default_world_name()
	create_seed.text = ""
	set_create_mode("survival")
	set_create_difficulty("normal")
	keep_inventory.set_pressed_no_signal(false)
	_focus_later(create_name)
	create_name.call_deferred("select_all")

func default_world_name() -> String:
	var names := {}
	for w in Game.list_worlds():
		names[String((w as Dictionary).get("name", ""))] = true
	var n := 1
	while names.has("New World %d" % n):
		n += 1
	return "New World %d" % n

func set_create_mode(mode: String) -> void:
	create_mode = mode
	for k in mode_buttons:
		(mode_buttons[k] as Button).set_pressed_no_signal(k == mode)
	mode_hint.text = "Gather, craft and survive. Watch your health and hunger — the night is dangerous." \
		if mode == "survival" else "Unlimited blocks, flying and no danger. Build anything you can imagine."

func set_create_difficulty(key: String) -> void:
	create_difficulty = key if DIFFICULTY_NAMES.has(key) else "normal"
	for k in difficulty_buttons:
		(difficulty_buttons[k] as Button).set_pressed_no_signal(k == create_difficulty)
	difficulty_hint.text = String(DIFFICULTY_HINTS[create_difficulty])

func create_world() -> void:
	if not is_screen_visible("create"):
		return
	var world_name := create_name.text.strip_edges()
	if world_name == "":
		world_name = default_world_name()
	var rules := {"difficulty": create_difficulty, "keep_inventory": keep_inventory.button_pressed}
	Game.play_world(Game.create_world(world_name, create_seed.text, create_mode, rules))

# ── loading ──
func _build_loading() -> Control:
	var s := W.screen("Loading")
	var p := W.panel()
	p.custom_minimum_size.x = 440
	W.center_in(s, p)
	var v := W.vbox(10)
	p.add_child(v)
	load_title = W.label("Generating world", "HeadingLabel")
	v.add_child(load_title)
	load_bar = ProgressBar.new()
	load_bar.name = "Progress"
	load_bar.show_percentage = false
	load_bar.custom_minimum_size.y = 22
	load_bar.min_value = 0
	load_bar.max_value = 100
	v.add_child(load_bar)
	load_text = W.label("Preparing…", "HintLabel")
	v.add_child(load_text)
	return s

func _reset_loading() -> void:
	load_bar.value = 0
	load_text.text = "Preparing…"
	var wname := String(Game.world_info.get("name", ""))
	load_title.text = "Loading %s" % wname if wname != "" else "Generating world"

func _on_loading_progress(d: Dictionary) -> void:
	var done := int(d.get("done", 0))
	var total := int(d.get("total", 0))
	load_bar.value = 100.0 * done / total if total > 0 else 0.0
	var text := String(d.get("text", ""))
	load_text.text = text if text != "" else "Building terrain… %d / %d" % [done, total]

# ── pause ──
func _build_pause() -> Control:
	var s := W.screen("Pause")
	var p := W.panel()
	p.custom_minimum_size.x = 420
	W.center_in(s, p)
	var v := W.vbox(10)
	p.add_child(v)
	var head := W.vbox(2)
	v.add_child(head)
	head.add_child(W.label("Game menu", "HeadingLabel"))
	pause_info = W.label("", "HintLabel")
	head.add_child(pause_info)
	v.add_child(W.spacer(2))
	var resume := W.button("Back to game", "PrimaryButton", func() -> void: Game.set_state(Game.State.PLAYING), 52)
	resume.name = "Resume"
	v.add_child(resume)
	var set_b := W.button("Settings", "", open_settings)
	set_b.name = "SettingsButton"
	v.add_child(set_b)
	var quit := W.button("Save and quit to title", "", func() -> void: Game.quit_to_menu())
	quit.name = "SaveQuit"
	v.add_child(quit)
	return s

func _on_hud_info(d: Dictionary) -> void:
	for k in d:
		info[k] = d[k]
	hud.on_info(d)
	if is_screen_visible("pause"):
		_refresh_pause()

func _refresh_pause() -> void:
	var wname := String(info.get("world", info.get("world_name", Game.world_info.get("name", ""))))
	var parts: Array[String] = []
	if wname != "":
		parts.append(wname)
	if info.has("day"):
		parts.append("Day %s" % str(info.day))
	pause_info.text = "  ·  ".join(parts)
	pause_info.visible = not parts.is_empty()

# ── container screens ──
## "open_container" {kind, inv, creative, data}: show the screen and switch to the INVENTORY state
func open_container(d: Dictionary) -> void:
	var inv = d.get("inv")
	if not (inv is Inventory):
		push_warning("UIRoot: open_container without an inventory")
		return
	# only from play (or the menu, for previews); never over the death screen, loading or pause
	if Game.state == Game.State.DEAD or Game.state == Game.State.LOADING or Game.state == Game.State.PAUSED:
		return
	if container.is_open:
		_finish_close()
	var data = d.get("data", {})
	container.open(String(d.get("kind", "inventory")), inv, bool(d.get("creative", false)), data if data is Dictionary else {})
	_set_stack(["container"])
	if Game.state != Game.State.INVENTORY:
		Game.set_state(Game.State.INVENTORY)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_layers()

## E, Escape or ×: put items back, go back to playing, announce it
func close_container() -> void:
	if not container.is_open:
		return
	_finish_close()
	if current_screen() == "container":
		_set_stack([])
	if Game.state == Game.State.INVENTORY:
		Game.set_state(Game.State.PLAYING)
	if Game.state == Game.State.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _finish_close() -> void:
	var kind := container.close()
	Events.emit_event("container_closed", {"kind": kind})

func _on_inventory_changed(d: Dictionary) -> void:
	if container.is_open and (d.get("inv") == null or d.get("inv") == container.logic.inv):
		container.refresh()

# ── death ──
func _on_player_died(d: Dictionary) -> void:
	death.set_info(String(d.get("cause", "")), d.get("at"), bool(d.get("kept", false)))
	if not is_screen_visible("death"):
		show_screen("death")
		death.begin()

func _on_respawn() -> void:
	Events.emit_event("respawn_requested", {})

func _on_death_title() -> void:
	Events.emit_event("respawn_requested", {})
	Game.quit_to_menu()

# ── confirm dialog ──
func _build_modal() -> void:
	modal = Control.new()
	modal.name = "Modal"
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.visible = false
	root.add_child(modal)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.025, 0.02, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(shade)
	var p := W.panel("ModalPanel")
	p.custom_minimum_size.x = 440
	W.center_in(modal, p)
	var v := W.vbox(16)
	p.add_child(v)
	modal_text = W.label("", "")
	modal_text.add_theme_font_size_override("font_size", 18)
	modal_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_text.custom_minimum_size.x = 380
	modal_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(modal_text)
	var row := W.hbox(10)
	v.add_child(row)
	modal_ok = W.button("OK", "PrimaryButton", func() -> void: _modal_answer(true))
	modal_ok.name = "Ok"
	modal_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(modal_ok)
	modal_cancel = W.button("Cancel", "", func() -> void: _modal_answer(false))
	modal_cancel.name = "Cancel"
	modal_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(modal_cancel)

## shows a confirm dialog over the current screen
func confirm(text: String, ok_label: String, on_ok: Callable, danger: bool = false, on_cancel: Callable = Callable()) -> void:
	modal_text.text = text
	modal_ok.text = ok_label
	modal_ok.theme_type_variation = "DangerButton" if danger else "PrimaryButton"
	_modal_ok_cb = on_ok
	_modal_cancel_cb = on_cancel
	modal.visible = true
	_focus_later(modal_cancel)

func is_modal_open() -> bool:
	return modal.visible

func _modal_answer(ok: bool) -> void:
	var cb := _modal_ok_cb if ok else _modal_cancel_cb
	_close_modal()
	if cb.is_valid():
		cb.call()

func _close_modal() -> void:
	if modal:
		modal.visible = false
	_modal_ok_cb = Callable()
	_modal_cancel_cb = Callable()
