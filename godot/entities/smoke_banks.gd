class_name SmokeBanks
extends MultiMeshInstance3D
## The smoke a flintlock leaves where it was fired (docs/design/FLINTLOCK.md): a bank about three blocks wide that hangs for four seconds.
## The wind carries it, rain thins it, and creatures don't see through it, only bosses and the beasts with a name do (Mob._sense asks
## hides()). A creature that had you goes to where it saw you last, and forgets you if you aren't there. MobManager owns and ticks it. All
## banks are drawn as one thing, soft puffs, fewer on Low; to a creature they are as thick on every setting. In front of your own eyes
## they thin.

const MOST := 4                  # banks; one more, and the oldest is gone
const LASTS := 4.0               # seconds
const RAIN := 2.6                # ...in the rain
const WIDE := 1.5                # its radius once it has spread
const FAR := 1.9                 # blocks from the muzzle to its middle
const PUFFS := 20
const CLOSE := 2.0               # nearer than this they see you all the same
const BLOWN := 1.5               # blocks a second it drifts at a wind of 1

class Bank:
	var at := Vector3.ZERO        # the muzzle
	var way := Vector3.FORWARD
	var far := FAR                # (less against a wall)
	var drift := Vector3.ZERO
	var lasts := LASTS
	var age := 0.0
	var seed_ := 0
	func middle() -> Vector3: return at + way * far * (1.0 - exp(-7.0 * age)) + drift * age + Vector3(0, 0.08 * age, 0)
	func wide() -> float: return WIDE * smoothstep(-0.10, 0.22, age) * (1.0 - smoothstep(lasts - 0.7, lasts, age))

var world: VoxelWorld
var banks: Array[Bank] = []
var _light_t := 0.0

func _init() -> void:
	name = "SmokeBanks"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	material_override = material()      # (so that the loading screen readies it: world/shader_warmup.gd)

## a shot went off at `at` (the muzzle), that way
func put(at: Vector3, way: Vector3) -> void:
	var b := Bank.new()
	b.at = at
	b.way = way.normalized()
	b.seed_ = randi() % 1000
	if world != null:
		var wall := world.raycast(at, b.way, FAR + 0.6, false, true)
		if not wall.is_empty(): b.far = clampf(float(wall.dist) - 0.6, 0.0, FAR)
		var open := world.approx_light(at).x / 15.0      # (no wind and no rain under a roof)
		if open > 0.6:
			b.drift = Vector3(Breeze.way.x, 0.0, Breeze.way.y) * Breeze.wind * BLOWN
			b.lasts = lerpf(LASTS, RAIN, smoothstep(0.45, 0.85, Game.gloom))
	if banks.size() >= MOST: banks.pop_front()
	banks.append(b)
	if multimesh == null: _make()
	_light_t = 0.0

func clear() -> void:
	banks.clear()
	visible = false

func tick(dt: float) -> void:
	if banks.is_empty(): return
	for b in banks: b.age += dt
	for i in range(banks.size() - 1, -1, -1): if banks[i].age >= banks[i].lasts: banks.remove_at(i)

## is there smoke between these two eyes?
func hides(from: Vector3, eye: Vector3) -> bool:
	if banks.is_empty(): return false
	var d := eye - from
	var long := d.length_squared()
	if long < CLOSE * CLOSE: return false
	for b in banks:
		var m := b.middle()
		var near := from + d * clampf((m - from).dot(d) / long, 0.0, 1.0)
		var wide := b.wide()
		if near.distance_squared_to(m) < wide * wide: return true
	return false

# ── drawn ──
func _process(dt: float) -> void:
	if banks.is_empty():
		if visible: visible = false
		return
	visible = true
	var each := clampi(roundi(PUFFS * clampf(Settings.particle_density(), 0.5, 1.0)), 9, PUFFS)
	var n := 0
	for b in banks:
		var mid := b.middle()
		var wide := b.wide()
		var out := smoothstep(0.0, 0.5, b.age)
		var thick := smoothstep(0.0, 0.06, b.age) * (1.0 - smoothstep(b.lasts - 1.4, b.lasts, b.age))
		for i in each:
			# each has its own place in the bank and rolls slowly about it; the first ones trail back to the muzzle
			var a := float(b.seed_) + i * 2.399963
			var up := 1.0 - 2.0 * (i + 0.5) / each
			var ring := sqrt(1.0 - up * up)
			var r := (0.35 + 0.65 * fposmod(sin(a * 12.9898) * 43758.5, 1.0)) * wide * 0.82
			var place := Vector3(cos(a + b.age * 0.25) * ring, up * 0.85, sin(a + b.age * 0.25) * ring) * r
			if i < each / 5: place = place * 0.5 + (b.at - mid) * (0.75 - 0.2 * i) * (1.0 - smoothstep(0.4, 2.2, b.age))
			var size := lerpf(0.35, 1.15 + 0.35 * fposmod(a, 1.0), out) + 0.10 * b.age
			multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * size), mid + place))
			multimesh.set_instance_color(n, Color(fposmod(a * 0.37, 1.0), 0.0, 0.0, thick))
			n += 1
	multimesh.visible_instance_count = n
	_light_t -= dt
	if _light_t <= 0.0 and world != null:
		_light_t = 0.25
		var l := world.approx_light(banks[-1].middle())
		# (at night it's paler than what stands about, as smoke is, and has the moon's blue)
		var out := l.x / 15.0 * (0.45 + 0.55 * Game.daylight)
		var moon := Vector3.ONE.lerp(Vector3(0.76, 0.85, 1.0), (1.0 - Game.daylight) * (1.0 if out > l.y / 15.0 else 0.0))
		material_override.set_shader_parameter("light_level", moon * clampf(maxf(out, l.y / 15.0), 0.10, 1.0))

func _make() -> void:
	var m := QuadMesh.new()
	m.size = Vector2(1.4, 1.4)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = m
	multimesh.instance_count = MOST * PUFFS
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 800, 8000))

static var _shader: Shader
## a soft puff that turns to the eye: lumpy at its rim, lighter above, and gone right before the eye
static func material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
global uniform bool opengl_srgb;
uniform vec3 light_level = vec3(1.0);
varying float near;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	near = -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float turn = atan(p.y, p.x) + COLOR.r * 6.283;
	float rim = 0.80 + 0.10 * sin(turn * 3.0 + COLOR.r * 20.0) + 0.06 * sin(turn * 7.0 - COLOR.r * 31.0);
	float soft = 1.0 - smoothstep(0.10, rim, length(p));
	float grey = mix(0.70, 0.90, clamp(0.5 - p.y * 0.5, 0.0, 1.0)) - 0.10 * COLOR.r;
	vec3 v = vec3(grey, grey, grey * 0.97) * light_level;
	ALBEDO = opengl_srgb ? v : pow(max(v, vec3(0.0)), vec3(2.2));
	ALPHA = soft * soft * COLOR.a * 0.50 * smoothstep(0.7, 2.6, near);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _shader
	return m
