extends Control
## In-game HUD: crosshair, 9-slot hotbar with item icons, counts and durability bars, the selected item's
## name, survival vitals (hearts, hunger, armor, air), the red hurt flash, debug panel (F3), FPS and
## coordinates readouts, and toasts. Fed only by the event bus (through UIRoot):
##   "hud_hotbar" {slots: [stack or null] × 9, selected}   "hud_vitals" {health, hunger, air, max_air, armor, creative}
##   "player_hurt" {amount, cause}   "hud_debug" {visible, text}   "hud_info" {coords, ...}   "toast" {text, kind?, key?}

const ItemIcon := preload("res://ui/item_icon.gd")
const W := preload("res://ui/widgets.gd")
const VitalsScript := preload("res://ui/vitals.gd")
const SlotView := preload("res://ui/slot_view.gd")
const Glyphs := preload("res://ui/glyphs.gd")
const Prompts := preload("res://ui/prompts.gd")
const CompassScript := preload("res://ui/compass.gd")
const MinimapScript := preload("res://ui/minimap.gd")
const SLOT_SIZE := 52.0
const SLOTS := 9
const MAX_TOASTS := 5

var crosshair: Control
var bottom_box: VBoxContainer
var hotbar: PanelContainer
var slot_nodes: Array[Control] = []
var slot_icons: Array = []
var slot_counts: Array[Label] = []
var slot_durs: Array = []
var vitals: VitalsScript
var hurt_flash: TextureRect
var item_name: Label
var debug_panel: PanelContainer
var debug_label: Label
var fps_label: Label
var coords_label: Label
var toasts: VBoxContainer
var compass: CompassScript
var minimap: MinimapScript
var _info_box: Control

var selected := 0
var slot_ids: Array[int] = []
var coords_text := ""
var _name_tween: Tween
var _fps_timer := 0.0
var _hotbar_seen := false
var _hurt_tween: Tween

func _init() -> void:
	name = "HUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for i in SLOTS:
		slot_ids.append(0)

func _ready() -> void:
	_build()

