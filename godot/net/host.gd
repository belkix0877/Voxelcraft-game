class_name Host
extends Company
## Your world, open to friends. This game runs all of it, as it does when you're alone; guests are told what is so, ask for
## what they want changed, and each thing they ask is looked at first.

const REACH := 9.0                   # blocks from the eyes to what a guest may change (a hand's 5, bone meal's spread, and the way they went meanwhile)
const CELLS_A_SECOND := 60.0
const RUNS := 26.0                   # blocks a second somebody can go, and a little
const FALLS := 60.0
const PATIENCE := 10.0               # seconds somebody may stand at the door without a word
const LAND_A_FRAME := 3
const LOOKS_AT := 2                  # pieces of land a frame, to see whether a guest made the same
const THINGS_MOST := 65536

class Visitor:
	var id := 0
	var in_world := false
	var key := ""                    # who they are in this world, a secret only their game knows
	var called := ""
	var waited := 0.0
	var wants: Array[Vector2i] = []
	var compare := {}                # ...and land we have, still to be looked at
	var sent := {}                   # land they made otherwise, and have had from us
	var prints := {}                 # land they made that we haven't got yet, to compare
	var cells := CELLS_A_SECOND      # how many blocks they may still ask for
	var noise := 20.0                # and how much they may be heard
	var lines := 4.0                 # and how much they may say in the chat
	var filters := true              # their chat filter: they read and write with stars for the blocked words
	var room := 60.0                 # how far they may still have gone
	var at := Vector3.ZERO           # where they were, last that was possible
	var step: Wire.Step = null
	var looks := {}
	var dressed := {}                # what they have put on since, not told yet
	var dress_t := 0.0
	var beds := 3.0                  # how often the others may still hear that they lie down
	var home := Vector3.INF          # where they get up again: a bedroll that was seen to be there, or where the world begins
	var woke := false                # they just got up there
	var put := 0                     # we've put them back and wait till they're there
	var away := 0                    # on the way to another dimension: 2 not heard of yet, 1 its land is being made, 0 there

var visitors := {}                   # id -> Visitor
var book := {}                       # key -> {name, things}: what the world keeps of its guests (guests.json)
var changed := {}                    # Vector2i: chunks that aren't as the seed makes them
var _so: Array = []                  # what has changed and hasn't been said yet
var _clock_t := 0.0
var herd: Drove                       # creatures
var news: Happenings                 # lightning, fires, falling trees, beds
var goods: Goods                     # things lying about, chests and furnaces
var crossing: Crossing               # going through a portal, all of us
var trip := 0                        # which journey this is: a word from before the last one isn't listened to
var moving := false                  # this game is between two dimensions

func open(m: Node, my_name: String, port := Link.PORT) -> Error:
	start(m, my_name)
	var err := link.open(port)
	if err != OK: return err
	var kept = main.save.load_json("guests.json")
	if kept is Dictionary: book = kept
	_note_all()
	if not main.dims.landing.is_finite(): main.dims.landing = main.player.position
	crossing = Crossing.new(self)
	herd = Drove.new(self)
	goods = Goods.new(self)
	news = Happenings.new(self)
	hear()
	main.world.told = _on_block
	main.world.landed = _on_landed
	return OK

## what isn't as the seed makes it, in the dimension that's open
func _note_all() -> void:
	changed.clear()
	var at: String = main.world.save.dir + "/chunks"
	for f in DirAccess.get_files_at(at): _note_file(f)
	for path: String in WorldSave.waiting(): if path.get_base_dir() == at: _note_file(path.get_file())
	for p: Vector2i in main.world.chunks:
		if main.world.chunks[p].modified: changed[p] = true

func _note_file(f: String) -> void:
	if not f.ends_with(".bin"): return
	var n := f.trim_suffix(".bin").split("_")
	if n.size() == 2 and n[0].is_valid_int() and n[1].is_valid_int(): changed[Vector2i(int(n[0]), int(n[1]))] = true

