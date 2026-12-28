class_name Fish
extends Node3D
## One fish in the water (docs/design/FISHING.md). In a river it holds its place, nose upstream, drifting a little from side
## to side; in still water it cruises slowly round. It takes what drifts past its nose, if nothing has frightened it:
## there are no dice in it. entities/fishes.gd says where they stand and what frightens them, player/angling.gd has the line.

enum {LIE, COMING, BIT, HOOKED, FLED}

## cm: how long they grow; deep: the water they need, most: the deepest they stand in; under: how far beneath the top, near
## enough to see and to feed; waits: it doesn't cruise, even in still water; rises: it comes up for flies. Who is about
## when: Fishes.wants
static var KINDS := {
	"trout": {"item": "BROOK_TROUT", "cm": [18, 46], "deep": 2, "under": 0.75, "rises": true},
	"perch": {"item": "SILVER_PERCH", "cm": [14, 33], "deep": 2, "under": 0.8, "rises": true},
	"glasseye": {"item": "GLASSEYE", "cm": [35, 82], "deep": 4, "under": 0.85},
	"carp": {"item": "MUD_CARP", "cm": [30, 78], "deep": 2, "under": 0.95},
	"reedpike": {"item": "REEDPIKE", "cm": [40, 96], "deep": 2, "under": 0.7, "waits": true},
	"sunfin": {"item": "SUNFIN", "cm": [16, 42], "deep": 3, "under": 0.6, "rises": true},
	"frostling": {"item": "FROSTLING", "cm": [15, 38], "deep": 2, "under": 0.8},
	"stormback": {"item": "STORMBACK", "cm": [50, 105], "deep": 4, "under": 0.7, "rises": true},
	"pebble": {"item": "SANDLING", "cm": [7, 13], "deep": 2, "most": 3, "under": 0.75},
}
const SIZE := 2.1 / 100.0          # blocks to a centimetre: larger than life, or nobody would see them from the bank
const SEES := 2.3                  # how far off it notices a bait before its nose
const AHEAD := 0.2                 # and how wide (the cosine from straight ahead)
const HIDES := 26.0                # seconds until a frightened one comes back
const SHY := 14.0                  # and from then until it feeds again

var kind := ""
var cm := 30
var lie := Vector3.ZERO            # its place
var cell := Vector2i.ZERO
var leaving := false               # its time is over: gone as soon as nobody looks
var state := LIE
var pos := Vector3.ZERO
var was := Vector3.ZERO            # where it was a tick ago, for the frames in between
var vel := Vector3.ZERO
var yaw := 0.0
var shy := 0.0                     # seconds until it would feed
var frights := 0
var dark := 0.0                    # how long your shadow has lain on it
var old := {}                      # one with a name: its record (OldFish)
var ice := false                   # it lives beneath the ice
var stream := Vector3.ZERO         # the way its river runs, ZERO in still water (behind a stone the water itself is slack)
var world: VoxelWorld
var sim: WorldSim
var rose := false                  # it has just been up for a fly
var _rise := 0.0                   # until it does so again
var _up := 0.0
var _t := 0.0
var _hidden := 0.0
var _seed := 0.0
var _goal := Vector3.ZERO
var _yaw_was := 0.0
var _beat := 0.0
var _head := Node3D.new()
var _rear := Node3D.new()
var _tail := Node3D.new()

func _init(w: VoxelWorld, s: WorldSim, spec: Dictionary) -> void:
	world = w; sim = s
	kind = spec.kind; cm = spec.cm; lie = spec.at; cell = spec.cell;
	pos = lie; was = lie; _goal = lie
	_seed = float(hash(cell) % 1000) * 0.01
	_t = _seed
	_rise = 2.0 + _seed
	var way: Vector2 = w.gen.river_way(lie.x, lie.z)
	ice = spec.get("ice", false)
	old = spec.get("old", {})
	if way.length() > Fishes.RUNNING and not ice: stream = Vector3(way.x, 0, way.y)
	yaw = facing(-stream) if stream.length() > 0.2 else _seed
	_yaw_was = yaw
	name = "Fish"
	add_child(_head); add_child(_rear); _rear.add_child(_tail)
	_place(1.0)

## (apart from _init: tests have no use for what it looks like)
func dress(mat: Material) -> void:
	var m: Dictionary = FishModels.data().models[kind]
	var long := cm * SIZE
	var s := long / int(m.size[2])
	var a := int(m.cuts[0]); var b := int(m.cuts[1])
	_head.position.z = 0.0
	_rear.position.z = (a - int(m.size[2]) * 0.5) * s
	_tail.position.z = (b - a) * s
	for part in [[_head, 0, a], [_rear, a, b], [_tail, b, int(m.size[2])]]:
		var mi := MeshInstance3D.new()
		mi.mesh = FishModels.mesh(kind, long, part[1], part[2])
		if part[1] == 0: mi.position.z = -int(m.size[2]) * 0.5 * s
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = mat
		(part[0] as Node3D).add_child(mi)
	_add_shadow(long)

