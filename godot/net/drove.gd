class_name Drove
extends RefCounted
## The creatures of a world with friends in it. The host's game thinks for all of them and tells each guest about those near them:
## who there is, fifteen times a second where, ten times a second what has changed in how they are. A guest's game has the
## same creatures, drawn by the same code, but they do only what they're told; a blow a guest lands is asked of the host.

const SEEN := 80.0                   # blocks: this near you're told of one...
const LOST := 96.0                   # ...and this far you're not any more
const BOSS := 200.0
const MOVES := 1.0 / 15.0
const NEWS := 0.1
const HEARD := 40.0                  # and what there is to hear, this near
const HAND := 7.5                    # how far off a guest's hand may land a blow, and their shot
const SHOT_FAR := 140.0
const HARDEST := 80.0
const BLOWS := 45.0                  # a second (a blunderbuss is a dozen at once)

# ── what about a creature has to be known to draw it: every plain variable of its script but these ──
const OWN_BUSINESS := ["ai_t", "panic", "angry", "age", "memory", "hold", "target_yaw", "strafe", "regrow", "sees", "dark", "sky", "blk", "sky_raw", "tick_every", "trod",
	"flee_yaw", "move_off", "kb", "state_t", "net", "guided", "yaw", "hspeed", "vel_y", "on_ground", "walking", "sight", "speed", "trail", "rest", "stood", "ang", "v", "told", "lost_at", "fooled"]
const KINDS := [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_VECTOR2, TYPE_VECTOR3, TYPE_STRING, TYPE_PACKED_VECTOR3_ARRAY]
const FADES := {"hurt": 1.0, "attack_anim": 3.0, "dead": -1.0}       # these run on by themselves, so much a second
static var _shown := {}

static func shown(m: Mob) -> Array:
	var s: Script = m.get_script()
	if not _shown.has(s.resource_path):
		var out := []
		for p: Dictionary in s.get_script_property_list():
			var n := String(p.name)
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and int(p.type) in KINDS and not n.begins_with("_") and not n.ends_with("_cd") and (not n.ends_with("_t") or n == "mode_t") and not n in OWN_BUSINESS and not n in out: out.append(n)
		_shown[s.resource_path] = out
	return _shown[s.resource_path]

static func same(a, b) -> bool:
	if a is float: return absf(a - b) < 0.01
	if a is Vector3: return a.distance_squared_to(b) < 0.0025
	return a == b

# ── the host's side ──
var host: Host
var _next := 1
var _known := {}                     # visitor's id -> {creature's number: [values, when]}
var _blows := {}                     # visitor's id -> how many they have left
var _move_t := 0.0
var _news_t := 0.0

func _init(h: Host = null) -> void:
	host = h

func mobs() -> MobManager: return host.main.mobs

func by_number(n: int) -> Mob:
	for m in mobs().mobs:
		if m.net == n: return m
	return null

func gone(visitor: int) -> void:
	_known.erase(visitor)
	_blows.erase(visitor)

func step(dt: float) -> void:
	_move_t -= dt
	_news_t -= dt
	if _move_t > 0.0: return
	_move_t = maxf(_move_t + MOVES, 0.0)
	var news := _news_t <= 0.0
	if news: _news_t = NEWS
	var now := Time.get_ticks_msec()
	var values := {}
	for v: Host.Visitor in host.visitors.values():
		if v.step == null: continue                  # (not before their world is open)
		_blows[v.id] = minf(float(_blows.get(v.id, BLOWS)) + BLOWS * MOVES, BLOWS)
		if not _known.has(v.id): _known[v.id] = {}
		var known: Dictionary = _known[v.id]
		var near: Array = []
		var are := []
		var here := {}
		for m in mobs().mobs:
			if m.net == 0:
				m.net = _next
				_next += 1
			var d := m.body.pos.distance_to(v.at)
			if d > (BOSS if m.def.get("boss", false) else (LOST if known.has(m.net) else SEEN)): continue
			here[m.net] = true
			near.append(m)
			if not known.has(m.net):
				var vals := _values(m)
				known[m.net] = [vals.duplicate(), now, m.hp]
				var one := {"n": m.net, "type": m.type, "at": m.body.pos, "yaw": m.yaw, "save": _what(m), "is": vals}
				if m is Beast: one.beast = m.rec if m.beast_id != "" else {"minion": true}
				host.link.send(v.id, Wire.MOBS_NEW, Wire.pack(one))
				continue
			if not news: continue
			if not values.has(m): values[m] = _values(m)
			var e: Array = known[m.net]
			var names := shown(m)
			var change := []
			for i in names.size():
				var was = e[0][i]
				if FADES.has(names[i]):
					if names[i] == "dead": was = was + (now - e[1]) / 1000.0 if was > 0.0 else was
					else: was = maxf(0.0, was - FADES[names[i]] * (now - e[1]) / 1000.0)
					e[0][i] = was
					if absf(values[m][i] - was) < 0.15 and (values[m][i] > 0.0) == (was > 0.0): continue
				elif same(values[m][i], was): continue
				change.append(i)
				change.append(values[m][i])
				e[0][i] = values[m][i]
				if names[i] == "dead" and not m.struck.is_empty(): are.append([m.net, [-1, m.struck]])
			e[1] = now
			if not change.is_empty(): are.append([m.net, change])
		var left := []
		for n: int in known.keys():
			if not here.has(n):
				left.append(n)
				known.erase(n)
		if not left.is_empty(): host.link.send(v.id, Wire.MOBS_GONE, Wire.pack({"n": left}))
		if not are.is_empty(): host.link.send(v.id, Wire.MOBS_ARE, Wire.pack({"are": are}))
		if not near.is_empty(): host.link.send(v.id, Wire.MOBS_AT, Wire.mobs_at(near), false)

