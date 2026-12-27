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

## whatever main keeps for a world that is no node, and so goes only once nobody points at it any more: two that point at each
## other never do (the hour of Dec 27: the land's care, the paths, the villages and the seasons stayed at every closing)
func _helpers() -> Dictionary:
	var all := {}
	for v: Dictionary in main.get_property_list():
		if not (int(v.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
		var held = main.get(v.name)
		if typeof(held) == TYPE_OBJECT and is_instance_valid(held) and held is RefCounted and not held is Resource and held.get_script() != null: all[String(v.name)] = weakref(held)
	return all

func test_second_world_starts_clean() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	for i in 3: await tree.process_frame
	var before := _names()
	var err := ""
	var info := {}
	var land: WeakRef
	var helpers := {}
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
			helpers = _helpers()
			if not await _to_bed(): err = "couldn't go to bed"
			Game.quit_to_menu()
			for i in 5: await tree.process_frame
			if land.get_ref() != null: err = "the land generator stays in memory after its world closed"
			var stay := helpers.keys().filter(func(n: String) -> bool: return helpers[n].get_ref() != null)
			if helpers.size() < 8 or not stay.is_empty(): err = "of %d helpers these stay in memory after their world closed: %s" % [helpers.size(), stay]
			Game.delete_world(info.id)
			var left := _names()
			for n in before: left.erase(n)
			if not left.is_empty():
				err = "left behind after the world closed: %s" % [left]
	if Game.state == Game.State.PLAYING:
		await _wait(func() -> bool: return false, 3.0)
		if main._sleeping: err += "; you still sleep, so no bed works"
		if main.ui.hud._blackout.color.a > 0.01: err += "; the screen stays dark"
		if main.time_of_day < 0.29 or main.day != 1: err += "; the morning of the world before has come (day %d, %.2f)" % [main.day, main.time_of_day]
		var e2 := await _knight_once()
		if e2 != "": err += ("; " if err != "" else "") + e2
	if Game.state != Game.State.MENU:
		Game.quit_to_menu()
	for i in 5: await tree.process_frame
	Game.delete_world(info.id)
	main.queue_free()
	await tree.process_frame
	return err

## it's night, you lie down, and leave as the screen goes dark
func _to_bed() -> bool:
	main.time_of_day = 0.9
	if not await _wait(func() -> bool: return Game.daylight < 0.3, 5.0): return false
	var p := Vector3i(main.player.position.floor())
	for y in 3: main.world.set_block(p.x + 1, p.y + y, p.z, Blocks.AIR)
	main.world.set_block(p.x + 1, p.y, p.z, Blocks.BED)
	Events.emit_event("sleep_requested", {"pos": p + Vector3i(1, 0, 0)})
	await _wait(func() -> bool: return false, 0.6)
	return main._sleeping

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
