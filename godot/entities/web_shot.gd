class_name WebShot
extends Arrow
## What a spider with a name spits (entities/beast.gd): a ball of web that flies straight at where you stood, slowly enough to
## step out of its way. It holds you by the feet a moment (Player.snared). In the manager's list of arrows, like bolts.

const SPEED := 13.0
const HOLDS := 2.5
const THREAD := Color(0.93, 0.92, 0.88)
static var _ball: ArrayMesh
var cause := "A spider got you."

static func spit(mm: MobManager, from: Vector3, to: Vector3, who: Mob) -> WebShot:
	var w := WebShot.new(from, (to - from).normalized() * SPEED, "mob", 1.0)
	if who != null: w.cause = who.death_cause()
	else: w.dmg = 0.0                  # (only to look at)
	w.life = 3.0
	mm.add_child(w)
	mm.arrows.append(w)
	Events.emit_event("arrow_loosed", {"at": from, "vel": w.vel, "kind": "web", "to": mm.player})
	mm.sfx("throw", from, 1.0, {"pitch": 0.7})
	return w

func _init(p: Vector3, v: Vector3, owner: String, damage: float) -> void:
	super(p, v, owner, damage)
	if _ball == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		for b: Array in [[0.22, 0.05, 0.05], [0.05, 0.22, 0.05], [0.05, 0.05, 0.22], [0.12, 0.12, 0.12], [0.18, 0.02, 0.18], [0.02, 0.18, 0.18]]:
			Arrow._box(st, -Vector3(b[0], b[1], b[2]), Vector3(b[0], b[1], b[2]), THREAD)
		st.generate_normals()
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.emission_enabled = true
		m.emission = THREAD
		m.emission_energy_multiplier = 0.25
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(m)
		_ball = st.commit()
	_mi.mesh = _ball

func tick(dt: float, mm: MobManager) -> bool:
	_prev = pos
	life -= dt
	pos += vel * dt
	if randf() < dt * 25.0: mm.fx.add(pos, Vector3(0, 0.2, 0), THREAD, 0.35, 0.06, 1.0)
	var caught := Game.state != Game.State.DEAD and mm.ctx.can_target and pos.distance_to(mm.player.position + Vector3(0, 0.9, 0)) < 0.9
	if caught and dmg > 0.0:
		mm.player.snared = HOLDS
		Events.emit_event("player_damage", {"amount": dmg * mm.ctx.dmul, "cause": cause})
	if caught or life <= 0.0 or Blocks.solid[mm.world.get_block(floori(pos.x), floori(pos.y), floori(pos.z))] == 1:
		for i in 10: mm.fx.add(pos, Vector3(randf() - 0.5, randf() * 0.8, randf() - 0.5) * 3.0, THREAD, 0.6, 0.08, 5.0)
		mm.sfx("throw", pos, 0.6, {"pitch": 1.4})
		return false
	return true

func _process(_dt: float) -> void:
	position = _prev.lerp(pos, Engine.get_physics_interpolation_fraction() if Game.simulating() else 1.0)
	if Game.simulating(): _mi.rotation = Vector3(life * 7.0, life * 9.0, 0)