func _values(m: Mob) -> Array:
	var out := []
	for n: String in shown(m): out.append(m.get(n))
	return out

static func _what(m: Mob) -> Dictionary:
	var d := m.save()
	d.erase("pouch")
	return d

## a blow, shears: what a guest did to a creature, if they could have
func did(v: Host.Visitor, d: Dictionary) -> void:
	var m := by_number(Wire.whole(d.get("n"), 0, 1 << 40))
	var f: Friend = host.friends.get(v.id)
	if m == null or f == null or f.dead or not m.alive(): return
	var hand := Wire.yes(d.get("hand"))
	var what := Wire.text(d.get("what"), 12)
	var from := m.body.pos + Vector3(0, m.body.height * 0.5, 0)
	if v.at.distance_to(from) > (SHOT_FAR if what == "hit" and not hand else HAND + m.body.half_w + (6.0 if m.def.get("boss", false) else 0.0)): return
	_blows[v.id] = float(_blows.get(v.id, BLOWS)) - 1.0
	if _blows[v.id] < 0.0: return
	var mm := mobs()
	mm.turn(f)
	var was := m.alive()
	match what:
		"hit":
			var hurts := Wire.number(d.get("damage"), 0.0, HARDEST)
			if v.watch != null:
				var may := v.watch.blow(hurts, hand, v.at.distance_to(from) < HAND + m.body.half_w)
				if may < hurts - 0.02 and host.note(v, "strikes for %.1f, and %.1f is the most" % [hurts, may]): hurts = may
			var push := Wire.number(d.get("push"), -1.0, 30.0, -1.0)
			if hurts > 0.0: mm.hit(m, hurts, f.position if hand else Wire.vec(d.get("from")), Wire.yes(d.get("crit")), push if push >= 0.0 else -1.0)
		"thorns":
			var hurts := Wire.number(d.get("damage"), 0.0, 10.0)
			if v.watch != null:
				var may := v.watch.pricks(hurts)
				if may < hurts - 0.02 and host.note(v, "pricks for %.1f, and %.1f is the most" % [hurts, may]): hurts = may
			if hurts > 0.0: mm.thorns_blow(m, hurts)
		"shear": if v.tally == null or v.tally.has(f.now.held) or not host.note(v, "shears with nothing"): mm.use_item(m, Items.mk_stack(f.now.held, 1) if f.now.held > 0 else null)
	mm.turn(mm.you)
	if was and not m.alive() and not m.def.get("boss", false): host.link.send(v.id, Wire.BEATEN, Wire.pack({"type": m.type, "pos": m.body.pos}))

# ── a guest's side ──
var guest: Guest
var puppets := {}                    # number -> Mob
var _light := 0.0

static func for_guest(g: Guest) -> Drove:
	var h := Drove.new()
	h.guest = g
	return h

func strike(what: String, m: Mob, d: Dictionary) -> void:
	if m.net == 0: return
	d.what = what
	d.n = m.net
	guest.link.send(Link.HOST, Wire.HIT, Wire.pack(d))

