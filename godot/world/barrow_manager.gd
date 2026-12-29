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
## - floor 3: stepping into the arena wakes the Barrow Knight and seals its door behind you; leave (30 blocks) or die
##   and the fight resets, the door opens; beat it and the vault's seal crumbles (saved: it never comes back)
## What has been spawned, and who is parked, is saved with the world (Game.world_info.barrows, see main._save_world_info).

const DOOR := 1.5               # a room wakes from this far outside its floor area: standing in its doorway
const TICK := 0.4
const SHRINE_RADIUS := 1.8
const SHRINE_RECHARGE := 64.0     # walk this far from a used shrine and it works again

var main: Node
var spawned := {}                 # "rx,rz,f,i" -> true
var parked := {}                  # room key -> Array of Mob.save() dicts
var knights_down := {}            # "rx,rz" -> true: that Barrow's Knight is beaten and its vault open
var _fight := {}                  # the fight going on: {key, fl, knight}
var _peace_told := false
var _reached := {}                # "rx,rz,where" -> true: "barrow_reached" sent this session (the Journal keeps the rest)
var _used_shrines := {}           # key -> Vector2 (x, z) of the shrine, until the player is far from it
var _t := 0.0
var others: Array = []              # friends in this world: guards wake and shrines heal for them too
var _who: Player = null           # whom check() is about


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
	return {"spawned": spawned.keys(), "parked": parked, "knights": knights_down.keys()}


func load_dict(d: Dictionary) -> void:
	spawned.clear()
	for k in d.get("spawned", []):
		spawned[String(k)] = true
	knights_down.clear()
	for k in d.get("knights", []):
		knights_down[String(k)] = true
	_fight = {}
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
	for k in _used_shrines.keys():
		if ([main.player] + others).all(func(q: Player) -> bool: return Vector2(q.position.x, q.position.z).distance_to(_used_shrines[k]) > SHRINE_RECHARGE):
			_used_shrines.erase(k)
	for who: Player in [main.player] + others:
		_who = who
		var p := who.position
		for b: Dictionary in gen.structures.barrows.barrows_near(int(p.x), int(p.z), int(p.x) + 1, int(p.z) + 1): check(b, p)
	_who = null
	_run_fight(_fighter())


func _down(who: Player) -> bool: return who.dead if who is Friend else main.survival != null and main.survival.dead


## whoever is nearest to the Knight's hall and on their feet: with nobody left there the fight is over
func _fighter() -> Vector3:
	var best: Vector3 = main.player.position
	if _fight.is_empty() or others.is_empty(): return best
	var ar: Dictionary = _fight.fl.rooms[_fight.fl.arena]
	var d := INF
	for who: Player in [main.player] + others:
		var far := Vector3(ar.cx, float(_fight.fl.y), ar.cz).distance_squared_to(who.position)
		if far < d and not _down(who):
			d = far
			best = who.position
	return best


func _say(text: String, to_all := false) -> void:
	if to_all or not _who is Friend: Events.emit_event("toast", {"text": text})
	for f: Friend in others:
		if (f == _who or (to_all and not _fight.is_empty() and f.position.distance_to(_fight.knight.body.pos) < 40.0)) and f.tell.is_valid(): f.tell.call(Wire.TELL, {"text": text})


## guards and shrines of one Barrow for a player at p
func check(b: Dictionary, p: Vector3) -> void:
	var bs: Barrows = main.world.gen.structures.barrows
	for f in b.floors.size():
		var fl: Dictionary = b.floors[f]
		if absf(p.y - float(fl.y)) > 5.0:
			continue
		for i in fl.rooms.size():
			var room: Dictionary = fl.rooms[i]
			if in_room(room, p):
				if f == 2 and i == int(fl.entry) and not knights_down.has(barrow_key(b)) and not _reached.has(barrow_key(b) + ",warned"):
					_reached[barrow_key(b) + ",warned"] = true
					_say("Something heavy paces behind these walls. Eat first, and wear all the armour you have.")
				var where := "vault" if room.type == Barrows.VAULT else (["halls", "crypts", ""][f] as String)
				var rk := barrow_key(b) + "," + where
				if where != "" and not _reached.has(rk):
					_reached[rk] = true
					Events.emit_event("barrow_reached", {"where": where, "pos": p})
			var d := Vector2(p.x - (room.cx + 0.5), p.z - (room.cz + 0.5)).length()
			var key := room_key(b, f, i)
			if room.type == Barrows.ARENA:
				_arena(b, fl, room, p)
				continue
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


# ───────────────────────── the Barrow Knight ─────────────────────────

static func barrow_key(b: Dictionary) -> String:
	return "%d,%d" % [int(b.rx), int(b.rz)]


