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
##   the Thornback (act 2) is called with a Bramble Horn (use_horn): in the Overworld, once the Barrow Knight has
##                fallen (worlds from before the Barrows have no Knight: there the horn is enough), on open ground near you. When it falls the meadow around it bursts into bloom: flowers and
##                tall grass spring up on the open grass within BLOOM_RADIUS, nearest first.
##   and then     your journal and map point to the nearest Drowned Hollow (hollow_hint), in worlds that have them.
##   the Mire Warden (act 3): when it falls the marsh over its hall turns back into meadow, from the pool outward: grass
##                over the mud, flowers, and leaves on the dead trees (start_meadow).
##   once         world.json "progress" {type: true} marks a change already made (a boss beaten again changes
##                nothing more; Dimensions keeps its own "bosses" record for the boss bar and spawns).
##
## main.gd owns one (main.progression) while a world is open: setup() after the dimensions exist.

const CRUST_RADIUS := 28
const CRUST_DEPTH := 6          # how far down from the kill height it looks for the lava surface
const CRUST_UP := 4             # and how far up
const CRUST_TIME := 6.0         # seconds for the crust to spread to the edge
const BLOOM_RADIUS := 20
const BLOOM_TIME := 6.0
const BLOOM_SHARE := 0.55       # of the open grass around it, how much gets a flower or tall grass

const CHAIN := {
	"knight": {"act": 1, "changes": "", "unlocks": "People dare to settle again: a village could grow now. Then a Bramble Horn would call something bigger out of the wild."},
	"thornback": {"act": 2, "changes": "The meadow around you bursts into bloom.", "unlocks": ""},   # and hollow_hint()
	"warden": {"act": 3, "changes": "Far above, the marsh is turning green.", "unlocks": "Its core still glows. Iron and glass would hold it."},
	"tyrant": {"act": 4, "changes": "The lava sea around you crusts over.",
		"unlocks": "Its heart is the core of a Rift Key: the way to the sky is open."},
	"wyrm": {"act": 5, "changes": "For the first time in an age, the wind between the islands is still.", "unlocks": ""},
}

var main: Node
var _crust: Array = []          # [x, y, z, at_seconds, block it must still be, block it becomes], sorted by time
var _t := 0.0

func _init() -> void:
	name = "Progression"

func setup(m: Node) -> void:
	main = m
	Events.on("mob_killed", _on_mob_killed)

func _exit_tree() -> void:
	Events.off("mob_killed", _on_mob_killed)

## a change still spreading stops when you leave: its places belong to the world you left
## (Dimensions.travel calls this as it leaves)
func clear() -> void:
	_crust.clear()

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
	elif type == "thornback":
		start_bloom(main.world, pos)
		if not hollow_hint(main.world, pos) and not beaten("tyrant"):
			Events.emit_event("toast", {"text": "The next one sleeps in the Emberdeep. An Ember Effigy would wake it there."})
	elif type == "warden":
		start_meadow(main.world, pos)
	for line in [String(step.changes), String(step.unlocks), _what_is_left(type)]:
		if line != "":
			Events.emit_event("toast", {"text": line})

## a boss beaten in this world (Dimensions' record also knows the ones from before the chain)
func beaten(type: String) -> bool:
	return done(type) or bool((Game.world_info.get("bosses", {}) as Dictionary).get(type, false))

## the end of the chain: a last word when the last of them falls, whichever it is; and when the Wyrm falls, which looks
## like the end, the name of the first one still about
func _what_is_left(type: String) -> String:
	var gen: int = main.world.gen_version if main != null and main.world != null else 1
	for t in CHAIN:
		if gen < int(FIRST_GEN.get(t, 1)) or beaten(t):
			continue
		return "But something old still stirs: %s." % String(MobManager.defs().get(t, {}).get("name", t)) if type == "wyrm" else ""
	Events.emit_event("sfx", {"name": "chime", "pitch": 0.7})
	return "Every old power has fallen. This world is yours now."

const FIRST_GEN := {"knight": 2, "warden": 3}   # world generations without a boss's home don't count it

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
					_crust.append([x, y, z, r / CRUST_RADIUS * CRUST_TIME + randf() * 0.4, Blocks.LAVA, basalt()])
					break
	_crust.sort_custom(func(a: Array, b: Array) -> bool: return float(a[3]) < float(b[3]))
	return _crust.size()

