extends Node
## Sound effects: the recorded CC0 takes in assets/sounds (<name>_<n>.mp3), chosen by the
## assets/data/audio.json map. Gameplay emits "sfx" {name, mat?, pos?, vol?, pitch?} on the event bus.
## Takes are dealt like cards (all of them before any comes back), slight pitch variation, 3D placement, pooled players.
##
## Ambience and music (ported from the web version's updateAmbient / updateMusic): looping wind,
## rain, lava and stream beds whose levels follow "audio_ambient" {outdoor, depth, rain, lava, water,
## underwater, daylight, height, space} from weather.gd; birds by day, crickets by night, drips in caves with water near and, now and then,
## a stone shifting far off; muffled
## sound underwater; an echo that fits the room you're in ("space", from world/soundscape.gd); music (_run_music): one piece
## after another in the menu, and one every few minutes in a world, from the list in audio.json. The recordings are cut and
## levelled by tools/build_godot_sounds.py (credits in docs/SOUND_CREDITS.md); the music is made by tools/music, and the six
## oldest pieces and the few synthesized sounds left (syn_*) by tools/synth_sounds.py.

const SOUND_DIR := "res://assets/sounds/"
const POOL_2D := 12
const POOL_3D := 24
## creatures' footsteps have their own voices, so a herd can't cut off a hiss, a roar or a gunshot. When they're
## all busy a new step is simply not heard; harmless creatures may use only some, so what hunts you stays audible
const POOL_STEPS := 10
const CALM_STEPS := 4
## the warnings before a blow ("tell") have theirs too, play a little louder, and hush steps and idle calls
const POOL_TELLS := 6
const TELL_GAIN := 1.3
const HUSH_RANGE := 24.0
const HUSH_MAX_MS := 900

var takes := {}          # recording name -> [AudioStream]
var last_take := {}
var _decks := {}         # recording name -> the takes not played yet this round, shuffled
var map := {}
var players_2d: Array[AudioStreamPlayer] = []
var players_3d: Array[AudioStreamPlayer3D] = []
var step_players: Array[AudioStreamPlayer3D] = []
var tell_players: Array[AudioStreamPlayer3D] = []
var _hush_until := 0            # ms: a warning is playing near you
var last_2d: AudioStreamPlayer = null      # the voice the last sound without a place went to
var _started := {}              # player -> when it last started (ms), to give up the oldest when all are busy
# ambience
const LOOPS := ["wind", "lava", "stream", "rain", "rain_b", "rain_leaves", "rain_stone", "rain_water", "rain_roof_wood", "rain_roof_stone"]
## the rain out in the open. It reaches you through openings only, just as it is: under a roof you hear the roof
const OPEN_RAIN := ["rain", "rain_b", "rain_leaves", "rain_stone", "rain_water"]
const RAIN := 0.24              # all the rain's layers together in a storm, in the open: as loud as the one loop was after
                                # the 1.0.2 play test (0.17; the new recordings are 3 dB quieter)