func stop() -> void:
	for id in visitors.keys(): link.send(id, Wire.SORRY, Wire.pack({"why": "The host has closed the world.", "left": true}))
	if link._peer != null: link._peer.poll()       # (out with it, before the line goes)
	if main.world != null:
		main.world.told = Callable(); main.world.landed = Callable()
		main.world.also_at([] as Array[Vector2i])
	if main.sim != null: main.sim.others = []
	if main.mobs != null:
		main.mobs.turn(main.mobs.you)
		main.mobs.others = []
	if main.block_entities != null: main.block_entities.lent = {}
	if main.weather != null: main.weather.lightning.others = []
	_folk([])
	if news != null: news.stop()
	visitors.clear()
	super.stop()

func to_all(kind: int, body: PackedByteArray, sure := true, but := 0) -> void:
	for v: Visitor in visitors.values():
		if v.in_world and v.id != but: link.send(v.id, kind, body, sure)

func inside() -> int:
	return visitors.values().filter(func(v: Visitor) -> bool: return v.in_world).size()

# ── at the door ──
func _came(id: int) -> void:
	var v := Visitor.new()
	v.id = id
	visitors[id] = v

func _gone(id: int) -> void:
	var v: Visitor = visitors.get(id)
	visitors.erase(id)
	if v == null or not v.in_world: return
	herd.gone(id)
	visitors[id] = v
	goods.gone(id)
	visitors.erase(id)
	main.mobs.turn(main.mobs.you)
	news.gone(id)
	_forget(id)
	to_all(Wire.LEFT, Wire.pack({"id": id}))
	say("%s left" % v.called)
	_round()

func _sorry(id: int, why: String) -> void:
	link.send(id, Wire.SORRY, Wire.pack({"why": why}))
	link.drop(id)

func _hello(v: Visitor, b: PackedByteArray) -> void:
	var d = Wire.unpack(b)
	if v.in_world or d == null: return _sorry(v.id, "Your game said something this one doesn't understand.")
	var app := Wire.text(d.get("app"), 24)
	if Wire.whole(d.get("proto"), 0, 1 << 30) != Wire.PROTOCOL or app != Game.app_version():
		return _sorry(v.id, "This world is played in Highloam %s, and you have %s. You both need the same one." % [Game.app_version(), app if app != "" else "another"])
	if inside() >= Link.SEATS - 1: return _sorry(v.id, "This world is full (%d of %d)." % [Link.SEATS, Link.SEATS])
	if moving: return _sorry(v.id, "The host is on the way to another dimension. Try again in a moment.")
	var key := Wire.text(d.get("key"), 64)
	if key.length() != 64 or not key.is_valid_hex_number(): return _sorry(v.id, "Your game said something this one doesn't understand.")
	var taken := [called]
	for o: Visitor in visitors.values():
		if o.in_world:
			taken.append(o.called)
			if o.key == key: return _sorry(v.id, "You're in this world already.")
	var wish := Wire.text(d.get("name"), 200)
	var no := name_trouble(wish, taken)
	if no != "": return _sorry(v.id, no)
	v.key = key
	v.filters = not Wire.no(d.get("filters"))
	v.called = wish.strip_edges()
	var known: Dictionary = Wire.dict(book.get(key))
	var things = known.get("things")
	var spawn: Vector3 = beside_host()
	v.home = WorldSave.to_v3(known.get("home"), Vector3.INF)
	if things is Dictionary and String(known.get("dim", Dims.OVER)) != main.dims.dim:      # (they left from another dimension: here they come to you)
		things = things.duplicate()
		things.pos = WorldSave.v3(spawn)
	v.at = WorldSave.to_v3(things.get("pos"), spawn) if things is Dictionary else spawn
	v.in_world = true
	var here := []
	for o: Visitor in visitors.values():
		if o.in_world and o != v: here.append({"id": o.id, "name": o.called, "looks": o.looks})
	_flush()
	var info := Game.world_info
	link.send(v.id, Wire.WELCOME, Wire.pack({"you": v.id, "host": called, "looks": my_looks(), "here": here, "things": things, "spawn": WorldSave.v3(spawn), "home": WorldSave.v3(_start()),
		"dim": main.dims.dim, "landing": WorldSave.v3(main.dims.landing),
		"world": {"id": String(info.get("id", "")).sha256_text(), "name": String(info.get("name", "")), "seed": int(info.seed), "gen": int(info.get("gen", 1)), "mode": String(info.get("mode", "survival")),
			"rules": info.get("rules", {}), "created": int(info.get("created", 0)), "seasons": main.seasons.to_dict(), "hollows": main.hollows.to_dict(), "care": main.care.to_dict()},
		"clock": _clock(), "changed": Wire.places(changed.keys()).compress(FileAccess.COMPRESSION_ZSTD), "changed_n": changed.size()}))
	var f := _new_friend(v.id, v.called)
	f.creative = Game.is_creative()
	f.tell = func(kind: int, d: Dictionary) -> void: link.send(v.id, kind, Wire.pack(d))
	to_all(Wire.JOINED, Wire.pack({"id": v.id, "name": v.called, "looks": {}}), true, v.id)
	say("%s joined" % v.called)
	_round()

