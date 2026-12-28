extends RefCounted
## The creel: a pack that takes fish and nothing else, and what you land goes into it by itself.
const SlotLogic := preload("res://ui/slot_logic.gd")

func _id(k: String) -> int:
	return int(Data.item_ids[k])

func _open(inv: Inventory, s: Dictionary) -> RefCounted:
	var l := SlotLogic.new()
	l.open("chest", inv, false, {"slots": Inventory.bag_of(s), "satchel": true, "only": Items.info(int(s.id)).only})
	return l

func test_a_creel_takes_only_fish() -> String:
	var inv := Inventory.new()
	inv.slots[0] = Items.mk_stack(_id("CREEL"))
	var l := _open(inv, inv.slots[0])
	if l.data.slots.size() != 9: return "%d slots" % l.data.slots.size()
	for k in ["STICK", "SATCHEL", "OLD_BOOT", "WORM", "CREEL"]:
		inv.slots[9] = Items.mk_stack(_id(k))
		l.cursor = Items.mk_stack(_id(k))
		l.click(SlotLogic.ref("chest", 0), MOUSE_BUTTON_LEFT)
		l.cursor = null
		l.shift_click(SlotLogic.ref("inv", 9))
		if not l.data.slots.all(func(s): return s == null): return "it took a %s" % k
	for k in ["BROOK_TROUT", "FROSTLING", "COOKED_FISH"]:
		inv.slots[9] = Items.mk_stack(_id(k), 3)
		l.shift_click(SlotLogic.ref("inv", 9))
		if inv.slots[9] != null: return "it wouldn't take a %s" % k
	return "" if not l.click(SlotLogic.ref("inv", 0), MOUSE_BUTTON_LEFT) else "the open creel could be lifted"

func test_landed_fish_go_into_the_creel() -> String:
	var inv := Inventory.new()
	var trout := _id("BROOK_TROUT")
	if inv.stow(trout): return "stowed with no creel"
	inv.slots[3] = Items.mk_stack(_id("SATCHEL"))
	if inv.stow(trout): return "a satchel was taken for a creel"
	inv.slots[20] = Items.mk_stack(_id("CREEL"))
	if inv.stow(_id("OLD_BOOT")): return "a boot in the creel"
	var room := 9 * Items.max_stack(trout)
	for i in room:
		if not inv.stow(trout): return "full after %d" % i
	if inv.stow(trout): return "never full"
	inv.slots[20].bag[4].count = 5                       # room in the middle: onto its own kind
	inv.slots[20].bag[1] = null
	if not inv.stow(trout) or inv.slots[20].bag[4].count != 6 or inv.slots[20].bag[1] != null: return "not onto its own kind first"
	return "" if inv.count(trout) == 0 else "fish loose in the pack"

func test_a_creel_keeps_its_fish() -> String:
	var inv := Inventory.new()
	inv.slots[2] = Items.mk_stack(_id("CREEL"))
	for k in ["SUNFIN", "SUNFIN", "REEDPIKE"]: inv.stow(_id(k))
	var got := Inventory.new()
	got.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
	var bag: Array = Inventory.bag_of(got.slots[2])
	return "" if bag.size() == 9 and int(bag[0].count) == 2 and int(bag[1].id) == _id("REEDPIKE") else str(bag)

## a village pays for the fish it likes, a town for any; what's in the creel counts, the loose ones go first
func test_villages_pay_for_fish() -> String:
	var likes := {}
	for i in 40: likes[Villager.fish_deals("v:%d" % i, false)[0][0]] = 1
	if likes.size() != 5 or not Villager.fish_deals("", true).is_empty(): return "they like %s" % likes
	var deals := Villager.fish_deals("v:7", true)
	if str(deals) != str(Villager.fish_deals("v:7", true)) or deals.size() != 2: return str(deals)
	var inv := Inventory.new()
	inv.slots[0] = Items.mk_stack(_id("CREEL"))
	var liked: int = deals[0][0]
	for i in 2: inv.stow(liked)
	if Villager.trade(inv, deals[0])[0]: return "paid for two"
	inv.add(liked, 2)
	if not Villager.trade(inv, deals[0])[0] or inv.count(liked) != 0 or inv.count_all(liked) != 1 or inv.count(_id("AMBER")) != 1: return "loose first, then the creel: %s" % [inv.slots]
	inv.stow(_id("FROSTLING")); inv.stow(_id("STORMBACK")); inv.add(_id("GLASSEYE"), 2)
	if not Villager.trade(inv, deals[1])[0] or inv.count(_id("AMBER")) != 2: return "a town won't buy five of any kind"
	return "" if inv.slots[0].bag.all(func(s): return s == null) and not Villager.can_trade(inv, deals[1]) else "fish left over: %s" % [inv.slots[0]]

func test_mosslings_love_little_fish() -> String:
	for k in ["SANDLING", "SILVER_PERCH", "FROSTLING", "APPLE"]:
		if Burrows.lunch_kind(_id(k), "APPLE") != "favourite" or Mossling.heal_of(_id(k), "APPLE") != Items.food_of(_id(k)) * 4.0: return k
	for k in ["REEDPIKE", "COOKED_FISH", "BREAD"]:
		if Burrows.lunch_kind(_id(k), "APPLE") != "food": return "%s: %s" % [k, Burrows.lunch_kind(_id(k), "APPLE")]
	return ""
