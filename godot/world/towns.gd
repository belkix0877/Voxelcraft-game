class_name Towns
extends RefCounted
## Villages that grow because you help them (docs/design/NEXT-UPDATE.md, section 2). It comes from what you do for them, and
## not from waiting.
##
##   names     every village has one. You learn it as you walk in
##   homes     a closed room with a door, a light and a bed, anywhere in a village: somebody hears of it and moves in, one at a
##             dawn, as long as the land isn't wearing out (world/care.gd). What stands in the room draws its people: a furnace
##             a smith, a workbench or books a builder, wool a shepherd, hay a farmer. Without any of them comes who is needed
##   hamlet    once you've traded there
##   town      twelve people and more, a wall round the middle (world/town_wall.gd) and a map maker, who wants to live high up:
##             they chart places for you (world/charts.gd), and what you draw up can be twice as big (docs/design/TOWNS.md)
##   village   GROWS more people than it had (and at least LEAST), the Barrow Knight beaten and the land doing well. Its people
##             each have one more thing to trade, no monster comes up in its streets, and the Bramble Horn is answered
##
## Take away the bed, the door, the light or a wall, and whoever lives there moves on at the next dawn. A bed you sleep in
## yourself is yours. What a village has become it stays.

const REACH := Structures.VILLAGE_REACH
const ROOM := 520                        # cells of air a home can have: two floors of nine by nine
const EACH := 24                         # and as many for every bed in it: the smallest hut is one home, however many beds you put there
const GROWS := 2
const LEAST := 6
const SAFE := 36.0                       # no monster comes up this near the well of a village
const NEW := 1000                        # the people who moved in are numbered from here (Villager.vi)
const FULL := 12                         # a town has so many people, and
const GROWS_ON := 4                      # so many more than lived there before you came
const SAFE_TOWN := 56.0
const VIEW := 6                          # a map maker wants glass so far above the door
static var RANKS := ["", "hamlet", "village", "town"]
# (static var, not const: jobs read these. See test_worker_tables_not_read_only)
static var FIRST := ["Alder", "Apple", "Ash", "Barley", "Birch", "Briar", "Brook", "Clover", "Cob", "Dove", "Elder", "Fallow", "Fern", "Goose", "Hazel",
	"Honey", "Kettle", "Lark", "Linden", "Mallow", "Meadow", "Miller", "Nettle", "Oat", "Plum", "Quill", "Rush", "Tansy", "Thatch", "Wren"]
static var LAST := ["bank", "barrow", "beck", "bridge", "combe", "cote", "croft", "den", "field", "ford", "garth", "ham", "hurst", "ley", "mere", "stead",
	"stoke", "thorpe", "well", "wick"]

var world: VoxelWorld
var player: Player
var survival = null                      # Survival: the bed you sleep in is yours
var care: Care
var mobs: MobManager
var charts: Charts                       # what the map makers know
var here := true                         # you are in the Overworld
var today := 0.0
## village id -> {"x", "z", "name", "rank", "base": who lived there before you came, "people": [{prof, x, y, z, vi, bed}], "next": number}
var known := {}
var beds := {}                           # village id -> {Vector3i: what it lacks, "" for a home (see lacks())}
var old := false                         # a world whose Knight had fallen before villages could grow: the horn works there as ever
var _dawn := -1
var _t := 0.0
var _seen := 0
var _hurry := 0.0                        # something was just built or taken away here: look soon
var _queue: Array = []                   # [village, bed] to look at again
var _wall: TownWall = null               # being walked round just now
var _wall_of := ""
var _wall_t := 0.0                       # until the next walk
var _fresh := {}                         # beds you have just put down: you're told what they lack