## under a roof, against the open rain: 4 dB down for wood, 7 for stone (the levels the player chose by ear, along with the
## recordings, which already hold what a roof lets through: don't muffle them again)
const ROOF_WOOD := 0.63
const ROOF_STONE := 0.45
var _amb := {}                  # name -> AudioStreamPlayer
var _amb_target := {}           # name -> linear volume
var _amb_state := {}
var _amb_seen := 0.0            # seconds since the last ambient update (fades out on the menu)
var _music: AudioStreamPlayer
var _next_music := MENU_FIRST
const MUSIC_VOL := 0.8
const MENU_FIRST := 1.5                       # seconds of the valley alone before the first piece
const MENU_REST := Vector2(4.0, 9.0)          # between two pieces in the menu
const WORLD_FIRST := Vector2(30.0, 60.0)      # after you come into a world
const WORLD_REST := Vector2(90.0, 240.0)      # between two pieces there: quiet is part of it
const FETCH_AHEAD := 4.0                      # a piece is read from the disk this long before it starts, off the main thread
const LAST_SONG := "user://last_music.txt"    # beside settings.cfg: so the game never opens with the piece it last played
var songs := []                 # [{file, name, menu}] from audio.json, those that are there
var _songs_left := []           # the indices not played yet this round, shuffled; the menu and the worlds share them
var _last_song := -1
var _song := -1                 # the one that plays next, once it has been chosen
var _leaving := false           # it is fading out
var _unreadable := {}           # index -> true
var _music_place := ""          # "menu", "world" or "" (on the way from one to the other)
## caves have no steady sound of their own (the player: a stone far off "only sounds like a sound that happens once in a
## while"): your own steps with their echo, a little softer than outside, and rarely a stone shifting somewhere
const CAVE_STEPS := 0.63        # 4 dB down, as the player heard and liked it (between bare walls: a panelled cellar isn't a cave)
const STONE_EVERY := Vector2(20.0, 60.0)      # seconds
var _next_stone := 30.0
var _lowpass: AudioEffectLowPassFilter
## a wall between you and the outdoors: two gentle shelves that turn the highs down about 5 dB an octave and always leave
## some (measured: 11 dB down at 2 kHz, 15 at 4, 17 at 8 behind wood; stone also takes 5 dB at 500 Hz, where wood takes 2). A steep cut with nothing left
## above it sounds like going under water (the player's ears), so only real water gets one
var _walls: Array[AudioEffectHighShelfFilter] = []
const WALL_HZ := [Vector2(900.0, 500.0), Vector2(3500.0, 2500.0)]      # where each begins: behind wool … bare stone
const WALL_GAIN := [0.58, 0.62]
const SHUT_IN := 0.75                    # how loud the outdoors still is inside
var _water: AudioEffectLowPassFilter
const BEHIND_DB := [0.0, -3.0, -5.0, -7.5, -10.0]      # by how many blocks of wall: duller, never gone, for a warning is a warning
var _reverb: AudioEffectReverb
const ECHO_AFTER_MS := 150.0    # fixed: moving it while something sounds would warble. Rooms change how loud it is

func _ready() -> void:
	# "Outdoors" (the wind) and "Thunder" come through walls, "Rain" through openings, "Behind" is on the other side of a wall
	var feeds := {"Outdoors": "Ambient", "Rain": "Ambient", "Thunder": "SFX", "Behind": "SFX"}
	for bus in ["SFX", "Music", "Ambient", "Outdoors", "Rain", "Thunder", "Behind"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, feeds.get(bus, "Master"))
	# a big fight adds up to more than the speakers can take (Mike measured +1.4 dB): held just under, it never crackles
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limit)
	map = Data.tables.get("audio", {})
	_load_takes()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new(); p.bus = "SFX"; add_child(p); players_2d.append(p)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new(); p.bus = "SFX"; p.unit_size = 6.0; p.max_distance = 40.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p); players_3d.append(p)
	for i in POOL_STEPS + POOL_TELLS:
		var foot := i < POOL_STEPS
		var p := AudioStreamPlayer3D.new(); p.bus = "SFX"; p.unit_size = 4.0 if foot else 7.0; p.max_distance = 24.0 if foot else 48.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p); (step_players if foot else tell_players).append(p)
	Events.on("sfx", func(d): play(d.get("name", ""), d))
	Events.on("audio_ambient", func(d): _amb_state = d; _amb_seen = 0.0)
	_setup_ambience()
	Events.on("setting_changed", func(d): if d.key in ["master", "sfx", "music", "ambient"]: apply_volumes())
	apply_volumes()

