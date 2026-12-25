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
const MAX_REPEAT := 64

var inv: Inventory
var offers: Array = []
var villager = null               # the Villager (may be freed while the screen is open)
var rows: Array = []              # per deal: {cost, get, arrow, have, button}
var views: Array = []             # every SlotView, for the screen's hit-testing
var empty_label: Label
var hint: Label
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
	if offers.is_empty():
		empty_label = W.label("Nothing to trade today.", "BoneHint")
		list.add_child(empty_label)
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
	cost.set_stack({"id": int(offer[0]), "count": int(offer[1])})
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

static func _title(offer: Array) -> String:
	var n := int(offer[3])
	return Data.name_of(int(offer[2])) + (" × %d" % n if n > 1 else "")

## greys out what you can't afford and says how much of each cost you have
func refresh() -> void:
	for i in rows.size():
		var r: Dictionary = rows[i]
		var offer: Array = offers[i]
		var ok := Villager.can_trade(inv, offer)
		(r.cost as SlotView).dim = not ok
		(r.get as SlotView).dim = not ok
		(r.arrow as OfferArrow).frac = 1.0 if ok else 0.0
		(r.button as Button).disabled = not ok
		(r.title as Label).modulate.a = 1.0 if ok else 0.55
		var have := inv.count(int(offer[0]))
		(r.have as Label).text = "Costs %d %s  ·  you have %d" % [int(offer[1]), Data.name_of(int(offer[0])), have]

## trades deal i once (or as many times as you can afford); returns how many trades were made
func do_trade(i: int, all := false) -> int:
	if i < 0 or i >= offers.size():
		return 0
	var offer: Array = offers[i]
	var n := 0
	while n < (MAX_REPEAT if all else 1):
		var res := Villager.trade(inv, offer)
		if not res[0]:
			break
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
