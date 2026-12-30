class_name Wildfire
extends Node3D
## Blocks that burn. Lightning lights them (world/lightning.gd). A struck tree's crown burns away from where it was hit and
## leaves the bare trunk standing, rain or not. Anything else in the rain only flickers for five seconds and is unharmed;
## where no rain falls on it, it burns through and may take what flammable stands beside it.
## In dry air it goes the way fire goes: up far more readily than down, before the wind and hardly against it, slowly after
## rain and in damp or snowy land, fast after a long fair spell. In a stiff wind burning leaves drift ahead and light what
## they come down on. A fire feeds on LARDER blocks at most, and rain stops it.
## Drawn as one bunch of flames, a light in their middle and a column of smoke. (Fires aren't saved: a crown half burnt
## when you leave stays half burnt.)

const IN_RAIN := 5.0                    # seconds, the player's own number
const MOST := 220                       # blocks alight at once
const SHOWN := 96                       # flames drawn, the nearest first
const CROWN := 180                      # leaves in one tree
const CROWN_REACH := 6                  # blocks from the trunk
const BACK := Vector2(3.0, 9.0)         # days until a leaf may be back; from the trunk outwards, as each needs one beside it
const GONE := 30.0                      # and after so many days without a trunk to grow from it is forgotten
const BURNT := 4000
const RUNNING := 190                    # a fire that spreads stops taking more while so many are alight
const LARDER := 700                     # and dies down as it has eaten so many
const UP := 0.040                       # the chance in one TICK to light what stands above, beside and below, in still air
const SIDE := 0.015
const DOWN := 0.005
const LEANS := 2.2                      # how much the wind counts, e^this in a gale straight before it
const SPARKS := 0.025                   # and that a burning leaf drifts ahead
const DRIES := 900.0                    # seconds of fair weather until the land is as dry as it gets
const SOAKS := 60.0                     # and of a downpour until it's soaked
const TICK := 0.5                       # blocks go in bunches: each change redraws its chunk

static var DIRS := [Vector3i(0, 1, 0), Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(0, -1, 0)]

var world: VoxelWorld
var player: Player
var burnt := {}                         # Vector3i -> [leaf, its meta, the day it may be back]: crowns grow again
var scars: Scars = null                 # the ground that burns with it
var today := 0.0                        # the day and its hours as one number
var fires := {}                         # Vector3i -> {t: seconds alight (below 0: not yet), life, crown, id}
var guided := false                     # in a friend's world: the host says what burns (net/happenings.gd)
var drought := 0.5                      # 0 soaked .. 1 a long fair spell (saved with the weather)
var _spent := {}                        # wood that has burnt in this fire: it doesn't catch twice
var _eaten := 0
var _land := {}                         # Vector2i (16 x 16 columns) -> how readily things burn there
var _tick := 0.0
var _flames: MultiMeshInstance3D
var _light := OmniLight3D.new()
var _smoke: CPUParticles3D
var _clock := 0.0
var _hurt := 0.0
var _roar := AudioStreamPlayer3D.new()    # you hear it burn, and from which side
var _loud := 0.0                         # 0..1

## how a block takes fire: "" not at all, "leaf", "wood" (burns, but a trunk is left standing), "plank" everything else
static func burns(id: int) -> String:
	if Items.is_leaves(id): return "leaf"
	if id in [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG, Blocks.BURNT_LOG]: return "wood"
	if id in [Blocks.PLANKS, 26, 29, 44, 45, 46, 47, 55, Blocks.LADDER, 65, 34]: return "plank"      # planks, wool, slabs, ladders, shelves, dead bushes
	return ""

func _exit_tree() -> void:
	Events.off("block_placed", placed)

func setup(w: VoxelWorld, p: Player) -> void:
	world = w
	player = p
	Events.on("block_placed", placed)
	var card := QuadMesh.new()
	card.size = Vector2(1.3, 1.7)
	card.center_offset = Vector3(0, 0.75, 0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/flame.gdshader")
	card.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = card
	mm.instance_count = SHOWN
	mm.visible_instance_count = 0
	_flames = MultiMeshInstance3D.new()
	_flames.multimesh = mm
	_flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flames)
	_light.light_color = Campfire.WARM
	_light.omni_range = 16.0
	_light.omni_attenuation = 1.2
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)
	_smoke = _make_smoke()
	add_child(_smoke)
	var st: AudioStreamOggVorbis = preload("res://assets/sounds/amb_fire.ogg")
	st.loop = true
	_roar.stream = st
	_roar.bus = "SFX"
	_roar.max_distance = 0.0              # (how it dies away with the distance: carries())
	_roar.panning_strength = 0.8
	add_child(_roar)
	visible = false