func _init(w: VoxelWorld, saved = null) -> void:
	world = w
	charts = Charts.new(w, self, saved.get("charts") if saved is Dictionary else null)
	if saved is Dictionary:
		old = bool(saved.get("old", false))
		_dawn = int(saved.get("dawn", -1))
		var all = saved.get("known", {})
		if all is Dictionary:
			for id in all:
				var s = all[id]
				if not s is Dictionary: continue
				var k := {"x": int(s.get("x", 0)), "z": int(s.get("z", 0)), "name": String(s.get("name", name_of(id))), "rank": clampi(int(s.get("rank", 0)), 0, RANKS.size() - 1),
					"base": int(s.get("base", 0)), "people": [], "next": int(s.get("next", NEW)),
					"wall": bool(s.get("wall", false)), "gap": String(s.get("gap", "")) if s.get("gap", "") is String else ""}
				for p in s.get("people", []):
					if p is Array and p.size() >= 8:
						k.people.append({"prof": String(p[0]), "x": float(p[1]), "y": int(p[2]), "z": float(p[3]), "vi": int(p[4]), "bed": Vector3i(int(p[5]), int(p[6]), int(p[7]))})
				known[String(id)] = k
				beds[String(id)] = {}
				for b in s.get("homes", []):
					if b is Array and b.size() == 3: beds[String(id)][Vector3i(int(b[0]), int(b[1]), int(b[2]))] = ""
	for e in _events(): Events.on(e, _events()[e])

func _events() -> Dictionary:
	return {"block_placed": _on_built, "block_broken": _on_built, "villager_trade": _on_trade}

## before the world closes
func stop() -> void:
	for e in _events(): Events.off(e, _events()[e])
	charts.stop()
	if _wall != null: _wall.finish()
	_wall = null
	if world != null and world.gen != null and world.gen.structures != null: world.gen.structures.newcomers = {}

func to_dict() -> Dictionary:
	var all := {}
	for id: String in known:
		var k: Dictionary = known[id]
		var homes := []
		for b: Vector3i in beds.get(id, {}):
			if beds[id][b] == "": homes.append([b.x, b.y, b.z])
		all[id] = {"x": k.x, "z": k.z, "name": k.name, "rank": k.rank, "base": k.base, "next": k.next, "homes": homes, "wall": k.wall, "gap": k.gap,
			"people": k.people.map(func(p: Dictionary) -> Array: return [p.prof, p.x, p.y, p.z, p.vi, p.bed.x, p.bed.y, p.bed.z])}
	return {"known": all, "dawn": _dawn, "old": old, "charts": charts.to_dict()}

static func name_of(id: String) -> String:
	var h := absi(hash("town " + id))
	return String(FIRST[h % FIRST.size()]) + String(LAST[(h / 97) % LAST.size()])

# ── who lives where ──
## the people who moved in stand in Structures.residents() with everybody else, so they're there when you come, make their
## rounds, grumble, leave and come home like all the others
func _tell_structures() -> void:
	if world == null or world.gen == null or world.gen.structures == null: return
	_told = weakref(world.gen)
	var all := {}
	for id: String in known:
		if not known[id].people.is_empty(): all[id] = known[id].people
	world.gen.structures.newcomers = all

func lives(id: String, vi: int) -> bool:
	return known.has(id) and (known[id].people as Array).any(func(p: Dictionary) -> bool: return p.vi == vi)

## how many people a village has today
func people(id: String) -> int:
	if not known.has(id): return 0
	var away: int = maxi(0, (care.gone.get(id, [0]) as Array).size() - 1) if care != null else 0
	return int(known[id].base) + (known[id].people as Array).size() - away

func rank(id: String) -> int:
	return int(known[id].rank) if known.has(id) else 0

## one village at least has grown up
func grown() -> bool:
	return known.values().any(func(k: Dictionary) -> bool: return int(k.rank) >= 2)

func safe(x: float, z: float) -> bool:
	for k: Dictionary in known.values():
		if int(k.rank) >= 2 and Vector2(k.x - x, k.z - z).length() < (SAFE if int(k.rank) == 2 else SAFE_TOWN): return true
	return false

## one village at least is a town
func has_town() -> bool:
	return known.values().any(func(k: Dictionary) -> bool: return int(k.rank) >= 3)

## so many things more than usual each of its people has to trade
func more(id: String) -> int:
	return maxi(0, rank(id) - 1)

func has_map_maker(id: String) -> bool:
	return known.has(id) and (known[id].people as Array).any(func(p: Dictionary) -> bool: return p.prof == "mapmaker" and (care == null or not care.left(id, int(p.vi))))

