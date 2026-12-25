class_name YearSigns
extends Node3D
## How the year sounds and moves (docs/design/SEASONS.md): snow that crunches underfoot, breath in the cold, leaves that come
## down while the crowns turn, snow a bough lets go of, and who still sings. Nothing here changes a rule or is saved: it only
## tells what the calendar (world/seasons.gd) knows, where you can see and hear it.

const DEEP := 0.5              # this much snow crunches
const OPEN := 14               # sky light: what sees this much of the sky has snow on it (as the shaders draw it)

var world: VoxelWorld
var player: Player
var mobs: MobManager:
	set(v):
		mobs = v
		if prints != null: prints.mobs = v
var prints: SnowPrints         # who has walked over the snow (world/snow_prints.gd)
var wind := 0.3                # world/storm.gd's
var rnd := RandomNumberGenerator.new()

# ── the ground ──
## the sound of the ground at `at` (feet): what the block is made of, or snow where the season has laid some on it
static func ground(world_: VoxelWorld, at: Vector3, under: int) -> String:
	var own := String(Blocks.sounds[under])
	if own == "snow" or own == "glass" or under == Blocks.AIR or Blocks.solid[under] == 0:
		return own      # (ice is swept bare by the wind)
	return "snow" if lies(world_, at) else own

## there is snow to tread on here: enough of it, and nothing overhead that would have kept it off
static func lies(world_: VoxelWorld, at: Vector3) -> bool:
	var s := Seasons.current
	if s == null or not s.over or s.snow_at(at.x, at.y, at.z) <= DEEP:
		return false
	return MobLight.sky(world_, floori(at.x), floori(at.y + 0.3), floori(at.z)) >= OPEN

# ── who sings, and how still it is ──
## {still, birds, crickets}: how far snow swallows the sounds of the open land (0 .. 1), and how much is left of either
## choir. Birds sing most as the year warms up and few stay for the winter; crickets need a mild night
static func voices(at: Vector3) -> Dictionary:
	var s := Seasons.current
	if s == null or not s.over:
		return {"still": 0.0, "birds": 1.0, "crickets": 1.0}
	var w := s.warmth_now(at.x, at.y, at.z)
	var mating := (1.0 - s.waning()) * smoothstep(-0.35, 0.0, w) * smoothstep(0.7, 0.3, w)
	return {"still": s.snow_at(at.x, at.y, at.z), "birds": lerpf(0.12, 1.0, smoothstep(-0.55, -0.1, w)) * (1.0 + 0.8 * mating),
		"crickets": smoothstep(-0.3, 0.15, w)}

# ── breath ──
const PUFFS := 48
const NEAR := 15.0             # blocks: whose breath is seen
const WARM := 10.0             # block light at your face that means a fire: no breath beside one
## kind -> [seconds between breaths, how big]; what is dead, cold-blooded or made of slime has none
const BREATHES := {"pig": [2.6, 0.8], "cow": [3.4, 1.25], "sheep": [2.8, 0.85], "mossling": [2.0, 0.45], "villager": [3.3, 0.9],
	"thornback": [3.0, 1.7], "tyrant": [2.8, 3.0]}

## [where, which way, seconds old, how long it lasts, how big, how bright]
var _puffs := []
var _breath: MultiMeshInstance3D
var _clock := 0.0
var _in := 0.0                 # seconds until your next breath
var _out := 0                  # puffs of this breath still to come
var _more := 0.0

## cold enough at this place, now, to see your breath: frost, or nearly so on a night or an early morning
static func frosty(world_: VoxelWorld, at: Vector3) -> bool:
	var s := Seasons.current
	if s == null or not s.over: return false
	if s.warmth_now(at.x, at.y, at.z) - 0.18 * (1.0 - Game.daylight) > Seasons.FREEZES: return false
	var l := world_.approx_light(at)
	return l.x > 0.0 and l.y < WARM         # (deep down it is as warm in winter as in summer)

func _puff(at: Vector3, way: Vector3, big: float, thin := 1.0) -> void:
	if _puffs.size() >= PUFFS: return
	var l := world.approx_light(at)
	var bright := maxf(l.x / 15.0 * lerpf(0.42, 1.0, Game.daylight), l.y / 15.0 * 0.9)      # (it catches what light there is, the moon's too)
	_puffs.append([at, way, 0.0, rnd.randf_range(1.0, 1.5), big * rnd.randf_range(0.85, 1.15), bright, thin])

