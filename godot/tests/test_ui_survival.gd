extends RefCounted
## Survival UI: slot rules (pick, place, swap, merge, split, shift-click, drag, double-click, number keys),
## crafting results, armor slots, furnace output, creative palette and trash, recipe book, closing a
## container (items back, overflow thrown), HUD vitals and hotbar durability, death screen, world rules.

const Logic := preload("res://ui/slot_logic.gd")

var tree: SceneTree
var ui
var heard := {}            # event name -> Array of data
var _fns := {}
var made_worlds: Array[String] = []
var saved_settings := {}

func setup(t: SceneTree) -> void:
	tree = t
	saved_settings = Settings.values.duplicate(true)
	_goto(Game.State.MENU)
	ui = load("res://ui/ui_root.gd").new()
	tree.root.add_child(ui)
	for ev in ["drop_stack", "container_closed", "respawn_requested", "quit_to_menu", "inventory_changed", "play_world"]:
		var name: String = ev
		heard[name] = []
		_fns[name] = func(d: Dictionary) -> void: heard[name].append(d)
		Events.on(name, _fns[name])
	await _frames(2)

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func _goto(to: int) -> void:
	if Game.state == to:
		return
	if Game.state != Game.State.MENU:
		Game.set_state(Game.State.MENU)
	if to == Game.State.MENU:
		return
	Game.set_state(Game.State.LOADING)
	if to == Game.State.LOADING:
		return
	Game.set_state(Game.State.PLAYING)
	if to != Game.State.PLAYING:
		Game.set_state(to)

func _clear_heard() -> void:
	for k in heard:
		heard[k].clear()

func _id(k: String) -> int:
	return int(Data.item_ids[k])

func _logic(kind := "inventory", data := {}) -> Logic:
	var m := Logic.new()
	m.open(kind, Inventory.new(), false, data)
	return m

func _r(k: String, i := 0) -> Dictionary:
	return Logic.ref(k, i)

static func _count(s) -> int:
	return 0 if s == null else int(s.count)

# ── slot rules ──
func test_pick_place_swap_merge() -> String:
	var m := _logic()
	m.inv.slots[9] = Items.mk_stack(Blocks.DIRT, 10)
	m.inv.slots[10] = Items.mk_stack(Blocks.DIRT, 60)
	m.inv.slots[11] = Items.mk_stack(Blocks.STONE, 5)
	if not m.click(_r("inv", 9), Logic.LEFT) or _count(m.cursor) != 10 or m.inv.slots[9] != null: return "pick up"
	if not m.click(_r("inv", 12), Logic.LEFT) or _count(m.inv.slots[12]) != 10 or m.cursor != null: return "place"
	m.click(_r("inv", 12), Logic.LEFT)
	# merge into 60 dirt: 4 fit, 6 stay on the cursor
	m.click(_r("inv", 10), Logic.LEFT)
	if _count(m.inv.slots[10]) != 64 or _count(m.cursor) != 6: return "merge %s / %s" % [m.inv.slots[10], m.cursor]
	# swap with stone
	m.click(_r("inv", 11), Logic.LEFT)
	if int(m.inv.slots[11].id) != Blocks.DIRT or int(m.cursor.id) != Blocks.STONE or _count(m.cursor) != 5: return "swap"
	return ""

func test_right_click_split_and_place_one() -> String:
	var m := _logic()
	m.inv.slots[0] = Items.mk_stack(Blocks.SAND, 9)
	m.click(_r("inv", 0), Logic.RIGHT)
	if _count(m.cursor) != 5 or _count(m.inv.slots[0]) != 4: return "split half (ceil): %s %s" % [m.cursor, m.inv.slots[0]]
	m.click(_r("inv", 1), Logic.RIGHT)
	m.click(_r("inv", 1), Logic.RIGHT)
	if _count(m.inv.slots[1]) != 2 or _count(m.cursor) != 3: return "place one"
	m.click(_r("inv", 0), Logic.RIGHT)
	if _count(m.inv.slots[0]) != 5 or _count(m.cursor) != 2: return "add one to same stack"
	return ""

func test_shift_click_moves() -> String:
	var m := _logic()
	m.inv.slots[2] = Items.mk_stack(Blocks.LOG, 20)
	m.inv.slots[20] = Items.mk_stack(Blocks.LOG, 50)
	m.inv.slots[30] = Items.mk_stack(Blocks.COBBLE, 3)
	# hotbar → main: tops up the 50 first, rest into the first free main slot
	if not m.shift_click(_r("inv", 2)): return "hotbar shift"
	if m.inv.slots[2] != null or _count(m.inv.slots[20]) != 64 or _count(m.inv.slots[9]) != 6: return "hotbar→main %s" % [m.inv.slots.slice(9, 21)]
	# main → hotbar
	m.shift_click(_r("inv", 30))
	if m.inv.slots[30] != null or _count(m.inv.slots[0]) != 3: return "main→hotbar"
	# armor goes on when its slot is free
	m.inv.slots[15] = Items.mk_stack(155)
	m.shift_click(_r("inv", 15))
	if m.inv.armor[1] == null or m.inv.slots[15] != null: return "armor not equipped by shift-click"
	m.shift_click(_r("armor", 1))
	if m.inv.armor[1] != null or m.inv.count(155) != 1: return "armor back to inventory"
	# chest: inventory ↔ chest
	var chest := {"slots": []}
	chest.slots.resize(27)
	chest.slots.fill(null)
	var c := Logic.new()
	c.open("chest", m.inv, false, chest)
	c.shift_click(_r("inv", 0))
	if _count(chest.slots[0]) != 3 or m.inv.slots[0] != null: return "inventory→chest"
	c.shift_click(_r("chest", 0))
	if chest.slots[0] != null or m.inv.count(Blocks.COBBLE) != 3: return "chest→inventory"
	# furnace: ore to the input, coal to the fuel
	var f := Crafting.new_furnace()
	var fu := Logic.new()
	fu.open("furnace", m.inv, false, f)
	m.inv.slots[5] = Items.mk_stack(Blocks.IRON_ORE, 4)
	m.inv.slots[6] = Items.mk_stack(_id("COAL"), 2)
	fu.shift_click(_r("inv", 5))
	fu.shift_click(_r("inv", 6))
	if _count(f.input) != 4 or _count(f.fuel) != 2: return "furnace shift %s" % [f]
	return ""

