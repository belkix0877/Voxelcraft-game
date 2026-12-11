extends Node
## Sound effects: the recorded CC0 takes in assets/sounds (<name>_<n>.mp3), chosen by the
## assets/data/audio.json map. Gameplay emits "sfx" {name, mat?, pos?, vol?, pitch?} on the event bus.
## Random take (never the same twice in a row), slight pitch variation, 3D placement, pooled players.

const SOUND_DIR := "res://assets/sounds/"
const POOL_2D := 12
const POOL_3D := 24

var takes := {}          # recording name -> [AudioStream]
var last_take := {}
var map := {}
var players_2d: Array[AudioStreamPlayer] = []
var players_3d: Array[AudioStreamPlayer3D] = []
var next_2d := 0
var next_3d := 0

func _ready() -> void:
	for bus in ["SFX", "Music", "Ambient"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	map = Data.tables.get("audio", {})
	_load_takes()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new(); p.bus = "SFX"; add_child(p); players_2d.append(p)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new(); p.bus = "SFX"; p.unit_size = 6.0; p.max_distance = 40.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p); players_3d.append(p)
	Events.on("sfx", func(d): play(d.get("name", ""), d))
	Events.on("setting_changed", func(d): if d.key in ["master", "sfx", "music", "ambient"]: apply_volumes())
	apply_volumes()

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

## which recording plays for a game sound: [recording, pitch, volume] or []
func recording_for(name: String, d: Dictionary) -> Array:
	if name in ["step", "dig", "break", "place"]:
		var mats: Dictionary = map.get("materials", {}).get(name, {})
		var rec = mats.get(d.get("mat", "stone"), "")
		if rec == "":
			return []
		var vol: float = map.get("volume", {}).get(name, 1.0)
		return [rec, 0.8 if name == "break" and String(rec).begins_with("step_") else 1.0, vol]
	if name == "door":
		return [map.get("doors", {}).get("open" if d.get("open", false) else "close", ""), 1.0, 0.9]
	var n = map.get("names", {}).get(name, null)
	return n if n is Array else []

func play(name: String, d := {}) -> void:
	var rec := recording_for(name, d)
	if rec.is_empty() or not takes.has(rec[0]):
		return
	var list: Array = takes[rec[0]]
	var i := randi() % list.size()
	if list.size() > 1 and i == last_take.get(rec[0], -1):
		i = (i + 1) % list.size()
	last_take[rec[0]] = i
	var pitch: float = rec[1] * d.get("pitch", 1.0) * randf_range(0.93, 1.07)
	var vol_db := linear_to_db(max(rec[2] * d.get("vol", 1.0), 0.0001))
	if d.has("pos"):
		var p := players_3d[next_3d]; next_3d = (next_3d + 1) % POOL_3D
		p.stream = list[i]; p.pitch_scale = pitch; p.volume_db = vol_db; p.global_position = d.pos; p.play()
	else:
		var p := players_2d[next_2d]; next_2d = (next_2d + 1) % POOL_2D
		p.stream = list[i]; p.pitch_scale = pitch; p.volume_db = vol_db; p.play()