func _build() -> void:
	# red vignette when hurt (under everything else)
	hurt_flash = TextureRect.new()
	hurt_flash.name = "HurtFlash"
	hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hurt_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_flash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hurt_flash.stretch_mode = TextureRect.STRETCH_SCALE
	hurt_flash.texture = _vignette_texture()
	hurt_flash.modulate.a = 0.0
	hurt_flash.visible = false
	add_child(hurt_flash)

	# crosshair
	crosshair = Crosshair.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.custom_minimum_size = Vector2(24, 24)
	crosshair.size = Vector2(24, 24)
	crosshair.position = -Vector2(12, 12)
	add_child(crosshair)

	# bottom: item name over the hotbar
	var bottom := W.vbox(4)
	bottom_box = bottom
	bottom.name = "Bottom"
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -10
	add_child(bottom)
	item_name = W.label("", "HudLabel", HORIZONTAL_ALIGNMENT_CENTER)
	item_name.custom_minimum_size.y = 26
	item_name.modulate.a = 0.0
	bottom.add_child(item_name)
	vitals = VitalsScript.new()
	vitals.size_flags_horizontal = Control.SIZE_FILL
	bottom.add_child(vitals)
	hotbar = W.panel("HudPanel")
	hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(hotbar)
	var row := W.hbox(5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hotbar.add_child(row)
	for i in SLOTS:
		var s := Slot.new()
		s.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		row.add_child(s)
		var icon: Control = ItemIcon.new()
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 8
		icon.offset_top = 8
		icon.offset_right = -8
		icon.offset_bottom = -8
		s.add_child(icon)
		var n := W.label("", "SlotCount", HORIZONTAL_ALIGNMENT_RIGHT)
		n.set_anchors_preset(Control.PRESET_FULL_RECT)
		n.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		n.offset_right = -4
		n.offset_bottom = 1
		s.add_child(n)
		var dur := SlotView.DurBar.new()
		dur.set_anchors_preset(Control.PRESET_FULL_RECT)
		s.add_child(dur)
		slot_nodes.append(s)
		slot_icons.append(icon)
		slot_counts.append(n)
		slot_durs.append(dur)
	_refresh_selection()

	# top-left debug panel
	debug_panel = W.panel("DebugPanel")
	debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	debug_panel.position = Vector2(8, 64)     # under the compass's row, so they never overlap
	debug_panel.visible = false
	add_child(debug_panel)
	debug_label = W.label("", "HudSmall")
	debug_label.add_theme_constant_override("outline_size", 0)
	debug_label.add_theme_constant_override("line_spacing", 3)
	# long lines wrap instead of running off the screen (QA: "Frame ms" was cut off at 1024 and 1280 wide)
	debug_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	debug_label.custom_minimum_size.x = 400
	debug_panel.add_child(debug_label)

	# top-right readouts
	var info := W.vbox(2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	info.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	info.offset_right = -12
	info.offset_top = 8
	add_child(info)
	fps_label = W.label("", "HudSmall", HORIZONTAL_ALIGNMENT_RIGHT)
	coords_label = W.label("", "HudSmall", HORIZONTAL_ALIGNMENT_RIGHT)
	info.add_child(fps_label)
	info.add_child(coords_label)

	# toasts, bottom-right above the hotbar
	toasts = W.vbox(6)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.alignment = BoxContainer.ALIGNMENT_END
	toasts.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toasts.offset_right = -14
	toasts.offset_bottom = -110
	toasts.resized.connect(_trim_toasts)
	add_child(toasts)
	# boss name and health, top centre (listens for "boss_bar" itself), under the compass
	var boss := BossBar.new()
	boss.position.y = 64
	add_child(boss)
	# finding your way: the compass strip and the minimap (both read the world's Navigation)
	compass = CompassScript.new()
	add_child(compass)
	minimap = MinimapScript.new()
	add_child(minimap)
	_info_box = info
	update_readouts()

## the world's Navigation ("nav_ready"; null when the world closes)
func set_nav(n) -> void:
	compass.nav = n
	minimap.nav = n

func _process(delta: float) -> void:
	var __t := Perf.start()
	_perf__process(delta)
	Perf.add("hud", __t)

func _perf__process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 0.25
		update_readouts()

func update_readouts() -> void:
	var show_fps := bool(Settings.get_value("show_fps"))
	fps_label.visible = show_fps
	if show_fps:
		fps_label.text = "%d FPS" % int(Engine.get_frames_per_second())
	var show_coords := bool(Settings.get_value("show_coords")) and coords_text != ""
	coords_label.visible = show_coords
	coords_label.text = coords_text
	# a narrow window: the compass makes room for the minimap
	var middle := size.x * 0.5
	var left := minf(middle - CompassScript.WIDTH * 0.5, (size.x + minimap.offset_left - 8.0 if minimap.visible else size.x) - CompassScript.WIDTH)
	compass.offset_left = maxf(left, 0.0) - middle
	compass.offset_right = compass.offset_left + CompassScript.WIDTH
	# the FPS and coordinates sit under the minimap when it shows
	if _info_box != null:
		_info_box.offset_top = (minimap.bottom() + 6.0) if minimap.visible else 8.0

# ── event handlers (called by UIRoot) ──
func on_hotbar(d: Dictionary) -> void:
	var slots: Array = d.get("slots", [])
	var sel := int(d.get("selected", selected))
	var old_id: int = slot_ids[selected]
	var old_sel := selected
	for i in SLOTS:
		var id := 0
		var count := 0
		var frac := -1.0
		# an empty slot is null (stage 2), or {id: 0, count: 0} (stage 1)
		if i < slots.size() and slots[i] is Dictionary:
			var s: Dictionary = slots[i]
			id = int(s.get("id", 0))
			count = int(s.get("count", 0))
			if id <= 0 or count <= 0:
				id = 0
			else:
				frac = SlotView.durability_fraction(s)
		slot_ids[i] = id
		slot_icons[i].item_id = id
		slot_nodes[i].filled = id > 0
		slot_counts[i].text = str(count) if id != 0 and count > 1 else ""
		slot_durs[i].frac = frac
	selected = clampi(sel, 0, SLOTS - 1)
	_refresh_selection()
	var cur: int = slot_ids[selected]
	if cur != 0 and (selected != old_sel or cur != old_id or not _hotbar_seen):
		show_item_name(Data.name_of(cur))
	elif cur == 0 and selected != old_sel:
		_hide_item_name()
	_hotbar_seen = true

func _refresh_selection() -> void:
	for i in slot_nodes.size():
		var s: Slot = slot_nodes[i]
		s.selected = i == selected

func show_item_name(text: String) -> void:
	item_name.text = text
	if _name_tween:
		_name_tween.kill()
	item_name.modulate.a = 1.0
	_name_tween = create_tween()
	_name_tween.tween_interval(1.6)
	_name_tween.tween_property(item_name, "modulate:a", 0.0, 0.5)

func _hide_item_name() -> void:
	if _name_tween:
		_name_tween.kill()
	item_name.modulate.a = 0.0

## the crosshair's place, as a share of the screen (Player.crosshair_at); (-1, -1) hides it
var _no_aim := false
func place_crosshair(at: Vector2) -> void:
	_no_aim = at.x < 0.0
	crosshair.visible = not _overlaid and not _no_aim
	if not _no_aim:
		crosshair.position = (size * at - Vector2(12, 12)).round()

## under a container screen (which has its own hotbar) only toasts and readouts stay
func set_overlaid(on: bool) -> void:
	bottom_box.visible = not on
	crosshair.visible = not on and not _no_aim
	_overlaid = on
	if is_instance_valid(controls_card):
		controls_card.visible = not on
	if is_instance_valid(biome_label):
		biome_label.visible = not on

# ── the biome's name, when you walk into a new one ("biome_entered" {name}) ──
var biome_label: Label
var _biome_tween: Tween

func show_biome(biome_name: String) -> void:
	if biome_name == "":
		return
	if not is_instance_valid(biome_label):
		biome_label = W.label("", "HudLabel", HORIZONTAL_ALIGNMENT_CENTER)
		biome_label.name = "BiomeName"
		biome_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		biome_label.add_theme_font_size_override("font_size", 30)
		# readable over bright sky and busy leaves alike
		biome_label.add_theme_color_override("font_color", Color(0.96, 0.93, 0.85))
		biome_label.add_theme_constant_override("outline_size", 8)
		biome_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.7))
		biome_label.add_theme_constant_override("shadow_offset_y", 3)
		biome_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
		biome_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		biome_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		biome_label.anchor_top = 0.17
		biome_label.anchor_bottom = 0.17
		add_child(biome_label)
	biome_label.text = biome_name
	biome_label.visible = not _overlaid
	if _biome_tween:
		_biome_tween.kill()
	biome_label.modulate.a = 0.0
	_biome_tween = biome_label.create_tween()
	_biome_tween.tween_property(biome_label, "modulate:a", 1.0, 0.6)
	_biome_tween.tween_interval(2.5)
	_biome_tween.tween_property(biome_label, "modulate:a", 0.0, 1.2)

