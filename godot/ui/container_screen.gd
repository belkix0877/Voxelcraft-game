extends Control
## The container screens: the player's inventory (armor, 2×2 crafting), workbench (3×3), furnace,
## chest, a villager's trades and the creative palette, with the recipe book beside the crafting grid, item tooltips and the
## stack held on the mouse. UIRoot opens it on "open_container" and closes it (E, Escape, ×).
## The rules live in slot_logic.gd; this script builds the window, draws it and turns mouse and keys
## into those rules:
##   left/right click, shift-click, number keys 1–9 over a slot, double-click (collect), drag to spread
##   (left: evenly, right: one each), Q over a slot (drop one, Ctrl: all), click outside to throw.
## On a controller a virtual cursor (ui/virtual_cursor.gd) stands in for the mouse: A = left click,
## X = right click, Y = shift-click, LB/RB = tabs, D-pad = slot to slot, right stick = scroll; B closes.

signal close_requested

const Logic := preload("res://ui/slot_logic.gd")
const SlotView := preload("res://ui/slot_view.gd")
const ItemIcon := preload("res://ui/item_icon.gd")
const Vitals := preload("res://ui/vitals.gd")
const W := preload("res://ui/widgets.gd")
const ThemeBuilder := preload("res://ui/theme.gd")
const TradePanel := preload("res://ui/trade_panel.gd")
const VirtualCursor := preload("res://ui/virtual_cursor.gd")
const Prompts := preload("res://ui/prompts.gd")
const PlayerPreview := preload("res://ui/player_preview.gd")

const GAP := 4
const COLS := 9
const PALETTE_ROWS := 5
const BOOK_COLS := 5
const TABS := [["blocks", "Blocks"], ["tools", "Tools & combat"], ["food", "Food"], ["materials", "Materials"]]
const TITLES := {"inventory": "Inventory", "table": "Workbench", "furnace": "Furnace", "chest": "Chest", "gunsmith": "Gunsmith bench", "trade": "Trades"}

## the recipe book stays open or closed between screens, as the player left it
static var book_open := false
static var craftable_only := false
static var palette_tab := "blocks"

var logic := Logic.new()
var is_open := false
var area := Vector2(1280, 720)
var vitals := {}                       # last "hud_vitals", for the inventory's stats card

var holder: Control
var window: PanelContainer
var book: PanelContainer
var slot_views: Array = []             # every SlotView on screen (hit-testing and refresh)
var hover_view: SlotView
var cursor_view: CursorView
var tip: PanelContainer
var tip_box: VBoxContainer
var close_button: Button
var sort_button: Button
var book_button: Button
var stats := {}                        # "health"/"hunger"/"armor"/"damage"/"wind" -> Label
var you: Control = null                # the live 3D you (survival inventory only)
var held_slot := 0                     # the hotbar slot in your hand (UIRoot sets it when it opens this)
var today := 0                         # the world's day, for "Second Wind ready"
var flame: Gauge
var arrow: Gauge
var craft_arrow: Gauge
var trades: TradePanel                 # the villager's offers (kind "trade")
var _furnace_sig := ""
var _mouse := Vector2.ZERO             # last mouse position, in viewport pixels (from the events)
var _opened_frame := -1
var vcursor: VirtualCursor             # the controller's pointer
var pad_hints: Control                 # the controller's button hints under the window
const BOOK_HINT := "Click a recipe to lay it out, again for more.\nShift-click for as many as you can."
const BOOK_HINT_PAD := "{take} on a recipe lays it out, again for more.\n{quick_move} for as many as you can."
var _pad_was_active := false

# creative palette
var palette_views: Array = []
var palette_scroll: ScrollContainer
var search: LineEdit
var tab_buttons := {}

# recipe book
var book_entries: Array = []           # {id, count, recipes: Array}
var book_views: Array = []
var book_search: LineEdit
var book_check: CheckBox
var free_recipes := false      # creative at a table or bench: the book lists everything and hands it over
var book_status: Label
var book_scroll: ScrollContainer
## the book's parts, in order: what you can make now, what you have half or more of, and the rest
const BOOK_PARTS := ["You can make now", "Nearly there", "Everything else"]
const NEARLY := 0.5
var book_heads: Array[Label] = []
var book_grids: Array[GridContainer] = []
var _book_unsorted := false    # something changed while the pointer was on a recipe: sorted once it leaves

func _init() -> void:
	name = "Container"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

func _ready() -> void:
	holder = Control.new()
	holder.name = "Holder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	window = W.panel()
	window.name = "Window"
	holder.add_child(window)
	book = W.panel()
	book.name = "RecipeBook"
	book.visible = false
	holder.add_child(book)
	_build_tooltip()
	cursor_view = CursorView.new()
	cursor_view.name = "Cursor"
	cursor_view.z_index = 20
	add_child(cursor_view)
	vcursor = VirtualCursor.new()
	vcursor.name = "PadCursor"
	vcursor.screen = self
	add_child(vcursor)
	pad_hints = Control.new()
	pad_hints.name = "PadHints"
	pad_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad_hints.visible = false
	add_child(pad_hints)
	Events.on("input_device_changed", _on_device_changed)

func _exit_tree() -> void:
	Events.off("input_device_changed", _on_device_changed)

# ── opening and closing ──
## builds the window for a container and shows its contents
func open(kind: String, inv: Inventory, creative := false, data := {}) -> void:
	free_recipes = creative and kind != "inventory"
	logic.all_known = creative
	logic.open(kind, inv, creative and kind == "inventory", data)
	is_open = true
	_mouse = get_viewport().get_mouse_position() if is_inside_tree() else Vector2.ZERO
	_opened_frame = Engine.get_process_frames()
	_build_window()
	_build_book()
	refresh()
	Pad.cursor_mode = true
	_pad_was_active = false
	_update_pad_mode()
	_layout.call_deferred()
	_layout()

## puts the grid and cursor back (overflow is thrown as "drop_stack") and forgets the container.
## Returns the kind that was open. UIRoot changes the state and announces "container_closed".
func close() -> String:
	if not is_open:
		return ""
	vcursor.release_all()
	logic.drag_end()
	for s in logic.return_items():
		Events.emit_event("drop_stack", {"stack": s})
	is_open = false
	Pad.cursor_mode = false
	vcursor.visible = false
	pad_hints.visible = false
	_set_hover(null)
	tip.visible = false
	cursor_view.set_stack(null)
	logic.inv.changed()
	return logic.kind

func kind() -> String:
	return logic.kind

## true for the creative palette screen
func creative() -> bool:
	return logic.creative

# ── layout ──
func fit(p_area: Vector2) -> void:
	area = p_area
	_layout()