## what the next step takes: [words, done], or nothing when there's no next step yet
func needs(id: String) -> Array:
	if not known.has(id): return []
	var k: Dictionary = known[id]
	if int(k.rank) == 0: return [["Trade with somebody who lives here", false]]
	if int(k.rank) >= 3: return []
	var n := people(id)
	if int(k.rank) == 2:
		var all := maxi(FULL, int(k.base) + GROWS_ON)
		var wall := "A wall round the middle"
		if not k.wall: wall += " (%s)" % k.gap if k.gap != "" else " that nothing can walk or jump over. A door is a gate"
		return [["%d people live here (%d now)" % [all, n], n >= all], [wall, bool(k.wall)],
			["A map maker lives here" if has_map_maker(id) else "A map maker lives here: a home with a window %d blocks above its door draws one" % VIEW, has_map_maker(id)]]
	var want := maxi(LEAST, int(k.base) + GROWS)
	var out := [["%d people live here (%d now)" % [want, n], n >= want]]
	if _has_knight(): out.append(["The Barrow Knight is beaten", _knight_down()])
	out.append(["The land around is doing well", care != null and care.tended(k.x, k.z) >= 25.0])
	return out

## (on Peaceful he never wakes: nobody waits for that)
func _has_knight() -> bool:
	return world != null and world.gen_version >= 2 and Game.difficulty() != "peaceful"

static func _knight_down() -> bool:
	return Progression.done("knight") or bool((Game.world_info.get("bosses", {}) as Dictionary).get("knight", false))

func _mood(k: Dictionary) -> float:
	return care.at(k.x, k.z) if care != null else 0.0

# ── homes ──
## What keeps a bed from being somebody's home, or "" when nothing does. A home is a closed house (solid all round, doors
## count; the rooms behind its inside doors belong to it) with a door that leads outside, and a light.
## {"lacks", "door": where they stand outside, "prof": who it draws, "beds": all the beds in it, "size": its cells, "view": a window high up}
static func home(w: VoxelWorld, bed: Vector3i) -> Dictionary:
	var out := {"lacks": "", "door": Vector3i.ZERO, "prof": "", "beds": [bed], "size": 0, "view": false}
	var glass := -99
	var open: Array[Vector3i] = [bed]
	var been := {bed: true}
	var doors := []
	var light := false
	var things := {}
	var i := 0
	var tried := 0
	var way := false
	while true:
		while i < open.size():
			var p := open[i]
			i += 1
			for d: Vector3i in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
				var q := p + d
				if been.has(q): continue
				been[q] = true
				var id := w.get_block(q.x, q.y, q.z)
				if Blocks.emit[id] > 0: light = true
				if Blocks.shape[id] == Blocks.S_DOOR:
					if d.y == 0: doors.append([q, d])
				elif Blocks.solid[id] == 0 or id == Blocks.BED:
					if open.size() >= ROOM or q.y >= Blocks.CH - 1:
						out.lacks = "walls" if tried == 0 else "way"
						return out
					open.append(q)
					if id == Blocks.BED: out.beds.append(q)
				else:
					things[id] = true
					if id == Blocks.GLASS or id == Blocks.SKYGLASS: glass = maxi(glass, q.y)
		for e: Array in doors.slice(tried):
			var at = _outside(w, e[0], e[1])
			if at == null: continue
			out.door = at
			way = true
			break
		if way or tried == doors.size(): break
		# no door of this room leads outside: on through the inside ones
		for e: Array in doors.slice(tried):
			var q: Vector3i = e[0] + e[1]
			if not been.has(q) and Blocks.solid[w.get_block(q.x, q.y, q.z)] == 0:
				been[q] = true
				open.append(q)
		tried = doors.size()
	out.size = open.size()
	out.view = way and glass - int(out.door.y) >= VIEW
	if doors.is_empty(): out.lacks = "door"
	elif not way: out.lacks = "way"
	elif not light: out.lacks = "light"
	for e: Array in DRAWS:
		if things.has(int(e[0])):
			out.prof = e[1]
			break
	return out