func _setup_ambience() -> void:
	for n in LOOPS:
		var path := "%samb_%s.ogg" % [SOUND_DIR, n]
		if not ResourceLoader.exists(path):
			continue
		var st = load(path)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		var p := AudioStreamPlayer.new()
		p.bus = "Rain" if n in OPEN_RAIN else ("Outdoors" if n == "wind" else "Ambient")
		p.stream = st
		p.volume_db = -80.0
		add_child(p)
		_amb[n] = p
		_amb_target[n] = 0.0
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	songs = map.get("music", []).filter(func(s): return ResourceLoader.exists("res://assets/" + String(s.file)))
	var f := FileAccess.open(LAST_SONG, FileAccess.READ)
	if f != null:
		var was := f.get_as_text().strip_edges()
		for i in songs.size():
			if songs[i].file == was: _last_song = i
	var sfx := AudioServer.get_bus_index("SFX")
	_lowpass = AudioEffectLowPassFilter.new()
	_lowpass.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(sfx, _lowpass)
	_water = AudioEffectLowPassFilter.new()
	_water.cutoff_hz = 20000.0
	for bus in ["Outdoors", "Rain"]:
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), _water)
	for i in 2:
		_walls.append(AudioEffectHighShelfFilter.new())
		var other := AudioEffectHighShelfFilter.new()
		_walls[i].resonance = 0.4; other.resonance = 0.4
		_walls[i].cutoff_hz = WALL_HZ[i].x
		_walls[i].gain = 1.0
		other.cutoff_hz = lerpf(WALL_HZ[i].x, WALL_HZ[i].y, 0.5)
		other.gain = WALL_GAIN[i]
		for bus in ["Outdoors", "Thunder"]:            # (the same filters on both, so they always agree)
			AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), _walls[i])
		AudioServer.add_bus_effect(AudioServer.get_bus_index("Behind"), other)
	_reverb = AudioEffectReverb.new()
	_reverb.dry = 1.0
	_reverb.predelay_msec = ECHO_AFTER_MS
	_ease_echo(echo_for({}), 1.0)
	AudioServer.add_bus_effect(sfx, _reverb)

## the echo of a space (Soundscape.space): a tight slap in a stone tunnel, a long tail in a cavern, close and warm
## between wooden walls, next to nothing under the open sky (or with no space known: the menu)
static func echo_for(space: Dictionary) -> Dictionary:
	var size := float(space.get("size", 0.0))
	var hard := float(space.get("hard", 0.0))
	var shut := smoothstep(0.15, 0.75, 1.0 - float(space.get("open", 1.0)))
	return {
		"wet": 0.02 + shut * lerpf(0.04, 0.3, hard * hard) * lerpf(1.0, 0.75, size),   # (a long tail adds up by itself)
		"room_size": lerpf(0.0, 0.8, size) * lerpf(0.5, 1.0, hard),
		"damping": lerpf(0.95, 0.3, hard),               # soft walls swallow the bright part first: warm, not ringing
		"hipass": lerpf(0.0, 0.12, hard),                # stone doesn't boom: without this the low end of a step piles up
		"spread": lerpf(0.3, 1.0, size),
		"predelay_feedback": 0.4 * shut * size * hard}   # a great cavern answers a moment later, too

## how much of the open air reaches you: 1 out in it, 0 shut in. A door left open already lets in a good deal
static func outside(space: Dictionary) -> float:
	return sqrt(clampf(float(space.get("open", 1.0)) / 0.5, 0.0, 1.0))

## how the walls around you sound: [[hz, gain], [hz, gain]] for the two shelves
static func wall_tone(space: Dictionary) -> Array:
	var out := []
	for i in 2:
		out.append([lerpf(WALL_HZ[i].x, WALL_HZ[i].y, float(space.get("hard", 0.0))), pow(WALL_GAIN[i], 1.0 - outside(space))])
	return out

## the rain's layers where you stand (loop name -> volume). Outside it's crisp and sounds like what it lands on; under a
## roof you hear it drum on that roof, and the open rain only as far as a door or a window lets it in; deep underground,
## and where it falls as snow, there's nothing to hear
static func rain_mix(rain: float, snow: bool, space: Dictionary) -> Dictionary:
	var out := outside(space)
	var mix := {"rain": 0.8, "rain_b": 0.8, "rain_leaves": 1.4 * sqrt(float(space.get("leaves", 0.0))),
		"rain_stone": 0.7 * sqrt(float(space.get("stone", 0.0))), "rain_water": 1.0 * sqrt(float(space.get("water", 0.0)))}
	var power := 0.0
	for n in mix:
		power += mix[n] * mix[n]
	var amount := 0.0 if snow else rain
	for n in mix:
		mix[n] *= RAIN * amount * out / sqrt(power)      # the same loudness whatever it lands on, only another sound
	# standing half out of the door you hear less of the roof
	mix["rain_roof_wood"] = RAIN * ROOF_WOOD * amount * float(space.get("roof_wood", 0.0)) * (1.0 - 0.6 * out)
	mix["rain_roof_stone"] = RAIN * ROOF_STONE * amount * float(space.get("roof_stone", 0.0)) * (1.0 - 0.6 * out)
	return mix

