extends RefCounted
## Structures and villages (stage 3e): villages are found and laid out the same way every time; the chunks
## of a village come out identical whatever order (and on whatever thread) they are generated, and buildings
## that straddle chunk borders are whole; scattered structures carry loot chests; a structure chest fills
## from its loot table once; trading takes the cost and gives the result (and refuses when you can't
## afford it); the trade screen; villagers spawn in their village, stay near home, face you and trade;
## save/load keeps villagers and their deals.

const SEED := 4242
const DT := 1.0 / 60.0

var tree: SceneTree
var gen: WorldGen
var village: Dictionary
var world: VoxelWorld
var mm: MobManager
var player: Player
var ui
var _saved_info := {}

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	gen = WorldGen.new(SEED)
	village = gen.nearest_village(0, 0, 3000)

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

# ── layout ──
func test_village_found_and_deterministic() -> String:
	if village.is_empty(): return "no village within 3000 blocks of the origin for seed %d" % SEED
	var again := WorldGen.new(SEED).nearest_village(0, 0, 3000)
	if again.is_empty() or int(again.x) != int(village.x) or int(again.z) != int(village.z): return "a second generator found another village"
	if JSON.stringify(again.pieces) != JSON.stringify(village.pieces): return "pieces differ between two generators"
	if JSON.stringify(again.paths) != JSON.stringify(village.paths): return "paths differ"
	var types := {}
	for p in village.pieces:
		types[String(p.type)] = int(types.get(String(p.type), 0)) + 1
	if int(types.get("well", 0)) != 1: return "no well: %s" % [types]
	if int(types.get("house", 0)) + int(types.get("bighouse", 0)) + int(types.get("smithy", 0)) < 3: return "too few houses: %s" % [types]
	var res := gen.structures.residents(village)
	if res.size() < 3: return "only %d residents" % res.size()
	for r in res:
		if not Structures.PROFESSIONS.has(String(r.prof)): return "unknown profession %s" % r.prof
	# footprints never overlap (two blocks apart)
	var ps: Array = village.pieces
	for i in ps.size():
		for j in range(i + 1, ps.size()):
			var a := Rect2i(int(ps[i].x), int(ps[i].z), Structures.foot(ps[i]).x, Structures.foot(ps[i]).y)
			var b := Rect2i(int(ps[j].x), int(ps[j].z), Structures.foot(ps[j]).x, Structures.foot(ps[j]).y)
			if a.intersects(b): return "pieces %d and %d overlap" % [i, j]
	return ""

## the chunks covering a village
func _village_keys(v: Dictionary) -> Array[Vector2i]:
	var keys: Array[Vector2i] = []
	for cz in range((int(v.z) - 56) >> 4, ((int(v.z) + 56) >> 4) + 1):
		for cx in range((int(v.x) - 56) >> 4, ((int(v.x) + 56) >> 4) + 1):
			keys.append(Vector2i(cx, cz))
	return keys

static func _block(chunks: Dictionary, x: int, y: int, z: int) -> int:
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	return -1 if c == null else c.get_block(x & 15, y, z & 15)

static func _meta(chunks: Dictionary, x: int, y: int, z: int) -> int:
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	return -1 if c == null else c.meta[(x & 15) + (z & 15) * 16 + y * 256]