func on_vitals(d: Dictionary) -> void:
	vitals.set_vitals(d)

## the red vignette, stronger for bigger hits
func on_hurt(d: Dictionary) -> void:
	var amount := float(d.get("amount", 1.0))
	var peak := clampf(0.35 + amount * 0.07, 0.4, 0.85)
	if _hurt_tween:
		_hurt_tween.kill()
	hurt_flash.visible = true
	hurt_flash.modulate.a = maxf(hurt_flash.modulate.a, peak * 0.6)
	_hurt_tween = create_tween()
	_hurt_tween.tween_property(hurt_flash, "modulate:a", peak, 0.06)
	_hurt_tween.tween_property(hurt_flash, "modulate:a", 0.0, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_hurt_tween.tween_callback(func() -> void: hurt_flash.visible = false)

static func _vignette_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
	g.colors = PackedColorArray([Color(0.8, 0.05, 0.02, 0.0), Color(0.8, 0.05, 0.02, 0.06), Color(0.72, 0.04, 0.02, 0.5), Color(0.55, 0.02, 0.01, 0.9)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 1.02)
	t.width = 256
	t.height = 256
	return t

var _ammo: Label
var _ammo_box: VBoxContainer
var _reload_row: HBoxContainer
var _reload_bar: ProgressBar

## gun magazine / reserve, or arrows for the bow, at the bottom right
func ammo(d: Dictionary) -> void:
	if _ammo == null:
		# the count always stays on the same line; a reload shows as a small bar above it (the reload text used to
		# take the count's place and push it down a line, and in the play test it overlapped it)
		_ammo_box = W.vbox(4)
		_ammo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ammo_box.alignment = BoxContainer.ALIGNMENT_END
		_ammo_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_ammo_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_ammo_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_ammo_box.offset_right = -28
		_ammo_box.offset_bottom = -24
		add_child(_ammo_box)
		_reload_row = W.hbox(8)
		_reload_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_reload_row.alignment = BoxContainer.ALIGNMENT_END
		var rl := W.label("Reloading", "HudLabel")
		rl.name = "Word"
		rl.add_theme_font_size_override("font_size", 15)
		_reload_row.add_child(rl)
		_reload_bar = ProgressBar.new()
		_reload_bar.show_percentage = false
		_reload_bar.custom_minimum_size = Vector2(96, 8)
		_reload_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_reload_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_reload_bar.max_value = 1.0
		_reload_row.add_child(_reload_bar)
		_ammo_box.add_child(_reload_row)
		_ammo = W.label("", "HudLabel")
		_ammo.add_theme_font_size_override("font_size", 22)
		_ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_ammo_box.add_child(_ammo)
	var marks: Array = d.get("scope_marks", _marks)
	if marks != _marks and _scope != null: _scope.queue_redraw()
	_marks = marks
	scope(float(d.get("scope", 0.0)), String(d.get("scope_style", "scope")))
	_gun_hint(String(d.say) if d.has("say") else ("{reload} Let the string down" if d.get("bow", false) else ("{waypoint} Shove" if Pad.active else ("{strike} Shove" if Settings.key_for("strike") != "" else ""))) if d.get("hint", false) else "")
	(crosshair as Crosshair).focus = float(d.get("focus", 0)) / Guns.FOCUS_HITS
	_ammo_box.visible = bool(d.get("visible", false))
	_ammo.visible = _ammo_box.visible
	if not _ammo.visible:
		return
	var reserve := int(d.get("reserve", -1))
	var res_txt := "∞" if reserve < 0 else str(reserve)
	if d.has("text"):
		_ammo.text = String(d.text)
	elif d.get("bow", false):
		_ammo.text = "Arrows  %s" % res_txt
	else:
		_ammo.text = "%d / %d\n%s %s" % [int(d.mag), int(d.cap), res_txt, String(d.get("name", ""))]
	var reloading := float(d.get("reloading", -1.0))
	_reload_row.visible = reloading >= 0.0 and not d.get("bow", false)
	if _reload_row.visible:
		_reload_bar.value = reloading
		_reload_row.modulate.a = 0.6 if d.get("waiting", false) else 1.0
		(_reload_row.get_node("Word") as Label).text = "Reload" if d.get("waiting", false) else "Reloading"
	if d.get("jammed", false):
		_ammo.text = ("Misfire\n" if d.get("lock", false) else "Jammed\n") + _ammo.text.get_slice("\n", 0)
	_ammo.add_theme_color_override("font_color", Color("ff8a65") if (int(d.get("mag", 1)) == 0 or String(d.get("text", "")) == "No bait" or d.get("jammed", false)) and not d.get("bow", false) else Color.WHITE)

var _hint_row: Control
var _hint_text := ""

## a line over the hotbar: what else you can do with what you've just taken in your hand
func _gun_hint(text: String) -> void:
	if text == _hint_text: return
	_hint_text = text
	if is_instance_valid(_hint_row): _hint_row.queue_free()
	_hint_row = null
	if text == "": return
	_hint_row = Prompts.row(text)
	_hint_row.name = "GunHint"
	_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_box.add_child(_hint_row)

var _scope: Control
var _reflex: Control
var _scope_brass := false
var _marks: Array = []            # how far below the middle the scope is marked, as parts of half the height
var _glass: GradientTexture2D

func _draw_spyglass(c: Vector2, sz: Vector2) -> void:
	var u := minf(sz.x, sz.y) / 720.0
	var r := 318.0 * u
	# the glass: clear in the middle, darker and a touch warm towards the rim
	if _glass == null:
		_glass = GradientTexture2D.new()
		_glass.width = 256
		_glass.height = 256
		_glass.fill = GradientTexture2D.FILL_RADIAL
		_glass.fill_from = Vector2(0.5, 0.5)
		_glass.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.72, 0.9, 1.0])
		g.colors = PackedColorArray([Color(0.10, 0.07, 0.03, 0.0), Color(0.10, 0.07, 0.03, 0.0), Color(0.08, 0.055, 0.025, 0.28), Color(0.05, 0.035, 0.015, 0.85)])
		_glass.gradient = g
	_scope.draw_texture_rect(_glass, Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0), false)
	_scope.draw_arc(c, r + sz.length() * 0.25, 0.0, TAU, 128, Color(0.02, 0.016, 0.012, 1.0), sz.length() * 0.5)
	# the rim: turned brass, lit from above, in steps from the lit edge to the dark one
	for i in 9:
		var w := 2.4 * u
		var at := r + (i + 0.5) * w
		var lit: float = [0.35, 0.62, 0.95, 1.0, 0.8, 0.6, 0.5, 0.36, 0.2][i]
		for q in 48:
			var a := TAU * q / 48.0
			var up := 0.62 - 0.38 * sin(a + TAU / 96.0)      # (y goes down: -sin is up)
			_scope.draw_arc(c, at, a, a + TAU / 48.0 + 0.004, 4, Color(0.80, 0.62, 0.30) * lit * up + Color(0, 0, 0, 1), w + 0.6)
	# the cross: posts from the sides and below, fine hairs where they meet, so what you aim at stays in view
	var line := Color(0.03, 0.02, 0.01, 0.92)
	var post := 0.30 * r
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		_scope.draw_line(c + d * r, c + d * post, line, 5.0 * u)
		_scope.draw_line(c + d * post, c + d * 5.0 * u, line, maxf(1.0, 1.4 * u))
	_scope.draw_line(c + Vector2.UP * post * 0.45, c + Vector2.UP * 5.0 * u, line, maxf(1.0, 1.4 * u))
	_scope.draw_circle(c, maxf(1.0, 1.3 * u), line)
	# where a round is further out: short lines across the lower hair, shorter the further
	for i in _marks.size():
		var y := c.y + float(_marks[i]) * sz.y * 0.5
		var side := (11.0 - 3.0 * i) * u
		_scope.draw_line(Vector2(c.x - side, y), Vector2(c.x + side, y), line, maxf(1.0, 1.4 * u))

