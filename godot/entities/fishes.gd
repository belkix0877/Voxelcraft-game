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
var _night := false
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

static func deep(w: VoxelWorld, x: int, top: int, z: int) -> int:
	var n := 0
	while n < 14 and w.get_block(x, top - n, z) == Blocks.WATER: n += 1
	return n

## the square's fish, {} for none. The same for the same world, square and time of day
static func who(w: VoxelWorld, sq: Vector2i, night: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([w.world_seed, sq.x, sq.y, 71])
	var luck := rng.randf()
	if luck > 0.6: return {}
	var best := {}
	var most := 0.0
	for i in 12:
		var x := sq.x * SQ + rng.randi_range(0, SQ - 1)
		var z := sq.y * SQ + rng.randi_range(0, SQ - 1)
		var top := top_of(w, x, z)
		if top < 0: continue
		var d := deep(w, x, top, z)
		if d < 2: continue
		var way: Vector2 = w.gen.river_way(x, z)
		var worth := 1.0 + d * 0.3
		if way.length() > RUNNING:
			for k in [1, 2]:           # a stone upstream of it breaks the current
				var up: Vector2 = Vector2(x + 0.5, z + 0.5) - way.normalized() * k
				if w.is_solid(floori(up.x), top - d + 1, floori(up.y)): worth += 3.0 / k
		if worth > most:
			most = worth
			best = {"x": x, "z": z, "top": top, "deep": d, "way": way}
	if best.is_empty(): return {}
	var pick := rng.randf()
	var run: bool = best.way.length() > RUNNING
	var kind := ""
	if run: kind = "trout" if pick < 0.75 else ("" if night else "perch")
	elif night: kind = "glasseye" if int(best.deep) >= 4 and luck < 0.3 else ""
	elif luck < 0.4: kind = "perch"
	if kind == "" or int(best.deep) < int(Fish.KINDS[kind].deep): return {}
	var k: Dictionary = Fish.KINDS[kind]
	var far := pow(rng.randf(), 1.8)       # big ones are rare
	return {"kind": kind, "cm": roundi(lerpf(k.cm[0], k.cm[1], far)), "cell": sq, "night": night,
		"at": Vector3(best.x + 0.5, Angling.surface(best.top) - float(k.under), best.z + 0.5)}

func _look_over() -> void:
	var side := RING * 2 + 1
	_i = (_i + 1) % (side * side)
	var sq := Vector2i(floori(player.position.x / SQ) + _i % side - RING, floori(player.position.z / SQ) + _i / side - RING)
	if not _known.has(sq):
		for c in [Vector2i.ZERO, Vector2i(SQ - 1, SQ - 1)]:
			if not world.is_ready_at(sq.x * SQ + c.x, sq.y * SQ + c.y): return
		if _known.size() > 400: _known.clear()
		_known[sq] = who(world, sq, _night)
	var spec: Dictionary = _known[sq]
	if spec.is_empty() or (caught.has(sq) and today - int(caught[sq]) < BACK): return
	var far := player.position.distance_to(spec.at)
	if far > GONE_AT - 3.0: return
	if world.get_block(floori(spec.at.x), floori(spec.at.y), floori(spec.at.z)) != Blocks.WATER:      # frozen over, or built on, since
		_known.erase(sq)
		return
	var last: Fish = null
	for f in fish:
		if f.cell == sq: return
		if f.state != Fish.HOOKED and f.state != Fish.BIT and (last == null or _far(f) > _far(last)): last = f
	if fish.size() >= MOST:
		if _far(last) < far + 3.0: return
		_drop(last)
	add(Fish.new(world, sim, spec))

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
	caught[f.cell] = today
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
	var night := Game.sun_time < 0.21 or Game.sun_time > 0.79
	if night != _night:
		_night = night
		_known.clear()
	_look_over()
	_feel_steps(dt)
	for i in range(fish.size() - 1, -1, -1):
		var f := fish[i]
		if f.state != Fish.HOOKED:
			var far := _far(f)
			var done := f.state == Fish.FLED and f.frights >= FRIGHTS and far > 8.0
			if done: caught[f.cell] = today - BACK + 1
			if far > GONE_AT or done or not f.wet(f.pos) or (f.night != _night and f.state == Fish.LIE and _unseen(f)):
				_drop(f)
				continue
			_shade(f, dt)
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
