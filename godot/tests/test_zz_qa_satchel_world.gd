extends RefCounted
## QA, in a running world: a satchel keeps what's inside it when it's thrown with Q, picked back up,
## dropped on death, and saved and loaded while it lies on the ground.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _id(k: String) -> int:
	return int(Data.item_ids[k])

func _satchel() -> Dictionary:
	var s := Items.mk_stack(_id("SATCHEL"))
	var bag: Array = []
	bag.resize(18)
	bag[0] = Items.mk_stack(_id("DIAMOND"), 7)
	bag[5] = {"id": _id("SIDEARM"), "count": 1, "mag": 4, "att": ["scope"]}
	s.bag = bag
	return s

## "" if the stack is a satchel that still holds the 7 diamonds and the scoped sidearm with 4 rounds
func _intact(s) -> String:
	if s == null or int(s.id) != _id("SATCHEL"): return "no satchel (%s)" % [s]
	if not (s.get("bag") is Array): return "the satchel lost its bag"
	var b: Array = s.bag
	if b[0] == null or int(b[0].id) != _id("DIAMOND") or int(b[0].count) != 7: return "diamonds gone: %s" % [b[0]]
	if b[5] == null or int(b[5].get("mag", -1)) != 4 or not (b[5].get("att", []) as Array).has("scope"): return "sidearm changed: %s" % [b[5]]
	return ""

func _find_satchel(inv: Inventory):
	for s in inv.slots:
		if s != null and int(s.id) == _id("SATCHEL"):
			return s
	return null

func _wait_pickup(inv: Inventory, max_frames: int) -> void:
	for i in max_frames:
		if _find_satchel(inv) != null:
			return
		await _frames(1)

func test_satchel_contents_survive_throw_death_and_save() -> String:
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA satchel test", "3131", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		err = await _run(main)
	if Game.state != Game.State.MENU:
		Game.quit_to_menu()
	await _frames(10)
	if is_instance_valid(main):
		main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return err

func _run(main: Node) -> String:
	var p: Player = main.player
	var inv: Inventory = main.inventory
	var ia = main.interaction
	main.mobs.clear()
	# a closed stone room high up, so the satchel can't roll away
	var b := Vector3i(floori(p.position.x), floori(p.position.y) + 20, floori(p.position.z))
	for x in range(-4, 5):
		for z in range(-4, 5):
			for y in range(-1, 5):
				var wall: bool = y == -1 or y == 4 or absi(x) == 4 or absi(z) == 4
				main.world.set_block(b.x + x, b.y + y, b.z + z, Blocks.STONE if wall else Blocks.AIR)
	main.sim.clear()
	p.spawn_at(Vector3(b.x + 0.5, b.y, b.z + 0.5))
	p.pitch = -1.2   # look at the floor: a throw lands close by
	await _frames(10)
	inv.clear()

	# 1. Q with the whole stack: it flies out, lands, and comes back in when you walk over it
	inv.slots[0] = _satchel()
	ia.select(0)
	ia.drop_held(true)
	if inv.slots[0] != null: return "Q left the satchel in the hand"
	if main.drops.count() != 1: return "Q made %d drops" % main.drops.count()
	await _frames(100)
	await _wait_pickup(inv, 400)
	var e := _intact(_find_satchel(inv))
	if e != "": return "after Q and pickup: " + e

	# 2. a dropped satchel saved and loaded with the world's drops
	var s = _find_satchel(inv)
	inv.slots[inv.slots.find(s)] = null
	Events.emit_event("spawn_drop", {"id": int(s.id), "count": 1, "stack": s, "pos": p.position + Vector3(2.5, 0.5, 0), "vel": Vector3.ZERO, "delay": 999.0})
	await _frames(5)
	var saved = JSON.parse_string(JSON.stringify(main.drops.save_data()))
	var found := false
	for d in saved:
		var st = Inventory._clean(d.get("stack"))
		if st != null and int(st.id) == _id("SATCHEL"):
			found = true
			e = _intact(st)
			if e != "": return "dropped satchel after save and load: " + e
	if not found: return "the dropped satchel wasn't in the saved drops: %s" % [saved]
	main.drops.load_data(saved)
	await _frames(2)

	# 3. death: the satchel drops with its contents and is picked up again after respawning
	inv.clear()
	for d in main.drops.drops:
		d.delay = 999.0          # keep the earlier satchel on the floor out of the way
	inv.slots[3] = _satchel()
	var before: int = main.drops.count()
	main.survival.damage(100.0, "You hit the ground too hard.", {"raw": true})   # a fall: no death echo
	if Game.state != Game.State.DEAD: return "didn't die"
	if not inv.is_empty(): return "items kept on death"
	if main.drops.count() <= before: return "death didn't drop the satchel"
	Events.emit_event("respawn_requested", {})
	await _frames(2)
	# walk over to where the dropped satchel landed (death throws things up to a few blocks away)
	await _frames(90)
	var spot := Vector3(b.x + 0.5, b.y, b.z + 0.5)
	for d in main.drops.drops:
		if int(d.stack.id) == _id("SATCHEL") and d.delay < 100.0:
			spot = d.body.pos
	p.spawn_at(Vector3(spot.x, float(b.y), spot.z))
	await _wait_pickup(inv, 400)
	e = _intact(_find_satchel(inv))
	if e != "": return "after death and pickup: " + e

	# 4. a fight death: the death echo carries the satchel, through a save, and gives it back whole when beaten
	if main.get("echo") == null: return ""   # a build without the death echo
	main.drops.load_data([])
	inv.clear()
	inv.slots[3] = _satchel()
	main.survival.damage(100.0, "A zombie got you.", {"raw": true})
	if Game.state != Game.State.DEAD: return "didn't die in the fight"
	if not Game.world_info.has("echo"): return "a fight death left no echo"
	if not inv.is_empty() or main.drops.count() != 0: return "the echo didn't take everything (%d drops)" % main.drops.count()
	await _frames(2)   # the save after the echo rises
	Game.world_info["echo"] = JSON.parse_string(JSON.stringify(Game.world_info["echo"]))   # as world.json gives it back
	Events.emit_event("respawn_requested", {})
	await _frames(2)
	Events.emit_event("mob_killed", {"type": "echo", "by_player": true, "pos": Vector3(b.x + 0.5, b.y, b.z + 0.5)})
	if Game.world_info.has("echo"): return "the beaten echo is still on record"
	for d in main.drops.drops:
		if int(d.stack.id) == _id("SATCHEL"):
			e = _intact(d.stack)
			return "" if e == "" else "back from the echo: " + e
	return "the beaten echo didn't give the satchel back"
