class_name Fishes
extends Node3D
## The fish near you: who stands where, and what frightens them. The land's water is looked over in squares of 8 blocks; the
## world's seed says whether a square has a fish, and it takes the best place in it: behind a stone in a river, over the
## deepest water in a lake. So a fish is where it is, and is there again when you come back. One you caught is gone for some days.

const SQ := 8
const RING := 3                    # squares looked at round yours
const MOST := 8
const GONE_AT := 27.0
const BACK := 3                    # days until a square you fished has another
const RUNNING := 0.3
const FRIGHTS := 3                 # after so many it stays away for the day

var world: VoxelWorld
var player: Player
var sim: WorldSim
var weather = null
var overworld := true
var to_sun := Vector3.UP
var fish: Array[Fish] = []
var caught := {}                   # Vector2i of a square -> the day its fish was caught
var today := 1
var _known := {}                   # square -> what's in it ({}: nothing), for the light of day or the night
var now := {}                      # Fishes.time_of, this moment's
var _i := 0
var _mats: Array[ShaderMaterial] = []
var _light_t := 0.0
var _step := 0.0
var _rings: Array = []             # widening rings on the water: [node, how far on, how wide]

func setup(w: VoxelWorld, p: Player, s: WorldSim, info = null) -> void:
	world = w; player = p; sim = s
	name = "Fishes"
	if info is Dictionary:
		for k in info:
			var at := String(k).split(",")
			if at.size() == 2: caught[Vector2i(int(at[0]), int(at[1]))] = int(info[k])
	Events.on("player_landed", _on_landed)
	Events.on("sfx", _on_sound)
	Events.on("block_broken", _on_block)

func _ready() -> void:
	var shader: Shader = load("res://entities/drop_item.gdshader")
	for i in 16:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("atlas", load(Blocks.ATLAS))
		m.set_shader_parameter("light_level", maxf(i / 15.0, 0.06))
		var over := ShaderMaterial.new()
		over.shader = load("res://entities/in_water.gdshader")
		over.set_shader_parameter("atlas", load(Blocks.ATLAS))
		over.set_shader_parameter("light_level", maxf(i / 15.0, 0.06))
		over.set_shader_parameter("top", Angling.surface(Blocks.SEA))
		over.render_priority = 10      # (after the water)
		m.next_pass = over
		_mats.append(m)

func _exit_tree() -> void:
	Events.off("player_landed", _on_landed)
	Events.off("sfx", _on_sound)
	Events.off("block_broken", _on_block)

func to_dict() -> Dictionary:
	var d := {}
	for c: Vector2i in caught:
		if today - int(caught[c]) < BACK: d["%d,%d" % [c.x, c.y]] = caught[c]
	return d

func clear() -> void:
	for f in fish: f.queue_free()
	fish.clear()
	_known.clear()

# ── where they stand ──
## the block at the top of the open water there, -1 for none (under ice there's no seeing in)
static func top_of(w: VoxelWorld, x: int, z: int) -> int:
	for y in [Blocks.SEA + 1, Blocks.SEA, Blocks.SEA - 1]:
		if w.get_block(x, y, z) == Blocks.WATER: return y if w.get_block(x, y + 1, z) == Blocks.AIR else -1
	return -1

## the ice over this column's water: its height, -1 if there's none
static func ice_of(w: VoxelWorld, x: int, z: int) -> int:
	return Blocks.SEA if w.get_block(x, Blocks.SEA, z) == Blocks.ICE and w.get_block(x, Blocks.SEA - 1, z) == Blocks.WATER else -1

## open water with ice about it: a hole
static func by_ice(w: VoxelWorld, x: int, top: int, z: int) -> bool:
	var n := 0
	for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.get_block(x + o.x, top, z + o.y) == Blocks.ICE: n += 1
	return n >= 2

static func deep(w: VoxelWorld, x: int, top: int, z: int) -> int:
	var n := 0
	while n < 14 and w.get_block(x, top - n, z) == Blocks.WATER: n += 1
	return n