## the Thornback's fall: open grass around `at` sprouts flowers and tall grass, nearest first
func start_bloom(w: VoxelWorld, at: Vector3) -> int:
	_crust.clear()
	_t = 0.0
	var grass := int(Data.block_ids.get("GRASS", 1))
	var plants := [int(Data.block_ids.get("RED_FLOWER", 31)), int(Data.block_ids.get("YELLOW_FLOWER", 32)),
		int(Data.block_ids.get("BLUE_FLOWER", 33)), Blocks.TALL_GRASS, Blocks.TALL_GRASS, Blocks.TALL_GRASS]
	var cx := floori(at.x)
	var cy := floori(at.y)
	var cz := floori(at.z)
	for dz in range(-BLOOM_RADIUS, BLOOM_RADIUS + 1):
		for dx in range(-BLOOM_RADIUS, BLOOM_RADIUS + 1):
			var r := sqrt(float(dx * dx + dz * dz))
			if r > BLOOM_RADIUS or randf() > BLOOM_SHARE:
				continue
			for y in range(cy + 6, cy - 7, -1):
				if y < 1 or y >= Blocks.CH - 1:
					continue
				var x := cx + dx
				var z := cz + dz
				var below := w.get_block(x, y - 1, z)
				if below == grass and w.get_block(x, y, z) == Blocks.AIR:
					_crust.append([x, y, z, r / BLOOM_RADIUS * BLOOM_TIME + randf() * 0.5, Blocks.AIR, plants[randi() % plants.size()]])
					break
				if below != Blocks.AIR and Blocks.solid[below] == 1:
					break       # the ground here isn't grass: leave it
	_crust.sort_custom(func(a: Array, b: Array) -> bool: return float(a[3]) < float(b[3]))
	return _crust.size()

## the Warden's fall: the marsh over its hall turns green again, from the pool outward
func start_meadow(w: VoxelWorld, at: Vector3) -> int:
	_crust.clear()
	_t = 0.0
	if w.gen == null or w.gen.gen_version < 3 or w.gen.structures == null:
		return 0
	var h: Dictionary = w.gen.structures.hollows.nearest(at.x, at.z, Hollows.R + 8.0)
	if h.is_empty():
		return 0
	var grass := int(Data.block_ids.get("GRASS", 1))
	var plants := [int(Data.block_ids.get("RED_FLOWER", 31)), int(Data.block_ids.get("YELLOW_FLOWER", 32)),
		int(Data.block_ids.get("BLUE_FLOWER", 33)), Blocks.TALL_GRASS, Blocks.TALL_GRASS, Blocks.TALL_GRASS]
	var pool: Vector2i = h.pool
	var m := Hollows.MARSH
	for dz in range(-m, m + 1):
		for dx in range(-m, m + 1):
			var r := Vector2(dx, dz).length()
			if r > m or r < 3.5:
				continue
			var x := pool.x + dx
			var z := pool.y + dz
			var y := w.gen.surface_height(x, z)
			var ground := w.get_block(x, y - 1, z)
			var when := r / m * BLOOM_TIME + randf() * 0.5
			if ground in [Hollows.CLAY, Hollows.GRAVEL, Hollows.MOSSY_COBBLE, Hollows.DIRT] and w.get_block(x, y, z) in [Blocks.AIR, Hollows.DEAD_BUSH]:
				_crust.append([x, y - 1, z, when, ground, grass])
			elif ground != grass:
				continue
			if randf() < BLOOM_SHARE:
				_crust.append([x, y, z, when + 0.3, w.get_block(x, y, z) if w.get_block(x, y, z) == Hollows.DEAD_BUSH else Blocks.AIR, plants[randi() % plants.size()]])
	# the dead trees come into leaf
	var leaves := int(Data.block_ids.get("PINE_LEAVES", 28))
	for tp: Vector2i in h.trees:
		var y := w.gen.surface_height(tp.x, tp.y)
		var top := y
		while top < y + 12 and w.get_block(tp.x, top, tp.y) == Hollows.PINE_LOG:
			top += 1
		if top - y < 5:             # the short ones stay stumps
			continue
		for dy in range(-2, 2):
			var reach := 2 if dy < 0 else 1
			for dz in range(-reach, reach + 1):
				for dx in range(-reach, reach + 1):
					if absi(dx) == reach and absi(dz) == reach and reach == 2:
						continue
					_crust.append([tp.x + dx, top + dy, tp.y + dz, BLOOM_TIME + 0.4 * (dy + 2) + randf() * 0.6, Blocks.AIR, leaves])
	_crust.sort_custom(func(a: Array, b: Array) -> bool: return float(a[3]) < float(b[3]))
	return _crust.size()

const HINT_RANGE := 2400.0