func test_chunks_identical_in_any_order_and_across_borders() -> String:
	if village.is_empty(): return "no village"
	var keys := _village_keys(village)
	# A: one generator, row by row on this thread
	var ga := WorldGen.new(SEED)
	var a := {}
	for k in keys:
		var c := Chunk.new(k.x, k.y)
		ga.generate(c)
		a[k] = c
	# B: a fresh generator, reverse order, on worker threads all at once (exercises the layout cache)
	var gb := WorldGen.new(SEED)
	var list: Array[Chunk] = []
	for i in range(keys.size() - 1, -1, -1):
		list.append(Chunk.new(keys[i].x, keys[i].y))
	var gid := WorkerThreadPool.add_group_task(func(i: int) -> void: gb.generate(list[i]), list.size())
	WorkerThreadPool.wait_for_group_task_completion(gid)
	var b := {}
	for c in list:
		b[Vector2i(c.cx, c.cz)] = c
	for k in keys:
		if (a[k] as Chunk).blocks != (b[k] as Chunk).blocks: return "blocks of chunk %s differ between the two orders" % k
		if (a[k] as Chunk).meta != (b[k] as Chunk).meta: return "meta of chunk %s differs" % k
	# every building is whole, wherever the chunk borders cut it
	var straddling := 0
	var found := {"door": 0, "chest": 0, "lantern": 0, "wheat": 0, "path": 0, "torch": 0}
	for p: Dictionary in village.pieces:
		var type: String = p.type
		var wd: Vector2i = Structures.PIECES[type]
		var fs := Structures.foot(p)
		if (int(p.x) >> 4) != ((int(p.x) + fs.x - 1) >> 4) or (int(p.z) >> 4) != ((int(p.z) + fs.y - 1) >> 4):
			straddling += 1
		var y: int = p.y
		if type in ["house", "bighouse", "smithy"]:
			for corner in [Vector2i(0, 0), Vector2i(wd.x - 1, 0), Vector2i(0, wd.y - 1), Vector2i(wd.x - 1, wd.y - 1)]:
				var q := Structures.rot(p, corner.x, corner.y)
				for k in range(1, 4):
					var id := _block(a, q.x, y + k, q.y)
					if id == Blocks.AIR or id < 0: return "%s %d: corner post missing at %s y %d" % [type, int(p.i), q, y + k]
			var d := Structures.rot(p, wd.x >> 1, 0)
			if _block(a, d.x, y + 1, d.y) != Blocks.DOOR or _block(a, d.x, y + 2, d.y) != Blocks.DOOR:
				return "%s %d: no door at %s" % [type, int(p.i), d]
			if _meta(a, d.x, y + 1, d.y) != int(p.r) or _meta(a, d.x, y + 2, d.y) != (int(p.r) | Blocks.DOOR_TOP):
				return "door meta %d/%d for r %d" % [_meta(a, d.x, y + 1, d.y), _meta(a, d.x, y + 2, d.y), int(p.r)]
			var t := Structures.rot(p, (wd.x >> 1) - 1, -1)
			if _block(a, t.x, y + 2, t.y) == Blocks.TORCH and _meta(a, t.x, y + 2, t.y) == 1 + int(p.r):
				found.torch += 1
			# the wall torch hangs on the front wall: the block it points at is solid
			var dir: Vector2i = Blocks.FACING_DIR[int(p.r)]
			if Blocks.solid[_block(a, t.x + dir.x, y + 2, t.y + dir.y)] != 1: return "door torch of %s %d hangs on nothing" % [type, int(p.i)]
			found.door += 1
	if straddling == 0: return "no building straddles a chunk border (pick another seed for this test)"
	for k in keys:
		var c: Chunk = a[k]
		for i in c.blocks.size():
			match c.blocks[i]:
				Blocks.CHEST:
					if (c.meta[i] >> 2) & 15 != 0: found.chest += 1
				Blocks.WHEAT: found.wheat += 1
				64: found.path += 1
				39: found.lantern += 1
	for key in found:
		if int(found[key]) == 0: return "no %s in the village: %s" % [key, found]
	return ""

