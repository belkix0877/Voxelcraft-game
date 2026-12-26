extends RefCounted
## The game on a full disk (world/save_room.gd, main.gd): the warning before a world opens, the question when you pause, and
## what each of its buttons does. The disk is a pretended one (SaveRoom.pretend).

var tree: SceneTree
var main: Node
var info := {}
var toasts: Array = []
var _room := ""

func setup(t: SceneTree) -> void:
	tree = t
	_room = SaveRoom.path
	SaveRoom.stop()
	SaveRoom.path = "user://test_room_for_saves_%d.bin"
	SaveRoom.pretend = 0
	Events.on("toast", _toast)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	for i in 3: await tree.process_frame

func _toast(d: Dictionary) -> void: toasts.append(String(d.text))

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if main.survival != null: main.survival.health = Survival.MAX_HEALTH
		if cond.call(): return true
		await tree.process_frame
	return cond.call()

func _playing() -> bool: return Game.state == Game.State.PLAYING

## every file of the world, as it is on the disk
func _files(at := "") -> Dictionary:
	if at == "": at = "user://worlds/" + String(info.id)
	var out := {}
	for f in DirAccess.get_files_at(at): out[at + "/" + f] = FileAccess.get_md5(at + "/" + f)
	for d in DirAccess.get_directories_at(at):
		if d != "map": out.merge(_files(at + "/" + d))
	return out

func _pause() -> void:
	Game.set_state(Game.State.PAUSED)
	for i in 4: await tree.process_frame

func _on() -> void:
	Game.set_state(Game.State.PLAYING)
	for i in 4: await tree.process_frame

func _mark() -> Vector3i: return Vector3i(main.player.position.floor()) + Vector3i(2, 3, 2)

func test_a_a_what_windows_says() -> String:
	for w in [["  5 Dir(s)  47810138112 bytes free\r\n", 47810138112], [" 0 Datei(en), 0 Bytes\r\n 3 Verzeichnis(se), 5492736 Bytes frei\r\n\r\n", 5492736], [" 2 Dir(s) 0 bytes free", 0], ["File Not Found", -1]]:
		if SaveRoom.last_number(w[0]) != w[1]: return "%s is read as %d" % [w[0], SaveRoom.last_number(w[0])]
	return ""

func test_a_warned_before_it_opens() -> String:
	info = Game.create_world("Full disk", "4242", "survival", {"difficulty": "peaceful"})
	SaveRoom.pretend = 5 << 20
	Game.play_world(info)
	await tree.process_frame
	if not main.ui.is_modal_open() or main.world != null: return "nobody warns you"
	if not "about 5 MB left" in main.ui.modal_text.text: return "it says: " + main.ui.modal_text.text
	if main.ui.modal_ok.text != "Play anyway" or main.ui.modal_cancel.text != "Back": return "the buttons say %s and %s" % [main.ui.modal_ok.text, main.ui.modal_cancel.text]
	main.ui._modal_answer(false)
	for i in 3: await tree.process_frame
	if main.world != null or Game.state != Game.State.MENU: return "Back opens it all the same"
	# told once is enough; and "Play anyway" plays
	main._told_low = false
	Game.play_world(info)
	main.ui._modal_answer(true)
	if not await _until(_playing, 90.0): return "Play anyway doesn't play"
	SaveRoom.pretend = -1
	main.save_game()
	return "" if not main._unsaved and not main._ask_low(Callable()) else "it can't be saved with room"

func test_b_ignore() -> String:
	if not _playing(): return "no world"
	SaveRoom.pretend = -1
	SaveRoom.keep()
	if not await _until(func() -> bool: return SaveRoom.held() == SaveRoom.PARTS, 20.0): return "no space is kept"
	main.world.set_block(_mark().x, _mark().y, _mark().z, Blocks.PLANKS)
	main.save_game()
	# the first time it's full: half of what's kept goes by itself, the save fits, and you hear of it
	main.day = 8
	SaveRoom.pretend = 900
	toasts.clear()
	if not main.save_game() or SaveRoom.held() != 1: return "the space kept for saves isn't used"
	if toasts.size() != 1 or not "make some room" in toasts[0]: return "nobody tells you: %s" % [toasts]
	var was := _files()
	main.world.set_block(_mark().x, _mark().y, _mark().z, Blocks.STONE)
	main.inventory.add(Blocks.DIRT, 5)
	main.day = 9
	SaveRoom.pretend = 900
	toasts.clear()
	if main.save_game(): return "it's saved in 900 bytes"
	if toasts.size() != 1 or not "full" in toasts[0]: return "you're told: %s" % [toasts]
	if main.ui.is_modal_open(): return "the question comes up while you play"
	SaveRoom.pretend = 900
	await _pause()
	if not main.ui.is_modal_open() or main.ui.modal_ok.text != "Overwrite" or main.ui.modal_cancel.text != "Ignore": return "no question when you pause"
	main.ui._modal_answer(false)
	await _on()
	if _files() != was: return "Ignore has changed the last save"
	if SaveRoom.held() != 1: return "Ignore has used up the space that's kept"
	if main.world.get_block(_mark().x, _mark().y, _mark().z) != Blocks.STONE or main.inventory.count(Blocks.DIRT) < 5: return "you can't play on"
	# it doesn't go on about it
	toasts.clear()
	SaveRoom.pretend = 900
	await _pause()
	var again: bool = main.ui.is_modal_open()
	await _on()
	if again or not toasts.is_empty(): return "it asks again at once: %s" % [toasts]
	return "" if _files() == was else "the last save has changed since"