## sets a block alight. after: seconds until it catches. False when it can't burn or already does
func light(p: Vector3i, after := 0.0, crown := false) -> bool:
	if fires.has(p) or fires.size() >= MOST:
		return false
	var id := world.get_block(p.x, p.y, p.z)
	var how := burns(id)
	if how == "":
		return false
	fires[p] = {"t": -after, "id": id, "crown": crown,
		"life": randf_range(3.0, 6.5) if how == "leaf" else randf_range(11.0, 18.0)}
	return true

## the weather goes by over the land
func weathered(dt: float, rain: float) -> void:
	drought = clampf(drought + (dt / DRIES if rain < 0.05 else -dt * rain / SOAKS), 0.0, 1.0)

## the chance in one TICK that fire goes this way. wind 0..1, dry: 1 on an ordinary day
static func spreads(d: Vector3i, way: Vector2, wind: float, dry: float) -> float:
	if d.y != 0: return (UP if d.y > 0 else DOWN) * dry
	return SIDE * dry * exp(LEANS * wind * Vector2(d.x, d.z).dot(way))

## how readily things burn here: the last days' weather, and the land
func _dry(p: Vector3i) -> float:
	var c := Vector2i(p.x >> 4, p.z >> 4)
	if not _land.has(c):
		var k := 1.0
		match world.gen.biome_at(p.x, p.z):
			WorldGen.BIOME_RIVER, WorldGen.BIOME_BEACH, WorldGen.BIOME_OCEAN: k = 0.5
			WorldGen.BIOME_TAIGA: k = 0.8
			WorldGen.BIOME_SNOWY: k = 0.3
			WorldGen.BIOME_DESERT: k = 1.3
		if Seasons.current != null and Seasons.current.snow_at(p.x, p.y, p.z) > 0.3: k = minf(k, 0.3)
		_land[c] = k
	return float(_land[c]) * lerpf(0.3, 1.7, drought)

func _spread(p: Vector3i, leaf: bool) -> void:
	if fires.size() >= RUNNING: return
	var dry := _dry(p) * (1.0 - float(_eaten) / LARDER)
	if dry <= 0.0: return
	var wind := Breeze.wind if leaf or _airy(p) else 0.0
	for d: Vector3i in DIRS:
		if randf() < spreads(d, Breeze.way, wind, dry) and not _spent.has(p + d): light(p + d, randf())
	if leaf and wind > 0.4 and randf() < SPARKS * dry * wind: _spark(p)

## the open air reaches it from a side or from above: no wind blows inside a house
func _airy(p: Vector3i) -> bool:
	for d: Vector3i in DIRS:
		if d.y >= 0 and MobLight.sky(world, p.x + d.x, p.y + d.y, p.z + d.z) >= 12: return true
	return false

## a burning leaf drifts before the wind and comes down three to nine blocks on
func _spark(p: Vector3i) -> void:
	var to := Breeze.way.rotated(randf_range(-0.5, 0.5)) * randf_range(3.0, 9.0)
	var x := p.x + roundi(to.x)
	var z := p.z + roundi(to.y)
	for y in range(p.y + 1, p.y - 9, -1):
		if world.get_block(x, y, z) == Blocks.AIR: continue
		if not _spent.has(Vector3i(x, y, z)): light(Vector3i(x, y, z), 0.5 + randf())
		return

## lightning (or anything as hot) touches the top of this column: a tree's crown goes up, other things may catch
func touch(p: Vector3i) -> bool:
	var how := burns(world.get_block(p.x, p.y, p.z))
	if how == "": return false
	if how == "plank":
		return randf() < 0.5 and light(p)
	var leaves := _crown(p)
	for q: Vector3i in leaves:
		light(q, float(leaves[q]) * 0.9 + randf() * 1.2, true)
	if how == "wood": light(p)
	# the trunk goes black from the crown down, once it has been burning for a while
	if not leaves.is_empty():
		for q: Vector3i in _wood: _chars[q] = randf_range(3.0, 6.0)
		var q := _trunk
		while burns(world.get_block(q.x, q.y, q.z)) == "wood":
			_chars[q] = maxf(_chars.get(q, 0.0), randf_range(4.0, 6.0) + (_trunk.y - q.y) * 0.7)
			q.y -= 1
	if scars != null and not leaves.is_empty() and burns(world.get_block(_trunk.x, _trunk.y, _trunk.z)) == "wood": scars.tree(_trunk)
	return not fires.is_empty()