func test_crafting_result_consumes_grid() -> String:
	var m := _logic()
	m.set_slot(_r("grid", 0), Items.mk_stack(Blocks.LOG, 3))
	if m.result.is_empty() or int(m.result.id) != Blocks.PLANKS: return "no planks result"
	if not m.click(_r("out"), Logic.LEFT): return "take result"
	if _count(m.cursor) != 4 or _count(m.grid[0]) != 2: return "took %s, grid %s" % [m.cursor, m.grid[0]]
	m.click(_r("out"), Logic.LEFT)
	if _count(m.cursor) != 8 or _count(m.grid[0]) != 1: return "stack onto cursor"
	m.cursor = null
	# shift: craft as many as fit straight into the inventory
	m.set_slot(_r("grid", 0), Items.mk_stack(Blocks.LOG, 5))
	m.take_result(true)
	if m.grid[0] != null or not m.result.is_empty() or m.inv.count(Blocks.PLANKS) != 20: return "shift-craft %d planks" % m.inv.count(Blocks.PLANKS)
	# nothing can be put into the result slot
	m.cursor = Items.mk_stack(Blocks.DIRT, 1)
	if m.click(_r("out"), Logic.LEFT): return "placed into the result"
	return ""

## 1.0.2 play test: a recipe from the book left the grid after one craft, so turning many logs into planks
## took one book click per log. The recipe now stays laid out while ingredients last, clicking it again adds
## a set, and shift-taking the result crafts everything the inventory has.
func test_recipe_book_recipe_stays() -> String:
	var m := _logic()
	m.inv.add(Blocks.LOG, 5)
	# the book's log → planks recipe: the one whose layout, made from logs, gives planks
	var planks := {}
	for r in Crafting.recipes_for(2):
		if not planks.is_empty() or not Crafting.can_craft(r, m.inv, 2):
			continue
		var g := []
		g.resize(4)
		g.fill(null)
		var cells := Crafting.recipe_layout(r, 2)
		for i in cells.size():
			if cells[i] != null: g[i] = Items.mk_stack(Crafting.first_id(cells[i]), 1)
		if int(Crafting.match_recipe(g, 2).get("id", -1)) == Blocks.PLANKS:
			planks = r
	if planks.is_empty(): return "no planks recipe in the book"
	if m.fill_recipe(planks) != "": return "fill failed"
	if m.click(_r("out"), Logic.LEFT) == false or _count(m.cursor) != 4: return "take one craft: %s" % [m.cursor]
	if m.inv.count(Blocks.LOG) != 3 or m.result.is_empty(): return "recipe didn't stay laid out: %d logs left, result %s" % [m.inv.count(Blocks.LOG), m.result]
	# clicking the recipe again adds a set
	if m.fill_recipe(planks) != "": return "second fill failed"
	var in_grid := 0
	for s in m.grid: in_grid += _count(s)
	if in_grid != 2 or m.inv.count(Blocks.LOG) != 2: return "second click: %d in the grid, %d left" % [in_grid, m.inv.count(Blocks.LOG)]
	m.cursor = null
	# shift-taking the result crafts every log: 2 in the grid + 2 in the inventory = 16 planks
	m.take_result(true)
	if m.inv.count(Blocks.LOG) != 0 or m.inv.count(Blocks.PLANKS) != 16: return "shift-craft: %d planks, %d logs left" % [m.inv.count(Blocks.PLANKS), m.inv.count(Blocks.LOG)]
	for s in m.grid:
		if s != null: return "grid not empty after crafting everything"
	# a grid the player arranged by hand isn't refilled from the book
	m.inv.add(Blocks.LOG, 3)
	m.fill_recipe(planks)
	m.set_slot(_r("grid", 1), Items.mk_stack(Blocks.DIRT, 1))
	m.set_slot(_r("grid", 1), null)
	m.click(_r("out"), Logic.LEFT)
	if m.inv.count(Blocks.LOG) != 2: return "refilled a hand-arranged grid"
	# taking the result with a number key refills too
	m.cursor = null
	m.return_items()
	m.fill_recipe(planks)
	var hot := -1
	for i in 9:
		if m.inv.slots[i] == null: hot = i
	if hot < 0: return "no free hotbar slot for the test"
	if not m.swap_hotbar(_r("out"), hot): return "number key didn't take the result"
	if m.result.is_empty(): return "number-key craft didn't lay the recipe out again"
	return ""