func _ease_echo(want: Dictionary, k: float) -> void:
	for key in want:
		_reverb.set(key, lerpf(float(_reverb.get(key)), float(want[key]), k))

func _process(dt: float) -> void:
	_amb_seen += dt
	var st := _amb_state
	var in_world := _amb_seen < 1.0 and not st.is_empty()
	var outdoor := float(st.get("outdoor", 0.0)) if in_world else 0.0
	var depth := float(st.get("depth", 0.0)) if in_world else 0.0
	var rain := float(st.get("rain", 0.0)) if in_world else 0.0
	var height := float(st.get("height", 64.0))
	var t := Time.get_ticks_msec() / 1000.0
	var space: Dictionary = st.get("space", {})
	var wet: bool = st.get("underwater", false)
	var falls := rain_mix(rain, bool(st.get("snow", false)), space)
	_amb_target.merge(falls, true)
	# stepping in or out takes about 0.7 seconds
	var ease_in := minf(1.0, dt * 4.0)
	var tone := wall_tone(space)
	for i in 2:
		_walls[i].cutoff_hz = lerpf(_walls[i].cutoff_hz, tone[i][0], ease_in)
		_walls[i].gain = lerpf(_walls[i].gain, tone[i][1], ease_in)
	_water.cutoff_hz = lerpf(_water.cutoff_hz, 500.0 if wet else 20000.0, minf(1.0, dt * 12.0))
	var air := lerpf(SHUT_IN * float(space.get("through", 1.0)), 1.0, outside(space)) if in_world else 0.0
	# snow swallows sound: over a white land the everyday wind is all but gone, and only a gale is as loud as ever
	var still := float(st.get("still", 0.0)) if in_world else 0.0
	_amb_target["wind"] = air * lerpf(1.0, 0.45, still * (1.0 - float(st.get("gale", 0.0)))) * (0.05 + clampf((height - 50.0) / 30.0, 0.0, 1.0) * 0.12 + float(st.get("gale", 0.0)) * 0.09) * (1.0 + rain * 0.5)
	_amb_target["lava"] = (float(st.get("lava", 0.0)) if in_world else 0.0) * 0.25
	_amb_target["stream"] = (float(st.get("water", 0.0)) if in_world else 0.0) * 0.12
	for n in _amb:
		var p: AudioStreamPlayer = _amb[n]
		var cur := db_to_linear(p.volume_db) if p.volume_db > -79.0 else 0.0
		var want: float = _amb_target[n] * 2.5
		cur += (want - cur) * minf(1.0, dt / (0.25 if n == "wind" or n.begins_with("rain") else 0.6))
		p.volume_db = linear_to_db(maxf(cur, 0.00001))
		if cur > 0.001 and not p.playing:
			p.play(randf() * p.stream.get_length())
		elif cur <= 0.001 and p.playing:
			p.stop()
	if _amb.has("wind"):
		(_amb.wind as AudioStreamPlayer).pitch_scale = 0.85 + sin(t * 0.3) * 0.1 + clampf(height / 300.0, 0.0, 0.4)
	_run_music(dt, music_place(Game.state, Game.opening))
	if not in_world:
		_lowpass.cutoff_hz = 20000.0
		_ease_echo(echo_for({}), 1.0)
		return
	# muffled underwater; the echo follows the room, over about half a second, so a doorway is a change and not a switch
	_lowpass.cutoff_hz = lerpf(_lowpass.cutoff_hz, 700.0 if wet else 20000.0, minf(1.0, dt * 12.0))
	_ease_echo(echo_for(space), minf(1.0, dt * 4.0))
	# one-shots: drips in caves, birds by day, crickets at night
	# (the birds and crickets fall silent as the sky closes: that, too, says rain)
	var quiet: bool = outdoor > 0.7 and rain < 0.2 and float(st.get("gloom", 0.0)) < 0.5 and not bool(st.get("underwater", false)) and bool(st.get("wild", true))
	var daylight := float(st.get("daylight", 1.0))
	if depth > 0.5 and bool(st.get("damp", false)) and randf() < dt * 0.25:      # a dry cave doesn't drip
		play("drip", {"vol": 0.5 + randf() * 0.5})
	if in_a_cave(st):
		_next_stone -= dt
		if _next_stone <= 0.0:
			_next_stone = randf_range(STONE_EVERY.x, STONE_EVERY.y)
			play("cave_stones", {"vol": randf_range(0.7, 1.0), "bus": "Ambient"})      # (its echo is in the recording)
	if quiet and daylight > 0.6 and randf() < dt * 0.22 * float(st.get("birds", 1.0)):
		play("bird", {"vol": 0.6 + randf() * 0.6})
	if quiet and daylight < 0.3 and randf() < dt * 0.5 * float(st.get("crickets", 1.0)):
		play("cricket", {"vol": 0.6 + randf() * 0.6})