## the player is on floor 3 near the arena: wake the Knight once they're well inside
func _arena(b: Dictionary, fl: Dictionary, room: Dictionary, p: Vector3) -> void:
	var key := barrow_key(b)
	if knights_down.has(key) or not _fight.is_empty() or not room_loaded(room):
		return
	# a door left shut (the world was saved mid-fight) opens again, and a Knight saved mid-fight leaves
	_set_gate(fl, "door", Blocks.AIR, false)
	var inside: bool = p.x >= room.x0 + 1 and p.x <= room.x1 and p.z >= room.z0 + 1 and p.z <= room.z1
	if not inside or main.mobs == null or (_down(_who) if _who != null else main.survival != null and main.survival.dead):      # (nobody left for him to wake for)
		return
	if Game.difficulty() == "peaceful":
		if not _peace_told:
			_peace_told = true
			_say("The Barrow Knight sleeps on Peaceful.")
		return
	for m: Mob in main.mobs.mobs.duplicate():
		if m.type == "knight" and Vector2(m.body.pos.x - room.cx, m.body.pos.z - room.cz).length() < 14.0:
			main.mobs.remove(m)
	var k: Mob = main.mobs.spawn("knight", Vector3(room.cx + 0.5, fl.y, room.cz + 0.5))
	if k == null:
		return
	var dir: Vector2i = fl.dir
	k.yaw = atan2(float(dir.x), float(dir.y))
	k.target_yaw = k.yaw
	k.angry = 30.0
	k.set("arena", {"cx": int(room.cx), "cz": int(room.cz), "y": int(fl.y), "perp": fl.perp})
	_set_gate(fl, "door", Blocks.BARROW_SEAL, false)
	main.mobs.sfx("boom", Vector3(room.cx, fl.y + 1, room.cz), 0.6)
	_fight = {"key": key, "fl": fl, "knight": k}
	_say("The doors seal behind you. The Barrow Knight wakes.", true)


## where a death echo waits when you fall to the Knight: the room before the arena. In the arena you'd come back
## without your gear, be sealed in, and fight your echo and the Knight at once. Anywhere else: p unchanged.
func echo_spot(p: Vector3) -> Vector3:
	if _fight.is_empty():
		return p
	var fl: Dictionary = _fight.fl
	var landing: Dictionary = fl.rooms[fl.entry]
	return Vector3(float(landing.cx) + 3.5, float(fl.y), float(landing.cz) + 3.5)   # beside the stair, not on it


## each tick of a fight: the Knight beaten opens the vault; the player gone or dead resets it
func _run_fight(p: Vector3) -> void:
	if _fight.is_empty():
		return
	var fl: Dictionary = _fight.fl
	var ar: Dictionary = fl.rooms[fl.arena]
	var k = _fight.knight
	if is_instance_valid(k) and k.dead > 0.0:
		_victory()
		return
	var gone: bool = not is_instance_valid(k) or Vector2(p.x - ar.cx, p.z - ar.cz).length() > 30.0 \
		or absf(p.y - float(fl.y)) > 8.0 or (main.survival != null and ([main.player] + others).all(_down))
	if gone:
		if is_instance_valid(k) and k.alive():
			main.mobs.remove(k)
		_set_gate(fl, "door", Blocks.AIR, false)
		_fight = {}


func _victory() -> void:
	var fl: Dictionary = _fight.fl
	knights_down[String(_fight.key)] = true
	_say("The vault's seal crumbles.", true)
	_fight = {}
	_set_gate(fl, "door", Blocks.AIR, false)
	_set_gate(fl, "seal", Blocks.AIR, true)
	var vt: Dictionary = fl.rooms[fl.vault]
	main.mobs.sfx("boom", Vector3(vt.cx, fl.y + 1, vt.cz), 1.0)
	Events.emit_event("barrow_vault_opened", {"pos": Vector3(vt.cx, fl.y, vt.cz)})
	main.call_deferred("save_game")


## sets the 9 blocks of the arena's door or the vault's seal (only those that differ; with a burst of chips)
func _set_gate(fl: Dictionary, which: String, id: int, burst: bool) -> void:
	var w = main.world
	for q: Vector3i in Barrows.gate(fl, which):
		var was: int = w.get_block(q.x, q.y, q.z)
		if was == id or (id == Blocks.AIR and was != Blocks.BARROW_SEAL):
			continue
		w.set_block(q.x, q.y, q.z, id)
		if burst:
			Events.emit_event("vfx_burst", {"pos": Vector3(q) + Vector3(0.5, 0.5, 0.5), "tile": Blocks.tex[Blocks.BARROW_SEAL * 4], "n": 8})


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
	if _who is Friend:
		if _who.tell.is_valid(): _who.tell.call(Wire.TELL, {"text": "The shrine's warmth restores you.", "heals": true})
		return
	var s = main.survival
	if s == null:
		return
	if s.health < Survival.MAX_HEALTH:
		s.health = Survival.MAX_HEALTH
		Events.emit_event("toast", {"text": "The shrine's warmth restores you."})
	else:
		Events.emit_event("toast", {"text": "The shrine is warm. Come back when you're hurt."})