## clicking a recipe again keeps the one laid out, even when the inventory alone can't make it any more (an
## item with several recipes, e.g. planks, used to switch recipe and empty the grid)
## QA: "as many as you can" with mixed planks (3 oak, 5 birch) left a birch plank stranded in the grid;
## now only whole sets are laid out, and crafting them all makes 2 tables
func test_recipe_book_fill_all_mixed_kinds() -> String:
	var m := _logic()
	m.inv.add(Blocks.PLANKS, 3)
	m.inv.add(int(Data.block_ids.BIRCH_PLANKS), 5)
	var table := {}
	for r in Crafting.recipes_for(2):
		if int(r.out[0]) == Blocks.TABLE: table = r
	if m.fill_recipe(table, true) != "": return "fill failed"
	var counts := []
	for s in m.grid:
		if s != null: counts.append(_count(s))
	if counts.size() != 4 or counts.min() != counts.max(): return "uneven grid %s" % [counts]
	m.take_result(true)
	if m.inv.count(Blocks.TABLE) != 2: return "%d tables" % m.inv.count(Blocks.TABLE)
	for s in m.grid:
		if s != null: return "left in the grid: %s" % [s]
	return ""

## creative at the gunsmith bench: "Only what I can craft" left ticked in survival emptied the book (1.0.10 play test)
func test_recipe_book_in_creative_is_free() -> String:
	var c = ui.container
	var was: bool = c.craftable_only
	c.craftable_only = true
	c.open("gunsmith", Inventory.new(), true)
	c.set_book_open(true)
	await _frames(1)
	var err := ""
	var shown: Array = c.book_views.filter(func(v): return v.visible)
	if shown.size() < 5: err = "%d recipes shown" % shown.size()
	elif c.book_check.visible: err = "the tick box still shows"
	else:
		c.use_book_entry(shown[0].payload)
		if c.logic.cursor == null or int(c.logic.cursor.id) != int(shown[0].payload.id): err = "clicking a recipe gave %s" % [c.logic.cursor]
		c.logic.cursor = null
	c.close()
	# in survival it still filters
	c.open("gunsmith", Inventory.new(), false)
	await _frames(1)
	if err == "" and c.book_views.any(func(v): return v.visible): err = "survival shows recipes you can't make"
	c.close()
	c.craftable_only = was
	return err

func test_recipe_book_click_again_keeps_recipe() -> String:
	var inv := Inventory.new()
	inv.add(Blocks.LOG, 1)
	_open("inventory", inv)
	var c = ui.container
	c.set_book_open(true)
	await _frames(1)
	var entry: Dictionary = {}
	for e in c.book_entries:
		if int(e.id) == Blocks.PLANKS: entry = e
	if entry.is_empty():
		ui.close_container()
		return "no planks in the book"
	var first: String = c.use_book_entry(entry)
	var second: String = c.use_book_entry(entry)
	var in_grid := 0
	for s in c.logic.grid:
		if s != null: in_grid += int(s.count)
	ui.close_container()
	if first != "" or second != "": return "clicks failed: '%s', '%s'" % [first, second]
	if in_grid != 1: return "second click left %d logs in the grid" % in_grid
	return ""

func test_armor_slot_rejects_wrong_items() -> String:
	var m := _logic()
	m.cursor = Items.mk_stack(Blocks.DIRT, 1)
	if m.click(_r("armor", 0), Logic.LEFT) or m.inv.armor[0] != null: return "dirt helmet"
	m.cursor = Items.mk_stack(155)   # chestplate
	if m.click(_r("armor", 0), Logic.LEFT): return "chestplate on the head"
	if not m.click(_r("armor", 1), Logic.LEFT) or m.inv.armor[1] == null: return "chestplate refused"
	# number-key swap obeys the same rule
	m.inv.slots[0] = Items.mk_stack(Blocks.DIRT, 1)
	if m.swap_hotbar(_r("armor", 1), 0): return "number key put dirt in an armor slot"
	return ""

func test_furnace_output_take_only_and_fuel() -> String:
	var f := Crafting.new_furnace()
	f.output = Items.mk_stack(_id("IRON"), 3)
	var m := _logic("furnace", f)
	m.cursor = Items.mk_stack(_id("IRON"), 2)
	m.click(_r("furnace", 2), Logic.LEFT)
	if f.output != null or _count(m.cursor) != 5: return "output did not top up the cursor"
	m.cursor = Items.mk_stack(Blocks.DIRT, 4)
	if m.click(_r("furnace", 2), Logic.LEFT) or m.click(_r("furnace", 1), Logic.LEFT): return "placed into output or dirt as fuel"
	m.cursor = Items.mk_stack(_id("COAL"), 4)
	if not m.click(_r("furnace", 1), Logic.LEFT) or _count(f.fuel) != 4: return "coal refused as fuel"
	return ""

func test_drag_spreads_evenly_and_one_each() -> String:
	var m := _logic()
	m.cursor = Items.mk_stack(Blocks.DIRT, 10)
	m.drag_begin(_r("inv", 9), Logic.LEFT)
	m.drag_add(_r("inv", 10))
	m.drag_add(_r("inv", 11))
	m.drag_end()
	if _count(m.inv.slots[9]) != 3 or _count(m.inv.slots[10]) != 3 or _count(m.inv.slots[11]) != 3 or _count(m.cursor) != 1:
		return "left drag %s / %s" % [m.inv.slots.slice(9, 12), m.cursor]
	m.cursor = Items.mk_stack(Blocks.SAND, 5)
	m.drag_begin(_r("inv", 20), Logic.RIGHT)
	m.drag_add(_r("inv", 21))
	m.drag_add(_r("inv", 9))   # holds dirt: skipped
	m.drag_end()
	if _count(m.inv.slots[20]) != 1 or _count(m.inv.slots[21]) != 1 or _count(m.cursor) != 3 or int(m.inv.slots[9].id) != Blocks.DIRT:
		return "right drag"
	return ""