## where the music thinks you are: the menu, a world (paused or not), or neither while one opens
static func music_place(state: int, opening: bool) -> String:
	if state == Game.State.MENU:
		return "" if opening else "menu"
	return "" if state == Game.State.LOADING else "world"

## one piece at a time. It fades over two seconds when you leave the menu or a world, and what comes next begins afresh there
func _run_music(dt: float, place: String) -> void:
	if place != _music_place:
		_music_place = place
		_next_music = MENU_FIRST if place == "menu" else randf_range(WORLD_FIRST.x, WORLD_FIRST.y)
		if _song >= 0 and not _allowed(_song, place):
			_songs_left.append(_song)      # (chosen for a world and never heard: it goes back in the pile)
			_song = -1
		_leaving = _music.playing
	if _leaving:
		_music.volume_db -= dt * 20.0
		if _music.volume_db > -40.0:
			return
		_music.stop()
		_leaving = false
	if place == "" or _music.playing or songs.is_empty():
		return
	_next_music -= dt
	if _next_music > FETCH_AHEAD:
		return
	if _song < 0:
		_song = next_song(place == "menu")
		if _song < 0: return
		ResourceLoader.load_threaded_request(_song_path(_song))
	if _next_music > 0.0 or ResourceLoader.load_threaded_get_status(_song_path(_song)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var piece := ResourceLoader.load_threaded_get(_song_path(_song)) as AudioStream
	if piece == null:
		_unreadable[_song] = true      # missing or damaged: passed over from now on, and another is read instead
		_song = -1
		return
	_music.stream = piece
	_music.volume_db = linear_to_db(MUSIC_VOL)
	_music.play()
	_last_song = _song
	var f := FileAccess.open(LAST_SONG, FileAccess.WRITE)      # (a note, not a save: if it can't be written, nothing is lost)
	if f != null: f.store_string(String(songs[_song].file))
	_song = -1
	var rest := MENU_REST if place == "menu" else WORLD_REST
	_next_music = randf_range(rest.x, rest.y)      # (counted from the end of the piece)

func _song_path(i: int) -> String: return "res://assets/" + String(songs[i].file)

func _allowed(i: int, place: String) -> bool:
	return not _unreadable.has(i) and (place != "menu" or bool(songs[i].get("menu", false)))

## the next piece: dealt like the takes, every one before any comes back, and never the same one twice running, wherever you
## are and even after a restart. The menu passes over the pieces that are for worlds only; they wait for the next world
func next_song(menu: bool) -> int:
	var place := "menu" if menu else "world"
	for attempt in 2:
		for k in _songs_left.size():
			var i: int = _songs_left[k]
			if _allowed(i, place) and i != _last_song:
				_songs_left.remove_at(k)
				return i
		# all of them have been heard: shuffle again, and leave in what still waits
		for i in songs.size():
			if not _songs_left.has(i): _songs_left.append(i)
		_songs_left.shuffle()
	return -1

## deep under the land with bare rock round you: not a house, not a cellar you lined with wood
static func in_a_cave(st: Dictionary) -> bool:
	return float(st.get("depth", 0.0)) > 0.5 and float(st.get("space", {}).get("hard", 0.0)) > 0.6 \
		and bool(st.get("wild", true)) and not bool(st.get("underwater", false))

func _load_takes() -> void:
	var dir := DirAccess.open(SOUND_DIR)
	if dir == null:
		return
	var files := []
	for f in dir.get_files():
		# exported games list "x.mp3.import" instead of "x.mp3"
		var base := f.trim_suffix(".import")
		if base.ends_with(".mp3") and not files.has(base):
			files.append(base)
	files.sort()
	for f in files:
		var stream = load(SOUND_DIR + f)
		if stream == null:
			continue
		var rec: String = f.get_basename()
		rec = rec.substr(0, rec.rfind("_"))
		if not takes.has(rec):
			takes[rec] = []
		takes[rec].append(stream)

func apply_volumes() -> void:
	var lin := func(v): return linear_to_db(max(float(v) / 100.0, 0.0001))
	AudioServer.set_bus_volume_db(0, lin.call(Settings.get_value("master")))
	for pair in [["SFX", "sfx"], ["Music", "music"], ["Ambient", "ambient"]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, lin.call(Settings.get_value(pair[1])))
			AudioServer.set_bus_mute(i, float(Settings.get_value(pair[1])) <= 0.0)      # 0 is silence, not nearly

## the next take of a recording: all of them, in a new order each round, and never the same one twice running
func deal(rec: String) -> int:
	var deck: Array = _decks.get(rec, [])
	if deck.is_empty():
		deck = range((takes[rec] as Array).size())
		deck.shuffle()
		if deck.size() > 1 and deck[-1] == last_take.get(rec, -1):
			deck.push_front(deck.pop_back())
		_decks[rec] = deck
	last_take[rec] = deck.pop_back()
	return last_take[rec]

## which recording plays for a game sound: [recording, pitch, volume] or []
func recording_for(name: String, d: Dictionary) -> Array:
	if name in ["step", "dig", "break", "place"]:
		var mats: Dictionary = map.get("materials", {}).get(name, {})
		var rec = mats.get(d.get("mat", "stone"), "")
		if rec == "":
			return []
		# per recording trim: some takes are much louder than the rest (the player found breaking wood too loud)
		var vol: float = map.get("volume", {}).get(name, 1.0) * map.get("recording_volume", {}).get(rec, 1.0)
		return [rec, 0.8 if name == "break" and String(rec).begins_with("step_") else 1.0, vol]
	if name == "door":
		return [map.get("doors", {}).get("open" if d.get("open", false) else "close", ""), 1.0, 0.9]
	var n = map.get("names", {}).get(name, null)
	return n if n is Array else []

## true if a game sound name has recordings to play (mobs fall back to a shared sound when not)
func has_sound(name: String) -> bool:
	var rec := recording_for(name, {})
	return not rec.is_empty() and takes.has(rec[0])

## a free voice for a creature's footstep ("foe" or "calm"), or null: then it isn't heard
func step_voice(who: String) -> AudioStreamPlayer3D:
	var from := 0 if who == "foe" else POOL_STEPS - CALM_STEPS
	for i in range(from, POOL_STEPS):
		if not step_players[i].playing:
			return step_players[i]
	return null

## a voice that's done, or else the one that has played longest
func _free_or_oldest(pool: Array) -> Node:
	var best: Node = pool[0]
	for p in pool:
		if not p.playing:
			best = p
			break
		if int(_started.get(p, 0)) < int(_started.get(best, 0)):
			best = p
	_started[best] = Time.get_ticks_msec()
	return best

## how much this is a cave to walk in, 0..1: deep down, and bare stone round you rather than boards
func _cave_like() -> float:
	return float(_amb_state.get("depth", 0.0)) * smoothstep(0.5, 0.85, float(_amb_state.get("space", {}).get("hard", 1.0)))

func hushed() -> bool:
	return Time.get_ticks_msec() < _hush_until

func _hush(at: Vector3, st: AudioStream) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(at) < HUSH_RANGE:
		_hush_until = maxi(_hush_until, Time.get_ticks_msec() + mini(HUSH_MAX_MS, int(st.get_length() * 1000.0)))

const OVERHEAD := 0.2           # as "far" goes: within some forty blocks...
const OVERHEAD_VOL := 0.7       # ...and that recording is so much louder than the others (the player: "a tiny bit too loud")
var _tore := false              # the last thunder was that one: there's one take of it, so never twice running

## thunder near and far: right overhead it tears the sky open, near it cracks, from miles off only a low roll arrives. Inside it comes through the walls
## like the rain, and in a deep cave you barely feel it
func _thunder(d: Dictionary) -> Dictionary:
	var far := clampf(float(d.get("far", 0.0)), 0.0, 1.0)
	var space: Dictionary = _amb_state.get("space", {})
	var air := lerpf(0.08 + 0.6 * float(space.get("through", 1.0)), 1.0, outside(space))
	_tore = far <= OVERHEAD and not _tore
	var out := {"rec": "thunder_near" if _tore else ("thunder_far" if far > 0.5 else "thunder"), "bus": "Thunder",
		"vol": float(d.get("vol", 1.0)) * lerpf(1.0, 0.55, far) * air * (OVERHEAD_VOL if _tore else 1.0)}
	return d.merged(out, true)

## the sounds you live or die by: what hunts you, its warnings, explosions. For these it matters which side of a wall
## they're on, and only for these is it looked up (each time one starts)
func _behind(name: String, d: Dictionary) -> int:
	if not d.has("pos") or not (d.has("tell") or String(d.get("foot", "")) == "foe" or name == "boom"):
		return 0
	var walls_to = _amb_state.get("walls_to")
	if _amb_seen > 1.0 or not (walls_to is Callable) or not walls_to.is_valid():
		return 0
	return walls_to.call(d.pos + Vector3(0, 0.9 if d.has("foot") else 0.0, 0))

func play(name: String, d := {}) -> void:
	if name == "thunder":
		d = _thunder(d)
	var rec := recording_for(name, d)
	if d.has("rec") and takes.has(d.rec):
		rec[0] = d.rec
	if rec.is_empty() or not takes.has(rec[0]):
		return
	if (d.has("foot") or d.has("call")) and hushed():
		return
	var own: AudioStreamPlayer3D = null
	if d.has("foot"):
		own = step_voice(String(d.foot))
		if own == null:
			return
	elif d.has("tell"):
		own = _free_or_oldest(tell_players)
	var list: Array = takes[rec[0]]
	var i := deal(rec[0])
	var pitch: float = rec[1] * d.get("pitch", 1.0) * randf_range(0.93, 1.07)
	var vol_db := linear_to_db(max(rec[2] * d.get("vol", 1.0), 0.0001))
	if name == "step" and not d.has("foot") and not d.has("pos") and _amb_seen < 1.0:      # yours, nobody else's
		vol_db += linear_to_db(lerpf(1.0, CAVE_STEPS, _cave_like()))
	if d.has("pos"):
		var walls := _behind(name, d)
		vol_db += BEHIND_DB[walls]
		var p: AudioStreamPlayer3D = own if own != null else _free_or_oldest(players_3d)
		p.bus = "Behind" if walls > 0 else "SFX"
		if d.has("tell"):
			vol_db += linear_to_db(TELL_GAIN)
			_hush(d.pos, list[i])
		p.stream = list[i]; p.pitch_scale = pitch; p.volume_db = vol_db; p.global_position = d.pos; p.play()
	else:
		var p: AudioStreamPlayer = _free_or_oldest(players_2d)      # (in turn, a dozen steps cut far thunder short)
		last_2d = p
		p.bus = d.get("bus", "SFX")
		p.stream = list[i]; p.pitch_scale = pitch; p.volume_db = vol_db; p.play()