## where a creature's mouth is, wherever it holds its head: the middle of what is foremost on the head of its model
static var _mouths := {}       # model -> [the head's bone, the mouth as seen from it]
static func mouth_of(model: MobModel) -> Array:
	var name_ := MobModel.source_model(model.model_name)
	if not _mouths.has(name_):
		var i := model.part_index("head")
		var at := Vector3.ZERO
		if i >= 0:
			var pos: Array = MobModel.characters().geo[name_][i].geo.pos
			var front := -INF
			for k in range(2, pos.size(), 3): front = maxf(front, float(pos[k]))
			var n := 0
			for k in range(0, pos.size(), 3):
				if float(pos[k + 2]) > front - 0.03:
					at += Vector3(float(pos[k]), float(pos[k + 1]), float(pos[k + 2]))
					n += 1
			at /= n
		_mouths[name_] = [i, at]
	return _mouths[name_]

static func _mouth(m: Mob) -> Vector3:
	var how := mouth_of(m.model)
	if int(how[0]) < 0: return m.body.pos + Vector3(0, m.head_y, 0)
	var skel: Skeleton3D = m.model.skel
	return skel.global_transform * (skel.get_bone_global_pose(int(how[0])) * (how[1] as Vector3))

func _breathe(dt: float) -> void:
	_clock += dt
	if player.head_in_water: _out = 0
	_in -= dt * (2.2 if player.sprinting else 1.0)
	if _in <= 0.0:
		_in = rnd.randf_range(3.2, 3.9)
		if not player.head_in_water and frosty(world, player.eye_position()): _out = 4
	if _out > 0:
		_more -= dt
		if _more <= 0.0:
			_more = 0.09
			_out -= 1
			var f := player.look_dir()
			_puff(player.eye_position() + f * 0.42 + Vector3(0, -0.20, 0), player.vel + f * 0.75 + Vector3(0, 0.12, 0), 0.34, 0.8)
	if mobs == null: return
	for m in mobs.mobs:
		var how = BREATHES.get(m.type)
		if how == null or not m.alive() or m.body.in_liquid or not mobs.is_near(m, NEAR): continue
		# each at its own time, without having to remember it
		# (a young one breathes quicker and smaller, one that dozes slower)
		var small: float = m.small
		var pace: float = float(how[0]) * lerpf(0.6, 1.0, small) * (1.7 if m is Mossling and m.pose_doze > 0.0 else 1.0)
		var beat := fposmod(_clock + float(m.get_instance_id() % 997) * 0.37, pace)
		for k in 3:
			if beat >= k * 0.12 and beat < k * 0.12 + dt:
				var f := Vector3(sin(m.yaw), 0, cos(m.yaw))
				var mouth := _mouth(m) + f * 0.08
				if k > 0 or frosty(world, mouth): _puff(mouth, m.body.vel + f * 0.6 + Vector3(0, 0.1, 0), 0.42 * float(how[1]) * small)

# ── leaves, and snow off the boughs ──
const LEAVES := 240
const REACH := 17.0            # blocks round you where they come loose
const DROP := 14               # how far above the ground a crown is looked for
const LOOKS := 150.0           # columns looked at in a second
const REST := Vector2(3.0, 8.0)     # seconds a leaf lies on the ground
const BOUGH := Vector2(14.0, 40.0)  # seconds from one bough that lets go of its snow to the next

## [where, how fast, seconds since, colour, its own turn 0 .. TAU, seconds it still lies (-1 in the air), size, brightness]
var _leaves := []
var _fall: MultiMeshInstance3D
var _look := 0.0
var _due := 0.0                # leaves the wind may take now
var _bough := 20.0
var _noise: Image

## where the lowest leaves over this column hang: [the block below them, the leaf's id], or [] if none do
func _crown(x: int, z: int) -> Array:
	var g := MobLight.height_at(world, x, z)
	if g > 900: return []
	for y in range(g + 2, g + DROP):
		var id := world.get_block(x, y, z)
		if Items.is_leaves(id): return [y - 1, id]
	return []

## the crown's own colour, as the shaders have it (terrain_common.gdshaderinc, cutout_year): every tree turns in its own time,
## birches to gold, oaks to anything from gold to deep red. Its alpha: how far it has turned
func colour(at: Vector3, birch: bool, l: Vector2) -> Color:
	var m := Color(0.5, 0.5, 0.5)
	if _noise != null:
		var p := Vector2(at.x + at.y * 0.3, at.z + at.y * 0.3) / 230.0
		var n := _noise.get_width()
		m = _noise.get_pixel(int(fposmod(p.x, 1.0) * n) % n, int(fposmod(p.y, 1.0) * n) % n)
	var own := clampf((m.r - 0.5) * 2.4 + 0.5, 0.0, 1.0)
	var hue := clampf((m.g - 0.5) * 2.6 + 0.5, 0.0, 1.0) * (0.3 if birch else 1.0)
	var c := Color(0.76, 0.50, 0.12).lerp(Color(0.74, 0.29, 0.09), smoothstep(0.0, 0.55, hue))
	c = c.lerp(Color(0.56, 0.13, 0.08), smoothstep(0.5, 1.0, hue)).lerp(Color(0.38, 0.23, 0.12), l.y * 0.7)
	c.a = smoothstep(own * 0.45, own * 0.45 + 0.5, l.x)
	return c