## the scope's view while aiming a scoped gun: a clear circle with fine crosshairs in a dark ring. On the sidearm
## the scope is a small reflex sight instead: a red dot in a thin ring, nothing else covered (style "reflex"). The long
## rifle's is an old spyglass (style "brass"): a worn brass rim, glass that darkens towards it, posts that end in fine hairs
func scope(amount: float, style := "scope") -> void:
	if _reflex == null:
		_reflex = Control.new()
		_reflex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_reflex.set_anchors_preset(Control.PRESET_FULL_RECT)
		_reflex.draw.connect(func() -> void:
			var sz := _reflex.size
			var c := sz * 0.5
			var u := minf(sz.x, sz.y) / 720.0   # sizes follow the screen, as the dark scope ring does
			# the reticle (the sight's frame is the gun model's): a thin red ring with a bright dot
			_reflex.draw_arc(c, 16.0 * u, 0.0, TAU, 48, Color(1.0, 0.2, 0.15, 0.75), 1.6 * u)
			_reflex.draw_circle(c, 2.2 * u, Color(1.0, 0.25, 0.18, 0.95)))
		_reflex.resized.connect(_reflex.queue_redraw)
		add_child(_reflex)
	_reflex.visible = style == "reflex" and amount > 0.85
	_reflex.modulate.a = clampf((amount - 0.85) / 0.15, 0.0, 1.0)
	# the red dot takes the crosshair's place
	crosshair.modulate.a = 1.0 - _reflex.modulate.a if _reflex.visible else 1.0
	if style == "reflex":
		amount = 0.0
	if _scope == null:
		_scope = Control.new()
		_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_scope.set_anchors_preset(Control.PRESET_FULL_RECT)
		_scope.draw.connect(func() -> void:
			var sz := _scope.size
			var r := minf(sz.x, sz.y) * 0.46
			var c := sz * 0.5
			var dark := Color(0, 0, 0, 0.96)
			if _scope_brass:
				_draw_spyglass(c, sz)
				return
			# the dark ring: everything outside the circle (drawn as thick arcs plus side bars)
			_scope.draw_arc(c, r + sz.length() * 0.25, 0.0, TAU, 96, dark, sz.length() * 0.5)
			_scope.draw_arc(c, r, 0.0, TAU, 96, Color(0, 0, 0, 0.6), 6.0)
			var line := Color(0, 0, 0, 0.85)
			_scope.draw_line(c - Vector2(r, 0), c - Vector2(8, 0), line, 2.0)
			_scope.draw_line(c + Vector2(8, 0), c + Vector2(r, 0), line, 2.0)
			_scope.draw_line(c - Vector2(0, r), c - Vector2(0, 8), line, 2.0)
			_scope.draw_line(c + Vector2(0, 8), c + Vector2(0, r), line, 2.0)
			_scope.draw_circle(c, 2.0, Color(0.9, 0.15, 0.1)))
		_scope.resized.connect(_scope.queue_redraw)
		add_child(_scope)
	if _scope_brass != (style == "brass"):
		_scope_brass = style == "brass"
		_scope.queue_redraw()
	_scope.visible = amount > 0.85
	_scope.modulate.a = clampf((amount - 0.85) / 0.15, 0.0, 1.0)
	# nothing runs across the glass: the compass goes, and the hotbar's chosen slot, which would stand out of the dark
	var rest := 1.0 - _scope.modulate.a if _scope.visible else 1.0
	compass.modulate.a = rest
	bottom_box.modulate.a = rest
	if _scope.visible and _scope_brass:
		crosshair.modulate.a = 1.0 - _scope.modulate.a      # the hairs take its place

