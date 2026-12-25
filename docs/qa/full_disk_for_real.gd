extends SceneTree
## 1.1.1 as shipped, on a disk that's really full. PHASE make (1.1.0): a world. full: the whole story. near: a nearly full disk
var main; var game; var data; var SR; var talk := OS.get_environment("TALK"); var out: FileAccess; var toasts := []; var info; var bad := 0; var asks := 0
func say(s: String) -> void: out.store_line(s); out.flush(); print(s)
func check(ok: bool, what: String) -> void:
	if not ok: bad += 1
	say(("  ok    " if ok else "  WRONG ") + what)
func frames(n: int) -> void:
	for i in n:
		if main != null and main.get("survival") != null and main.survival != null: main.survival.health = 20.0; main.survival.hunger = 20.0
		await process_frame
func until(f: Callable, s := 90.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000: return false
		await frames(1)
	return true
func host(what: String) -> void:      # another program does it, and says when it's done
	asks += 1; var f := FileAccess.open(talk + "/ask_%d" % asks, FileAccess.WRITE); f.store_string(what); f.close()
	while not FileAccess.file_exists(talk + "/done_%d" % asks): await process_frame
	say("[%s] free now: %d bytes" % [what, DirAccess.open("user://").get_space_left()])
func dia() -> int: return int(data.item_ids.DIAMOND)
func count(a) -> int:
	var n := 0
	for s in a: if s != null and int(s.id) == dia(): n += int(s.count)
	return n
func dir() -> String: return "user://worlds/" + String(info.id)
func deep(v) -> int:                   # diamonds anywhere in a file
	if v is Dictionary:
		if v.has("id") and v.has("count") and typeof(v.id) in [TYPE_FLOAT, TYPE_INT] and int(v.id) == dia(): return int(v.count)
		var n := 0
		for k in v: n += deep(v[k])
		return n
	if v is Array:
		var n := 0
		for k in v: n += deep(k)
		return n
	return 0
func disk() -> Array:
	return [deep(JSON.parse_string(FileAccess.get_file_as_string(dir() + "/player.json"))), deep(JSON.parse_string(FileAccess.get_file_as_string(dir() + "/entities.json")))]
func files(at := "") -> Dictionary:
	if at == "": at = dir()
	var o := {}
	for f in DirAccess.get_files_at(at): o[at + "/" + f] = FileAccess.get_md5(at + "/" + f)
	for d in DirAccess.get_directories_at(at):
		if d != "map": o.merge(files(at + "/" + d))
	return o
func chest() -> Dictionary: return main.block_entities.chest_at(P + Vector3i(1, 0, 0))
var P := Vector3i.ZERO
func put(id: int) -> void: main.world.set_block(P.x, P.y, P.z, id)
func block() -> int: return main.world.get_block(P.x, P.y, P.z)
func to_chest() -> void:
	main.inventory.slots[20] = null; chest().slots[3] = {"id": dia(), "count": 8}
func to_pack() -> void:
	chest().slots[3] = null; main.inventory.slots[20] = {"id": dia(), "count": 8}
func play(d: Dictionary) -> bool:
	info = d; game.play_world(d); return await until(func() -> bool: return int(game.state) == int(game.State.PLAYING))
func where() -> void:
	var j = JSON.parse_string(FileAccess.get_file_as_string(talk + "/where")); P = Vector3i(j[0], j[1], j[2])
func modal() -> String: return "" if not main.ui.is_modal_open() else main.ui.modal_text.text.replace("\n", " ") + "  [%s] [%s]" % [main.ui.modal_ok.text, main.ui.modal_cancel.text]
func pause() -> void: game.set_state(game.State.PAUSED); await frames(6)
func on() -> void: game.set_state(game.State.PLAYING); await frames(6)
func _initialize() -> void:
	await process_frame
	var phase := OS.get_environment("PHASE"); out = FileAccess.open(talk + "/" + phase + ".txt", FileAccess.WRITE)
	game = root.get_node("Game"); data = root.get_node("Data"); root.get_node("Settings").set_value("render_distance", 4)
	say("== %s, version %s on %s, %s" % [phase, ProjectSettings.get_setting("application/config/version"), OS.get_name(), OS.get_user_data_dir()])
	main = load("res://main.tscn").instantiate(); root.add_child(main); await frames(5)
	root.get_node("Events").on("toast", func(d): toasts.append(String(d.text)))
	if phase == "make": await make()
	else:
		SR = load("res://world/save_room.gd"); where(); await call(phase)
	say("END, wrong: %d" % bad); out.close(); quit()
func make() -> void:
	if not await play(game.create_world("From 1.1.0", "4242", "survival", {"difficulty": "peaceful"})): say("doesn't open"); return
	await frames(60); P = Vector3i(main.player.position.floor()) + Vector3i(2, 3, 2)
	put(Blocks_("PLANKS")); main.world.set_block(P.x + 1, P.y, P.z, Blocks_("CHEST")); await frames(5); chest().slots[0] = {"id": Blocks_("TORCH"), "count": 7}; to_pack(); main.day = 6
	var f := FileAccess.open(talk + "/where", FileAccess.WRITE); f.store_string(JSON.stringify([P.x, P.y, P.z])); f.close()
	main.save_game(); say("on the disk, pack and chest: %s" % [disk()]); game.quit_to_menu(); await frames(20)
func Blocks_(n: String) -> int: return load("res://world/blocks.gd").get_script_constant_map()[n]
func full() -> void:
	var w: Array = game.list_worlds(); check(w.size() == 1, "1.1.0's world is in the list: %s" % [w.map(func(x): return x.name)])
	check(await until(func() -> bool: return SR.held() == 2, 30.0), "32 MB are kept for saves after the first start"); check(await play(w[0]), "it opens"); await frames(30)
	check(main.day == 6 and block() == Blocks_("PLANKS") and count(main.inventory.slots) == 8 and int(chest().slots[0].count) == 7, "day, block, 8 diamonds, 7 torches as 1.1.0 left them")
	say("-- 1. another program fills the disk"); await host("fill"); to_chest(); put(Blocks_("STONE")); toasts.clear()
	check(main.save_game() and SR.held() == 1, "the save fits in the kept space, %d part left" % SR.held()); check(toasts.size() == 1 and "make some room" in toasts[0], "told: %s" % [toasts]); check(disk() == [0, 8], "diamonds on the disk, pack and chest: %s" % [disk()])
	say("-- 2. full again, the diamonds go back into the pack, it can't be saved"); await host("fill"); var was := files(); to_pack(); put(Blocks_("DIRT")); toasts.clear()
	check(not main.save_game() and SR.held() == 1, "no save"); check(toasts.size() == 1 and "isn't being saved" in toasts[0], "told: %s" % [toasts]); check(files() == was and disk() == [0, 8], "the last save is untouched, %s" % [disk()])
	await pause(); check("[Overwrite] [Ignore]" in modal(), modal()); main.ui._modal_answer(false); await on(); check(files() == was, "Ignore: still untouched"); check(block() == Blocks_("DIRT"), "and you play on")
	main._ignored_ms = -main.IGNORED_FOR; await pause(); main.ui._modal_answer(true); await frames(3); check(modal() == "" and SR.held() == 0 and disk() == [8, 0], "Overwrite: saved, %s, kept parts %d %s" % [disk(), SR.held(), modal()]); await on()
	say("-- 3. full with nothing kept"); await host("fill"); was = files(); to_chest(); put(Blocks_("STONE")); await pause(); check("[Try again] [Ignore]" in modal(), modal()); main.ui._modal_answer(true); await frames(3); check("still doesn't fit" in modal(), modal()); check(files() == was, "the last save is untouched, %s" % [disk()]); main.ui._modal_answer(false); await frames(2)
	game.quit_to_menu(); await frames(3); check(main.world != null and "[Leave without saving] [Stay]" in modal(), modal()); main.ui._modal_answer(false); await frames(3); check(main.world != null, "Stay stays"); await on()
	say("-- 4. room is made"); await host("free"); toasts.clear(); check(main.save_game() and disk() == [0, 8], "saved, %s; told: %s" % [disk(), toasts]); check(await until(func() -> bool: main.save_game(); return SR.held() == 2, 30.0), "the kept space is taken back")
	var left := []
	for f in files(): if String(f).ends_with(".tmp"): left.append(f)
	check(left.is_empty(), "no half-written files lie about %s" % [left]); game.quit_to_menu(); await frames(20); check(main.world == null, "closed")
func near() -> void:
	await host("near"); var w: Array = game.list_worlds(); game.play_world(w[0]); await frames(4); check("almost full" in modal() and "[Play anyway] [Back]" in modal(), modal()); main.ui._modal_answer(false); await frames(3); check(main.world == null, "Back goes back")
	main._told_low = false; info = w[0]; game.play_world(w[0]); await frames(3); main.ui._modal_answer(true); check(await until(func() -> bool: return int(game.state) == int(game.State.PLAYING)), "Play anyway plays"); await frames(20)
	check(block() == Blocks_("STONE") and count(main.inventory.slots) == 0 and count(chest().slots) == 8 and int(chest().slots[0].count) == 7, "the world as it was last saved: pack %d, chest %d diamonds" % [count(main.inventory.slots), count(chest().slots)])
	to_pack(); put(Blocks_("DIRT")); toasts.clear(); check(main.save_game() and disk() == [8, 0], "it saves in what's left, %s, kept parts %d, told %s" % [disk(), SR.held(), toasts]); await pause(); check(modal() == "", "no question on pausing"); await on(); game.quit_to_menu(); await frames(20); check(main.world == null, "closed")
func twice() -> void:
	var w: Array = game.list_worlds(); info = w[0]; game.play_world(w[0]); await frames(4); say("  asked: " + modal()); if modal() != "": main.ui._modal_answer(true)
	check(await until(func() -> bool: return int(game.state) == int(game.State.PLAYING)), "opens once more"); await frames(20); check(block() == Blocks_("DIRT") and count(main.inventory.slots) == 8 and count(chest().slots) == 0, "pack %d, chest %d diamonds" % [count(main.inventory.slots), count(chest().slots)]); game.quit_to_menu(); await frames(20)
