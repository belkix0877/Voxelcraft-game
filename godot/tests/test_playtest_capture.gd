extends RefCounted
## Playtest builds save a screenshot every 10 s; normal builds (and this test run) never do.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_off_in_normal_builds() -> String:
	if PlaytestCapture.enabled(): return "the playtest feature is on outside a playtest export"
	if not FileAccess.get_file_as_string("res://main.gd").contains("if PlaytestCapture.enabled():"):
		return "main.gd no longer gates the capture on the playtest feature"
	return ""

## "boss test" worlds: every name in the kit is a real item (main.gd hands it out in playtest builds only)
func test_boss_kit() -> String:
	for n in ["Iron Helmet", "Iron Chestplate", "Iron Leggings", "Iron Boots", "Iron Sword", "Iron Pickaxe"]:
		if PlaytestCapture._named(n) <= 0: return "no item called %s" % n
	if not FileAccess.get_file_as_string("res://main.gd").contains("elif PlaytestCapture.enabled():\n\t\t\tPlaytestCapture.boss_kit(self)"):
		return "main.gd hands out the kit outside playtest builds"
	return ""

## the same for "try 1.4" worlds: real items, room for all of them, and a river to pin
func test_try_kit() -> String:
	var inv := Inventory.new()
	for e: Array in PlaytestCapture.TRY_KIT + PlaytestCapture.TOGETHER_KIT:
		var id := PlaytestCapture._named(e[0])
		if id <= 0: return "no item called %s" % e[0]
		if inv.add(id, e[1]) != 0: return "no room for %s" % e[0]
	if not FileAccess.get_file_as_string("res://main.gd").contains("elif PlaytestCapture.enabled():\n\t\t\tPlaytestCapture.boss_kit(self)\n\t\t\tPlaytestCapture.try_kit(self)\n"):
		return "main.gd hands out the kit outside playtest builds"
	var gen := WorldGen.new(4242)
	var at := PlaytestCapture.river_near(gen, 0.5, 0.5)
	if at == Vector2i.MAX or Vector2(at).length() > 80.0: return "in the guide's world the river is at %s" % at
	return ""

func test_names_and_sizes() -> String:
	var f := PlaytestCapture.session_folder("My: World/1", 0)
	if not f.begins_with("user://playtest_shots/1970-01-01_"): return "folder %s" % f
	if f.contains(":") and f.find(":", 6) >= 0: return "a ':' from the world name got into %s" % f
	if not f.ends_with("My_ World_1"): return "world name not made safe: %s" % f
	if PlaytestCapture.session_folder("   ", 0).get_file().ends_with("_") : return "an empty name gives no folder name"
	if PlaytestCapture.shot_name(7) != "shot_0007.jpg": return "shot name %s" % PlaytestCapture.shot_name(7)
	if PlaytestCapture.saved_size(1280, 720) != Vector2i(1280, 720): return "1280x720 was resized"
	if PlaytestCapture.saved_size(3200, 1800) != Vector2i(1600, 900): return "3200x1800 -> %s" % PlaytestCapture.saved_size(3200, 1800)
	return ""

## 50 pictures make two contact sheets (48 on the first), each small enough to send
func test_contact_sheets() -> String:
	var cap := PlaytestCapture.new()
	cap.folder = "user://test_sheets"
	DirAccess.make_dir_recursive_absolute(cap.folder)
	for i in 50:
		var img := Image.create(1280, 720, false, Image.FORMAT_RGB8)
		img.fill(Color.from_hsv(i / 50.0, 0.6, 0.7))
		cap._add_tile(img, i + 1, "19:0%d" % (i % 10))
	cap._save_sheet()
	cap.free()
	var err := ""
	var one := Image.load_from_file("user://test_sheets/sheet_01.jpg")
	var two := Image.load_from_file("user://test_sheets/sheet_02.jpg")
	if one == null or two == null: err = "sheets missing"
	elif one.get_size() != Vector2i(1920, 810): err = "sheet is %s" % one.get_size()
	elif two.get_pixel(120, 80).get_luminance() < 0.2: err = "picture 49 isn't on the second sheet"
	elif two.get_pixel(600, 80).get_luminance() > 0.1: err = "a tile where there's no picture"
	elif FileAccess.get_file_as_bytes("user://test_sheets/sheet_01.jpg").size() > 1500000: err = "too big to send"
	for f in ["sheet_01.jpg", "sheet_02.jpg"]: DirAccess.remove_absolute("user://test_sheets/" + f)
	DirAccess.remove_absolute("user://test_sheets")
	return err

