class_name Charts
extends RefCounted
## What a town's map maker knows (docs/design/TOWNS.md): the nearest places of each kind that you haven't had from one yet. For
## amber they put one on your map: the land round it as it lies, though you've never been there, and a pin on it.
## Looking for places and drawing them is done on a worker; the map and the amber are only touched here.

# (static var, not const: jobs read these. See test_worker_tables_not_read_only)
static var KINDS := ["hollow", "barrow", "village", "ruin"]
const FAR := {"hollow": 2400.0, "barrow": 1200.0, "village": 1700.0, "ruin": 900.0}
const SHAPE := {"hollow": "danger", "barrow": "pick", "village": "house", "ruin": "chest"}
const COLOR := {"hollow": Color("6fc27a"), "barrow": Color("b9a3e0"), "village": Color("e0a94a"), "ruin": Color("b8b0a0")}
const ROUND := 46                        # blocks round a place that are drawn
const PAPER := Color(0.93, 0.84, 0.66)
const DEAR := 14

var world: VoxelWorld
var _towns: WeakRef                      # Towns, which holds this one
var nav = null                           # Navigation: your map and your pins
var had := {}                            # key -> true: on your map already
var _know := {}                          # town id -> [{kind, key, name, x, z, price, way}], what they'd chart for you now
var _undrawn: Array = []                 # [kind, key, x, z] still to be put on the map
var _task := -1
var _waited := false
var _job := ""                           # the town it looks for, or "draw"
var _out: Array = []

func _init(w: VoxelWorld, t, saved = null) -> void:
	world = w
	_towns = weakref(t)
	if not saved is Dictionary: return
	for k in saved.get("had", []): had[String(k)] = true
	for u in saved.get("undrawn", []):
		if u is Array and u.size() == 4 and String(u[0]) in KINDS: _undrawn.append([String(u[0]), String(u[1]), int(u[2]), int(u[3])])

func to_dict() -> Dictionary:
	return {"had": had.keys(), "undrawn": _undrawn}

func stop() -> void:
	stop_waiting()
	_task = -1
	nav = null

## lets the worker come to its end; what it found is taken in at the next update
func stop_waiting() -> void:
	if _task < 0 or _waited: return
	WorkerThreadPool.wait_for_task_completion(_task)
	_waited = true


## what they'd chart for you; empty while they're still looking
func offers(id: String) -> Array:
	return _know.get(id, [])

func knows(id: String) -> bool:
	return _know.has(id)

## one tick; id: the town you're in, or ""
func update(id: String) -> void:
	if _task >= 0:
		if not _waited:
			if not WorkerThreadPool.is_task_completed(_task): return
			WorkerThreadPool.wait_for_task_completion(_task)
		_waited = false
		_task = -1
		if _job == "draw": _put_on_map()
		else: _know[_job] = _out
		return
	var towns = _towns.get_ref()
	if towns == null or world == null or world.gen == null or world.gen.structures == null: return
	var gen := world.gen
	if not _undrawn.is_empty() and nav != null and nav.map != null and nav.map.dim == Dims.OVER:
		var u: Array = _undrawn[0]
		_job = "draw"
		MapColors.build()
		_task = WorkerThreadPool.add_task(func() -> void: _out = draw(gen, u[0], u[1], u[2], u[3]), false, "a map maker's drawing")
	elif id != "" and not _know.has(id):
		var skip := had.duplicate()
		for v: String in towns.known: skip["village:" + v] = true
		var hm = nav.main.hollows if nav != null and nav.main != null else null
		if hm != null:
			for k: String in hm.down: skip["hollow:" + k] = true
		var x := float(towns.known[id].x)
		var z := float(towns.known[id].z)
		_job = id
		_task = WorkerThreadPool.add_task(func() -> void: _out = look(gen, x, z, skip), false, "what a map maker knows")

# ── on a worker ──
## the nearest of each kind from here
static func look(gen: WorldGen, x: float, z: float, skip: Dictionary) -> Array:
	var out := []
	for kind: String in KINDS:
		var p := _nearest(gen, kind, x, z, skip)
		if p.is_empty(): continue
		var d := Vector2(float(p.x) - x, float(p.z) - z).length()
		p.kind = kind
		p.price = price(kind, d)
		p.way = "%s, about %d blocks" % [Barrows.direction_word(float(p.x) - x, float(p.z) - z), maxi(50, roundi(d / 50.0) * 50)]
		out.append(p)
	return out

static func price(kind: String, d: float) -> int:
	return mini(DEAR, 2 + roundi(d / 220.0) + (2 if kind == "hollow" else 0))

## {key, name, x, z}, or {} when there's none in reach
static func _nearest(gen: WorldGen, kind: String, x: float, z: float, skip: Dictionary) -> Dictionary:
	var st := gen.structures
	var far: float = FAR[kind]
	var cell := {"hollow": Hollows.REGION, "barrow": Barrows.REGION, "village": Structures.VILLAGE_REGION, "ruin": Structures.STRUCT_CELL}[kind] as int
	if (kind == "hollow" and gen.gen_version < 3) or (kind == "barrow" and gen.gen_version < 2): return {}
	var best := {}
	var near := far
	var c := Vector2i(floori(x / cell), floori(z / cell))
	for ring in ceili(far / cell) + 1:
		if (ring - 1) * cell > near: break          # (nothing nearer can turn up any more)
		for rz in range(c.y - ring, c.y + ring + 1):
			for rx in range(c.x - ring, c.x + ring + 1):
				if maxi(absi(rx - c.x), absi(rz - c.y)) != ring: continue
				var p := _place(st, kind, rx, rz)
				if p.is_empty() or skip.has(p.key): continue
				var d := Vector2(float(p.x) - x, float(p.z) - z).length()
				if d < near:
					near = d
					best = p
	return best

