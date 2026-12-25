extends RefCounted
## The boss chain's first piece (world/progression.gd): the Rift Key needs the Tyrant Heart, the sky quest waits for
## the Tyrant, and the Tyrant's fall crusts the lava around it into basalt, nearest first, open lava only, once.

const R := 34

class FakeMain extends Node:
	var world: VoxelWorld
	var hollows = null

class FakeHollows:
	var down := {}

var tree: SceneTree
var world: VoxelWorld
var pr: Progression
var fake: FakeMain
var c := Vector3i.ZERO
var toasts: Array = []
var _saved_info := {}

func _on_toast(d: Dictionary) -> void:
	toasts.append(String(d.get("text", "")))

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	world = VoxelWorld.new(4244)
	world.render_distance = 4
	tree.root.add_child(world)
	var spawn := world.gen.find_spawn()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(spawn, 50.0)
		await tree.process_frame
		var ok := true
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				if not world.is_ready_at(floori(spawn.x) + dx * 16, floori(spawn.z) + dz * 16):
					ok = false
		if ok:
			break
	c = Vector3i(floori(spawn.x), 0, floori(spawn.z))
	var h := 0
	for z in range(c.z - R, c.z + R + 1):
		for x in range(c.x - R, c.x + R + 1):
			h = maxi(h, Spawner.ground_y(world, x, z))
	c.y = mini(h + 4, Blocks.CH - 12)
	fake = FakeMain.new()
	fake.world = world
	pr = Progression.new()
	pr.setup(fake)
	Events.on("toast", _on_toast)

## a lava sea with a stone floor, the arena's height at c.y + 1, open sky above
func _lava_sea() -> void:
	for z in range(c.z - R, c.z + R + 1):
		for x in range(c.x - R, c.x + R + 1):
			world.set_block(x, c.y - 1, z, Blocks.STONE)
			world.set_block(x, c.y, z, Blocks.LAVA)
			for y in range(c.y + 1, c.y + 8):
				world.set_block(x, y, z, Blocks.AIR)

func test_rift_key_needs_the_tyrant_heart() -> String:
	var heart := int(Data.item_ids.get("TYRANT_HEART", -1))
	var key := int(Data.item_ids.get("RIFT_KEY", -1))
	var found := false
	for r in Data.recipes:
		if int(r.out[0]) != key:
			continue
		found = true
		var ids := []
		for k in r.key: ids.append(int(r.key[k]))
		if not ids.has(heart): return "the Rift Key doesn't need the Tyrant Heart: %s" % [r.key]
		if ids.has(int(Data.item_ids.DIAMOND)): return "the Rift Key still takes a diamond"
	if not found: return "no Rift Key recipe"
	var hearts := MobManager.drop_table("tyrant").filter(func(e): return int(e[0]) == heart and int(e[1]) >= 1)
	if hearts.is_empty(): return "the Tyrant doesn't always drop its heart"
	return ""

## what a boss or an echo leaves says what it's for, and none of it is for the furnace
func test_boss_finds_say_what_they_are_for() -> String:
	for k in ["TYRANT_HEART", "WYRM_SCALE", "BOAR_TUSK", "WARDEN_SCALE", "DROWNED_CORE", "LOST_BREATH", "SECOND_WIND", "BRAMBLE_HORN", "EMBER_EFFIGY", "SURVEYORS_QUILL"]:
		var id := int(Data.item_ids.get(k, -1))
		if String(Items.info(id).get("desc", "")) == "": return "%s says nothing" % k
		if Items.fuel_of(id) > 0.0: return "%s burns in a furnace" % k
	return ""

func test_sky_quest_waits_for_the_tyrant() -> String:
	var q: Dictionary = Data.tables.quests
	for ch in q.chapters:
		for e in ch.get("quests", ch.get("entries", [])):
			if String(e.get("id", "")) == "sk_key":
				if not Array(e.requires).has("dp_tyrant"): return "sk_key doesn't require dp_tyrant"
				if not String(e.text).contains("heart"): return "sk_key's text still says diamond"
				return ""
	return "no sk_key quest found"

func test_tyrant_fall_crusts_the_lava() -> String:
	_lava_sea()
	world.set_block(c.x + 3, c.y + 1, c.z, Blocks.STONE)                  # covered lava stays lava
	var at := Vector3(c.x + 0.5, c.y + 1, c.z + 0.5)
	var n := pr.start_crust(world, at)
	if n < 1000: return "only %d lava blocks found to crust" % n
	# nearest first: after a moment the middle is basalt and the edge still lava
	pr.step_crust(world, 0.8)
	if world.get_block(c.x + 1, c.y, c.z) != Progression.basalt(): return "the middle didn't crust first"
	if world.get_block(c.x + 26, c.y, c.z) != Blocks.LAVA: return "the edge crusted too early"
	for i in 200:
		pr.step_crust(world, 0.05)
	if pr.crusting(): return "the crust never finished"
	if world.get_block(c.x + 26, c.y, c.z) != Progression.basalt(): return "the edge never crusted"
	if world.get_block(c.x + 3, c.y, c.z) != Blocks.LAVA: return "covered lava crusted"
	if world.get_block(c.x + 33, c.y, c.z + 10) != Blocks.LAVA: return "lava past the radius crusted"
	return ""

