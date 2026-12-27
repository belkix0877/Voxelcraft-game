extends RefCounted
## The Sidearm, the Scattergun and the Repeater are only found: nothing makes them, every one of them turns up somewhere, and all
## that goes with them can still be made. Whoever has one from before keeps it.

const Journal := preload("res://world/journal.gd")
const FOUND := ["SIDEARM", "SCATTERGUN", "REPEATER"]

func _id(k: String) -> int: return int(Data.item_ids[k])

func _made(id: int) -> bool:
	return Data.recipes.any(func(r): return int(r.out[0]) == id)

func test_not_made_but_what_they_need_is() -> String:
	for key in FOUND:
		if _made(_id(key)): return "a recipe makes the %s" % key
	var guns: Dictionary = Data.tables.guns
	for key in guns:
		if not _made(_id(String(guns[key].ammo))): return "nothing makes %s's %s" % [key, guns[key].ammo]
		if not key in FOUND and not _made(_id(key)): return "nothing makes the %s, and nobody finds it" % key
	for id in Data.items:
		if Data.items[id].has("attach") and not _made(int(id)): return "nothing makes the %s" % Data.items[id].name
	return ""

## in chests: often enough to come across one, seldom enough to be glad of it
func test_in_chests() -> String:
	var where := {}
	for key in FOUND: where[key] = {}
	for table in [3, 4, 5, 7, 8]:
		var n := {}
		for i in 4000:
			var here := {}
			for e in StructureLoot.roll_loot(table, i * 7, 30, i * 13, 4242): here[int(e[0])] = int(e[1])
			for key in FOUND:
				if here.has(_id(key)):
					n[key] = int(n.get(key, 0)) + 1
					if here[_id(key)] != 1: return "%d of the %s in one place" % [here[_id(key)], key]
		for key in n:
			var share := float(n[key]) / 4000.0
			if share < 0.04 or share > 0.45: return "table %d: %s in %.0f%% of its chests" % [table, key, share * 100.0]
			where[key][table] = share
	for key in FOUND:
		if where[key].is_empty(): return "no chest holds a %s" % key
	return ""

## what the great ones leave: always, so nobody depends on luck
func test_from_bosses() -> String:
	for e in [["knight", "SCATTERGUN"], ["tyrant", "REPEATER"]]:
		if not MobManager.drop_table(e[0]).any(func(d): return d[0] == _id(e[1]) and d[1] == 1 and d[2] == 1 and d[3] == 1.0): return "the %s leaves no %s: %s" % [e[0], e[1], MobManager.drop_table(e[0])]
	return ""

## a pack from before the change: all three come out as they went in, still take their fittings, still load; and the journal's
## page about them is done for whoever has one
func test_old_ones_stay() -> String:
	var inv := Inventory.new()
	inv.load_dict(JSON.parse_string(JSON.stringify({"slots": [{"id": _id("SIDEARM"), "count": 1, "mag": 5, "att": ["scope", "grip"]}, {"id": _id("SCATTERGUN"), "count": 1, "mag": 2}, {"id": _id("REPEATER"), "count": 1}]})))
	for i in 3:
		var s = inv.slots[i]
		if s == null or int(s.id) != _id(["SIDEARM", "SCATTERGUN", "REPEATER"][i]): return "slot %d holds %s" % [i, s]
		if not Guns.is_gun(s) or Guns.ammo_id(s) <= 0: return "%s is no gun any more" % s
	if int(inv.slots[0].mag) != 5 or inv.slots[0].att != ["scope", "grip"] or Guns.mag_of(inv.slots[2]) != 30: return "changed: %s" % [inv.slots.slice(0, 3)]
	var grid := []
	grid.resize(9)
	grid[0] = inv.slots[2]
	grid[1] = Items.mk_stack(_id("SUPPRESSOR"))
	if Crafting.match_recipe(grid, 3, "bench").is_empty(): return "a suppressor doesn't fit an old Repeater"
	for ch in Data.tables.quests.chapters:
		for q in ch.quests:
			for t in q.tasks:
				if String(t.get("kind", "")) == "craft" and Journal.refs(t.item).all(func(k): return k in FOUND): return "%s asks you to make what can't be made" % q.id
				if q.id == "oe_sidearm" and Journal.ids_of(t.item) != [_id("SIDEARM"), _id("SCATTERGUN"), _id("REPEATER")]: return "the page about them: %s" % t
	return ""
