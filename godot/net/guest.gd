class_name Guest
extends Company
## You in a friend's world. The land is made here from the seed, but the host's game says what happens in it: what you do shows
## at once and is asked for, and if the host says otherwise, it's put right.

signal answered(why: String)         # "": you're in, and the world is opening. Else why not

const SECRET := "user://visitor.key"

var you := 0
var info := {}                       # the world, for main._start_world
var land: FarLand
var spawn := Vector3.ZERO
var _changed := {}                   # chunks the host's world has changed: they wait for its word
var _asked := {}                     # ...and have been asked for
var _want: Array[Vector2i] = []
var _late := {}                      # Vector2i -> cells that came while the chunk was being made
var _prints := {}
var _renew: Array[Vector2i] = []
var _applying := false
var _mine: Array = []                # changes of yours not said yet
var _seq := 0
var _batches := {}                   # seq -> positions
var _pending := {}                   # Vector3i -> how many of your changes there the host hasn't answered
var _held := {}                      # Vector3i -> [id, meta]: what the host said about it meanwhile
var _things_t := 6.0
var _why := ""
var _clock := {}
var herd: Drove
var goods: Goods
var _trip := 0                       # the journey to another dimension that's on its way

const NOBODY := "Nobody answered there. Is the world open, and are you both on the same network? Windows and newer Macs also ask once whether Highloam may use the network: both of you have to allow it."

func join(m: Node, my_name: String, address: String, port := Link.PORT) -> Error:
	start(m, my_name)
	return link.reach(address, port)

func _came(_id: int) -> void:
	link.send(Link.HOST, Wire.HELLO, Wire.pack({"proto": Wire.PROTOCOL, "app": Game.app_version(), "name": called, "key": secret(), "filters": filters()}))

func _gone(_id: int) -> void:
	if you == 0: answered.emit(_why if _why != "" else NOBODY)
	else: lost(_why if _why != "" else "The connection to the host was lost.")

func lost(why: String) -> void:
	Events.emit_event("company_lost", {"why": why})

## who you are, to every world you visit: a random number that stays on this computer. The host sees only what's made of it
static func secret() -> String:
	var b := FileAccess.get_file_as_bytes(SECRET) if FileAccess.file_exists(SECRET) else PackedByteArray()
	if b.size() != 32:
		b = Crypto.new().generate_random_bytes(32)
		var f := FileAccess.open(SECRET, FileAccess.WRITE)
		if f != null: f.store_buffer(b)
	return b.hex_encode().sha256_text()

