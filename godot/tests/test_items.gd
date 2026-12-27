extends RefCounted
## Items: inventory, recipes, smelting, tools, mining speed, drops.

func _id(k: String) -> int:
	return int(Data.item_ids[k])

func test_inventory_add_stacks_and_overflows() -> String:
	var inv := Inventory.new()
	if inv.add(Blocks.DIRT, 100) != 0: return "100 dirt should fit"
	if inv.slots[0].count != 64 or inv.slots[1].count != 36: return "stacking %s" % [inv.slots.slice(0, 2)]
	var pick := _id("STICK") + 10  # Wooden Pickaxe (stack 1, has durability)
	inv.add(pick, 2)
	if inv.slots[2].count != 1 or inv.slots[3].count != 1: return "tools must not stack"
	if int(inv.slots[2].get("dur", -1)) != 60: return "tool durability %s" % inv.slots[2]
	var full := Inventory.new()
	if full.add(Blocks.STONE, 64 * 36 + 5) != 5: return "overflow count"
	if full.room(Blocks.STONE) != 0: return "room when full"
	return ""

func test_inventory_take_and_groups() -> String:
	var inv := Inventory.new()
	inv.add(Blocks.PLANKS, 3)
	inv.add(26, 2)  # birch planks
	if inv.count([9, 26, 29]) != 5: return "group count"
	var got := inv.take([9, 26, 29], 4)
	if got.size() != 4 or inv.count([9, 26, 29]) != 1: return "group take %s" % [got]
	return ""

func test_inventory_save_round_trip() -> String:
	var inv := Inventory.new()
	inv.add(_id("COAL"), 10)
	inv.armor[1] = Items.mk_stack(155)  # iron chestplate
	var back := Inventory.new()
	back.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
	if back.count(_id("COAL")) != 10: return "slots lost"
	if back.armor_points() != 6: return "armor lost (%d points)" % back.armor_points()
	return ""

func _grid(w: int, cells: Dictionary) -> Array:
	var g := []
	g.resize(w * w)
	g.fill(null)
	for k in cells:
		g[k] = {"id": cells[k], "count": 1}
	return g

func test_shaped_recipe_anywhere_and_mirrored() -> String:
	# torch: coal over stick, in any column of a 3x3 grid
	var r := Crafting.match_recipe(_grid(3, {2: _id("COAL"), 5: _id("STICK")}), 3)
	if r.is_empty() or r.id != Blocks.TORCH or r.count != 4: return "torch %s" % [r]
	# ember striker ["I.", ".C"] mirrored is [".I", "C."]
	var m := Crafting.match_recipe(_grid(2, {1: _id("IRON"), 2: _id("COAL")}), 2)
	if m.is_empty() or m.id != 168: return "mirrored striker"
	if not Crafting.match_recipe(_grid(2, {0: _id("COAL"), 2: _id("COAL")}), 2).is_empty(): return "nonsense matched"
	# QA: every diagonal works ("iron and coal, corner to corner"), coal first too
	for cells in [{0: _id("COAL"), 3: _id("IRON")}, {1: _id("COAL"), 2: _id("IRON")}]:
		if int(Crafting.match_recipe(_grid(2, cells), 2).get("id", -1)) != 168: return "striker diagonal %s" % [cells]
	return ""

## QA: torches, doors and wall torches need a whole block to stand on or hang from, not a slab or chest
func test_full_cube_support() -> String:
	for id in [Blocks.STONE, Blocks.PLANKS, Blocks.GRASS]:
		if not Blocks.full_cube(id): return "%s should hold a torch" % Blocks.names[id]
	for key in ["COBBLE_SLAB", "CHEST", "BEDROLL", "LANTERN", "FARMLAND", "TORCH", "AIR"]:
		var id := int(Data.block_ids.get(key, 0))
		if Blocks.full_cube(id): return "%s shouldn't hold a torch" % key
	return ""