## where you come out into the open, straight on from a door, a block up or down at a time (a step, a slope, a porch), or null
static func _outside(w: VoxelWorld, door: Vector3i, d: Vector3i):
	var at := door
	if w.get_meta_at(at.x, at.y, at.z) & Structures.DOOR_TOP: at.y -= 1
	for far in 8:
		at += d
		var on := false
		for up: int in [0, -1, 1]:
			var q := at + Vector3i(0, up, 0)
			var under := w.get_block(q.x, q.y - 1, q.z)
			if Blocks.solid[under] == 0 or Blocks.solid[w.get_block(q.x, q.y, q.z)] == 1 or Blocks.solid[w.get_block(q.x, q.y + 1, q.z)] == 1: continue
			if Blocks.model[w.get_block(q.x, q.y, q.z)] == Blocks.M_LIQUID: continue
			# (headroom for the step: over where they are to go up, over where they go to come down)
			var head := Vector3i(at.x - d.x, at.y + 2, at.z - d.z) if up > 0 else Vector3i(q.x, q.y + 2, q.z)
			if up != 0 and Blocks.solid[w.get_block(head.x, head.y, head.z)] == 1: continue
			at = q
			on = true
			break
		if not on: return null
		if Rounds.Way.stands(w, at) and Spawner.ground_y(w, at.x, at.z) == at.y - 1: return at
	return null

static var DRAWS := [[Blocks.FURNACE, "smith"], [23, "smith"], [Blocks.TABLE, "builder"], [65, "builder"], [44, "shepherd"], [45, "shepherd"], [46, "shepherd"], [47, "shepherd"], [50, "farmer"]]
const LACKS := {"walls": "walls and a roof all round it", "door": "a door", "way": "a door that opens onto level ground outside", "light": "a light in the room", "room": "more room: one bedroll to a small hut"}

func _yours(b: Vector3i) -> bool:
	return survival != null and survival.bed_spawn and Vector3i(survival.spawn_point.floor()) - Vector3i(0, 1, 0) == b

func _looked(id: String, b: Vector3i) -> void:
	if not world.is_ready_at(b.x - 8, b.z - 8) or not world.is_ready_at(b.x + 8, b.z + 8) or not world.is_ready_at(b.x + 8, b.z - 8) or not world.is_ready_at(b.x - 8, b.z + 8): return
	var all: Dictionary = beds[id]
	var fresh := _fresh.has(b)
	_fresh.erase(b)
	if world.get_block(b.x, b.y, b.z) != Blocks.BED:
		all.erase(b)
		return
	var was = all.get(b)
	var h := home(world, b)
	var now := "yours" if _yours(b) and _owner(id, b) < 0 else String(h.lacks)      # (a night in a neighbour's bed doesn't put them out)
	if now == "" and not _room(id, b, h): now = "room"
	all[b] = now
	if was == null and not fresh or was == now and not fresh or _owner(id, b) >= 0: return
	if now == "":
		var view: bool = h.view and rank(id) >= 2 and not has_map_maker(id)
		Events.emit_event("toast", {"text": ("There's a home with a view standing free in %s. A map maker would like that." if view else "There's a home standing free in %s. Somebody will hear of it.") % known[id].name, "icon": Blocks.BED})
		Events.emit_event("town", {"what": "home", "id": id})
	elif fresh and LACKS.has(now):
		Events.emit_event("toast", {"text": "Somebody could live here, if it had %s." % LACKS[now], "icon": Blocks.BED})

## is there room for this one among the beds in the house? Those who lived there before you, you, and who has moved in come first
func _room(id: String, b: Vector3i, h: Dictionary) -> bool:
	if _owner(id, b) >= 0 or h.beds.size() < 2: return true
	var left: int = maxi(1, int(h.size) / EACH)
	var v := {}
	for q: Dictionary in _near():
		if String(q.id) == id: v = q
	for q: Vector3i in h.beds:
		if q == b: continue
		if _yours(q) or _owner(id, q) >= 0 or (not v.is_empty() and _was_there(v, q)): left -= 1
		elif beds[id].get(q) == "" or (beds[id].get(b) != "" and str(q) < str(b)): left -= 1
	return left > 0

