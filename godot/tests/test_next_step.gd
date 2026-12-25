extends RefCounted
## The recipe book opens on what you can make now, and the journal on your next quest.

const JournalScript := preload("res://world/journal.gd")

var tree: SceneTree
var ui
var _was_info := {}
var _was_open := false
var _was_only := false

func setup(t: SceneTree) -> void:
	tree = t
	_was_info = Game.world_info
	Game.world_info = {}
	ui = load("res://ui/ui_root.gd").new()
	tree.root.add_child(ui)
	_was_open = ui.container.book_open
	_was_only = ui.container.craftable_only
	ui.container.craftable_only = false
	await _frames(2)

func _frames(n: int) -> void:
	for i in n: await tree.process_frame

func _open(inv: Inventory, kind := "inventory", creative := false):
	Game.set_state(Game.State.LOADING)
	Game.set_state(Game.State.PLAYING)
	Events.emit_event("open_container", {"kind": kind, "inv": inv, "creative": creative})
	ui.container.set_book_open(true)
	return ui.container

## the names in one part of the book, in the order they show
func _part(c, p: int) -> Array:
	return c.book_grids[p].get_children().filter(func(v): return v.visible).map(func(v): return Data.name_of(int(v.payload.id)))

func _view(c, id: int):
	for v in c.book_views:
		if int(v.payload.id) == id: return v
	return null

func _id(item: String) -> int:
	for r in Data.recipes:
		if Data.name_of(int(r.out[0])) == item: return int(r.out[0])
	return -1

func test_the_book_opens_on_what_you_can_make() -> String:
	var inv := Inventory.new()
	inv.add(Blocks.PLANKS, 4)
	var c = _open(inv)
	await _frames(1)
	if OS.has_environment("SHOT"): await _shot("book")
	var now := _part(c, 0)
	var near := _part(c, 1)
	var rest := _part(c, 2)
	var heads: Array = c.book_heads.map(func(h): return h.visible)
	ui.close_container()
	if not now.has("Crafting Table") or not now.has("Stick"): return "with 4 planks: %s" % [now]
	if now.has("Ember Striker") or now.has("Wooden Door"): return "can't be made now: %s" % [now]
	if not near.has("Wooden Sword"): return "a sword wants only a stick more: %s" % [near]
	if not rest.has("Rift Key"): return "the Rift Key isn't in the rest"
	if now.size() + near.size() + rest.size() != c.book_views.size() and c.book_views.size() > 0: return "recipes got lost"
	if heads != [true, true, true]: return "headings %s" % [heads]
	return ""

func test_an_empty_pack_has_no_empty_headings() -> String:
	var c = _open(Inventory.new())
	await _frames(1)
	var heads: Array = c.book_heads.map(func(h): return h.visible)
	ui.close_container()
	return "" if heads == [false, false, true] else "headings %s" % [heads]

func test_creative_keeps_one_plain_list() -> String:
	var c = _open(Inventory.new(), "gunsmith", true)
	await _frames(1)
	var heads: Array = c.book_heads.map(func(h): return h.visible)
	var n := _part(c, 0).size()
	var all: int = c.book_views.size()
	ui.close_container()
	if heads != [false, false, false]: return "headings in creative %s" % [heads]
	return "" if n == all and n > 0 else "%d of %d in the list" % [n, all]

## a recipe never moves away from under the pointer; the book sorts itself once the pointer has left it
func test_nothing_moves_under_the_pointer() -> String:
	var inv := Inventory.new()
	inv.add(Blocks.LOG, 1)
	var c = _open(inv)
	await _frames(1)
	var planks = _view(c, Blocks.PLANKS)
	c._set_hover(planks)
	c.use_book_entry(planks.payload)
	inv.add(102, 2)         # iron: two of a bucket's three
	inv.changed()
	c.refresh()
	var bad := ""
	if planks.get_parent() != c.book_grids[0]: bad = "the laid out recipe left its place"
	elif planks.dim: bad = "a recipe laid out from your last log looks out of reach"
	var bucket = _view(c, _id("Bucket"))
	if bad == "" and bucket.get_parent() == c.book_grids[1]: bad = "the book sorted itself under the pointer"
	c._set_hover(null)
	if bad == "" and bucket.get_parent() != c.book_grids[1]: bad = "it didn't sort once the pointer left"
	ui.close_container()
	return bad