## what the day is like, as far as a fish cares. sun: the time by the sun (Game.sun_time); season: 0 spring .. 3 winter
static func time_of(sun: float, season := 0, lat := Seasons.HOME, storm := false, wet := false) -> Dictionary:
	var part := "night"
	if sun >= 0.4 and sun <= 0.6: part = "noon"
	elif sun > 0.3 and sun < 0.7: part = "day"
	elif sun >= 0.21 and sun <= 0.79: part = "dusk"           # (or dawn)
	return {"part": part, "season": season, "tropic": absf(lat) < 25.0, "storm": storm, "wet": wet}

## how likely a kind is to be in this water now, 0: never. spot: deep, run (how strongly it runs), edge (by the bank)
static func wants(kind: String, spot: Dictionary, when: Dictionary) -> float:
	var k: Dictionary = Fish.KINDS[kind]
	if int(spot.deep) < int(k.deep) or int(spot.deep) > int(k.get("most", 99)): return 0.0
	if spot.get("ice", false): return 4.0 if kind == "frostling" else 0.8 if kind == "perch" and when.part != "night" else 0.0
	var run: bool = spot.run > RUNNING
	var light: bool = when.part == "day" or when.part == "noon"
	var warm: bool = when.season == 1 or when.tropic
	var w := 0.0
	match kind:
		"trout":
			if run: w = (1.0 if when.part == "night" else 3.0 if when.part == "dusk" or not warm else 1.2) + (1.5 if when.wet else 0.0)
		"perch":
			if light or when.part == "dusk": w = (1.0 if run else 3.0) * (1.0 if light else 0.4)
		"carp":
			if light and warm and spot.run < 0.75: w = 2.0
		"reedpike":
			if when.part == "dusk" and spot.edge and not run: w = 4.0
		"sunfin":
			if when.part == "noon" and not run: w = 4.0 if when.tropic else 0.8 if when.season == 1 else 0.0
		"glasseye":
			if when.part == "night" and not run: w = 3.0
		"pebble":
			if light and when.season == 0 and not run: w = 2.5
		"stormback":
			return 6.0 if when.storm and not run else 0.0
	return w * (0.3 if when.storm else 1.0)