func test_double_click_collects_and_number_keys_swap() -> String:
	var m := _logic()
	m.inv.slots[3] = Items.mk_stack(Blocks.COBBLE, 20)
	m.inv.slots[17] = Items.mk_stack(Blocks.COBBLE, 30)
	m.inv.slots[25] = Items.mk_stack(Blocks.COBBLE, 64)
	m.cursor = Items.mk_stack(Blocks.COBBLE, 5)
	m.gather()
	# partial stacks first: 5 + 20 + 30 = 55, then 9 from the full stack
	if _count(m.cursor) != 64 or m.inv.slots[3] != null or m.inv.slots[17] != null or _count(m.inv.slots[25]) != 55:
		return "gather %s %s" % [m.cursor, m.inv.slots[25]]
	m.cursor = null
	m.inv.slots[0] = Items.mk_stack(Blocks.SAND, 2)
	if not m.swap_hotbar(_r("inv", 25), 0): return "swap"
	if int(m.inv.slots[0].id) != Blocks.COBBLE or int(m.inv.slots[25].id) != Blocks.SAND: return "swap result"
	return ""

func test_creative_palette_and_trash() -> String:
	var m := Logic.new()
	m.open("inventory", Inventory.new(), true)
	if m.w != 0: return "creative has a crafting grid"
	m.click(_r("pal", Blocks.STONE), Logic.LEFT)
	if _count(m.cursor) != 64: return "palette full stack"
	m.click(_r("trash"), Logic.LEFT)
	if m.cursor != null: return "trash"
	m.shift_click(_r("pal", _id("APPLE")))
	if m.inv.count(_id("APPLE")) != 64: return "shift palette into inventory"
	if Logic.category(Blocks.STONE) != "blocks" or Logic.category(_id("BREAD")) != "food": return "categories"
	if Logic.category(155) != "tools" or Logic.category(_id("IRON")) != "materials": return "categories 2"
	return ""

# ── the screen ──
func _open(kind := "inventory", inv: Inventory = null, data := {}, creative := false) -> Inventory:
	if inv == null:
		inv = Inventory.new()
	_goto(Game.State.PLAYING)
	Events.emit_event("open_container", {"kind": kind, "inv": inv, "creative": creative, "data": data})
	return inv

func test_open_and_close_returns_items() -> String:
	_clear_heard()
	var inv := _open()
	if Game.state != Game.State.INVENTORY: return "state %d" % Game.state
	if not ui.is_screen_visible("container") or not ui.container.is_open: return "screen not shown"
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE: return "mouse hidden"
	if ui.hud.bottom_box.visible: return "HUD hotbar shows under the screen"
	var c = ui.container
	c.logic.grid[0] = Items.mk_stack(Blocks.LOG, 2)
	c.logic.cursor = Items.mk_stack(Blocks.DIRT, 5)
	ui.close_container()
	if inv.count(Blocks.LOG) != 2 or inv.count(Blocks.DIRT) != 5: return "items not returned"
	if Game.state != Game.State.PLAYING: return "not playing after close"
	if heard.container_closed.size() != 1 or String(heard.container_closed[0].kind) != "inventory": return "container_closed"
	if heard.drop_stack.size() != 0: return "dropped with room"
	if ui.is_screen_visible("container"): return "screen still shown"
	# a full inventory: the cursor stack is thrown
	var full := Inventory.new()
	full.add(Blocks.STONE, 64 * 36)
	_open("table", full)
	ui.container.logic.cursor = Items.mk_stack(Blocks.SAND, 7)
	_clear_heard()
	ui.handle_escape()
	if heard.drop_stack.size() != 1 or _count(heard.drop_stack[0].stack) != 7: return "overflow not dropped: %s" % [heard.drop_stack]
	if Game.state != Game.State.PLAYING: return "escape did not close"
	return ""

## 5f: the Sort button sits in the inventory's title bar and on the INVENTORY row of other screens
func test_sort_button() -> String:
	var inv := Inventory.new()
	inv.slots[30] = Items.mk_stack(Blocks.STONE, 5)
	inv.slots[31] = Items.mk_stack(Blocks.STONE, 5)
	_open("inventory", inv)
	await _frames(2)
	var b := ui.container.find_child("Sort", true, false) as Button
	if b == null or not b.is_visible_in_tree(): return "no Sort button on the inventory"
	b.pressed.emit()
	await _frames(1)
	if inv.slots[9] == null or int(inv.slots[9].count) != 10 or inv.slots[30] != null: return "Sort didn't tidy: %s" % [inv.slots.slice(9, 12)]
	ui.close_container()
	var chest := []
	chest.resize(27)
	_open("chest", inv, {"slots": chest})
	await _frames(2)
	b = ui.container.find_child("Sort", true, false) as Button
	if b == null or not b.is_visible_in_tree(): return "no Sort button on the chest screen"
	ui.close_container()
	return ""

func test_screen_clicks_and_refresh() -> String:
	var inv := Inventory.new()
	inv.slots[0] = Items.mk_stack(Blocks.PLANKS, 4)
	_open("inventory", inv)
	await _frames(2)
	var c = ui.container
	var v0 = _view(c, "inv", 0)
	var g0 = _view(c, "grid", 0)
	if v0 == null or g0 == null: return "slot views missing"
	c.press(v0, MOUSE_BUTTON_LEFT)
	if inv.slots[0] != null or c.cursor_view.visible == false: return "pick up from the screen"
	c.press(g0, MOUSE_BUTTON_LEFT)
	c.logic.drag_end()
	if g0.stack == null or int(g0.stack.count) != 4: return "grid slot view not refreshed"
	# a pickup while open shows up
	inv.slots[5] = Items.mk_stack(Blocks.SAND, 3)
	inv.changed()
	if _view(c, "inv", 5).stack == null: return "inventory_changed not shown"
	# hotbar on the HUD follows too (gameplay sends hud_hotbar on inventory_changed; here we check the event)
	if heard.inventory_changed.is_empty(): return "no inventory_changed"
	# clicking outside the window with a stack throws it
	c.logic.cursor = Items.mk_stack(Blocks.DIRT, 2)
	_clear_heard()
	c.throw_cursor(false)
	if heard.drop_stack.size() != 1 or _count(c.logic.cursor) != 1: return "right-click outside throws one"
	ui.close_container()
	return ""

