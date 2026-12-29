class_name Bullets
extends Node3D
## The rounds in flight: they take time, fall a little and hit less hard far off (docs/design/BULLETS.md). MobManager owns and ticks them,
## Weapons.fire looses them and says what a hit does. No object for each round: they lie in plain arrays, side by side, and the
## streaks they leave are one MultiMesh. The first moment (AT_ONCE) is flown as the shot goes off, so up close a shot lands as it's fired.

const GRAVITY := 14.0
const TICK := 1.0 / 60.0
const AT_ONCE := 3               # ticks
const MOST := 64                 # in the air; one more, and the oldest is seen to its end at once
const WATER := 4.0               # blocks it gets through water
const FAR := 90.0                # blocks a gun reaches that doesn't say otherwise ("range")
const PUFF := 24.0               # from here on it throws up dust where it lands, or you'd never see where you hit
const SEEN_FROM := 1.0           # blocks from you the streak begins
const LONG := 4.0                # and how long it is at least; else as long as what it flew since the last picture
const TO_LINE := 45.0            # it starts at the gun you see, and by here it's on the line it really flies

## one pull of the trigger, for all its rounds
class Shot:
	static var _count := 0
	var id := 0
	var spec: Dictionary
	var gun: Node                 # the Weapons that fired it: hits_mob, hits_block, give
	var from := Vector3.ZERO      # where you stood
	var struck := {}              # creature -> how many of its rounds landed on it
	var fresh := false            # one landed just now
	var thrown := []              # (whom it has thrown back already)
	func _init(g: Node, s: Dictionary, feet: Vector3) -> void:
		_count += 1
		id = _count
		gun = g; spec = s; from = feet

var mobs: MobManager
var landing := 0                  # the shot whose round is landing right now (0: none), for MobManager.hit...
var landing_at := Vector3.ZERO
var landing_way := Vector3.ZERO

var _at := PackedVector3Array()
var _was := PackedVector3Array()
var _vel := PackedVector3Array()
var _flown := PackedFloat32Array()
var _wet := PackedFloat32Array()   # blocks of water it can still take
var _under := PackedByteArray()    # it's in water
var _side := PackedVector3Array()  # from its line to the muzzle you see
var _shot: Array[Shot] = []
var _past := PackedInt64Array()    # the creature it has gone through (its instance id; 0: none)
var _busy := false
var _wipe := false
var _streaks: MultiMeshInstance3D

func _init(mm: MobManager) -> void:
	mobs = mm
	name = "Bullets"

func count() -> int: return _shot.size()

## (a hit can end in a journey or a death, and that in this: then it waits until the round has landed)
func clear() -> void:
	_wipe = _busy
	if _busy: return
	for i in range(_shot.size() - 1, -1, -1): _drop(i)
	_show()

func _drop(i: int) -> void:
	var last := _shot.size() - 1
	_at[i] = _at[last]; _at.resize(last)
	_was[i] = _was[last]; _was.resize(last)
	_vel[i] = _vel[last]; _vel.resize(last)
	_side[i] = _side[last]; _side.resize(last)
	_flown[i] = _flown[last]; _flown.resize(last)
	_wet[i] = _wet[last]; _wet.resize(last)
	_under[i] = _under[last]; _under.resize(last)
	_shot[i] = _shot[last]; _shot.resize(last)
	_past[i] = _past[last]; _past.resize(last)

## a round leaves the eye along `way` (the sights are set for it: a hair above the line, Guns.lift). `side`: the muzzle you see
func loose(from: Vector3, way: Vector3, shot: Shot, side := Vector3.ZERO) -> void:
	if _shot.size() >= MOST: _to_the_end(0)
	var flat := Vector2(way.x, way.z).length()
	var up := Vector3(-way.x * way.y, flat * flat, -way.z * way.y)      # (square to it; as long as it's level)
	_at.append(from)
	_was.append(from)
	_vel.append((way + up * Guns.lift(shot.spec)).normalized() * float(shot.spec.speed))
	_side.append(side)
	_flown.append(0.0)
	_wet.append(WATER)
	_under.append(0)
	_shot.append(shot)
	_past.append(0)
	var i := _shot.size() - 1
	for k in AT_ONCE:
		if not _fly(i, TICK):
			_drop(i)
			return

## the shot has gone off, all its rounds are on their way: what its gun's gift makes of those that have landed
func off(shot: Shot) -> void:
	_give(shot)
	_wiped()

func _give(shot: Shot) -> void:
	if not shot.fresh: return
	shot.fresh = false
	if is_instance_valid(shot.gun): shot.gun.give(shot)

func _wiped() -> void:
	if _wipe: clear()

func _to_the_end(i: int) -> void:
	var shot := _shot[i]
	while _fly(i, TICK): pass
	_drop(i)
	_give(shot)

func tick(dt: float) -> void:
	if _shot.is_empty(): return
	var landed: Array[Shot] = []
	for i in range(_shot.size() - 1, -1, -1):
		var shot := _shot[i]
		_was[i] = _at[i]
		if not _fly(i, dt): _drop(i)
		if shot.fresh and not landed.has(shot): landed.append(shot)
	for s in landed: _give(s)
	_wiped()

## how a round moves in dt: [the way it goes, its speed after]
static func moved(vel: Vector3, air: float, dt: float) -> Array:
	var down := Vector3(0, GRAVITY, 0)
	var mid := vel - (vel * (air * vel.length()) + down) * (dt * 0.5)
	return [mid * dt, vel - (mid * (air * mid.length()) + down) * dt]