static func _place(st: Structures, kind: String, rx: int, rz: int) -> Dictionary:
	match kind:
		"hollow":
			var h: Dictionary = st.hollows.hollow_at(rx, rz)
			if not h.is_empty(): return {"key": "hollow:" + HollowManager.key_of(h), "name": "Drowned Hollow", "x": int(h.pool.x), "z": int(h.pool.y)}
		"barrow":
			var b: Dictionary = st.barrows.barrow_at(rx, rz)
			if not b.is_empty(): return {"key": "barrow:%d,%d" % [rx, rz], "name": "A sealed Barrow", "x": int(b.x), "z": int(b.z)}
		"village":
			var v := st.village_at(rx, rz)
			if not v.is_empty(): return {"key": "village:" + String(v.id), "name": Towns.name_of(String(v.id)), "x": int(v.x), "z": int(v.z)}
		"ruin":
			var s := st.structure_at(rx, rz)
			var called := {"ruin": "Old ruins", "tower": "A lost tower", "temple": "A temple in the sand"}
			if not s.is_empty() and called.has(s.type): return {"key": "ruin:%d,%d" % [rx, rz], "name": called[s.type], "x": int(s.x), "z": int(s.z)}
	return {}

## the land round a place as somebody would draw it who has been there: [[chunk, 16 x 16 image], ...]
static func draw(gen: WorldGen, kind: String, key: String, x: int, z: int) -> Array:
	var x0 := (x - ROUND) >> 4
	var z0 := (z - ROUND) >> 4
	var n := maxi(((x + ROUND) >> 4) - x0, ((z + ROUND) >> 4) - z0) + 1
	var side := n * 16
	var g := gen.far_grid(x0 * 16, z0 * 16, 1, side)
	var hs: PackedInt32Array = g.heights
	var cols: PackedColorArray = g.colors
	var all := Image.create(side, side, false, Image.FORMAT_RGBA8)
	for j in side:
		for i in side:
			var d := Vector2(x0 * 16 + i - x, z0 * 16 + j - z).length()
			var a := atan2(z0 * 16 + j - z, x0 * 16 + i - x)          # (a coast of its own round each: no compasses were used)
			var edge := ROUND * (0.9 + 0.045 * sin(a * 2.0 + x) + 0.03 * sin(a * 5.0 + z) + 0.025 * sin(a * 11.0 + x + z))
			if d > edge: continue
			var k := i + j * side
			var c := cols[k]
			c.a = 1.0
			var up := 0.0
			if i > 0: up += hs[k] - hs[k - 1]
			if j > 0: up += hs[k] - hs[k - side]
			c = c.lightened(clampf(up * 0.07, 0.0, 0.22)) if up > 0.0 else c.darkened(clampf(-up * 0.07, 0.0, 0.3))
			var tone := 0.55 + c.get_luminance() * 0.75
			c = c.lerp(Color(PAPER.r * tone, PAPER.g * tone, PAPER.b * tone), 0.5)
			if d > edge - 1.6: c = c.darkened(0.45)
			all.set_pixel(i, j, c)
	if kind == "village":
		var v := gen.structures.village_at(floori(float(x) / Structures.VILLAGE_REGION), floori(float(z) / Structures.VILLAGE_REGION))
		for p: Dictionary in v.get("pieces", []):
			if not p.type in ["house", "bighouse", "smithy"]: continue
			var f := Structures.foot(p)
			var at := Vector2i(int(p.x) - x0 * 16, int(p.z) - z0 * 16)
			all.fill_rect(Rect2i(at, f), Color(0.33, 0.20, 0.13))
			all.fill_rect(Rect2i(at + Vector2i.ONE, f - Vector2i(2, 2)), Color(0.62, 0.36, 0.22))
	elif kind == "hollow":
		for j in range(-4, 5):
			for i in range(-4, 5):
				if i * i + j * j <= 17: all.set_pixel(x - x0 * 16 + i, z - z0 * 16 + j, Color(0.10, 0.17, 0.14))
	var out := []
	for j in n:
		for i in n: out.append([Vector2i(x0 + i, z0 + j), all.get_region(Rect2i(i * 16, j * 16, 16, 16))])
	return out

# ── back here ──
func _put_on_map() -> void:
	if nav == null or nav.map == null or nav.map.dim != Dims.OVER: return          # (you went through a portal meanwhile: later)
	for t: Array in _out: nav.map.sketch(t[0], t[1])
	_out = []
	_undrawn.pop_front()

## you pay, they draw. False when you can't
func buy(o: Dictionary, inv: Inventory) -> bool:
	var amber := int(Data.item_ids.AMBER)
	if had.has(o.key) or inv == null or inv.count(amber) < int(o.price): return false
	inv.take(amber, int(o.price))
	inv.changed()
	had[o.key] = true
	_undrawn.append([o.kind, o.key, int(o.x), int(o.z)])
	_know.clear()
	if nav != null and nav.waypoints != null:
		var y := int(world.gen.surface_height(int(o.x), int(o.z))) + 1 if world.gen != null else Blocks.SEA
		nav.waypoints.add(Vector3i(int(o.x), y, int(o.z)), Dims.OVER, String(o.name), COLOR[o.kind], SHAPE[o.kind])
	Events.emit_event("sfx", {"name": "pop", "pitch": 0.9})
	Events.emit_event("toast", {"text": "%s is on your map now: %s." % [o.name, o.way], "icon": int(Data.item_ids.get("SURVEYORS_QUILL", amber))})
	Events.emit_event("town", {"what": "chart", "kind": o.kind})
	return true
