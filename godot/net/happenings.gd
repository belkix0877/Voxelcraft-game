class_name Happenings
extends RefCounted
## What happens in a world with friends in it that isn't a block or a creature: lightning, what burns, trees coming down, and
## the night that goes by when everybody is in bed.

const FIRES := 0.5

# ── the host's side ──
var host: Host
var _t := 0.0
var _known := {}                     # visitor's id -> {burning block: true}
var abed := {}                       # who lies in bed (0: you)

func _init(h: Host = null) -> void:
	host = h
	if h == null: return
	Events.on("lightning_struck", _on_struck)
	Events.on("hollow_drained", _on_drained)
	h.main.felling.told = _on_felled

func stop() -> void:
	Events.off("lightning_struck", _on_struck)
	Events.off("hollow_drained", _on_drained)
	if host.main.felling != null: host.main.felling.told = Callable()

func gone(visitor: int) -> void:
	_known.erase(visitor)
	abed.erase(visitor)
	count_beds()

func _all(kind: int, d: Dictionary) -> void:
	var b := Wire.pack(d)
	for v: Host.Visitor in host.visitors.values(): if v.step != null: host.link.send(v.id, kind, b)

func _on_struck(d: Dictionary) -> void:
	_all(Wire.STRIKE, {"at": d.pos})
	for f: Friend in host.friends.values():
		if not f.dead and (f.position + Vector3(0, 0.9, 0)).distance_to(d.pos) < float(d.radius) and not Cover.covered(host.main.world, f.position):
			f.hurt({"amount": 7.0, "cause": "Lightning found you.", "from": d.pos, "fire": 3.0})

func _on_drained(d: Dictionary) -> void: _all(Wire.TELL, {"drained": HollowManager.key_of(d.h)})

func _on_felled(t: Felling.Felled) -> void:
	_all(Wire.FELL, {"stump": t.stump, "dir": t.dir, "logs": t.cut.logs, "leaves": t.cut.leaves})

func step(dt: float) -> void:
	_t -= dt
	if _t > 0.0: return
	_t = FIRES
	var fires: Dictionary = host.main.weather.fire.fires
	for v: Host.Visitor in host.visitors.values():
		if v.step == null: continue
		if not _known.has(v.id): _known[v.id] = {}
		var known: Dictionary = _known[v.id]
		if known.is_empty() and fires.is_empty(): continue
		var new := []
		var out := []
		for p: Vector3i in fires:
			if known.has(p): continue
			known[p] = true
			new.append([p, fires[p].t, fires[p].life])
		for p: Vector3i in known.keys():
			if fires.has(p): continue
			known.erase(p)
			out.append(p)
		if not new.is_empty() or not out.is_empty(): host.link.send(v.id, Wire.FIRE, Wire.pack({"new": new, "out": out}))

## somebody lies down, or gets up again
func bed(who: int, lies: bool) -> void:
	if lies == abed.has(who): return
	var told := true
	if who != 0 and lies:                # (their own game looks at the hour too, if it's one of ours)
		var v: Host.Visitor = host.visitors[who]
		if host.main.too_light_to_sleep():
			if v.beds >= 1.0: host.link.send(who, Wire.TELL, Wire.pack({"text": "It's too light to sleep yet."}))
			v.beds = maxf(v.beds - 1.0, 0.0)
			return
		told = v.beds >= 1.0
		v.beds = maxf(v.beds - 1.0, 0.0)
	if lies: abed[who] = true
	else: abed.erase(who)
	count_beds(who if lies and told else -1)

func count_beds(who := -1) -> void:
	var up := []
	for v: Host.Visitor in host.visitors.values(): if v.in_world and v.step != null and not v.step.has(Wire.DOWN) and not abed.has(v.id): up.append(v.called)
	if not abed.has(0) and not host.main.survival.dead: up.append(host.called)
	if abed.is_empty(): return
	if up.is_empty():
		abed.clear()
		var night: Dictionary = host.main.night_ahead()
		_all(Wire.NIGHT, night)
		host.main.night_passes(night)
	elif who >= 0:
		var name_of: String = host.called if who == 0 else host.visitors[who].called
		var text := "%s is in bed. Still up: %s" % [name_of, ", ".join(up)]
		_all(Wire.TELL, {"text": text})
		host.say(text)

# ── a guest's side ──
static func struck(m: Node, d: Dictionary) -> void:
	var at := Wire.vec(d.get("at"))
	m.weather.lightning._show(at)
	m.weather._struck(m.player.position.distance_to(at))

static func burn(m: Node, d: Dictionary) -> void:
	var fire: Wildfire = m.weather.fire
	for e in Wire.list(d.get("new")):
		if not e is Array or e.size() != 3 or not e[0] is Vector3i or fire.fires.size() >= Wildfire.MOST: continue
		fire.fires[e[0]] = {"t": Wire.number(e[1], -60.0, 600.0), "life": Wire.number(e[2], 0.0, 600.0), "id": 0, "crown": false}
	for p in Wire.list(d.get("out")): if p is Vector3i: fire.fires.erase(p)

static func fell(m: Node, d: Dictionary) -> void:
	if not d.get("stump") is Vector3i: return
	var stump: Vector3i = d.stump
	var cut := {"logs": {}, "leaves": {}, "torches": {}}
	for k in ["logs", "leaves"]:
		var from := Wire.dict(d.get(k))
		if from.size() > 2000: return
		for p in from:
			var b = from[p]
			if not p is Vector3i or not b is Array or b.size() < 2 or p.y < 0 or p.y >= Blocks.CH or Vector3(p).distance_to(stump) > 80.0: return
			cut[k][p] = [Wire.whole(b[0], 0, Blocks.count - 1), Wire.whole(b[1], 0, 255)]
	var dir := Wire.vec(d.get("dir"), 1.0) * Vector3(1, 0, 1)
	if cut.logs.is_empty() or dir.length() < 0.5: return
	m.felling.follow(cut, stump, dir.normalized())
