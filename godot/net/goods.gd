class_name Goods
extends RefCounted
## Things in a world with friends in it: what lies about, chests and furnaces. All of it is the host's to keep, so nothing is there
## twice: a guest throws something down by asking, picks something up by asking, and has a chest or a furnace to themselves while
## they look into it.

const SEEN := 64.0
const REACH := 4.0
const PLACES := 0.2                  # seconds between two words about where moving things are
const TOO_FAR := 16.0                # who goes this far from the chest they have open has let go of it
const MOST_THROWN := 120             # so much of what lies about may be one guest's: then their oldest goes, never somebody else's
const MOST_STACK := 6000             # bytes of one stack, with what's in it

# ── the host's side ──
var host: Host
var _next := 1
var _known := {}                     # visitor's id -> {number: its stack as they know it}
var _t := 0.0
var lent := {}                       # Vector3i -> [visitor's id, "chest" or "furnace"]

func _init(h: Host = null) -> void:
	host = h

func gone(visitor: int) -> void:
	_known.erase(visitor)
	for p: Vector3i in lent.keys():
		if lent[p][0] == visitor: _back(p)

static func _in_it(data: Dictionary) -> Array:
	return data.slots if data.has("slots") else [data.get("input"), data.get("fuel"), data.get("output")]

func _back(p: Vector3i) -> void:
	var v: Host.Visitor = host.visitors.get(lent[p][0]) if lent.has(p) else null
	if v != null and v.tally != null: v.tally.let_go()
	lent.erase(p)
	host.main.block_entities.lent.erase(p)

func step(dt: float) -> void:
	_t -= dt
	if _t > 0.0: return
	_t = PLACES
	for p: Vector3i in lent.keys():
		if Vector3(p).distance_to(host.visitors[lent[p][0]].at) > TOO_FAR: _let_go(p)
	var drops: DropManager = host.main.drops
	for v: Host.Visitor in host.visitors.values():
		if v.step == null: continue                  # (not before their world is open)
		if not _known.has(v.id): _known[v.id] = {}
		var known: Dictionary = _known[v.id]
		var here := {}
		var new := []
		var at := []
		for d: Dictionary in drops.drops:
			if d.body.pos.distance_to(v.at) > SEEN: continue
			if not d.has("net"):
				d.net = _next
				_next += 1
			here[d.net] = true
			if not known.has(d.net) or known[d.net][0] != int(d.stack.count):
				known[d.net] = [int(d.stack.count), Vector3.INF]
				new.append({"n": d.net, "stack": d.stack, "at": d.body.pos, "vel": d.body.vel, "wait": d.delay})
			if d.body.pos.distance_squared_to(known[d.net][1]) > 0.0025:
				known[d.net][1] = d.body.pos
				at.append([d.net, d.body.pos, d.body.vel])
		var left := []
		for n: int in known.keys():
			if not here.has(n):
				left.append(n)
				known.erase(n)
		if not left.is_empty(): host.link.send(v.id, Wire.DROPS_GONE, Wire.pack({"n": left}))
		for i in range(0, new.size(), 40): host.link.send(v.id, Wire.DROPS_NEW, Wire.pack({"new": new.slice(i, i + 40)}))
		if not at.is_empty(): host.link.send(v.id, Wire.DROPS_AT, Wire.pack({"at": at}))

static func stack_of(v):
	if not v is Dictionary or var_to_bytes(v).size() > MOST_STACK: return null
	var s = Inventory._clean(v)
	if s != null:
		s.count = clampi(int(s.count), 1, maxi(Items.max_stack(int(s.id)), 1))
		if s.has("dur"): s.dur = clampi(int(s.dur), 1, maxi(int(Items.info(int(s.id)).get("dur", 1)), 1))
		if s.has("mag"): s.mag = clampi(int(s.mag), 0, maxi(Guns.mag_cap(s), 0))
	return s

## they let something fall
func put(v: Host.Visitor, d: Dictionary) -> void:
	var s = stack_of(d.get("stack"))
	if s == null: return
	if v.tally != null and not v.tally.pay(Tally.heap([s])) and host.note(v, "throws down %d %s and has none" % [s.count, Data.name_of(int(s.id))]): return
	var at := Wire.vec(d.get("at"))
	if at.distance_to(v.at) > Host.REACH + 2.0: at = v.at + Vector3(0, 1, 0)
	var drops: DropManager = host.main.drops
	var theirs := range(drops.drops.size()).filter(func(i: int) -> bool: return drops.drops[i].get("by", 0) == v.id)
	if theirs.size() >= MOST_THROWN: drops._remove(theirs[0])
	drops.spawn(s, at, Wire.vec(d.get("vel"), 12.0), Wire.number(d.get("wait"), 0.0, 2.0, 0.4))
	drops.drops[-1].by = v.id
	_t = 0.0

