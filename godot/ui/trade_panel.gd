extends VBoxContainer
## The villager's offers on the trade screen (container kind "trade", ported from legacy-web/game/js/16_ui.js
## renderTrades): one row per deal — what it costs, an arrow, what you get, how much of the cost you have,
## and a Trade button. A deal you can't afford is greyed out. Click Trade (or either icon) to trade once,
## Shift-click for as many times as you can afford. Overflow is thrown as "drop_stack".
## The container screen owns this panel: it hit-tests the icons (slot refs "tcost" / "tget", i = deal
## index) for tooltips and clicks, and calls refresh() whenever the inventory changes.

const SlotView := preload("res://ui/slot_view.gd")
const W := preload("res://ui/widgets.gd")
const Prompts := preload("res://ui/prompts.gd")
const ThemeBuilder := preload("res://ui/theme.gd")
const NavIcons := preload("res://ui/nav_icons.gd")
const MAX_REPEAT := 64

var inv: Inventory
var offers: Array = []
var villager = null               # the Villager (may be freed while the screen is open)
var rows: Array = []              # per deal: {cost, get, arrow, have, button}
var views: Array = []             # every SlotView, for the screen's hit-testing
var empty_label: Label
var hint: Label
var charts: Array = []            # what a town's map maker would put on your map (world/charts.gd), above the other offers
var chart_rows: Array = []        # [{have, button, title, cost, arrow}]
var _chart := Callable()
var rumour_label: Label           # what this villager has heard of the nearest Barrow (data.rumour), if anything
const HINT := "Click Trade to swap · Shift-click: as many as you can afford"
const HINT_PAD := "{take} on Trade swaps · {quick_move}: as many as you can afford"

func _init(p_inv: Inventory, data: Dictionary) -> void:
	name = "Trades"
	inv = p_inv
	offers = data.get("trades", [])
	villager = data.get("villager")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	var land := String(data.get("land", ""))          # what they say of how the land is (world/care.gd)
	if land != "":
		var l := W.label("\u201c%s\u201d" % land, "BoneHint")
		l.name = "Land"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 300
		l.add_theme_font_size_override("font_size", 13)
		add_child(l)
	var rumour := String(data.get("rumour", ""))
	if rumour != "":
		rumour_label = W.label("\u201c%s\u201d" % rumour, "BoneHint")
		rumour_label.name = "Rumour"
		rumour_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rumour_label.custom_minimum_size.x = 300
		rumour_label.add_theme_font_size_override("font_size", 13)
		add_child(rumour_label)
	hint = W.label(HINT, "HintLabel")
	hint.add_theme_font_size_override("font_size", 13)
	add_child(hint)
	var inset := W.panel("InsetPanel")
	inset.name = "Offers"
	add_child(inset)
	var list := W.vbox(4)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.add_child(list)
	if offers.is_empty() and (data.get("charts", []) as Array).is_empty():
		empty_label = W.label("Nothing to trade today.", "BoneHint")
		list.add_child(empty_label)
	charts = data.get("charts", [])
	_chart = data.get("chart", Callable())
	for i in charts.size():
		list.add_child(_chart_row(i, charts[i]))
	for i in offers.size():
		list.add_child(_row(i, offers[i]))

## the hint names the controller's buttons while the pad is in use
func set_pad(on: bool) -> void:
	hint.text = Prompts.plain(HINT_PAD, true) if on else HINT

func _row(i: int, offer: Array) -> Control:
	var row := W.hbox(10)
	row.name = "Offer%d" % i
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cost := SlotView.new({"k": "tcost", "i": i}, "recipe")
	cost.set_stack({"id": int(offer[0][0]) if offer[0] is Array else int(offer[0]), "count": int(offer[1])})
	row.add_child(cost)
	var arrow := OfferArrow.new()
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(arrow)
	var get_view := SlotView.new({"k": "tget", "i": i}, "recipe")
	get_view.set_stack(Items.mk_stack(int(offer[2]), int(offer[3])))
	row.add_child(get_view)
	var words := W.vbox(0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.custom_minimum_size.x = 190
	var title := W.label(_title(offer), "BoneLabel")
	title.add_theme_font_size_override("font_size", 16)
	words.add_child(title)
	var have := W.label("", "BoneHint")
	have.name = "Have"
	words.add_child(have)
	row.add_child(words)
	var button := Button.new()
	button.name = "Trade"
	button.text = "Trade"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(84, 40)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 16)
	button.tooltip_text = "Shift-click: as many as you can afford"
	button.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not button.disabled:
			button.accept_event()
			do_trade(i, e.shift_pressed))
	row.add_child(button)
	views.append(cost)
	views.append(get_view)
	rows.append({"cost": cost, "get": get_view, "arrow": arrow, "have": have, "button": button, "title": title})
	return row

