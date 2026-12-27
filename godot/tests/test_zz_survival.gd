extends RefCounted
## End to end, survival: damage and armor, fall damage, eating, death (items dropped) and respawn,
## a furnace smelting in the world, dropped items being picked up, and a save → reload round trip
## (edited blocks, inventory, vitals, position, furnace contents, drops). Named zz so it runs last.

var tree: SceneTree
var main: Node

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _start(info: Dictionary) -> String:
	var t0 := Time.get_ticks_msec()
	Game.play_world(info)
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	if Game.state != Game.State.PLAYING: return "never reached PLAYING"
	await _frames(60)
	return ""

func _id(k: String) -> int:
	return int(Data.item_ids[k])

func test_survival_and_saves() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Survival test", "777", "survival", {"difficulty": "normal", "keep_inventory": false})
	var err: String = await _start(info)
	if err != "": return err
	var p: Player = main.player
	var sv: Survival = main.survival
	var inv: Inventory = main.inventory
	if sv.health != 20.0 or sv.hunger != 20.0: return "fresh vitals %s/%s" % [sv.health, sv.hunger]

	# armor absorbs 4% per point and wears
	inv.armor[1] = Items.mk_stack(155)   # iron chestplate, 6 points
	Events.emit_event("player_damage", {"amount": 10.0, "cause": "test"})
	if not is_equal_approx(sv.health, 20.0 - 10.0 * (1.0 - 6 * 0.04)): return "armored damage left %.2f health" % sv.health
	if int(inv.armor[1].dur) != 239: return "armor didn't wear"
	sv.health = 20.0
	# on fire: through the armor like everything hot, but it doesn't wear it out second by second
	sv._fire_dmg_t = 0.0
	sv._fire_t = 0.5
	await _frames(4)
	if not is_equal_approx(sv.health, 20.0 - (1.0 - 6 * 0.04)): return "a second on fire in a chestplate left %.2f health" % sv.health
	if int(inv.armor[1].dur) != 239: return "burning wore the armor"
	sv._fire_t = 0.0
	sv.health = 20.0

	# fall damage: floor(fall - 3) from 10 blocks up onto open ground
	var gx := floori(p.position.x) + 2
	var gz := floori(p.position.z) + 2
	var gy: int = main.world.gen.surface_height(gx, gz)
	for dy in range(1, 16):
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				main.world.set_block(gx + dx, gy + dy, gz + dz, Blocks.AIR)
	main.world.set_block(gx, gy, gz, Blocks.STONE)
	p.spawn_at(Vector3(gx + 0.5, gy + 11, gz + 0.5))
	await _frames(120)
	var lost := 20.0 - sv.health
	print("  fell 10 blocks: lost %.1f health" % lost)
	if lost < 6.0 or lost > 7.5: return "fall damage %.1f, expected 7 (from %d)" % [lost, gy + 11]

	# eating
	sv.hunger = 10.0
	inv.slots[0] = Items.mk_stack(_id("BREAD"), 2)
	main.interaction.select(0)
	if not sv.eat(inv.slots[0]) or sv.hunger != 15.0: return "bread gave %s hunger" % sv.hunger
	# QA: eating takes a moment of holding right-click (it used to be instant: a stack in a second)
	sv.hunger = 10.0
	Input.action_press("use")
	await _frames(20)
	if sv.hunger != 10.0: return "ate instantly"
	if main.interaction.eating < 0.0: return "not eating while holding use with bread"
	await _frames(70)
	Input.action_release("use")
	if sv.hunger != 15.0 or inv.count(_id("BREAD")) != 1: return "holding use didn't eat one bread: hunger %s, %d left" % [sv.hunger, inv.count(_id("BREAD"))]
	Input.action_press("use")
	await _frames(30)
	Input.action_release("use")
	await _frames(60)
	if sv.hunger != 15.0: return "letting go early still ate"

	# QA: walking steps up a slab (and from it onto a block), but not a whole block
	var y0: int = gy + 30
	for x in range(gx - 1, gx + 7):
		for y in range(y0, y0 + 5):
			main.world.set_block(x, y, gz, Blocks.STONE if y == y0 else Blocks.AIR)
	main.world.set_block(gx + 2, y0 + 1, gz, int(Data.block_ids.COBBLE_SLAB))
	main.world.set_block(gx + 3, y0 + 1, gz, Blocks.STONE)
	main.world.set_block(gx + 4, y0 + 1, gz, Blocks.STONE)
	main.world.set_block(gx + 4, y0 + 2, gz, Blocks.STONE)
	p.spawn_at(Vector3(gx + 0.5, y0 + 1, gz + 0.5))
	p.pitch = 0.0
	for yaw in [0.0, PI * 0.5, PI, -PI * 0.5]:
		p.yaw = yaw
		if p.look_dir().x > 0.9: break
	await _frames(10)
	Input.action_press("move_forward")
	await _frames(150)
	Input.action_release("move_forward")
	await _frames(10)
	if absf(p.position.y - (y0 + 2)) > 0.05 or p.position.x < gx + 3.2 or p.position.x > gx + 3.8:
		return "step-up: ended at %s, want on the block at x %d, y %d" % [p.position, gx + 3, y0 + 2]
	for x in range(gx - 1, gx + 7):
		for y in range(y0, y0 + 5):
			main.world.set_block(x, y, gz, Blocks.AIR)
	p.spawn_at(Vector3(gx + 0.5, gy + 1, gz + 0.5))
	await _frames(10)

	# a furnace placed in the world smelts by itself
	var fp := Vector3i(gx + 1, gy + 1, gz)
	main.world.set_block(fp.x, fp.y, fp.z, Blocks.FURNACE)
	var f: Dictionary = main.block_entities.furnace_at(fp)
	f.input = Items.mk_stack(Blocks.SAND, 3)
	f.fuel = Items.mk_stack(_id("COAL"), 1)
	await _frames(30)
	if main.world.get_block(fp.x, fp.y, fp.z) != Blocks.FURNACE_LIT: return "burning furnace didn't light up"
	await _frames(240)     # 4 s cooks one
	if f.output == null or int(f.output.id) != Blocks.GLASS: return "furnace output %s" % [f.output]
	# QA: time spent with its chunk unloaded is made up when it's back (two more cooks' worth here)
	var cooked := int(f.output.count)
	f["away"] = 8.4
	await _frames(12)
	if f.output == null or int(f.output.count) < cooked + 2: return "furnace didn't catch up: %s" % [f]

	# a furnace opened while empty: what goes in a moment later still smelts (the screen's dictionary
	# must stay the one that ticks)
	var fp2 := Vector3i(gx - 1, gy + 1, gz)
	main.world.set_block(fp2.x, fp2.y, fp2.z, Blocks.FURNACE)
	var g: Dictionary = main.block_entities.furnace_at(fp2)
	await _frames(30)
	g.input = Items.mk_stack(Blocks.SAND, 1)
	g.fuel = Items.mk_stack(_id("COAL"), 1)
	await _frames(300)
	if g.output == null or int(g.output.id) != Blocks.GLASS: return "a furnace opened empty never smelted: %s" % [g]
	if main.block_entities.furnace_at(fp2) != g: return "the open furnace's entry was replaced"
	main.world.set_block(fp2.x, fp2.y, fp2.z, Blocks.AIR)

	# dropped items are picked up
	inv.clear()
	Events.emit_event("spawn_drop", {"id": Blocks.COBBLE, "count": 5, "pos": p.position + Vector3(0.6, 0.5, 0), "vel": Vector3.ZERO})
	await _frames(90)
	if inv.count(Blocks.COBBLE) != 5: return "dropped cobble not picked up (%d)" % inv.count(Blocks.COBBLE)

	# the ore mill: each crank turns one held ore into two dust, which smelts into an ingot each
	var mill_p := Vector3i(gx + 2, gy, gz)
	main.world.set_block(mill_p.x, mill_p.y, mill_p.z, int(Data.block_ids.ORE_MILL))
	inv.slots[0] = Items.mk_stack(Blocks.IRON_ORE, 3)
	main.interaction.select(0)
	main.interaction._grind(mill_p)
	if inv.count(_id("IRON_DUST")) != 2 or inv.count(Blocks.IRON_ORE) != 2: return "mill: %d dust, %d ore left" % [inv.count(_id("IRON_DUST")), inv.count(Blocks.IRON_ORE)]
	if Crafting.smelt_result(_id("IRON_DUST")) != _id("IRON"): return "iron dust doesn't smelt into iron"
	inv.clear()
	inv.slots[0] = Items.mk_stack(Blocks.COBBLE, 1)
	main.interaction._grind(mill_p)
	if inv.count(Blocks.COBBLE) != 1 or inv.count(_id("IRON_DUST")) != 0: return "the mill ground cobblestone"

	# death drops the inventory; respawn restores the vitals. QA: a bedroll spawn whose bedroll is gone
	# falls back to the world spawn
	sv.bed_spawn = true
	sv.spawn_point = Vector3(gx + 0.5, gy + 1, gz + 0.5)
	if sv.world_spawn == Vector3.ZERO: return "no world spawn kept"
	inv.add(Blocks.PLANKS, 10)
	sv.damage(100.0, "That was too far to fall.", {"raw": true})   # a fall: a fight death leaves a death echo instead
	if Game.state != Game.State.DEAD: return "not dead"
	if not inv.is_empty(): return "items kept on death"
	if main.drops.count() < 2: return "death didn't drop items (%d drops)" % main.drops.count()
	Events.emit_event("respawn_requested", {})
	if Game.state != Game.State.PLAYING or sv.health != 20.0: return "respawn failed"
	if sv.bed_spawn or sv.spawn_point != sv.world_spawn: return "respawned at a missing bedroll %s" % sv.spawn_point
	await _frames(30)

	# save, quit, reload: everything comes back
	var mark := Vector3i(gx - 1, gy + 1, gz - 1)
	main.world.set_block(mark.x, mark.y, mark.z, Blocks.GOLD_ORE)
	inv.clear()
	inv.add(Blocks.TORCH, 7)
	inv.slots[5] = Items.mk_stack(118)   # iron pickaxe
	inv.slots[5].dur = 100
	sv.hunger = 13.0
	p.spawn_at(Vector3(gx + 0.5, gy + 1, gz + 0.5))
	await _frames(10)
	var where := p.position
	var furnace_out := int(f.output.count) if f.output != null else 0
	Game.quit_to_menu()
	await _frames(10)
	err = await _start(info)
	if err != "": return "reload: " + err
	p = main.player
	inv = main.inventory
	sv = main.survival
	if main.world.get_block(mark.x, mark.y, mark.z) != Blocks.GOLD_ORE: return "edited block not saved"
	if inv.count(Blocks.TORCH) != 7: return "inventory not saved"
	if inv.slots[5] == null or int(inv.slots[5].dur) != 100: return "tool durability not saved"
	if sv.hunger != 13.0: return "hunger not saved (%s)" % sv.hunger
	# food: the game itself tells a hungry player, but not on Peaceful, where you don't go hungry
	if not sv.food_hook.is_valid(): return "the journal isn't asked for food"
	var told: Array = []
	var hear := func(d: Dictionary) -> void: told.append(String(d.text))
	Events.on("toast", hear)
	var rules: Dictionary = Game.world_info.rules
	var was_diff = rules.difficulty
	rules.difficulty = "peaceful"
	sv.hunger = 4.0
	await _frames(3)
	var quiet := told.is_empty()
	rules.difficulty = was_diff
	await _frames(3)
	Events.off("toast", hear)
	sv.hunger = 13.0
	if not quiet: return "on Peaceful: %s" % [told]
	if not told.any(func(t: String) -> bool: return t.begins_with("You're about to starve")): return "nothing said before starving: %s" % [told]
	if p.position.distance_to(where) > 1.5: return "position not saved: %s vs %s" % [p.position, where]
	var f2: Dictionary = main.block_entities.furnace_at(fp)
	if f2.output == null or int(f2.output.count) < furnace_out: return "furnace not saved"
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return ""
