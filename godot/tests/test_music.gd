extends RefCounted
## The music (autoload/audio.gd, the list in audio.json): eleven pieces for the menu and the worlds, dealt so that all are
## heard before any comes back and none plays twice running, wherever you are and even after a restart.

const OURS := ["first_light", "campfire_road", "over_the_horizon", "lantern_night", "dew_on_the_loam", "stillwater", "old_stone",
	"the_long_field", "rain_on_the_roof", "home_before_dark", "far_lights"]

var tree: SceneTree
var _was := {}

func setup(t: SceneTree) -> void:
	tree = t

func _keep() -> void:
	_was = {"left": Audio._songs_left.duplicate(), "last": Audio._last_song, "song": Audio._song, "place": Audio._music_place, "next": Audio._next_music, "state": Game.state}
	Audio.set_process(false)
	Audio._music.stop(); Audio._leaving = false; Audio._songs_left = []; Audio._last_song = -1; Audio._song = -1; Audio._music_place = ""

func _back(r: String) -> String:
	Audio._music.stop(); Audio._leaving = false
	Audio.songs = Audio.songs.filter(func(s): return not s.has("broken")); Audio._unreadable = {}
	Audio._songs_left = _was.left; Audio._last_song = _was.last; Audio._song = _was.song; Audio._music_place = _was.place; Audio._next_music = _was.next
	Game.state = _was.state
	Audio.set_process(true)
	return r

func test_all_the_pieces_are_there() -> String:
	var listed: Array = Data.tables.audio.music
	if Audio.songs.size() != listed.size(): return "%d of %d pieces found" % [Audio.songs.size(), listed.size()]
	for n in OURS:
		var it := Audio.songs.filter(func(s): return s.file == "music/%s.ogg" % n)
		if it.size() != 1 or not it[0].menu: return "%s isn't in the menu's list" % n
		var st = load("res://assets/music/%s.ogg" % n)
		if not (st is AudioStreamOggVorbis) or st.loop: return "%s doesn't play once through" % n
		if st.get_length() < 70.0: return "%s is only %.0f s long" % [n, st.get_length()]
	return ""

## deals n pieces as the game does, in the places given in turn, and says what's wrong
func _deal(places: Array, n: int) -> String:
	for i in n:
		var menu: bool = places[i % places.size()] == "menu"
		var k := Audio.next_song(menu)
		if k < 0: return "nothing to play"
		if k == Audio._last_song: return "%s twice running" % Audio.songs[k].file
		if menu and not Audio.songs[k].menu: return "%s played in the menu" % Audio.songs[k].file
		Audio._last_song = k
	return ""

func test_never_the_same_one_twice_running() -> String:
	_keep()
	for places in [["menu"], ["world"], ["menu", "world"], ["menu", "menu", "menu", "world"]]:
		for round in 20:
			Audio._songs_left = []
			var r := _deal(places, 120)
			if r != "": return _back("%s: %s" % [places, r])
	return _back("")

func test_every_piece_is_heard_before_one_comes_back() -> String:
	_keep()
	for menu in [true, false]:
		var many := Audio.songs.filter(func(s): return s.menu or not menu).size()
		for round in 20:
			Audio._songs_left = []; Audio._last_song = -1
			var seen := {}
			for i in many:
				var k := Audio.next_song(menu)
				Audio._last_song = k
				seen[k] = true
			if seen.size() != many: return _back("%d of %d pieces in a round (menu: %s)" % [seen.size(), many, menu])
	return _back("")

func test_where_it_plays() -> String:
	var S := Game.State
	if Audio.music_place(S.MENU, false) != "menu": return "none in the menu"
	if Audio.music_place(S.MENU, true) != "" or Audio.music_place(S.LOADING, false) != "": return "it goes on while a world opens"
	for st in [S.PLAYING, S.PAUSED, S.INVENTORY, S.DEAD]:
		if Audio.music_place(st, false) != "world": return "it stops in state %s" % Game.NAMES[st]
	return ""

## runs the player itself until a piece starts (at most `most` seconds of game time); returns the seconds, or -1
func _until_it_plays(place: String, most: float) -> float:
	var t := 0.0
	while t < most:
		Audio._run_music(0.1, place)
		if Audio._music.playing and not Audio._leaving: return t
		if Audio._song >= 0 and Audio._next_music <= 0.0: await tree.process_frame      # (still being read)
		else: t += 0.1
	return -1.0