## they stand by something and have room for so many
func take(v: Host.Visitor, d: Dictionary) -> void:
	var drops: DropManager = host.main.drops
	var n := Wire.whole(d.get("n"), 1, 1 << 40)
	for i in drops.drops.size():
		var e: Dictionary = drops.drops[i]
		if int(e.get("net", 0)) != n: continue
		if e.delay > 0.1 or e.body.pos.distance_to(v.at) > REACH: return
		var got: Dictionary = e.stack.duplicate(true)
		got.count = clampi(Wire.whole(d.get("room"), 1, 9999, 1), 1, int(e.stack.count))
		host.link.send(v.id, Wire.GOT, Wire.pack({"n": n, "stack": got, "said": v.tally.give(Tally.heap([got])) if v.tally != null else 0}))
		if got.count >= int(e.stack.count): drops._remove(i)
		else:
			e.stack.count = int(e.stack.count) - int(got.count)
			drops._update_copies(e)
		_t = 0.0
		return

## they open a chest or a furnace: it's theirs until they close it
func borrow(v: Host.Visitor, d: Dictionary) -> void:
	var p = d.get("at")
	if not p is Vector3i: return
	var no := func(why: String) -> void: host.link.send(v.id, Wire.LENT, Wire.pack({"at": p, "no": why}))
	var w: VoxelWorld = host.main.world
	if not w.is_ready_at(p.x, p.z) or Vector3(p).distance_to(v.at) > Host.REACH: return no.call("")
	var id := w.get_block(p.x, p.y, p.z)
	var kind := "chest" if id == Blocks.CHEST else ("furnace" if BlockEntities.is_furnace(id) else "")
	if kind == "": return no.call("")
	if lent.has(p):
		if lent[p][0] == v.id: _back(p)
		else: return no.call("%s has that open." % host.visitors[lent[p][0]].called)
	if host.main.interaction.open_at == p: return no.call("%s has that open." % host.called)
	for q: Vector3i in lent.keys(): if lent[q][0] == v.id: _back(q)
	lent[p] = [v.id, kind, Time.get_ticks_msec()]
	host.main.block_entities.lent[p] = true
	var data: Dictionary = host.main.block_entities.chest_at(p) if kind == "chest" else host.main.block_entities.furnace_at(p)
	host.link.send(v.id, Wire.LENT, Wire.pack({"at": p, "kind": kind, "data": data, "said": v.tally.opens(Tally.heap(_in_it(data))) if v.tally != null else 0}))

## how it is now, and with "done" it's everybody's again
func give_back(v: Host.Visitor, d: Dictionary) -> void:
	var p = d.get("at")
	if not p is Vector3i or not lent.has(p) or lent[p][0] != v.id: return
	var data := Wire.dict(d.get("data"))
	var be: BlockEntities = host.main.block_entities
	if v.tally != null and v.tally.open != null:          # (what's in it now came out of it, or out of their bag, or was cooked there)
		var what := []
		for s in (Wire.list(data.get("slots")).slice(0, BlockEntities.CHEST_SIZE) if lent[p][1] == "chest" else [data.get("input"), data.get("fuel"), data.get("output")]): what.append(stack_of(s))
		var h := Tally.heap(what)
		var now := Time.get_ticks_msec()
		if lent[p][1] == "furnace":
			v.tally.turns = mini((now - lent[p][2]) / int(Crafting.COOK_TIME * 1000.0) + 2, 4096)
			data = _burning(v, be.furnaces.get(p, {}), data)
		if v.tally.pay(h):
			v.tally.gain(h)
			v.tally.open = h
		elif host.note(v, "lays things into %s that they haven't got" % ("a chest" if lent[p][1] == "chest" else "a furnace")):
			_back(p)
			if not Wire.yes(d.get("done")):           # (theirs shows what isn't so: they may look again)
				host.link.send(v.id, Wire.LENT, Wire.pack({"at": p, "gone": true}))
				host.link.send(v.id, Wire.LENT, Wire.pack({"at": p, "no": "The host's game couldn't follow that. Open it again"}))
			return
	if lent[p][1] == "chest" and be.chests.has(p):
		var slots := Wire.list(data.get("slots"))
		for i in mini(slots.size(), BlockEntities.CHEST_SIZE): be.chests[p].slots[i] = stack_of(slots[i])
	elif lent[p][1] == "furnace" and be.furnaces.has(p):
		var f: Dictionary = be.furnaces[p]
		for k in ["input", "fuel", "output"]: f[k] = stack_of(data.get(k))
		for k in ["burn", "burn_max", "cook"]: f[k] = Wire.number(data.get(k), 0.0, 100000.0)
	if Wire.yes(d.get("done")): _back(p)

