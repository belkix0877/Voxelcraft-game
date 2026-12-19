class_name BarrowManager
extends Node
## The living parts of the Barrows (world/barrows.gd), on the main thread:
## - each room's guards appear once, when the player first steps into the room or its doorway on its floor (never
##   through a wall: a corridor between two rooms used to wake both; never again, so a cleared Barrow stays
##   cleared; not on Peaceful);
## - a shrine heals the player to full once, and again only after they've been far away;
## - when a trap hall's cracked floor starts to give way (Traps: "trap_sprung"), a slime appears in the pit below;
## - a guard you leave behind (too far away, or old) is parked here, not lost, and stands up again where it was
##   when you come back into its room: walking off doesn't clear a room.
## What has been spawned, and who is parked, is saved with the world (Game.world_info.barrows, see main._save_world_info).

const DOOR := 1.5               # a room wakes from this far outside its floor area: standing in its doorway
const TICK := 0.4
const SHRINE_RADIUS := 1.8
const SHRINE_RECHARGE := 64.0     # walk this far from a used shrine and it works again

var main: Node
var spawned := {}                 # "rx,rz,f,i" -> true
var parked := {}                  # room key -> Array of Mob.save() dicts
var _used_shrines := {}           # key -> Vector2 (x, z) of the shrine, until the player is far from it
var _t := 0.0


func setup(m: Node) -> void:
	main = m
	load_dict(Game.world_info.get("barrows", {}))
	Events.on("trap_sprung", _on_trap_sprung)


func _exit_tree() -> void:
	Events.off("trap_sprung", _on_trap_sprung)


## a cracked floor giving way in a trap hall: the pit's slime, once per Barrow room (not on Peaceful)
func _on_trap_sprung(d: Dictionary) -> void:
	if String(d.get("kind", "")) != "floor" or main == null or main.world == null:
		return
	var gen: WorldGen = main.world.gen
	if gen.gen_version < 2 or gen.structures == null or (main.dims != null and main.dims.dim != Dims.OVER):
		return
	var q: Vector3i = d.pos
	for b: Dictionary in gen.structures.barrows.barrows_near(q.x, q.z, q.x + 1, q.z + 1):
		for f in b.floors.size():
			var fl: Dictionary = b.floors[f]
			if q.y != int(fl.y) - 1:
				continue
			for i in fl.rooms.size():
				var room: Dictionary = fl.rooms[i]
				if room.type != Barrows.TRAP or q.x < room.x0 or q.x > room.x1 or q.z < room.z0 or q.z > room.z1:
					continue
				var key := room_key(b, f, i) + ",pit"
				if spawned.has(key):
					return
				spawned[key] = true
				if Game.difficulty() != "peaceful" and main.mobs != null:
					main.mobs.spawn("slime", Vector3(room.cx - 3 + 0.5, fl.y - 4, room.cz + 0.5))
				return


func to_dict() -> Dictionary:
	return {"spawned": spawned.keys(), "parked": parked}


func load_dict(d: Dictionary) -> void:
	spawned.clear()
	for k in d.get("spawned", []):
		spawned[String(k)] = true
	parked.clear()
	var pk = d.get("parked", {})
	if pk is Dictionary:
		for k in pk:
			if pk[k] is Array:
				parked[String(k)] = pk[k]


## MobManager.guard_left: keep a guard that is despawning so it can come back
func park(m: Mob) -> void:
	if m.barrow == "":
		return
	var list: Array = parked.get(m.barrow, [])
	list.append(m.save())
	parked[m.barrow] = list


static func room_key(b: Dictionary, f: int, i: int) -> String:
	return "%d,%d,%d,%d" % [int(b.rx), int(b.rz), f, i]


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = TICK
	if main == null or main.world == null or main.player == null:
		return
	if main.mobs != null and not main.mobs.guard_left.is_connected(park):
		main.mobs.guard_left.connect(park)
	if main.dims != null and main.dims.dim != Dims.OVER:
		return
	var gen: WorldGen = main.world.gen
	if gen.gen_version < 2 or gen.structures == null:
		return
	var p: Vector3 = main.player.global_position
	for k in _used_shrines.keys():
		if Vector2(p.x, p.z).distance_to(_used_shrines[k]) > SHRINE_RECHARGE:
			_used_shrines.erase(k)
	for b: Dictionary in gen.structures.barrows.barrows_near(int(p.x), int(p.z), int(p.x) + 1, int(p.z) + 1):
		check(b, p)