## the square's fish, {} for none. The same for the same world, square and time
static func who(w: VoxelWorld, sq: Vector2i, when: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([w.world_seed, sq.x, sq.y, 71])
	if rng.randf() > 0.6: return {}
	var pick := rng.randf()
	var far := pow(rng.randf(), 1.8)       # big ones are rare
	var spots: Array[Dictionary] = []
	for i in 12:
		var x := sq.x * SQ + rng.randi_range(0, SQ - 1)
		var z := sq.y * SQ + rng.randi_range(0, SQ - 1)
		var top := top_of(w, x, z)
		var ice := top < 0
		if ice: top = ice_of(w, x, z) - 1
		if top < 0: continue
		var d := deep(w, x, top, z)
		if d < 2: continue
		var way: Vector2 = w.gen.river_way(x, z)
		var s := {"x": x, "z": z, "top": top, "deep": d, "run": 0.0 if ice else way.length(), "edge": false, "lee": 0.0, "ice": ice}
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			for k in [2, 5]:           # (a beach goes down slowly)
				if w.is_solid(x + o.x * k, top, z + o.y * k): s.edge = true
		if way.length() > RUNNING and not ice:
			for k in [1, 2]:               # a stone upstream of it breaks the current
				var up: Vector2 = Vector2(x + 0.5, z + 0.5) - way.normalized() * k
				if w.is_solid(floori(up.x), top - d + 1, floori(up.y)): s.lee += 3.0 / k
		spots.append(s)
	if spots.is_empty(): return {}
	# each kind in the place here that suits it best
	var there := []
	var all := 2.0                         # (and perhaps nobody)
	for kind: String in Fish.KINDS:
		var best := {}
		var most := 0.0
		for s in spots:
			var how := wants(kind, s, when)
			if how <= 0.0: continue
			var worth: float = how * (1.0 + s.deep * 0.3 + s.lee)
			if worth > most:
				most = worth
				best = s
		if best.is_empty(): continue
		var how := wants(kind, best, when)
		all += how
		there.append([kind, best, how])
	pick *= all
	for t in there:
		pick -= t[2]
		if pick > 0.0: continue
		var k: Dictionary = Fish.KINDS[t[0]]
		var s: Dictionary = t[1]
		return {"kind": t[0], "cm": roundi(lerpf(k.cm[0], k.cm[1], far)), "cell": sq, "ice": s.ice,
			"at": Vector3(s.x + 0.5, s.top + 0.45 if s.ice else Angling.surface(s.top) - float(k.under), s.z + 0.5)}
	return {}

func _look_over() -> void:
	var side := RING * 2 + 1
	_i = (_i + 1) % (side * side)
	var sq := Vector2i(floori(player.position.x / SQ) + _i % side - RING, floori(player.position.z / SQ) + _i / side - RING)
	if not _known.has(sq):
		for c in [Vector2i.ZERO, Vector2i(SQ - 1, SQ - 1)]:
			if not world.is_ready_at(sq.x * SQ + c.x, sq.y * SQ + c.y): return
		if _known.size() > 400: _known.clear()
		_known[sq] = who(world, sq, now)
		for f in fish:             # does the one that's here still belong?
			if f.cell == sq: f.leaving = _known[sq].is_empty() or _known[sq].kind != f.kind
	var spec: Dictionary = _known[sq]
	if spec.is_empty() or (caught.has(sq) and today - int(caught[sq]) < BACK): return
	var far := player.position.distance_to(spec.at)
	if far > GONE_AT - 3.0: return
	if world.get_block(floori(spec.at.x), floori(spec.at.y), floori(spec.at.z)) != Blocks.WATER \
			or spec.ice != (ice_of(world, floori(spec.at.x), floori(spec.at.z)) >= 0):      # frozen over, thawed, or built on, since
		_known.erase(sq)
		return
	var last: Fish = null
	for f in fish:
		if f.cell == sq: return
		if f.old.is_empty() and f.state != Fish.HOOKED and f.state != Fish.BIT and (last == null or _far(f) > _far(last)): last = f
	if fish.size() >= MOST:
		if last == null or _far(last) < far + 3.0: return
		_drop(last)
	add(Fish.new(world, sim, spec))

## the hole in the ice nearest to you, null for none
func _hole() -> Variant:
	var y := Seasons.current
	if y == null or y.world != world or y.frost.holes.is_empty(): return null
	var best = null
	for p: Vector3i in y.frost.holes:
		var at := Vector3(p) + Vector3(0.5, 0.5, 0.5)
		if at.distance_to(player.position) < 9.0 and (best == null or at.distance_to(player.position) < (best as Vector3).distance_to(player.position)): best = at
	return best

# ── what else lies in the water ──
const SNAGS := 0.22                # of the squares have something on the bed, in the shallows
const APART := 1000000             # (added to a square's x in `caught`: its snag, not its fish)

## what a hook may catch on in this square: {} or {id, at}. The same for the same world
static func snag(w: VoxelWorld, sq: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([w.world_seed, sq.x, sq.y, 72])
	if rng.randf() > SNAGS: return {}
	var boot := rng.randf() < 0.35
	for i in 12:
		var x := sq.x * SQ + rng.randi_range(0, SQ - 1)
		var z := sq.y * SQ + rng.randi_range(0, SQ - 1)
		var top := top_of(w, x, z)
		if top < 0 or deep(w, x, top, z) > 2: continue
		return {"what": "OLD_BOOT" if boot else "TANGLED_WEED", "at": Vector2(x + 0.5, z + 0.5), "cell": Vector2i(sq.x + APART, sq.y)}
	return {}

## can this come up on a hook?
static func gives(id: int) -> bool:
	return id in [Blocks.MOUNTED, int(Data.item_ids.OLD_BOOT), int(Data.item_ids.TANGLED_WEED)] or Fish.KINDS.values().any(func(k: Dictionary) -> bool: return int(Data.item_ids[k.item]) == id)

func snag_by(at: Vector3) -> Dictionary:
	var d := snag(world, Vector2i(floori(at.x / SQ), floori(at.z / SQ)))
	if d.is_empty() or (caught.has(d.cell) and today - int(caught[d.cell]) < BACK) or (d.at as Vector2).distance_to(Vector2(at.x, at.z)) > 0.55: return {}
	return d

# ── the old ones (world/old_fish.gd) ──
const OLD_APART := 3000000         # (added to its square's x: an old fish's own cell)
const HEARD_OF := 700.0
var beasts = null                  # the BeastManager: it has the Overworld's land wherever you are
var _old := {}                     # Vector2i of a square -> its record
var _old_t := 0.0

func old_at(sq: Vector2i) -> Dictionary:
	if not _old.has(sq):
		var g = beasts.gen() if beasts != null else world.gen
		_old[sq] = OldFish.make(g, world.world_seed, sq.x, sq.y)
	return _old[sq]

func old_one(id: String) -> Dictionary:
	var at := id.trim_prefix("f:").split(",")
	return old_at(Vector2i(int(at[0]), int(at[1]))) if at.size() == 2 and at[0].is_valid_int() and at[1].is_valid_int() else {}

## those you've heard of or seen, the ones still about first
func old_known() -> Array:
	var some := OldFish.notes().keys().map(func(id) -> Dictionary: return old_one(String(id))).filter(func(o) -> bool: return not o.is_empty())
	return some.filter(func(o) -> bool: return not OldFish.is_caught(o.id)) + some.filter(func(o) -> bool: return OldFish.is_caught(o.id))

func old_rings() -> Array[Dictionary]:
	var some: Array[Dictionary] = []
	for o: Dictionary in old_known():
		if not OldFish.is_caught(o.id): some.append({"centre": Vector2(o.x, o.z), "r": 24.0, "ink": Color(0.45, 0.75, 0.95), "text": "%s lives in this water" % o.name})
	return some

## what somebody at (x, z) tells a person who fishes, of the nearest old one they haven't seen; "" for nothing
func word(x: float, z: float) -> String:
	if FishLog.all().is_empty() or not overworld: return ""
	var best := {}
	var a := OldFish.square_of(x - HEARD_OF, z - HEARD_OF); var b := OldFish.square_of(x + HEARD_OF, z + HEARD_OF)
	for sz in range(a.y, b.y + 1):
		for sx in range(a.x, b.x + 1):
			var o := old_at(Vector2i(sx, sz))
			if o.is_empty() or OldFish.note_of(o.id).has("found") or OldFish.note_of(o.id).has("caught"): continue
			if best.is_empty() or Vector2(o.x - x, o.z - z).length() < Vector2(best.x - x, best.z - z).length(): best = o
	if best.is_empty() or Vector2(best.x - x, best.z - z).length() > HEARD_OF: return ""
	var way := Vector2(best.x - x, best.z - z)
	var says: String = "You fish? Then you should know about %s. It lives in the deep water to the %s, %s from here." % [best.name, Barrows.direction_word(way.x, way.y), Barrows.distance_word(way.length())]
	if not OldFish.note_of(best.id).has("told"):
		OldFish.note(best.id, "told", today)
		Events.emit_event("toast", {"text": "%s · noted in your Journal" % says})
		Events.emit_event("journal_changed", {})
	return says

func _look_for_old(dt: float) -> void:
	_old_t -= dt
	if _old_t > 0.0: return
	_old_t = 0.5
	for f in fish:
		if f.old.is_empty(): continue
		f.leaving = not OldFish.out(f.old, now)
		if f.state != Fish.LIE or OldFish.note_of(f.old.id).has("found") or _far(f) > 13.0: continue
		var to := f.pos - player.eye_position()
		if to.normalized().dot(player.look_dir()) < 0.85 or not world.raycast(player.eye_position(), to.normalized(), to.length() - 0.3).is_empty(): continue
		OldFish.note(f.old.id, "found", today)
		Events.emit_event("toast", {"text": "There's %s · noted in your Journal" % f.old.name})
		Events.emit_event("journal_changed", {})
	# (one square a time ahead, so that nobody you talk to has to work them all out at once: a millisecond or two each)
	var a := OldFish.square_of(player.position.x - HEARD_OF, player.position.z - HEARD_OF)
	var b := OldFish.square_of(player.position.x + HEARD_OF, player.position.z + HEARD_OF)
	var asked := false
	for sz in range(a.y, b.y + 1):
		for sx in range(a.x, b.x + 1):
			if asked or _old.has(Vector2i(sx, sz)): continue
			old_at(Vector2i(sx, sz)); asked = true
	var o := old_at(OldFish.square_of(player.position.x, player.position.z))      # (EDGE keeps them from the rim)
	if o.is_empty() or OldFish.is_caught(o.id) or not OldFish.out(o, now): return
	if Vector2(o.x + 0.5 - player.position.x, o.z + 0.5 - player.position.z).length() > GONE_AT - 5.0: return
	if fish.any(func(f) -> bool: return not f.old.is_empty()) or not world.is_ready_at(o.x, o.z): return
	var top := top_of(world, o.x, o.z)
	if top < 0 or deep(world, o.x, top, o.z) < 3: return
	var sq := OldFish.square_of(o.x, o.z)
	add(Fish.new(world, sim, {"kind": o.kind, "cm": o.cm, "cell": Vector2i(sq.x + OLD_APART, sq.y), "old": o, "at": Vector3(o.x + 0.5, Angling.surface(top) - 1.05, o.z + 0.5)}))

func add(f: Fish) -> void:
	fish.append(f)
	if not _mats.is_empty(): f.dress(_mats[12])
	add_child(f)

func _far(f: Fish) -> float:
	return f.pos.distance_to(player.position)

func _drop(f: Fish) -> void:
	fish.erase(f)
	f.queue_free()

## it's out of the water, or off for good
func took(f: Fish) -> void:
	if f.old.is_empty(): caught[f.cell] = today
	else: OldFish.note(f.old.id, "caught", today)
	_drop(f)

# ── what frightens them ──
## something heard or felt within `reach` of `at`
func alarm(at: Vector3, reach: float) -> void:
	for f in fish:
		var d := f.pos.distance_to(at)
		if d < reach * (1.4 if f.shy > 0.0 else 1.0) and f.state != Fish.FLED: _off(f, at)

func _off(f: Fish, from: Vector3) -> void:
	f.frighten(from)
	if f.state != Fish.FLED: return
	for o in fish:                 # one shooting off takes its neighbours with it
		if o != f and o.state != Fish.FLED and o.pos.distance_to(f.pos) < 2.5: _off(o, f.pos)

func _on_landed(d: Dictionary) -> void:
	if player != null and overworld and float(d.get("fall", 0.0)) > 0.8: alarm(player.position, minf(4.0 + float(d.fall), 10.0))

func _on_block(d: Dictionary) -> void:
	if overworld and d.has("pos"): alarm(Vector3(d.pos), 4.0)

func _on_sound(d: Dictionary) -> void:
	if not overworld or player == null or fish.is_empty(): return
	var n := String(d.get("name", ""))
	if n.begins_with("gun_"): alarm(d.get("pos", player.position), 16.0 * float(d.get("vol", 1.0)))
	elif n == "boom": alarm(d.get("pos", player.position), 20.0)

## heavy feet on the bank are felt a long way; you can creep right up to one
func _feel_steps(dt: float) -> void:
	var fast := Vector2(player.vel.x, player.vel.z).length()
	_step -= dt
	if _step > 0.0 or player.flying or fast < 1.0: return
	_step = 0.3
	if player.in_water: alarm(player.position, 5.0)
	elif player.on_ground and not player.sneaking: alarm(player.position, 7.5 if player.sprinting else 2.6)

## is your shadow on this point? By the sun's real height and side, and only if the land leaves you the sun
static func in_shadow(at: Vector3, feet: Vector3, tall: float, sun: Vector3) -> bool:
	var flat := Vector2(sun.x, sun.z)
	if sun.y < 0.06 or flat.length() < 0.02: return false
	var to := Vector2(feet.x - at.x, feet.z - at.z)
	var k := to.dot(flat) / flat.length_squared()
	if k <= 0.0 or k * flat.length() > 14.0: return false
	if (to - flat * k).length() > 0.42: return false
	var y := at.y + sun.y * k
	return y > feet.y - 0.1 and y < feet.y + tall

func _shade(f: Fish, dt: float) -> void:
	var on := in_shadow(f.pos, player.position, 1.4 if player.sneaking else 1.8, to_sun) and (weather == null or float(weather.rain) < 0.4)
	if on:
		var from := Vector3(f.pos.x, Blocks.SEA + 1.05, f.pos.z)
		on = world.raycast(from, to_sun, maxf(0.1, from.distance_to(player.position) - 0.5)).is_empty()
	f.dark = f.dark + dt if on else 0.0
	if f.dark > 0.25: _off(f, player.position)

# ── a tick ──
func _physics_process(dt: float) -> void:
	if world == null or player == null or not Game.simulating(): return
	var t := Perf.start()
	step(dt)
	Perf.add("fish", t)

func step(dt: float) -> void:
	if not overworld:
		if not fish.is_empty() or not _known.is_empty(): clear()
		return
	var y := Seasons.current
	var w := time_of(Game.sun_time, y.season() if y != null else 0, y.lat if y != null else Seasons.HOME,
		weather != null and weather.storm.thunder and float(weather.rain) > 0.5, weather != null and float(weather.damp) > 0.4)
	if w != now:
		now = w
		_known.clear()
	_look_over()
	_look_for_old(dt)
	_feel_steps(dt)
	var near_hole = _hole()
	for i in range(fish.size() - 1, -1, -1):
		var f := fish[i]
		if f.state != Fish.HOOKED:
			var far := _far(f)
			var done := f.state == Fish.FLED and f.frights >= FRIGHTS and far > 8.0
			if done and f.old.is_empty(): caught[f.cell] = today - BACK + 1
			if far > GONE_AT or done or not f.wet(f.pos) or (f.leaving and f.state == Fish.LIE and _unseen(f)):
				_drop(f)
				continue
			if not f.ice: _shade(f, dt)
			elif near_hole != null: f.gather(near_hole)
		f.step(dt)
		if f.rose:                 # it takes a fly from the top: the ring tells you where it stands
			f.rose = false
			ripple(Vector3(f.pos.x, Angling.surface(top_of(world, floori(f.pos.x), floori(f.pos.z))), f.pos.z), 0.35 + f.size() * 0.5)

# ── rings on the water ──
static func new_ring() -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = 0.88; t.outer_radius = 1.0; t.rings = 28; t.ring_segments = 4
	var m := MeshInstance3D.new()
	m.mesh = t
	var mat := Heron._wet(BaseMaterial3D.BILLBOARD_DISABLED)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.render_priority = 20       # (over the water it lies on)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	return m

func ripple(at: Vector3, wide: float) -> void:
	if not is_inside_tree(): return
	var r: Array = []
	for q in _rings:
		if q[1] >= 1.0: r = q; break
	if r.is_empty():
		r = [new_ring(), 0.0, wide]
		add_child(r[0])
		_rings.append(r)
	r[0].position = at + Vector3(0, 0.03, 0)
	r[1] = 0.0; r[2] = wide

func _widen(dt: float) -> void:
	for q in _rings:
		if q[1] >= 1.0: continue
		q[1] += dt / 1.3
		var s: float = q[2] * (0.12 + q[1])
		var m: MeshInstance3D = q[0]
		m.visible = q[1] < 1.0
		m.scale = Vector3(s, 0.02, s)
		(m.material_override as StandardMaterial3D).albedo_color.a = 0.6 * (1.0 - q[1])

func _unseen(f: Fish) -> bool:
	return player.camera == null or not player.camera.is_inside_tree() or not player.camera.is_position_in_frustum(f.pos)

func _process(dt: float) -> void:
	_light_t -= dt
	var k := Engine.get_physics_interpolation_fraction()
	for f in fish: f._place(k)
	_widen(dt)
	if _light_t > 0.0 or fish.is_empty(): return
	_light_t = 0.4
	for f in fish:
		var l := world.light_for_things(f.pos + Vector3(0, 0.3, 0))
		f.light(_mats[clampi(roundi(maxf(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0) * 15.0), 0, 15)])