var _wood: Array[Vector3i] = []          # and the wood in it
var _chars := {}                         # Vector3i -> seconds until it is burnt black
var _trunk := Vector3i.ZERO
## the leaves of the tree this block belongs to -> how many leaves away from it they are
func _crown(p: Vector3i) -> Dictionary:
	var trunk := p
	var best := 99
	for dy in range(0, -9, -1):
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				if burns(world.get_block(p.x + dx, p.y + dy, p.z + dz)) == "wood" and absi(dx) + absi(dz) - dy < best:
					best = absi(dx) + absi(dz) - dy
					trunk = p + Vector3i(dx, dy, dz)
	_trunk = trunk
	_wood.clear()
	var out := {}
	var edge: Array[Vector3i] = [p]
	var seen := {p: 0}
	while not edge.is_empty() and out.size() < CROWN:
		var q: Vector3i = edge.pop_front()
		var how := burns(world.get_block(q.x, q.y, q.z))
		if how == "leaf": out[q] = seen[q]
		elif how == "wood": _wood.append(q)
		else: continue
		for d: Vector3i in DIRS:
			var n := q + d
			if not seen.has(n) and absi(n.x - trunk.x) <= CROWN_REACH and absi(n.z - trunk.z) <= CROWN_REACH:
				seen[n] = int(seen[q]) + 1
				edge.append(n)
	return out

## for the save: the leaves still to come back
func to_list() -> Array:
	var out := []
	for p: Vector3i in burnt:
		var b: Array = burnt[p]
		out.append_array([p.x, p.y, p.z, b[0], b[1], snappedf(b[2], 0.01)])
	return out

func from_list(saved) -> void:
	if saved is Array:
		for i in range(0, saved.size() - 5, 6):
			burnt[Vector3i(int(saved[i]), int(saved[i + 1]), int(saved[i + 2]))] = [int(saved[i + 3]), int(saved[i + 4]), float(saved[i + 5])]

var _looks := 0.0
var _keys: Array = []
var _seen := 0

## bare trunks put out leaves again after some days. n: how many places to look at now
func sprout(n: int) -> void:
	for i in n:
		if _seen >= _keys.size():
			_keys = burnt.keys()
			_seen = 0
			if _keys.is_empty(): return
		var p: Vector3i = _keys[_seen]
		_seen += 1
		var b = burnt.get(p)
		if b == null or today < float(b[2]) or not world.is_ready_at(p.x, p.z): continue
		if world.get_block(p.x, p.y, p.z) != Blocks.AIR or today > float(b[2]) + GONE:
			burnt.erase(p)
			continue
		for d: Vector3i in DIRS:
			if burns(world.get_block(p.x + d.x, p.y + d.y, p.z + d.z)) in ["leaf", "wood"]:
				world.set_block(p.x, p.y, p.z, int(b[0]), int(b[1]))
				burnt.erase(p)
				_unchar(p)
				break

## somebody puts a log here: that's a wall, and no crown grows from it. What burnt right beside it is forgotten
func placed(d: Dictionary) -> void:
	if burnt.is_empty() or burns(int(d.id)) != "wood": return
	for y in range(-1, 2):
		for z in range(-1, 2):
			for x in range(-1, 2): burnt.erase(Vector3i(d.pos) + Vector3i(x, y, z))

## a leaf is back: as the crown fills up its trunk gets fresh bark, from the top down, and all of it with the last leaf
func _unchar(p: Vector3i) -> void:
	var black: Array[Vector3i] = []
	for dy in range(3, -16, -1):
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var q := p + Vector3i(dx, dy, dz)
				if world.get_block(q.x, q.y, q.z) == Blocks.BURNT_LOG: black.append(q)
	if black.is_empty(): return
	var left := 0
	for o: Vector3i in burnt: left += int(absi(o.x - black[0].x) <= CROWN_REACH and absi(o.z - black[0].z) <= CROWN_REACH)
	if left == 0:
		for q in black: _fresh(q)
	elif left <= black.size() * 2: _fresh(black[0])

func _fresh(q: Vector3i) -> void:
	var was := world.get_meta_at(q.x, q.y, q.z)
	world.set_block(q.x, q.y, q.z, was if was in [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG] else Blocks.LOG)