var _blackout: ColorRect

## a full-screen fade to black and back (sleeping)
func fade(d: Dictionary) -> void:
	if _blackout == null:
		_blackout = ColorRect.new()
		_blackout.color = Color(0, 0, 0, 0)
		_blackout.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_blackout.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_blackout)
	var tw := _blackout.create_tween()
	tw.tween_property(_blackout, "color:a", 1.0 if d.get("on", false) else 0.0, float(d.get("seconds", 1.0)))

func on_debug(d: Dictionary) -> void:
	debug_panel.visible = bool(d.get("visible", debug_panel.visible))
	if d.has("text"):
		debug_label.text = String(d.text)
	debug_panel.reset_size()

func on_info(d: Dictionary) -> void:
	if d.has("coords"):
		coords_text = String(d.coords)
		update_readouts()

## pickups merge into one note per item while it's showing ("+12 Cobblestone"), so mining doesn't spam
var _pickups := {}     # item id -> {panel, label, count}

func pickup(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	var n := int(d.get("count", 1))
	var e: Dictionary = _pickups.get(id, {})
	if not e.is_empty() and is_instance_valid(e.panel) and not (e.panel as Control).is_queued_for_deletion():
		e.count = int(e.count) + n
		(e.label as Label).text = "+%d %s" % [e.count, Data.name_of(id)]
		_fade(e.panel)
		return
	var p := toast({"text": "+%d %s" % [n, Data.name_of(id)], "icon": id})
	if p != null:
		_pickups[id] = {"panel": p, "label": p.get_meta("label"), "count": n}

func _fade(p: Control) -> void:
	if p.has_meta("tween"):
		var old: Tween = p.get_meta("tween")
		if old and old.is_valid(): old.kill()
	p.modulate.a = 1.0
	var tw := p.create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)
	p.set_meta("tween", tw)