## who sleeps in this bed: their number, or -1
func _owner(id: String, b: Vector3i) -> int:
	for p: Dictionary in known[id].people:
		if p.bed == b: return p.vi
	return -1

func free_homes(id: String) -> Array:
	var all: Dictionary = beds.get(id, {})
	return all.keys().filter(func(b: Vector3i) -> bool: return all[b] == "" and _owner(id, b) < 0)

# ── what you do ──
func _on_built(d: Dictionary) -> void:
	if not here or player == null: return
	_hurry = 0.4
	_wall_t = minf(_wall_t, 1.2)
	if int(d.id) == Blocks.BED and world.get_block(d.pos.x, d.pos.y, d.pos.z) == Blocks.BED: _fresh[d.pos] = true

func _on_trade(d: Dictionary) -> void:
	var id := String(d.get("village", ""))
	if id == "": return
	for v: Dictionary in _near(): _meet(v)
	if known.has(id) and rank(id) == 0: _rise(id, 1)

func _rise(id: String, to: int) -> void:
	var k: Dictionary = known[id]
	k.rank = to
	Events.emit_event("town", {"what": RANKS[to], "id": id})
	if to == 1:
		Events.emit_event("toast", {"text": "The people of %s know you now. Your Journal says how it could grow." % k.name})
		return
	Events.emit_event("sfx", {"name": "chime", "pitch": 0.9})
	Events.emit_event("biome_entered", {"name": k.name, "biome": -1})
	Events.emit_event("toast", {"text": ("%s has grown into a village! Its people have more to trade, and its streets are safe at night." if to == 2 \
		else "%s is a town now! Its map maker charts places for you, and you can draw up builds of up to 32 blocks.") % k.name, "icon": Blocks.BED})
	_wall_t = 0.0
	if mobs != null:
		for m in mobs.mobs:
			if m is Villager and m.village == id:
				m.trades = StructureLoot.villager_trades(m.prof, id, m.vi, more(id))
				m.thank()

# ── as time goes by ──
func _near() -> Array:
	if world.gen == null or world.gen.structures == null or player == null: return []
	var p := player.position
	return world.gen.structures.villages_near(p.x - 1.0, p.z - 1.0, p.x + 1.0, p.z + 1.0, true)

func _meet(v: Dictionary) -> Dictionary:
	var id := String(v.id)
	if not known.has(id):
		var base := 0
		for r: Dictionary in world.gen.structures.residents(v): base += int(int(r.vi) < NEW)
		known[id] = {"x": int(v.x), "z": int(v.z), "name": name_of(id), "rank": 0, "base": base, "people": [], "next": NEW, "wall": false, "gap": ""}
	if not beds.has(id): beds[id] = {}
	return known[id]

const WALL_AGAIN := 45.0
var _told = null                         # the generator the people were told to (another one after a journey)
var _in := ""                            # the village you're in

func update(dt: float, day: float) -> void:
	today = day
	if _told == null or _told.get_ref() != world.gen: _tell_structures()
	var now := floori(today - 0.25)
	if _dawn < 0: _dawn = now
	if now > _dawn:
		for i in mini(now - _dawn, Care.CATCH_UP): dawn()
		_dawn = now
	_hurry -= dt
	_t -= dt
	_walk_round(dt)
	if not _queue.is_empty():               # (one a frame: a house takes a millisecond to look through)
		var next: Array = _queue.pop_front()
		if beds.has(next[0]): _looked(next[0], next[1])
	if _t > 0.0 and not (_hurry <= 0.0 and _hurry > -dt): return
	_t = 0.25
	var close := ""
	for v: Dictionary in _near():
		var id := String(v.id)
		var k := _meet(v)
		var far := Vector2(k.x - player.position.x, k.z - player.position.z).length()
		if far < 40.0 or (_in == id and far < REACH + 10.0):
			close = id
			if _in != id: Events.emit_event("biome_entered", {"name": k.name, "biome": -1})
		_find_beds(v)
		var all: Array = beds[id].keys()
		if _hurry <= 0.0 and _hurry > -1.0:
			for b: Vector3i in _fresh.keys():
				if Vector2(b.x - k.x, b.z - k.z).length() < REACH: _queue.append([id, b])
			for b: Vector3i in all:
				if not _fresh.has(b): _queue.append([id, b])
		elif not all.is_empty(): _looked(id, all[_seen % all.size()])
		if int(k.rank) in [1, 2] and needs(id).all(func(n: Array) -> bool: return n[1]): _rise(id, int(k.rank) + 1)
	if _hurry <= 0.0 and _hurry > -1.0:
		_hurry = -1.0
		for b: Vector3i in _fresh.keys():
			if not _queue.any(func(q: Array) -> bool: return q[1] == b): _fresh.erase(b)
	_in = close
	_seen += 1
	charts.update(close if rank(close) >= 3 else "")