## how a furnace burns is their game's word, as long as there was something to burn
func _burning(v: Host.Visitor, was: Dictionary, data: Dictionary) -> Dictionary:
	var out := data.duplicate()
	var burn := Wire.number(data.get("burn"), 0.0, 100000.0)
	var most := Wire.number(data.get("burn_max"), 0.0, 100000.0)
	var had := float(was.get("burn", 0.0))
	out.cook = Wire.number(data.get("cook"), 0.0, Crafting.COOK_TIME)
	if burn <= had: return out
	var with := v.tally.owned().filter(func(id: int) -> bool: return is_equal_approx(Items.fuel_of(id), most))
	if burn > most or with.is_empty(): out.burn = had
	elif with.size() == 1: v.tally.pay(Tally.one(with[0]))
	return out

## the block a guest looked into is gone
func broken(p: Vector3i) -> void:
	if lent.has(p): _let_go(p)

func _let_go(p: Vector3i) -> void:
	host.link.send(lent[p][0], Wire.LENT, Wire.pack({"at": p, "gone": true}))
	_back(p)

# ── a guest's side ──
var guest: Guest
var _asked := {}                     # number -> when we asked for it
var mine := {}                       # what we have open: {at, kind, data}
var heard := 0                       # the number of the last thing the host gave us or took
var _said := 0
var _save_t := 0.0

static func for_guest(g: Guest) -> Goods:
	var o := Goods.new()
	o.guest = g
	return o

func drop(n: int):
	for d: Dictionary in guest.main.drops.drops: if int(d.get("net", 0)) == n: return d
	return null

func appear(d: Dictionary) -> void:
	var drops: DropManager = guest.main.drops
	for e in Wire.list(d.get("new")):
		if not e is Dictionary: continue
		var s = stack_of(e.get("stack"))
		var n := Wire.whole(e.get("n"), 1, 1 << 40)
		if s == null: continue
		var old = drop(n)
		if old != null:
			old.stack = s
			drops._update_copies(old)
			_asked.erase(n)
			continue
		drops.spawn(s, Wire.vec(e.get("at")) + Vector3(0, 0.125, 0), Wire.vec(e.get("vel"), 60.0), Wire.number(e.get("wait"), 0.0, 5.0))
		drops.drops[-1].net = n

func move(d: Dictionary) -> void:
	for e in Wire.list(d.get("at")):
		if not e is Array or e.size() != 3: continue
		var o = drop(Wire.whole(e[0], 1, 1 << 40))
		if o == null: continue
		var at := Wire.vec(e[1])
		if o.body.pos.distance_to(at) > 0.4 or Wire.vec(e[2]) == Vector3.ZERO: o.body.pos = at
		o.body.vel = Wire.vec(e[2], 60.0)

func vanish(ns: Array) -> void:
	var drops: DropManager = guest.main.drops
	for i in range(drops.drops.size() - 1, -1, -1):
		if int(drops.drops[i].get("net", 0)) in ns: drops._remove(i)

## DropManager says: we stand by it, and have room
func want(d: Dictionary, room: int) -> void:
	var n := int(d.get("net", 0))
	var now := Time.get_ticks_msec()
	if n == 0 or now - int(_asked.get(n, -10000)) < 1000: return
	_asked[n] = now
	guest.link.send(Link.HOST, Wire.TAKE, Wire.pack({"n": n, "room": room}))