## a small window has no room for five long ones: the oldest goes before the stack is up behind the minimap
func _trim_toasts() -> void:
	var room := size.y + toasts.offset_bottom - (minimap.bottom() + 6.0 if minimap != null and minimap.visible else 8.0)
	var all := toasts.get_children()
	for i in range(all.size() - 1, -1, -1):
		room -= (all[i] as Control).get_combined_minimum_size().y + 6.0
		if room < -6.0 and i < all.size() - 1:
			_drop_toast.call_deferred(all[i])
			all[i].queue_free()

func _drop_toast(c: Node) -> void:
	if is_instance_valid(c) and c.get_parent() == toasts: toasts.remove_child(c)      # (a newer one may have replaced it since)

## seconds a message stays: as long as it takes to read
static func reading_time(text: String) -> float:
	return clampf(text.length() * 0.055, 2.4, 9.0)

func toast(d: Dictionary) -> Control:
	var text := String(d.get("text", ""))
	if text == "":
		return null
	# a toast with a key replaces the one before it with that key (screenshots: one line with a count, not a stack)
	# (and the same words again replace themselves: holding use on the mill filled the corner with one tip)
	var key := String(d.get("key", text))
	if key != "":
		for c in toasts.get_children():
			if String(c.get_meta("key", "")) == key:
				toasts.remove_child(c)
				c.queue_free()
	while toasts.get_child_count() >= MAX_TOASTS:
		var oldest := toasts.get_child(0)
		toasts.remove_child(oldest)
		oldest.queue_free()
	var p := W.panel("ToastPanel")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if key != "":
		p.set_meta("key", key)
	if String(d.get("kind", "")) == "warn":
		var sb: StyleBoxFlat = (p.get_theme_stylebox("panel", "ToastPanel") as StyleBoxFlat).duplicate()
		sb.border_color = Color("d4573a")
		p.add_theme_stylebox_override("panel", sb)
	var row := W.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	var icon_id := int(d.get("icon", 0))
	if icon_id > 0:
		var ic: Control = ItemIcon.new()
		ic.custom_minimum_size = Vector2(24, 24)
		ic.item_id = icon_id
		row.add_child(ic)
	var l := W.label(text, "HudLabel")
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_constant_override("outline_size", 0)
	# long toasts (a screenshot's full path) wrap instead of running off the screen
	if text.length() > 60 and not text.contains("{"):
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 520
	if text.contains("{"):
		# "{jump} to ollie": the key or controller button bound to each action, as a glyph
		var prompt := Prompts.row(text, "HudLabel", 15, 22.0)
		for c in prompt.get_children():
			if c is Label:
				(c as Label).add_theme_constant_override("outline_size", 0)
		row.add_child(prompt)
		l.text = Prompts.plain(text)
		l.visible = false
		row.add_child(l)
	else:
		row.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	toasts.add_child(p)
	p.set_meta("label", l)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	tw.tween_interval(reading_time(text))
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)
	p.set_meta("tween", tw)
	return p