func _loosen(dt: float) -> void:
	var gust := Breeze.strength(wind)
	_due = minf(_due + dt * 22.0 * gust, 8.0)
	_bough -= dt
	_look += dt * LOOKS
	while _look >= 1.0:
		_look -= 1.0
		var a := rnd.randf() * TAU
		var r := sqrt(rnd.randf()) * REACH
		var x := floori(player.position.x + cos(a) * r)
		var z := floori(player.position.z + sin(a) * r)
		var up := _crown(x, z)
		if up.is_empty(): continue
		var at := Vector3(x + rnd.randf(), float(up[0]) + 0.95, z + rnd.randf())
		if _bough <= 0.0 and at.distance_to(player.position) > 3.0 and Seasons.current.snow_at(x, at.y, z) > 0.8 and rnd.randf() < 0.3:
			_bough = rnd.randf_range(BOUGH.x, BOUGH.y)
			_let_go(at)
			continue
		if _due < 1.0 or not (up[1] == Blocks.LEAVES or up[1] == Blocks.BIRCH_LEAVES): continue
		var l := Seasons.current.leaves(at.x, at.y, at.z)
		if l.x < 0.05 or l.y > 0.98: continue
		var c := colour(at, up[1] == Blocks.BIRCH_LEAVES, l)
		if rnd.randf() > c.a * (1.0 - 0.8 * l.y): continue
		_due -= 1.0
		_add(at, Vector3.ZERO, c, rnd.randf_range(0.12, 0.19))

func _add(at: Vector3, v: Vector3, c: Color, size: float) -> void:
	if _leaves.size() >= Settings.scaled_count(LEAVES, Settings.particle_density()): return
	_leaves.append([at, v, 0.0, c, rnd.randf() * TAU, -1.0, size, MobLight.sky(world, floori(at.x), floori(at.y), floori(at.z)) / 15.0])

const SNOW := Color(0.93, 0.96, 1.0, 0.0)          # (alpha 0: it falls like a clod, not like a leaf)
## a bough lets go of its snow: a handful of it comes down at once, with a soft thump
func _let_go(at: Vector3) -> void:
	for i in 14:
		_add(at + Vector3(rnd.randf_range(-0.5, 0.5), rnd.randf_range(-0.3, 0.1), rnd.randf_range(-0.5, 0.5)),
			Vector3(rnd.randf_range(-0.3, 0.3), rnd.randf_range(-1.0, 0.0), rnd.randf_range(-0.3, 0.3)), SNOW, rnd.randf_range(0.07, 0.2))
	Events.emit_event("sfx", {"name": "step", "mat": "snow", "pos": at - Vector3(0, 1.5, 0), "vol": 0.7, "pitch": 0.6})

func _drift(dt: float) -> void:
	var gust := Breeze.strength(wind)
	var i := 0
	while i < _leaves.size():
		var f: Array = _leaves[i]
		f[2] += dt
		var p: Vector3 = f[0]
		if f[5] >= 0.0:
			f[5] -= dt
			if f[5] <= 0.0 or p.distance_squared_to(player.position) > 500.0:
				_leaves[i] = _leaves[-1]
				_leaves.pop_back()
				continue
		else:
			var v: Vector3 = f[1]
			if (f[3] as Color).a > 0.0:
				# it swings from side to side and falls fastest in between, as a leaf does
				var s: float = f[2] * 2.3 + f[4]
				v = Vector3(Breeze.WAY.x * gust * 0.55 + cos(f[4]) * cos(s) * 1.0, -0.75 - 0.5 * absf(cos(s)), Breeze.WAY.y * gust * 0.55 + sin(f[4]) * cos(s) * 1.0)
			else:
				v.y -= 9.0 * dt
			f[1] = v
			var to := p + v * dt
			if floori(to.y) != floori(p.y) or floori(to.x) != floori(p.x) or floori(to.z) != floori(p.z):
				var id := world.get_block(floori(to.x), floori(to.y), floori(to.z))
				if Blocks.solid[id] == 1 or Blocks.model[id] == Blocks.M_LIQUID:
					var side := world.get_block(floori(to.x), floori(p.y), floori(to.z))
					if floori(to.y) == floori(p.y) or Blocks.solid[side] == 1: to = Vector3(p.x, to.y, p.z)     # along a wall
					if floori(to.y) != floori(p.y):
						to.y = floorf(p.y) + (0.02 if Blocks.model[id] != Blocks.M_LIQUID else -0.10) + f[4] * 0.002
						f[5] = rnd.randf_range(REST.x, REST.y) if (f[3] as Color).a > 0.0 else 1.2
			f[0] = to
			if f[2] > 14.0: f[5] = 0.0
		i += 1