func test_c_overwrite() -> String:
	if not _playing(): return "no world"
	main._ignored_ms = -main.IGNORED_FOR
	var was := _files()
	SaveRoom.pretend = 900
	await _pause()
	if not main.ui.is_modal_open(): return "no question"
	main.ui._modal_answer(true)
	await tree.process_frame
	if main.ui.is_modal_open(): return "it didn't fit in the space that's kept: " + main.ui.modal_text.text
	if SaveRoom.held() != 0: return "the space is still kept"
	if _files() == was: return "nothing was overwritten"
	await _on()
	SaveRoom.pretend = -1
	# out and in again: it's the world as it was when you pressed the button
	main.day = 77
	SaveRoom.pretend = 900
	Game.quit_to_menu()
	for i in 5: await tree.process_frame
	SaveRoom.pretend = -1
	var there: Dictionary = {}
	for w in Game.list_worlds():
		if w.id == info.id: there = w
	if int(there.get("day", 0)) != 9: return "day %s is saved" % there.get("day")
	info = there
	Game.play_world(info)
	if not await _until(_playing, 90.0): return "it doesn't open again"
	if main.world.get_block(_mark().x, _mark().y, _mark().z) != Blocks.STONE: return "what you built isn't in it"
	return "" if main.inventory.count(Blocks.DIRT) >= 5 else "what you had isn't in it"

func test_d_even_that_does_not_fit() -> String:
	if not _playing(): return "no world"
	main.save_game()
	while SaveRoom.give_up(): pass
	var was := _files()
	main.day = 10
	SaveRoom.pretend = 900
	await _pause()
	if main.ui.modal_ok.text != "Try again": return "it offers space that isn't kept"
	main.ui._modal_answer(true)
	await tree.process_frame
	if not main.ui.is_modal_open() or not "doesn't fit" in main.ui.modal_text.text: return "you aren't told"
	if _files() != was: return "the old save is gone"
	# room is made: Try again
	SaveRoom.pretend = -1
	main.ui._modal_answer(true)
	await tree.process_frame
	if main.ui.is_modal_open() or main._unsaved or _files() == was: return "Try again doesn't save it"
	await _on()
	return ""

## "Save and quit" when it can't be saved: you're asked first, whatever you ignored before
func test_e_leaving() -> String:
	if not _playing(): return "no world"
	main.save_game()
	while SaveRoom.give_up(): pass
	var was := _files()
	main.day = 11
	SaveRoom.pretend = 900
	await _pause()
	main.ui._modal_answer(false)
	Game.quit_to_menu()
	await tree.process_frame
	if main.world == null or not main.ui.is_modal_open() or main.ui.modal_cancel.text != "Stay": return "you leave without a word"
	main.ui._modal_answer(false)
	await tree.process_frame
	if main.world == null: return "Stay doesn't stay"
	Game.quit_to_menu()
	main.ui._modal_answer(true)
	for i in 3: await tree.process_frame
	if main.world != null or Game.state != Game.State.MENU: return "you can't leave"
	return "" if _files() == was else "the last save has changed"

func test_zz_cleanup() -> String:
	SaveRoom.pretend = -1
	if Game.state != Game.State.MENU: Game.quit_to_menu()
	for i in 5: await tree.process_frame
	if info.has("id"): Game.delete_world(info.id)
	Events.off("toast", _toast)
	main.queue_free()
	await tree.process_frame
	while SaveRoom.give_up(): pass
	SaveRoom.path = _room
	return ""
