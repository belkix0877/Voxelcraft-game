extends SceneTree
# A world carried between two versions. PART=make in one, open (and a day played) in the other, again in either (it is compared
# with how it was left). LAST=the note it is compared with. Works in the shipped programs too: Highloam.exe -s <this file>
var game; var st; var ev; var main; var p; var D; var out := OS.get_environment("OUT")
func upto(f: Callable, s := 90.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: print("TIMEOUT"); return false
		await process_frame
	return true
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); st = root.get_node("Settings"); ev = root.get_node("Events"); D = root.get_node("Data"); st.hold_saves = true
	st.apply_preset("medium"); st.set_value("render_distance", 5); st.set_value("far_terrain", "off"); Engine.physics_ticks_per_second = 30
	var part := OS.get_environment("PART")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame; RenderingServer.render_loop_enabled = false
	ev.on("toast", func(d): print("  toast: ", d.get("text", "")))
	var info: Dictionary = game.create_world("Old home", "4242", "survival", {"difficulty": "normal", "keep_inventory": true}) if part == "make" else game.list_worlds()[0]
	print(part, ": world ", info.name, " gen ", info.gen, " keys ", info.keys())
	game.play_world(info); await upto(func() -> bool: return game.state == game.State.PLAYING); p = main.player
	if part == "make":
		await make(); Engine.time_scale = 0.0; note("made"); main.save_game()
	else:
		Engine.time_scale = 0.0; await near(p.position); note(part)
		compare(OS.get_environment("LAST"), part)
		if part == "open":
			Engine.time_scale = 1.0
			await day(); note("day"); print("-- what one day changed:"); compare("open", "day"); main.save_game()
		else:
			print("terrain beyond: ", await land_hash())
	if part == "make": print("terrain beyond: ", await land_hash())
	if main.get("seasons") != null: print("seasons: ", main.seasons.date(), ", from ", main.seasons.to_dict(), ", lat ", main.seasons.lat)
	else: print("no seasons in this version")
	print("version ", ProjectSettings.get_setting("application/config/version"), " on ", OS.get_name(), ", world file: ", JSON.parse_string(FileAccess.get_file_as_string(game.WORLDS_DIR + "/" + info.id + "/world.json")) if FileAccess.file_exists(game.WORLDS_DIR + "/" + info.id + "/world.json") else DirAccess.get_files_at(game.WORLDS_DIR + "/" + info.id))
	game.quit_to_menu(); await upto(func() -> bool: return game.state == game.State.MENU); for i in 10: await process_frame
	size(); print("DONE ", part); quit()
func near(at: Vector3) -> void: await upto(func() -> bool: return main.world.meshed_around(at, 2).x >= 25, 30)
func put(p3: Vector3i, id: int, meta := 0) -> void:
	main.world.set_block(p3.x, p3.y, p3.z, id, meta); ev.emit_event("block_placed", {"id": id, "pos": p3})
const HOME := Vector3i(8, 100, 8)
func make() -> void:
	main.mobs.spawning = false; main.mobs.clear()
	var y0 := 0
	p.spawn_at(Vector3(8.5, 101, 8.5)); await near(p.position)
	# a floor in the air, so nothing of the land is in the way: 40 x 40 of grass on dirt
	for z in range(-20, 21):
		for x in range(-20, 21): put(HOME + Vector3i(x, -2, z), D.block_ids.STONE); put(HOME + Vector3i(x, -1, z), D.block_ids.GRASS)
	p.spawn_at(Vector3(8.5, 100.05, 8.5)); await near(p.position)
	# every block there is, on stone, three apart
	var n := 0
	for id in range(1, D.blocks.size()):
		var q := HOME + Vector3i(-18 + (n % 12) * 3, 0, 4 + (n / 12) * 2); n += 1
		if D.blocks[id] == null or Blocks.is_liquid(id): continue
		put(q + Vector3i(0, -1, 0), D.block_ids.STONE if not Blocks.replaceable[id] == 1 and Blocks.model[id] != Blocks.M_CROSS else D.block_ids.GRASS); put(q, id)
	# every item there is, in chests; a furnace at work
	var c := Vector3i.ZERO; var k := 27
	for id: int in D.items:
		if k >= 27: k = 0; c = HOME + Vector3i(-18 + chests * 2, 0, -18); chests += 1; put(c, D.block_ids.CHEST)
		var box: Dictionary = main.block_entities.chest_at(c)
		box.slots[k] = {"id": id, "count": mini(3, D.stack_size(id)), "dur": int(D.items[id].get("dur", D.items[id].get("durability", -1)))}; k += 1
	put(HOME + Vector3i(-10, 0, -14), D.block_ids.FURNACE); var f: Dictionary = main.block_entities.furnace_at(HOME + Vector3i(-10, 0, -14))
	f.input = {"id": D.item_ids.get("RAW_IRON", D.block_ids.IRON_ORE), "count": 20, "dur": -1}; f.fuel = {"id": D.item_ids.COAL, "count": 9, "dur": -1}
	# one of every creature that isn't a boss, each in a small stone pen
	n = 0
	for t: String in D.tables.mobs:
		if D.tables.mobs[t] is Dictionary and not D.tables.mobs[t].get("boss", false):
			var o := HOME + Vector3i(-16 + (n % 9) * 4, 0, -10 + (n / 9) * 4); n += 1; put(o + Vector3i(0, 3, 0), D.block_ids.COBBLE)
			for z in range(-1, 2):
				for x in range(-1, 2):
					if x != 0 or z != 0:
						for h in 4: put(o + Vector3i(x, h, z), D.block_ids.COBBLE)
			var m = main.mobs.spawn(t, Vector3(o) + Vector3(0.5, 0.02, 0.5))
			if m == null: print("  no ", t)
	for i in 36: main.inventory.slots[i] = {"id": D.items.keys()[(i * 7) % D.items.size()], "count": 1, "dur": -1}
	main.survival.health = 13.0; main.survival.hunger = 11.0; main.day = 12; main.time_of_day = 0.3
	for i in 30: await process_frame
