class_name Soundscape
extends Node
## The space you're in, as a sound engineer would describe it: how big it is, how open, how hard its walls are.
## 32 feelers go out from the eye in fixed directions, one after another, a full turn every half second (about one a
## frame, so no frame does all the work), and each remembers what it last met. audio.gd shapes the echo from the
## result, which travels inside "audio_ambient" as "space".
##   open  0 sealed in … 1 nothing but sky     (a doorway or a window lets a little in)
##   size  0 a crawlspace … 1 a great cavern   (from the mean distance to what's around you)
##   hard  0 wool and hay … 1 bare stone       (what the walls give back)
## Beside them it learns what the rain is doing here:
##   leaves, stone, water   the share of the ground around you (or what stands on it) that the rain lands on
##   roof_wood, roof_stone  how loudly it drums on the roof over your head (a thin one loudest)
##   through                how much of the outdoors comes through what's over you: 1 one block … 0 a cave
## Only loaded chunks are read, and none is ever asked for: where the land isn't loaded yet a feeler counts as open.

const FEELERS := 32
const TURN := 0.5              # seconds for a full turn
const REACH := 32.0            # blocks; a wall further off than this no longer shapes the room
const JUMP := 6.0              # moved this far since the last frame (a portal, a respawn): feel the new place at once
const NEAR := 1.4              # mean distance of the tightest tunnel…
const FAR := 17.0              # …and of a great cavern, for "size"
## how much of a sound each kind of surface gives back (the block's sound material)
const SPOTS := 16              # places around you where the rain is watched landing, in the same half second
const SPOTS_OUT := 10.0        # blocks: as far as single drops are told apart
const SPOTS_UP := 14           # above and below you
const THICK := 8               # this many blocks overhead let nothing through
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
var _under := false                   # head under water: then water carries sound instead of stopping it
var _lands := PackedByteArray()       # per spot, what the rain lands on: 0 nothing that tells, 1 leaves, 2 stone, 3 water
var _over := {"roof_wood": 0.0, "roof_stone": 0.0, "through": 1.0}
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
	_lands.resize(SPOTS); _lands.fill(0)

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
	_under = world.get_block(floori(eye.x), floori(eye.y), floori(eye.z)) == Blocks.WATER
	for i in n:
		_feel(_next, eye)
		if _next % 2 == 0:
			_watch(_next / 2, eye)
		if _next == 1:
			_look_up(eye)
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
		if not _stops(world, x, y, z, id) or (_under and id == Blocks.WATER):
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

static func _stops(w: VoxelWorld, x: int, y: int, z: int, id: int) -> bool:
	var t := _through[id]
	return t == 0 or (t == 2 and (w.get_meta_at(x, y, z) & Blocks.DOOR_OPEN) == 0)

## what the rain lands on in one spot: the first thing on the way down (only near your own height: further off, it all
## runs together)
func _watch(i: int, eye: Vector3) -> void:
	var a := i * PI * (3.0 - sqrt(5.0))
	var r := SPOTS_OUT * sqrt((i + 0.5) / SPOTS)
	var x := floori(eye.x + cos(a) * r)
	var z := floori(eye.z + sin(a) * r)
	_lands[i] = 0
	var top := mini(floori(eye.y) + SPOTS_UP, Blocks.CH - 1)
	if not world.is_ready_at(x, z) or not is_open(world, x, top, z):
		return
	for y in range(top, maxi(top - 2 * SPOTS_UP, 0), -1):
		var id := world.get_block(x, y, z)
		if id == Blocks.AIR:
			continue
		if id == Blocks.WATER:
			_lands[i] = 3
		elif Blocks.sounds[id] == "grass" and (_through[id] == 1 or Blocks.opaque[id] == 0):
			_lands[i] = 1
		elif _hard[id] >= 0.9:
			_lands[i] = 2
		return

## what's straight overhead: the first block is the roof the rain drums on, and each one more swallows about half
func _look_up(eye: Vector3) -> void:
	var x := floori(eye.x)
	var z := floori(eye.z)
	var roof := -1
	var thick := 0
	for y in range(floori(eye.y) + 1, Blocks.CH):
		var id := world.get_block(x, y, z)
		if id == Blocks.AIR or not _stops(world, x, y, z, id):
			continue
		thick += 1
		if roof < 0:
			roof = id
		if thick >= THICK:
			break
	var through := 0.0 if thick >= THICK else pow(0.55, maxi(thick - 1, 0))
	_over = {"roof_wood": 0.0, "roof_stone": 0.0, "through": through}
	if roof < 0 or Blocks.is_liquid(roof):
		return
	if _hard[roof] >= 0.9:
		_over.roof_stone = through
	else:
		_over.roof_wood = through * (1.0 if Blocks.sounds[roof] == "wood" else 0.35)     # earth, hay and wool only thud

## how many blocks of wall stand between your ears and a sound, 0 to WALL_MOST. The clearer of two lines counts (to
## where the sound is and to just above it), so a step or a low wall in between doesn't hide what's right there
const WALL_MOST := 4
func walls_to(at: Vector3) -> int:
	if world == null or player == null:
		return 0
	var t := Perf.start()
	var eye := player.eye_position()
	var n := _walls(eye, at)
	if n > 0:
		n = mini(n, _walls(eye, at + Vector3(0, 1.0, 0)))
	Perf.add("sound", t)
	return n

func _walls(from: Vector3, to: Vector3) -> int:
	var far := from.distance_to(to)
	if far < 0.01 or far > 64.0:
		return 0
	var last := Vector3i(floori(from.x), floori(from.y), floori(from.z))
	var end := Vector3i(floori(to.x), floori(to.y), floori(to.z))
	var n := 0
	var steps := ceili(far * 3.0)
	for i in range(1, steps):
		var p := from.lerp(to, float(i) / steps)
		var c := Vector3i(floori(p.x), floori(p.y), floori(p.z))
		if c == last or c == end:
			continue
		last = c
		var id := world.get_block(c.x, c.y, c.z)
		if id != Blocks.AIR and not Blocks.is_liquid(id) and _stops(world, c.x, c.y, c.z, id):
			n += 1
			if n == WALL_MOST:
				break
	return n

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
	var out := {"open": 1.0, "size": 0.0, "hard": 0.0, "leaves": _lands.count(1) / float(SPOTS), "stone": _lands.count(2) / float(SPOTS),
		"water": _lands.count(3) / float(SPOTS)}
	if met > 0:
		out.open = 1.0 - float(met) / FEELERS
		out.size = clampf(log(far / met / NEAR) / log(FAR / NEAR), 0.0, 1.0)
		out.hard = back / met
	return out.merged(_over)