# ── pieces ──
class Crosshair extends Control:
	var focus := 0.0:                # 0..1: how well the gun has settled on one foe. Four small corners close in on the cross
		set(v):
			if v != focus:
				focus = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var shadow := Color(0, 0, 0, 0.55)
		var white := Color(1, 1, 1, 0.92)
		# dark outline first so the cross reads on snow and sky alike
		draw_rect(Rect2(c.x - 2, c.y - 11, 4, 22), shadow)
		draw_rect(Rect2(c.x - 11, c.y - 2, 22, 4), shadow)
		draw_rect(Rect2(c.x - 1, c.y - 10, 2, 20), white)
		draw_rect(Rect2(c.x - 10, c.y - 1, 20, 2), white)
		if focus > 0.0:
			var far := roundf(lerpf(19.0, 8.0, focus))
			var gold := Color(1.0, 0.82, 0.42, 0.35 + 0.6 * focus)
			for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var at := c + k * far
				for bar: Rect2 in [Rect2(at, Vector2(-5.0 * k.x, 2.0 * -k.y)), Rect2(at, Vector2(2.0 * -k.x, -5.0 * k.y))]:
					draw_rect(bar.abs().grow(1.0), Color(0, 0, 0, 0.4 * gold.a))
					draw_rect(bar.abs(), gold)

class Slot extends Control:
	var filled := false:
		set(v):
			if v != filled:
				filled = v
				queue_redraw()
	var selected := false:
		set(v):
			if v != selected:
				selected = v
				z_index = 1 if v else 0
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(SlotView.pocket("held" if selected else "hud"), r.grow_individual(2, 5, 2, 2) if selected else r)
		if filled: draw_texture_rect(SlotView.light(), r, false)

var _saved: Control
var _saved_tween: Tween

## a small "Saved" note with a disk icon at the bottom left after each save (manual, autosave, pause)
func saved(_d: Dictionary) -> void:
	if _saved == null:
		_saved = HBoxContainer.new()
		_saved.name = "SavedNote"
		_saved.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_saved.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_saved.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_saved.offset_left = 22
		_saved.offset_bottom = -20
		_saved.add_theme_constant_override("separation", 8)
		var icon := _SaveIcon.new()
		icon.custom_minimum_size = Vector2(18, 18)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_saved.add_child(icon)
		var l := W.label("Saved", "HudLabel")
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", UITheme.BONE)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_saved.add_child(l)
		add_child(_saved)
	if _saved_tween != null:
		_saved_tween.kill()
	_saved.modulate.a = 0.0
	_saved_tween = create_tween()
	_saved_tween.tween_property(_saved, "modulate:a", 0.9, 0.15)
	_saved_tween.tween_interval(1.4)
	_saved_tween.tween_property(_saved, "modulate:a", 0.0, 0.6)