func test_recipe_book_fill() -> String:
	var inv := Inventory.new()
	inv.add(Blocks.PLANKS, 10)
	inv.add(Blocks.DIRT, 3)
	_open("inventory", inv)
	var c = ui.container
	c.set_book_open(true)
	await _frames(1)
	if not c.book.visible: return "book not shown"
	# put something unrelated in the grid first: it goes back to the inventory
	c.logic.grid[3] = Items.mk_stack(Blocks.DIRT, 1)
	inv.take(Blocks.DIRT, 1)
	var table_entry: Dictionary = {}
	var stick_entry: Dictionary = {}
	for e in c.book_entries:
		if int(e.id) == Blocks.TABLE: table_entry = e
		if int(e.id) == _id("STICK"): stick_entry = e
	if table_entry.is_empty() or stick_entry.is_empty(): return "book entries missing"
	if not c.entry_craftable(table_entry): return "table should be craftable"
	if c.use_book_entry(table_entry) != "": return "fill failed"
	for i in 4:
		if c.logic.grid[i] == null or int(c.logic.grid[i].count) != 1: return "grid cell %d %s" % [i, c.logic.grid[i]]
	if inv.count(Blocks.DIRT) != 3: return "old grid items not returned"
	if int(c.logic.result.get("id", 0)) != Blocks.TABLE: return "result not table"
	if inv.count(Blocks.PLANKS) != 6: return "planks taken %d" % inv.count(Blocks.PLANKS)
	# shift: as many sets as possible (10 planks → 2 tables, 2 left)
	c.use_book_entry(table_entry, true)
	if int(c.logic.grid[0].count) != 2 or inv.count(Blocks.PLANKS) != 2: return "shift fill %s, left %d" % [c.logic.grid[0], inv.count(Blocks.PLANKS)]
	# unavailable recipe: greyed out, and filling says why
	var iron_pick: Dictionary = {}
	for e in c.book_entries:
		if int(e.id) == _id("STICK") + 18: iron_pick = e
	# the 2×2 book lists table recipes too (QA: the guide says "every recipe"), greyed out, and says why
	if iron_pick.is_empty(): return "2×2 book doesn't list the iron pickaxe"
	if c.entry_craftable(iron_pick): return "table recipe craftable in the 2×2 grid"
	if c.use_book_entry(iron_pick) != "table": return "filling a table recipe in the 2×2 grid didn't say it needs a workbench"
	var tip: Array = c._book_tip(iron_pick)
	if not tip.any(func(l): return String(l[0]).contains("workbench")): return "tooltip doesn't say it needs a workbench: %s" % [tip]
	iron_pick = {}
	ui.close_container()
	_open("table", inv)
	for e in c.book_entries:
		if int(e.id) == _id("STICK") + 18: iron_pick = e
	if iron_pick.is_empty(): return "table book has no iron pickaxe"
	if c.entry_craftable(iron_pick): return "iron pickaxe craftable without iron"
	c.set_book_open(true)
	c.refresh_book()
	for sv in c.book_views:
		if sv.payload == iron_pick and not sv.dim: return "unavailable recipe not greyed"
	if c.use_book_entry(iron_pick) != "missing": return "missing ingredients not reported"
	c.set_book_open(false)
	ui.close_container()
	return ""

func test_tooltip_lines() -> String:
	var pick := Items.mk_stack(_id("STICK") + 18, 1, 100)
	var lines: Array = ui.container.tooltip_lines(pick)
	var text := ""
	for l in lines: text += String(l[0]) + "|"
	if not text.begins_with(Data.name_of(_id("STICK") + 18)): return "name first: " + text
	if not text.contains("Durability 100 / 251"): return "durability: " + text
	if not text.contains("attack damage"): return "damage: " + text
	text = ""
	for l in ui.container.tooltip_lines(Items.mk_stack(_id("BREAD"), 1)): text += String(l[0]) + "|"
	if not text.contains("Restores"): return "food: " + text
	text = ""
	for l in ui.container.tooltip_lines(Items.mk_stack(_id("COAL"), 1)): text += String(l[0]) + "|"
	if not text.contains("Fuel"): return "fuel: " + text
	text = ""
	for l in ui.container.tooltip_lines(Items.mk_stack(155)): text += String(l[0]) + "|"
	if not text.contains("+6 armor"): return "armor: " + text
	# tools say their tier, guns their stats and attachments, blocks what they need
	text = _tip(Items.mk_stack(118))   # Iron Pickaxe
	if not text.contains("Iron tier") or not text.contains("6× faster"): return "tool tier: " + text
	var gun := Items.mk_stack(int(Data.item_ids.SIDEARM))
	gun.att = ["scope"]
	gun.mag = 4
	text = _tip(gun)
	if not text.contains("Magazine 4 / 12") or not text.contains("Fitted: Scope") or not text.contains("Uses Rounds"): return "gun: " + text
	if text.contains("attack damage"): return "a gun shows melee damage: " + text
	text = _tip(Items.mk_stack(int(Data.item_ids.SCATTERGUN)))
	if not text.contains("9 pellets"): return "scattergun: " + text
	text = _tip(Items.mk_stack(int(Data.item_ids.ROUNDS)))
	if not text.contains("Ammo for the Sidearm, Repeater, Long Rifle, Revolver and Flintlock"): return "ammo: " + text
	text = _tip(Items.mk_stack(int(Data.item_ids.BOW)))
	if not text.contains("full draw"): return "bow: " + text
	text = _tip(Items.mk_stack(int(Data.block_ids.get("DIAMOND_ORE", Data.block_ids.get("IRON_ORE", 0)))))
	if not text.contains("or better to collect"): return "ore: " + text
	text = _tip(Items.mk_stack(int(Data.block_ids.BEDROCK)))
	if not text.contains("Can't be broken"): return "bedrock: " + text
	text = _tip(Items.mk_stack(int(Data.block_ids.TORCH)))
	if not text.contains("Gives light"): return "torch: " + text
	return ""