## rain reaches it: it is falling, and nothing solid stands above
func rained_on(p: Vector3i) -> bool:
	return Game.rain > 0.2 and not Cover.over(world, p.x, p.y, p.z)

## how loud so many burning blocks are: one is a crackle, a whole crown a roar
static func roar(n: int) -> float:
	return clampf(sqrt(n / 40.0), 0.0, 1.0)

## and how much of it reaches you from so many blocks away. It carries: over a storm it's clear beside the tree and still a
## faint crackle at forty blocks, to go and look for (the player's wish), and it's gone at a hundred and twenty
static func carries(far: float) -> float:
	return db_to_linear(1.5 - 3.6 * log(maxf(far, 6.0) / 6.0) / log(2.0)) * (1.0 - smoothstep(80.0, 120.0, far))

## near: [distance², block] of all that burns. It's heard from the middle of the fire nearest you, not from between two
func _sound(near: Array, dt: float) -> void:
	var at := Vector3.ZERO
	var n := 0
	if not near.is_empty():
		var first: Array = near[0]
		for e: Array in near:
			if e[0] < first[0]: first = e
		for e: Array in near:
			if Vector3(e[1]).distance_squared_to(Vector3(first[1])) < 100.0:
				at += Vector3(e[1]) + Vector3.ONE * 0.5
				n += 1
		at /= n
	var want := roar(n)
	_loud = move_toward(_loud, want, dt * (1.6 if want > _loud else 0.6))
	if _loud <= 0.002:
		if _roar.playing: _roar.stop()
		return
	_roar.volume_db = linear_to_db(_loud)
	var far := maxf(1.0, (at if n > 0 else _roar.position).distance_to(player.eye_position())) if player != null else 9.0
	_roar.attenuation_filter_cutoff_hz = 2600.0 * pow(0.5, clampf((far - 8.0) / 26.0, 0.0, 2.0))      # and with every step away more of the crackle is lost
	_roar.attenuation_filter_db = lerpf(-8.0, -20.0, smoothstep(6.0, 45.0, far))
	_roar.unit_size = maxf(0.01, far * carries(far))      # (a sound is unit / distance loud, and duller the softer it is)
	if not _roar.playing:
		_roar.position = at
		if _roar.is_inside_tree(): _roar.play(randf() * _roar.stream.get_length())
	elif n > 0:
		_roar.position = _roar.position.lerp(at, minf(1.0, dt * 3.0)) if _roar.position.distance_to(at) < 12.0 else at

## you're in another world: what burns here waits for you, and isn't heard there
func hush(dt: float) -> void:
	_sound([], dt)

func update(dt: float) -> void:
	_looks -= dt
	if _looks <= 0.0 and not burnt.is_empty() and not guided:
		_looks = 0.5
		sprout(20)
	if fires.is_empty():
		if _eaten > 0 or not _spent.is_empty() or not _land.is_empty():
			_eaten = 0
			_spent.clear()
			_land.clear()
		_sound([], dt)
		if visible and _smoke.emitting:
			_smoke.emitting = false
			_light.visible = false
			_flames.multimesh.visible_instance_count = 0
			get_tree().create_timer(6.0, false).timeout.connect(func() -> void: visible = not fires.is_empty())
		return
	_clock += dt
	_tick -= dt
	for p: Vector3i in fires:
		fires[p].t += dt
	if _tick <= 0.0:
		_tick = TICK
		if not guided: _burn()
	_sound(_draw(), dt)
	_scorch(dt)

func _burn() -> void:
	for p: Vector3i in _chars.keys():
		_chars[p] -= TICK
		if _chars[p] > 0.0: continue
		_chars.erase(p)
		var id := world.get_block(p.x, p.y, p.z)
		if burns(id) == "wood" and id != Blocks.BURNT_LOG:
			world.set_block(p.x, p.y, p.z, Blocks.BURNT_LOG, id)
			if fires.has(p): fires[p].id = Blocks.BURNT_LOG
	for p: Vector3i in fires.keys():
		var f: Dictionary = fires[p]
		if f.t < 0.0: continue
		if world.get_block(p.x, p.y, p.z) != int(f.id):      # somebody took it, or it was washed away
			fires.erase(p)
			continue
		var wood := burns(int(f.id)) == "wood"
		if not f.crown and rained_on(p):
			if f.t >= IN_RAIN: fires.erase(p)
			continue
		if Game.rain < 0.05: _spread(p, not wood and burns(int(f.id)) == "leaf")
		if f.t >= f.life:
			fires.erase(p)
			if wood:
				_spent[p] = true
				# a trunk whose crown burnt off round it is black, until the crown is back
				if int(f.id) != Blocks.BURNT_LOG and DIRS.any(func(d: Vector3i) -> bool: return burnt.has(p + d)):
					world.set_block(p.x, p.y, p.z, Blocks.BURNT_LOG, int(f.id))
			else:
				_eaten += 1
				if burns(int(f.id)) == "leaf" and burnt.size() < BURNT:
					burnt[p] = [int(f.id), world.get_meta_at(p.x, p.y, p.z), today + randf_range(BACK.x, BACK.y)]
				world.set_block(p.x, p.y, p.z, Blocks.AIR)
				if scars != null: scars.embers(p, 0.14 if Game.rain > 0.2 else 0.4)

