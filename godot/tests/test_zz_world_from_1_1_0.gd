extends RefCounted
## A world made and saved by 1.1.0 itself (tests/worlds/from_1_1_0: seed 4242, day 23, raining), opened with this version. A
## stone hut with a bed, a chest and a furnace beside the village, a Mossling told to stay, the village's people, an echo with
## your things, the Barrow Knight beaten. Everything is there, then and after this version has saved it.

const FROM := "res://tests/worlds/from_1_1_0"
const HUT := Vector3i(130, 49, -98)

var tree: SceneTree
var main: Node
var info := {}
var had := {}                            # its entities.json as 1.1.0 wrote it
var _far := 0

func setup(t: SceneTree) -> void:
	tree = t
	_far = int(Settings.get_value("render_distance"))
	Settings.set_value("render_distance", 6)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	for i in 3: await tree.process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if main.survival != null: main.survival.health = Survival.MAX_HEALTH
		if cond.call(): return true
		await tree.process_frame
	return cond.call()

func _json(path: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string(path))

func _play() -> bool:
	Game.play_world(info)
	return await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120.0)

func _whole() -> String:
	var w: VoxelWorld = main.world
	# the blocks: every chunk 1.1.0 saved
	for f in DirAccess.get_files_at(FROM + "/chunks"):
		var k := f.trim_suffix(".bin").split("_")
		var old := Chunk.new(int(k[0]), int(k[1]))
		var there := WorldSave.new("user://worlds/" + String(info.id) + "/from")
		DirAccess.copy_absolute("%s/chunks/%s" % [FROM, f], there.chunk_path(int(k[0]), int(k[1])))
		if not there.load_chunk(old): return "chunk %s can't be read" % f
		var c: Chunk = w.chunks.get(Vector2i(int(k[0]), int(k[1])))
		if c == null or c.stage != Chunk.Stage.READY: return "chunk %s isn't there" % f
		for i in old.blocks.size():
			if old.blocks[i] != c.blocks[i] or old.meta[i] != c.meta[i]:
				var p := Vector3i(c.cx * 16 + (i & 15), i >> 8, c.cz * 16 + ((i >> 4) & 15))
				# (people walk about: a path may wear, and the rain and the land do what they do. What was built stays)
				if p.x >= HUT.x and p.x < HUT.x + 6 and p.z >= HUT.z and p.z < HUT.z + 6 and p.y >= HUT.y and p.y < HUT.y + 4:
					return "the %s at %s is %s now" % [Data.name_of(old.blocks[i]), p, Data.name_of(c.blocks[i])]
	# what's in the chest
	var e := _diff(had.blocks.chests, JSON.parse_string(JSON.stringify(main.block_entities.save_data().chests)))
	if e != "": return "the chest: " + e
	if main.inventory.count(Blocks.TORCH) != 12: return "you had 12 torches, and have %d" % main.inventory.count(Blocks.TORCH)
	if not main.survival.bed_spawn or Vector3i(main.survival.spawn_point.floor()) != HUT + Vector3i(1, 1, 3): return "you'd wake up at %s" % main.survival.spawn_point
	# who lives there
	var now := {}
	for m in main.mobs.mobs:
		if m is Villager: now[m.vi] = [m.prof, m.village, JSON.stringify(JSON.parse_string(JSON.stringify(m.trades)))]
		if m.type == "mossling" and m.owned: now[m.pet_name] = [m.following, m.bond_xp, m.hp]
	for d: Dictionary in had.mobs:
		if d.get("type") == "villager":          # (an echo is saved as {}: it comes from world.json)
			if not now.has(int(d.vi)): return "the %s of the village is gone" % d.prof
			if now[int(d.vi)] != [d.prof, d.village, JSON.stringify(d.trades)]: return "the %s has other deals: %s" % [d.prof, now[int(d.vi)]]
	if not now.has("Fern"): return "your Mossling is gone"
	if now.Fern[0] or now.Fern[1] < 200.0: return "Fern is another one: %s" % [now.Fern]
	if main.mobs.mobs.filter(func(m) -> bool: return m.type == "echo").size() != 1: return "%d echoes wait" % main.mobs.mobs.filter(func(m) -> bool: return m.type == "echo").size()
	var things := (Game.world_info.echo.slots as Array).filter(func(s) -> bool: return s != null)
	if things.size() != 3: return "your echo has %d of your 3 things" % things.size()
	# what you've done
	if not main.barrows.knights_down.has("-1,0") or not Progression.done("knight"): return "the Knight stands again"
	if not main.towns.old: return "the horn waits for a village to grow, in a world where it worked before"
	return ""

func _diff(a, b) -> String:
	var x := JSON.stringify(a, "", true)
	var y := JSON.stringify(b, "", true)
	return "" if x == y else "was %s, is %s" % [x.left(300), y.left(300)]

func test_a_opens() -> String:
	info = _json(FROM + "/world.json")
	had = _json(FROM + "/entities.json")
	info.id = "w_from_1_1_0_%d" % (randi() % 100000)
	var dir := "user://worlds/" + String(info.id)
	DirAccess.make_dir_recursive_absolute(dir + "/chunks")
	for f in ["player.json", "entities.json", "journal.json", "waypoints.json"]: DirAccess.copy_absolute(FROM + "/" + f, dir + "/" + f)
	for f in DirAccess.get_files_at(FROM + "/chunks"): DirAccess.copy_absolute(FROM + "/chunks/" + f, dir + "/chunks/" + f)
	if not await _play(): return "it doesn't open"
	if main.day != 23: return "it's day %d" % main.day
	if main.weather.storm.stage != Storm.FULL: return "it was raining, and isn't"
	if not await _until(func() -> bool: return main.echo.echo != null, 10.0): return "the echo doesn't come"
	return _whole()

## a while later, saved by this version, twice
func test_b_and_again() -> String:
	if Game.state != Game.State.PLAYING: return "no world"
	for i in 2:
		await _until(func() -> bool: return false, 3.0)
		main.save_game()
		Game.quit_to_menu()
		await _until(func() -> bool: return main.survival == null, 30.0)
		for k in 5: await tree.process_frame
		info = _json("user://worlds/%s/world.json" % info.id)
		if not await _play(): return "it doesn't open again"
		if not await _until(func() -> bool: return main.echo.echo != null, 10.0): return "the echo doesn't come back"
		var e := _whole()
		if e != "": return e
	return ""

func test_zz_cleanup() -> String:
	if Game.state != Game.State.MENU: Game.quit_to_menu()
	for i in 5: await tree.process_frame
	if info.has("id"): Game.delete_world(info.id)
	main.queue_free()
	Settings.set_value("render_distance", _far)
	await tree.process_frame
	return ""
