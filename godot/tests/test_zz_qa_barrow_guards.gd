extends RefCounted
## Barrow guards you walk away from are parked, not lost (Mike's M1 fun pass): a room you woke and ran from is still
## guarded when you come back, the guards keep their wounds, and parked guards survive saving the world.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func test_parked_guards_saved() -> String:
	var m := BarrowManager.new()
	m.spawned["1,2,0,3"] = true
	m.parked["1,2,0,3"] = [{"type": "zombie", "x": 10.5, "y": 40.0, "z": -3.5, "hp": 7.0, "barrow": "1,2,0,3"}]
	var d: Dictionary = JSON.parse_string(JSON.stringify(m.to_dict()))   # as the world info file stores it
	var m2 := BarrowManager.new()
	m2.load_dict(d)
	var list: Array = m2.parked.get("1,2,0,3", [])
	m.free()
	m2.free()
	if list.size() != 1 or String(list[0].type) != "zombie" or float(list[0].hp) != 7.0: return "parked guards didn't survive save and load: %s" % [list]
	# worlds saved before parking existed load with nobody parked
	var m3 := BarrowManager.new()
	m3.load_dict({"spawned": ["1,2,0,3"]})
	var ok := m3.parked.is_empty() and m3.spawned.size() == 1
	m3.free()
	if not ok: return "an old save didn't load cleanly"
	return ""

func test_walk_off_and_come_back() -> String:
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA barrow guards", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		err = await _run(main)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return err

func _guards(main: Node, key: String) -> Array:
	var out := []
	for m: Mob in main.mobs.mobs:
		if m.barrow == key and m.alive():
			out.append(m)
	return out

## wait (clock time: BarrowManager ticks every 0.4 s) until the room has n guards up
func _wait_guards(main: Node, key: String, n: int) -> Array:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000:
		var g := _guards(main, key)
		if g.size() >= n:
			return g
		await _frames(1)
	return _guards(main, key)

func _run(main: Node) -> String:
	main.mobs.spawning = false
	main.mobs.clear()
	var w: VoxelWorld = main.world
	var bs: Barrows = w.gen.structures.barrows
	var b: Dictionary = bs.barrow_at(floori(-95 / 160.0), floori(66 / 160.0))
	if b.is_empty(): return "seed 4242's Barrow near spawn is gone"
	# floor 1's storeroom always has a guard
	var fl: Dictionary = b.floors[0]
	var ri := -1
	for i in fl.rooms.size():
		if fl.rooms[i].type == Barrows.STORE:
			ri = i
	var room: Dictionary = fl.rooms[ri]
	var key := BarrowManager.room_key(b, 0, ri)
	var want: int = bs.guards(b, 0, ri).size()
	var p: Player = main.player
	p.flying = true
	var inside := Vector3(room.cx + 0.5, fl.y, room.cz + 0.5)
	p.spawn_at(inside)
	var t0 := Time.get_ticks_msec()
	while not w.is_ready_at(int(inside.x), int(inside.z)) and Time.get_ticks_msec() - t0 < 60000:
		await _frames(1)
	var g := await _wait_guards(main, key, want)
	if g.size() != want: return "the storeroom woke %d guards, expected %d" % [g.size(), want]
	var hurt: Mob = g[0]
	hurt.hp = 5.0
	var kind: String = hurt.type
	# walk off: far beyond the despawn distance, then the spawner's despawn pass
	p.spawn_at(Vector3(inside.x + 200.0, w.gen.surface_height(int(inside.x) + 200, int(inside.z)) + 1.0, inside.z))
	await _frames(2)
	main.mobs.spawner.despawn(main.mobs)
	await _frames(2)
	if not _guards(main, key).is_empty(): return "guards still up after walking 200 blocks away"
	var parked: Array = main.barrows.parked.get(key, [])
	if parked.size() != want: return "%d guards parked, expected %d" % [parked.size(), want]
	# the world's info as saved now carries them
	if not main.barrows.to_dict().parked.has(key): return "the parked guards aren't in the saved world info"
	# come back: the room is guarded again, by the same creatures, still hurt
	p.spawn_at(inside)
	g = await _wait_guards(main, key, want)
	if g.size() != want: return "came back to %d guards, expected %d" % [g.size(), want]
	if main.barrows.parked.has(key): return "the room's guards are both up and parked"
	var hps := []
	for m: Mob in g:
		hps.append(m.hp)
		if m.age > 5.0: return "a returning guard kept its old age (it would leave again at once)"
	var found := false
	for m: Mob in g:
		if m.type == kind and absf(m.hp - 5.0) < 0.01:
			found = true
	if not found: return "the hurt %s came back healed: %s" % [kind, hps]
	# killed guards stay dead: nobody parks a dead one
	for m: Mob in g:
		m.hp = 0.0
		m.dead = 0.01
	p.spawn_at(Vector3(inside.x + 200.0, w.gen.surface_height(int(inside.x) + 200, int(inside.z)) + 1.0, inside.z))
	await _frames(2)
	main.mobs.spawner.despawn(main.mobs)
	if main.barrows.parked.has(key): return "dead guards were parked"
	return ""
