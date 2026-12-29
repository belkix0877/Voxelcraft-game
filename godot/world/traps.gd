class_name Traps
extends Node
## Trap blocks at work, on the main thread (in the Barrows, and the same blocks in the player's own builds):
## - a pressure plate clicks when the player steps onto it; DART_DELAY later every dart wall that faces the
##   plate along a straight, open line (up to REACH blocks away, level with the plate or one block above it)
##   looses DARTS darts down that line. Keep walking and they miss; stop on the plate and they hit (3 damage
##   each; creative ignores them). Mining the plate disarms it, and so does blocking the line.
## - cracked stone bricks hold for HOLD seconds after the player stands on them (a crackle and a few chips),
##   then crumble away; each one that goes takes its cracked neighbours CHAIN seconds later, so a patch caves in
##   behind someone running across it. Jumping over, or sprinting, clears a Barrow's 3-wide patch.
## Emits "trap_sprung" {pos, kind: "darts" | "floor"} the first time a plate fires or a floor starts to go
## (BarrowManager puts a slime in a Barrow pit then).

const DART_DELAY := 0.4
const DARTS := 3
const DART_GAP := 0.15
const DART_SPEED := 24.0
const DART_DAMAGE := 3.0
const REACH := 9
const REARM := 1.5         # a plate fires again only after this long (and after you step off and on)
const HOLD := 0.6
const CHAIN := 0.25
const FOOT := 0.28         # half the player's footprint, for which blocks they stand on

var main: Node
var time := 0.0
var folk: Everybody = null               # you, and friends in this world
var _plate := {}                     # who (a Player) -> the plate under their feet
var _rearm := {}                      # plate -> time it can fire again
var _volleys: Array = []              # {due, from: Vector3, vel: Vector3}
var _crumble := {}                    # Vector3i -> time it gives way


func setup(m: Node) -> void:
	main = m
	folk = Everybody.new(m)


func _physics_process(dt: float) -> void:
	if main == null or main.world == null or main.player == null or not Game.simulating():
		return
	time += dt
	var w: VoxelWorld = main.world
	for who in folk.all():
		if bool(who.get("flying")): continue
		_check_plate(w, who.global_position, who)
		_check_floor(w, who.global_position)
	_run_volleys()
	_run_crumbles(w)


# ───────────────────────── darts ─────────────────────────

func _check_plate(w: VoxelWorld, p: Vector3, who = null) -> void:
	var c := Vector3i(floori(p.x), floori(p.y), floori(p.z))
	if w.get_block(c.x, c.y, c.z) != Blocks.PRESSURE_PLATE or p.y - c.y > 0.3:
		_plate.erase(who)
		return
	if c == _plate.get(who):
		return
	_plate[who] = c
	if float(_rearm.get(c, -1.0)) > time:
		return
	_rearm[c] = time + REARM
	trigger(c)


## a plate at c fires: the click now, the darts DART_DELAY later. Returns how many dart walls answered.
func trigger(c: Vector3i) -> int:
	Events.emit_event("sfx", {"name": "click", "by": "trap", "pos": Vector3(c) + Vector3(0.5, 0.1, 0.5), "pitch": 0.7})
	var walls := dart_walls_facing(main.world, c)
	for wl: Array in walls:
		var q: Vector3i = wl[0]
		var d: Vector2i = wl[1]
		var dist: int = wl[2]
		var dir := Vector3(d.x, 0, d.y)
		var from := Vector3(q) + Vector3(0.5, 0.5, 0.5) + dir * 0.56
		# a little lift so the dart is still level when it crosses the plate (arrows fall at 20 blocks/s²)
		var t := float(dist) / DART_SPEED
		var vel := dir * DART_SPEED + Vector3(0, 10.0 * t, 0)
		for j in DARTS:
			_volleys.append({"due": time + DART_DELAY + j * DART_GAP, "from": from, "vel": vel})
	if not walls.is_empty():
		Events.emit_event("trap_sprung", {"pos": c, "kind": "darts"})
	return walls.size()


