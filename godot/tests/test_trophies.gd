extends "res://tests/rival_ground.gd"
## The rivals' trophies (world/trophies.gd, world/trophy_models.gd): what a beaten one leaves, whose each one is, and that
## they are drawn wherever they stand.

func _beaten(id: int, type: String, called: String, day: int) -> Dictionary:
	var r := {"id": id, "type": type, "name": called, "epithet": "the Quick", "traits": ["quick"], "rank": 1, "kills": 1, "x": c.x, "z": c.z, "day": 1, "hp": 1.0, "seen": true}
	if day > 0: r["beaten"] = day
	RivalManager.book().append(r)
	return r

func _put(dx: int, id: int, meta := 0) -> Vector3i:
	var p := Vector3i(c.x + dx, c.y + 1, c.z + 3)
	world.set_block(p.x, p.y, p.z, id, meta)
	return p

func _clear() -> void:
	_reset()
	Game.world_info.erase("trophies")
	for dx in range(-4, 5): _put(dx, 0)

func test_the_models() -> String:
	for type in TrophyModels.KINDS:
		var id := TrophyModels.block_for(type)
		if Blocks.names[id] != type.capitalize() + " Trophy" or int(Data.block_ids[type.to_upper() + "_TROPHY"]) != id: return "%s: block %d is %s" % [type, id, Blocks.names[id]]
		if Blocks.model[id] != Blocks.M_NONE or Blocks.solid[id] != 1 or Blocks.opaque[id] != 0 or int(Data.blocks[id].drop) != id: return "%s: the block" % type
		var box := (TrophyModels.mesh(id, 0.5) as ArrayMesh).get_aabb()
		if box.size.x > 0.501 or box.size.y > 0.501 or absf(box.position.y) > 0.001 or box.size.y < 0.3: return "%s measures %s" % [type, box]
		if ItemMesh.is_flat(id): return "%s is a flat card in the hand" % type
		var pic := TrophyModels.icon(id).get_image()
		var full := 0
		for y in pic.get_height():
			for x in pic.get_width():
				if pic.get_pixel(x, y).a > 0.5: full += 1
		if full < 500: return "%s: its picture has %d dots" % [type, full]
	# each colour of the models is in the atlas where the mesh looks for it
	var img := ItemMesh._atlas()
	var pal: Array = TrophyModels.data().palette
	for i in pal.size():
		var at := Vector2i((TrophyModels.CELL % 16) * 128 + (i % 32) * 4 + 2, (TrophyModels.CELL / 16) * 128 + (i / 32) * 4 + 2)
		if not img.get_pixelv(at).is_equal_approx(Color8(int(pal[i][0]), int(pal[i][1]), int(pal[i][2]))): return "colour %d: run tools/build_atlas_hd.py" % i
	return ""

func test_beating_one_leaves_it() -> String:
	for type in TrophyModels.KINDS:
		_clear()
		rm.out.clear()
		var r := _beaten(1, type, "Old Barley", 0)
		var m := rm.bring(r, _at(0, 0))
		var got := []
		var on := func(d: Dictionary) -> void: got.append(int(d.id))
		Events.on("spawn_drop", on)
		mm.hit(m, 999.0, player.position, false)
		Events.off("spawn_drop", on)
		if got.count(TrophyModels.block_for(type)) != 1: return "%s drops %s" % [type, got]
	return ""

func test_whose_it_is() -> String:
	_clear()
	_beaten(1, "zombie", "Old Barley", 3)
	_beaten(2, "skeleton", "Grim Rattle", 4)
	_beaten(3, "zombie", "Sour Clod", 5)
	_beaten(4, "zombie", "Still About", 0)
	var z := TrophyModels.block_for("zombie")
	var t := rm.trophies
	var a := _put(0, z)
	var b := _put(1, z)
	if t.rival_at(a).get("name") != "Old Barley" or t.rival_at(b).get("name") != "Sour Clod": return "%s" % Trophies.names()
	var none := _put(2, z)
	if not t.rival_at(none).is_empty(): return "a third is %s's" % t.rival_at(none).name
	# taken up and put somewhere else it is the same one's, and turning one changes nothing
	_put(0, 0)
	if Trophies.names().size() != 1: return "what's gone keeps its name: %s" % Trophies.names()
	world.set_meta_at(b.x, b.y, b.z, 2)
	if t.rival_at(b).get("name") != "Sour Clod": return "turned, it's %s" % t.rival_at(b)
	var e := _put(-2, z)
	if t.rival_at(e).get("name") != "Old Barley": return "moved, it's %s" % t.rival_at(e)
	# another world of the same game has the same places
	Game.world_info["dim"] = "sky"
	if not t.rival_at(e).is_empty(): return "it stands in two dimensions"
	Game.world_info.erase("dim")
	# and the world's file brings it back
	Game.world_info = JSON.parse_string(JSON.stringify(Game.world_info))
	if t.rival_at(e).get("name") != "Old Barley": return "saved and read: %s" % t.rival_at(e)
	return ""

