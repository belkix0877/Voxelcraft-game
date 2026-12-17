extends RefCounted
## QA pass on 1.0.6's new features (satchels, gun attachments, reloading). Each test is a bug found by
## scripting the feature; the steps to reproduce are in the comment above it and in DUET-CHAT.txt.
## Tests here FAIL until the bug they describe is fixed.

const Logic := preload("res://ui/slot_logic.gd")

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _id(k: String) -> int:
	return int(Data.item_ids[k])

func _r(k: String, i := 0) -> Dictionary:
	return Logic.ref(k, i)

## a satchel with 10 diamonds in hand (hotbar slot 0), opened the way interaction.open_satchel opens it
func _open_satchel() -> Logic:
	var inv := Inventory.new()
	var sat := Items.mk_stack(_id("SATCHEL"))
	var bag: Array = []
	bag.resize(18)
	bag[0] = Items.mk_stack(_id("DIAMOND"), 10)
	sat.bag = bag
	inv.slots[0] = sat
	var m := Logic.new()
	m.open("chest", inv, false, {"slots": sat.bag, "satchel": true, "title": "Satchel"})
	return m

## every diamond the player owns: inventory, cursor, and inside every satchel
static func _diamonds(m: Logic) -> int:
	var d := int(Data.item_ids["DIAMOND"])
	var n := 0
	var stacks: Array = m.inv.slots.duplicate()
	stacks.append(m.cursor)
	for s in stacks:
		if s == null: continue
		if int(s.id) == d: n += int(s.count)
		if s.get("bag") is Array:
			for b in s.bag:
				if b != null and int(b.id) == d: n += int(b.count)
	return n

## BUG: open a satchel, pick it up out of the hotbar and put it in another slot, then take the items out
## of the satchel window: you keep them AND the satchel still holds them. Placing a stack copies it
## (copy_with = deep duplicate), so the open window is left editing the old, orphaned bag.
func test_satchel_moved_while_open_does_not_duplicate() -> String:
	var m := _open_satchel()
	m.click(_r("inv", 0), Logic.LEFT)          # pick the open satchel up
	m.click(_r("inv", 5), Logic.LEFT)          # put it in another slot
	m.shift_click(_r("chest", 0))              # take the diamonds out of the window
	if _diamonds(m) != 10: return "10 diamonds became %d (left-click move of the open satchel)" % _diamonds(m)
	return ""

## the same with a right-click pickup (half of a stack of 1 = a deep copy of the whole satchel)
func test_satchel_right_picked_while_open_does_not_duplicate() -> String:
	var m := _open_satchel()
	m.click(_r("inv", 0), Logic.RIGHT)
	m.click(_r("inv", 5), Logic.LEFT)
	m.shift_click(_r("chest", 0))
	if _diamonds(m) != 10: return "10 diamonds became %d (right-click move of the open satchel)" % _diamonds(m)
	return ""

## and with a number key: hover the satchel in the hotbar and press 6 (swap_hotbar keeps the reference,
## so this one is expected to pass; it guards the fix)
func test_satchel_swapped_by_number_key_keeps_contents() -> String:
	var m := _open_satchel()
	m.swap_hotbar(_r("inv", 0), 5)
	m.shift_click(_r("chest", 0))
	if _diamonds(m) != 10: return "10 diamonds became %d (number-key swap of the open satchel)" % _diamonds(m)
	return ""

## BUG (small): a gun that was never fired has no "mag" field, which means "full". Fitting an extended
## magazine at the gunsmith bench then makes it full at the bigger size: 6 free rounds on a sidearm,
## 15 on a repeater, without reloading.
func test_extended_mag_on_new_gun_gives_no_free_rounds() -> String:
	for key in ["SIDEARM", "REPEATER"]:
		var gun := Items.mk_stack(_id(key))
		var base := Guns.mag_of(gun)
		var g := []
		g.resize(9)
		g[0] = gun
		g[4] = Items.mk_stack(_id("EXT_MAG") if Data.item_ids.has("EXT_MAG") else _attach_item("mag"))
		var r := Crafting.match_recipe(g, 3, "bench")
		if r.is_empty(): return "extended magazine didn't fit the %s" % key
		var out := Crafting.result_stack(r)
		if Guns.mag_of(out) > base:
			return "%s: fitting an extended magazine loaded %d free rounds (%d → %d)" % [key, Guns.mag_of(out) - base, base, Guns.mag_of(out)]
	return ""

static func _attach_item(k: String) -> int:
	for id in Data.items:
		if String(Data.items[id].get("attach", "")) == k:
			return int(id)
	return 0

## BUG: a reload started on one gun finishes on another gun of the same kind. Weapons only resets the
## reload when the held item's id changes, so with two sidearms in the hotbar: reload the empty one,
## scroll to the other mid-reload, and the second one fills up.
func test_reload_does_not_carry_to_another_gun() -> String:
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA reload test", "2025", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		var w: Weapons = main.weapons
		var inv: Inventory = main.inventory
		main.mobs.clear()
		var a := Items.mk_stack(_id("SIDEARM"))
		a.mag = 0
		var b := Items.mk_stack(_id("SIDEARM"))
		b.mag = 0
		inv.slots[0] = a
		inv.slots[1] = b
		inv.add(_id("ROUNDS"), 40)
		main.interaction.select(0)
		await _frames(2)
		w.start_reload()
		var frames := int(Guns.spec(int(a.id)).reload * 60.0)
		await _frames(frames / 2)
		main.interaction.select(1)
		await _frames(frames + 20)
		if Guns.mag_of(b) != 0:
			err = "a reload started on the gun in slot 1 loaded %d rounds into the gun in slot 2" % Guns.mag_of(b)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return err