## goes round the middle of a village that could become a town: does its wall hold?
func _walk_round(dt: float) -> void:
	if _wall == null:
		if rank(_in) != 2: return
		_wall_t -= dt
		if _wall_t > 0.0: return
		_wall_t = WALL_AGAIN
		_wall_of = _in
		_wall = TownWall.new(world, int(known[_in].x), int(known[_in].z))
	if not _wall.done(): return
	var w := _wall
	_wall = null
	if w.unsure:
		_wall_t = minf(_wall_t, 3.0)
		return
	var k: Dictionary = known[_wall_of]
	var was: bool = k.wall
	var knew: String = k.gap
	k.wall = w.closed
	k.gap = ""
	if w.inside < TownWall.LEAST and w.gaps.is_empty() and not w.open_wide: k.gap = "this one leaves too little room inside"
	elif not w.gaps.is_empty(): k.gap = w.where()
	if k.wall and not was:
		Events.emit_event("sfx", {"name": "chime", "pitch": 0.8, "vol": 0.6})
		Events.emit_event("toast", {"text": "The wall round %s holds. Nothing walks in now but through a door." % k.name, "icon": Blocks.COBBLE})
		Events.emit_event("town", {"what": "wall", "id": _wall_of})
	elif not w.gaps.is_empty() and knew == "" and not was:
		Events.emit_event("toast", {"text": "The wall round %s is nearly closed: there's %s." % [k.name, k.gap], "icon": Blocks.COBBLE})

## looks through one chunk of the village at a time for beds that weren't there when it was built
func _find_beds(v: Dictionary) -> void:
	var n := REACH / 8
	var i := posmod(_seen, n * n)
	var c: Chunk = world.chunks.get(Vector2i((int(v.x) >> 4) - n / 2 + i % n, (int(v.z) >> 4) - n / 2 + i / n))
	if c == null or c.stage != Chunk.Stage.READY: return
	var at := c.blocks.find(Blocks.BED)
	while at >= 0:
		var b := Vector3i(c.cx * 16 + (at & 15), at >> 8, c.cz * 16 + ((at >> 4) & 15))
		if not beds[v.id].has(b) and not _was_there(v, b) and Vector2(b.x - v.x, b.z - v.z).length() < REACH: _looked(v.id, b)
		at = c.blocks.find(Blocks.BED, at + 1)

static func _was_there(v: Dictionary, b: Vector3i) -> bool:
	for p: Dictionary in v.pieces:
		if not p.type in ["house", "bighouse", "smithy"]: continue
		var q := Structures.rot(p, 1, (Structures.PIECES[p.type] as Vector2i).y - 2)
		if q == Vector2i(b.x, b.z) and absi(b.y - int(p.y)) <= 2: return true
	return false