class _SaveIcon extends Control:
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r.grow(1.0), Color(0, 0, 0, 0.45))
		draw_rect(r, UITheme.OCHRE)
		# the shutter and the label of a little disk
		draw_rect(Rect2(size.x * 0.22, 0, size.x * 0.5, size.y * 0.34), UITheme.INK)
		draw_rect(Rect2(size.x * 0.52, size.y * 0.05, size.x * 0.12, size.y * 0.22), UITheme.OCHRE)
		draw_rect(Rect2(size.x * 0.16, size.y * 0.52, size.x * 0.68, size.y * 0.4), UITheme.BONE)

# ── first-run controls card ──
## the main controls, left of centre, as the keys (or pad buttons) actually bound to them
const CONTROLS_ROWS := [
	"{move} Move  {look} Look",
	"{jump} Jump  {sneak} Crouch  {sprint} Sprint",
	"{attack} Break / attack  {use} Place / use",
	"{inventory} Inventory and crafting",
	"{map} Map  {journal} Journal  {pause} Menu",
]
const CONTROLS_SECONDS := 22.0
var controls_card: PanelContainer
var _controls_tween: Tween
var _controls_listening := false
var _overlaid := false

## shows the card for a while, then fades it out. It follows a switch to or from a controller.
## what the Surveyor's Quill does now, in a line under the compass ("" takes it away)
var _quill: PanelContainer

func quill_hint(text: String) -> void:
	if is_instance_valid(_quill):
		_quill.queue_free()
		_quill = null
	if text == "": return
	_quill = W.panel("ToastPanel")
	_quill.name = "QuillHint"
	_quill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_quill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_quill.offset_top = 56
	_quill.visible = not _overlaid
	_quill.add_child(Prompts.row(text))
	add_child(_quill)

func show_controls(seconds := CONTROLS_SECONDS) -> void:
	if not is_instance_valid(controls_card):
		controls_card = W.panel("ToastPanel")
		controls_card.name = "ControlsCard"
		controls_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		controls_card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		controls_card.grow_vertical = Control.GROW_DIRECTION_BOTH
		controls_card.offset_left = 16
		controls_card.visible = not _overlaid
		add_child(controls_card)
	_fill_controls_card()
	if _controls_tween:
		_controls_tween.kill()
	controls_card.modulate.a = 0.0
	_controls_tween = controls_card.create_tween()
	_controls_tween.tween_property(controls_card, "modulate:a", 1.0, 0.5)
	_controls_tween.tween_interval(seconds)
	_controls_tween.tween_property(controls_card, "modulate:a", 0.0, 1.2)
	_controls_tween.tween_callback(hide_controls)
	if not _controls_listening:
		_controls_listening = true
		Events.on("input_device_changed", _on_controls_device)

func hide_controls() -> void:
	if _controls_tween:
		_controls_tween.kill()
		_controls_tween = null
	if is_instance_valid(controls_card):
		controls_card.queue_free()
	controls_card = null
	if _controls_listening:
		_controls_listening = false
		Events.off("input_device_changed", _on_controls_device)

func _on_controls_device(_d: Dictionary) -> void:
	if is_instance_valid(controls_card):
		_fill_controls_card()

func _fill_controls_card() -> void:
	for c in controls_card.get_children():
		controls_card.remove_child(c)
		c.queue_free()
	var box := W.vbox(7)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls_card.add_child(box)
	var title := W.label("Controls", "HudLabel")
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_constant_override("outline_size", 0)
	box.add_child(title)
	for text in CONTROLS_ROWS:
		var r := Prompts.row(text, "HudLabel", 14, 22.0)
		for c in r.get_children():
			if c is Label:
				(c as Label).add_theme_constant_override("outline_size", 0)
		box.add_child(r)
	var foot := W.label("Shown once. Settings > Interface brings it back.", "HudLabel")
	foot.add_theme_font_size_override("font_size", 12)
	foot.add_theme_constant_override("outline_size", 0)
	foot.modulate.a = 0.75
	box.add_child(foot)
