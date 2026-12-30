extends RefCounted
## A world that a newer version has saved asks before it opens (main.gd _ask_newer, Game.is_newer); every other world just opens.

var tree: SceneTree
var main: Node
var info := {}

func setup(t: SceneTree) -> void:
	tree = t
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	for i in 3: await tree.process_frame

func test_a_versions() -> String:
	for w in [["1.4.0", "1.3.0", true], ["1.10.0", "1.9.2", true], ["2.0", "1.9.9", true], ["1.3.0", "1.3.0", false], ["1.2.9", "1.3.0", false], ["", "1.3.0", false], ["1.3.0-test", "1.3.0", false]]:
		if Game.version_above(w[0], w[1]) != w[2]: return "%s above %s: %s" % [w[0], w[1], not w[2]]
	var old := {"gen": 3}
	if Game.is_newer(old): return "a world of 1.2.0 counts as newer"
	Game.mark_version(old)
	if old.app != Game.app_version() or Game.is_newer(old): return "a save doesn't leave its version"
	var new := {"app": "99.0.0"}
	Game.mark_version(new)
	if new.app != "99.0.0" or not Game.is_newer(new): return "the newer version is forgotten"
	if Game.NEWEST_GEN != load("res://world/journal.gd").NEWEST_GEN: return "game.gd and journal.gd differ on the newest land"
	return "" if Game.is_newer({"gen": Game.NEWEST_GEN + 1}) else "land from a newer version isn't seen"

## a world of the test build that called itself 1.5.0 is no stranger to 1.4.0; one of the real 1.5.0 is
func test_a_the_test_build_of_dec_29() -> String:
	var key := "application/config/version"
	var ours = ProjectSettings.get_setting(key)
	ProjectSettings.set_setting(key, "1.4.0")
	var test := {"gen": 4, "app": "1.5.0"}
	var err := "a world of the test build asks" if Game.is_newer(test) else ""
	Game.mark_version(test)
	if err == "" and (test.app != "1.4.0" or Game.is_newer(test)): err = "saved again it is of %s" % test.app
	ProjectSettings.set_setting(key, "1.5.0")
	var real := {"gen": 4, "app": "1.4.0"}
	Game.mark_version(real)
	ProjectSettings.set_setting(key, "1.4.0")
	real = JSON.parse_string(JSON.stringify(real))
	if err == "" and not Game.is_newer(real): err = "a world of the real 1.5.0 opens without a word"
	Game.mark_version(real)
	if err == "" and real.app != "1.5.0": err = "1.4.0 makes itself out to be the newest that saved it"
	ProjectSettings.set_setting(key, ours)
	return err

func test_b_it_asks() -> String:
	info = Game.create_world("From tomorrow", "4242", "survival", {"difficulty": "peaceful"})
	info["app"] = "99.0.0"
	Game.save_info(info)
	Game.play_world(info)
	await tree.process_frame
	if not main.ui.is_modal_open() or main.world != null: return "it opens without a word"
	if not "(99.0.0)" in main.ui.modal_text.text or not "From tomorrow" in main.ui.modal_text.text: return "it says: " + main.ui.modal_text.text
	main.ui._modal_answer(false)
	for i in 3: await tree.process_frame
	if main.world != null or Game.state != Game.State.MENU or Game.opening: return "Back opens it all the same"
	Game.play_world(info)
	main.ui._modal_answer(true)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 90000: await tree.process_frame
	if Game.state != Game.State.PLAYING: return "Open anyway doesn't open it"
	main.save_game()
	return "" if Game._read_info(info.id).get("app") == "99.0.0" else "the save forgets which version it was"

func test_c_ours_just_opens() -> String:
	Game.quit_to_menu()
	for i in 5: await tree.process_frame
	info["app"] = Game.app_version()
	Game.play_world(info)
	await tree.process_frame
	return "" if not main.ui.is_modal_open() else "a world of this version asks"

func test_zz_cleanup() -> String:
	var t0 := Time.get_ticks_msec()
	while Game.state == Game.State.LOADING and Time.get_ticks_msec() - t0 < 90000: await tree.process_frame
	if Game.state != Game.State.MENU: Game.quit_to_menu()
	for i in 5: await tree.process_frame
	if info.has("id"): Game.delete_world(info.id)
	main.queue_free()
	await tree.process_frame
	return ""