func _got(_id: int, kind: int, b: PackedByteArray) -> void:
	if you == 0:
		if kind == Wire.WELCOME: _welcome(Wire.unpack(b))
		elif kind == Wire.SORRY: _why = Wire.text(Wire.dict(Wire.unpack(b)).get("why"), 200)
		return
	match kind:
		Wire.SORRY: _why = Wire.text(Wire.dict(Wire.unpack(b)).get("why"), 200)
		Wire.LAND: _land(Wire.to_land(b))
		Wire.SAME:
			var ps = Wire.to_places(b, 256)
			if ps != null:
				for p: Vector2i in ps: _changed.erase(p); _asked.erase(p)
		Wire.SO:
			var d = Wire.to_cells(b)
			if d != null:
				for c: Array in d.cells: _so(c)
		Wire.HEARD:
			var d = Wire.to_cells(b)
			if d != null: _heard(d.seq)
		Wire.MOVE:
			var s := Wire.to_step(b)
			if s != null and friends.has(s.who): friends[s.who].hear(s)
		Wire.LOOKS:
			var d := Wire.dict(Wire.unpack(b))
			_dress(Wire.whole(d.get("id"), 0, 0x7fffffff), d.get("looks"))
		Wire.JOINED:
			var d := Wire.dict(Wire.unpack(b))
			var id := Wire.whole(d.get("id"), 0, 0x7fffffff)
			if id > 0 and id != you and not friends.has(id) and friends.size() < Link.SEATS and main.world != null:
				_new_friend(id, Wire.text(d.get("name"), 24))
				say("%s joined" % friends[id].called)
		Wire.LEFT:
			var id := Wire.whole(Wire.dict(Wire.unpack(b)).get("id"), 0, 0x7fffffff)
			if friends.has(id):
				say("%s left" % friends[id].called)
				_forget(id)
		Wire.MOBS_AT:
			var all = Wire.to_mobs_at(b)
			if all != null: herd.move(all)
		Wire.MOBS_NEW, Wire.MOBS_ARE, Wire.MOBS_GONE, Wire.DROPS_NEW, Wire.DROPS_AT, Wire.DROPS_GONE, Wire.GOT, Wire.TAKEN, Wire.LENT, Wire.STRIKE, Wire.FIRE, Wire.FELL, Wire.NIGHT, Wire.TELL, Wire.SAY, Wire.HURT, Wire.PUSH, Wire.BEATEN, Wire.HEAR, Wire.SHOT:
			var d = Wire.unpack(b)
			if d != null and herd != null and main.world != null: _told_of(kind, d)
		Wire.SET_OFF, Wire.WENT, Wire.USED:
			var d = Wire.unpack(b)
			if d == null or herd == null or main.world == null or main.player == null: return
			if kind == Wire.SET_OFF: main.dims.set_off(Wire.text(d.get("to"), 12))
			elif kind == Wire.WENT: _went(d)
			else:
				goods.hear(d)
				if Wire.text(d.get("what"), 8) == "meal": main.interaction.fed(d.at if d.get("at") is Vector3i else Vector3i.ZERO, Wire.text(d.get("why"), 120))
				else: main.dims.used(Wire.text(d.get("what"), 8), Wire.text(d.get("why"), 120))
		Wire.CLOCK: _set_clock(Wire.dict(Wire.unpack(b)))
		Wire.PUT_BACK:
			if main.player != null: main.player.spawn_at(WorldSave.to_v3(Wire.dict(Wire.unpack(b)).get("at"), main.player.position))

func _told_of(kind: int, d: Dictionary) -> void:
	if main.player == null or main.mobs == null: return
	match kind:
		Wire.MOBS_NEW: herd.meet(d)
		Wire.MOBS_ARE: herd.are(Wire.list(d.get("are")))
		Wire.MOBS_GONE: herd.leave(Wire.list(d.get("n")))
		Wire.DROPS_NEW: goods.appear(d)
		Wire.DROPS_AT: goods.move(d)
		Wire.DROPS_GONE: goods.vanish(Wire.list(d.get("n")))
		Wire.GOT: goods.got(d)
		Wire.TAKEN: goods.taken(d)
		Wire.LENT: goods.lent_us(d)
		Wire.HEAR, Wire.SHOT: heard(kind, d)
		Wire.STRIKE: Happenings.struck(main, d)
		Wire.FIRE: Happenings.burn(main, d)
		Wire.FELL: Happenings.fell(main, d)
		Wire.NIGHT: main.night_passes({"day": Wire.whole(d.get("day"), main.day, main.day + 1, main.day), "wakes": Wire.number(d.get("wakes"), 0.0, 1.0, 0.26)})
		Wire.TELL:
			say(Wire.text(d.get("text"), 200))
			if d.has("drained"): main.hollows.down[Wire.text(d.drained, 32)] = true
			if Wire.yes(d.get("heals")) and not main.survival.dead: main.survival.health = Survival.MAX_HEALTH
		Wire.SAY:
			var who := Wire.whole(d.get("who"), 0, 0x7fffffff)
			if who == you or friends.has(who): Events.emit_event("chat", {"who": called if who == you else friends[who].called, "text": Names.line_for(Wire.text(d.get("text"), Names.LINE_MOST), false, filters()), "mine": who == you})
		Wire.PUSH: main.player.knockback(Wire.vec(d.get("way"), 40.0), Wire.number(d.get("up"), 0.0, 20.0))
		Wire.BEATEN: Events.emit_event("mob_killed", {"type": Wire.text(d.get("type"), 32), "pos": Wire.vec(d.get("pos")), "by_player": true})
		Wire.HURT:
			var out := {"amount": Wire.number(d.get("amount"), 0.0, 1000.0), "cause": Wire.text(d.get("cause"), 120)}
			if d.get("from") is Vector3: out.from = Wire.vec(d.from)
			for k in ["fire", "air"]: if d.has(k): out[k] = Wire.number(d[k], 0.0, 60.0)
			for k in ["raw", "wear"]: if d.get(k) is bool: out[k] = d[k]
			if herd.puppets.has(d.get("mob")): out.mob = herd.puppets[d.mob]
			if d.has("snared"): main.player.snared = Wire.number(d.snared, 0.0, 10.0)
			Events.emit_event("player_damage", out)