func test_scattered_structures_have_loot_chests() -> String:
	var want := {"ruin": Structures.LOOT_RUIN, "tower": Structures.LOOT_RUIN, "dungeon": Structures.LOOT_DUNGEON}
	var seen := {}
	for gz in range(-8, 9):
		for gx in range(-8, 9):
			var st := gen.structures.structure_at(gx, gz)
			if st.is_empty() or not want.has(String(st.type)) or seen.has(String(st.type)):
				continue
			var chunks := {}
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var c := Chunk.new((int(st.x) >> 4) + dx, (int(st.z) >> 4) + dz)
					gen.generate(c)
					chunks[Vector2i(c.cx, c.cz)] = c
			var chests := 0
			for k in chunks:
				var c: Chunk = chunks[k]
				for i in c.blocks.size():
					if c.blocks[i] == Blocks.CHEST and (c.meta[i] >> 2) & 15 == int(want[st.type]):
						chests += 1
			if chests == 0: return "%s at %d,%d has no loot chest" % [st.type, st.x, st.z]
			seen[String(st.type)] = chests
	if seen.size() < 2: return "found only %s near the origin" % [seen]
	return ""

# ── loot ──
func test_item_refs_and_loot_rolls() -> String:
	var pick := StructureLoot.item_ref("tool:pickaxe:3")
	var tool: Dictionary = Data.items.get(pick, {}).get("tool", {})
	if String(tool.get("type", "")) != "pickaxe" or int(tool.get("tier", 0)) != 3: return "tool:pickaxe:3 -> %d" % pick
	var arm: Dictionary = Data.items.get(StructureLoot.item_ref("armor:1:1"), {}).get("armor", {})
	if int(arm.get("mat", -1)) != 1 or int(arm.get("slot", -1)) != 1: return "armor:1:1 wrong"
	if StructureLoot.item_ref("DOOR") != int(Data.item_ids.DOOR): return "DOOR should be the item, not the block"
	if StructureLoot.item_ref("COBBLE") != Blocks.COBBLE: return "COBBLE should be the block"
	for t in range(1, 6):
		var r1 := StructureLoot.roll_loot(t, 10, 20, 30, SEED)
		var r2 := StructureLoot.roll_loot(t, 10, 20, 30, SEED)
		if JSON.stringify(r1) != JSON.stringify(r2): return "table %d rolls differ for the same spot" % t
		var T := StructureLoot.loot_table(t)
		if r1.size() < int(T.rolls[0]) or r1.size() > int(T.rolls[1]): return "table %d rolled %d items" % [t, r1.size()]
	return ""