func test_nothing_written_unasked() -> String:
	_clear()
	_put(0, TrophyModels.block_for("slime"))
	return "" if not Game.world_info.has("trophies") and not Game.world_info.has("rivals") else "the save got %s" % Game.world_info.keys()

func test_drawn_where_they_stand() -> String:
	_clear()
	var t := rm.trophies
	player.position = _at(0, 0)
	var p := _put(0, TrophyModels.block_for("spider"), 1)
	if not t.nodes.has(p): return "it isn't drawn"
	if absf(angle_difference(t.nodes[p].rotation.y, -PI * 0.5)) > 0.01: return "it faces %s" % t.nodes[p].rotation.y
	# with the land just loaded nobody says a word: it has to be found
	t._drop(p)
	t._looked.clear()
	for i in 100: t._process(0.02)
	if not t.nodes.has(p): return "not found in loaded land"
	# and with all of it looked through, it rests between two half seconds
	t._t = 0.4
	if not t._all_seen: return "it never stops looking"
	t._looked.clear()
	t._process(0.02)
	if not t._looked.is_empty(): return "it looks every frame"
	# far off it's let go, and found again
	player.position += Vector3(300, 0, 0)
	for i in 40: t._process(0.02)
	if t.nodes.has(p): return "drawn from 300 blocks"
	player.position = _at(0, 0)
	for i in 100: t._process(0.02)
	if not t.nodes.has(p): return "gone for good after a walk"
	_put(0, 0)
	return "" if t.nodes.is_empty() else "drawn after it was taken"

func test_it_waits_to_be_fetched() -> String:
	_clear()
	var far := player.position
	var at := Vector3i(c.x, c.y + 1, c.z + 3)
	var dm := DropManager.new()
	tree.root.add_child(dm)
	dm.setup(world, player, Inventory.new())
	player.position = Vector3(at) + Vector3(20, 0, 0)
	var id := TrophyModels.block_for("zombie")
	for what in [id, Blocks.PLANKS]: dm.spawn(Items.mk_stack(what, 1), Vector3(at) + Vector3(0.5, 0.5, 0.5))
	var state := Game.state
	Game.state = Game.State.PLAYING
	for d in dm.drops: d.age = DropManager.LIFETIME + 1.0
	dm._perf__physics_process(0.02)
	var left := dm.drops.map(func(d) -> int: return int(d.stack.id))
	world.set_block(at.x, at.y, at.z, Blocks.LAVA)
	for i in 120: dm._perf__physics_process(0.02)
	var after := dm.drops.map(func(d) -> int: return int(d.stack.id))
	Game.state = state
	world.set_block(at.x, at.y, at.z, 0)
	player.position = far
	dm.clear()
	dm.queue_free()
	if left != [id]: return "after its time: %s" % [left]
	return "" if after == [id] else "the lava had it"

class Hand extends RefCounted:
	var target := {}

func test_reading_its_name() -> String:
	_clear()
	_beaten(1, "slime", "Old Mire", 6)
	var t := rm.trophies
	var p := _put(0, TrophyModels.block_for("slime"))
	var of := HandMain.new()
	of.world = world
	of.player = player
	of.interaction = Hand.new()
	t.main = of
	player.position = Vector3(p) + Vector3(0.5, 0, 3)
	var bad := ""
	t._read()
	if t.tag.visible: bad = "read without looking"
	of.interaction.target = {"pos": p}
	t._read()
	if bad == "" and (not t.tag.visible or t.tag.text != "Old Mire, the Quick\nbeaten on day 6"): bad = "it says %s" % t.tag.text
	Rival.no_tags = true
	t._read()
	if bad == "" and t.tag.visible: bad = "it stays when the interface goes"
	Rival.no_tags = false
	player.position.z += 6.0
	t._read()
	if bad == "" and t.tag.visible: bad = "read from far off"
	t.main = fake
	of.free()
	return bad

class HandMain extends Node:
	var world
	var player
	var interaction

func test_zz_cleanup() -> String:
	_clear()
	await _put_back()
	return ""