## (gives back all that burns, for the sound)
func _draw() -> Array:
	var eye := player.eye_position() if player != null else Vector3.ZERO
	var near := []
	for p: Vector3i in fires:
		if float(fires[p].t) >= 0.0:
			near.append([Vector3(p).distance_squared_to(eye), p])
	if near.size() > SHOWN: near.sort()
	var n := mini(near.size(), SHOWN)
	var mm := _flames.multimesh
	var mid := Vector3.ZERO
	for i in n:
		var p: Vector3i = near[i][1]
		var f: Dictionary = fires[p]
		var own := fposmod(float(hash(p)) * 0.00137, 1.0)
		# on the side that shows: the top, or else whichever is open
		var out := Vector3.ZERO
		for d: Vector3i in DIRS:
			var id := world.get_block(p.x + d.x, p.y + d.y, p.z + d.z)
			if Blocks.solid[id] == 0:
				out = Vector3(d) * 0.55
				break
		var k := smoothstep(0.0, 0.8, float(f.t)) * (0.9 + 0.6 * own)
		var at := Vector3(p) + Vector3(0.5 + (own - 0.5) * 0.4, 0.45 if out.y > 0.0 else 0.1, 0.5 + (fposmod(own * 7.3, 1.0) - 0.5) * 0.4) + out
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * maxf(k, 0.01)), at))
		mm.set_instance_custom_data(i, Color(own * 9.0, 0, 0, 0))
		mid += at
	mm.visible_instance_count = n
	visible = true
	_light.visible = n > 0
	_smoke.emitting = n > 0
	_smoke.gravity = Vector3(Breeze.way.x, 0.15, Breeze.way.y) * 0.8
	if n > 0:
		mid /= n
		_light.position = _light.position.lerp(mid, 0.1) if _light.position.distance_to(mid) < 12.0 else mid
		_light.light_energy = minf(1.2 + n * 0.12, 4.0) * lerpf(1.0, 0.4, Game.daylight) * (1.0 + 0.12 * sin(_clock * 9.1) + 0.08 * sin(_clock * 14.7))
		_smoke.position = mid + Vector3(0, 1.0, 0)
	return near

## standing in it hurts
func _scorch(dt: float) -> void:
	_hurt -= dt
	if _hurt > 0.0 or player == null: return
	_hurt = 0.5
	var feet := player.position
	for dy in range(-1, 3):
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var p := Vector3i(floori(feet.x) + dx, floori(feet.y) + dy, floori(feet.z) + dz)
				if fires.has(p) and float(fires[p].t) > 0.3:
					var gap := (feet + Vector3(0, 0.9, 0) - Vector3(p) - Vector3.ONE * 0.5).abs()
					if maxf(gap.x, gap.z) < 1.0 and gap.y < 1.7:
						Events.emit_event("player_damage", {"amount": 1.0, "cause": "You stood in a fire.", "from": Vector3(p), "fire": 1.5})
						return

func _make_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = Settings.scaled_count(60, Settings.particle_density())
	p.lifetime = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 2.2
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(Breeze.way.x, 0.15, Breeze.way.y) * 0.8
	p.initial_velocity_min = 1.4
	p.initial_velocity_max = 2.6
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.5)); grow.add_point(Vector2(1, 2.6))
	p.scale_amount_curve = grow
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.12, 0.11, 0.11, 0.0), Color(0.13, 0.12, 0.12, 0.34), Color(0.24, 0.24, 0.25, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(2.3, 2.3)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _puff()
	q.material = m
	p.mesh = q
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

static func _puff() -> GradientTexture2D:
	var t := GradientTexture2D.new()
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.28), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	t.gradient = g
	return t
