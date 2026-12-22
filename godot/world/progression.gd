class_name Progression
extends Node
## The boss chain (docs/design/NEXT-UPDATE.md, section 1): each boss changes the world when it falls and opens the
## way to the next. This first piece holds the chain as data and the one change built so far; the others join as
## their bosses are built.
##
##   CHAIN        boss type -> {act, changes, unlocks}: what beating it does, in the words the toasts use.
##   gates        recipes.json carries the gates themselves: the Rift Key needs the Tyrant Heart (the Cinder Tyrant's
##                drop), so the sky opens only after the Emberdeep's boss. Keys already made stay usable, and a new
##                Effigy can call the Tyrant again for another heart, so old worlds are never locked out.
##   the Tyrant   when it falls, the lava sea around its arena crusts over: every lava block open to the air within
##                CRUST_RADIUS turns to basalt, ring by ring outward over a few seconds, with a hiss. You can walk
##                out over what was lava.
##   once         world.json "progress" {type: true} marks a change already made (a boss beaten again changes
##                nothing more; Dimensions keeps its own "bosses" record for the boss bar and spawns).
##
## main.gd owns one (main.progression) while a world is open: setup() after the dimensions exist.

const CRUST_RADIUS := 28
const CRUST_DEPTH := 6          # how far down from the kill height it looks for the lava surface
const CRUST_UP := 4             # and how far up
const CRUST_TIME := 6.0         # seconds for the crust to spread to the edge

const CHAIN := {
	"knight": {"act": 1, "changes": "", "unlocks": ""},
	"tyrant": {"act": 4, "changes": "The lava sea around you crusts over.",
		"unlocks": "Its heart is the core of a Rift Key: the way to the sky is open."},
	"wyrm": {"act": 5, "changes": "", "unlocks": ""},
}

var main: Node
var _crust: Array = []          # [x, y, z, at_seconds], sorted by time
var _t := 0.0

func _init() -> void:
	name = "Progression"

func setup(m: Node) -> void:
	main = m
	Events.on("mob_killed", _on_mob_killed)

func _exit_tree() -> void:
	Events.off("mob_killed", _on_mob_killed)

static func progress() -> Dictionary:
	if not Game.world_info.has("progress"):
		Game.world_info["progress"] = {}
	return Game.world_info["progress"]

static func done(type: String) -> bool:
	return bool(progress().get(type, false))

func _on_mob_killed(d: Dictionary) -> void:
	var type := String(d.get("type", ""))
	if not CHAIN.has(type) or done(type):
		return
	progress()[type] = true
	var step: Dictionary = CHAIN[type]
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	if type == "tyrant":
		start_crust(main.world, pos)
	for line in [String(step.changes), String(step.unlocks)]:
		if line != "":
			Events.emit_event("toast", {"text": line})

## the Tyrant's fall: lava open to the air around `at` turns to basalt, nearest first
func start_crust(w: VoxelWorld, at: Vector3) -> int:
	_crust.clear()
	_t = 0.0
	var cx := floori(at.x)
	var cy := floori(at.y)
	var cz := floori(at.z)
	for dz in range(-CRUST_RADIUS, CRUST_RADIUS + 1):
		for dx in range(-CRUST_RADIUS, CRUST_RADIUS + 1):
			var r := sqrt(float(dx * dx + dz * dz))
			if r > CRUST_RADIUS:
				continue
			for y in range(cy + CRUST_UP, cy - CRUST_DEPTH - 1, -1):
				if y < 1 or y >= Blocks.CH - 1:
					continue
				var x := cx + dx
				var z := cz + dz
				if w.get_block(x, y, z) == Blocks.LAVA and not Blocks.solid[w.get_block(x, y + 1, z)] == 1 \
						and w.get_block(x, y + 1, z) != Blocks.LAVA:
					_crust.append([x, y, z, r / CRUST_RADIUS * CRUST_TIME + randf() * 0.4])
					break
	_crust.sort_custom(func(a: Array, b: Array) -> bool: return float(a[3]) < float(b[3]))
	return _crust.size()

func _physics_process(dt: float) -> void:
	if _crust.is_empty() or main == null or main.world == null:
		return
	step_crust(main.world, dt)

## advances the crust by dt; returns how many blocks turned this step
func step_crust(w: VoxelWorld, dt: float) -> int:
	_t += dt
	var n := 0
	while not _crust.is_empty() and float(_crust[0][3]) <= _t:
		var c: Array = _crust.pop_front()
		var x := int(c[0])
		var y := int(c[1])
		var z := int(c[2])
		if w.get_block(x, y, z) == Blocks.LAVA and w.set_block(x, y, z, basalt()):
			n += 1
			if n == 1 or randf() < 0.04:
				Events.emit_event("sfx", {"name": "fizz", "pos": Vector3(x + 0.5, y + 1.0, z + 0.5), "vol": 0.6})
	return n

static func basalt() -> int:
	return int(Data.block_ids.get("BASALT", 61))

func crusting() -> bool:
	return not _crust.is_empty()
