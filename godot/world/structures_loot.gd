class_name StructureLoot
extends RefCounted
## What structures hold and villagers sell (ported from legacy-web/game/js/03_structures.js rollLoot / villagerTrades
## and the chest opening in 17_game.js): loot tables from assets/data/loot.json, deals from trades.json.
## Main thread only (reads Data). Item references in the tables: "BREAD" (items first, then blocks),
## "tool:pickaxe:3" (the tier-3 pickaxe), "armor:1:0" (armor of material 1 for slot 0).

static var _item_cache := {}
static var _loot := {}
static var _trades := {}


# ───────────────────────── loot (main thread) ─────────────────────────

## an item reference from the data tables -> id: "BREAD", "COBBLE", "tool:pickaxe:3" (the tier-3 pickaxe),
## "armor:1:0" (material 1, slot 0). Items first, then blocks (as the web version's itemRef). 0 if unknown.
static func item_ref(key: String) -> int:
	if _item_cache.has(key):
		return _item_cache[key]
	var id := 0
	var parts := key.split(":")
	if parts.size() == 3 and parts[0] == "tool":
		for k in Data.items:
			var t: Dictionary = Data.items[k].get("tool", {})
			if String(t.get("type", "")) == parts[1] and int(t.get("tier", -1)) == int(parts[2]):
				id = int(k)
				break
	elif parts.size() == 3 and parts[0] == "armor":
		for k in Data.items:
			var a: Dictionary = Data.items[k].get("armor", {})
			if not a.is_empty() and int(a.get("mat", -1)) == int(parts[1]) and int(a.get("slot", -1)) == int(parts[2]):
				id = int(k)
				break
	else:
		id = int(Data.item_ids.get(key, Data.block_ids.get(key, 0)))
	if id == 0:
		push_warning("StructureLoot: unknown item \"%s\" in the data tables" % key)
	_item_cache[key] = id
	return id


## loot table t: {name, rolls: [min, max], items: [[id, min, max, weight], ...], always: [[id, count], ...]}, or {}
static func loot_table(t: int) -> Dictionary:
	if _loot.is_empty():
		var raw: Dictionary = Data.tables.get("loot", {})
		for k in raw:
			var e: Dictionary = raw[k]
			var items := []
			for row: Array in e.get("items", []):
				var id := item_ref(String(row[0]))
				if id > 0:
					items.append([id, int(row[1]), int(row[2]), float(row[3])])
			var rolls: Array = e.get("rolls", [1, 1])
			_loot[int(k)] = {"name": String(e.get("name", "")), "rolls": [int(rolls[0]), int(rolls[1])], "items": items,
				"always": e.get("always", []).map(func(row: Array) -> Array: return [item_ref(String(row[0])), int(row[1])])}
	return _loot.get(t, {})


static func _pos_seed(x: int, y: int, z: int, seed_value: int, salt: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663) ^ (z * 83492791) ^ ((seed_value + salt) * 2654435761)
	h = ((h ^ (h >> 15)) * 2246822519) & 0xFFFFFFFFFFFF
	return h ^ (h >> 13)


## what a structure chest at (x, y, z) holds: [[id, count], ...] (the same every time for that spot)
static func roll_loot(table: int, x: int, y: int, z: int, seed_value: int) -> Array:
	var T := loot_table(table)
	if T.is_empty():
		return []
	var R := Structures._rng(_pos_seed(x, y, z, seed_value, 909))
	var items: Array = T.items
	var total := 0.0
	for it: Array in items:
		total += float(it[3])
	var rolls: Array = T.rolls
	var n := int(rolls[0]) + R.randi_range(0, int(rolls[1]) - int(rolls[0]))
	var out: Array = T.always.duplicate(true)
	for i in n:
		var r := R.randf() * total
		for it: Array in items:
			r -= float(it[3])
			if r <= 0.0:
				out.append([int(it[0]), R.randi_range(int(it[1]), int(it[2]))])
				break
	return out


## a structure chest is opened (or broken) for the first time: if its meta carries a loot table (bits 2-5),
## fill `slots` from it and clear those bits. True if it was filled.
static func fill_from_meta(world: VoxelWorld, p: Vector3i, slots: Array) -> bool:
	if world == null or world.get_block(p.x, p.y, p.z) != Blocks.CHEST:
		return false
	var m := world.get_meta_at(p.x, p.y, p.z)
	var table := (m >> 2) & 15
	if table == 0:
		return false
	var R := Structures._rng(_pos_seed(p.x, p.y, p.z, world.world_seed, 77))
	for e: Array in roll_loot(table, p.x, p.y, p.z, world.world_seed):
		var id: int = e[0]
		var i := R.randi_range(0, slots.size() - 1)
		var tries := 0
		while slots[i] != null and tries < slots.size():
			i = (i + 1) % slots.size()
			tries += 1
		if slots[i] != null:
			break
		slots[i] = Items.mk_stack(id, mini(int(e[1]), Items.max_stack(id)))
	world.set_meta_at(p.x, p.y, p.z, m & 3)
	return true


# ───────────────────────── trades (main thread) ─────────────────────────

## a profession's whole deal list: [[cost id, cost count, result id, result count], ...]
static func trade_list(prof: String) -> Array:
	if _trades.is_empty():
		var raw: Dictionary = Data.tables.get("trades", {})
		for k in raw:
			var list := []
			for row: Array in raw[k]:
				var cid := item_ref(String(row[0]))
				var rid := item_ref(String(row[2]))
				if cid > 0 and rid > 0:
					list.append([cid, int(row[1]), rid, int(row[3])])
			_trades[String(k)] = list
	return _trades.get(prof, _trades.get("farmer", []))


## the handful of deals a villager offers, chosen by where they live (the same for the same resident)
static func villager_trades(prof: String, village_id: String, vi: int, more := 0) -> Array:
	var pool := trade_list(prof).duplicate()
	var R := Structures._rng(("%s:%d:%s" % [village_id, vi, prof]).hash())
	var out := []
	var n := mini(pool.size(), 4 + R.randi_range(0, 1) + more)      # (more: in a village that has grown, world/towns.gd)
	# always at least one way to earn amber
	var amber := int(Data.item_ids.get("AMBER", 148))
	for i in pool.size():
		if int(pool[i][2]) == amber:
			out.append(pool[i])
			pool.remove_at(i)
			break
	while out.size() < n and not pool.is_empty():
		var k := R.randi_range(0, pool.size() - 1)
		out.append(pool[k])
		pool.remove_at(k)
	return out