## QA: aetherite armor (24 points) protects better than diamond (20); no armor lets everything through
func test_armor_tiers() -> String:
	if Survival.armor_factor(0) != 1.0: return "no armor"
	if absf(Survival.armor_factor(20) - 0.2) > 0.001: return "diamond %s" % Survival.armor_factor(20)
	if Survival.armor_factor(24) >= Survival.armor_factor(20) - 0.05: return "aetherite no better than diamond"
	return ""

## QA: held and dropped slabs, chests and bedrolls are 3D models of their shape; the furnace shows its front
func test_block_item_models() -> String:
	for key in ["COBBLE_SLAB", "CHEST", "BEDROLL", "FURNACE", "STONE"]:
		if ItemMesh.is_flat(int(Data.block_ids[key])): return "%s is a flat card" % key
	if not ItemMesh.is_flat(Blocks.TORCH): return "a torch should be its icon"
	var slab := DropManager.block_mesh(int(Data.block_ids.COBBLE_SLAB), 1.0)
	if absf(slab.get_aabb().size.y - 0.5) > 0.01: return "slab model %s tall" % slab.get_aabb().size.y
	if Blocks.face_tile(Blocks.FURNACE, 4, 0) == Blocks.face_tile(Blocks.FURNACE, 0, 0): return "furnace front isn't facing +z"
	return ""

func test_group_and_shapeless_recipes() -> String:
	var t := Crafting.match_recipe(_grid(2, {0: 9, 1: 26, 2: 29, 3: 9}), 2)
	if t.is_empty() or t.id != Blocks.TABLE: return "mixed planks table"
	var p := Crafting.match_recipe(_grid(3, {4: Blocks.LOG}), 3)
	if p.is_empty() or p.id != Blocks.PLANKS or p.count != 4: return "log to planks"
	return ""

func test_table_recipes_need_3x3_and_bench_is_separate() -> String:
	var furnace := {}
	for i in 9:
		if i != 4: furnace[i] = Blocks.COBBLE
	if Crafting.match_recipe(_grid(3, furnace), 3).get("id", 0) != Blocks.FURNACE: return "furnace"
	for r in Crafting.recipes_for(2):
		if r.get("table", false): return "2x2 book lists a table recipe"
		if r.get("bench", false): return "book lists a bench recipe"
	# rounds are a bench recipe: never made at a table
	if not Crafting.match_recipe(_grid(3, {0: _id("IRON"), 1: _id("COAL")}), 3).is_empty(): return "bench recipe at table"
	return ""

func test_consume_and_can_craft() -> String:
	var g := _grid(2, {0: Blocks.LOG})
	g[0].count = 2
	Crafting.consume_grid(g)
	if g[0] == null or g[0].count != 1: return "consume one"
	Crafting.consume_grid(g)
	if g[0] != null: return "consume to empty"
	var inv := Inventory.new()
	inv.add(Blocks.PLANKS, 4)
	var table_recipe: Dictionary = Data.recipes.filter(func(r): return int(r.out[0]) == Blocks.TABLE)[0]
	if not Crafting.can_craft(table_recipe, inv, 2): return "can craft table"
	inv.take(Blocks.PLANKS, 1)
	if Crafting.can_craft(table_recipe, inv, 2): return "3 planks crafted a table"
	return ""

func test_furnace_smelts_with_fuel() -> String:
	var f := Crafting.new_furnace()
	f.input = Items.mk_stack(Blocks.IRON_ORE, 2)
	f.fuel = Items.mk_stack(_id("COAL"), 1)
	for i in 100:
		Crafting.tick_furnace(f, 0.1)    # 10 s: two items at 4 s each
	if f.output == null or f.output.id != _id("IRON") or f.output.count != 2: return "output %s" % [f.output]
	if f.fuel != null: return "coal not used"
	if f.input != null: return "input left"
	# lava bucket fuel leaves the bucket
	var g := Crafting.new_furnace()
	g.input = Items.mk_stack(Blocks.SAND)
	g.fuel = Items.mk_stack(_id("LAVA_BUCKET"))
	Crafting.tick_furnace(g, 0.1)
	if g.fuel == null or g.fuel.id != _id("BUCKET"): return "bucket not returned"
	return ""