## main has made everybody and everything: from here on they ask the host
func ready_to_play() -> void:
	herd = Drove.for_guest(self)
	goods = Goods.for_guest(self)
	main.mobs.strike = herd.strike
	main.drops.ask = goods.want
	main.drops.lay = goods.throw
	main.interaction.lend = goods.open
	main.interaction.ask = use
	main.felling.taking = _take_out
	Events.on("container_closed", _on_closed)
	Events.on("got_up", _on_up)
	Events.on("player_died", _on_down)
	Events.on("setting_changed", _on_setting)
	Events.on("came_by", _on_came_by)
	hear()

func _exit_tree() -> void:
	super._exit_tree()
	Events.off("container_closed", _on_closed)
	Events.off("got_up", _on_up)
	Events.off("player_died", _on_down)
	Events.off("setting_changed", _on_setting)
	Events.off("came_by", _on_came_by)

## the host's word for these is on its way: here they go with the picture of the tree
func _take_out(cells: Array[Vector3i]) -> void:
	_applying = true
	main.world.fill(cells, Blocks.AIR)
	_applying = false

func _on_setting(d: Dictionary) -> void:
	if d.key == "chat_filter" and you != 0: link.send(Link.HOST, Wire.SAY, Wire.pack({"filters": filters()}))

func write(line: String) -> void: link.send(Link.HOST, Wire.SAY, Wire.pack({"text": line.left(Names.LINE_MOST)}))
func lies_down(yes: bool) -> void: link.send(Link.HOST, Wire.BED, Wire.pack({"lies": yes}))

func _on_closed(_d: Dictionary) -> void:
	speak_up()
	goods.closed()
	tell_things()

## what we've done so far is said first, so that whatever comes next can be understood
func speak_up() -> void:
	if you == 0 or main.world == null: return
	goods.tell()
	_ask()

## a fish, a reward, a gift, a trade: the host didn't see it
func _on_came_by(d: Dictionary) -> void:
	if you == 0 or main.world == null: return
	speak_up()
	link.send(Link.HOST, Wire.FROM, Wire.pack(d))
## said at once and for certain: otherwise whoever gets up again quickly seems to leap there, and is put back where they fell
func _on_down(_d: Dictionary) -> void:
	if you != 0 and main.player != null: link.send(Link.HOST, Wire.MOVE, Wire.step(my_step()), true)
func _on_up(_d: Dictionary) -> void: _up = true
var _up := false

func pass_on(kind: int, d: Dictionary) -> void:
	link.send(Link.HOST, kind, Wire.pack(d), kind == Wire.SHOT)

func _dress(id: int, looks) -> void:
	if not friends.has(id): return
	var l := looks_of(looks if looks is Dictionary else null)
	friends[id].dress(l.armor, l.att)