func got(d: Dictionary) -> void:
	hear(d)
	var s = stack_of(d.get("stack"))
	if s == null: return
	vanish([Wire.whole(d.get("n"), 1, 1 << 40)])
	var n := int(s.count)
	var left = guest.main.inventory.add_stack(s)
	Events.emit_event("sfx", {"name": "pop", "pitch": randf_range(0.85, 1.25)})
	Events.emit_event("item_picked_up", {"id": int(s.id), "count": n - (int(left.count) if left != null else 0)})
	if left != null: throw(left, guest.main.player.eye_position(), Vector3.ZERO, 1.5)
	guest.main.inventory.changed()

func hear(d: Dictionary) -> void: heard = maxi(heard, Wire.whole(d.get("said"), 0, 1 << 40))

## what's in our hands and in no bag: on the mouse, in the crafting grid, in what we have open
func hand() -> Array:
	var out := []
	var c = guest.main.ui.container if guest.main.ui != null else null
	if c != null and c.is_open: out = [c.logic.cursor] + c.logic.grid
	if not mine.is_empty(): out += _in_it(mine.data)
	return out.filter(func(s) -> bool: return s != null)

func sorting() -> bool:
	var c = guest.main.ui.container if guest.main.ui != null else null
	return c != null and c.is_open and c.logic.dragging

## the host says these can't be ours
func taken(d: Dictionary) -> void:
	hear(d)
	var n := {}
	var u := {}
	for id in Wire.dict(d.get("n")): if id is int: n[id] = Wire.whole(d.n[id], 0, 1 << 30)
	for id in Wire.dict(d.get("u")): if id is int: u[id] = Wire.whole(d.u[id], 0, 1 << 30)
	var inv: Inventory = guest.main.inventory
	Tally.take_out([inv.slots, inv.armor], n, u)
	inv.changed()
	if not n.is_empty(): guest.say("The host's game doesn't know where your %s came from. It's gone again." % Data.name_of(n.keys()[0]))

func throw(stack: Dictionary, at: Vector3, vel: Vector3, wait: float) -> void:
	guest.speak_up()
	guest.link.send(Link.HOST, Wire.PUT, Wire.pack({"stack": stack, "at": at, "vel": vel, "wait": wait}))

func open(p: Vector3i) -> void:
	guest.link.send(Link.HOST, Wire.BORROW, Wire.pack({"at": p}))

func lent_us(d: Dictionary) -> void:
	hear(d)
	var p = d.get("at")
	if not p is Vector3i: return
	if Wire.yes(d.get("gone")):
		if not mine.is_empty() and mine.at == p:
			mine = {}
			guest.main.ui.close_container()
		return
	if d.has("no"):
		if String(d.no) != "": Events.emit_event("toast", {"text": Wire.text(d.no, 80)})
		return
	var data := Wire.dict(d.get("data"))
	var kind := Wire.text(d.get("kind"), 12)
	if Game.state != Game.State.PLAYING or not kind in ["chest", "furnace"]:
		guest.link.send(Link.HOST, Wire.RETURN, Wire.pack({"at": p, "data": data, "done": true}))
		return
	if kind == "chest":
		var slots := []
		var from := Wire.list(data.get("slots"))
		for i in BlockEntities.CHEST_SIZE: slots.append(stack_of(from[i]) if i < from.size() else null)
		mine = {"at": p, "kind": kind, "data": {"slots": slots}}
	else:
		var f := Crafting.new_furnace()
		for k in ["input", "fuel", "output"]: f[k] = stack_of(data.get(k))
		for k in ["burn", "burn_max", "cook"]: f[k] = Wire.number(data.get(k), 0.0, 100000.0)
		mine = {"at": p, "kind": kind, "data": f}
	_said = hash(mine.data)
	guest.main.interaction.opened(kind, p, mine.data)

func closed() -> void:
	if mine.is_empty(): return
	guest.link.send(Link.HOST, Wire.RETURN, Wire.pack({"at": mine.at, "data": mine.data, "done": true}))
	mine = {}

func run_on(dt: float) -> void:
	if mine.is_empty(): return
	if mine.kind == "furnace" and Game.simulating(): Crafting.tick_furnace(mine.data, dt)
	_save_t -= dt
	if _save_t > 0.0: return
	_save_t = 0.25
	tell()

## what's in it now, if that's another than we said last
func tell() -> void:
	if mine.is_empty(): return
	var h := hash(mine.data)
	if h == _said: return
	_said = h
	guest.link.send(Link.HOST, Wire.RETURN, Wire.pack({"at": mine.at, "data": mine.data}))