var chests := 0
var notes := {}
func note(n: String) -> void:
	var w = main.world; var d := {"blocks": {}, "inventory": main.inventory.to_dict(), "vitals": main.survival.to_dict(), "chests": main.block_entities.save_data(), "day": main.day, "time": snappedf(main.time_of_day, 0.001), "mobs": {}, "pos": [snappedf(p.position.x, 0.1), snappedf(p.position.y, 0.1), snappedf(p.position.z, 0.1)]}
	for z in range(-22, 23):
		for x in range(-22, 23):
			for y in range(-3, 6):
				var q := HOME + Vector3i(x, y, z); var id: int = w.get_block(q.x, q.y, q.z)
				if id != 0: d.blocks["%d,%d,%d" % [q.x, q.y, q.z]] = [D.blocks[id].get("name", str(id)) if D.blocks[id] is Dictionary else str(id), w.get_meta_at(q.x, q.y, q.z)]
	for m in main.mobs.mobs:
		if m.alive(): d.mobs[m.type] = int(d.mobs.get(m.type, 0)) + 1
	var s := JSON.stringify(d); notes[n] = JSON.parse_string(s); var fa := FileAccess.open(out + "/" + n + ".json", FileAccess.WRITE); fa.store_string(s); fa.close()
	print(n, ": ", d.blocks.size(), " blocks, ", d.chests.chests.size(), " chests, creatures ", d.mobs.size(), " kinds, day ", d.day, " ", d.time, " health ", d.vitals.get("health"), " hunger ", d.vitals.get("hunger"), " at ", d.pos)
func compare(a: String, b: String) -> void:
	var A = JSON.parse_string(FileAccess.get_file_as_string(out + "/" + a + ".json")); var B = notes[b]; if A == null: print("no note ", a); return
	var diff := {}; var where := {}
	var all := {}; all.merge(A.blocks); all.merge(B.blocks)
	for k in all:
		var x = A.blocks.get(k); var y = B.blocks.get(k)
		if str(x) != str(y): var t := "%s > %s" % [x, y]; diff[t] = int(diff.get(t, 0)) + 1; where[t] = k
	print(a, " -> ", b, ": blocks that differ ", diff)
	for part in ["inventory", "vitals", "chests", "mobs", "day", "time"]:
		var x := str(A[part]); var y := str(B[part])
		print("   ", part, ": ", "same" if x == y else "DIFFERS")
		if x == y: continue
		if not A[part] is Dictionary:
			print("      ", x, " now ", y); continue
		for k in A[part]:
			if str(A[part][k]) != str(B[part].get(k)): print("      ", k, ": ", str(A[part][k]).left(260), "\n        now ", str(B[part].get(k)).left(260))
## the land as it comes from the seed, far from anything built: are old and new land the same, so no seams?
func land_hash():
	var g = main.world.gen; var s := []
	var w = load("res://world/world.gd").new(4242, 3); root.add_child(w); w.render_distance = 2
	for c in [Vector3(1000, 80, 1000), Vector3(-1500, 80, 400), Vector3(122, 80, -106)]:
		var t0 := Time.get_ticks_msec()
		while w.meshed_around(c, 1).x < 9 and Time.get_ticks_msec() - t0 < 40000: w.update(c, 50.0); await process_frame
		var h := 0; var kinds := 0
		for z in range(-16, 17):
			for x in range(-16, 17):
				for y in range(1, 127): h = hash([h, w.get_block(int(c.x) + x, y, int(c.z) + z)])
		s.append(h)
	return str(s)
func size() -> void:
	var dir: String = game.WORLDS_DIR + "/" + game.list_worlds()[0].id; var o := []
	for f in DirAccess.get_files_at(dir): o.append("%s %d" % [f, FileAccess.get_file_as_bytes(dir + "/" + f).size()])
	for d in DirAccess.get_directories_at(dir): o.append("%s: %d files" % [d, DirAccess.get_files_at(dir + "/" + d).size()])
	print("save on disk: ", "; ".join(o))
func press(a: String, on: bool) -> void:
	if on: Input.action_press(a)
	else: Input.action_release(a)
func day() -> void:
	main.survival.health = 20.0; var d0: float = main.day + main.time_of_day; var n := 0; var worst := 0
	main.mobs.spawning = true
	while main.day + main.time_of_day - d0 < 1.0:
		var t := Time.get_ticks_usec(); await physics_frame; worst = maxi(worst, (Time.get_ticks_usec() - t) / 1000); n += 1; main.survival.health = maxf(main.survival.health, 10.0)
		# up and down one line on the free side of the floor
		var goal := Vector3(HOME.x + 19.5, 100, HOME.z + (18.5 if (n / 300) % 2 == 0 else -16.5)); var to: Vector3 = goal - p.position
		p.yaw = atan2(-to.x, -to.z); press("move_forward", Vector2(to.x, to.z).length() > 0.6)
		if p.position.y < 95: p.spawn_at(Vector3(HOME) + Vector3(19.5, 0.1, 0.5))
	press("move_forward", false); print("a day played, worst frame ", worst, " ms; paths worn ", main.trails.spots.size(), ", burnt ", main.scars.spots.size(), ", old walls ", main.overgrowth.to_list().size())