## the Thornback's fall wakes something, and a town's map maker could chart it for you. In a world whose Knight had fallen
## before villages could grow, your journal gets a rumour of the nearest Drowned Hollow, and your map a
## search circle (as for the Barrows villagers tell you of). Not of one whose Warden you've already beaten
func hollow_hint(w: VoxelWorld, at: Vector3) -> bool:
	if w.gen == null or w.gen.gen_version < 3 or w.gen.structures == null:
		return false
	var hl: Hollows = w.gen.structures.hollows
	var hm = main.get("hollows") if main != null else null
	var h := hl.nearest(at.x, at.z, HINT_RANGE, hm.down if hm != null else {})
	if h.is_empty():
		return false
	var pool: Vector2i = h.pool
	# where villages grow into towns it's their map makers who know the place (world/charts.gd)
	var towns = main.get("towns") if main != null else null
	if towns != null and not towns.old:
		Events.emit_event("barrow_rumour", {"kind": "marsh", "rx": 0, "rz": 0, "hr": 0,
			"text": "A green light has woken under a marsh of dead trees, far from here. A town's map maker would know where."})
		return true
	var way := Barrows.direction_word(pool.x - at.x, pool.y - at.z)
	var a := float(posmod(int(h.rx) * 7 + int(h.rz) * 13, 16)) / 16.0 * TAU
	Events.emit_event("barrow_rumour", {"kind": "hollow", "rx": int(h.rx), "rz": int(h.rz), "x": pool.x, "z": pool.y,
		"text": "Far to the %s, a green light has woken under a marsh of dead trees." % way,
		"hx": pool.x + roundi(sin(a) * 20.0), "hz": pool.y + roundi(cos(a) * 20.0), "hr": Barrows.HINT_RADIUS})
	return true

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
		var was := int(c[4])
		if w.get_block(x, y, z) == was and w.set_block(x, y, z, int(c[5])):
			n += 1
			if n == 1 or randf() < 0.04:
				Events.emit_event("sfx", {"name": "fizz" if was == Blocks.LAVA else "pop", "pos": Vector3(x + 0.5, y + 1.0, z + 0.5), "vol": 0.6 if was == Blocks.LAVA else 0.35})
	return n

static func basalt() -> int:
	return int(Data.block_ids.get("BASALT", 61))

func crusting() -> bool:
	return not _crust.is_empty()

## the Bramble Horn: calls the Thornback onto open ground near you, in the Overworld, once the Knight has fallen.
## Returns the boss, or null (with a toast saying why) if it can't come.
func use_horn(ix) -> Mob:   # an Interaction (or anything with inv and selected)
	var dims = main.dims
	if dims == null or dims.dim != Dims.OVER:
		Events.emit_event("toast", {"text": "The horn's call dies away: the Thornback lives in the Overworld", "kind": "warn"})
		return null
	# a world from before the Barrows (gen 1) has no Knight to beat: there the horn is enough
	if main.world.gen_version >= 2 and not (done("knight") or bool(dims.bosses_beaten().get("knight", false))):
		Events.emit_event("toast", {"text": "Nothing answers yet. Beat the Barrow Knight first", "kind": "warn"})
		return null
	# and one village at least has to have grown up (not in worlds whose Knight had fallen before they could)
	var towns = main.get("towns")
	if main.world.gen_version >= 2 and towns != null and not towns.old and not done("thornback") and not towns.grown():
		Events.emit_event("toast", {"text": "Something listens, far off, and turns away. Help a village grow first: your Journal says how", "kind": "warn"})
		return null
	for m in main.mobs.mobs:
		if m.type == "thornback" and m.alive():
			Events.emit_event("toast", {"text": "The Thornback is already here", "kind": "warn"})
			return null
	var p: Player = main.player
	var d := p.look_dir()
	var hd := Vector2(d.x, d.z)
	hd = hd.normalized() if hd.length_squared() > 1e-4 else Vector2(0, -1)
	# it bursts out of the undergrowth 10 blocks ahead, or the nearest free spot 8-14 blocks away, at about your height
	var ahead := Vector2(p.position.x, p.position.z) + hd * 10.0
	var spots: Array[Vector2i] = []
	for ox in range(-14, 15):
		for oz in range(-14, 15):
			var r := Vector2(ox, oz).length()
			if r >= 8.0 and r <= 14.0:
				spots.append(Vector2i(floori(p.position.x) + ox, floori(p.position.z) + oz))
	spots.sort_custom(func(u: Vector2i, v: Vector2i) -> bool:
		return ahead.distance_squared_to(Vector2(u) + Vector2(0.5, 0.5)) < ahead.distance_squared_to(Vector2(v) + Vector2(0.5, 0.5)))
	for c in spots:
		var y := Dimensions.tyrant_room(main.world, c.x, floori(p.position.y), c.y)
		if y >= 0:
			var at := Vector3(c.x + 0.5, y, c.y + 0.5)
			Events.emit_event("sfx", {"name": "roar", "pos": at, "vol": 0.8, "pitch": 0.6})
			var boss: Mob = dims.spawn_boss("thornback", at)
			if boss != null and not p.creative:
				ix.inv.slots[ix.selected] = null
				ix.inv.changed()
			return boss
	Events.emit_event("toast", {"text": "There's no room for the Thornback here. Try open ground", "kind": "warn"})
	return null