## why somebody can't be called that, or ""
static func name_trouble(wish: String, taken: Array) -> String:
	return Names.why_not(wish, taken)

## where the world begins (one from long ago may not have kept it: then where you get up)
func _start() -> Vector3:
	return main.survival.world_spawn if main.survival.world_spawn != Vector3.ZERO else main.survival.spawn_point

## places round your feet, the best first: two blocks off, then beside you, then further out, and last where you stand
static func _round_you() -> Array[Vector2i]:
	var out: Array[Vector2i] = [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	var far: Array[Vector2i] = []
	for dx in range(-5, 6):
		for dz in range(-5, 6):
			var d := Vector2i(dx, dz)
			if d != Vector2i.ZERO and not d in out: far.append(d)
	far.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	return out + far + ([Vector2i.ZERO] as Array[Vector2i])

## a newcomer gets up beside the host if that's in the open, else where the world begins
func beside_host() -> Vector3:
	var p: Player = main.player
	var x := floori(p.position.x)
	var z := floori(p.position.z)
	var elsewhere: bool = main.dims.dim != Dims.OVER              # (there's no sky over the Emberdeep, and nowhere else to begin)
	if elsewhere or moving or (p.on_ground and not p.in_water and MobLight.sky(main.world, x, floori(p.position.y) + 1, z) >= 14):
		for d: Vector2i in _round_you():
			for up in ([0, 1, -1, 2, -2] if elsewhere else [0, 1, -1]):
				var q := Vector3i(x + d.x, floori(p.position.y + 0.1) + up, z + d.y)
				var at := Vector3(q) + Vector3(0.5, 0.02, 0.5)
				if visitors.values().any(func(o: Visitor) -> bool: return o.in_world and o.at.distance_to(at) < 1.2): continue      # (not into somebody who has just come)
				if main.world.is_solid(q.x, q.y - 1, q.z) and not main.world.is_solid(q.x, q.y, q.z) and not main.world.is_solid(q.x, q.y + 1, q.z) \
						and not Blocks.is_liquid(main.world.get_block(q.x, q.y, q.z)) and not Dims.is_portal(main.world.get_block(q.x, q.y, q.z)) \
						and Dimensions.clear_line(main.world, p.position + Vector3(0, 1.5, 0), at + Vector3(0, 1.5, 0)):      # (nor into the next cave)
					return at
	return p.position if elsewhere or moving else _start()

## who is here has changed: the pause menu no longer stops the world, and the land and what lives in it go on round them
func _round() -> void:
	Game.together = inside() > 0
	main.sim.others = friends.values()
	main.mobs.others = friends.values()
	main.weather.lightning.others = friends.values()
	_folk(friends.values())
	Events.emit_event("company", {"n": inside()})

func _folk(others: Array) -> void:
	for who in [main.barrows, main.traps, main.hollows, main.noonwells, main.beasts]: if who != null: who.folk.others = others

# ── what guests say ──
func _got(id: int, kind: int, b: PackedByteArray) -> void:
	var v: Visitor = visitors.get(id)
	if v == null: return
	if not v.in_world:
		if kind == Wire.HELLO: _hello(v, b)
		return
	if v.away > 0 and not kind in [Wire.HERE, Wire.THINGS, Wire.LOOKS, Wire.SAY, Wire.BYE] and not (v.away == 1 and kind in [Wire.WANT, Wire.PRINTS]): return
	match kind:
		Wire.MOVE: _moved(v, Wire.to_step(b))
		Wire.HERE:
			var d := Wire.dict(Wire.unpack(b))
			if v.away > 0 and Wire.whole(d.get("n"), 0, 1 << 30) == trip and not moving: v.away = 0 if Wire.yes(d.get("there")) else 1
		Wire.LOOKS:
			v.dressed = looks_of(Wire.unpack(b))
		Wire.WANT:
			var ps = Wire.to_places(b, 256)
			if ps != null and v.wants.size() + ps.size() < 4096: v.wants.append_array(ps)
		Wire.PRINTS:
			var ps = Wire.to_prints(b)
			if ps != null:
				for p: Vector2i in ps: if v.compare.size() < 8192 and not v.sent.has(p): v.compare[p] = ps[p]
		Wire.ASK: _asked(v, Wire.to_cells(b))
		Wire.THINGS: _keep(v, b)
		Wire.BYE: link.drop(id, 0.0)
		Wire.HIT, Wire.PUT, Wire.TAKE, Wire.BORROW, Wire.RETURN, Wire.UP, Wire.HEAR, Wire.SHOT, Wire.BED, Wire.SAY, Wire.USE:
			var d = Wire.unpack(b)
			if d == null or (v.step == null and kind != Wire.SAY): return
			match kind:
				Wire.HIT: herd.did(v, d)
				Wire.PUT: goods.put(v, d)
				Wire.TAKE: goods.take(v, d)
				Wire.BORROW: goods.borrow(v, d)
				Wire.RETURN: goods.give_back(v, d)
				Wire.BED: news.bed(id, Wire.yes(d.get("lies")))
				Wire.SAY: _said(v, d)
				Wire.USE: _use(v, d)
				Wire.UP:
					if v.woke: main.mobs._on_got_up({"pos": v.at})
					v.woke = false
				Wire.HEAR, Wire.SHOT:
					if v.noise < 1.0: return
					v.noise -= 1.0
					var out := heard(kind, d, v.at)
					if not out.is_empty(): _near(kind, out, id)

func _moved(v: Visitor, s: Wire.Step) -> void:
	if s == null: return
	s.who = v.id
	var was := v.step
	if v.put > 0:
		if s.pos.distance_to(v.at) > 3.0: return            # (still on its way from before we put them back)
		v.put = 0
	var up := s.pos.y - v.at.y
	var way := Vector2(s.pos.x - v.at.x, s.pos.z - v.at.z).length() + maxf(up, 0.0) + maxf(-up, 0.0) * RUNS / FALLS
	var got_up := was != null and was.has(Wire.DOWN) and not s.has(Wire.DOWN) and _wakes(v, s.pos)      # at their bed, or where the world begins
	if way > v.room and not got_up:
		v.put = 1
		link.send(v.id, Wire.PUT_BACK, Wire.pack({"at": WorldSave.v3(v.at)}))
		return
	v.room -= 0.0 if got_up else way
	if got_up: v.woke = true
	v.at = s.pos
	v.step = s
	var f: Friend = friends[v.id]
	f.hear(s)
	to_all(Wire.MOVE, Wire.step(s), false, v.id)

func _wakes(v: Visitor, at: Vector3) -> bool:
	if main.dims.dim != Dims.OVER: return at.distance_to(main.dims.landing) < 6.0
	return at.distance_to(_start()) < 6.0 or at.distance_to(v.home) < 6.0

# ── blocks ──
func _on_block(p: Vector3i, id: int, meta: int, was: int) -> void:
	if id != was and not (BlockEntities.is_furnace(id) and BlockEntities.is_furnace(was)): goods.broken(p)
	changed[Vector2i(p.x >> 4, p.z >> 4)] = true
	if inside() > 0: _so.append([p, id, meta])

func _flush() -> void:
	if _so.is_empty() or moving: return
	var all := _so
	_so = []
	for i in range(0, all.size(), 1000): to_all(Wire.SO, Wire.cells(all.slice(i, i + 1000)))

## they've put, taken or turned blocks: as they saw it done already. What can't be is given back as it is
func _asked(v: Visitor, d) -> void:
	if d == null or v.step == null: return
	var w: VoxelWorld = main.world
	var eye: Vector3 = v.at + Vector3(0, Player.EYE, 0)
	var back := []
	for c: Array in d.cells:
		var p: Vector3i = c[0]
		var old := w.get_block(p.x, p.y, p.z)
		var meta := w.get_meta_at(p.x, p.y, p.z)
		v.cells -= 1.0
		if v.cells < 0.0 or not may_change(p, old, int(c[1]), int(c[3]), eye):
			if w.is_ready_at(p.x, p.z): back.append([p, old, meta])
			else: back.append([p, int(c[3]), 0])
			continue
		w.set_block(p.x, p.y, p.z, int(c[1]), int(c[2]))
		if c[1] == Blocks.AIR and WildTrees.is_log(old) and w.get_block(p.x, p.y, p.z) == Blocks.AIR: main.felling.cut(p, old, meta, v.at)
	_flush()
	if not back.is_empty(): link.send(v.id, Wire.SO, Wire.cells(back))
	link.send(v.id, Wire.HEARD, Wire.cells([], d.seq))

func may_change(p: Vector3i, old: int, to: int, took_for: int, eye: Vector3) -> bool:
	if not main.world.is_ready_at(p.x, p.z) or p.y < 0 or p.y >= Blocks.CH: return false
	if (Vector3(p) + Vector3.ONE * 0.5).distance_to(eye) > REACH: return false
	var ice := old in [Blocks.WATER, Blocks.ICE] and took_for in [Blocks.WATER, Blocks.ICE]      # (each game freezes its own water)
	if old != took_for and not ice and not (Blocks.is_liquid(old) and Blocks.is_liquid(took_for)) and not (BlockEntities.is_furnace(old) and BlockEntities.is_furnace(took_for)): return false
	if Blocks.hardness[old] < 0.0 and old != Blocks.AIR and not Blocks.is_liquid(old) and not Game.is_creative(): return false      # (nobody breaks bedrock)
	if Blocks.hardness[to] < 0.0 and to != Blocks.AIR and not Blocks.is_liquid(to) and not Game.is_creative(): return false      # (nor puts it down)
	if Dims.is_portal(to): return false
	if Blocks.solid[to] == 1 and Blocks.solid[old] == 0:                 # not into somebody
		var cell := AABB(Vector3(p), Vector3.ONE)
		for who in [main.player] + friends.values():
			if AABB(who.position + Vector3(-0.28, 0.05, -0.28), Vector3(0.56, 1.7, 0.56)).intersects(cell): return false
	return true

# ── land ──
func _serve(v: Visitor) -> void:
	for i in mini(LAND_A_FRAME, v.wants.size()):
		var p: Vector2i = v.wants.pop_front()
		var c: Chunk = main.world.get_chunk(p.x, p.y)
		var b := PackedByteArray()
		if c != null and c.stage == Chunk.Stage.READY:
			if c.modified: b = WorldSave.pack_chunk(c)
		else: b = main.world.save.packed_chunk(p.x, p.y)
		if b.is_empty(): link.send(v.id, Wire.SAME, Wire.places([p]))
		else: link.send(v.id, Wire.LAND, Wire.land(p, b))

## is the land they made from the seed ours? (Two kinds of computer may round a number differently, and a hill is a block higher)
func _compare(v: Visitor, p: Vector2i, print: int) -> void:
	var c: Chunk = main.world.get_chunk(p.x, p.y)
	if c == null or c.stage != Chunk.Stage.READY:
		if v.prints.size() < 8192: v.prints[p] = print
		return
	v.prints.erase(p)
	if c.modified or Wire.print_of(c) == print: return
	push_warning("Host: %s made other land at %s; sent ours" % [v.called, p])
	v.sent[p] = true
	link.send(v.id, Wire.LAND, Wire.land(p, WorldSave.pack_chunk(c)))

func _on_landed(c: Chunk) -> void:
	var p := Vector2i(c.cx, c.cz)
	for v: Visitor in visitors.values():
		if v.prints.has(p): _compare(v, p, v.prints[p])

## to those who are near enough to hear or see it
func _near(kind: int, d: Dictionary, but := 0) -> void:
	var b := PackedByteArray()
	for v: Visitor in visitors.values():
		if not v.in_world or v.id == but or v.at.distance_to(d.get("pos", d.get("at", v.at))) > Drove.HEARD: continue
		if b.is_empty(): b = Wire.pack(d)
		link.send(v.id, kind, b, kind == Wire.SHOT)

func pass_on(kind: int, d: Dictionary) -> void: _near(kind, d)

# ── chat and beds ──
## every line goes through the blocked words here before anybody sees it, yours too, and each gets it as they want it
func write(line: String) -> void: _tell_all(Link.HOST, called, line, filters())

func _tell_all(id: int, name: String, line: String, theirs: bool) -> void:
	var as_read := {}                    # with the filter, without it: made once, however many read it
	for wants: bool in [true, false]: as_read[wants] = Names.line_for(line, theirs, wants)
	if as_read[true] == "": return
	for v: Visitor in visitors.values():
		if v.in_world: link.send(v.id, Wire.SAY, Wire.pack({"who": id, "text": as_read[v.filters]}))
	Events.emit_event("chat", {"who": name, "text": as_read[filters()], "mine": id == Link.HOST})

func _said(v: Visitor, d: Dictionary) -> void:
	if d.has("filters"):
		v.filters = not Wire.no(d.filters)   # (on, unless they plainly said off)
		return
	if v.lines < 1.0:
		link.send(v.id, Wire.TELL, Wire.pack({"text": "Not so fast: that line wasn't sent."}))
		return
	v.lines -= 1.0
	_tell_all(v.id, v.called, Wire.text(d.get("text"), Names.LINE_MOST * 5), v.filters)

func lies_down(yes: bool) -> void: news.bed(0, yes)

# ── what is theirs ──
func _keep(v: Visitor, b: PackedByteArray) -> void:
	if b.size() > THINGS_MOST: return
	var d = Wire.unpack(b)
	if d == null: return
	var keep := {}
	for k in ["version", "pos", "yaw", "pitch", "flying", "selected", "inventory", "vitals"]:
		if d.has(k): keep[k] = d[k]
	if v.away > 0 or (v.step != null and not v.step.has(Wire.DOWN)): keep.pos = WorldSave.v3(v.at)      # (we know where they are)
	var bed := WorldSave.to_v3(Wire.dict(keep.get("vitals")).get("spawn"), Vector3.INF)
	if main.dims.dim == Dims.OVER and not moving and bed.is_finite() and absf(bed.x) < Wire.FAR and absf(bed.z) < Wire.FAR and bed.distance_to(v.home) > 0.5:
		var b0 := Vector3i(bed.floor()) - Vector3i(0, 1, 0)
		if main.world.is_ready_at(b0.x, b0.z) and main.world.get_block(b0.x, b0.y, b0.z) == Blocks.BED: v.home = bed
	book[v.key] = {"name": v.called, "dim": "" if moving else main.dims.dim, "things": JSON.parse_string(JSON.stringify(keep))}
	if v.home.is_finite(): book[v.key].home = WorldSave.v3(v.home)

func _clock() -> Dictionary:
	return {"time": main.time_of_day, "day": main.day, "storm": main.weather.storm.to_dict()}

func _process(dt: float) -> void:
	if main == null or main.world == null: return
	for v: Visitor in visitors.values():
		if not v.in_world:
			v.waited += dt
			if v.waited > PATIENCE: link.drop(v.id, 0.0)
			continue
		v.cells = minf(v.cells + CELLS_A_SECOND * dt, CELLS_A_SECOND * 4.0)
		v.room = minf(v.room + RUNS * dt, RUNS * 3.0)
		v.noise = minf(v.noise + 25.0 * dt, 40.0)
		v.lines = minf(v.lines + 0.7 * dt, 4.0)
		v.beds = minf(v.beds + 0.1 * dt, 3.0)
		if link.leaving(v.id) or moving: continue
		_flush()
		_serve(v)
		for p: Vector2i in v.compare.keys().slice(0, LOOKS_AT):
			var print: int = v.compare[p]
			v.compare.erase(p)
			_compare(v, p, print)
		v.dress_t -= dt
		if not v.dressed.is_empty() and v.dress_t <= 0.0:
			v.looks = v.dressed
			v.dressed = {}
			v.dress_t = 0.2
			friends[v.id].dress(v.looks.armor, v.looks.att)
			to_all(Wire.LOOKS, Wire.pack({"id": v.id, "looks": v.looks}), true, v.id)
	if moving: return
	_flush()
	var at: Array[Vector2i] = []
	for f: Friend in friends.values(): at.append(Vector2i(floori(f.position.x / 16.0), floori(f.position.z / 16.0)))
	main.world.also_at(at)
	if inside() == 0: return
	herd.step(dt)
	goods.step(dt)
	news.step(dt)
	watch_bed()
	_speak(dt, func(kind: int, b: PackedByteArray, sure: bool) -> void:
		if kind == Wire.LOOKS: b = Wire.pack({"id": Link.HOST, "looks": my_looks()})
		elif kind == Wire.MOVE: b.encode_u32(0, Link.HOST)
		to_all(kind, b, sure))
	_clock_t -= dt
	if _clock_t <= 0.0:
		_clock_t = 2.0
		to_all(Wire.CLOCK, Wire.pack(_clock()))

# ── to another dimension ──
func body_of(id: int) -> Player: return main.player if id == Link.HOST else friends.get(id)

## a line for everybody who has come in
func tell_all(text: String) -> void: to_all(Wire.TELL, Wire.pack({"text": text}))

## this game leaves: what was here is told, and from now on nothing is till everybody is over there
func setting_off(to: String) -> void:
	_flush()
	moving = true
	trip += 1
	to_all(Wire.SET_OFF, Wire.pack({"to": to}))
	for v: Visitor in visitors.values():
		if not v.in_world: continue
		goods.gone(v.id)
		herd.gone(v.id)
		news.gone(v.id)
		v.away = 2
		v.step = null
		v.put = 0
		v.woke = false
		v.wants.clear()
		v.compare.clear()
		v.sent.clear()
		v.prints.clear()
		friends[v.id].off()
	main.world.also_at([] as Array[Vector2i])

func arrived() -> void:
	_so.clear()
	_note_all()
	for v: Visitor in visitors.values(): v.at = Vector3.INF
	var all := Wire.places(changed.keys()).compress(FileAccess.COMPRESSION_ZSTD)
	for v: Visitor in visitors.values():
		if not v.in_world: continue
		v.at = beside_host()
		friends[v.id].position = v.at
		link.send(v.id, Wire.WENT, Wire.pack({"to": main.dims.dim, "n": trip, "at": WorldSave.v3(v.at), "yaw": main.player.yaw, "landing": WorldSave.v3(main.dims.landing), "changed": all, "changed_n": changed.size()}))
	moving = false

## a boss is down: it was everybody's fight
func fallen(type: String, at: Vector3) -> void:
	for v: Visitor in visitors.values():
		if v.step != null and v.at.distance_to(at) < Drove.BOSS: link.send(v.id, Wire.BEATEN, Wire.pack({"type": type, "pos": at}))

## what only this game can do for them: lighting a portal, calling the Cinder Tyrant
func _use(v: Visitor, d: Dictionary) -> void:
	if v.noise < 5.0: return
	v.noise -= 5.0
	var what := Wire.text(d.get("what"), 8)
	var held := v.step.held
	var why := ""
	if v.step.has(Wire.DOWN): return
	if what == "key" and d.get("at") is Vector3i and d.get("side") is Vector3i:
		var sheet := Dims.portal_for_key(held)
		if sheet == 0 or Vector3(d.at).distance_to(v.at) > REACH or (d.side as Vector3i).length_squared() != 1: return
		why = main.dims.light_portal(d.at, d.side, sheet)
	elif what == "effigy" and held == Dimensions.effigy():
		why = main.dims.call_tyrant(friends[v.id])
	else: return
	link.send(v.id, Wire.USED, Wire.pack({"what": what, "why": why}))