func _tip(s: Dictionary) -> String:
	var t := ""
	for l in ui.container.tooltip_lines(s): t += String(l[0]) + "|"
	return t

func test_vitals_and_hotbar_durability() -> String:
	_goto(Game.State.PLAYING)
	var vit = ui.hud.vitals
	Events.emit_event("hud_vitals", {"health": 7, "hunger": 12, "air": 10.0, "max_air": 10.0, "armor": 0, "creative": false})
	if not vit.visible or vit.health != 7.0 or vit.hunger != 12.0: return "vitals not applied"
	if vit.show_air() or vit.armor != 0: return "air/armor shown when not needed"
	if vit.trail < 7.0: return "the trail is behind health"
	Events.emit_event("hud_vitals", {"health": 3, "hunger": 12, "air": 4.0, "max_air": 10.0, "armor": 5, "creative": false})
	if not vit.show_air() or vit.armor != 5 or not vit.shaking(): return "air / armor / low-health shake"
	if vit._blink <= 0.0: return "no blink after damage"
	if vit.trail <= 3.0: return "a blow leaves no trail"
	await _frames(90)
	if vit.trail > vit.health + 4.0 and vit.is_visible_in_tree(): return "the trail doesn't run out"
	Events.emit_event("player_hurt", {"amount": 4, "cause": "fall"})
	if not ui.hud.hurt_flash.visible: return "no hurt flash"
	Events.emit_event("hud_vitals", {"health": 20, "hunger": 20, "air": 10.0, "max_air": 10.0, "armor": 0, "creative": true})
	if vit.visible: return "vitals shown in creative"
	var slots := []
	slots.resize(9)
	slots[0] = Items.mk_stack(_id("STICK") + 18, 1, 100)
	slots[1] = {"id": 0, "count": 0}
	slots[2] = Items.mk_stack(Blocks.DIRT, 5)
	Events.emit_event("hud_hotbar", {"slots": slots, "selected": 2})
	var frac: float = ui.hud.slot_durs[0].frac
	if absf(frac - 100.0 / 251.0) > 0.001: return "durability fraction %s" % frac
	if ui.hud.slot_durs[2].frac >= 0.0 or ui.hud.slot_icons[1].item_id != 0 or ui.hud.slot_icons[3].item_id != 0: return "empty / plain slots"
	if ui.hud.item_name.text != Data.name_of(Blocks.DIRT): return "selected name"
	await _frames(2)
	return ""

func test_death_screen() -> String:
	_clear_heard()
	_goto(Game.State.PLAYING)
	Game.set_state(Game.State.DEAD)
	Events.emit_event("player_died", {"cause": "That was too far to fall.", "at": Vector3i(12, 70, -5), "kept": false, "wake": "At your bedroll, 9 blocks from here"})
	if not ui.is_screen_visible("death"): return "death screen not shown"
	var d = ui.death
	if d.respawn_button.sub != "At your bedroll, 9 blocks from here": return "doesn't say where you wake up"
	if d.cause_label.text != "That was too far to fall": return "cause '%s'" % d.cause_label.text
	if not String(d.where_label.text).contains("12, 70, -5"): return "where '%s'" % d.where_label.text
	if d.buttons_enabled(): return "buttons armed at once"
	ui.handle_escape()
	if Game.state != Game.State.DEAD or ui.is_screen_visible("pause"): return "escape paused while dead"
	await tree.create_timer(1.15).timeout
	if not d.buttons_enabled(): return "buttons never armed"
	d.respawn_button.emit_signal("pressed")
	if heard.respawn_requested.size() != 1: return "respawn not requested"
	Game.set_state(Game.State.PLAYING)
	if ui.is_screen_visible("death"): return "death screen after respawn"
	# kept items, then the title button: respawn first, then quit
	Game.set_state(Game.State.DEAD)
	Events.emit_event("player_died", {"cause": "drowned", "at": Vector3i.ZERO, "kept": true})
	if d.where_label.text != "You still have all your things.": return "kept text"
	# your death echo took your things: the screen says so instead of "dropped at"
	d.set_info("A zombie got you.", Vector3i(3, 64, 9), false, true)
	if not String(d.where_label.text).begins_with("Your echo rose at 3, 64, 9"): return "echo text '%s'" % d.where_label.text
	if String(d.where_label.text).contains("lie at"): return "echo death says your things lie there"
	# fell out of the Skyreach: nothing is left, and it doesn't send you after it
	d.set_info("You fell, and there was no ground.", Vector3i(599, -13, 600), false, false, "", true)
	if String(d.where_label.text).contains("599") or String(d.where_label.text).contains("map"): return "sends you after things that are gone"
	_clear_heard()
	d.set_buttons_enabled(true)
	d.title_button.emit_signal("pressed")
	if heard.respawn_requested.size() != 1 or heard.quit_to_menu.size() != 1: return "title button events"
	_goto(Game.State.MENU)
	return ""