# ── coming in ──
func _welcome(d) -> void:
	if d == null: return
	var w := Wire.dict(d.get("world"))
	you = Wire.whole(d.get("you"), 2, 0x7fffffff, 2)
	var rules := Wire.dict(w.get("rules"))
	var diff := Wire.text(rules.get("difficulty"), 16)
	var s := Wire.dict(w.get("seasons"))
	_clock = Wire.dict(d.get("clock"))
	info = {"visit": Wire.text(w.get("id"), 200).sha256_text().left(32), "id": "", "name": Wire.text(w.get("name"), 60), "seed": Wire.whole(w.get("seed"), -(1 << 62), 1 << 62) if w.get("seed") is int else 0,
		"gen": Wire.whole(w.get("gen"), 1, Game.NEWEST_GEN, 1), "mode": "creative" if Wire.text(w.get("mode"), 16) == "creative" else "survival",
		"rules": {"difficulty": diff if diff in Game.DIFFICULTIES else "normal", "keep_inventory": Wire.yes(rules.get("keep_inventory"))},
		"created": Wire.whole(w.get("created"), 0, 1 << 50), "seasons": {"from": Wire.whole(s.get("from"), 0, Seasons.YEAR, Seasons.BEGINS), "north": Wire.number(s.get("north"), -9, 9), "south": Wire.number(s.get("south"), -9, 9)},
		"care": Wire.dict(w.get("care")), "hollows": {"down": Wire.list(Wire.dict(w.get("hollows")).get("down")).filter(func(k) -> bool: return k is String).slice(0, 4096)}, "time": Wire.number(_clock.get("time"), 0.0, 1.0, 0.3), "day": Wire.whole(_clock.get("day"), 1, 1 << 30, 1), "weather": storm_of(_clock.get("storm"))}
	info.seed = w.seed if w.get("seed") is int else 0        # (whole numbers this large don't go through a float)
	var home := WorldSave.to_v3(d.get("home"))
	spawn = WorldSave.to_v3(d.get("spawn"), home)
	var dim := Wire.text(d.get("dim"), 12)
	info.dim = dim if Dims.ALL.has(dim) else Dims.OVER
	info.dim_gate = {info.dim: WorldSave.v3(WorldSave.to_v3(d.get("landing"), spawn))}
	land = FarLand.new(Game.WORLDS_DIR.get_base_dir() + "/visits/" + info.visit)
	land.things = d.get("things") if d.get("things") is Dictionary else {"pos": WorldSave.v3(spawn), "vitals": {"spawn": WorldSave.v3(home), "world_spawn": WorldSave.v3(home)}}
	_read_changed(d)
	_here = [{"id": Link.HOST, "name": Wire.text(d.get("host"), 24), "looks": d.get("looks")}]
	for o in Wire.list(d.get("here")).slice(0, Link.SEATS): if o is Dictionary: _here.append(o)
	answered.emit("")

var _here: Array = []

func _read_changed(d: Dictionary) -> void:
	var n := Wire.whole(d.get("changed_n"), 0, 1 << 20)
	if n == 0 or not d.get("changed") is PackedByteArray: return
	var ps = Wire.to_places((d.changed as PackedByteArray).decompress(n * 8, FileAccess.COMPRESSION_ZSTD), 1 << 20)
	if ps != null:
		for p: Vector2i in ps: _changed[p] = true

# ── to another dimension ──
func body_of(id: int) -> Player: return main.player if id == you else friends.get(id)

## the host is there: this game's land goes, and the new one is made
func _went(d: Dictionary) -> void:
	var to := Wire.text(d.get("to"), 12)
	if not Dims.ALL.has(to) or main.dims.traveling: return
	_trip = Wire.whole(d.get("n"), 0, 1 << 30)
	for all in [_changed, _asked, _want, _late, _prints, _renew, _mine, _batches, _pending, _held]: all.clear()
	_read_changed(d)
	land = FarLand.new(land.dir)
	herd.puppets.clear()
	goods.mine = {}
	goods._asked.clear()
	bed = null
	for f: Friend in friends.values(): f.off()
	var at := WorldSave.to_v3(d.get("at"))
	Game.world_info["dim_gate"] = {to: WorldSave.v3(WorldSave.to_v3(d.get("landing"), at))}
	main.player.yaw = Wire.number(d.get("yaw"), -1000.0, 1000.0)
	main.dims.travel(to, 0, at)
	link.send(Link.HOST, Wire.HERE, Wire.pack({"n": _trip, "there": false}))