func dawn() -> void:
	for id: String in known:
		var k: Dictionary = known[id]
		var all: Dictionary = beds.get(id, {})
		for p: Dictionary in k.people.duplicate():
			if all.get(p.bed, "gone") == "": continue
			k.people.erase(p)
			if care != null and care.gone.has(id) and (care.gone[id] as Array).find(p.vi, 1) > 0:      # (away already: nobody to wait for)
				care.gone[id].remove_at((care.gone[id] as Array).find(p.vi, 1))
				if care.gone[id].size() == 1: care.gone.erase(id)
			_news(k, "The %s who moved to %s has lost their home, and moved on." % [_called(p.prof), k.name], true)
		if int(k.rank) < 1 or _mood(k) < 0.0 or (care != null and care.gone.has(id)): continue
		var homes := free_homes(id)
		if homes.is_empty(): continue
		var bed: Vector3i = homes[0]
		var h := home(world, bed) if world.is_ready_at(bed.x, bed.z) else {"lacks": "far"}
		if h.lacks != "": continue          # (nobody moves in where you've gone away from: they wait until you're about)
		var maps: bool = h.view and int(k.rank) >= 2 and not has_map_maker(id)
		var who := {"prof": "mapmaker" if maps else (h.prof if h.prof != "" else _needed(id)), "x": h.door.x + 0.5, "y": h.door.y, "z": h.door.z + 0.5, "vi": int(k.next), "bed": bed}
		k.next = int(k.next) + 1
		k.people.append(who)
		if care != null: care._back.append([id, who.vi])
		_news(k, "A %s has moved into the new home in %s." % [_called(who.prof), k.name], false)
		Events.emit_event("town", {"what": "moved", "id": id})
		if maps: Events.emit_event("town", {"what": "mapmaker", "id": id})
	_tell_structures()

static func _called(prof: String) -> String:
	return String(Structures.PROF_NAMES.get(prof, "Villager")).to_lower()

## the trade a village has fewest of
func _needed(id: String) -> String:
	var n := {}
	for v: Dictionary in world.gen.structures.villages_near(known[id].x - 1.0, known[id].z - 1.0, known[id].x + 1.0, known[id].z + 1.0, true):
		if String(v.id) != id: continue
		for r: Dictionary in world.gen.structures.residents(v): n[r.prof] = int(n.get(r.prof, 0)) + 1
	var best := "farmer"
	for p: String in Structures.PROFESSIONS:
		if int(n.get(p, 0)) < int(n.get(best, 0)): best = p
	return best

func _news(k: Dictionary, text: String, bad: bool) -> void:
	if player != null and Vector2(k.x - player.position.x, k.z - player.position.z).length() < 160.0:
		Events.emit_event("toast", {"text": text, "kind": "warn"} if bad else {"text": text, "icon": Blocks.BED})

## what somebody who lives there has to say about it, when the land gives them nothing to say
func word(v: Villager) -> String:
	if not known.has(v.village): return ""
	var k: Dictionary = known[v.village]
	if v.vi >= NEW and posmod(floori(today) + v.vi, 2) == 0: return "There was a house standing free, with a light in its window. So here I am."
	if v.prof == "mapmaker":
		if int(k.rank) >= 3: return "Where would you like to go? I'll put it on your map." if charts.knows(v.village) else "Give me a moment, my maps are upstairs."
		return "From up there I can see half the country. When this place is a town, I'll chart you the other half."
	if int(k.rank) == 3: return ["They ask for %s by name now, three days' walk from here." % k.name, "I leave my door open at night. Imagine that!"][posmod(floori(today) + v.vi, 2)]
	if int(k.rank) == 2 and posmod(floori(today) + v.vi, 3) == 0:
		if k.gap != "" and not k.wall: return "That wall of ours: there's %s. I'd not sleep well beside it." % k.gap if k.gap.begins_with("a gap") else "A wall is a fine thing, but we'd like to fit inside it."
		if not k.wall: return "With a wall all round us, we could call this a town."
		if not has_map_maker(v.village): return "I heard of a map maker who'd settle down, if they had a window high enough."
	if int(k.rank) >= 2: return ["I can walk home in the dark now. I never thought I'd say that.", "%s is getting to be somewhere." % k.name][posmod(floori(today) + v.vi, 2)]
	if int(k.rank) == 0: return "Welcome to %s. We don't see many new faces." % k.name
	var left := needs(v.village).filter(func(n: Array) -> bool: return not n[1])
	if left.is_empty(): return ""
	var what := String(left[posmod(floori(today) + v.vi, left.size())][0])
	if what.contains("people"): return "More would come and live here, if there were homes for them. A closed room, a door, a light and a bedroll."
	if what.contains("Knight"): return "Who would settle here, with that Knight awake under its hill?"
	return "People ask me what the land is like, before they come. Plant something, will you?"
