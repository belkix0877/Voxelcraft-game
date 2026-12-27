extends RefCounted
## What a newcomer is told about food, and when (player/survival.gd, _tell_about_food).

const JournalScript := preload("res://world/journal.gd")

var said: Array = []

func setup(_t: SceneTree) -> void:
	Events.on("toast", _heard)

func _heard(d: Dictionary) -> void:
	said.append(String(d.text))

func _body(hunger: float, health := 20.0) -> Survival:
	said.clear()
	var sv := Survival.new()
	sv.inv = Inventory.new()
	sv.hunger = hunger
	sv.health = health
	return sv

func _tell(sv: Survival, times := 3) -> void:
	for i in times: sv._tell_about_food()

func test_too_hungry_to_heal_once() -> String:
	var sv := _body(17.0)
	_tell(sv)
	if not said.is_empty(): sv.free(); return "unhurt, and yet %s" % [said]
	sv.health = 12.0
	_tell(sv)
	sv.free()
	return "" if said == ["You're too hungry to heal · Pigs, cows and sheep are food"] else "%s" % [said]

func test_half_empty_once_and_starving_each_time() -> String:
	var sv := _body(10.0)
	_tell(sv)
	sv.hunger = 4.0
	_tell(sv)
	sv.hunger = 12.0
	_tell(sv)
	sv.hunger = 9.0
	_tell(sv)
	sv.hunger = 3.0
	_tell(sv)
	sv.free()
	var heads := said.map(func(t: String) -> String: return t.get_slice(" · ", 0))
	return "" if heads == ["You're getting hungry", "You're about to starve", "You're about to starve"] else "%s" % [heads]

func test_it_says_what_you_can_do_now() -> String:
	var sv := _body(4.0)
	sv.food_hook = func() -> bool: return true
	_tell(sv)
	var claim: String = said[0]
	sv.free()
	sv = _body(4.0)
	sv.food_hook = func() -> bool: return true
	sv.inv.add(int(Data.item_ids.BREAD), 1)
	_tell(sv)
	var eat: String = said[0]
	sv.free()
	if not claim.contains("{journal}"): return claim
	return "" if eat.contains("{use} with Bread") else eat

func test_told_is_saved_and_old_worlds_know() -> String:
	var sv := _body(10.0)
	_tell(sv)
	var d: Dictionary = JSON.parse_string(JSON.stringify(sv.to_dict()))
	var fresh := _body(10.0)
	fresh.load_dict(d)
	_tell(fresh)
	var again := said.size()
	d.erase("food_told")
	fresh.load_dict(d)
	_tell(fresh)
	var old := said.size()
	d.food_told = []
	fresh.load_dict(d)
	_tell(fresh)
	var new := said.size()
	sv.free()
	fresh.free()
	return "" if [again, old, new] == [0, 0, 1] else "said %s" % [[again, old, new]]

func test_the_journal_knows_of_waiting_food() -> String:
	var j = JournalScript.new()
	var none: bool = j.food_waiting()
	j.done["fl_table"] = true                # sticks
	var sticks: bool = j.food_waiting()
	j.done["fl_logs"] = true                 # apples
	var apples: bool = j.food_waiting()
	j.claimed["fl_logs"] = true
	var taken: bool = j.food_waiting()
	j.free()
	return "" if [none, sticks, apples, taken] == [false, false, true, false] else "%s" % [[none, sticks, apples, taken]]

func test_zz_cleanup() -> String:
	Events.off("toast", _heard)
	return ""
