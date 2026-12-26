class_name Unseen
extends Node3D
## What you hear in the deep and never find: a cry far off, a growl, knocks, something dragged, a door where there is none.
## There's nothing there, and nothing comes of it. It's rare and it never comes on a beat (minutes apart, and only the
## minutes you spend in the dark, deep under the land, with nothing hunting you), and every one is heard before any comes
## twice, also over days: the world remembers which you've had. The player chose each recording (docs/SOUND_CREDITS.md).
##   cries     carry only where there's room: in large caves, two of them also down a long and narrow one
##   a pebble  skips to a stop in a large cave
##   two doors take turns
##   steps     your own: you stop, and they go on, two or three more at your pace, softer and softer, behind you
## The recordings hold their own distance and echo, so they play just as they are, from where the cave goes on.

const DARK := 5.0               # block light where you stand: beside your torches nothing is heard
const CALM := 25.0              # seconds after a blow, a warning or a shot
const HUNTED := 32.0            # nothing that hunts you may be this near
const LARGE := 0.48             # Soundscape's "size" from here on is a large cave (one spot in six in natural caves)
const LONG := 16.0              # blocks you could see down a narrow one
const STEPS := 9                # the last of KINDS: it has no recording, it's your own steps
## [recordings that take turns, where: "" anywhere, "large", "long" (large ones too)]
const KINDS := [[[0], "large"], [[1], "long"], [[2], "long"], [[3], ""], [[4], ""], [[5], ""], [[6, 9], ""], [[7], "large"], [[8], ""], [[], ""]]
const PLACED := 0.85            # as loud as it was recorded, both together: from its own place...
const ROUND := 0.4              # ...and a part of it from all round, or it would be in one ear only as soon as you turn aside
const BEHIND := 4.0             # blocks: how far back your steps go on
const AS_YOURS := 2.0           # so that a step from back there is as loud as your own, which have no place (measured)

var world: VoxelWorld
var player: Player
var mobs: MobManager
var heard := PackedInt32Array()       # per kind, how often in this world
var wait := 0.0                       # seconds of dark and quiet until the next
var voice: AudioStreamPlayer3D
var room: AudioStreamPlayer           # the same recording with no place
var feet: AudioStreamPlayer3D         # the steps that aren't yours: they go through the cave's echo as yours do
var _last := -1
var _quiet := 0.0                     # seconds since the last sign of a fight
var _listen := 0.0
var _armed := 0.0                     # > 0: it will be your steps, the next time you stop
var _never_stopped := false           # it was to be them, and you didn't
var _walk := {"n": 0, "at": 0.0, "pace": 0.5, "mat": "stone", "vol": 0.55, "way": Vector3.ZERO}
var _echo := []                       # when the steps that aren't yours fall, where, and how loud
var _t := 0.0

func setup(w: VoxelWorld, p: Player, saved = null) -> void:
	world = w
	player = p
	name = "Unseen"
	heard.resize(KINDS.size())
	wait = gap()
	if saved is Dictionary:
		var had = saved.get("heard", [])
		if had is Array:
			for i in mini(had.size(), KINDS.size()): heard[i] = clampi(int(had[i]), 0, 9999)
		wait = clampf(float(saved.get("wait", wait)), 0.0, 1200.0)
	voice = _voice("Ambient")
	room = AudioStreamPlayer.new()
	room.bus = "Ambient"
	add_child(room)
	feet = _voice("SFX")
	feet.unit_size = BEHIND
	Events.on("sfx", _hear)
	Events.on("player_damage", _fight)
	Events.on("player_struck_mob", _fight)

func _voice(bus: String) -> AudioStreamPlayer3D:
	var v := AudioStreamPlayer3D.new()
	v.bus = bus
	v.max_distance = 0.0
	v.attenuation_filter_cutoff_hz = 20500.0          # nothing is taken from the recording (the engine dulls what's soft)
	add_child(v)
	return v

func _exit_tree() -> void:
	Events.off("sfx", _hear)
	Events.off("player_damage", _fight)
	Events.off("player_struck_mob", _fight)

func to_dict() -> Dictionary:
	return {"heard": Array(heard), "wait": snappedf(wait, 0.1)}

## a minute now and then, sixteen at the most, five or six as a rule
static func gap() -> float:
	return 60.0 + 900.0 * pow(randf(), 1.6)

func _fight(_d) -> void:
	_quiet = 0.0
	hush()

## a fight breaks out: whatever it was falls silent, and your steps are only yours
func hush() -> void:
	_armed = 0.0
	_echo.clear()

func _hear(d: Dictionary) -> void:
	var n := String(d.get("name", ""))
	if d.has("tell") or n.begins_with("gun_") or n == "boom":
		_fight(d)
	elif n == "step" and not d.has("pos") and not d.has("foot") and player != null and player.on_ground:
		var since := _t - float(_walk.at)
		_walk.n = int(_walk.n) + 1 if since < 1.2 else 1
		if since > 0.15 and since < 1.2: _walk.pace = lerpf(float(_walk.pace), since, 0.5)
		_walk.at = _t
		_walk.mat = d.get("mat", "stone")
		_walk.vol = float(d.get("vol", 0.55))
		_walk.way = Vector3(player.vel.x, 0, player.vel.z).normalized()

