class_name Items
extends RefCounted
## Item rules shared by every system: stacks, tools, mining speed, harvesting and block drops.
## Ported from the web version (02_blocks.js / 08_items.js) so survival plays the same.
##
## A stack is a Dictionary {"id": int, "count": int} plus "dur" (durability left) for items that wear;
## an empty slot is null.

## mining speed per tool tier (0 = hand, 1 wood, 2 stone, 3 iron, 4 diamond, 5 aetherite)
static var TIER_SPEED := PackedFloat32Array([1, 2, 4, 6, 8, 11])

static func mk_stack(id: int, count := 1, dur := -1) -> Dictionary:
	var s := {"id": id, "count": count}
	var info: Dictionary = Data.items.get(id, {})
	if info.has("dur"):
		s.dur = dur if dur >= 0 else int(info.dur)
	return s

static func info(id: int) -> Dictionary:
	return Data.items.get(id, {})

static func max_stack(id: int) -> int:
	return Data.stack_size(id)

## the held stack's tool {"type", "tier"}, or {} for none
static func tool_of(stack) -> Dictionary:
	if stack == null:
		return {}
	return Data.items.get(int(stack.id), {}).get("tool", {})

static func fuel_of(id: int) -> float:
	if Data.is_block(id):
		return float(Data.blocks[id].get("fuel", 0))
	return float(Data.items.get(id, {}).get("fuel", 0))

static func food_of(id: int) -> int:
	return int(Data.items.get(id, {}).get("food", 0))

## does it stay on top of the water when it lies in it? "floats" in blocks.json and items.json says so: wood, plants, cloth, hide
## and food, a trophy, the creel, and what a boss leaves (you fight one of them over a lake). Everything else goes to the bottom
static func floats(id: int) -> bool:
	return bool(Data.blocks[id].get("floats", false)) if Data.is_block(id) else bool(Data.items.get(id, {}).get("floats", false))

static func is_leaves(id: int) -> bool:
	return id == Blocks.LEAVES or id == Blocks.BIRCH_LEAVES or id == Blocks.PINE_LEAVES or id == Blocks.BLOOM_LEAVES

## can the held stack harvest this block (get its drops)?
static func can_harvest(block_id: int, held) -> bool:
	var b: Dictionary = Data.blocks[block_id]
	var tier := int(b.get("tier", 0))
	if tier == 0:
		return true
	var t := tool_of(held)
	return not t.is_empty() and String(t.type) == String(b.get("tool", "")) and int(t.tier) >= tier

## seconds to break a block with the held stack; INF if it can't be broken
static func break_time(block_id: int, held) -> float:
	var hard := Blocks.hardness[block_id]
	if hard < 0.0:
		return INF
	if hard == 0.0:
		return 0.05
	var b: Dictionary = Data.blocks[block_id]
	var t := tool_of(held)
	var speed := 1.0
	if not t.is_empty() and b.get("tool") != null and String(t.type) == String(b.tool):
		speed = 6.0 if t.type == "shears" else TIER_SPEED[int(t.tier)]
	if not t.is_empty() and t.type == "sword" and is_leaves(block_id):
		speed = 2.0
	return hard * (1.5 if can_harvest(block_id, held) else 5.0) / speed

## what breaking a block gives: [[id, count], ...]. r is a random number in [0, 1).
static func block_drops(block_id: int, meta: int, r: float, held) -> Array:
	var t := tool_of(held)
	if not t.is_empty() and t.type == "shears" and (is_leaves(block_id) or block_id == Blocks.TALL_GRASS):
		return [[block_id, 1]]
	var d = Data.blocks[block_id].get("drop", 0)
	if d is String:
		return _rule_drops(String(d).trim_prefix("rule:"), r, meta)
	var id := int(d) if d != null else 0
	return [[id, 1]] if id > 0 else []

static func _item(key: String) -> int:
	return int(Data.item_ids.get(key, 0))

static func _rule_drops(rule: String, r: float, meta: int) -> Array:
	match rule:
		"oak_leaves": return _leaf_drop(Blocks.OAK_SAPLING, r)
		"birch_leaves": return _leaf_drop(Blocks.BIRCH_SAPLING, r)
		"pine_needles": return _leaf_drop(Blocks.PINE_SAPLING, r)
		"tall_grass": return [[_item("SEEDS"), 1]] if r < 0.14 else []
		"burnt_log": return [[meta if meta in [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG] else Blocks.LOG, 1]]
		"dead_bush": return [[_item("STICK"), 1]] if r < 0.5 else []
		"clay": return [[_item("CLAY_BALL"), 4]]
		"wheat_crop":
			if meta >= 7:
				return [[_item("WHEAT"), 1], [_item("SEEDS"), 1 + int(r * 3)]]
			return [[_item("SEEDS"), 1]]
		"wooden_door": return [[_item("DOOR"), 1]]
		"ember_ore": return [[_item("EMBER_SHARD"), 1 + (1 if r < 0.4 else 0)]]
		"sky_crystal": return [[_item("CRYSTAL_SHARD"), 1 + int(r * 3)]]
		"skybloom_leaves":
			if r < 0.08: return [[_item("SKYFRUIT"), 1]]
			if r < 0.12: return [[_item("STICK"), 1]]
			return []
		"aetherite_ore": return [[_item("RAW_AETHER"), 1]]
	push_warning("Items: unknown drop rule " + rule)
	return []

static func _leaf_drop(sapling: int, r: float) -> Array:
	if r < 0.05: return [[sapling, 1]]
	if r < 0.10: return [[_item("APPLE"), 1]]
	if r < 0.15: return [[_item("STICK"), 1]]
	return []

## every id the creative palette and recipe book can show: visible blocks, then items
static func all_ids() -> Array:
	var ids := []
	for i in range(1, Data.blocks.size()):
		if not Data.blocks[i].get("hidden", false):
			ids.append(i)
	var item_list := Data.items.keys()
	item_list.sort()
	ids.append_array(item_list)
	return ids