## the dart walls that would hit a plate at c: [[wall Vector3i, the way it shoots Vector2i, distance], ...]
static func dart_walls_facing(w, c: Vector3i) -> Array:
	var out := []
	for fi in 4:
		var d: Vector2i = Blocks.FACING_DIR[fi]
		for dy in [0, 1]:
			for k in range(1, REACH + 1):
				var q := Vector3i(c.x + d.x * k, c.y + dy, c.z + d.y * k)
				var id: int = w.get_block(q.x, q.y, q.z)
				if id == Blocks.DART_WALL:
					var fd: Vector2i = Blocks.FACING_DIR[w.get_meta_at(q.x, q.y, q.z) & 3]
					if fd == -d:
						out.append([q, fd, k])
					break
				if Blocks.solid[id] == 1:
					break
	return out


func _run_volleys() -> void:
	if _volleys.is_empty():
		return
	var mm = main.get("mobs")
	for i in range(_volleys.size() - 1, -1, -1):
		var v: Dictionary = _volleys[i]
		if float(v.due) > time:
			continue
		_volleys.remove_at(i)
		if mm == null:
			continue
		var vel: Vector3 = v.vel
		vel += Vector3(randf_range(-0.35, 0.35), randf_range(-0.2, 0.2), randf_range(-0.35, 0.35))
		mm.launch_arrow(v.from, vel, "trap", DART_DAMAGE)


# ───────────────────────── crumbling floors ─────────────────────────

func _check_floor(w: VoxelWorld, p: Vector3) -> void:
	var y := floori(p.y - 0.05)
	if p.y - float(y + 1) > 0.05:
		return   # not standing on a block top (jumping, or between levels)
	for o: Vector2 in [Vector2(-FOOT, -FOOT), Vector2(FOOT, -FOOT), Vector2(-FOOT, FOOT), Vector2(FOOT, FOOT)]:
		var q := Vector3i(floori(p.x + o.x), y, floori(p.z + o.y))
		if _crumble.has(q) or w.get_block(q.x, q.y, q.z) != Blocks.CRACKED_BRICK:
			continue
		var first := _crumble.is_empty()
		_crumble[q] = time + HOLD
		var at := Vector3(q) + Vector3(0.5, 1.0, 0.5)
		Events.emit_event("sfx", {"name": "dig", "by": "trap", "mat": "stone", "pos": at, "pitch": 0.6, "vol": 1.3})
		Events.emit_event("vfx_burst", {"pos": at, "tile": Blocks.tex[Blocks.CRACKED_BRICK * 4], "n": 4})
		if first:
			Events.emit_event("trap_sprung", {"pos": q, "kind": "floor"})


func _run_crumbles(w) -> void:
	if _crumble.is_empty():
		return
	for q: Vector3i in _crumble.keys():
		if float(_crumble[q]) > time:
			continue
		_crumble.erase(q)
		if w.get_block(q.x, q.y, q.z) != Blocks.CRACKED_BRICK:
			continue   # mined, or already gone
		crumble(w, q)


## a cracked brick at q gives way (nothing drops) and its cracked neighbours follow CHAIN seconds later
func crumble(w, q: Vector3i) -> void:
	w.set_block(q.x, q.y, q.z, Blocks.AIR)
	var at := Vector3(q) + Vector3(0.5, 0.5, 0.5)
	Events.emit_event("sfx", {"name": "break", "by": "trap", "mat": "stone", "pos": at, "pitch": 0.8})
	Events.emit_event("vfx_burst", {"pos": at, "tile": Blocks.tex[Blocks.CRACKED_BRICK * 4], "n": 14})
	for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		var r := q + d
		if not _crumble.has(r) and w.get_block(r.x, r.y, r.z) == Blocks.CRACKED_BRICK:
			_crumble[r] = time + CHAIN


## (tests) runs the trap clock forward without a frame loop
func advance(dt: float) -> void:
	time += dt
	_run_volleys()
	if main != null and main.world != null:
		_run_crumbles(main.world)


func clear() -> void:
	_volleys.clear()
	_crumble.clear()
	_rearm.clear()
	_plate.clear()