func arrived() -> void:
	_up = false
	_mine.clear()
	link.send(Link.HOST, Wire.HERE, Wire.pack({"n": _trip, "there": true}))

## asks the host for what only its game can do
func use(what: String, d := {}) -> void:
	d.what = what
	link.send(Link.HOST, Wire.MOVE, Wire.step(my_step()), true)        # (with what's in your hand now)
	link.send(Link.HOST, Wire.USE, Wire.pack(d))

static func storm_of(v) -> Dictionary:
	var d := Wire.dict(v)
	var out := {}
	for k in ["timer", "length", "rain", "target", "gloom"]: out[k] = Wire.number(d.get(k), 0.0, 100000.0)
	out.stage = Wire.whole(d.get("stage"), 0, 16)
	out.thunder = Wire.yes(d.get("thunder"))
	out.brews = Wire.yes(d.get("brews"))
	return out

## main has made the world and is about to have its land made
func settle(world: VoxelWorld) -> void:
	world.gate = _may_make
	world.landed = _landed
	world.told = _told
	for o: Dictionary in _here:
		var id := Wire.whole(o.get("id"), 1, 0x7fffffff, 1)
		if id != you and not friends.has(id):
			_new_friend(id, Wire.text(o.get("name"), 24))
			_dress(id, o.get("looks"))
	Game.together = true

func stop() -> void:
	if link.on and main.player != null:
		tell_things()
		link.send(Link.HOST, Wire.BYE, PackedByteArray())
		link.part()
	if main.world != null: main.world.gate = Callable(); main.world.landed = Callable(); main.world.told = Callable()
	super.stop()

# ── land ──
func _may_make(p: Vector2i) -> bool:
	if not _changed.has(p) or land.has(p): return true
	if not _asked.has(p):
		_asked[p] = true
		_want.append(p)
	return false

func _land(d) -> void:
	if d == null: return
	_changed[d.at] = true
	_asked.erase(d.at)
	land.put(d.at, d.packed)
	if main.world != null and main.world.chunks.has(d.at): _renew.append(d.at)      # (ours was made otherwise)

func _landed(c: Chunk) -> void:
	var p := Vector2i(c.cx, c.cz)
	if land.has(p) and p not in _renew: land.forget(p)
	if not c.modified: _prints[p] = Wire.print_of(c)
	if not _late.has(p): return
	var cells: Array = _late[p]
	_late.erase(p)
	for e: Array in cells: _so(e)

# ── blocks ──
func _told(p: Vector3i, id: int, meta: int, was: int) -> void:
	if _applying: return
	_changed[Vector2i(p.x >> 4, p.z >> 4)] = true
	_mine.append([p, id, meta, was])
	_pending[p] = int(_pending.get(p, 0)) + 1

func _ask() -> void:
	while not _mine.is_empty():
		var some := _mine.slice(0, 1000)
		_mine = _mine.slice(1000)
		_seq += 1
		_batches[_seq] = some.map(func(c: Array) -> Vector3i: return c[0])
		link.send(Link.HOST, Wire.ASK, Wire.cells(some, _seq))

func _heard(seq: int) -> void:
	for p: Vector3i in _batches.get(seq, []):
		_pending[p] = int(_pending.get(p, 1)) - 1
		if _pending[p] > 0: continue
		_pending.erase(p)
		if _held.has(p):
			var h: Array = _held[p]
			_held.erase(p)
			_put(p, h[0], h[1])
	_batches.erase(seq)