func test_tools_and_mining_speed() -> String:
	var hand = null
	var wood_pick := Items.mk_stack(110)
	var iron_pick := Items.mk_stack(118)
	if Items.can_harvest(Blocks.STONE, hand): return "stone by hand harvests"
	if not Items.can_harvest(Blocks.STONE, wood_pick): return "wood pick on stone"
	if Items.can_harvest(Blocks.DIAMOND_ORE, wood_pick): return "wood pick on diamond"
	if not Items.can_harvest(Blocks.DIAMOND_ORE, iron_pick): return "iron pick on diamond"
	if not is_equal_approx(Items.break_time(Blocks.STONE, hand), 1.5 * 5.0): return "stone by hand %f" % Items.break_time(Blocks.STONE, hand)
	if not is_equal_approx(Items.break_time(Blocks.STONE, wood_pick), 1.5 * 1.5 / 2.0): return "stone by wood pick"
	if not is_equal_approx(Items.break_time(Blocks.DIRT, hand), 0.75): return "dirt by hand"
	if Items.break_time(Blocks.BEDROCK, iron_pick) != INF: return "bedrock breakable"
	if Items.break_time(Blocks.TALL_GRASS, hand) != 0.05: return "instant plants"
	return ""

func test_block_drops() -> String:
	if Items.block_drops(Blocks.STONE, 0, 0.5, null) != [[Blocks.COBBLE, 1]]: return "stone drops cobble"
	if Items.block_drops(Blocks.GRASS, 0, 0.5, null) != [[Blocks.DIRT, 1]]: return "grass drops dirt"
	if Items.block_drops(Blocks.LEAVES, 0, 0.01, null) != [[Blocks.OAK_SAPLING, 1]]: return "sapling"
	if Items.block_drops(Blocks.LEAVES, 0, 0.07, null) != [[_id("APPLE"), 1]]: return "apple"
	if not Items.block_drops(Blocks.LEAVES, 0, 0.9, null).is_empty(): return "leaves usually drop nothing"
	if Items.block_drops(Blocks.LEAVES, 0, 0.9, Items.mk_stack(_id("SHEARS"))) != [[Blocks.LEAVES, 1]]: return "shears"
	if Items.block_drops(Blocks.CLAY, 0, 0.5, null) != [[_id("CLAY_BALL"), 4]]: return "clay"
	if Items.block_drops(Blocks.WHEAT, 7, 0.99, null) != [[_id("WHEAT"), 1], [_id("SEEDS"), 3]]: return "ripe wheat"
	if Items.block_drops(Blocks.GLASS, 0, 0.5, null) != []: return "glass shatters"
	# every rule-based drop resolves
	for i in Data.blocks.size():
		var d = Data.blocks[i].get("drop")
		if d is String:
			for r in [0.0, 0.5, 0.99]:
				for pair in Items.block_drops(i, 7, r, null):
					if int(pair[0]) <= 0: return "rule %s gives id 0" % d
	return ""