func _layout() -> void:
	if window == null or not is_open:
		return
	var ws := window.get_combined_minimum_size()
	var total := ws
	var bs := Vector2.ZERO
	if book.visible:
		bs = book.get_combined_minimum_size()
		total = Vector2(bs.x + 8.0 + ws.x, maxf(ws.y, bs.y))
	window.size = ws
	window.position = Vector2(bs.x + 8.0 if book.visible else 0.0, (total.y - ws.y) * 0.5)
	if book.visible:
		book.position = Vector2.ZERO
		book.size = Vector2(bs.x, total.y)
	# the controller's hints take a strip under the window
	var hint_h := 0.0
	var hs := Vector2.ZERO
	var hk := 1.0
	var hint_row := pad_hints.get_node_or_null("Row") as Control if pad_hints != null and pad_hints.visible else null
	if hint_row != null:
		hs = hint_row.get_combined_minimum_size()
		hk = minf(1.0, (area.x - 24.0) / maxf(hs.x, 1.0))     # a narrow window shrinks the strip to fit
		hint_h = hs.y * hk + 10.0
	var s := minf(1.0, minf((area.x - 24.0) / total.x, (area.y - 24.0 - hint_h) / total.y))
	holder.scale = Vector2(s, s)
	holder.size = total
	holder.position = ((area - Vector2(0, hint_h) - total * s) * 0.5).floor()
	if hint_row != null:
		hint_row.position = Vector2.ZERO
		hint_row.size = hs
		pad_hints.size = hs
		pad_hints.scale = Vector2(hk, hk)
		pad_hints.position = Vector2((area.x - hs.x * hk) * 0.5, holder.position.y + total.y * s + 8.0).floor()

# ── building ──
func _clear(c: Control) -> void:
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()

func _slot(r: Dictionary, style := "slot") -> SlotView:
	var v := SlotView.new(r, style)
	slot_views.append(v)
	return v

func _slot_grid(k: String, from: int, count: int, cols := COLS) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", GAP)
	g.add_theme_constant_override("v_separation", GAP)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(from, from + count):
		g.add_child(_slot(Logic.ref(k, i)))
	return g

func _build_window() -> void:
	_clear(window)
	slot_views.clear()
	palette_views.clear()
	tab_buttons.clear()          # (they went with the window; kept, they stopped the controller's pointer in the next box)
	stats.clear()
	you = null
	flame = null
	arrow = null
	craft_arrow = null
	trades = null
	book_button = null
	hover_view = null
	var v := W.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(v)
	var head := W.hbox(8)
	v.add_child(head)
	if logic.creative:
		head.add_child(_build_tabs())
	else:
		var title_text := String(logic.data.get("title", TITLES.get(logic.kind, "Inventory")))
		var title := W.label(title_text, "HeadingLabel")
		title.name = "Title"
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(title)
	close_button = Button.new()
	close_button.name = "Close"
	close_button.icon = ThemeBuilder.cross_icon(ThemeBuilder.BONE)
	close_button.tooltip_text = Prompts.plain("Close ({inventory})", false)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(40, 36)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.add_theme_constant_override("icon_max_width", 14)
	close_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pad_styles(close_button, "Button", 10, 6)
	close_button.pressed.connect(func() -> void:
		W.click()
		close_requested.emit())
	if logic.kind == "inventory":
		head.add_child(_sort_button())
	head.add_child(close_button)

	match logic.kind:
		"inventory":
			v.add_child(_build_palette() if logic.creative else _build_inventory_top())
		"table", "gunsmith":
			v.add_child(_build_crafting(3))
		"furnace":
			v.add_child(_build_furnace())
		"chest":
			v.add_child(_slot_grid("chest", 0, (logic.data.slots as Array).size()))
		"trade":
			trades = TradePanel.new(logic.inv, logic.data)
			slot_views.append_array(trades.views)
			v.add_child(trades)
	if logic.kind != "inventory":
		v.add_child(W.spacer(2))
		var inv_row := W.hbox(8)
		inv_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var inv_label := W.label("INVENTORY", "FieldLabel")
		inv_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inv_label.size_flags_vertical = Control.SIZE_SHRINK_END
		inv_row.add_child(inv_label)
		inv_row.add_child(_sort_button())
		v.add_child(inv_row)
	else:
		v.add_child(W.spacer(6))
	# centred: the row above them (armor, the 3D you, stats, crafting) can be wider than nine slots
	for part in [_slot_grid("inv", 9, 27), W.spacer(4), _slot_grid("inv", 0, 9)]:
		(part as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(part)

## Sort: tidies the inventory above the hotbar (Inventory.sort)
func _sort_button() -> Button:
	var b := Button.new()
	b.name = "Sort"
	sort_button = b
	b.text = "Sort"
	b.tooltip_text = "Stack and sort your inventory (the hotbar stays as it is)"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 30 if logic.kind != "inventory" else 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 14)
	_pad_styles(b, "Button", 12, 4)
	b.pressed.connect(func() -> void:
		W.click()
		if logic.inv.sort():
			logic.inv.changed())
	return b

## survival inventory: armor column, the live 3D you, a stats card, and the 2×2 crafting grid
func _build_inventory_top() -> Control:
	var row := W.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var armor := W.vbox(GAP)
	armor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 4:
		var sv := _slot(Logic.ref("armor", i))
		sv.ghost_id = _armor_ghost(i)
		armor.add_child(sv)
	row.add_child(armor)
	var frame := W.panel("InsetPanel")
	frame.name = "YouFrame"
	frame.clip_contents = true
	you = PlayerPreview.new()
	you.custom_minimum_size = Vector2(104, 0)
	you.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(you)
	row.add_child(frame)
	row.add_child(_build_stats())
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sp)
	row.add_child(_build_crafting(2))
	return row

## a button with tighter padding than the theme's (h, and v unless -1)
static func _pad_styles(b: Button, type: String, h: float, v: float) -> void:
	var t := ThemeBuilder.build()
	for sb in ["normal", "hover", "pressed", "hover_pressed"]:
		var box: StyleBox = t.get_stylebox(sb, type)
		if box == null:
			continue
		box = box.duplicate()
		box.content_margin_left = h
		box.content_margin_right = h
		if v >= 0.0:
			var sink := box.content_margin_top - box.content_margin_bottom
			box.content_margin_top = v + maxf(0.0, sink) * 0.5
			box.content_margin_bottom = v - maxf(0.0, sink) * 0.5
		b.add_theme_stylebox_override(sb, box)

func _armor_ghost(slot: int) -> int:
	var best := 0
	for id in Data.items:
		var a: Dictionary = Data.items[id].get("armor", {})
		if not a.is_empty() and int(a.get("slot", -1)) == slot and (best == 0 or int(a.get("mat", 9)) == 0):
			best = int(id)
			if int(a.get("mat", 9)) == 0:
				break
	return best