## a place they know of: what it is, which way and how far, and what they ask for it
func _chart_row(i: int, o: Dictionary) -> Control:
	var row := W.hbox(10)
	row.name = "Chart%d" % i
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cost := SlotView.new({"k": "tchart", "i": i}, "recipe")
	cost.set_stack({"id": int(Data.item_ids.AMBER), "count": int(o.price)})
	row.add_child(cost)
	var arrow := OfferArrow.new()
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(arrow)
	var pin := ChartPin.new()
	pin.shape = Charts.SHAPE[o.kind]
	pin.color = Charts.COLOR[o.kind]
	pin.custom_minimum_size = cost.custom_minimum_size
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pin)
	var words := W.vbox(0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.custom_minimum_size.x = 190
	var title := W.label(String(o.name), "BoneLabel")
	title.add_theme_font_size_override("font_size", 16)
	words.add_child(title)
	var have := W.label("", "BoneHint")
	have.name = "Have"
	words.add_child(have)
	row.add_child(words)
	var button := Button.new()
	button.name = "Trade"
	button.text = "Chart it"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(84, 40)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 16)
	button.tooltip_text = "They draw it on your map"
	button.pressed.connect(func() -> void: do_chart(i))
	row.add_child(button)
	views.append(cost)
	chart_rows.append({"cost": cost, "arrow": arrow, "have": have, "button": button, "title": title, "had": false})
	return row

## they put place i on your map, if you can pay for it
func do_chart(i: int) -> bool:
	if i < 0 or i >= charts.size() or chart_rows[i].had or not _chart.is_valid() or not _chart.call(charts[i], inv): return false
	chart_rows[i].had = true
	if villager != null and is_instance_valid(villager): villager.thank()
	refresh()
	return true

class ChartPin extends Control:
	var shape := "gem"
	var color := Color.WHITE
	func _draw() -> void:
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.80, 0.70, 0.52))
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.36, 0.26, 0.16), false, 1.5)
		for y: float in [0.3, 0.55, 0.8]:
			draw_line(Vector2(5, size.y * y), Vector2(size.x - 5, size.y * (y - 0.12)), Color(0.45, 0.33, 0.2, 0.35), 1.0, true)
		NavIcons.pin(self, shape, size * 0.5, color, 1.25)

static func _title(offer: Array) -> String:
	var n := int(offer[3])
	return Data.name_of(int(offer[2])) + (" × %d" % n if n > 1 else "")

## greys out what you can't afford and says how much of each cost you have
func refresh() -> void:
	var amber := inv.count(int(Data.item_ids.AMBER))
	for i in chart_rows.size():
		var c: Dictionary = chart_rows[i]
		var can: bool = not c.had and amber >= int(charts[i].price)
		(c.cost as SlotView).dim = not can
		(c.arrow as OfferArrow).frac = 1.0 if can else 0.0
		(c.button as Button).disabled = not can
		(c.title as Label).modulate.a = 1.0 if can or c.had else 0.55
		(c.have as Label).text = "On your map now" if c.had else "To the %s  ·  you have %d Amber" % [charts[i].way, amber]
	for i in rows.size():
		var r: Dictionary = rows[i]
		var offer: Array = offers[i]
		var ok := Villager.can_trade(inv, offer)
		(r.cost as SlotView).dim = not ok
		(r.get as SlotView).dim = not ok
		(r.arrow as OfferArrow).frac = 1.0 if ok else 0.0
		(r.button as Button).disabled = not ok
		(r.title as Label).modulate.a = 1.0 if ok else 0.55
		var have := inv.count_all(Villager.asks(offer))
		(r.have as Label).text = "Costs %d %s  ·  you have %d" % [int(offer[1]), "fish of any kind" if offer[0] is Array else Data.name_of(int(offer[0])), have]

## trades deal i once (or as many times as you can afford); returns how many trades were made
func do_trade(i: int, all := false) -> int:
	if i < 0 or i >= offers.size():
		return 0
	var offer: Array = offers[i]
	var n := 0
	while n < (MAX_REPEAT if all else 1):
		var before := {}
		for id in (offer[0] if offer[0] is Array else [offer[0]]): before[int(id)] = inv.count_all(int(id))
		var res := Villager.trade(inv, offer)
		if not res[0]:
			break
		for id: int in before.keys():
			before[id] -= inv.count_all(id) - (int(offer[3]) if id == int(offer[2]) else 0)
			if before[id] <= 0: before.erase(id)
		Events.emit_event("came_by", {"how": "trade", "n": villager.net if is_instance_valid(villager) and villager is Villager else 0, "offer": offer, "paid": before})
		n += 1
		if res[1] != null:
			Events.emit_event("drop_stack", {"stack": res[1]})
			break          # the inventory is full: stop throwing things on the floor
	if n > 0:
		Events.emit_event("villager_trade", {"count": n, "village": villager.village if is_instance_valid(villager) and villager is Villager else ""})
		Events.emit_event("sfx", {"name": "pop"})
		if villager != null and is_instance_valid(villager):
			villager.thank()          # a nod and a word
		else:
			Events.emit_event("sfx", {"name": "villager", "vol": 0.6})
		inv.changed()
	else:
		Events.emit_event("sfx", {"name": "click", "vol": 0.4, "pitch": 0.7})
	return n

## the progress arrow from the crafting screens: bright when the deal is affordable
class OfferArrow extends Control:
	const GlyphsScript := preload("res://ui/glyphs.gd")
	var frac := 0.0:
		set(v):
			if not is_equal_approx(v, frac):
				frac = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(44, 30)

	func _draw() -> void:
		GlyphsScript.draw_way(self, size, frac)