func test_create_world_rules_and_list() -> String:
	_clear_heard()
	_goto(Game.State.MENU)
	ui.push_screen("worlds")
	ui.push_screen("create")
	if ui.create_difficulty != "normal" or ui.keep_inventory.button_pressed: return "defaults"
	ui.difficulty_buttons.hard.emit_signal("pressed")
	ui.keep_inventory.button_pressed = true
	ui.create_name.text = "Rules Test"
	ui.create_world()
	if heard.play_world.size() != 1: return "play_world not sent"
	var info: Dictionary = heard.play_world[0].info
	made_worlds.append(String(info.id))
	if String(info.rules.difficulty) != "hard" or not bool(info.rules.keep_inventory): return "rules %s" % [info.rules]
	ui.show_screen("title")
	ui.push_screen("worlds")
	var found := false
	for row in ui.world_list.get_children():
		var sub: Label = row.find_child("Sub", true, false)
		if sub and sub.text.contains("Hard") and sub.text.contains("You keep your things"):
			found = true
	if not found: return "difficulty not in the world list"
	ui.show_screen("title")
	return ""

## real mouse events through the viewport: press, drag across slots, release (at 1.5× GUI scale)
func test_mouse_drag_through_input() -> String:
	Settings.set_value("gui_scale", 1.5)
	var inv := Inventory.new()
	inv.slots[9] = Items.mk_stack(Blocks.DIRT, 9)
	_open("chest", inv, {"slots": _empty(27)})
	await _frames(3)
	var c = ui.container
	var a = _view(c, "inv", 9)
	_mouse_click_at(a, MOUSE_BUTTON_LEFT, true)
	_mouse_click_at(a, MOUSE_BUTTON_LEFT, false)
	if _count(c.logic.cursor) != 9: return "press did not pick up (%s)" % [c.logic.cursor]
	var targets := [_view(c, "inv", 18), _view(c, "inv", 19), _view(c, "inv", 20)]
	_mouse_move_to(targets[0])
	_mouse_click_at(targets[0], MOUSE_BUTTON_LEFT, true)
	_mouse_move_to(targets[1])
	_mouse_move_to(targets[2])
	_mouse_click_at(targets[2], MOUSE_BUTTON_LEFT, false)
	if c.logic.dragging: return "drag not ended"
	for i in [18, 19, 20]:
		if _count(inv.slots[i]) != 3: return "slot %d has %s" % [i, inv.slots[i]]
	if c.logic.cursor != null: return "cursor left %s" % [c.logic.cursor]
	# hover + number key 1 swaps with the first hotbar slot
	_mouse_move_to(targets[1])
	var k := InputEventKey.new()
	k.physical_keycode = KEY_1
	k.keycode = KEY_1
	k.pressed = true
	tree.root.push_input(k)
	if _count(inv.slots[0]) != 3 or inv.slots[19] != null: return "number key swap"
	ui.close_container()
	Settings.set_value("gui_scale", 1.0)
	return ""

func _empty(n: int) -> Array:
	var a := []
	a.resize(n)
	a.fill(null)
	return a

func _vp_pos(v: Control) -> Vector2:
	return v.get_global_transform_with_canvas() * (v.size * 0.5)

func _mouse_move_to(v: Control) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _vp_pos(v)
	e.global_position = e.position
	tree.root.push_input(e)

func _mouse_click_at(v: Control, button: int, pressed: bool) -> void:
	_mouse_move_to(v)
	var e := InputEventMouseButton.new()
	e.position = _vp_pos(v)
	e.global_position = e.position
	e.button_index = button
	e.pressed = pressed
	tree.root.push_input(e)

# ── review fixes (stage 4f) ──
func test_guns_keep_magazine_and_attachments() -> String:
	var gun := Items.mk_stack(_id("SIDEARM"))
	gun.mag = 3
	gun.att = ["scope", "grip"]
	# picked up on the cursor, then the screen closes
	var m := _logic("gunsmith")
	m.cursor = gun.duplicate(true)
	m.grid[0] = gun.duplicate(true)
	m.return_items()
	var back := 0
	for s in m.inv.slots:
		if s != null and int(s.id) == _id("SIDEARM"):
			back += 1
			if int(s.get("mag", -1)) != 3 or Array(s.get("att", [])) != ["scope", "grip"]:
				return "the gun came back as %s" % [s]
	if back != 2: return "%d guns came back, not 2" % back
	# picked up off the ground: two tools in one stack still take a slot each, each whole
	var inv := Inventory.new()
	var pick := Items.mk_stack(118, 2, 40)
	if inv.add_stack(pick) != null: return "the tools didn't fit"
	if _count(inv.slots[0]) != 1 or _count(inv.slots[1]) != 1 or int(inv.slots[1].get("dur", 0)) != 40: return "tools: %s" % [inv.slots.slice(0, 2)]
	return ""

func test_number_key_over_trade_icon_keeps_hotbar() -> String:
	var m := _logic("trade")
	m.inv.slots[2] = Items.mk_stack(Blocks.DIRT, 9)
	for k in ["tcost", "tget", "book", "trash"]:
		if m.swap_hotbar(_r(k, 0), 2): return "number key over %s swapped" % k
		if _count(m.inv.slots[2]) != 9: return "number key over %s lost the hotbar item" % k
	return ""