func test_menu_then_world_then_menu() -> String:
	_keep()
	var t := await _until_it_plays("menu", 10.0)
	if t < 1.0 or t > 3.0: return _back("the menu's first piece starts after %.1f s" % t)
	var first := Audio._last_song
	if FileAccess.get_file_as_string(Audio.LAST_SONG) != Audio.songs[first].file: return _back("the last piece isn't remembered for the next start")
	# you open a world: it fades, not cuts, and is gone after some two seconds
	Audio._run_music(0.1, "")
	if not Audio._music.playing or Audio._music.volume_db > linear_to_db(Audio.MUSIC_VOL): return _back("it doesn't fade")
	for i in 25: Audio._run_music(0.1, "")
	if Audio._music.playing: return _back("it still plays while the world opens")
	t = await _until_it_plays("world", 90.0)
	if t < 29.0 or t > 61.0: return _back("a world's first piece starts after %.1f s" % t)
	if Audio._last_song == first: return _back("the same piece again in the world")
	if absf(Audio._music.volume_db - linear_to_db(Audio.MUSIC_VOL)) > 0.01: return _back("it stayed faded")
	var second := Audio._last_song
	# (it ends by itself) quiet, then another
	Audio._music.stop()
	t = await _until_it_plays("world", 300.0)
	if t < 89.0 or t > 241.0: return _back("the next piece in a world comes after %.1f s" % t)
	if Audio._last_song == second: return _back("the same piece twice running in a world")
	# back to the menu while it plays
	t = await _until_it_plays("menu", 20.0)
	if t < 0.0 or t > 6.0: return _back("back in the menu, music after %.1f s" % t)
	if not Audio.songs[Audio._last_song].menu: return _back("a world's piece in the menu")
	Audio._music.stop()
	t = await _until_it_plays("menu", 30.0)
	if t < 3.5 or t > 9.5: return _back("the menu's next piece comes after %.1f s" % t)
	return _back("")

## one chosen for a world and never heard goes back in the pile when you leave for the menu
func test_a_piece_not_heard_goes_back() -> String:
	_keep()
	var only_world := -1
	for i in Audio.songs.size():
		if not Audio.songs[i].menu: only_world = i
	if only_world < 0: return _back("")
	Audio._music_place = "world"; Audio._song = only_world; Audio._next_music = 3.0
	Audio._songs_left = [0]      # (one more waits, so the pile isn't made afresh)
	Audio._run_music(0.1, "menu")
	if Audio._song == only_world or not Audio._songs_left.has(only_world): return _back("it's lost, or plays in the menu")
	return _back("")

## a file that's missing is left out of the list; one that can't be read is passed over, once, and the next one plays
func test_a_broken_piece_is_passed_over() -> String:
	if not (Audio.songs as Array).all(func(s): return ResourceLoader.exists("res://assets/" + String(s.file))): return "a missing file is in the list"
	_keep()
	var bad: int = Audio.songs.size()
	Audio.songs.append({"file": "music/not_there.ogg", "menu": true, "broken": true})
	for place in ["menu", "world"]:
		Audio._unreadable = {}; Audio._songs_left = [bad, 0, 1]; Audio._last_song = -1; Audio._song = -1; Audio._music_place = place; Audio._next_music = 1.0
		var t := await _until_it_plays(place, 10.0)
		if t < 0.0: return _back("silence for good after a broken file (%s)" % place)
		if Audio._last_song == bad or not Audio._unreadable.has(bad): return _back("the broken file counts as played")
		Audio._music.stop()
	for i in 40:
		if Audio.next_song(true) == bad: return _back("the broken file comes round again")
	# nothing left to play at all: quiet, not an error, and it doesn't keep trying to read
	for i in Audio.songs.size(): Audio._unreadable[i] = true
	if Audio.next_song(false) != -1: return _back("it plays what can't be read")
	return _back("")

## the Music slider rules all of it, in the menu too, and at 0 nothing is heard
func test_the_music_setting_rules_it() -> String:
	if Audio._music.bus != "Music": return "the music isn't on the Music bus"
	var bus := AudioServer.get_bus_index("Music")
	var was = Settings.values["music"]
	var out := ""
	for v in [0, 50, 100]:
		Settings.values["music"] = v
		Audio.apply_volumes()
		var db := AudioServer.get_bus_volume_db(bus)
		if v == 0 and not AudioServer.is_bus_mute(bus): out = "at 0 it still plays, very quietly"
		if v > 0 and (AudioServer.is_bus_mute(bus) or absf(db - linear_to_db(v / 100.0)) > 0.01): out = "at %d it is %.1f dB" % [v, db]
	Settings.values["music"] = was
	Audio.apply_volumes()
	return out
