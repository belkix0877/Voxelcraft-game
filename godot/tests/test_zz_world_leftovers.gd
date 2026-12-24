extends RefCounted
## Leaving a world takes everything it built with it. The Barrows, the traps and the playtest camera used to stay behind,
## and each world opened after that had one more of them: with two, both woke a Barrow Knight, each threw out the
## other's, and "The doors seal behind you" came again and again (the player's 1.0.10 notes).

var tree: SceneTree
var main: Node

func setup(t: SceneTree) -> void:
	tree = t

func _wait(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if cond.call():
			return true
		await tree.process_frame
	return cond.call()

func _names() -> Array:
	return main.get_children().map(func(n: Node) -> String:
		var sc = n.get_script()
		return (sc.resource_path.get_file() if sc != null else n.get_class()))

func test_second_world_starts_clean() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	for i in 3: await tree.process_frame
	var before := _names()
	var err := ""
	var info := {}
	var land: WeakRef
	for round in 2:
		info = Game.create_world("Leftovers", "4242", "survival", {"difficulty": "normal"})
		Game.play_world(info)
		if not await _wait(func() -> bool: return Game.state == Game.State.PLAYING, 90.0):
			err = "never reached PLAYING"
			break
		main.mobs.spawning = false
		main.mobs.clear()
		if round == 0:
			land = weakref(main.world.gen)
			Game.quit_to_menu()
			for i in 5: await tree.process_frame
			if land.get_ref() != null: err = "the land generator stays in memory after its world closed"
			Game.delete_world(info.id)
			var left := _names()
			for n in before: left.erase(n)
			if not left.is_empty():
				err = "left behind after the world closed: %s" % [left]
	if Game.state == Game.State.PLAYING:
		var e2 := await _knight_once()
		if e2 != "": err += ("; " if err != "" else "") + e2
	if Game.state != Game.State.MENU:
		Game.quit_to_menu()
	for i in 5: await tree.process_frame
	Game.delete_world(info.id)
	main.queue_free()
	await tree.process_frame
	return err

## in the second world the Knight wakes once, and it's the same Knight a few seconds later
func _knight_once() -> String:
	var b: Dictionary = main.world.gen.structures.barrows.barrow_at(floori(-95 / 160.0), floori(66 / 160.0))
	var fl: Dictionary = b.floors[2]
	var ar: Dictionary = fl.rooms[fl.arena]
	main.player.flying = false
	main.player.spawn_at(Vector3(ar.cx + 0.5, fl.y, ar.cz + 0.5) - Vector3(fl.dir.x, 0, fl.dir.y) * 5.0)
	var told := [0]
	var cb := func(d: Dictionary) -> void:
		if String(d.get("text", "")).begins_with("The doors seal"): told[0] += 1
	Events.on("toast", cb)
	var knights := {}
	await _wait(func() -> bool:
		main.survival.health = 20.0
		for m: Mob in main.mobs.mobs:
			if m.type == "knight": knights[m.get_instance_id()] = true
		return false, 12.0)
	Events.off("toast", cb)
	return "" if told[0] == 1 and knights.size() == 1 else "the doors sealed %d times and %d Knights came" % [told[0], knights.size()]