## a soft dark patch on the bed beneath it: often the first you see of a fish
static var _dark: StandardMaterial3D
var _shadow: MeshInstance3D
var _floor := 0.0
var _floor_at := Vector2i(9999999, 0)

func _add_shadow(long: float) -> void:
	if _dark == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(0.02, 0.05, 0.06, 0.62), Color(0.02, 0.05, 0.06, 0.45), Color(0.02, 0.05, 0.06, 0.0)])
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		var t := GradientTexture2D.new()
		t.gradient = g; t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5)
		t.width = 32; t.height = 32
		_dark = StandardMaterial3D.new()
		_dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dark.albedo_texture = t
		_dark.render_priority = -20      # (beneath the water)
	var q := PlaneMesh.new()
	q.size = Vector2(long * 0.45, long * 1.1)
	_shadow = MeshInstance3D.new()
	_shadow.mesh = q
	_shadow.material_override = _dark
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	add_child(_shadow)

func _find_floor() -> void:
	var at := Vector2i(floori(pos.x), floori(pos.z))
	if at == _floor_at: return
	_floor_at = at
	var y := floori(pos.y)
	while y > 1 and world.get_block(at.x, y, at.y) == Blocks.WATER: y -= 1
	_floor = y + 1.03

func light(mat: Material) -> void:
	for part: Node3D in [_head, _rear, _tail]:
		for c in part.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).material_override != mat: (c as MeshInstance3D).material_override = mat

static func facing(d: Vector3) -> float:
	return atan2(-d.x, -d.z)

func ahead() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func mouth() -> Vector3:
	return pos + ahead() * cm * SIZE * 0.48

## 0 the smallest .. 1 a very big one
func size() -> float:
	return clampf((cm - 14) / 66.0, 0.0, 1.0)

func flow(p: Vector3) -> Vector3:
	return Vector3.ZERO if sim == null else sim.flow_at(p) * 2.0

func wet(p: Vector3) -> bool:
	return world.get_block(floori(p.x), floori(p.y), floori(p.z)) == Blocks.WATER

## a hole in the ice brings light: those beneath it gather round
func gather(hole: Vector3) -> void:
	lie = Vector3(hole.x, lie.y, hole.z)
	if state == LIE and Vector2(pos.x - lie.x, pos.z - lie.z).length() > 3.0: _goal = lie

func calm() -> bool:
	return state == LIE and shy <= 0.0

# ── what happens to it ──
func frighten(from: Vector3) -> void:
	if state == HOOKED or state == FLED: return
	state = FLED
	frights += 1
	_hidden = HIDES + _seed
	var away := Vector3(pos.x - from.x, 0, pos.z - from.z)
	away = away.normalized() if away.length() > 0.05 else ahead()
	if stream.length() > 0.2: away = (away + stream.normalized() * 0.5).normalized()       # (down with the water)
	vel = away * 4.2
	dark = 0.0

## the bait is in the water at `at`; food: there is something on the hook. True if it takes notice
func notice(at: Vector3, food: bool) -> bool:
	if not calm(): return false
	var d := at - mouth()
	if d.length() > SEES or Vector3(d.x, 0, d.z).normalized().dot(ahead()) < AHEAD: return false
	if absf(d.y) > 1.2: return false
	state = COMING
	_bait = at; _food = food
	return true

var _bait = null                   # where the bait is, null once it's gone
var _food := false
var bit_for := 0.0                 # how long it has had it in its mouth

func bait_is(at) -> void:
	_bait = at

## it wants no more of this for a while
func leave(sulk: float) -> void:
	if state == FLED or state == HOOKED: return
	state = LIE
	_bait = null
	shy = maxf(shy, sulk)

# ── a tick ──
func step(dt: float) -> void:
	was = pos; _yaw_was = yaw
	_t += dt
	if _shadow != null: _find_floor()
	shy = maxf(0.0, shy - dt)
	if state == HOOKED:            # (the line moves it: player/angling.gd)
		_beat += dt * 16.0
		return
	match state:
		LIE:
			_hold(dt)
			_feed(dt)
		COMING: _come(dt)
		BIT:
			bit_for += dt
			if _bait != null: _swim((_bait as Vector3) - mouth(), 1.2, dt)
		FLED: _flee(dt)
	_beat += dt * (4.0 + 5.0 * (vel - flow(pos)).length())