func test_shift_click_log_falls_back_to_fuel() -> String:
	var f := Crafting.new_furnace()
	f.input = Items.mk_stack(Blocks.IRON_ORE, 5)
	var m := _logic("furnace", f)
	m.inv.slots[10] = Items.mk_stack(Blocks.LOG, 8)
	if not m.shift_click(_r("inv", 10)): return "shift-click did nothing"
	if f.fuel == null or int(f.fuel.id) != Blocks.LOG or _count(f.fuel) != 8: return "fuel %s" % [f.fuel]
	if _count(f.input) != 5: return "input changed"
	# with the input free, a log still goes in on top (to smelt into charcoal)
	f.input = null
	f.fuel = null
	m.inv.slots[10] = Items.mk_stack(Blocks.LOG, 4)
	m.shift_click(_r("inv", 10))
	if f.input == null or int(f.input.id) != Blocks.LOG: return "a log didn't go in to smelt"
	return ""

# ── first-run controls card ──
func test_controls_card_once() -> String:
	_goto(Game.State.MENU)
	Settings.values.controls_hint = true
	_goto(Game.State.PLAYING)
	await _frames(1)
	var card = ui.hud.controls_card
	if card == null or not is_instance_valid(card): return "no controls card on entering a world"
	if bool(Settings.get_value("controls_hint")): return "the card didn't turn itself off"
	var box: Node = card.get_child(card.get_child_count() - 1)
	if box.get_child_count() != ui.hud.CONTROLS_ROWS.size() + 2: return "card has %d rows" % box.get_child_count()
	# every {action} became a keycap or glyph, none left as text
	for r in box.get_children():
		for c in r.get_children():
			if c is Label and (c as Label).text.contains("{"): return "unreplaced token in '%s'" % (c as Label).text
	# hidden under a container screen
	ui.hud.set_overlaid(true)
	if card.visible: return "card shows under a container screen"
	ui.hud.set_overlaid(false)
	if not card.visible: return "card didn't come back after the screen closed"
	# a device switch rebuilds it in place
	Events.emit_event("input_device_changed", {})
	await _frames(1)
	if ui.hud.controls_card != card or card.get_child_count() == 0: return "device switch lost the card"
	ui.hud.hide_controls()
	await _frames(1)
	if is_instance_valid(card): return "hide_controls left the card"
	# the next world: not again
	_goto(Game.State.MENU)
	_goto(Game.State.PLAYING)
	await _frames(1)
	if ui.hud.controls_card != null: return "the card came back with the setting off"
	_goto(Game.State.MENU)
	return ""

func test_title_hint_follows_rebinding() -> String:
	var before: String = ui.title_keys.text
	if not before.contains("Space jump"): return "title hint '%s'" % before
	Settings.bind("jump", "J")
	var after: String = ui.title_keys.text
	Settings.reset_keys()
	if not after.contains("J jump"): return "after rebinding jump to J: '%s'" % after
	if ui.title_keys.text != before: return "reset keys left '%s'" % ui.title_keys.text
	return ""

## a box opened after the creative inventory: the controller's pointer still finds every slot (the old tabs used to stop it)
func test_pointer_finds_slots_after_the_creative_inventory() -> String:
	var places: Array[int] = []
	for creative_first in [false, true]:
		if creative_first:
			_open("inventory", null, {}, true)
			ui.close_container()
		_open("table")
		await _frames(2)          # (the old window goes at the end of the frame)
		var found = ui.container.cursor_targets()
		places.append(found.size() if found is Array else -1)
		ui.close_container()
	return "" if places[0] > 40 and places[1] == places[0] else "the pointer finds %d places on a table, after the creative inventory %d" % places

func test_zz_cleanup() -> String:
	for id in made_worlds:
		Game.delete_world(id)
	for k in _fns:
		Events.off(k, _fns[k])
	_goto(Game.State.MENU)
	Game.world_info = {}
	ui.queue_free()
	await _frames(1)
	Settings.values = saved_settings.duplicate(true)
	Settings.save_settings()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return ""

func _view(c, k: String, i: int):
	for v in c.slot_views:
		if String(v.ref.k) == k and int(v.ref.get("i", 0)) == i:
			return v
	return null

## 12d: a satchel screen is its own slots; it takes anything but another pack
func test_satchel_screen() -> String:
	var bag: Array = []
	bag.resize(18)
	var m := _logic("chest", {"slots": bag, "satchel": true, "title": "Satchel"})
	m.inv.slots[2] = Items.mk_stack(Blocks.LOG, 20)
	m.inv.slots[3] = Items.mk_stack(int(Data.item_ids.SATCHEL))
	if not m.shift_click(_r("inv", 2)) or _count(bag[0]) != 20: return "logs not moved into the satchel %s" % [bag.slice(0, 2)]
	if m.shift_click(_r("inv", 3)): return "a satchel went into a satchel"
	if m.accepts(_r("chest", 5), m.inv.slots[3]): return "satchel slot accepts a pack"
	# an ordinary chest still takes a satchel
	var chest: Array = []
	chest.resize(27)
	var c := _logic("chest", {"slots": chest})
	if not c.accepts(_r("chest", 0), Items.mk_stack(int(Data.item_ids.SATCHEL))): return "chest refuses a satchel"
	# fill to the end: 18 slots, no more
	for i in 18:
		bag[i] = Items.mk_stack(Blocks.DIRT, 64)
	m.inv.slots[4] = Items.mk_stack(Blocks.STONE, 5)
	if m.shift_click(_r("inv", 4)): return "moved into a full satchel"
	return ""