## 5f: Sort merges the stacks above the hotbar and orders them blocks, tools, armor, food, the rest
func test_inventory_sort() -> String:
	var inv := Inventory.new()
	var bread := int(Data.item_ids.BREAD)
	var stick := int(Data.item_ids.STICK)
	var pick := -1
	for id in Data.items:
		if String(Data.items[id].get("tool", {}).get("type", "")) == "pickaxe":
			pick = int(id)
			break
	inv.slots[0] = Items.mk_stack(stick, 3)                  # the hotbar stays put
	inv.slots[10] = Items.mk_stack(bread, 5)
	inv.slots[12] = Items.mk_stack(Blocks.DIRT, 40)
	inv.slots[20] = Items.mk_stack(pick, 1, 17)
	inv.slots[25] = Items.mk_stack(Blocks.DIRT, 40)
	inv.slots[30] = Items.mk_stack(stick, 7)
	inv.slots[33] = Items.mk_stack(Blocks.STONE, 2)
	if not inv.sort(): return "sort reported no change"
	var got := []
	for i in range(9, 16):
		var s = inv.slots[i]
		got.append("-" if s == null else "%d×%d" % [int(s.id), int(s.count)])
	# blocks by id (dirt merged to 64 + 16), then the pickaxe, then bread, then sticks
	var blocks := [[Blocks.DIRT, 64], [Blocks.DIRT, 16], [Blocks.STONE, 2]]
	blocks.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] > b[1]))
	var want := []
	for b in blocks: want.append("%d×%d" % b)
	want.append_array(["%d×1" % pick, "%d×5" % bread, "%d×7" % stick, "-"])
	if got != want: return "sorted %s, want %s" % [got, want]
	if int(inv.slots[12].get("dur", -1)) != 17: return "the pickaxe lost its wear"
	if int(inv.slots[0].count) != 3 or int(inv.slots[0].id) != stick: return "the hotbar moved"
	if inv.count(Blocks.DIRT) != 80: return "dirt count changed"
	if inv.sort(): return "sorting a sorted inventory reported a change"
	return ""

## 12d: a satchel's contents live in its stack and survive a save; no packs inside packs
func test_satchel_contents_save() -> String:
	var inv := Inventory.new()
	var bag := Items.mk_stack(_id("SATCHEL"))
	bag.bag = [Items.mk_stack(Blocks.COBBLE, 40), null, Items.mk_stack(_id("IRON_SATCHEL")), {"id": _id("SIDEARM"), "count": 1, "mag": 5, "att": ["scope"]}]
	inv.slots[4] = bag
	var back := Inventory.new()
	back.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
	var b = back.slots[4]
	if b == null or not (b.get("bag") is Array): return "satchel lost its bag: %s" % [b]
	if (b.bag as Array).size() != 18: return "satchel has %d slots, expected 18" % (b.bag as Array).size()
	if b.bag[0] == null or int(b.bag[0].count) != 40: return "cobble in the satchel lost"
	if b.bag[2] != null: return "a satchel inside a satchel survived the load"
	if b.bag[3] == null or int(b.bag[3].mag) != 5 or not ("scope" in b.bag[3].att): return "gun in the satchel lost its fields"
	if int(Items.info(_id("IRON_SATCHEL")).bag) != 27: return "iron-bound satchel size"
	return ""

## 12d/12e recipes
func test_satchel_and_mill_recipes() -> String:
	var L := _id("LEATHER")
	var S := _id("STRING")
	var I := _id("IRON")
	var r := Crafting.match_recipe(_grid(3, {0: L, 1: S, 2: L, 3: L, 5: L, 6: L, 7: L, 8: L}), 3)
	if int(r.get("id", -1)) != _id("SATCHEL"): return "satchel recipe %s" % [r]
	r = Crafting.match_recipe(_grid(3, {0: I, 1: L, 2: I, 3: L, 4: S, 5: L, 6: I, 7: L, 8: I}), 3)
	if int(r.get("id", -1)) != _id("IRON_SATCHEL"): return "iron-bound satchel recipe %s" % [r]
	var st := _id("STICK")
	r = Crafting.match_recipe(_grid(3, {0: st, 1: I, 2: st, 3: Blocks.COBBLE, 4: Blocks.COBBLE, 5: Blocks.COBBLE, 6: 26, 7: 9, 8: 29}), 3)
	if int(r.get("id", -1)) != int(Data.block_ids.ORE_MILL): return "ore mill recipe %s" % [r]
	if Crafting.smelt_result(_id("GOLD_DUST")) != _id("GOLD"): return "gold dust smelting"
	return ""