func _build_stats() -> Control:
	var card := W.panel("InsetPanel")
	card.name = "Stats"
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.custom_minimum_size.x = 118
	var v := W.vbox(10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	for row in [["health", "heart"], ["hunger", "food"], ["armor", "armor"]]:
		var h := W.hbox(8)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := Vitals.Sign.new(String(row[1]))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var l := W.label("", "ValueLabel")
		l.name = String(row[0]).capitalize()
		h.add_child(l)
		v.add_child(h)
		stats[row[0]] = l
	# what a blow with the thing in your hand does, with its icon
	var h := W.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := ItemIcon.new()
	ic.name = "Icon"
	ic.custom_minimum_size = Vector2(18, 18)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var l := W.label("", "ValueLabel")
	l.name = "Damage"
	h.add_child(l)
	v.add_child(h)
	stats.damage = l
	var wl := W.label("Second Wind\nready", "FieldLabel")
	wl.name = "Wind"
	wl.add_theme_color_override("font_color", Color("8fd8e8"))
	v.add_child(wl)
	stats.wind = wl
	return card

## the damage one blow or shot with `s` does, as the stats card shows it: "6 dmg", "8 × 3 dmg" for a shotgun's pellets
static func damage_text(s) -> String:
	if s == null:
		return "1 dmg"
	var g := Guns.spec(int(s.id))
	if not g.is_empty():
		var n := int(g.get("pellets", 1))
		return ("%d × " % n if n > 1 else "") + "%s dmg" % _num(float(g.get("dmg", 0.0)))
	if int(s.id) == int(Data.item_ids.get("BOW", -1)):
		return "6 dmg"
	return "%s dmg" % _num(float(Items.info(int(s.id)).get("dmg", 1.0)))

func _update_stats() -> void:
	if stats.is_empty():
		return
	var has_vitals := not vitals.is_empty()
	(stats.health as Label).get_parent().visible = has_vitals
	(stats.hunger as Label).get_parent().visible = has_vitals
	if has_vitals:
		(stats.health as Label).text = _half_units(float(vitals.get("health", 20))) + " / 10"
		(stats.hunger as Label).text = _half_units(float(vitals.get("hunger", 20))) + " / 10"
	(stats.armor as Label).text = "%d / 24" % logic.inv.armor_points()
	var held = logic.inv.slots[held_slot]
	(stats.damage as Label).text = damage_text(held)
	((stats.damage as Label).get_parent().get_node("Icon") as Control).set("item_id", 0 if held == null else int(held.id))
	(stats.wind as Label).visible = logic.inv.count(int(Data.item_ids.get("SECOND_WIND", -1))) > 0 \
		and int(Game.world_info.get("second_wind_day", -1)) != today
	if you != null:
		you.dress(logic.inv.armor, held)

## 0–20 points shown as hearts: 17 → "8.5"
static func _half_units(points: float) -> String:
	var h := ceilf(points) / 2.0
	return str(int(h)) if is_equal_approx(h, floorf(h)) else "%.1f" % h

## a w×w crafting grid, arrow and result slot, with the recipe book toggle under it
func _build_crafting(w: int) -> Control:
	var col := W.vbox(6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if w == 3 else Control.SIZE_SHRINK_END
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if w == 2:
		col.add_child(W.label("CRAFTING", "FieldLabel"))
	var row := W.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	row.add_child(_slot_grid("grid", 0, w * w, w))
	craft_arrow = Gauge.new("arrow")
	craft_arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(craft_arrow)
	var out := _slot(Logic.ref("out"), "result")
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(out)
	book_button = Button.new()
	book_button.name = "RecipeToggle"
	book_button.text = "Recipe book"
	book_button.theme_type_variation = "SegButton"
	book_button.toggle_mode = true
	book_button.focus_mode = Control.FOCUS_NONE
	book_button.custom_minimum_size.y = 38
	book_button.add_theme_font_size_override("font_size", 15)
	book_button.tooltip_text = "Show the recipes you can make"
	book_button.set_pressed_no_signal(book_open)
	book_button.toggled.connect(func(on: bool) -> void:
		W.click()
		set_book_open(on))
	col.add_child(book_button)
	return col

func _build_furnace() -> Control:
	var row := W.hbox(18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var left := W.vbox(6)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_slot(Logic.ref("furnace", 0)))
	flame = Gauge.new("flame")
	flame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_child(flame)
	left.add_child(_slot(Logic.ref("furnace", 1)))
	row.add_child(left)
	arrow = Gauge.new("arrow")
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(arrow)
	var out := _slot(Logic.ref("furnace", 2), "result")
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(out)
	var wrap := CenterContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(row)
	return wrap

# ── creative palette ──
func _build_tabs() -> Control:
	var tabs := W.hbox(4)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_buttons.clear()
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for t in TABS:
		var key := String(t[0])
		var b := Button.new()
		b.name = "Tab_" + key
		b.text = String(t[1])
		b.theme_type_variation = "SegButton"
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 38
		b.add_theme_font_size_override("font_size", 15)
		_pad_styles(b, "SegButton", 11, -1)
		b.pressed.connect(func() -> void:
			W.click()
			set_palette_tab(key))
		tabs.add_child(b)
		tab_buttons[key] = b
	return tabs

func _build_palette() -> Control:
	var v := W.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := W.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	search = LineEdit.new()
	search.name = "Search"
	search.placeholder_text = "Search all items"
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search.custom_minimum_size.y = 40
	search.text_changed.connect(func(_t: String) -> void: _filter_palette())
	row.add_child(search)
	var trash := _slot(Logic.ref("trash"), "trash")
	trash.name = "Trash"
	row.add_child(trash)
	var inset := W.panel("InsetPanel")
	v.add_child(inset)
	palette_scroll = ScrollContainer.new()
	palette_scroll.name = "Palette"
	palette_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	palette_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	palette_scroll.custom_minimum_size = Vector2(0, PALETTE_ROWS * (SlotView.SIZE + GAP) - GAP)
	inset.add_child(palette_scroll)
	var g := GridContainer.new()
	g.columns = COLS
	g.add_theme_constant_override("h_separation", GAP)
	g.add_theme_constant_override("v_separation", GAP)
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	palette_scroll.add_child(g)
	for id in Items.all_ids():
		var sv := _slot(Logic.ref("pal", int(id)), "palette")
		sv.clip = palette_scroll
		sv.payload = Logic.category(int(id))
		sv.set_stack({"id": int(id), "count": 1})
		g.add_child(sv)
		palette_views.append(sv)
	set_palette_tab(palette_tab)
	return v

## LB / RB on a controller: the previous or next palette tab
func cycle_palette_tab(step: int) -> void:
	if tab_buttons.is_empty():
		return
	var keys: Array = []
	for t in TABS:
		keys.append(String(t[0]))
	var i := keys.find(palette_tab)
	W.click()
	set_palette_tab(String(keys[posmod(i + step, keys.size())]))

func set_palette_tab(key: String) -> void:
	palette_tab = key
	if search != null and search.text != "":
		search.text = ""
	_filter_palette()

func _filter_palette() -> void:
	var q := search.text.strip_edges().to_lower() if search != null else ""
	for key in tab_buttons:
		(tab_buttons[key] as Button).set_pressed_no_signal(q == "" and key == palette_tab)
	for sv in palette_views:
		var id := int((sv as SlotView).ref.i)
		var show := Data.name_of(id).to_lower().contains(q) if q != "" else String(sv.payload) == palette_tab
		(sv as SlotView).visible = show
	if palette_scroll:
		palette_scroll.scroll_vertical = 0

# ── recipe book ──
func _build_book() -> void:
	_clear(book)
	book_views.clear()
	book_entries.clear()
	book_heads.clear()
	book_grids.clear()
	_book_unsorted = false
	if logic.w <= 0:
		book.visible = false
		return
	var v := W.vbox(8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book.add_child(v)
	v.add_child(W.label("Recipe book", "HeadingLabel"))
	book_search = LineEdit.new()
	book_search.name = "BookSearch"
	book_search.placeholder_text = "Search recipes"
	book_search.clear_button_enabled = true
	book_search.custom_minimum_size.y = 40
	book_search.text_changed.connect(func(_t: String) -> void: refresh_book())
	v.add_child(book_search)
	book_check = CheckBox.new()
	book_check.name = "CraftableOnly"
	book_check.text = "Only what I can craft"
	book_check.focus_mode = Control.FOCUS_NONE
	book_check.button_pressed = craftable_only
	book_check.toggled.connect(func(on: bool) -> void:
		W.click()
		craftable_only = on
		refresh_book())
	book_check.visible = not free_recipes
	v.add_child(book_check)
	var inset := W.panel("InsetPanel")
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(inset)
	book_scroll = ScrollContainer.new()
	book_scroll.name = "BookList"
	book_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	book_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	book_scroll.custom_minimum_size = Vector2(BOOK_COLS * (SlotView.SIZE + GAP) - GAP + 14, 2 * (SlotView.SIZE + GAP))
	book_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inset.add_child(book_scroll)
	var parts := W.vbox(6)
	parts.mouse_filter = Control.MOUSE_FILTER_PASS
	book_scroll.add_child(parts)
	for t in BOOK_PARTS:
		var h := W.label(t, "SectionLabel")
		h.visible = false
		parts.add_child(h)
		book_heads.append(h)
		var g := GridContainer.new()
		g.columns = BOOK_COLS
		g.add_theme_constant_override("h_separation", GAP)
		g.add_theme_constant_override("v_separation", GAP)
		g.mouse_filter = Control.MOUSE_FILTER_PASS
		parts.add_child(g)
		book_grids.append(g)
	# one entry per result item; several recipes for the same item share it
	var by_id := {}
	for r in Crafting.recipes_for(logic.w, logic.station(), true):
		var id := int(r.out[0])
		if not by_id.has(id):
			by_id[id] = {"id": id, "count": int(r.out[1]), "recipes": [], "needs": []}
			book_entries.append(by_id[id])
		(by_id[id].recipes as Array).append(r)
		(by_id[id].needs as Array).append(_needs(r))
	for e in book_entries:
		var sv := SlotView.new(Logic.ref("book", int(e.id)), "recipe")
		sv.clip = book_scroll
		sv.payload = e
		sv.set_stack({"id": int(e.id), "count": int(e.count)})
		book_grids[0].add_child(sv)
		book_views.append(sv)
		slot_views.append(sv)
	book_status = W.label(BOOK_HINT, "HintLabel")
	book_status.name = "BookStatus"
	book_status.add_theme_font_size_override("font_size", 13)
	book_status.custom_minimum_size.y = 36
	v.add_child(book_status)
	book.visible = book_open

func set_book_open(on: bool) -> void:
	book_open = on
	if book_button:
		book_button.set_pressed_no_signal(on)
	if logic.w > 0:
		book.visible = on
	refresh_book()
	_layout()

## which recipe of a book entry to use: the first one the inventory can make (or the first one)
func _entry_recipe(e: Dictionary) -> Dictionary:
	# the recipe already laid out wins: its ingredients are in the grid, not the inventory, so checking the
	# inventory alone could switch to another recipe for the same item and empty the grid
	if not logic.book_recipe.is_empty() and (e.recipes as Array).has(logic.book_recipe):
		return logic.book_recipe
	# otherwise the one you can make, or are nearest to
	var best := 0
	var best_share := -1.0
	for i in (e.recipes as Array).size():
		var share := _share(e.needs[i])
		if _fits_grid(e.recipes[i]):
			share += 1.0 if share >= 1.0 else 0.0
		if share > best_share:
			best = i
			best_share = share
	return e.recipes[best]

func entry_craftable(e: Dictionary) -> bool:
	if free_recipes:
		return true
	for i in (e.recipes as Array).size():
		if _fits_grid(e.recipes[i]) and _share(e.needs[i]) >= 1.0 and not Crafting.locked(e.recipes[i], logic.known()):
			return true
	return false

## something nobody can make until they've found one
func entry_locked(e: Dictionary) -> bool:
	return (e.recipes as Array).all(func(r): return Crafting.locked(r, logic.known()))

func _fits_grid(r: Dictionary) -> bool:
	return logic.w >= 3 or not bool(r.get("table", false))

## what a recipe takes: [an id or an Array of ids that all do, how many], in the order it's laid out
static func _needs(r: Dictionary) -> Array:
	var out: Array = []
	for c in Crafting.recipe_layout(r, 3):
		if c == null: continue
		var known := false
		for n: Array in out:
			if typeof(n[0]) == typeof(c) and n[0] == c:
				n[1] += 1
				known = true
				break
		if not known: out.append([c, 1])
	return out

## how many you have, with what lies in the crafting grid (laying out a recipe puts that back first)
func _held(want) -> int:
	var n: int = logic.inv.count(want)
	for s in logic.grid:
		if s != null and Crafting.fits(want, int(s.id)):
			n += int(s.count)
	return n

## how much of a recipe you have, 0 to 1
func _share(needs: Array) -> float:
	var have := 0
	var all := 0
	for n: Array in needs:
		have += mini(_held(n[0]), int(n[1]))
		all += int(n[1])
	return float(have) / float(all) if all > 0 else 0.0

func refresh_book() -> void:
	if not is_open or not book.visible or book_views.is_empty():
		return
	var q := book_search.text.strip_edges().to_lower() if book_search else ""
	for sv in book_views:
		var e: Dictionary = sv.payload
		var can := entry_craftable(e)
		sv.dim = not can
		sv.dark = entry_locked(e)
		# the count is the recipe shown's (a lantern from iron and a torch makes 1; from crystals, 4)
		var n := int(_entry_recipe(e).out[1])
		if n != int(e.count):
			e.count = n
			sv.set_stack({"id": int(e.id), "count": n})
		var show := (q == "" or Data.name_of(int(e.id)).to_lower().contains(q)) and (can or not craftable_only)
		sv.visible = show
	# nothing moves away under the pointer: the next click must land on the same recipe
	if hover_view != null and is_instance_valid(hover_view) and hover_view.visible and String(hover_view.ref.get("k", "")) == "book":
		_book_unsorted = true
	else:
		_sort_book()
	_show_heads()

## what you can make now first, then what you have most of, then the rest; in each part the book's own order
func _sort_book() -> void:
	_book_unsorted = false
	var parts := [[], [], []]
	for i in book_views.size():
		var e: Dictionary = book_views[i].payload
		if entry_craftable(e):
			parts[0].append([0.0, i])
			continue
		var share := 0.0
		for needs: Array in e.needs:
			share = maxf(share, _share(needs))
		if entry_locked(e): share = 0.0
		if share >= NEARLY: parts[1].append([-share, i])
		else: parts[2].append([0.0, i])
	for p in parts.size():
		(parts[p] as Array).sort()
		for at in (parts[p] as Array).size():
			var sv: SlotView = book_views[int(parts[p][at][1])]
			if sv.get_parent() != book_grids[p]:
				sv.get_parent().remove_child(sv)
				book_grids[p].add_child(sv)
			if sv.get_index() != at:
				book_grids[p].move_child(sv, at)

## a part with nothing to show has no heading; in creative everything is free, so there's one part and no heading
func _show_heads() -> void:
	for p in book_grids.size():
		var any := book_grids[p].get_children().any(func(c: Node) -> bool: return (c as Control).visible)
		book_grids[p].visible = any
		book_heads[p].visible = any and not free_recipes

## fill the grid from the book (all = as many sets as the inventory has)
func use_book_entry(e: Dictionary, all := false) -> String:
	if free_recipes:
		var id := int(e.id)
		logic.cursor = Items.mk_stack(id, Items.max_stack(id) if all else mini(int(e.count), Items.max_stack(id)))
		book_status.text = "%s: free in creative." % Data.name_of(id)
		book_status.remove_theme_color_override("font_color")
		logic.inv.changed()
		return ""
	var r := _entry_recipe(e)
	var err := logic.fill_recipe(r, all)
	if err == "":
		book_status.text = "%s laid out.\nIt stays while you have the ingredients." % Data.name_of(int(e.id))
		book_status.remove_theme_color_override("font_color")
		Events.emit_event("sfx", {"name": "click", "vol": 0.6})
	else:
		book_status.text = ("Needs a workbench." if err == "table" else "Find one first: then you'll know how it's made." if err == "found" else "Missing ingredients for %s." % Data.name_of(int(e.id)))
		book_status.add_theme_color_override("font_color", Color("ffab94"))
	logic.inv.changed()
	return err

# ── tooltip and cursor ──
func _build_tooltip() -> void:
	tip = PanelContainer.new()
	tip.name = "Tooltip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 30
	tip.visible = false
	tip.add_theme_stylebox_override("panel", ThemeBuilder.note_box())
	tip_box = W.vbox(1)
	tip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.add_child(tip_box)
	add_child(tip)

const TIER_NAMES := ["", "Wooden", "Stone", "Iron", "Diamond", "Aetherite"]
const STAT := Color("c9d6e3")     # neutral stat lines
const GOOD := Color("9fd89a")     # fitted attachments
const WARN := Color("e8b27a")     # what a block needs

## the tooltip text for a stack: [[text, color], ...]; the first line is the name
static func tooltip_lines(s) -> Array:
	var out: Array = []
	if s == null:
		return out
	var id := int(s.id)
	out.append([Data.name_of(id), ThemeBuilder.BONE])
	var info := Items.info(id)
	var dim := Color("b9b2a0")
	var gun := Guns.spec(id)
	if not gun.is_empty():
		_gun_lines(s, gun, out)
	elif id == int(Data.item_ids.get("BOW", -1)):
		out.append(["Arrows hit for up to 6 at full draw", Color("e8a08e")])
		out.append(["Hold to draw (%s s), release to shoot" % _num(0.8), STAT])
		out.append(["Uses Arrows", dim])
	if info.has("tool"):
		var t: Dictionary = info.tool
		var tier := int(t.get("tier", 0))
		if String(t.type) == "shears":
			out.append(["Cuts leaves and wool quickly", STAT])
		elif String(t.type) != "sword" and tier > 0 and tier < TIER_NAMES.size():
			out.append(["%s tier · digs %s× faster" % [TIER_NAMES[tier], _num(Items.TIER_SPEED[tier])], STAT])
	if info.has("armor"):
		out.append(["+%d armor" % int(info.armor.get("points", 0)), Color("aecbe8")])
	if info.has("dmg") and gun.is_empty():
		out.append(["%s attack damage" % _num(float(info.dmg)), Color("e8a08e")])
	if info.has("food"):
		out.append(["Restores %s hunger" % _num(float(info.food) / 2.0), Color("e6b070")])
	if info.has("dur"):
		var mx := int(info.dur)
		var left := int(s.get("dur", mx))
		var frac := clampf(float(left) / float(max(1, mx)), 0.0, 1.0)
		if id == Noonglass.id(): out.append(["%d%% full of sun" % (left * 100 / mx), Color("f2cf7a")])
		else: out.append(["Durability %d / %d" % [left, mx], Color.from_hsv(frac * 0.333, 0.55, 0.95)])
	if Data.is_block(id):
		_block_lines(id, out)
	if info.has("attach"):
		var on := _guns_for(func(key: String) -> bool: return info.get("own", false) and Guns.takes(int(Data.item_ids.get(key, 0)), id))
		out.append(["Fit it to %s at the gunsmith bench" % ("a gun" if on == "" else "the " + on), dim])
	var ammo_for := _ammo_for(id)
	if ammo_for != "":
		out.append(["Ammo for the %s" % ammo_for, dim])
	var fuel := Items.fuel_of(id)
	if fuel > 0.0:
		var n := fuel / Crafting.COOK_TIME
		out.append(["Fuel · smelts %s %s" % [_num(n), "item" if n == 1.0 else "items"], Color("e2a63b")])
	var smelt := Crafting.smelt_result(id)
	if smelt > 0:
		out.append(["Smelts into %s" % Data.name_of(smelt), dim])
	if info.has("only"):                       # (a creel says what's in it)
		var held := 0
		for inner in (s.bag if s.get("bag") is Array else []): held += int(inner.count) if inner != null else 0
		out.append(["%s fish in it" % ("No" if held == 0 else str(held)), STAT])
	if info.has("desc"):
		out.append([String(info.desc), dim])
	return out

static func _gun_lines(s: Dictionary, g: Dictionary, out: Array) -> void:
	var pellets := int(g.get("pellets", 1))
	var dmg := float(g.get("dmg", 0.0))
	if pellets > 1:
		out.append(["%d pellets × %s damage" % [pellets, _num(dmg)], Color("e8a08e")])
	else:
		out.append(["%s damage · double on a headshot" % _num(dmg), Color("e8a08e")])
	var rate := float(g.get("rate", 1.0))
	if g.get("bolt", false):
		out.append(["A shot every %s s, the bolt worked by hand" % _num(snappedf(rate + float(g.work.open) + float(g.work.shut), 0.01)), STAT])
	elif g.has("lock"): out.append(["One shot, then %s s to load it by hand" % _num(snappedf(Weapons._all_of(g), 0.1)), STAT])
	else: out.append(["%s · %s shots a second" % ["Automatic" if bool(g.get("auto", false)) else "Semi-automatic",
		_num(snappedf(1.0 / maxf(rate, 0.01), 0.1))], STAT])
	if g.get("bolt", false): out.append(["Loaded %d / %d · %s s for each round" % [Guns.mag_of(s), Guns.mag_cap(s), _num(float(g.work.load))], STAT])
	elif g.has("lock"): out.append(["Loaded" if Guns.mag_of(s) > 0 else "Half loaded" if Guns.step_of(s) > 0 else "Empty", STAT])
	elif g.has("work"): out.append(["Cylinder %d / %d · %s s for each round" % [Guns.mag_of(s), Guns.mag_cap(s), _num(float(g.work.load))], STAT])
	else: out.append(["Magazine %d / %d · reload %s s" % [Guns.mag_of(s), Guns.mag_cap(s), _num(float(g.get("reload", 0.0)))], STAT])
	if Guns.gift_line(g) != "": out.append([Guns.gift_line(g), Color("f0cf7a")])
	var ammo := String(g.get("ammo", ""))
	if ammo != "":
		out.append(["Uses %s" % Data.name_of(int(Data.item_ids.get(ammo, 0))), Color("b9b2a0")])
	var names: Array = []
	for a in s.get("att", []):
		names.append(_attachment_name(String(a), int(s.id)))
	if not names.is_empty():
		out.append(["Fitted: " + ", ".join(names), GOOD])

static func _attachment_name(k: String, gun: int) -> String:
	for iid in Data.items:
		if String(Data.items[iid].get("attach", "")) == k and Guns.takes(gun, int(iid)):
			return String(Data.items[iid].name)
	return k.capitalize()

## "Sidearm, Repeater and Long Rifle" when this item is ammunition
static func _ammo_for(id: int) -> String:
	var guns: Dictionary = Data.tables.get("guns", {})
	return _guns_for(func(key: String) -> bool: return int(Data.item_ids.get(String(guns[key].get("ammo", "")), -1)) == id)

## the names of the guns that `fits` picks, as you'd say them: "A", "A and B", "A, B and C"
static func _guns_for(fits: Callable) -> String:
	var names: PackedStringArray = []
	for key in Data.tables.get("guns", {}):
		if fits.call(key):
			names.append(Data.name_of(int(Data.item_ids.get(key, 0))))
	return ", ".join(names) if names.size() < 2 else ", ".join(names.slice(0, -1)) + " and " + names[-1]

static func _block_lines(id: int, out: Array) -> void:
	var b: Dictionary = Data.blocks[id]
	if float(b.get("hard", 0.0)) < 0.0:
		out.append(["Can't be broken", WARN])
		return
	var tier := int(b.get("tier", 0))
	var tool = b.get("tool")
	if tier > 0 and tool != null and tier < TIER_NAMES.size():
		out.append(["Needs a %s %s or better to collect" % [TIER_NAMES[tier].to_lower(), String(tool)], WARN])
	elif tool != null and String(tool) != "":
		var tn := String(tool)
		out.append(["Quickest with " + ("shears" if tn == "shears" else "a " + tn), Color("b9b2a0")])
	if int(b.get("emit", 0)) > 0:
		out.append(["Gives light (level %d)" % int(b.emit), Color("f0d27a")])

static func _num(x: float) -> String:
	return str(int(x)) if is_equal_approx(x, roundf(x)) else ("%.1f" % x)

func _show_tip(lines: Array) -> void:
	_clear(tip_box)
	if lines.is_empty():
		tip.visible = false
		return
	for i in lines.size():
		var l := Label.new()
		l.text = String(lines[i][0])
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font", ThemeBuilder.font_bold() if i == 0 else ThemeBuilder.font_body())
		l.add_theme_font_size_override("font_size", 16 if i == 0 else 14)
		l.add_theme_color_override("font_color", lines[i][1])
		tip_box.add_child(l)
	tip.visible = true
	tip.reset_size()
	_place_tip()

## the mouse in a control's own coordinates (GUI scale and window scale included)
func mouse_in(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas().affine_inverse() * _mouse

func _place_tip() -> void:
	if not tip.visible:
		return
	var m := mouse_in(self)
	var sz := tip.get_combined_minimum_size()
	var p := m + Vector2(18, -sz.y - 6)
	if p.y < 4.0:
		p.y = m.y + 24.0
	if p.x + sz.x > size.x - 4.0:
		p.x = m.x - sz.x - 12.0
	tip.position = p.floor()
	tip.size = sz

## what the tooltip says for the hovered slot
func _tip_for(v: SlotView) -> Array:
	if v == null:
		return []
	var k := String(v.ref.get("k", ""))
	if k == "book":
		return _book_tip(v.payload)
	if k == "trash":
		return [["Destroy item", ThemeBuilder.BONE], ["Drop a stack here to get rid of it", Color("b9b2a0")]]
	if logic.cursor != null:
		return []
	if k == "armor" and v.stack == null:
		return [[["Helmet", "Chestplate", "Leggings", "Boots"][int(v.ref.i)], Color("b9b2a0")]]
	return tooltip_lines(v.stack)

func _book_tip(e: Dictionary) -> Array:
	var out: Array = []
	var name_text := Data.name_of(int(e.id)) + (" × %d" % int(e.count) if int(e.count) > 1 else "")
	out.append([name_text, ThemeBuilder.BONE])
	if entry_locked(e):
		return out + [["Find one first", Color("e8b27a")], ["Then you'll know how it's made", Color("b9b2a0")]]
	var r := _entry_recipe(e)
	var needs_table := bool(r.get("table", false)) and logic.w < 3
	var parts: Array[String] = []
	var short: Array[String] = []
	for n: Array in _needs(r):
		parts.append("%d × %s" % [int(n[1]), want_name(n[0])])
		var lack := int(n[1]) - _held(n[0])
		if lack > 0: short.append("%d × %s" % [lack, want_name(n[0])])
	out.append(["Needs " + ", ".join(parts), Color("b9b2a0")])
	if needs_table:
		out.append(["Needs a workbench", Color("e8b27a")])
		if not short.is_empty() and not free_recipes: out.append(["You're missing " + ", ".join(short), Color("e8a08e")])
	elif entry_craftable(e):
		out.append([Prompts.plain("{take} to lay it out · {quick_move}: as many as you can") if Pad.active else "Click to lay it out · Shift: as many as you can", Color("9bd06a")])
	else:
		out.append(["You're missing " + ", ".join(short), Color("e8a08e")])
	return out

## "Stick", or "any planks" for a group of items
static func want_name(want) -> String:
	if not (want is Array):
		return Data.name_of(int(want))
	var arr: Array = want
	if arr.size() == 1:
		return Data.name_of(int(arr[0]))
	var words := Data.name_of(int(arr[0])).split(" ")
	var last := words[words.size() - 1]
	for id in arr:
		if not Data.name_of(int(id)).ends_with(last):
			return Data.name_of(int(arr[0]))
	return "any " + last.to_lower()

# ── refresh ──
## redraws every slot from the inventory and container (after any change, or "inventory_changed")
func refresh() -> void:
	if not is_open:
		return
	for v in slot_views:
		var sv: SlotView = v
		var k := String(sv.ref.get("k", ""))
		if k == "pal" or k == "book" or k == "trash" or k == "tcost" or k == "tget" or k == "tchart":
			continue
		sv.set_stack(logic.get_slot(sv.ref))
	cursor_view.set_stack(logic.cursor)
	if craft_arrow:
		craft_arrow.frac = 0.0 if logic.result.is_empty() else 1.0
	_update_stats()
	refresh_book()
	if trades != null:
		trades.refresh()
	_furnace_sig = _furnace_signature()
	_refresh_hover()

func set_vitals(d: Dictionary) -> void:
	for k in d:
		vitals[k] = d[k]
	if is_open:
		_update_stats()

func _furnace_signature() -> String:
	if logic.kind != "furnace":
		return ""
	var parts: Array[String] = []
	for key in Logic.FURNACE_KEYS:
		var s = logic.data.get(key)
		parts.append("-" if s == null else "%d:%d" % [int(s.id), int(s.count)])
	return ",".join(parts)

func _process(delta: float) -> void:
	if not is_open or not is_visible_in_tree():
		return
	if Pad.active != _pad_was_active:
		_update_pad_mode()
	if Pad.active:
		vcursor.update(delta)
	# with the controller's pointer on top, the held stack sits just below and right of its tip
	var held_off := Vector2(14, 16) if Pad.active else Vector2.ZERO
	cursor_view.position = (mouse_in(self) - cursor_view.size * 0.5 + held_off).floor()
	if logic.kind == "furnace":
		var f := logic.data
		var bmax := float(f.get("burn_max", 0.0))
		if flame:
			flame.frac = clampf(float(f.get("burn", 0.0)) / bmax, 0.0, 1.0) if bmax > 0.0 else 0.0
		if arrow:
			arrow.frac = clampf(float(f.get("cook", 0.0)) / Crafting.COOK_TIME, 0.0, 1.0)
		# gameplay ticks the furnace: show what it cooked
		var sig := _furnace_signature()
		if sig != _furnace_sig:
			refresh()

# ── input ──
func _set_hover(v: SlotView) -> void:
	if v == hover_view:
		return
	if hover_view != null and is_instance_valid(hover_view):
		hover_view.hovered = false
	hover_view = v
	if v != null:
		v.hovered = true
	if _book_unsorted and (v == null or String(v.ref.get("k", "")) != "book"):
		refresh_book()
	_refresh_hover()

func _refresh_hover() -> void:
	if hover_view != null and not is_instance_valid(hover_view):
		hover_view = null
	_show_tip(_tip_for(hover_view))

## the slot under the mouse, or null
func view_at_mouse() -> SlotView:
	for v in slot_views:
		var sv: SlotView = v
		if not sv.is_visible_in_tree():
			continue
		if not Rect2(Vector2.ZERO, sv.size).has_point(mouse_in(sv)):
			continue
		if sv.clip != null and not Rect2(Vector2.ZERO, sv.clip.size).has_point(mouse_in(sv.clip)):
			continue
		return sv
	return null

func _over_window() -> bool:
	for p in [window, book]:
		var c: Control = p
		if c.visible and Rect2(Vector2.ZERO, c.size).has_point(mouse_in(c)):
			return true
	return false

func _input(event: InputEvent) -> void:
	if not is_open or not is_visible_in_tree():
		return
	# the inventory bound to a mouse button closes with it too (QA: only keys did)
	if event is InputEventMouseButton and event.pressed and event.is_action_pressed("inventory") \
			and (event as InputEventMouseButton).button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		get_viewport().set_input_as_handled()
		if Engine.get_process_frames() != _opened_frame:
			close_requested.emit()
		return
	if event is InputEventJoypadButton:
		if _pad_button(event as InputEventJoypadButton):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		_mouse = (event as InputEventMouse).position
	if event is InputEventMouseMotion:
		var v := view_at_mouse()
		_set_hover(v)
		if logic.dragging and v != null and logic.drag_add(v.ref):
			_changed()
		_place_tip()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
			return
		if not mb.pressed:
			if logic.dragging and mb.button_index == logic.drag_button:
				logic.drag_end()
				get_viewport().set_input_as_handled()
			return
		var v := view_at_mouse()
		if v != null:
			var focus := get_viewport().gui_get_focus_owner()
			if focus is LineEdit:
				focus.release_focus()
			press(v, mb.button_index, mb.shift_pressed, mb.double_click)
			get_viewport().set_input_as_handled()
		elif logic.cursor != null and not _over_window():
			throw_cursor(mb.button_index == MOUSE_BUTTON_LEFT)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		if event.is_action_pressed("inventory"):
			get_viewport().set_input_as_handled()
			# the same key press that opened the screen must not close it again
			if Engine.get_process_frames() != _opened_frame:
				close_requested.emit()
			return
		var r := hover_view.ref if hover_view != null else {}
		for n in 9:
			if event.is_action_pressed("hotbar_%d" % (n + 1)):
				get_viewport().set_input_as_handled()
				if not r.is_empty() and String(r.k) != "book" and logic.swap_hotbar(r, n):
					_changed()
				return
		if event.is_action_pressed("drop") and not r.is_empty():
			get_viewport().set_input_as_handled()
			var s = logic.drop_from_slot(r, (event as InputEventKey).ctrl_pressed or (event as InputEventKey).meta_pressed)
			if s != null:
				Events.emit_event("drop_stack", {"stack": s})
				_changed()

## controller buttons on this screen (B and Start are UIRoot's: they close it). Returns true if used.
func _pad_button(e: InputEventJoypadButton) -> bool:
	var fresh := Engine.get_process_frames() == _opened_frame   # the press that opened the screen
	match e.button_index:
		JOY_BUTTON_A:
			if not fresh:
				vcursor.button(MOUSE_BUTTON_LEFT, e.pressed)
			return true
		JOY_BUTTON_X:
			if not fresh:
				vcursor.button(MOUSE_BUTTON_RIGHT, e.pressed)
			return true
		JOY_BUTTON_Y:
			if e.pressed and not fresh:
				vcursor.click(MOUSE_BUTTON_LEFT, true)
			return true
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if e.pressed:
				cycle_palette_tab(-1 if e.button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
			return true
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			return true    # the pointer reads the D-pad itself (and focus mustn't wander)
	return false

# ── the controller's pointer ──
func _on_device_changed(_d: Dictionary) -> void:
	if is_open:
		_update_pad_mode()

## shows or hides the pointer and hints when the device changes
func _update_pad_mode() -> void:
	var on := Pad.active and is_open
	var was := _pad_was_active
	_pad_was_active = Pad.active
	if on and not was:
		var start := _mouse
		if start == Vector2.ZERO or not get_viewport_rect().has_point(start):
			start = _first_slot_center()
		vcursor.place(start)
	elif not on:
		vcursor.release_all()
	vcursor.visible = on
	if book_status != null and is_instance_valid(book_status) and (book_status.text == BOOK_HINT or book_status.text == Prompts.plain(BOOK_HINT_PAD, true)):
		book_status.text = Prompts.plain(BOOK_HINT_PAD, true) if on else BOOK_HINT
	if trades != null and is_instance_valid(trades):
		trades.set_pad(on)
	_build_pad_hints()
	_layout()

func _first_slot_center() -> Vector2:
	var t := cursor_targets()
	return (t[0] as Rect2).get_center() if not t.is_empty() else get_viewport_rect().get_center()

func _build_pad_hints() -> void:
	for c in pad_hints.get_children():
		pad_hints.remove_child(c)
		c.queue_free()
	pad_hints.visible = Pad.active and is_open
	if not pad_hints.visible:
		return
	var text := "{take} Take / place    {split} Split / one    {quick_move} Quick move"
	if logic.creative:
		text += "    {tab_prev}{tab_next} Tabs"
	if logic.creative or logic.w > 0:
		text += "    {scroll} Scroll"
	text += "    {back} Close"
	var row := Prompts.row(text, "BoneHint", 15, 24.0, true)
	row.name = "Row"
	pad_hints.add_child(row)

## where the pointer can land: every slot that shows, and the buttons and fields, in viewport pixels
func cursor_targets() -> Array:
	var out: Array = []
	for v in slot_views:
		var sv: SlotView = v
		if not is_instance_valid(sv) or not sv.is_visible_in_tree():
			continue
		var r := _vp_rect(sv)
		if sv.clip != null and not _vp_rect(sv.clip).has_point(r.get_center()):
			continue
		out.append(r)
	for c in [close_button, sort_button, book_button, search, book_search, book_check]:
		if c != null and is_instance_valid(c) and (c as Control).is_visible_in_tree():
			out.append(_vp_rect(c))
	for key in tab_buttons:
		var b: Control = tab_buttons[key]
		if is_instance_valid(b) and b.is_visible_in_tree():
			out.append(_vp_rect(b))
	if trades != null and is_instance_valid(trades) and trades.is_visible_in_tree():
		for b in trades.find_children("Trade", "Button", true, false):
			if (b as Control).is_visible_in_tree():
				out.append(_vp_rect(b))
	return out

func _vp_rect(c: Control) -> Rect2:
	var xf := c.get_global_transform_with_canvas()
	return Rect2(xf.origin, c.size * xf.get_scale())

## the right stick: scroll the list under the pointer (or the palette / recipe book)
func cursor_scroll(at: Vector2, px: float) -> void:
	var sc: ScrollContainer = null
	for c in [palette_scroll, book_scroll]:
		if c != null and is_instance_valid(c) and (c as Control).is_visible_in_tree() and _vp_rect(c).has_point(at):
			sc = c
	if sc == null:
		for c in [palette_scroll, book_scroll]:
			if c != null and is_instance_valid(c) and (c as Control).is_visible_in_tree():
				sc = c
				break
	if sc != null:
		sc.scroll_vertical += int(px / maxf(0.01, cursor_scale()))
		_set_hover(view_at_mouse())

## screen pixels per GUI pixel
func cursor_scale() -> float:
	return get_global_transform_with_canvas().get_scale().x * holder.scale.x

## a mouse press on a slot: the whole click vocabulary
func press(v: SlotView, button: int, shift := false, double := false) -> void:
	var r: Dictionary = v.ref
	var k := String(r.get("k", ""))
	var changed := false
	if k == "book":
		if button == MOUSE_BUTTON_LEFT:
			use_book_entry(v.payload, shift)
		return
	if k == "tchart":
		if button == MOUSE_BUTTON_LEFT and trades != null: trades.do_chart(int(r.get("i", 0)))
		return
	if k == "tcost" or k == "tget":
		if button == MOUSE_BUTTON_LEFT and trades != null:
			trades.do_trade(int(r.get("i", 0)), shift)
		return
	if double and button == MOUSE_BUTTON_LEFT and not shift and logic.cursor != null and k in ["inv", "chest", "grid", "armor", "furnace"]:
		changed = logic.gather()
	elif shift:
		changed = logic.shift_click(r)
	elif logic.cursor != null and logic.drag_begin(r, button):
		changed = true
	else:
		changed = logic.click(r, button)
	if changed:
		var armor_move := k == "armor"
		Events.emit_event("sfx", {"name": "cloth" if armor_move else "click", "vol": 0.45, "pitch": 1.15 if k == "out" else 1.0})
		_changed()

## throw what the cursor holds (left: all, right: one) — a click outside the window
func throw_cursor(all: bool) -> void:
	var s = logic.drop_from_cursor(all)
	if s != null:
		Events.emit_event("drop_stack", {"stack": s})
		_changed()

func _changed() -> void:
	logic.inv.changed()   # HUD hotbar and this screen refresh on "inventory_changed"

# ── pieces ──
## the stack held on the mouse
class CursorView extends Control:
	const SlotViewScript := preload("res://ui/slot_view.gd")
	const ItemIconScript := preload("res://ui/item_icon.gd")
	var icon: Control
	var count: Label
	var bar: Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(44, 44)
		icon = ItemIconScript.new()
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(icon)
		count = Label.new()
		count.theme_type_variation = "SlotCount"
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		count.set_anchors_preset(Control.PRESET_FULL_RECT)
		count.offset_right = 6
		count.offset_bottom = 6
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(count)
		bar = SlotViewScript.DurBar.new()
		bar.inset = -2.0
		bar.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bar)

	func set_stack(s) -> void:
		icon.item_id = int(s.id) if s != null else 0
		count.text = str(int(s.count)) if s != null and int(s.count) > 1 else ""
		bar.frac = SlotViewScript.durability_fraction(s)
		visible = s != null

## the furnace flame (fuel left) or progress arrow (cooking / crafting)
class Gauge extends Control:
	const GlyphsScript := preload("res://ui/glyphs.gd")
	var px := 2.0
	var shape := "arrow"
	var frac := 0.0:
		set(v):
			if not is_equal_approx(v, frac):
				frac = v
				queue_redraw()

	func _init(p_shape := "arrow") -> void:
		shape = p_shape
		px = 3.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(13, 13) * px if shape == "flame" else Vector2(44, 30)

	func _draw() -> void:
		var off := {"o": Color(0.95, 0.92, 0.85, 0.1), "f": Color(0.95, 0.92, 0.85, 0.16), "h": Color(0.95, 0.92, 0.85, 0.16)}
		if shape == "flame":
			var on := {"o": Color("5a1e0c"), "f": Color("f08a24"), "h": Color("ffe27a")}
			GlyphsScript.draw_progress(self, GlyphsScript.FLAME, Vector2.ZERO, px, on, off, frac, true)
		else:
			GlyphsScript.draw_way(self, size, frac)