## st: what weather.gd tells the sound system ("audio_ambient")
func update(dt: float, st: Dictionary) -> void:
	if player == null or world == null:
		return
	_t += dt
	_quiet += dt
	_go_on()
	if voice.playing and _quiet < CALM:
		voice.volume_db -= dt * 50.0
		room.volume_db -= dt * 50.0
		if voice.volume_db < -45.0:
			voice.stop()
			room.stop()
	_listen -= dt
	if _listen > 0.0:
		return
	_listen = 0.5
	if not Audio.in_a_cave(st) or _quiet < CALM or hunted() or world.approx_light(player.eye_position()).y > DARK:
		_armed = 0.0
		return
	wait = maxf(0.0, wait - 0.5)
	_armed = maxf(0.0, _armed - 0.5)
	if wait > 0.0 or _armed > 0.0 or voice.playing:
		return
	var cave := look(player.eye_position(), float(st.get("space", {}).get("size", 0.0)))
	var kind := choose(cave)
	if kind == STEPS:
		_armed = 40.0             # (you may not stop, or not walk at all: then it's something else)
		_never_stopped = true
		return
	_play(kind, cave)

func hunted() -> bool:
	if mobs == null:
		return false
	var at := player.eye_position()
	for m in mobs.mobs:
		# (what has no "chasing", a Warden for one, is never at peace with you)
		if m.hostile and m.alive() and m.get("chasing") != false and (m.body.pos as Vector3).distance_squared_to(at) < HUNTED * HUNTED:
			return true
	return false

## what kind of cave this is: {large, long, ways: [[direction, blocks]] the farthest first}
func look(eye: Vector3, size: float) -> Dictionary:
	var ways := []
	for i in 24:
		var a := i * TAU / 24.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var far := 0.0
		while far < 24.0:
			var p := eye + dir * (far + 0.6)
			var id := world.get_block(floori(p.x), floori(p.y), floori(p.z))
			if Blocks.solid[id] == 1: break
			far += 0.6
		ways.append([dir, far])
	ways.sort_custom(func(a, b): return a[1] > b[1])
	return {"large": size >= LARGE, "long": size >= LARGE or ways[0][1] >= LONG, "ways": ways}

## of all that this cave could hold, the least heard: so each once before any twice
func choose(cave: Dictionary) -> int:
	var least := 1 << 30
	var can := []
	for k in KINDS.size():
		if k == _last or (k == STEPS and _never_stopped) or (KINDS[k][1] != "" and not cave[KINDS[k][1]]):
			continue
		if heard[k] < least:
			least = heard[k]
			can.clear()
		if heard[k] == least:
			can.append(k)
	return can[randi() % can.size()]

func _play(kind: int, cave: Dictionary) -> void:
	var files: Array = KINDS[kind][0]
	var take: int = files[heard[kind] % files.size()]
	var list: Array = Audio.takes.get("unseen", [])
	if take >= list.size():
		return
	# from where the cave goes on, out of your sight if it can be
	var ahead := (player.look_dir() * Vector3(1, 0, 1)).normalized()
	var best: Vector3 = cave.ways[0][0]
	var most := -INF
	for w in cave.ways:
		var good: float = minf(w[1], 12.0) / 12.0 - 0.6 * ahead.dot(w[0]) + randf() * 0.3
		if good > most:
			most = good
			best = w[0]
	var far := randf_range(14.0, 20.0)
	voice.stream = list[take]
	voice.position = player.eye_position() + best * far
	voice.unit_size = far
	voice.volume_db = linear_to_db(PLACED)
	voice.pitch_scale = randf_range(0.95, 1.04)
	voice.play()
	room.stream = voice.stream
	room.volume_db = linear_to_db(ROUND)
	room.pitch_scale = voice.pitch_scale
	room.play()
	_had(kind)

func _had(kind: int) -> void:
	heard[kind] += 1
	_last = kind
	_never_stopped = false
	wait = gap()

## you stop, and they don't
func _go_on() -> void:
	var still := Vector2(player.vel.x, player.vel.z).length() < 0.4 and player.on_ground
	if _echo.is_empty():
		if _armed > 0.0 and still and int(_walk.n) >= 6 and _t - float(_walk.at) >= float(_walk.pace) and _t - float(_walk.at) < 1.2:
			var at: Vector3 = player.position - (_walk.way as Vector3) * BEHIND
			for i in 2 + randi() % 2:
				_echo.append({"t": _t + i * float(_walk.pace) * (1.0 + 0.08 * i), "at": at, "vol": float(_walk.vol) * Audio.CAVE_STEPS * db_to_linear(-3.0 * (i + 1))})
			_armed = 0.0
			_had(STEPS)
		return
	if not still:                  # you walk on: they were yours after all
		_echo.clear()
		return
	if _t >= float(_echo[0].t):
		var s: Dictionary = _echo.pop_front()
		var rec: Array = Audio.recording_for("step", {"mat": _walk.mat})
		if rec.is_empty() or not Audio.takes.has(rec[0]): return
		feet.stream = Audio.takes[rec[0]][Audio.deal(rec[0])]
		feet.position = s.at
		feet.pitch_scale = rec[1] * randf_range(0.93, 1.07)
		feet.volume_db = linear_to_db(maxf(rec[2] * float(s.vol) * AS_YOURS, 0.0001))
		feet.play()
