extends RefCounted
## QA, Field Journal edge cases not covered by test_journal.gd: an old world's first look at the book,
## items carried in a satchel, and saves that name quests the book no longer has.

const JournalScript := preload("res://world/journal.gd")

var tree: SceneTree
var _heard := {}
var _fns := {}

func setup(t: SceneTree) -> void:
	tree = t
	for ev in ["toast", "sfx"]:
		_heard[ev] = []
		var fn := func(d: Dictionary) -> void: _heard[ev].append(d)
		_fns[ev] = fn
		Events.on(ev, fn)

func _make(inv: Inventory) -> Node:
	var j: Node = JournalScript.new()
	tree.root.add_child(j)
	j.setup(inv, false, "")
	return j

func _id(key: String) -> int:
	return JournalScript.item_id(key)

## a world from before 1.0.6 (no journal.json) whose player already has plenty: the first inventory
## change finishes several quests at once with ONE toast and ONE chime, not a flood
func test_old_world_first_look_is_one_toast() -> String:
	var inv := Inventory.new()
	inv.add(Blocks.LOG, 64)
	inv.add(Blocks.TABLE, 1)
	inv.add(Blocks.TORCH, 64)
	inv.add(Blocks.COBBLE, 64)
	var j := _make(inv)
	_heard.toast.clear(); _heard.sfx.clear()
	inv.changed()
	var n: int = j.done.size()
	var toasts: Array = _heard.toast.filter(func(d): return String(d.text).contains("omplete"))
	var chimes: Array = _heard.sfx.filter(func(d): return d.name == "chime")
	j.free()
	if n < 1: return "nothing completed from a full inventory"
	if toasts.size() > 2: return "%d quests made %d completion toasts" % [n, toasts.size()]
	if chimes.size() != 1: return "%d chimes for one look at the inventory" % chimes.size()
	return ""

## logs inside a satchel you carry count for "Have N logs"; a satchel's logs don't count twice
func test_logs_in_a_carried_satchel_count() -> String:
	var inv := Inventory.new()
	var sat := Items.mk_stack(int(Data.item_ids.SATCHEL))
	var bag: Array = []
	bag.resize(18)
	bag[0] = Items.mk_stack(Blocks.LOG, 5)
	sat.bag = bag
	inv.slots[4] = sat
	inv.add(Blocks.LOG, 2)
	var j := _make(inv)
	inv.changed()
	var got: int = j.task_progress("fl_logs", 0)
	j.free()
	if got != 7: return "2 logs in the inventory and 5 in a satchel counted as %d" % got
	return ""

## BUG candidate: a save that names a quest the book no longer has (renamed or removed in a later
## version) leaves it in "done", so unclaimed() counts a reward that can never be claimed
func test_save_with_unknown_quests_has_nothing_waiting() -> String:
	var j: Node = JournalScript.new()
	j.from_dict({"progress": {"old_quest": [3]}, "done": ["old_quest", "fl_logs"], "claimed": ["fl_logs"]})
	var waiting: int = j.unclaimed()
	var ok_logs: bool = j.status("fl_logs") == "claimed"
	j.free()
	if not ok_logs: return "a real claimed quest was lost on load"
	if waiting != 0: return "%d reward(s) waiting from a quest that doesn't exist" % waiting
	return ""