func _hold(dt: float) -> void:
	if stream.length() > 0.2:
		var side := Vector3(stream.z, 0, -stream.x).normalized()
		var want := lie + side * (sin(_t * 0.7) * 0.16 + sin(_t * 0.31) * 0.1)
		var d := want - pos
		vel = vel.lerp(d.limit_length(0.6) * 1.5, 1.0 - exp(-4.0 * dt))
		_go(dt)
		if d.length() > 1.0: _turn(d, 4.0, dt)              # (on its way back to its place)
		else: _turn(-stream + side * sin(_t * 0.9) * 0.2, 3.0, dt)
		return
	if KINDS[kind].get("waits", false):
		_goal = lie + Vector3(sin(_t * 0.4), 0, cos(_t * 0.3)) * 0.08
		_swim(_goal - pos, 0.6 if _goal.distance_to(pos) > 0.5 else 0.1, dt) if _goal.distance_to(pos) > 0.12 else _drift_still(dt)
		return
	if pos.distance_to(_goal) < 0.4 or fposmod(_t, 9.0) < dt:      # still water: slowly round its place
		var a := _seed + floorf(_t / 9.0) * 2.4
		for i in 5:
			var p := lie + Vector3(cos(a + i), 0, sin(a + i)) * (2.6 - i * 0.5)
			if ice and pos.distance_to(lie) > 1.0: p = lie      # (to and fro beneath the hole)
			if wet(p) and wet(p + Vector3(0, -0.5, 0)): _goal = p; break
	_swim(_goal - pos, 0.42 if pos.distance_to(lie) < 3.5 else 0.8, dt)

## now and then a calm one tips up, sips something from the top and sinks back
func _feed(dt: float) -> void:
	_rise -= dt
	if shy > 0.0 or not KINDS[kind].get("rises", false): _rise = maxf(_rise, 3.0)
	if _rise > 0.0: return
	_up += dt / 1.4
	if _up >= 0.5 and _up - dt / 1.4 < 0.5: rose = true
	if _up >= 1.0:
		_up = 0.0
		_rise = 7.0 + fposmod(_t * 3.7 + _seed, 9.0)

func _drift_still(dt: float) -> void:
	vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-3.0 * dt))
	yaw += sin(_t * 0.5) * 0.04 * dt

func _come(dt: float) -> void:
	if _bait == null: leave(0.0); return
	var d := (_bait as Vector3) - mouth()
	if d.length() > SEES * 1.5: leave(3.0); return
	if not _food and d.length() < 0.45: leave(20.0); return          # a bare hook: it looks, and turns away
	if d.length() < 0.14:
		state = BIT; bit_for = 0.0
		return
	_swim(d, 1.9, dt)

func _flee(dt: float) -> void:
	_hidden -= dt
	vel *= exp(-0.9 * dt)
	if _hidden > 0.0:
		if vel.length() < 0.5: vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-3.0 * dt))
		elif not wet(pos + vel.normalized() * 0.6): vel = vel.rotated(Vector3.UP, 1.1 if fposmod(_seed, 2.0) < 1.0 else -1.1)
		_go(dt)
		if vel.length() > 0.3: _turn(vel, 12.0, dt)
		return
	state = LIE
	shy = SHY * frights

func _swim(d: Vector3, speed: float, dt: float) -> void:
	vel = vel.lerp(d.normalized() * minf(speed, d.length() * 5.0), 1.0 - exp(-7.0 * dt))
	_go(dt)
	if d.length() > 0.05: _turn(d, 3.0 + speed * 3.0, dt)

## never out of the water: along the bank instead
func _go(dt: float) -> void:
	for ax in 3:
		var p := pos
		p[ax] += vel[ax] * dt
		if wet(p) and (ax != 1 or wet(p + Vector3(0, 0.15, 0))): pos = p
		else: vel[ax] = 0.0

func _turn(d: Vector3, how: float, dt: float) -> void:
	yaw += wrapf(facing(d) - yaw, -PI, PI) * (1.0 - exp(-how * dt))

# ── every frame ──
func _place(k: float) -> void:
	position = was.lerp(pos, k)
	if state == LIE and _up > 0.0:
		position.y += sin(_up * PI) * 0.5
		rotation.x = sin(_up * TAU) * 0.35
	else: rotation.x = 0.0
	if _shadow != null:
		_shadow.visible = Game.daylight > 0.3
		_shadow.global_transform = Transform3D(Basis(Vector3.UP, rotation.y), Vector3(position.x, _floor, position.z))
	rotation.y = lerp_angle(_yaw_was, yaw, k)
	var hard := 0.5 if state == FLED and vel.length() > 0.8 or state == HOOKED else 0.24
	_rear.rotation.y = sin(_beat) * hard * 0.5
	_tail.rotation.y = sin(_beat - 0.9) * hard
	_head.rotation.y = -sin(_beat) * hard * 0.22