## B on the title screen (playtest builds only) measures every preset and leaves the result beside the screenshots
func test_speed_test_key() -> String:
	if not FileAccess.get_file_as_string("res://main.gd").contains("PlaytestCapture.enabled() and event is InputEventKey"): return "the speed test must be for playtest builds only"
	for pr: String in Bench.SPEED_TEST:
		if not Settings.PRESETS.has(pr.get_slice("+", 0)): return "no preset called %s" % pr
	var b := Bench.speed_test(null)
	var said := b.note != null and b.note.text.contains("Speed test")
	b.free()
	if not Bench.SPEED_FILE.begins_with(PlaytestCapture.ROOT): return "the result isn't beside the screenshots"
	return "" if said else "it doesn't say what it's doing"

class FakeSky:
	var storm := Storm.new()

class FakeGame:
	var world = 1
	var dims = null
	var day := 3
	var weather := FakeSky.new()

## K brings a thunderstorm within four minutes at most, N lets a day go by
func test_the_storm_and_the_day_keys() -> String:
	var m := FakeGame.new()
	PlaytestCapture.storm_comes(m)
	var t := 0
	while m.weather.storm.stage != Storm.FULL and t < 600:
		m.weather.storm.step(1.0)
		t += 1
	if not m.weather.storm.thunder or t > 230: return "no thunderstorm after %d seconds" % t
	PlaytestCapture.day_goes_by(m)
	if m.day != 4: return "it's day %d" % m.day
	m.dims = {"dim": Dims.EMBER}
	PlaytestCapture.day_goes_by(m)
	return "" if m.day == 4 else "a day went by in the Emberdeep"

class FakePet extends FakeGame:
	var mobs := MobManager.new()
	var player := Node3D.new()
	var interaction := FakeHands.new()

class FakeHands:
	var inv := Inventory.new()

## O brings a Mossling of yours that can be sent digging; pressed again it's the same one, not a second
## a guest's game must not turn the host's world, and nobody turns what guests aren't told of
func test_the_keys_with_friends() -> String:
	var info := Game.world_info
	var was := Game.together
	var no := ""
	Game.world_info = {}
	Game.together = false
	if PlaytestCapture.not_with_friends(KEY_Y) != "": no = "alone, Y is refused"
	Game.together = true
	if PlaytestCapture.not_with_friends(KEY_Y) == "" or PlaytestCapture.not_with_friends(KEY_L) == "": no = "the year turns for the host alone"
	if PlaytestCapture.not_with_friends(KEY_H) != "" or PlaytestCapture.not_with_friends(KEY_K) != "": no = "the host can't bring the night or a storm"
	Game.world_info = {"visit": true}
	if PlaytestCapture.not_with_friends(KEY_N) == "": no = "a guest's day goes by"
	if PlaytestCapture.not_with_friends(KEY_U) != "": no = "a guest can't jam their own gun"
	Game.world_info = info
	Game.together = was
	return no

func test_the_mossling_key() -> String:
	var world := VoxelWorld.new(99)
	for z in range(-1, 2):
		for x in range(-1, 2):
			var c := Chunk.new(x, z)
			for i in Blocks.AREA: c.blocks[i + 40 * Blocks.AREA] = Blocks.GRASS
			c.finish_generation()
			c.stage = Chunk.Stage.READY
			world.chunks[Vector2i(x, z)] = c
	var m := FakePet.new()
	m.world = world
	m.mobs.world = world
	m.player.position = Vector3(8.5, 41, 8.5)
	var said := [PlaytestCapture.mossling_comes(m), PlaytestCapture.mossling_comes(m)]
	var pets := m.mobs.mobs.filter(func(x): return x is Mossling and x.owned)
	var ok: bool = pets.size() == 1 and pets[0].bond() == 2 and m.interaction.inv.count(int(Data.item_ids.APPLE)) > 0
	m.mobs.clear()
	m.mobs.free()
	m.player.free()
	world.free()
	return "" if ok else "%d Mosslings of yours; it says %s" % [pets.size(), said]

class FakeLand extends FakeGame:
	var care: Care
	var player := Node3D.new()

## L shows the land cared for, then worn out, then as it is; what you've done to it, and what's saved, stay as they were
func test_the_land_key() -> String:
	var world := VoxelWorld.new(99)
	var m := FakeLand.new()
	m.care = Care.new(world, {"land": [0, 0, 30.0, 30.0, 0]})
	m.care.stop()
	var saved := JSON.stringify(m.care.to_dict())
	var seen := []
	for i in 4:
		PlaytestCapture.land_turns(m)
		seen.append([m.care.at(32, 32), m.care.at(130, 32)])
		if JSON.stringify(m.care.to_dict()) != saved: return "press %d changes what is saved" % (i + 1)
	m.player.free()
	world.free()
	return "" if seen == [[100.0, 100.0], [-100.0, -100.0], [30.0, 0.0], [100.0, 100.0]] else "it shows %s" % [seen]

class FakeHill extends FakePet:
	var beasts = 1