func _stream(w: VoxelWorld, at: Vector3, r: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000:
		w.update(at, 50.0)
		await tree.process_frame
		var ok := true
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if not w.is_ready_at(floori(at.x) + dx * 16, floori(at.z) + dz * 16):
					ok = false
		if ok:
			return true
	return false

func _ensure_world() -> String:
	if world != null:
		return ""
	if village.is_empty(): return "no village"
	world = VoxelWorld.new(SEED)
	world.render_distance = 4
	tree.root.add_child(world)
	var c := Vector3(int(village.x) + 0.5, 70, int(village.z) + 0.5)
	if not await _stream(world, c, 4): return "the village never loaded"
	player = Player.new()           # not in the tree: a stationary player
	player.position = Vector3(c.x, int(village.h) + 1, c.z + 3.0)
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	return ""

func test_structure_chest_fills_once() -> String:
	var err: String = await _ensure_world()
	if err != "": return err
	var be := BlockEntities.new()
	tree.root.add_child(be)
	be.setup(world)
	var p := Vector3i(int(village.x) + 30, 100, int(village.z) + 30)
	world.set_block(p.x, p.y, p.z, Blocks.CHEST, 1 | (Structures.LOOT_DUNGEON << 2))
	var c := be.chest_at(p)
	var n := 0
	var want := {}
	for e in StructureLoot.roll_loot(Structures.LOOT_DUNGEON, p.x, p.y, p.z, world.world_seed):
		want[int(e[0])] = int(want.get(int(e[0]), 0)) + mini(int(e[1]), Items.max_stack(int(e[0])))
	var got := {}
	for s in c.slots:
		if s != null:
			n += 1
			got[int(s.id)] = int(got.get(int(s.id), 0)) + int(s.count)
	if n == 0: return "the chest didn't fill"
	if JSON.stringify(got) != JSON.stringify(want) and got.size() != want.size(): return "contents %s, table rolled %s" % [got, want]
	if world.get_meta_at(p.x, p.y, p.z) != 1: return "loot bits not cleared (meta %d)" % world.get_meta_at(p.x, p.y, p.z)
	if be.chest_at(p) != c: return "a second open made a new chest"
	# emptied and forgotten, it never refills (the table is gone from its meta)
	be.chests.erase(p)
	for s in be.chest_at(p).slots:
		if s != null: return "the chest filled twice"
	# a plain chest stays empty
	var q := p + Vector3i(2, 0, 0)
	world.set_block(q.x, q.y, q.z, Blocks.CHEST, 2)
	for s in be.chest_at(q).slots:
		if s != null: return "a plain chest got loot"
	world.set_block(p.x, p.y, p.z, Blocks.AIR)
	world.set_block(q.x, q.y, q.z, Blocks.AIR)
	be.queue_free()
	return ""

# ── trading ──
func test_trade_takes_cost_and_refuses() -> String:
	var wheat := int(Data.item_ids.WHEAT)
	var amber := int(Data.item_ids.AMBER)
	var bread := int(Data.item_ids.BREAD)
	var inv := Inventory.new()
	inv.add(wheat, 25)
	var offer := [wheat, 20, amber, 1]
	if not Villager.can_trade(inv, offer): return "can't afford with 25 wheat"
	var r := Villager.trade(inv, offer)
	if not r[0] or r[1] != null: return "trade failed: %s" % [r]
	if inv.count(wheat) != 5 or inv.count(amber) != 1: return "after trade: wheat %d amber %d" % [inv.count(wheat), inv.count(amber)]
	r = Villager.trade(inv, offer)
	if r[0]: return "traded without enough wheat"
	if inv.count(wheat) != 5 or inv.count(amber) != 1: return "a refused trade changed the inventory"
	# a tool comes with its durability
	var pick := StructureLoot.item_ref("tool:pickaxe:3")
	inv.add(amber, 2)
	r = Villager.trade(inv, [amber, 3, pick, 1])
	if not r[0]: return "pickaxe trade failed"
	var got = null
	for s in inv.slots:
		if s != null and int(s.id) == pick: got = s
	if got == null or not got.has("dur"): return "pickaxe without durability: %s" % [got]
	# no room: the rest comes back to be thrown
	var full := Inventory.new()
	full.add(Blocks.STONE, 64 * 35)
	full.add(amber, 64)
	r = Villager.trade(full, [amber, 1, bread, 6])
	if not r[0] or r[1] == null or int(r[1].count) != 6 or int(r[1].id) != bread: return "overflow not returned: %s" % [r]
	if full.count(amber) != 63: return "cost not taken on overflow"
	# deals are fixed per resident, and always include a way to earn amber
	var t1 := StructureLoot.villager_trades("smith", "10:20", 3)
	var t2 := StructureLoot.villager_trades("smith", "10:20", 3)
	if JSON.stringify(t1) != JSON.stringify(t2): return "deals differ for the same resident"
	if t1.size() < 4 or t1.size() > 5: return "%d deals" % t1.size()
	if int(t1[0][2]) != amber: return "first deal doesn't earn amber: %s" % [t1]
	for prof in Structures.PROFESSIONS:
		for t in StructureLoot.villager_trades(prof, "1:2", 0):
			if int(t[0]) <= 0 or int(t[2]) <= 0 or int(t[1]) <= 0 or int(t[3]) <= 0: return "bad deal for %s: %s" % [prof, t]
	return ""

func _goto_playing() -> void:
	if Game.state == Game.State.PLAYING:
		return
	if Game.state != Game.State.MENU:
		Game.set_state(Game.State.MENU)
	Game.set_state(Game.State.LOADING)
	Game.set_state(Game.State.PLAYING)

func test_trade_screen() -> String:
	ui = load("res://ui/ui_root.gd").new()
	tree.root.add_child(ui)
	await _frames(2)
	var drops := []
	var on_drop := func(d: Dictionary) -> void: drops.append(d)
	Events.on("drop_stack", on_drop)
	var wheat := int(Data.item_ids.WHEAT)
	var amber := int(Data.item_ids.AMBER)
	var bread := int(Data.item_ids.BREAD)
	var inv := Inventory.new()
	inv.add(wheat, 40)
	_goto_playing()
	var offers := [[wheat, 20, amber, 1], [amber, 1, bread, 6], [amber, 5, Blocks.GLASS, 10]]
	Events.emit_event("open_container", {"kind": "trade", "inv": inv, "creative": false, "data": {"title": "Farmer · trades", "trades": offers}})
	await _frames(2)
	var c = ui.container
	var out := ""
	if Game.state != Game.State.INVENTORY or not c.is_open: out = "trade screen not open"
	elif c.trades == null or c.trades.rows.size() != 3: out = "offer rows missing"
	elif String(c.window.find_child("Title", true, false).text) != "Farmer · trades": out = "title"
	if out == "":
		var rows: Array = c.trades.rows
		if rows[0].button.disabled or not rows[1].button.disabled: out = "affordability wrong at the start"
		var cost0 = rows[0].cost
		c.press(cost0, MOUSE_BUTTON_LEFT)
		if out == "" and (inv.count(wheat) != 20 or inv.count(amber) != 1): out = "click didn't trade: wheat %d amber %d" % [inv.count(wheat), inv.count(amber)]
		if out == "" and rows[1].button.disabled: out = "deal 2 still greyed after earning amber"
		if out == "" and not rows[2].button.disabled: out = "deal 3 affordable with 1 amber"
		# shift: as many as you can afford
		if out == "" and c.trades.do_trade(0, true) != 1: out = "shift-trade count"
		if out == "" and (inv.count(wheat) != 0 or inv.count(amber) != 2): out = "after shift-trade: wheat %d amber %d" % [inv.count(wheat), inv.count(amber)]
		if out == "" and c.trades.do_trade(2) != 0: out = "traded deal 3 without the amber"
		if out == "" and c.trades.do_trade(1) != 1: out = "bread trade"
		if out == "" and inv.count(bread) != 6: out = "no bread"
		if out == "" and c._tip_for(rows[1].get).is_empty(): out = "no tooltip on the result"
		if out == "" and not drops.is_empty(): out = "dropped with room"
	ui.close_container()
	Events.off("drop_stack", on_drop)
	ui.queue_free()
	ui = null
	Game.set_state(Game.State.MENU)
	return out

# ── villagers ──
func test_villagers_spawn_stay_home_and_trade() -> String:
	var err: String = await _ensure_world()
	if err != "": return err
	mm.clear()
	var vs := VillagerSpawner.new()
	var res := gen.structures.residents(village)
	vs.update(mm)
	var vill: Array = []
	for m in mm.mobs:
		if m is Villager: vill.append(m)
	if vill.size() < maxi(3, res.size() - 1): return "%d villagers for %d houses" % [vill.size(), res.size()]
	vs.update(mm)
	if mm.mobs.size() != vill.size(): return "a second update spawned more (%d)" % mm.mobs.size()
	var start := {}
	for m: Villager in vill:
		if m.village != String(village.id): return "villager from village %s" % m.village
		if m.trades.is_empty(): return "a villager with no deals"
		if JSON.stringify(m.trades) != JSON.stringify(StructureLoot.villager_trades(m.prof, m.village, m.vi)): return "deals not from the resident's house"
		if m.model.model_name != "villager_" + m.prof: return "model %s for a %s" % [m.model.model_name, m.prof]
		start[m] = Vector2(m.body.pos.x, m.body.pos.z).distance_to(m.home)
	# the player well out of the way: they potter about, and drift home if they started far out
	player.position = Vector3(int(village.x) + 0.5, int(village.h) + 30, int(village.z) + 0.5)
	for i in int(40.0 / DT):
		mm.tick(DT)
	for m: Villager in vill:
		if not is_instance_valid(m) or not m.alive(): return "a villager died"
		var d := Vector2(m.body.pos.x, m.body.pos.z).distance_to(m.home)
		if d > maxf(float(start[m]) + 3.0, Villager.HOME_RANGE + 8.0): return "a %s strayed %.1f from home (started %.1f)" % [m.prof, d, start[m]]
		if m.body.blocked_at(m.body.pos): return "a villager is stuck in a block at %s" % m.body.pos
	# the despawner keeps them while their village is near
	mm.spawner.despawn(mm)
	if mm.mobs.size() != vill.size(): return "villagers despawned at their own village"
	# stand right beside one: it stops, turns to you and looks at you
	var v0: Villager = vill[0]
	var at := v0.body.pos + Vector3(1.6, 0, 0.8)
	player.position = at
	for i in int(2.0 / DT):
		mm.tick(DT)
		player.position = at
	var to := player.position - v0.body.pos
	if v0.walking: return "the villager kept walking with you beside it"
	if absf(wrapf(v0.yaw - atan2(to.x, to.z), -PI, PI)) > 0.5: return "the villager isn't facing you"
	if not v0.looking: return "not looking at you"
	# talk: the trade screen data, and it stands still facing you
	var talk := mm.interact(v0, player.position)
	if String(talk.get("kind", "")) != "trade": return "interact gave %s" % [talk]
	if talk.data.villager != v0 or JSON.stringify(talk.data.trades) != JSON.stringify(v0.trades): return "trade data"
	if not v0.trading or v0.walking: return "not trading"
	var pig := mm.spawn("pig", v0.body.pos + Vector3(3, 0, 0))
	if pig != null and not mm.interact(pig, player.position).is_empty(): return "a pig wants to trade"
	if pig != null: mm.remove(pig)
	return ""

func test_villager_save_load() -> String:
	var err: String = await _ensure_world()
	if err != "": return err
	if mm.mobs.is_empty(): return "no villagers to save (the spawn test failed?)"
	var before := []
	for m in mm.mobs:
		var v: Villager = m
		before.append([v.prof, v.village, v.vi, v.home, JSON.stringify(v.trades), v.body.pos])
	var back = JSON.parse_string(JSON.stringify(mm.save_data()))
	if not back is Array or back.size() != before.size(): return "save data didn't survive JSON"
	mm.clear()
	mm.load_data(back)
	if mm.mobs.size() != before.size(): return "loaded %d of %d" % [mm.mobs.size(), before.size()]
	for i in before.size():
		var m = mm.mobs[i]
		if not m is Villager: return "loaded a %s" % m.type
		var v: Villager = m
		var b: Array = before[i]
		if v.prof != b[0] or v.village != b[1] or v.vi != b[2]: return "who they are was lost: %s %s %d" % [v.prof, v.village, v.vi]
		if v.home.distance_to(b[3]) > 0.001: return "home moved"
		if JSON.stringify(v.trades) != b[4]: return "deals changed: %s vs %s" % [JSON.stringify(v.trades), b[4]]
		if v.body.pos.distance_to(b[5]) > 0.001: return "position lost"
		if v.model.model_name != "villager_" + v.prof: return "model not restored"
	# their village is peopled: no second set appears
	var vs := VillagerSpawner.new()
	vs.update(mm)
	if mm.mobs.size() != before.size(): return "the spawner added villagers to a peopled village"
	# and far away, they go
	player.position = Vector3(int(village.x) + 400, 80, int(village.z))
	mm.spawner.despawn(mm)
	if not mm.mobs.is_empty(): return "villagers stayed with the player 400 blocks away"
	return ""

func test_zz_cleanup() -> String:
	if mm != null:
		mm.clear()
		mm.queue_free()
	if world != null:
		world.shutdown()
		world.queue_free()
	if player != null:
		player.free()
	Game.world_info = _saved_info
	return ""
