class_name UIRoot
extends CanvasLayer
## The whole user interface: title, world list, create world, loading, pause, settings, HUD, container
## screens (inventory, workbench, furnace, chest, creative), the death screen and confirm dialogs.
## The main scene only does `var ui := UIRoot.new(); add_child(ui)`.
## It follows Game.state ("state_changed"), sets the mouse mode, owns the Escape key, and reads the HUD
## events "hud_hotbar", "hud_vitals", "player_hurt", "hud_debug", "hud_info", "hud_hidden", "toast" and
## "loading_progress", plus "open_container", "inventory_changed" and "player_died". It sends
## "container_closed", "drop_stack" and "respawn_requested" (see PLAN.md, contracts between systems).
## Controllers: A accepts and the D-pad / left stick move the focus (Godot's ui_* actions, repeated by Pad),
## B goes back, Start pauses; every screen takes a sensible focus while the pad is in use, the mouse
## cursor hides, and a prompt bar shows the buttons ("input_device_changed", "pad_connection").

const ThemeBuilder := preload("res://ui/theme.gd")
const W := preload("res://ui/widgets.gd")
const HudScript := preload("res://ui/hud.gd")
const SettingsScript := preload("res://ui/settings_screen.gd")
const BackdropScript := preload("res://ui/backdrop.gd")
const LogoScript := preload("res://ui/logo.gd")
const MenuRow := preload("res://ui/menu_row.gd")
const ItemIcon := preload("res://ui/item_icon.gd")
const ContainerScript := preload("res://ui/container_screen.gd")
const DeathScript := preload("res://ui/death_screen.gd")
const Prompts := preload("res://ui/prompts.gd")
const MapScript := preload("res://ui/map_screen.gd")
const JournalScreen := preload("res://ui/journal_screen.gd")
const PetNameScreen := preload("res://ui/pet_name_screen.gd")
const BlueprintScreen := preload("res://ui/blueprint_screen.gd")
const FriendsScreen := preload("res://ui/friends_screen.gd")
const ChatScreen := preload("res://ui/chat.gd")

