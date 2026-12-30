class_name Bolt
extends Arrow
## Fireballs (the Cinder Tyrant) and void orbs (the Void Wyrm), ported from 17_game.js shootBolt /
## updateBolt: they fly straight (orbs curve toward you), tumble and glow, leave a trail of sparks, and
## burst on touching a block or you — hurting you the closer you are (within 2.6 blocks); fireballs set
## you alight. Owned and ticked by MobManager like arrows (in its arrows list).

const COLORS := {"fire": Color(1.0, 0.62, 0.2), "orb": Color(0.7, 0.5, 1.0)}
const TRAIL := {"fire": Color(1.0, 0.55, 0.15), "orb": Color(0.65, 0.45, 1.0)}

static var _box_mesh: BoxMesh
static var _mats := {}

var kind := "fire"
var toward: Player = null       # whom an orb curves to (with friends in the world: the one it was spat at)
var _spin := 0.0
var _inner: MeshInstance3D
var _light: OmniLight3D

## fires a bolt from `from` at `to` and gives it to the manager
static func shoot(mm: MobManager, k: String, from: Vector3, to: Vector3, speed: float, damage: float) -> Bolt:
	var dir := (to - from)
	dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var b: Bolt = load("res://entities/bolt.gd").new(from, dir * speed, k, damage)
	mm.add_child(b)
	mm.arrows.append(b)
	b.toward = mm.player
	Events.emit_event("arrow_loosed", {"at": from, "vel": dir * speed, "kind": k, "to": mm.player})
	mm.sfx("fireball" if k == "fire" else "void_bolt", from, 0.8)
	return b

func _init(p: Vector3, v: Vector3, k: String, damage: float) -> void:
	super(p, v, "mob", damage)
	kind = k
	life = 7.0
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3(0.44, 0.44, 0.44)
	_mi.mesh = _box_mesh
	_mi.material_override = _mat(kind, 1.0)
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inner = MeshInstance3D.new()
	_inner.mesh = _box_mesh
	_inner.scale = Vector3(0.7, 0.7, 0.7)
	_inner.material_override = _mat(kind, 1.6)
	_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_inner)
	_light = OmniLight3D.new()
	_light.light_color = COLORS[kind]
	_light.omni_range = 6.0
	_light.light_energy = 1.4
	_light.shadow_enabled = false
	add_child(_light)
	basis = Basis.IDENTITY

static func _mat(k: String, bright: float) -> StandardMaterial3D:
	var key := "%s%.1f" % [k, bright]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var c: Color = COLORS[k]
		m.albedo_color = Color(minf(c.r * bright, 1.0), minf(c.g * bright, 1.0), minf(c.b * bright, 1.0))
		_mats[key] = m
	return _mats[key]

func tick(dt: float, mm: MobManager) -> bool:
	_prev = pos
	life -= dt
	var p := mm.player
	var target := (toward if is_instance_valid(toward) else p).eye_position() - Vector3(0, 0.4, 0)
	if kind == "orb":
		# void orbs curve toward you
		var to := target - pos
		var sp := vel.length()
		if to.length() > 0.01:
			vel += (to.normalized() * sp - vel) * minf(1.0, dt * 0.9)
	pos += vel * dt
	if randf() < dt * 30.0:
		mm.fx.add(pos, Vector3((randf() - 0.5) * 0.3, 0.3, (randf() - 0.5) * 0.3), TRAIL[kind], 0.4, 0.14, 0.0)
	var chest := p.position + Vector3(0, 0.9, 0)
	var hit_player := Game.state != Game.State.DEAD and pos.distance_to(chest) < 1.0
	var solid := Blocks.solid[mm.world.get_block(floori(pos.x), floori(pos.y), floori(pos.z))] == 1
	if dmg <= 0.0 and is_instance_valid(toward) and pos.distance_to(toward.position + Vector3(0, 0.9, 0)) < 1.0: hit_player = true      # (only to look at: it got them)
	if hit_player or solid or life <= 0.0 or pos.y < -10.0:
		_burst(mm)
		return false
	return true

func _burst(mm: MobManager) -> void:
	mm.sfx("boom", pos, 0.6)
	var c: Color = COLORS[kind]
	for i in 14:
		mm.fx.add(pos, Vector3((randf() - 0.5) * 4.0, 1.0 + randf() * 2.0, (randf() - 0.5) * 4.0), c.lerp(Color.WHITE, randf() * 0.3),
			0.5 + randf() * 0.3, 0.12 + randf() * 0.08, 6.0)
	if dmg > 0.0: mm.each(_scorch.bind(mm))

func _scorch(mm: MobManager) -> void:
	var d := pos.distance_to(mm.player.position + Vector3(0, 0.9, 0))
	if d < 2.6 and mm.ctx.can_target:
		var e := {"amount": dmg * (1.0 - d / 3.2) * mm.ctx.dmul, "cause": "A fireball got you." if kind == "fire" else "A void orb got you.", "from": pos}
		if kind == "fire":
			e.fire = 2.0
		Events.emit_event("player_damage", e)

func _process(dt: float) -> void:
	var f := Engine.get_physics_interpolation_fraction() if Game.simulating() else 1.0
	position = _prev.lerp(pos, f)
	if Game.simulating():
		_spin += dt * 6.0
	_mi.rotation = Vector3(_spin * 0.7, _spin, 0)
	_inner.rotation = Vector3(_spin, 0, _spin * 0.5)