func _so(c: Array) -> void:
	var p: Vector3i = c[0]
	var at := Vector2i(p.x >> 4, p.z >> 4)
	_changed[at] = true
	if main.world == null: return
	var ch: Chunk = main.world.chunks.get(at)
	if ch == null and not land.has(at): return                  # (it's in what the host sends when we get there)
	if ch == null or ch.stage != Chunk.Stage.READY or at in _renew:
		if not _late.has(at): _late[at] = []
		_late[at].append(c)
	elif _pending.has(p): _held[p] = [c[1], c[2]]
	else: _put(p, c[1], c[2])

func _put(p: Vector3i, id: int, meta: int) -> void:
	var w: VoxelWorld = main.world
	var now := w.get_block(p.x, p.y, p.z)
	if now == id and w.get_meta_at(p.x, p.y, p.z) == meta: return
	_applying = true
	w.set_block(p.x, p.y, p.z, id, meta)
	_applying = false
	if id == Blocks.WATER and now == Blocks.ICE and main.seasons != null: main.seasons.frost.holes[p] = main.seasons.today
	if now != Blocks.AIR and id == Blocks.AIR and main.player != null and Vector3(p).distance_to(main.player.position) < 24.0:
		# somebody has broken it: chips and the sound of it
		Events.emit_event("sfx", {"name": "break", "mat": Blocks.sounds[now], "pos": Vector3(p) + Vector3.ONE * 0.5, "vol": 0.8})
		Events.emit_event("vfx_burst", {"pos": Vector3(p) + Vector3.ONE * 0.5, "tile": Blocks.tex[now * 4 + 1], "n": 10})
	elif now == Blocks.AIR and Blocks.solid[id] == 1 and main.player != null and Vector3(p).distance_to(main.player.position) < 24.0:
		Events.emit_event("sfx", {"name": "place", "mat": Blocks.sounds[id], "pos": Vector3(p) + Vector3.ONE * 0.5, "vol": 0.8})

# ── the hour and the sky ──
func _set_clock(d: Dictionary) -> void:
	_clock = d
	if main.world == null or main.weather == null: return
	var day := Wire.whole(d.get("day"), 1, 1 << 30, 1)
	var time := Wire.number(d.get("time"), 0.0, 1.0, main.time_of_day)
	if day != main.day or absf(time - main.time_of_day) * 1200.0 > 3.0:
		main.day = day
		main.time_of_day = time
		Game.time_of_day = time
	main.weather.storm.follow(storm_of(d.get("storm")))

func tell_things() -> void:
	speak_up()
	var d: Dictionary = main._player_data()
	if goods != null:
		d.hand = goods.hand()
		d.open = not goods.mine.is_empty()
		d.heard = goods.heard
	link.send(Link.HOST, Wire.THINGS, Wire.pack(d))

func _process(dt: float) -> void:
	if you == 0 or main == null or main.world == null or not link.on: return
	if not _want.is_empty():
		link.send(Link.HOST, Wire.WANT, Wire.places(_want.slice(0, 256)))
		_want = _want.slice(256)
	if _prints.size() > 0:
		link.send(Link.HOST, Wire.PRINTS, Wire.prints(_prints))
		_prints = {}
	for p: Vector2i in _renew.duplicate():
		if main.world.renew(p): _renew.erase(p)
	_ask()
	if herd != null:
		herd.run_on(dt)
		goods.run_on(dt)
		if main.player != null and Game.state != Game.State.LOADING: watch_bed()
	if Game.state == Game.State.LOADING: return
	if _up:
		_up = false
		link.send(Link.HOST, Wire.MOVE, Wire.step(my_step()), true)
		tell_things()
		link.send(Link.HOST, Wire.UP, Wire.pack({}))
	_speak(dt, func(kind: int, b: PackedByteArray, sure: bool) -> void: link.send(Link.HOST, kind, b, sure))
	_things_t -= dt
	if _things_t <= 0.0 and not goods.sorting():
		_things_t = 6.0
		tell_things()