# ── drawing: one draw call each, and none while there's nothing to see ──
static func _many(most: int, code: String) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = most
	mm.visible_instance_count = 0
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	return n

const LEAF_CODE := """shader_type spatial;
// a fallen or falling leaf: a square with two corners off, four dots wide; snow keeps all of its corners (alpha 0)
render_mode unshaded, cull_disabled, shadows_disabled;
global uniform bool opengl_srgb;
void fragment() {
	vec2 c = floor(UV * 4.0);
	if (COLOR.a > 0.5 && (c.x == c.y) && (c.x == 0.0 || c.x == 3.0)) discard;
	vec3 l = COLOR.rgb * ((COLOR.a > 0.5 && c.x + c.y == 3.0) ? 0.72 : 1.0);
	ALBEDO = opengl_srgb ? l : pow(l, vec3(2.2));
}
"""
const BREATH_CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
global uniform bool opengl_srgb;
varying float near;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	near = smoothstep(0.25, 0.7, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = opengl_srgb ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	ALPHA = COLOR.a * near * (1.0 - smoothstep(0.0, 1.0, d));
}
"""

func _draw_all() -> void:
	var mm := _breath.multimesh
	for i in _puffs.size():
		var p: Array = _puffs[i]
		var age: float = p[2] / p[3]
		var s: float = p[4] * (0.35 + 0.9 * sqrt(age))
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), p[0]))
		var b: float = p[5]
		mm.set_instance_color(i, Color(0.90 * b, 0.94 * b, b, 0.62 * p[6] * smoothstep(0.0, 0.12, age) * (1.0 - age)))
	mm.visible_instance_count = _puffs.size()
	mm = _fall.multimesh
	var day := lerpf(0.22, 1.0, Game.daylight)
	for i in _leaves.size():
		var f: Array = _leaves[i]
		var snow: bool = (f[3] as Color).a == 0.0
		var turn: float = f[4] + f[2] * 1.1 if f[5] < 0.0 else f[4]
		var b := Basis(Vector3.UP, turn)
		if f[5] < 0.0:
			var s: float = f[2] * 2.3 + f[4]
			b = b * Basis(Vector3.RIGHT, -PI / 2 + (f[2] * 7.0 if snow else sin(s) * 0.9)) * Basis(Vector3.UP, 0.3 * cos(s * 1.7))
		else:
			b = b * Basis(Vector3.RIGHT, -PI / 2)
		var size: float = f[6] * (1.0 if f[5] < 0.0 else smoothstep(0.0, 0.8, f[5]))
		mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * maxf(size, 0.001)), f[0]))
		var l: float = day * lerpf(0.35, 1.0, f[7])
		mm.set_instance_color(i, Color(f[3].r * l, f[3].g * l, f[3].b * l, 0.0 if snow else 1.0))
	mm.visible_instance_count = _leaves.size()

# ── ──
func setup(w: VoxelWorld, p: Player) -> void:
	world = w
	player = p
	name = "YearSigns"
	_breath = _many(PUFFS, BREATH_CODE)
	_fall = _many(LEAVES, LEAF_CODE)
	add_child(_breath)
	add_child(_fall)
	prints = SnowPrints.new()
	add_child(prints)
	prints.setup(w, p)
	var t := load("res://assets/look/clouds.png") as Texture2D       # (what the shaders ask: read once, while the world loads)
	_noise = t.get_image() if t != null else null
	if _noise != null: _noise.resize(maxi(8, _noise.get_width() / 8), maxi(8, _noise.get_height() / 8), Image.INTERPOLATE_TRILINEAR)

func clear() -> void:
	_puffs.clear()
	_leaves.clear()
	prints.clear()
	_draw_all()

func update(dt: float, wind_: float) -> void:
	wind = wind_
	prints.update(dt)
	if Seasons.current == null or not Seasons.current.over or player == null:
		if not _puffs.is_empty() or not _leaves.is_empty(): clear()
		return
	_breathe(dt)
	_loosen(dt)
	var i := 0
	while i < _puffs.size():
		var p: Array = _puffs[i]
		p[2] += dt
		if p[2] >= p[3]:
			_puffs[i] = _puffs[-1]
			_puffs.pop_back()
			continue
		p[1] = (p[1] as Vector3).lerp(Vector3(Breeze.WAY.x * wind * 0.8, 0.16, Breeze.WAY.y * wind * 0.8), minf(1.0, dt * 2.6))
		p[0] += p[1] * dt
		i += 1
	_drift(dt)
	if not _puffs.is_empty() or not _leaves.is_empty() or _breath.multimesh.visible_instance_count > 0 or _fall.multimesh.visible_instance_count > 0:
		_draw_all()
