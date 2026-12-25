extends RefCounted
## What the land remembers (paths, burnt ground, old walls) is thousands of numbers. They're kept as one short text each in
## world.json, or every autosave would hitch and the list of worlds take long to open.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_they_come_back_and_stay_short() -> String:
	var list := []
	for i in 3000: list.append_array([i - 40000, 61, i * 3, snappedf(45.6 + i * 0.01, 0.01), 2, 1])
	var saved := WorldSave.pack(list)
	if saved.length() * 4 > JSON.stringify(list, "\t").length(): return "%d letters is hardly shorter" % saved.length()
	var back := WorldSave.unpack(JSON.parse_string(JSON.stringify({"a": saved})).a)
	if back.size() != list.size(): return "%d numbers came back as %d" % [list.size(), back.size()]
	for i in list.size():
		if absf(float(back[i]) - float(list[i])) > 0.001: return "%s came back as %s" % [list[i], back[i]]
	return ""

func test_old_empty_and_damaged_ones() -> String:
	if WorldSave.unpack([1.0, 2.0]) != [1.0, 2.0]: return "a list saved as it was is lost"
	if not WorldSave.unpack(WorldSave.pack([])).is_empty(): return "nothing became something"
	for bad in [null, 7, {}, "", "abc", "12:", "-4:AAAA", "99999999999:AAAA"]:
		if not WorldSave.unpack(bad).is_empty(): return "%s became a list" % str(bad)
	return ""

## opening a world: you stand where you stood, on a path or a slab too, and are lifted only out of what you're inside
func test_you_stand_where_you_stood() -> String:
	var w := VoxelWorld.new(99)
	w.render_distance = 2
	tree.root.add_child(w)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and w.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		w.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame
	var bad := ""
	for y in range(90, 96): w.set_block(8, y, 8, Blocks.AIR)
	for c in [["PATH", 90.94, false], ["PATH", 90.5, true], ["GRASS", 91.0, false], ["GRASS", 90.9, true], ["COBBLE_SLAB", 90.5, false], ["COBBLE_SLAB", 90.2, true]]:
		w.set_block(8, 90, 8, int(Data.block_ids[c[0]]))
		if load("res://main.gd").in_ground(w, Vector3(8.5, c[1], 8.5)) != c[2]: bad = "%s at %s" % [c[0], c[1]]
	w.set_block(8, 90, 8, Blocks.GRASS)
	w.set_block(8, 92, 8, Blocks.STONE)
	if not load("res://main.gd").in_ground(w, Vector3(8.5, 91.0, 8.5)): bad = "a stone at the head"
	w.shutdown()
	w.queue_free()
	return bad