func meet(d: Dictionary) -> void:
	var mm: MobManager = guest.main.mobs
	var n := Wire.whole(d.get("n"), 1, 1 << 40)
	var type := Wire.text(d.get("type"), 32)
	if mm == null or puppets.has(n) or puppets.size() > 300 or not MobManager.has_type(type): return
	var at := Wire.vec(d.get("at"))
	var m: Mob
	if d.get("beast") is Dictionary:
		m = Beast.new()
		m.setup(type, MobManager.defs()[type], mm.world, mm)
		m.place(at)
		mm.add_child(m)
		if d.beast.has("minion"): m.configure_minion()
		else: m.configure(d.beast)
		mm.mobs.append(m)
	else:
		m = mm._spawn_saved(type, at)
		if m == null: return
		if d.get("save") is Dictionary: m.restore(d.save)
	m.net = n
	m.guided = MOVES
	m.yaw = Wire.number(d.get("yaw"), -1000.0, 1000.0)
	m.model.yaw_s = m.yaw
	puppets[n] = m
	var names := shown(m)
	var vals := Wire.list(d.get("is"))
	for i in mini(names.size(), vals.size()): _give(m, names[i], vals[i])

static func _give(m: Mob, what: String, v) -> void:
	var is_now = m.get(what)
	if typeof(v) == typeof(is_now) and (not v is float or is_finite(v)):
		if what == "size" and v != is_now: m.set_size(clampi(v, 1, 3))
		elif what == "segs": m.told = v            # (boss_wyrm.gd lays them)
		elif what != "small": m.set(what, v)
		if what == "enraged" and v and not is_now: Events.emit_event("toast", {"text": "%s is enraged!" % String(m.def.get("name", m.type))})
		if what == "state": m.state_t = 0.0

func move(all: Array) -> void:
	for d: Dictionary in all:
		var m: Mob = puppets.get(d.n)
		if m == null: continue
		m._prev = m.position if m.position.distance_to(d.pos) < 6.0 else d.pos
		m.body.pos = d.pos
		m._word = 0.0
		m.yaw = d.yaw
		m.hspeed = d.speed
		m.vel_y = d.vel_y
		m.on_ground = d.how & 1 != 0
		m.body.on_ground = m.on_ground
		m.walking = d.how & 2 != 0
		m.body.in_liquid = d.how & 4 != 0

func are(all: Array) -> void:
	for e in all:
		if not e is Array or e.size() != 2 or not e[1] is Array: continue
		var m: Mob = puppets.get(e[0])
		if m == null: continue
		var names := shown(m)
		for i in range(0, e[1].size() - 1, 2):
			var k = e[1][i]
			if not k is int: continue
			if k == -1 and e[1][i + 1] is Dictionary:
				var s: Dictionary = e[1][i + 1]
				if s.get("at") is Vector3 and s.get("way") is Vector3 and s.get("moving") is Vector3 and s.get("hard") is float:
					m.struck = {"at": s.at, "way": s.way, "hard": clampf(s.hard, 0.0, 10.0), "moving": s.moving, "ms": Time.get_ticks_msec(), "all": 0.0, "shot": 0}
			elif k >= 0 and k < names.size():
				var was := m.alive()
				_give(m, names[k], e[1][i + 1])
				if was and not m.alive(): _falls(m)

func _falls(m: Mob) -> void:
	var b := m.body
	m.set_state(Mob.State.DEAD)
	guest.main.mobs.fx.poof(b.pos, Vector3(b.half_w, b.height * 0.5, b.half_w), Color(0.36, 0.6, 0.42) if m.type == "slime" else Color(0.85, 0.85, 0.85), clampf(maxf(m.blk, m.sky * Game.daylight) * 0.9 + 0.1, 0.15, 1.0))

func leave(ns: Array) -> void:
	for n in ns:
		if puppets.has(n):
			guest.main.mobs.remove(puppets[n])
			puppets.erase(n)

## they aren't ticked: what fades, fades here
func run_on(dt: float) -> void:
	_light -= dt
	var look := _light <= 0.0
	if look: _light = 0.4
	for m: Mob in puppets.values():
		if not is_instance_valid(m): continue
		m.state_t += dt
		m.hurt = maxf(0.0, m.hurt - dt)
		m.attack_anim = maxf(0.0, m.attack_anim - dt * 3.0)
		if m.dead > 0.0: m.dead += dt
		if look and guest.main.world.is_ready_at(floori(m.body.pos.x), floori(m.body.pos.z)): m.refresh_light(guest.main.world, Game.daylight)