func test_once_per_world_with_toasts() -> String:
	_lava_sea()
	toasts.clear()
	Game.world_info.erase("progress")
	Events.emit_event("mob_killed", {"type": "tyrant", "pos": Vector3(c.x + 0.5, c.y + 1, c.z + 0.5), "by_player": true})
	if not Progression.done("tyrant"): return "not marked done"
	if not pr.crusting(): return "the crust didn't start"
	if not toasts.any(func(t): return t.contains("Rift Key")): return "no unlock toast: %s" % [toasts]
	for i in 200:
		pr.step_crust(world, 0.05)
	_lava_sea()
	toasts.clear()
	Events.emit_event("mob_killed", {"type": "tyrant", "pos": Vector3(c.x + 0.5, c.y + 1, c.z + 0.5), "by_player": true})
	if pr.crusting() or not toasts.is_empty(): return "a second Tyrant changed the world again"
	Events.emit_event("mob_killed", {"type": "zombie", "pos": Vector3.ZERO, "by_player": true})
	if Progression.progress().has("zombie"): return "a zombie counted as a boss"
	return ""

## the rumour leads to the nearest Hollow you haven't cleared; with none to find, on to the Emberdeep
func test_thornback_points_on() -> String:
	var gen0 := world.gen.gen_version
	world.gen.gen_version = 3
	var hl: Hollows = world.gen.structures.hollows
	var first := hl.nearest(c.x, c.z, Progression.HINT_RANGE)
	var heard := []
	var fn := func(d: Dictionary) -> void: heard.append(d)
	Events.on("barrow_rumour", fn)
	fake.hollows = FakeHollows.new()
	var bad := ""
	pr.hollow_hint(world, Vector3(c))
	if heard.size() != 1 or int(heard[0].rx) != int(first.rx) or int(heard[0].rz) != int(first.rz): bad = "the first rumour: %s" % [heard]
	fake.hollows.down[HollowManager.key_of(first)] = true
	heard.clear()
	if bad == "" and pr.hollow_hint(world, Vector3(c)) and int(heard[0].rx) == int(first.rx) and int(heard[0].rz) == int(first.rz): bad = "sent back to a Hollow already beaten"
	# an older world has none: the next step is named instead
	world.gen.gen_version = 2
	Game.world_info.erase("progress")
	toasts.clear()
	heard.clear()
	Events.emit_event("mob_killed", {"type": "thornback", "pos": Vector3(c), "by_player": true})
	if bad == "" and (not heard.is_empty() or not toasts.any(func(t): return t.contains("Emberdeep"))): bad = "an old world gives no next step: %s" % [toasts]
	pr.clear()
	Events.off("barrow_rumour", fn)
	fake.hollows = null
	world.gen.gen_version = gen0
	return bad

## the Wyrm's fall names what's still about; the last of them to fall, whichever it is, ends the story
func test_the_last_word() -> String:
	var v0 := world.gen_version
	var bad := ""
	for gen in [1, 3]:
		world.gen_version = gen
		Game.world_info.erase("progress")
		Game.world_info["bosses"] = {"knight": true, "thornback": true} if gen == 3 else {"thornback": true}
		toasts.clear()
		Events.emit_event("mob_killed", {"type": "wyrm", "pos": Vector3(c), "by_player": true})
		var next := "Mire Warden" if gen == 3 else "Cinder Tyrant"
		if not toasts.any(func(t): return t.contains(next)): bad = "gen %d: the Wyrm fell and %s" % [gen, toasts]
		if toasts.any(func(t): return t.contains("yours now")): bad = "gen %d: ended too early" % gen
		Game.world_info.bosses["warden"] = gen == 3
		toasts.clear()
		Events.emit_event("mob_killed", {"type": "tyrant", "pos": Vector3(c), "by_player": true})
		if not toasts.any(func(t): return t.contains("yours now")): bad = "gen %d: no last word: %s" % [gen, toasts]
		pr.clear()
	world.gen_version = v0
	Game.world_info.erase("bosses")
	Game.world_info.erase("progress")
	return bad

func test_zz_cleanup() -> String:
	world.shutdown()
	world.queue_free()
	pr.free()
	fake.free()
	Events.off("toast", _on_toast)
	Game.world_info = _saved_info
	return ""
