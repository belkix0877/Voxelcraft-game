class_name Lure
extends Mob
## A lantern lure: one of the drifting lights the Mire Warden lets out of its lantern once the water is up. It comes
## for you slowly, through air and water alike (never through walls), and bursts when it reaches you: 2 health and
## 2 seconds of air. One blow or arrow puts it out, and it fades by itself after LIFE seconds.

const LIFE := 14.0
const SPEED := 2.1
const TOUCH := 0.95
const DMG := 2.0
const AIR := 2.0

var out := Vector3.ZERO            # the way it leaves the lantern, before it turns towards you
var _bob := randf() * TAU
var _halo: MeshInstance3D

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	model.visible = false
	var core := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.24
	core.mesh = box
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.92, 1.0, 0.8)
	core.material_override = mat
	core.position.y = body.height * 0.5
	core.name = "Core"
	add_child(core)
	_halo = halo(1.6)
	_halo.position.y = body.height * 0.5
	add_child(_halo)

## a round glow that faces you and shines through fog and murk
static func halo(across: float) -> MeshInstance3D:
	var h := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(across, across)
	h.mesh = quad
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.85, 1.0, 0.6), Color(0.34, 0.62, 0.22), Color(0.08, 0.17, 0.05), Color.BLACK])
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.disable_fog = true
	mat.albedo_texture = tex
	h.material_override = mat
	return h

## it has no body of its own, only its light: every creature needs some model, so it hides a small one
func model_name() -> String:
	return "slime"

func death_cause() -> String:
	return "The Warden's lights found you."

func tick(dt: float, c: Ctx) -> void:
	_prev = body.pos
	age += dt
	hurt = 0.0
	kb = Vector2.ZERO
	if dead > 0.0:
		dead += dt * 3.0
		_fade(1.0 - dead)
		return
	set_state(State.CHASE)
	var to := c.feet + Vector3(0, 0.9, 0) - (body.pos + Vector3(0, body.height * 0.5, 0))
	if c.can_target and to.length() < TOUCH:
		Events.emit_event("player_damage", {"amount": DMG * c.dmul, "air": AIR, "cause": death_cause()})
		_burst()
		return
	if age > LIFE:
		_burst()
		return
	var want := to.normalized() * SPEED if c.can_target else Vector3.ZERO
	want = want.lerp(out * 3.0, clampf(1.2 - age, 0.0, 1.0))
	want.y += sin(age * 2.6 + _bob) * 0.5
	body.vel += (want - body.vel) * minf(1.0, dt * 2.5)
	body.step(dt, 0.0)
	_fade(minf(1.0, LIFE - age))

func _fade(k: float) -> void:
	_halo.scale = Vector3.ONE * maxf(0.01, k * (1.0 + 0.12 * sin(age * 7.0 + _bob)))
	(get_node("Core") as Node3D).visible = k > 0.05

## gone, with a puff of light (you get nothing for one that bursts by itself)
func _burst() -> void:
	manager.sfx("chime", body.pos, 0.6, {"pitch": 1.5})
	manager.fx.sparks(body.pos + Vector3(0, 0.3, 0))
	manager.kill(self, false)
