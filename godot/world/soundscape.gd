class_name Soundscape
extends Node
## The space you're in, as a sound engineer would describe it: how big it is, how open, how hard its walls are.
## 32 feelers go out from the eye in fixed directions, one after another, a full turn every half second (about one a
## frame, so no frame does all the work), and each remembers what it last met. audio.gd shapes the echo from the
## result, which travels inside "audio_ambient" as "space".
##   open  0 sealed in … 1 nothing but sky     (a doorway or a window lets a little in)
##   size  0 a crawlspace … 1 a great cavern   (from the mean distance to what's around you)
##   hard  0 wool and hay … 1 bare stone       (what the walls give back)
## Only loaded chunks are read, and none is ever asked for: where the land isn't loaded yet a feeler counts as open.

const FEELERS := 32
const TURN := 0.5              # seconds for a full turn
const REACH := 32.0            # blocks; a wall further off than this no longer shapes the room
const JUMP := 6.0              # moved this far since the last frame (a portal, a respawn): feel the new place at once
const NEAR := 1.4              # mean distance of the tightest tunnel…
const FAR := 17.0              # …and of a great cavern, for "size"
## how much of a sound each kind of surface gives back (the block's sound material)
const HARD := {"stone": 1.0, "metal": 1.0, "glass": 0.9, "water": 0.85, "lava": 0.6, "wood": 0.45, "gravel": 0.35,
	"sand": 0.25, "grass": 0.2, "snow": 0.1, "cloth": 0.05}

var world: VoxelWorld
var player: Player
var _dirs := PackedVector3Array()
var _dist := PackedFloat32Array()     # how far each feeler got; -1 = out into the open
var _back := PackedFloat32Array()     # what the surface it met gives back
var _next := 0
var _due := 0.0
var _at := Vector3.INF
static var _hard := PackedFloat32Array()     # per block id
static var _through := PackedByteArray()     # per block id: 1 = sound passes (air, leaves, plants, torches), 2 = a door

func setup(w: VoxelWorld, p: Player) -> void:
	world = w
	player = p
	name = "Soundscape"
	_learn_blocks()
	_dirs = directions()
	_dist.resize(FEELERS); _dist.fill(-1.0)
	_back.resize(FEELERS); _back.fill(0.0)

static func _learn_blocks() -> void:
	if _hard.size() == Blocks.count:
		return
	_hard.resize(Blocks.count)
	_through.resize(Blocks.count)
	for id in Blocks.count:
		_hard[id] = float(HARD.get(Blocks.sounds[id], 0.5))
		# leaves are a cube of small gaps: a wood is not a room
		var leaves := Blocks.layer[id] == 1 and Blocks.model[id] == Blocks.M_CUBE and Blocks.sounds[id] == "grass"
		_through[id] = 2 if Blocks.shape[id] == Blocks.S_DOOR else (1 if leaves or (Blocks.solid[id] == 0 and Blocks.model[id] != Blocks.M_LIQUID) else 0)

## evenly spread over everything but the floor (there's always a floor, so it says nothing about the room): from a
## little below level to straight up. Stepped so that one after another they point to very different sides, and a
## room is roughly known long before the turn is done.
static func directions() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in FEELERS:
		var k := (i * 13) % FEELERS
		var y := lerpf(-0.2, 0.98, (k + 0.5) / FEELERS)
		var a := k * PI * (3.0 - sqrt(5.0))
		var r := sqrt(1.0 - y * y)
		out.append(Vector3(cos(a) * r, y, sin(a) * r))
	return out

func _process(dt: float) -> void:
	if world == null or player == null or not Game.simulating():
		return
	var t := Perf.start()
	step(player.eye_position(), dt)
	Perf.add("sound", t)

func step(eye: Vector3, dt: float) -> void:
	if not world.is_ready_at(floori(eye.x), floori(eye.z)):
		return
	var n := FEELERS
	if eye.distance_to(_at) < JUMP:
		_due = minf(_due + dt * FEELERS / TURN, 4.0)     # after a slow frame it catches up over the next few
		n = int(_due)
		_due -= n
	_at = eye
	for i in n:
		_feel(_next, eye)
		_next = (_next + 1) % FEELERS

## one feeler: straight through the blocks to the first one that stops sound
func _feel(i: int, eye: Vector3) -> void:
	var dir := _dirs[i]
	var x := floori(eye.x); var y := floori(eye.y); var z := floori(eye.z)
	var sx := 1 if dir.x > 0.0 else -1; var sy := 1 if dir.y > 0.0 else -1; var sz := 1 if dir.z > 0.0 else -1
	var ix := absf(1.0 / dir.x) if absf(dir.x) > 1e-6 else 1e30
	var iy := absf(1.0 / dir.y) if absf(dir.y) > 1e-6 else 1e30
	var iz := absf(1.0 / dir.z) if absf(dir.z) > 1e-6 else 1e30
	var tx := (float(x + 1) - eye.x if sx > 0 else eye.x - float(x)) * ix
	var ty := (float(y + 1) - eye.y if sy > 0 else eye.y - float(y)) * iy
	var tz := (float(z + 1) - eye.z if sz > 0 else eye.z - float(z)) * iz
	while true:
		var t: float
		if tx < ty and tx < tz:
			t = tx; tx += ix; x += sx
		elif ty < tz:
			t = ty; ty += iy; y += sy
		else:
			t = tz; tz += iz; z += sz
		if t > REACH:
			break
		if y >= Blocks.CH:
			_dist[i] = -1.0
			return
		var id := world.get_block(x, y, z)
		var pass_through := _through[id]
		if pass_through == 1 or (pass_through == 2 and (world.get_meta_at(x, y, z) & Blocks.DOOR_OPEN) != 0):
			continue
		_dist[i] = t
		_back[i] = _hard[id]
		return
	# nothing within reach: under the sky (or over land that isn't loaded) that's open, underground it's a far wall
	if is_open(world, x, y, z):
		_dist[i] = -1.0
	else:
		_dist[i] = REACH
		_back[i] = 1.0

static func is_open(w: VoxelWorld, x: int, y: int, z: int) -> bool:
	if not w.is_ready_at(x, z):
		return true
	var c: Chunk = w.chunks[Vector2i(x >> 4, z >> 4)]
	return y > c.heights[(x & 15) + (z & 15) * Blocks.CS]

func space() -> Dictionary:
	var met := 0
	var far := 0.0
	var back := 0.0
	for i in FEELERS:
		if _dist[i] >= 0.0:
			met += 1
			far += _dist[i]
			back += _back[i]
	if met == 0:
		return {"open": 1.0, "size": 0.0, "hard": 0.0}
	return {"open": 1.0 - float(met) / FEELERS, "size": clampf(log(far / met / NEAR) / log(FAR / NEAR), 0.0, 1.0), "hard": back / met}