const TAGLINE := "Dig down, build up, last the night."
const DIM := 0.6
const TIPS := [
	"Every Mossling has a favourite food. Find it, and it trusts you sooner.",
	"A bonded Mossling digs for finds overnight.",
	"The nights around a full moon are the brightest.",
	"A bedroll needs two blocks of open air above it.",
	"In a Barrow, look where you step: some floors give way.",
	"Each boss changes the world when it falls.",
	"Sleep in a bedroll once, and that's where you wake if you die.",
]
## screens drawn over a dimmed background
const DIMMED := ["worlds", "create", "settings", "container", "friends"]
const WorldCard := preload("res://ui/world_card.gd")
const WorldNames := preload("res://ui/world_names.gd")
const BlockBar := preload("res://ui/block_bar.gd")
const DIFFICULTY_NAMES := {"peaceful": "Peaceful", "easy": "Easy", "normal": "Normal", "hard": "Hard"}
const DIFFICULTY_HINTS := {
	"peaceful": "No monsters. Health comes back on its own.",
	"easy": "Fewer, weaker monsters. Hunger weakens you but never kills.",
	"normal": "The night is dangerous. Starving can leave you barely alive.",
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
var blur: ColorRect          # the world out of focus, behind the pause menu and the death screen
var _blur_tw: Tween
var _pause_shape := 16.0 / 9.0
var screens := {}                    # name -> Control
var stack: Array[String] = []        # open screens, top = visible
var settings: SettingsScript
var hud_hidden := false
var gui_scale := 1.0

# title
var logo: LogoScript
var title_column: VBoxContainer
var title_tag: Label
var title_tip: Label
var title_continue: MenuRow
var title_play: MenuRow
var valley_on := false               # the living valley is behind the menu (else its picture)
var _last_world := {}
var _tip := -1
var _tip_tw: Tween
var _leave_tw: Tween
var _leaving: Control = null
var _opened_once := false
var title_keys: Label                # the keyboard hint at the bottom right
# controller prompts
var pad_bar: Control                 # bottom right: the buttons that work on this screen
var _pad_bar_key := ""
var mouse_mode_wanted := Input.MOUSE_MODE_VISIBLE   # what _apply_mouse_mode last asked for
# world list
var world_list: VBoxContainer
var world_scroll: ScrollContainer
var world_empty: Label
var worlds: Array = []
var selected_world := -1
var world_group := ButtonGroup.new()
var btn_play: Button
var btn_delete: Button
var btn_create: Button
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
var create_go: Button
var create_panel: Control          # scaled down to fit short windows at large GUI scales
# container screens and death
var container: ContainerScript
var map_screen: MapScript
var journal_screen: JournalScreen      # the Field Journal (J; "open_journal" from world/journal.gd)
var plans_screen: BlueprintScreen      # your blueprints ("open_plans" {works, new?})
var pet_name_screen: PetNameScreen     # "Name your Mossling" ("mossling_befriended" / "pet_rename" {mob})
var nav = null                        # the world's Navigation ("nav_ready")
var death: DeathScript
var friends_screen: FriendsScreen      # playing together: opening your world, joining somebody's
var chat: ChatScreen
var pause_friends: MenuRow
var pause_chat: MenuRow
# loading
var load_bar: BlockBar
var load_tip: Label
var load_view: ColorRect     # where you last stood in the world that is loading
var _load_shape := 16.0 / 9.0
var _load_tw: Tween
var load_text: Label
var load_title: Label
# pause
var pause_info: Label
var pause_name: Label
var pause_column: VBoxContainer
var pause_resume: Button
var info := {}                       # last "hud_info"
# modal
var modal: Control
var modal_text: Label
var modal_ok: Button
var modal_cancel: Button
var _modal_ok_cb := Callable()
var _modal_cancel_cb := Callable()

var _listeners := {}
var _return_focus := {}               # screen -> the control that opened the screen above it (pad: Back lands there)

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
	load_view = _soft_view()
	hud = HudScript.new()
	root.add_child(hud)
	dim = ColorRect.new()
	dim.color = Color(0.055, 0.05, 0.043, DIM)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	blur = _soft_view()

	_add_screen("title", _build_title())
	_add_screen("worlds", _build_worlds())
	_add_screen("create", _build_create())
	_add_screen("loading", _build_loading())
	_add_screen("pause", _build_pause())
	settings = SettingsScript.new()
	settings.confirm = confirm
	settings.back_requested.connect(back)
	settings.pad_capture_changed.connect(func() -> void: _update_pad_bar())
	_add_screen("settings", settings)
	container = ContainerScript.new()
	container.close_requested.connect(close_container)
	_add_screen("container", container)
	map_screen = MapScript.new()
	map_screen.close_requested.connect(close_map)
	_add_screen("map", map_screen)
	journal_screen = JournalScreen.new()
	journal_screen.close_requested.connect(close_journal)
	_add_screen("journal", journal_screen)
	pet_name_screen = PetNameScreen.new()
	pet_name_screen.close_requested.connect(close_pet_name)
	pet_name_screen.pouch_requested.connect(_open_pouch)
	_add_screen("pet_name", pet_name_screen)
	plans_screen = BlueprintScreen.new()
	plans_screen.close_requested.connect(close_plans)
	_add_screen("plans", plans_screen)
	friends_screen = FriendsScreen.new()
	friends_screen.close_requested.connect(back)
	_add_screen("friends", friends_screen)
	chat = ChatScreen.new()
	chat.close_requested.connect(close_chat)
	_add_screen("chat", chat)
	hud.add_child(chat.log_box)
	death = DeathScript.new()
	death.respawn_pressed.connect(_on_respawn)
	death.title_pressed.connect(_on_death_title)
	_add_screen("death", death)
	for col: Control in [title_column, pause_column, death.content]: col.minimum_size_changed.connect(_fit_columns)
	root.resized.connect(_fit_columns)
	_build_modal()
	pad_bar = Control.new()
	pad_bar.name = "PadBar"
	pad_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad_bar.visible = false
	root.add_child(pad_bar)

	_listen("state_changed", _on_state_changed)
	_listen("loading_progress", _on_loading_progress)
	_listen("hud_hotbar", func(d: Dictionary) -> void: hud.on_hotbar(d))
	_listen("hud_debug", func(d: Dictionary) -> void: hud.on_debug(d))
	_listen("hud_info", _on_hud_info)
	_listen("crosshair", func(d: Dictionary) -> void: hud.place_crosshair(d.get("at", Vector2(0.5, 0.5))))
	_listen("hud_hidden", func(d: Dictionary) -> void:
		hud_hidden = bool(d.get("hidden", false))
		_update_layers())
	_listen("toast", func(d: Dictionary) -> void: hud.toast(d))
	_listen("biome_entered", func(d: Dictionary) -> void: hud.show_biome(String(d.get("name", ""))))
	_listen("item_picked_up", func(d: Dictionary) -> void: hud.pickup(d))
	_listen("hud_fade", func(d: Dictionary) -> void: hud.fade(d))
	_listen("hud_ammo", func(d: Dictionary) -> void: hud.ammo(d))
	_listen("game_saved", func(d: Dictionary) -> void: hud.saved(d))
	_listen("hud_vitals", func(d: Dictionary) -> void:
		hud.on_vitals(d)
		container.set_vitals(d))
	_listen("player_hurt", func(d: Dictionary) -> void: hud.on_hurt(d))
	_listen("open_container", open_container)
	_listen("open_map", open_map)
	_listen("open_journal", open_journal)
	_listen("mossling_befriended", open_pet_name)
	_listen("open_plans", open_plans)
	_listen("quill_hint", func(d: Dictionary) -> void: hud.quill_hint(String(d.get("text", ""))))
	_listen("pet_rename", func(d: Dictionary) -> void: open_pet_name(d, true))
	_listen("chat", func(d: Dictionary) -> void:
		chat.hear(d)
		if not chat.is_open: Events.emit_event("sfx", {"name": "click", "vol": 0.5}))
	_listen("chat_asked", func(_d: Dictionary) -> void: open_chat())
	_listen("company", func(_d: Dictionary) -> void: if is_screen_visible("friends"): friends_screen.show_state())
	_listen("nav_ready", func(d: Dictionary) -> void:
		nav = d.get("nav")
		hud.set_nav(nav)
		if nav == null and map_screen.is_open:
			map_screen.close())
	_listen("inventory_changed", _on_inventory_changed)
	_listen("player_died", _on_player_died)
	_listen("setting_changed", _on_setting_changed)
	_listen("input_device_changed", _on_device_changed)
	_listen("pad_connection", func(_d: Dictionary) -> void:
		if is_screen_visible("pause"):
			_refresh_pause())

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

## a picture over the whole window, out of focus and shaded for the words on its left
func _soft_view() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.visible = false
	var m := ShaderMaterial.new()
	m.shader = load("res://ui/soft_view.gdshader")
	r.material = m
	root.add_child(r)
	return r

func _add_screen(id: String, s: Control) -> void:
	s.visible = false
	screens[id] = s
	root.add_child(s)

# ── layout and GUI scale ──
func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var k := fitting_scale(gui_scale * dpi_scale(), vp)
	scale = Vector2(k, k)
	root.position = Vector2.ZERO
	root.size = vp / k
	var area := root.size
	if logo:
		logo.px = clampi(int(minf(area.x - 80.0, 560.0) / (LogoScript.WORD.length() * 6 - 1)), 5, 15)
	_fit_view(blur, _pause_shape)
	_fit_view(load_view, _load_shape)
	settings.fit(area)
	container.fit(area)
	plans_screen.fit(area)
	_place_pad_bar()
	_fit_worlds()
	_fit_create(area)
	_fit_columns()

## the title, the pause menu and the death screen are columns of words without scrolling: too tall for the window (a small one
## at a big interface size), they shrink until the last row is on it
func _fit_columns() -> void:
	for col: Control in [title_column, pause_column, death.content if death != null else null]:
		if col == null: continue
		var free := root.size.y + BELOW
		var k := clampf((free - 8.0) / maxf(col.get_combined_minimum_size().y, 1.0), 0.4, 1.0)
		col.scale = Vector2(k, k)
		col.offset_bottom = free / k - root.size.y
const BELOW := -36.0      # what's under them: the version, the controller's prompts

## the widest panel (settings) and the hotbar need this much room, in points
const ROOM := Vector2(712, 420)

## the interface's scale, made smaller where the window is too small for it to fit (the tests' own window is smaller still)
static func fitting_scale(k: float, window: Vector2) -> float:
	return k if window.x < 320.0 else minf(k, minf(window.x / ROOM.x, window.y / ROOM.y))

## the Create-world panel has no scrolling: when the window is too short (a small one, or GUI 125–150%) it shrinks until
## everything down to the buttons fits. (Placed by hand: a CenterContainer sets its child's scale back to 1)
func _fit_create(area: Vector2) -> void:
	if create_panel == null:
		return
	var need := create_panel.get_combined_minimum_size()
	var bar := _under(minf(need.y, area.y - 24.0))
	var free := Vector2(area.x, area.y - bar)
	var k := minf(1.0, minf((free.y - (12.0 if bar > 0.0 else 24.0)) / maxf(need.y, 1.0), (free.x - 24.0) / maxf(need.x, 1.0)))
	create_panel.scale = Vector2(k, k)
	create_panel.size = need
	create_panel.position = Vector2(_beside(free.x, need.x * k), (free.y - need.y * k) * 0.5).floor()

## a menu's panel stands where the title's words do, so the valley stays in view beside it; in the middle of a narrow window
static func _beside(free: float, wide: float) -> float:
	return 56.0 if free - wide > 300.0 else maxf(0.0, (free - wide) * 0.5)

## a Retina / high-DPI screen (or Windows display scaling) has more pixels: menus grow with it so they keep their size
static func dpi_scale() -> float:
	if DisplayServer.get_name() == "headless":
		return 1.0
	return maxf(1.0, Settings.screen_scale(DisplayServer.window_get_current_screen()))

func set_gui_scale(s: float) -> void:
	gui_scale = clampf(s, 0.5, 2.0)
	_layout()

func _on_setting_changed(d: Dictionary) -> void:
	var key := String(d.get("key", ""))
	if key == "keys" and title_keys:
		title_keys.text = title_keys_text()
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
	var cur := root.get_viewport().gui_get_focus_owner() if root and root.is_inside_tree() else null
	var below: Control = screens.get(current_screen())
	if cur != null and below != null and below.is_ancestor_of(cur):
		_return_focus[current_screen()] = cur
	stack.append(id)
	_on_screen_opened(id)
	_update_layers()

## back one screen; from the pause menu this resumes the game
func back() -> void:
	if _leaving != null: return
	if current_screen() == "settings":
		settings.cancel_capture()
	if current_screen() == "friends": friends_screen.close()
	if stack.size() > 1:
		stack.pop_back()
		_on_screen_opened(current_screen())
		_update_layers()
	elif current_screen() == "pause":
		Game.set_state(Game.State.PLAYING)

func _set_stack(ids: Array) -> void:
	stack.clear()
	_return_focus.clear()
	for id in ids:
		stack.append(String(id))
	if not stack.is_empty():
		_on_screen_opened(current_screen())
	_update_layers()

func _on_screen_opened(id: String) -> void:
	match id:
		"title":
			_open_title(not _opened_once)
			_opened_once = true
		"worlds": refresh_worlds()
		"create": _reset_create()
		"settings": settings.refresh()
		"pause":
			_refresh_pause()
			_open_pause()
	if Pad.active and id != "create":
		_focus_default.call_deferred()

func _update_layers() -> void:
	if root == null:
		return
	var top := current_screen()
	for id in screens:
		(screens[id] as Control).visible = id == top
	var menu_state := Game.state == Game.State.MENU or Game.state == Game.State.LOADING
	backdrop.visible = show_backdrop and menu_state
	backdrop.column = 1.0 if top == "title" else 0.0
	backdrop.set_process(backdrop.visible)
	dim.visible = DIMMED.has(top)
	if Game.state == Game.State.LOADING: load_view.visible = true
	elif Game.state != Game.State.PLAYING: load_view.visible = false
	blur.visible = top == "pause" or top == "death"      # (not behind Settings: there you want to see what a setting does)
	hud.visible = not hud_hidden and (Game.state == Game.State.PLAYING or Game.state == Game.State.INVENTORY) and top != "map" and top != "journal" and top != "plans"
	hud.set_overlaid(top == "container")
	if modal and modal.visible and top == "":
		modal.visible = false
	_update_pad_bar()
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
	if int(d.get("from", -1)) == Game.State.LOADING and int(d.get("to", -1)) == Game.State.PLAYING: _dissolve_loading()
	# the first time a world opens: the main controls, once (Settings, Interface turns it back on)
	if int(d.get("from", -1)) == Game.State.LOADING and int(d.get("to", -1)) == Game.State.PLAYING \
			and bool(Settings.get_value("controls_hint")):
		hud.show_controls()
		Settings.set_value("controls_hint", false)

## the mouse is captured in play, hidden in menus while a controller is in use, shown otherwise
func _apply_mouse_mode(to: int = Game.state) -> void:
	if to == Game.State.PLAYING and not TestRun.on:
		mouse_mode_wanted = Input.MOUSE_MODE_CAPTURED
	elif Pad.active:
		mouse_mode_wanted = Input.MOUSE_MODE_HIDDEN
	else:
		mouse_mode_wanted = Input.MOUSE_MODE_VISIBLE
	Input.mouse_mode = mouse_mode_wanted

func _enter_state(to: int) -> void:
	_back_from_leaving()
	_apply_mouse_mode(to)
	if to == Game.State.PLAYING:
		Pad.disconnected_in_play = false
	_close_modal()
	settings.cancel_capture()
	# leaving the inventory any other way (death, quitting) still puts the grid and cursor back
	if to != Game.State.INVENTORY and container.is_open:
		_finish_close()
	if to != Game.State.INVENTORY and map_screen.is_open:
		map_screen.close()
	if to != Game.State.INVENTORY and journal_screen.is_open:
		journal_screen.close()
	if to != Game.State.INVENTORY and pet_name_screen.is_open:
		pet_name_screen.close()
	if to != Game.State.INVENTORY and plans_screen.is_open:
		plans_screen.close()
	if to != Game.State.INVENTORY and chat.is_open:
		chat.close()
	if to == Game.State.MENU: chat.clear()
	match to:
		Game.State.MENU:
			show_screen("title")
		Game.State.LOADING:
			_reset_loading()
			show_screen("loading")
		Game.State.PAUSED:
			show_screen("pause")
		Game.State.INVENTORY:
			_set_stack(["container"] if container.is_open else (["map"] if map_screen.is_open else (["journal"] if journal_screen.is_open else (["pet_name"] if pet_name_screen.is_open else (["plans"] if plans_screen.is_open else (["chat"] if chat.is_open else []))))))
		Game.State.DEAD:
			if not is_screen_visible("death"):
				death.set_info("", null, Game.keep_inventory())
				_open_death()
		_:
			_set_stack([])

# ── input: Escape and key capture ──
func _input(event: InputEvent) -> void:
	if _leaving != null:            # on the way into a world: nothing on the menu can be pressed any more
		get_viewport().set_input_as_handled()
		return
	if settings and settings.is_capturing() and is_screen_visible("settings"):
		if settings.capture_event(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE):
			# Escape while typing in a text field (a map waypoint's name) leaves the field, not the screen
			var focus := get_viewport().gui_get_focus_owner()
			if focus is LineEdit and Game.state != Game.State.MENU:
				focus.release_focus()
				get_viewport().set_input_as_handled()
				return
			if handle_escape():
				get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed and handle_pad_button(jb.button_index):
			get_viewport().set_input_as_handled()

## the menu buttons of a controller: Start pauses (and resumes), B goes back, and a few screens have
## shortcuts (settings: LB/RB tabs; world list: X delete, Y new world). Returns true if used.
func handle_pad_button(b: int) -> bool:
	match b:
		JOY_BUTTON_START:
			return handle_escape()
		JOY_BUTTON_B:
			if Game.state == Game.State.PLAYING:
				return false          # sneaking
			if not modal.visible and Game.state == Game.State.MENU and stack.size() <= 1:
				return false
			if Game.state == Game.State.MENU or Game.state == Game.State.PAUSED:
				W.click()
			return handle_escape()
	if modal.visible or Game.state == Game.State.PLAYING:
		return false
	match current_screen():
		"settings":
			if b == JOY_BUTTON_LEFT_SHOULDER or b == JOY_BUTTON_RIGHT_SHOULDER:
				settings.cycle_tab(-1 if b == JOY_BUTTON_LEFT_SHOULDER else 1)
				return true
		"journal":
			if b == JOY_BUTTON_LEFT_SHOULDER or b == JOY_BUTTON_RIGHT_SHOULDER:
				journal_screen.cycle_chapter(-1 if b == JOY_BUTTON_LEFT_SHOULDER else 1)
				return true
		"worlds":
			if b == JOY_BUTTON_X and selected_world >= 0:
				W.click()
				_ask_delete()
				return true
			if b == JOY_BUTTON_Y:
				W.click()
				push_screen("create")
				return true
	return false

# ── controller: focus, mouse, prompts ──
func _on_device_changed(_d: Dictionary) -> void:
	ThemeBuilder.set_pad_mode(Pad.active)
	_apply_mouse_mode()
	if title_keys:
		title_keys.visible = not Pad.active
	_update_pad_bar(true)
	if Pad.active:
		_focus_default.call_deferred()

## the control a screen starts on with a controller
func default_focus(id: String) -> Control:
	match id:
		"title": return title_continue
		"worlds":
			if selected_world >= 0 and selected_world < world_list.get_child_count():
				return world_list.get_child(selected_world) as Control
			return btn_create
		"create": return create_go
		"pause": return pause_resume
		"settings": return SettingsScript.first_focusable(settings.pages[settings.tabs.current_tab])
		"death": return death.respawn_button if death.buttons_enabled() else null
		"journal": return journal_screen.default_focus()
		"pet_name": return pet_name_screen.default_focus()
		"plans": return plans_screen.default_focus()
		"friends": return friends_screen.default_focus()
		"chat": return chat.default_focus()
	return null

## gives the focus to the screen's default control, unless something on it already has it
func _focus_default() -> void:
	if not Pad.active or root == null or not root.is_inside_tree():
		return
	var cur := root.get_viewport().gui_get_focus_owner()
	if modal.visible:
		if cur == null or not modal.is_ancestor_of(cur):
			_grab_focus_safe(modal_cancel)
		return
	var top := current_screen()
	if top == "" or top == "container" or top == "loading" or top == "map":
		return
	var s: Control = screens.get(top)
	if cur != null and s != null and s.is_ancestor_of(cur) and cur.is_visible_in_tree():
		return
	# back from a sub-screen: the button that opened it
	var back_to: Variant = _return_focus.get(top)
	_return_focus.erase(top)
	var c: Control = back_to as Control if is_instance_valid(back_to) else null
	if c == null or not c.is_visible_in_tree() or c.focus_mode == Control.FOCUS_NONE:
		c = default_focus(top)
	if c != null:
		_grab_focus_safe(c)

## what the prompt bar says on each screen (controller only)
func _pad_bar_text(top: String) -> String:
	if modal.visible:
		return "{accept} Select    {back} Cancel"
	match top:
		"title": return "{move} Move    {jump} Jump    {inventory} Inventory    {pause} Menu"
		"worlds": return "{accept} Play    {pad_x} Delete    {pad_y} New world    {back} Back"
		"create": return "{accept} Select    {back} Cancel"
		"pause": return "{accept} Select    {back} Keep playing"
		"settings":
			if settings.capturing_pad != "":
				return "Press the new button    {pause} Cancel"
			return "{tab_prev}{tab_next} Tabs    {accept} Select    {back} Back"
		"death": return "{accept} Select"
		"plans": return "{accept} Select    {back} Close"
		"journal": return "{accept} Select    {tab_prev}{tab_next} Chapters    {scroll} Scroll    {back} Close"
		"map": return "{accept} Drag    {pad_x} Waypoint    {pad_y} Find me    {tab_prev}{tab_next} Zoom    {back} Close"
	return ""

func _update_pad_bar(force := false) -> void:
	if pad_bar == null:
		return
	var text := _pad_bar_text(current_screen()) if Pad.active else ""
	var key := text + "|" + Pad.glyph_family()
	if key == _pad_bar_key and not force:
		return
	_pad_bar_key = key
	for c in pad_bar.get_children():
		pad_bar.remove_child(c)
		c.queue_free()
	pad_bar.visible = text != ""
	if text == "":
		_fit_worlds()
		_fit_create(root.size)
		return
	var row := Prompts.row(text, "BoneLabel", 16, 26.0, true)
	row.name = "Row"
	row.add_theme_constant_override("separation", 6)
	pad_bar.add_child(row)
	_place_pad_bar()
	_fit_worlds()
	_fit_create(root.size)

## how much of the window's bottom the controller's prompts take from a panel this tall: nothing if it stands clear of them
func _under(tall: float) -> float:
	if pad_bar == null or not pad_bar.visible or pad_bar.get_child_count() == 0: return 0.0
	var bar := root.size.y - pad_bar.position.y + 6.0
	return bar if (root.size.y - tall) * 0.5 < bar else 0.0

## the world list at the left like the title, above the controller's prompts where the window is too short for both
func _fit_worlds() -> void:
	if worlds_panel == null: return
	var area := root.size
	var tall := minf(560.0, area.y - 32.0)
	var bar := _under(tall)
	worlds_panel.custom_minimum_size = Vector2(minf(640.0, area.x - 32.0), minf(tall, area.y - bar - 16.0))
	var holder := worlds_panel.get_parent() as Control
	holder.offset_bottom = -bar
	holder.offset_right = -(area.x - worlds_panel.custom_minimum_size.x - 2.0 * _beside(area.x, worlds_panel.custom_minimum_size.x))

func _place_pad_bar() -> void:
	if pad_bar == null or pad_bar.get_child_count() == 0:
		return
	var row := pad_bar.get_child(0) as Control
	var sz := row.get_combined_minimum_size()
	row.size = sz
	pad_bar.position = (root.size - sz - Vector2(18, 14)).floor()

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
			elif map_screen.is_open:
				close_map()
			elif journal_screen.is_open:
				close_journal()
			elif pet_name_screen.is_open:
				close_pet_name()
			elif plans_screen.is_open:
				close_plans()
			elif chat.is_open:
				close_chat()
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
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and Game.state == Game.State.PLAYING and not TestRun.on:
		Game.set_state(Game.State.PAUSED)

# ── title ──
func _build_title() -> Control:
	var s := W.screen("Title")
	# the left third is the menu's, the rest belongs to the valley
	var col := W.vbox(4)
	col.name = "Column"
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 56
	col.offset_right = 620
	col.offset_bottom = -36
	s.add_child(col)
	title_column = col
	logo = LogoScript.new()
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(logo)
	title_tag = W.label(TAGLINE, "BoneLabel")
	col.add_child(title_tag)
	col.add_child(W.spacer(18))
	title_continue = MenuRow.new("Continue", true)
	title_continue.name = "Continue"
	title_continue.pressed.connect(_on_continue)
	col.add_child(title_continue)
	col.add_child(W.spacer(6))
	title_play = MenuRow.new("Play")
	title_play.name = "Play"
	title_play.pressed.connect(func() -> void: push_screen("worlds"))
	col.add_child(title_play)
	var join := MenuRow.new("Join a friend")
	join.name = "Join"
	join.pressed.connect(func() -> void: open_friends(false))
	col.add_child(join)
	var set_b := MenuRow.new("Settings")
	set_b.name = "SettingsButton"
	set_b.pressed.connect(open_settings)
	col.add_child(set_b)
	var quit := MenuRow.new("Quit game")
	quit.name = "Quit"
	quit.pressed.connect(func() -> void: get_tree().quit())
	col.add_child(quit)
	col.add_child(W.spacer(12))
	title_tip = W.label("", "BoneHint")
	title_tip.name = "Tip"
	title_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_tip.custom_minimum_size = Vector2(340, 40)
	title_tip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(title_tip)

	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	var foot := W.label("Highloam %s" % version, "BoneHint")
	foot.name = "Version"
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	foot.offset_left = 14
	foot.offset_bottom = -10
	s.add_child(foot)
	var keys := W.label(title_keys_text(), "BoneHint", HORIZONTAL_ALIGNMENT_RIGHT)
	keys.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	keys.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	keys.offset_right = -14
	keys.offset_bottom = -10
	s.add_child(keys)
	title_keys = keys
	return s

## the keyboard hint on the title screen, from the keys actually bound
static func title_keys_text() -> String:
	return Prompts.plain("{move} move  ·  {jump} jump  ·  {inventory} inventory  ·  {pause} menu", false)

## Continue opens the world you were last in; with no world yet, the row makes your first one
func refresh_title() -> void:
	var list := Game.list_worlds()
	_last_world = list[0] if not list.is_empty() else {}
	title_continue.words = "Continue" if not _last_world.is_empty() else "New world"
	title_continue.sub = ""
	if not _last_world.is_empty():
		title_continue.sub = "%s  ·  Day %d  ·  %s" % [_last_world.get("name", "World"), int(_last_world.get("day", 1)), String(_last_world.get("mode", "survival")).capitalize()]

func _on_continue() -> void:
	if _last_world.is_empty():
		push_screen("create")
	else:
		Game.play_world(_last_world)

## the title opens: the logo builds itself, the rows come in one after another
func _open_title(grand: bool) -> void:
	refresh_title()
	title_column.position.x = 56
	title_column.modulate.a = 1.0
	if not is_inside_tree(): return
	if grand: logo.build_in(1.1)
	var i := 0
	for c in title_column.get_children():
		if c is MenuRow:
			(c as MenuRow).enter((0.45 if grand else 0.0) + 0.07 * i)
			i += 1
	_turn_tip()

func _turn_tip() -> void:
	_tip = (_tip + 1) % TIPS.size() if _tip >= 0 else randi() % TIPS.size()
	if _tip_tw: _tip_tw.kill()
	_tip_tw = create_tween()
	_tip_tw.tween_property(title_tip, "modulate:a", 0.0, 0.3 if title_tip.text != "" else 0.0)
	_tip_tw.tween_callback(func() -> void: title_tip.text = TIPS[_tip])
	_tip_tw.tween_property(title_tip, "modulate:a", 1.0, 0.5)
	_tip_tw.tween_interval(11.0)
	_tip_tw.tween_callback(_turn_tip)

## the living valley stands behind the menu: the picture of it fades away
func show_valley() -> void:
	valley_on = true
	backdrop.show_living(true)

func hide_valley() -> void:
	valley_on = false
	backdrop.show_living(false, 0.0)

## the way in: the open screen slides out to the left, and the view goes dark just before the loading screen
func leave_valley(seconds: float) -> void:
	var s: Control = screens.get(current_screen())
	if s == null: return
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_leave_tw = create_tween().set_parallel()
	_leave_tw.tween_property(s, "position:x", -s.size.x * 0.5, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_leave_tw.tween_property(s, "modulate:a", 0.0, 0.4)
	_leave_tw.tween_property(dim, "color:a", 0.0, 0.4)
	_leave_tw.tween_property(backdrop, "column", 0.0, 0.5)
	_leave_tw.tween_property(backdrop, "modulate", Color(1, 1, 1, 1), 0.0)
	_leaving = s

func _back_from_leaving() -> void:
	if _leave_tw: _leave_tw.kill()
	_leave_tw = null
	if _leaving == null: return
	_leaving.position.x = 0
	_leaving.modulate.a = 1.0
	_leaving.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.color.a = DIM
	backdrop.column = 1.0
	_leaving = null

func open_settings() -> void:
	push_screen("settings")

# ── world list ──
func _build_worlds() -> Control:
	var s := W.screen("Worlds")
	worlds_panel = W.panel()
	W.center_in(s, worlds_panel)
	var v := W.vbox(12)
	worlds_panel.add_child(v)
	v.add_child(W.label("Your worlds", "HeadingLabel"))
	var inset := W.panel("InsetPanel")
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(inset)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	world_scroll = sc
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

	btn_play = W.button("Play this world", "PrimaryButton", play_selected, 50)
	btn_play.name = "PlayWorld"
	v.add_child(btn_play)
	var row := W.hbox(10)
	v.add_child(row)
	var create := W.button("Start a new world", "", func() -> void: push_screen("create"))
	create.name = "CreateWorld"
	btn_create = create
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
	world_scroll.scroll_vertical = 0
	select_world(0 if not worlds.is_empty() else -1)

func _world_row(i: int, w: Dictionary) -> Button:
	var rules: Dictionary = w.get("rules", {}) if w.get("rules", {}) is Dictionary else {}
	var b: Button = WorldCard.new(w, DIFFICULTY_NAMES.get(String(rules.get("difficulty", "normal")), "Normal"))
	b.name = "World%d" % i
	b.button_group = world_group
	b.pressed.connect(func() -> void:
		W.click()
		# controller: the focused row is already selected, and A plays it
		if Pad.active and selected_world == i:
			play_selected()
		else:
			select_world(i))
	b.focus_entered.connect(func() -> void:
		if Pad.active:
			select_world(i)
			_scroll_to_row.call_deferred(b))
	b.gui_input.connect(func(e: InputEvent) -> void:
		var m := e as InputEventMouseButton
		if m and m.double_click and m.button_index == MOUSE_BUTTON_LEFT:
			select_world(i)
			play_selected())
	return b

## (follow_focus scrolls before a freshly built list has its layout; this runs once it has)
func _scroll_to_row(b: Control) -> void:
	await get_tree().process_frame
	if is_instance_valid(b) and b.is_inside_tree() and b.has_focus():
		world_scroll.ensure_control_visible(b)

func select_world(i: int) -> void:
	selected_world = i if i >= 0 and i < worlds.size() else -1
	var rows := world_list.get_children()
	for r in rows.size():
		(rows[r] as Button).set_pressed_no_signal(r == selected_world)
		rows[r].warm()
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
	confirm("Delete \"%s\"?\nEverything you built there goes with it, and it can't be brought back." % String(w.get("name", "World")), "Delete", do_delete, true)

# ── create world ──
func _build_create() -> Control:
	var s := W.screen("Create")
	var p := W.panel()
	p.custom_minimum_size.x = 500
	create_panel = p
	s.add_child(p)
	p.minimum_size_changed.connect(func() -> void: _fit_create(root.size))
	var v := W.vbox(8)
	p.add_child(v)
	v.add_child(W.label("A new world", "HeadingLabel"))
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
	create_seed.placeholder_text = "Any words, or nothing for a surprise"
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
	keep_inventory.text = "Keep your things when you die"
	keep_inventory.focus_mode = Control.FOCUS_ALL
	keep_inventory.toggled.connect(func(_on: bool) -> void: W.click())
	v.add_child(keep_inventory)
	v.add_child(W.spacer(4))
	var row := W.hbox(10)
	v.add_child(row)
	var go := W.button("Create world", "PrimaryButton", create_world, 50)
	go.name = "CreateGo"
	create_go = go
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
	if Pad.active:
		# no keyboard: the name and seed have good defaults, so start on the button
		_focus_later(create_go)
	else:
		_focus_later(create_name)
		create_name.call_deferred("select_all")

func default_world_name() -> String:
	return WorldNames.pick(Game.list_worlds().map(func(w: Dictionary) -> String: return String(w.get("name", ""))))

func set_create_mode(mode: String) -> void:
	create_mode = mode
	for k in mode_buttons:
		(mode_buttons[k] as Button).set_pressed_no_signal(k == mode)
	mode_hint.text = "Gather, craft and survive. Watch your health and hunger — the night is dangerous." \
		if mode == "survival" else "Unlimited blocks, flying and no danger. Build anything you can imagine."
	_fit_create.call_deferred(root.size)

func set_create_difficulty(key: String) -> void:
	create_difficulty = key if DIFFICULTY_NAMES.has(key) else "normal"
	for k in difficulty_buttons:
		(difficulty_buttons[k] as Button).set_pressed_no_signal(k == create_difficulty)
	difficulty_hint.text = String(DIFFICULTY_HINTS[create_difficulty])
	_fit_create.call_deferred(root.size)

func create_world() -> void:
	if not is_screen_visible("create") or Game.opening:
		return
	var world_name := create_name.text.strip_edges()
	if world_name == "":
		world_name = default_world_name()
	var rules := {"difficulty": create_difficulty, "keep_inventory": keep_inventory.button_pressed}
	Game.play_world(Game.create_world(world_name, create_seed.text, create_mode, rules))

# ── loading ──
func _build_loading() -> Control:
	var s := W.screen("Loading")
	var v := W.vbox(8)
	v.name = "Column"
	v.alignment = BoxContainer.ALIGNMENT_END
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = 56
	v.offset_right = 620
	v.offset_bottom = -56
	s.add_child(v)
	load_title = W.label("", "TitleLabel")
	load_title.add_theme_font_size_override("font_size", 40)
	load_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	load_title.clip_text = true
	v.add_child(load_title)
	load_bar = BlockBar.new()
	load_bar.name = "Progress"
	v.add_child(load_bar)
	load_text = W.label("Preparing…", "BoneLabel")
	v.add_child(load_text)
	v.add_child(W.spacer(10))
	load_tip = W.label("", "BoneHint")
	load_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	load_tip.custom_minimum_size = Vector2(476, 40)
	load_tip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(load_tip)
	return s

func _reset_loading() -> void:
	load_bar.restart()
	load_text.text = "Preparing…"
	load_tip.text = TIPS[randi() % TIPS.size()]
	var wname := String(Game.world_info.get("name", ""))
	load_title.text = wname if wname != "" else "New world"
	# behind it, out of focus: where you last stood in this world (or the menu's valley, for a new one)
	var tex := WorldPicture.read(String(Game.world_info.get("id", "")))
	if tex == null and ResourceLoader.exists(BackdropScript.PICTURE): tex = load(BackdropScript.PICTURE)
	var m := load_view.material as ShaderMaterial
	m.set_shader_parameter("has_view", tex != null)
	m.set_shader_parameter("amount", 1.0)
	if tex != null:
		m.set_shader_parameter("view", ImageTexture.create_from_image(WorldPicture.soft(tex.get_image())))
		_load_shape = float(tex.get_width()) / tex.get_height()
	_fit_view(load_view, _load_shape)

## you arrive: the picture sharpens into the world itself
func _dissolve_loading() -> void:
	if _load_tw: _load_tw.kill()
	var m := load_view.material as ShaderMaterial
	_load_tw = create_tween()
	_load_tw.tween_method(func(x: float) -> void: m.set_shader_parameter("amount", x), 1.0, 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	_load_tw.tween_callback(func() -> void: load_view.visible = false)

func _on_loading_progress(d: Dictionary) -> void:
	var done := int(d.get("done", 0))
	var total := int(d.get("total", 0))
	load_bar.value = 100.0 * done / total if total > 0 else 0.0
	var text := String(d.get("text", ""))
	load_text.text = text if text != "" else "Growing the world… %d of %d" % [done, total]

# ── pause ──
func _build_pause() -> Control:
	var s := W.screen("Pause")
	var v := W.vbox(4)
	v.name = "Column"
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = 56
	v.offset_right = 620
	v.offset_bottom = -36
	s.add_child(v)
	pause_column = v
	pause_name = W.label("", "TitleLabel")
	pause_name.add_theme_font_size_override("font_size", 40)
	pause_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pause_name.clip_text = true
	v.add_child(pause_name)
	pause_info = W.label("", "BoneLabel")
	v.add_child(pause_info)
	v.add_child(W.spacer(18))
	var resume := MenuRow.new("Keep playing", true)
	resume.pressed.connect(func() -> void: Game.set_state(Game.State.PLAYING))
	resume.name = "Resume"
	pause_resume = resume
	v.add_child(resume)
	v.add_child(W.spacer(6))
	# (some controllers have no button left for it)
	var book := MenuRow.new("Field journal")
	book.name = "JournalButton"
	book.pressed.connect(func() -> void:
		Game.set_state(Game.State.PLAYING)
		Events.emit_event("journal_asked"))
	v.add_child(book)
	pause_friends = MenuRow.new("Open to friends")
	pause_friends.name = "Friends"
	pause_friends.pressed.connect(func() -> void: open_friends(true))
	v.add_child(pause_friends)
	pause_chat = MenuRow.new("Write to your friends")
	pause_chat.name = "Chat"
	pause_chat.pressed.connect(func() -> void:
		Game.set_state(Game.State.PLAYING)
		open_chat())
	v.add_child(pause_chat)
	var set_b := MenuRow.new("Settings")
	set_b.name = "SettingsButton"
	set_b.pressed.connect(open_settings)
	v.add_child(set_b)
	var quit := MenuRow.new("Save and leave")
	quit.name = "SaveQuit"
	quit.pressed.connect(func() -> void: Game.quit_to_menu())
	v.add_child(quit)
	return s

## the last frame, made tiny (main.gd _take_world_picture): it comes a moment after the menu opens
func set_pause_view(img: Image) -> void:
	var m := blur.material as ShaderMaterial
	m.set_shader_parameter("view", ImageTexture.create_from_image(img))
	m.set_shader_parameter("has_view", true)
	_pause_shape = float(img.get_width()) / img.get_height()
	_fit_view(blur, _pause_shape)

## a picture of another shape than the window fills it, and loses its edges
func _fit_view(what: ColorRect, shape: float) -> void:
	var now := root.size.x / maxf(root.size.y, 1.0)
	(what.material as ShaderMaterial).set_shader_parameter("fit", Vector2(1.0, shape / now) if now > shape else Vector2(now / shape, 1.0))

## the pause menu opens: the world goes out of focus and the rows come in, quicker than on the title
func _open_pause() -> void:
	if not is_inside_tree(): return
	_lose_focus(0.22, 0.0)
	var i := 0
	for c in pause_column.get_children():
		if c is MenuRow:
			(c as MenuRow).enter(0.03 + 0.04 * i)
			i += 1

func _lose_focus(seconds: float, grey: float) -> void:
	if _blur_tw: _blur_tw.kill()
	var m := blur.material as ShaderMaterial
	m.set_shader_parameter("amount", 0.0)
	m.set_shader_parameter("has_view", false)
	m.set_shader_parameter("grey", grey)
	_blur_tw = create_tween()
	_blur_tw.tween_method(func(x: float) -> void: m.set_shader_parameter("amount", x), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE)

func _on_hud_info(d: Dictionary) -> void:
	for k in d:
		info[k] = d[k]
	hud.on_info(d)
	if is_screen_visible("pause"):
		_refresh_pause()

## a long name in smaller letters, not with its end cut off
func _fit_pause_name() -> void:
	var wide := pause_name.get_theme_font("font").get_string_size(pause_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	pause_name.add_theme_font_size_override("font_size", clampi(floori(40.0 * 558.0 / maxf(wide, 1.0)), 16, 40))

func _refresh_pause() -> void:
	var m := FriendsScreen.main_node()
	var open_now := m != null and m.get("company") is Host
	pause_friends.visible = not Game.visiting()
	pause_friends.words = "Open to friends" if not open_now else "Friends in this world"
	pause_friends.sub = "" if not open_now else "%d here with you" % m.company.friends.size()
	pause_chat.visible = Game.together
	var wname := String(info.get("world", info.get("world_name", Game.world_info.get("name", ""))))
	var parts: Array[String] = []
	pause_name.text = wname if wname != "" else "Game menu"
	_fit_pause_name()
	if info.has("day"):
		parts.append("Day %s" % str(info.day))
	if Seasons.current != null and Seasons.current.over: parts.append(Seasons.current.date())
	if Pad.disconnected_in_play:
		parts.append("Controller disconnected" if not Pad.is_connected_pad() else "Controller reconnected")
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
	container.held_slot = clampi(hud.selected, 0, 8)
	container.today = int(info.get("day", 0))
	container.open(String(d.get("kind", "inventory")), inv, bool(d.get("creative", false)), data if data is Dictionary else {})
	_set_stack(["container"])
	if Game.state != Game.State.INVENTORY:
		Game.set_state(Game.State.INVENTORY)
	_apply_mouse_mode(Game.State.INVENTORY)
	_update_layers()

## the map screen ("open_map" from Navigation: M or View while playing)
func open_map(d: Dictionary) -> void:
	var n = d.get("nav", nav)
	if n == null or Game.state != Game.State.PLAYING or container.is_open:
		return
	map_screen.open(n)
	_set_stack(["map"])
	Game.set_state(Game.State.INVENTORY)
	_apply_mouse_mode(Game.State.INVENTORY)
	_update_layers()

func close_map() -> void:
	if not map_screen.is_open:
		return
	map_screen.close()
	if current_screen() == "map":
		_set_stack([])
	if Game.state == Game.State.INVENTORY:
		Game.set_state(Game.State.PLAYING)

## the Field Journal ("open_journal" from the world's journal: J while playing)
func open_journal(d: Dictionary) -> void:
	var j = d.get("journal")
	if j == null or Game.state != Game.State.PLAYING or container.is_open or map_screen.is_open:
		return
	journal_screen.open(j)
	_set_stack(["journal"])
	Game.set_state(Game.State.INVENTORY)
	_apply_mouse_mode(Game.State.INVENTORY)
	_update_layers()

func close_journal() -> void:
	if not journal_screen.is_open:
		return
	journal_screen.close()
	if current_screen() == "journal":
		_set_stack([])
	if Game.state == Game.State.INVENTORY:
		Game.set_state(Game.State.PLAYING)

## "Name your Mossling" (befriending one, or sneak + empty hand on yours): only from plain play
func open_pet_name(d: Dictionary, card := false) -> void:
	var m = d.get("mob")
	if m == null or not is_instance_valid(m) or Game.state != Game.State.PLAYING or container.is_open or map_screen.is_open or journal_screen.is_open:
		return
	pet_name_screen.open(m, card, d.get("inv"), bool(d.get("creative", false)))
	_set_stack(["pet_name"])
	Game.set_state(Game.State.INVENTORY)
	_apply_mouse_mode(Game.State.INVENTORY)
	_update_layers()

## the card's Pouch button: the Mossling's 9 slots in the chest window, with your inventory
func _open_pouch() -> void:
	var m = pet_name_screen.mob
	var inv = pet_name_screen.inv
	var cr := pet_name_screen.creative
	close_pet_name()
	if m == null or not is_instance_valid(m) or not (inv is Inventory) or not m.has_method("pouch_window"):
		return
	Events.emit_event("sfx", {"name": "cloth", "vol": 0.8})
	open_container({"kind": "chest", "inv": inv, "creative": cr, "data": m.pouch_window()})

## the Surveyor's Quill: your blueprints, or the one it has just drawn up
func open_plans(d: Dictionary) -> void:
	if not d.get("works") is Works or Game.state != Game.State.PLAYING or container.is_open or map_screen.is_open or journal_screen.is_open: return
	plans_screen.open(d.works, d.get("new"))
	_set_stack(["plans"])
	Game.set_state(Game.State.INVENTORY)
	_apply_mouse_mode(Game.State.INVENTORY)
	_update_layers()

func close_plans() -> void:
	if not plans_screen.is_open: return
	plans_screen.close()
	if current_screen() == "plans": _set_stack([])
	if Game.state == Game.State.INVENTORY: Game.set_state(Game.State.PLAYING)

func open_friends(hosting: bool) -> void:
	friends_screen.open(hosting)
	push_screen("friends")

func open_chat() -> void:
	if not Game.together or Game.state != Game.State.PLAYING or container.is_open or map_screen.is_open or journal_screen.is_open: return
	chat.open()
	_set_stack(["chat"])
	Game.set_state(Game.State.INVENTORY)
	_apply_mouse_mode(Game.State.INVENTORY)
	_update_layers()

func close_chat() -> void:
	if not chat.is_open: return
	chat.close()
	if current_screen() == "chat": _set_stack([])
	if Game.state == Game.State.INVENTORY: Game.set_state(Game.State.PLAYING)

func close_pet_name() -> void:
	if not pet_name_screen.is_open:
		return
	pet_name_screen.close()
	if current_screen() == "pet_name":
		_set_stack([])
	if Game.state == Game.State.INVENTORY:
		Game.set_state(Game.State.PLAYING)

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
		_apply_mouse_mode()

func _finish_close() -> void:
	var kind := container.close()
	Events.emit_event("container_closed", {"kind": kind})

func _on_inventory_changed(d: Dictionary) -> void:
	if container.is_open and (d.get("inv") == null or d.get("inv") == container.logic.inv):
		container.refresh()

# ── death ──
func _on_player_died(d: Dictionary) -> void:
	death.set_info(String(d.get("cause", "")), d.get("at"), bool(d.get("kept", false)), bool(d.get("echo", false)), String(d.get("wake", "")), bool(d.get("lost", false)), bool(d.get("empty", false)))
	death.set_tip(String(d.get("cause", "")), bool(d.get("first_nights", false)))
	if not is_screen_visible("death"):
		_open_death()

## the world loses its colour and its focus while the words come
func _open_death() -> void:
	var life: Array[String] = []
	var wname := String(info.get("world", info.get("world_name", Game.world_info.get("name", ""))))
	if wname != "": life.append(wname)
	if info.has("day"): life.append("Day %s" % str(info.day))
	death.set_life("  ·  ".join(life))
	show_screen("death")
	if not is_inside_tree(): return
	_lose_focus(1.6, 0.85)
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
func confirm(text: String, ok_label: String, on_ok: Callable, danger: bool = false, on_cancel: Callable = Callable(), cancel_label := "Cancel") -> void:
	modal_text.text = text
	modal_ok.text = ok_label
	modal_cancel.text = cancel_label
	modal_ok.theme_type_variation = "DangerButton" if danger else "PrimaryButton"
	_modal_ok_cb = on_ok
	_modal_cancel_cb = on_cancel
	modal.visible = true
	_focus_later(modal_cancel)
	_update_pad_bar()

func is_modal_open() -> bool:
	return modal.visible

func _modal_answer(ok: bool) -> void:
	var cb := _modal_ok_cb if ok else _modal_cancel_cb
	_close_modal()
	if cb.is_valid():
		cb.call()

func _close_modal() -> void:
	if modal:
		var was := modal.visible
		modal.visible = false
		if was:
			_update_pad_bar()
			if Pad.active:
				_focus_default.call_deferred()
	_modal_ok_cb = Callable()
	_modal_cancel_cb = Callable()