## one tick of one round; false: it's done
func _fly(i: int, dt: float) -> bool:
	_busy = true
	var on := _flies(i, dt)
	_busy = false
	return on and not _wipe

func _flies(i: int, dt: float) -> bool:
	var shot := _shot[i]
	var world: VoxelWorld = mobs.world
	var m := moved(_vel[i], float(shot.spec.air), dt)
	_vel[i] = m[1]
	var way: Vector3 = m[0]
	var most := float(shot.spec.get("range", FAR))
	var left := minf(way.length(), most - _flown[i])
	way = way.normalized()
	var at := _at[i]
	while left > 1e-4:
		var under := _under[i] == 1
		var piece := minf(left, minf(1.0, _wet[i])) if under else left
		var hit := world.raycast(at, way, piece, not under, true)      # (through grass and flowers)
		if not hit.is_empty(): piece = float(hit.dist)
		while true:
			var mh: Dictionary = mobs.raycast(at, way, piece, instance_from_id(_past[i]) as Mob if _past[i] != 0 else null, false)
			if mh.is_empty(): break
			var there := float(mh.dist)
			_strikes(shot, mh.mob, at + way * there, way, _flown[i] + there)
			# on through that one, into the next or whatever is behind it
			if _past[i] != 0 or String(shot.spec.get("gift", "")) != "through" or bool(mh.mob.def.get("boss", false)): return false
			_past[i] = (mh.mob as Mob).get_instance_id()
		at += way * piece
		_at[i] = at
		_flown[i] += piece
		left -= piece
		if under:
			_wet[i] -= piece
			if _wet[i] <= 1e-3: return false
		if not hit.is_empty():
			if Blocks.model[int(hit.id)] != Blocks.M_LIQUID:
				if is_instance_valid(shot.gun): shot.gun.hits_block(hit, at - way * 0.05)
				if _flown[i] > PUFF: _puff(at - way * 0.1, Color(0.70, 0.65, 0.57), _flown[i])
				return false
			_under[i] = 1
			if _flown[i] > 0.5:
				_puff(at, Color(0.82, 0.90, 0.95), _flown[i])
				mobs.sfx("splash", at, 0.25, {"pitch": 1.7})
		elif under and world.get_block(floori(at.x), floori(at.y), floori(at.z)) == Blocks.AIR: _under[i] = 0
	return _flown[i] < most - 1e-3 and at.y > -10.0 and world.is_ready_at(floori(at.x), floori(at.z))

func _strikes(shot: Shot, m: Mob, at: Vector3, way: Vector3, flown: float) -> void:
	shot.struck[m] = int(shot.struck.get(m, 0)) + 1
	shot.fresh = true
	if not is_instance_valid(shot.gun): return
	landing = shot.id
	landing_at = at
	landing_way = way
	shot.gun.hits_mob(m, at, flown, shot)
	landing = 0

## dust or drops where it lands, the bigger the further off, or you'd see nothing of it from where you stand. It stays about there:
## it's what you go by for the next shot
func _puff(at: Vector3, c: Color, flown: float) -> void:
	if mobs.fx == null: return
	var l: Vector2 = mobs.world.approx_light(at)
	var shade := clampf(maxf(l.x / 15.0 * (0.15 + 0.85 * Game.daylight), l.y / 15.0), 0.15, 1.0)
	var big := 0.06 + 0.0055 * flown
	for k in Settings.scaled_count(8, Settings.particle_density()):
		var g := (0.78 + randf() * 0.22) * shade
		var out := Vector3(randf() - 0.5, randf() - 0.4, randf() - 0.5)
		mobs.fx.add(at + out * big, out * (1.0 + big * 1.5) + Vector3(0, 0.25, 0), Color(c.r * g, c.g * g, c.b * g), 0.45 + randf() * 0.45, big * (0.7 + randf() * 0.7), 0.4)

# ── the streaks ──
func _process(dt: float) -> void:
	if not _shot.is_empty() or _streaks != null and _streaks.multimesh.visible_instance_count > 0: _show(dt)

func _show(dt := 0.0) -> void:
	if _streaks == null:
		if _shot.is_empty(): return
		_streaks = _make()
		add_child(_streaks)
	var mm := _streaks.multimesh
	var n := 0
	if String(Settings.get_value("particles")) != "minimal":
		var f := Engine.get_physics_interpolation_fraction() if Game.simulating() else 1.0
		for i in _shot.size():
			var flown := _flown[i] - _was[i].distance_to(_at[i]) * (1.0 - f)
			var way := _vel[i].normalized()
			var head := _was[i].lerp(_at[i], f)
			var long := minf(maxf(LONG, _vel[i].length() * dt), flown - SEEN_FROM)
			if long < 0.2: continue
			var tail := head - way * long + _side[i] * maxf(0.0, 1.0 - (flown - long) / TO_LINE)
			head += _side[i] * maxf(0.0, 1.0 - flown / TO_LINE)
			var wide := 0.010 + 0.0014 * flown      # (or it would be thinner than a pixel out there)
			var up := Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT
			mm.set_instance_transform(n, Transform3D(Basis.looking_at(head - tail, up) * Basis.from_scale(Vector3(wide, wide, head.distance_to(tail))), (head + tail) * 0.5))
			n += 1
	mm.visible_instance_count = n

static func _make() -> MultiMeshInstance3D:
	var b := BoxMesh.new()
	b.size = Vector3.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.88, 0.58, 0.45)
	b.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = b
	mm.instance_count = MOST
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 800, 8000))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