## H at night: six come up the side that falls away, over ground they can walk; however often you press, no more than six at a time
func test_the_hill_at_night_key() -> String:
	var world := VoxelWorld.new(99)
	for z in range(-2, 3):
		for x in range(-2, 3):
			var c := Chunk.new(x, z)
			for cz in 16:
				for cx in 16:         # a ridge along z with you on it: a stair to the east, a cliff to the west
					var wx := x * 16 + cx
					var top := 60 - maxi(0, wx - 8) / 2 if wx >= 6 else 40
					for y in range(38, top): c.blocks[cx + cz * 16 + y * Blocks.AREA] = Blocks.GRASS
			c.finish_generation()
			c.stage = Chunk.Stage.READY
			world.chunks[Vector2i(x, z)] = c
	var m := FakeHill.new()
	m.world = world
	m.mobs.world = world
	m.player.position = Vector3(8.5, 60, 8.5)
	var light := Game.daylight
	Game.daylight = 0.05
	var said := PlaytestCapture.beast_known(m)
	var err := ""
	var foes: Array = m.mobs.mobs.duplicate()
	if foes.size() != 6: err = "%d came; it says %s" % [foes.size(), said]
	for x in foes:
		var d := Vector2(x.body.pos.x - 8.5, x.body.pos.z - 8.5)
		if err == "" and (d.length() < 12.5 or d.length() > 15.5 or d.x < 8.0): err = "one stands at %s from you" % d
		if err == "" and not world.is_solid(floori(x.body.pos.x), floori(x.body.pos.y) - 1, floori(x.body.pos.z)): err = "one hangs in the air at %s" % x.body.pos
	if err == "" and not said.contains("east"): err = "it says %s" % said
	PlaytestCapture.beast_known(m)
	if err == "" and m.mobs.mobs.size() != 6: err = "pressed again there are %d" % m.mobs.mobs.size()
	if err == "":
		m.mobs.remove(foes[0]); m.mobs.remove(foes[1])
		PlaytestCapture.beast_known(m)
		if m.mobs.mobs.size() != 6: err = "two gone and pressed again: %d" % m.mobs.mobs.size()
	m.mobs.clear()
	for y in range(50, 70):                           # a wall across two of the six ways: six come all the same
		for z in range(10, 30): world.set_block(13, y, z, Blocks.STONE)
	m.player.position = Vector3(8.5, 60, 8.5)
	PlaytestCapture.beast_known(m)
	if err == "" and m.mobs.mobs.size() != 6: err = "past a wall there come %d" % m.mobs.mobs.size()
	m.mobs.clear()
	m.player.position = Vector3(5.5, 40, 8.5)         # at the foot of the cliff: only the flat side is a way
	if err == "" and PlaytestCapture.downhill(world, m.player.position).x > 0.5: err = "they'd come down the cliff"
	Game.daylight = light
	m.mobs.clear()
	m.mobs.free()
	m.player.free()
	world.free()
	return err

## what a person writes in the chat and what the players along take it for (debug/afternoon.gd)
func test_wishes_in_the_chat() -> String:
	for c: Array in [["follow me", "follow"], ["Mike, get some wood!", "wood"], ["can you guys mine some stone?", "mine"], ["alex stop", "stay"], ["come here", "follow"], ["let's go", "follow"], ["i got a few guns you guys want one?", "take"], ["ill build the house", "house"], ["build a base here", "house"], ["let's build a hut", "house"],
			["hello", ""], ["can you guys read this?", ""], ["don't follow me", ""], ["that's mine", ""], ["what are you two doing with all of that wood", ""], ["how do I mine", ""]]:
		var w := Afternoon.wish_in(c[0])
		var got: String = "" if w.is_empty() else w[1]
		if got != c[1]: return "'%s' is taken for '%s'" % [c[0], got]
	return ""

## only the last minute of play stays on the disk
func test_old_pictures_go() -> String:
	var cap := PlaytestCapture.new()
	cap.folder = "user://test_minute"
	DirAccess.make_dir_recursive_absolute(cap.folder)
	for i in 200:
		cap._n = i + 1
		for name: String in [PlaytestCapture.shot_name(i + 1), "sheet_%02d.jpg" % (i / 48 + 1)]:
			var f := FileAccess.open(cap.folder + "/" + name, FileAccess.WRITE)
			f.store_string("x")
			f.close()
		cap._sheet_no = i / 48 + 1
		cap._done("line")
	var there := DirAccess.get_files_at(cap.folder)
	for f in there: DirAccess.remove_absolute(cap.folder + "/" + f)
	DirAccess.remove_absolute(cap.folder)
	cap.free()
	var shots := Array(there).filter(func(f: String) -> bool: return f.begins_with("shot_"))
	if shots.size() != 60 or not "shot_0141.jpg" in shots or not "shot_0200.jpg" in shots: return "%d pictures are left" % shots.size()
	if Array(there).filter(func(f: String) -> bool: return f.begins_with("sheet_")) != ["sheet_04.jpg", "sheet_05.jpg"]: return "sheets left: %s" % there
	return "" if "shots.log" in there else "the log is gone"