func test_a_recipe_says_what_is_missing() -> String:
	var inv := Inventory.new()
	inv.add(Blocks.PLANKS, 1)
	var c = _open(inv)
	await _frames(1)
	var tip: String = str(c._book_tip(_view(c, _id("Crafting Table")).payload))
	ui.close_container()
	return "" if tip.contains("re missing 3 × ") else tip

func _journal(finished: Array, taken := true):
	var j = JournalScript.new()
	for id in finished:
		j.done[id] = true
		if taken: j.claimed[id] = true
	return j

func test_next_quest() -> String:
	var first := JournalScript.chapters()[0].quests.map(func(q): return String(q.id)) as Array
	var was = Game.world_info
	var cases := [
		[[], "fl_logs"],
		[["oe_waypoint", "fl_logs"], "fl_table"],                               # an errand doesn't lead away from the start
		[first, ""],                                    # (any but First Light's own)
		[first + ["ia_furnace", "ia_iron", "ia_tools", "dp_diamond"], "dp_dpick"],   # it follows what you finished last
		[first + ["bl_find", "bl_crypts", "bl_knight"], "bl_vault"],
	]
	for c: Array in cases:
		var j = _journal(c[0])
		var got: String = j.next_quest()
		j.free()
		if String(c[1]) == "":
			if got == "" or first.has(got): return "after First Light: '%s'" % got
		elif got != c[1]: return "after %s: %s, not %s" % [c[0], got, c[1]]
	# a reward that waits comes before everything
	var j = _journal(["fl_logs", "fl_table", "oe_waypoint"])
	j.claimed.erase("oe_waypoint")
	var got: String = j.next_quest()
	j.free()
	if got != "oe_waypoint": return "a waiting reward isn't shown first: %s" % got
	# on Peaceful nobody comes to fight: that can't be what's next
	var all_but: Array = first.duplicate()
	all_but.erase("fl_fight")
	Game.world_info = {"gen": 3, "rules": {"difficulty": "peaceful"}}
	j = _journal(all_but)
	got = j.next_quest()
	j.free()
	Game.world_info = was
	if got == "fl_fight" or got == "": return "on Peaceful it points at '%s'" % got
	# and at the end of it all, nothing
	j = _journal(JournalScript.all_quests().map(func(q): return String(q.id)))
	got = j.next_quest()
	j.free()
	return "" if got == "" else "all done, and yet %s" % got

func test_the_journal_opens_on_it() -> String:
	Game.set_state(Game.State.LOADING)
	Game.set_state(Game.State.PLAYING)
	var j = _journal(["fl_logs", "fl_table", "fl_pick", "fl_stone", "fl_torch", "fl_shelter"])
	j.inv = Inventory.new()
	Events.emit_event("open_journal", {"journal": j})
	if tree.root.size.y < 300: ui.root.size = Vector2(960, 540)          # (a headless window is 64 by 64)
	ui.close_journal()
	Events.emit_event("open_journal", {"journal": j})
	await _frames(5)
	var s = ui.journal_screen
	var bad := ""
	var card: Control = s.quest_list.get_node_or_null("Quest_fl_fight")
	if card == null: bad = "no card"
	else:
		var at := card.position.y - float(s.quest_scroll.scroll_vertical)
		if at < -1.0 or at + minf(card.size.y, s.quest_scroll.size.y) > s.quest_scroll.size.y + 1.0: bad = "it lies at %d of %d" % [at, s.quest_scroll.size.y]
		elif card.find_child("Next", true, false) == null: bad = "it doesn't say Next"
		elif s.quest_list.modulate.a != 1.0: bad = "the page stayed hidden"
		elif s.quest_list.find_children("Next", "Label", true, false).size() != 1: bad = "more than one is next"
	if OS.has_environment("SHOT"): await _shot("journal")
	ui.close_journal()
	j.free()
	return bad

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png(OS.get_environment("SHOT") + "/" + n + ".png")

func test_zz_cleanup() -> String:
	ui.container.book_open = _was_open
	ui.container.craftable_only = _was_only
	Game.set_state(Game.State.MENU)
	Game.world_info = _was_info
	ui.queue_free()
	await _frames(1)
	return ""