## guards and shrines of one Barrow for a player at p
func check(b: Dictionary, p: Vector3) -> void:
	var bs: Barrows = main.world.gen.structures.barrows
	for f in b.floors.size():
		var fl: Dictionary = b.floors[f]
		if absf(p.y - float(fl.y)) > 5.0:
			continue
		for i in fl.rooms.size():
			var room: Dictionary = fl.rooms[i]
			var d := Vector2(p.x - (room.cx + 0.5), p.z - (room.cz + 0.5)).length()
			var key := room_key(b, f, i)
			if room.type == Barrows.SHRINE:
				if d < SHRINE_RADIUS and not _used_shrines.has(key):
					_used_shrines[key] = Vector2(room.cx + 0.5, room.cz + 0.5)
					_shrine_heal()
				continue
			if not in_room(room, p) or not room_loaded(room):
				continue   # not yet: a guard over unloaded ground can't stand up, and the room would wake empty
			if parked.has(key):
				_unpark(b, f, i, key)
			if spawned.has(key):
				continue
			spawned[key] = true
			if Game.difficulty() == "peaceful" or main.mobs == null:
				continue
			var types: Array = bs.guards(b, f, i)
			var spots: Array = bs.guard_spots(b, f, i, types.size())
			for j in mini(types.size(), spots.size()):
				var m: Mob = main.mobs.spawn(String(types[j]), spots[j])
				if m != null:
					m.barrow = key


## the parked guards of a room stand up again where they were (or, if that spot is taken or far from the room,
## where the room's guards stand), as hurt as they were
func _unpark(b: Dictionary, f: int, i: int, key: String) -> void:
	if Game.difficulty() == "peaceful" or main.mobs == null:
		return   # they wait for a harder difficulty
	var list: Array = parked[key]
	parked.erase(key)
	var bs: Barrows = main.world.gen.structures.barrows
	var fl: Dictionary = b.floors[f]
	var room: Dictionary = fl.rooms[i]
	var spots: Array = bs.guard_spots(b, f, i, list.size())
	for j in list.size():
		var d = list[j]
		if not d is Dictionary or not d.has("type"):
			continue
		var at := Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0)))
		var m: Mob = null
		if absf(at.y - float(fl.y)) <= 3.0 and main.world.is_ready_at(floori(at.x), floori(at.z)) and at.x >= room.x0 - 8 and at.x <= room.x1 + 9 and at.z >= room.z0 - 8 and at.z <= room.z1 + 9:
			m = main.mobs.spawn(String(d.type), at)
		if m == null and j < spots.size():
			m = main.mobs.spawn(String(d.type), spots[j])
		if m != null:
			m.restore(d)
			m.age = 0.0
			m.barrow = key


## every chunk under the room (and its walls) is loaded
func room_loaded(room: Dictionary) -> bool:
	return room_loaded_in(main.world, room)


static func room_loaded_in(w, room: Dictionary) -> bool:   # w: the world (untyped so tests can pass a stand-in)
	for x in [int(room.x0) - 1, int(room.x1) + 1]:
		for z in [int(room.z0) - 1, int(room.z1) + 1]:
			if not w.is_ready_at(x, z):
				return false
	return true


## the player is inside the room or in one of its doorways (the room's floor area grown by DOOR blocks)
static func in_room(room: Dictionary, p: Vector3) -> bool:
	return p.x >= room.x0 - DOOR and p.x <= room.x1 + 1 + DOOR and p.z >= room.z0 - DOOR and p.z <= room.z1 + 1 + DOOR


func _shrine_heal() -> void:
	var s = main.survival
	if s == null:
		return
	if s.health < Survival.MAX_HEALTH:
		s.health = Survival.MAX_HEALTH
		Events.emit_event("toast", {"text": "The shrine's warmth restores you."})
	else:
		Events.emit_event("toast", {"text": "The shrine is warm. Come back when you're hurt."})
