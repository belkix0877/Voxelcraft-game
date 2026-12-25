class_name SnowPrints
extends Node3D
## The snow remembers the night (docs/design/SEASONS.md). Whoever walks over snow leaves prints, each kind its own, and they
## last until it snows again, it thaws, or somebody digs there. You can follow a herd that drifted off, and in the morning you
## read what went round your house while you slept: every track leads to something that is really there. Nothing of this is
## saved. One draw call; the oldest prints go first.

const MOST := 4000
const COVER := 75.0            # seconds of steady snowfall that fill a print
const FAR := 60.0              # blocks: further off they can't be seen
const LOOK := 0.08             # seconds between two looks at who has moved
const LIFT := 0.014

## each foot, toes up, a dot is a sixteenth of a block
const FEET := {
	"boot": ["..###...", "..####..", "..####..", "..####..", "...##...", "........", "..###...", "..###..."],
	"shoe": ["...##...", "..####..", "..####..", "...###..", "...##...", "...##...", "...##...", "........"],
	"drag": ["..#.#...", "..###...", "..###...", "...##...", "...##...", "...#....", "...#....", "...#...."],
	"bone": [".#..#..#", ".#..#.#.", "..#.##..", "..####..", "...##...", "...#....", "...##...", "........"],
	"legs": ["#......#", ".#....#.", "........", "#......#", "........", ".#....#.", "#......#", "........"],
	"blot": ["..####..", ".######.", "########", "########", "########", "########", ".######.", "..####.."],
	"hoof": ["........", "..#..#..", ".##..##.", ".##..##.", ".##..##.", "..#..#..", "........", "........"],
	"moss": ["........", "..#.#...", "........", ".#.#.#..", "..###...", "..###...", "........", "........"],
	"paw": ["#..##..#", "#..##..#", "........", "##.##.##", ".######.", ".######.", "..####..", "...##..."],
	"slab": [".######.", ".######.", ".######.", "..####..", ".######.", ".######.", ".######.", "........"],
	"iron": ["...#....", "...##...", "..####..", "..####..", "...##...", "........", "..####..", "..#..#.."],
}
## who walks how: [the foot, blocks from one print to the next, how far beside the middle, how big]
const WALKS := {
	"you": ["boot", 0.80, 0.14, 1.0], "villager": ["shoe", 0.68, 0.12, 1.0], "zombie": ["drag", 0.72, 0.17, 1.1],
	"skeleton": ["bone", 0.85, 0.12, 0.95], "spider": ["legs", 0.62, 0.0, 2.0], "slime": ["blot", 0.9, 0.0, 1.5],
	"pig": ["hoof", 0.42, 0.17, 0.72], "sheep": ["hoof", 0.48, 0.16, 0.8], "cow": ["hoof", 0.58, 0.2, 1.1],
	"mossling": ["moss", 0.3, 0.1, 0.62], "thornback": ["paw", 0.8, 0.38, 1.5], "knight": ["iron", 0.85, 0.2, 1.25],
	"echo": ["boot", 0.80, 0.14, 1.0], "tyrant": ["slab", 1.3, 0.5, 2.0], "warden": ["slab", 1.3, 0.5, 2.0],
}

var world: VoxelWorld
var player: Player
var mobs: MobManager
var rnd := RandomNumberGenerator.new()
var fell := 0.0                # seconds of snowfall this world has seen since it was opened
var _spots: Array = []         # per print: [where, when (fell)] or null
var _cells := {}               # Vector3i -> the prints in that cell
var _next := 0
var _most := MOST
var _walkers := {}             # instance id -> [where its last print is, which foot]
var _t := 0.0
var _check := 0
var _live := 0
var _mm: MultiMesh
var _mat: ShaderMaterial
var _night: Array = []         # how much snow had fallen by each part of the night

const CODE := """shader_type spatial;
// a print darkens the snow it is in, whatever light that is in; its wall toward the sun is in shadow
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
global uniform bool opengl_srgb;
global uniform vec4 air_sun_dir;
uniform sampler2DArray feet : filter_nearest_mipmap, repeat_disable;
uniform float fell = 0.0;
uniform float day = 1.0;      // how bright it is: the blue in a print is the sky's
varying flat float afar;    // from further off a print is a few pixels of grey: it's drawn stronger there, or nobody could follow a trail
varying flat vec4 how;     // x which foot, y how fresh, zw toward the sun, in dots
void vertex() {
	float d = distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
	float fresh = clamp(1.0 - (fell - INSTANCE_CUSTOM.y) / COVER_, 0.0, 1.0) * (1.0 - smoothstep(FAR_ * 0.6, FAR_, d));
	if (fresh <= 0.0) VERTEX = vec3(0.0);
	afar = smoothstep(4.0, 22.0, d);
	vec2 s = vec2(dot(air_sun_dir.xyz, MODEL_MATRIX[0].xyz), dot(air_sun_dir.xyz, MODEL_MATRIX[2].xyz));
	how = vec4(INSTANCE_CUSTOM.x, fresh, (dot(s, s) > 0.0001 ? normalize(s) : vec2(0.0, 1.0)) / 8.0);
}
void fragment() {
	float deep = texture(feet, vec3(UV, how.x)).r;
	vec2 up = UV + how.zw;
	float wall = (up.x < 0.0 || up.x > 1.0 || up.y < 0.0 || up.y > 1.0) ? 1.0 : 1.0 - texture(feet, vec3(up, how.x)).r;
	vec3 c = vec3(0.09, 0.18, 0.36) * day;
	ALBEDO = opengl_srgb ? c : pow(c, vec3(2.2));
	ALPHA = min(deep * mix(1.0, 2.2, afar), 1.0) * how.y * mix(mix(0.36, 0.64, wall), 0.85, afar);
}
"""

func setup(w: VoxelWorld, p: Player) -> void:
	world = w
	player = p
	name = "SnowPrints"
	var pics: Array[Image] = []
	for f in FEET:
		var img := Image.create(8, 8, false, Image.FORMAT_R8)
		for y in 8:
			for x in 8:
				if FEET[f][y][x] == "#": img.set_pixel(x, y, Color.WHITE)
		img.generate_mipmaps()
		pics.append(img)
	var feet := Texture2DArray.new()
	feet.create_from_images(pics)
	var sh := Shader.new()
	sh.code = CODE.replace("COVER_", "%.1f" % COVER).replace("FAR_", "%.1f" % FAR)
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("feet", feet)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 0.5
	_most = Settings.scaled_count(MOST, Settings.particle_density())
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = plane
	_mm.instance_count = _most
	_mm.visible_instance_count = 0
	_spots.resize(_most)
	var n := MultiMeshInstance3D.new()
	n.multimesh = _mm
	n.material_override = _mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	add_child(n)

func _enter_tree() -> void:
	Events.on("block_changed", _on_block)

func _exit_tree() -> void:
	Events.off("block_changed", _on_block)

func clear() -> void:
	_spots.fill(null)
	_cells.clear()
	_walkers.clear()
	_next = 0
	_live = 0
	if _mm != null: _mm.visible_instance_count = 0

func count() -> int:
	return _live

# ── a print ──
func _under(at: Vector3) -> int:
	return world.get_block(floori(at.x), floori(at.y - 0.2), floori(at.z))

## a foot of this kind comes down at `at` (feet), on the way `way`; false if there's no snow that would take it
func lay(type: String, at: Vector3, way: Vector3, left: bool, big := 1.0, when := -1.0) -> bool:
	var how: Array = WALKS[type]
	var size: float = float(how[3]) * big
	var f := Vector3(way.x, 0.0, way.z).normalized()
	if f == Vector3.ZERO: return false
	var side := Vector3(-f.z, 0.0, f.x)
	at += side * float(how[2]) * big * (-1.0 if left else 1.0)
	var cell := Vector3i(floori(at.x), floori(at.y + 0.05), floori(at.z))
	if not snow_on(at): return false
	# none that hangs over an edge or runs into a wall
	for end in [f, -f, side, -side]:
		var q: Vector3 = at + end * 0.17 * size
		if floori(q.x) == cell.x and floori(q.z) == cell.z: continue
		var under := _under(q)
		if Blocks.solid[under] == 0 or under == Blocks.ICE or Blocks.solid[world.get_block(floori(q.x), cell.y, floori(q.z))] == 1: return false
	var i := _next
	_next = (_next + 1) % _most
	_forget(i)
	var laid := fell if when < 0.0 else when
	_spots[i] = [at, laid]
	_live += 1
	var here: Array = _cells.get_or_add(cell, [])
	here.append(i)
	_mm.set_instance_transform(i, Transform3D(Basis(side * size * (-1.0 if left else 1.0), Vector3.UP, -f * size), at + Vector3(0, LIFT, 0)))
	_mm.set_instance_custom_data(i, Color(FEET.keys().find(how[0]), laid, 0.0, 0.0))
	_mm.visible_instance_count = maxi(_mm.visible_instance_count, i + 1)
	return true

func snow_on(at: Vector3) -> bool:
	return YearSigns.ground(world, at, _under(at)) == "snow"

func _forget(i: int) -> void:
	if _spots[i] == null: return
	var at: Vector3 = _spots[i][0]
	_spots[i] = null
	_live -= 1
	var cell := Vector3i(floori(at.x), floori(at.y + 0.05), floori(at.z))
	if _cells.has(cell):
		_cells[cell].erase(i)
		if _cells[cell].is_empty(): _cells.erase(cell)
	_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), at))

func _on_block(d: Dictionary) -> void:
	if _live == 0: return
	for cell in [d.pos, d.pos + Vector3i.UP]:
		for i in _cells.get(cell, []).duplicate(): _forget(i)

# ── who walks ──
func update(dt: float) -> void:
	if Seasons.current == null or not Seasons.current.over or player == null:
		if _live > 0: clear()
		return
	var p := player.position
	_snow(dt, Game.rain)
	if _live > 0:
		_mat.set_shader_parameter("fell", fell)
		_mat.set_shader_parameter("day", lerpf(0.12, 1.0, Game.daylight))
	_t += dt
	if _t < LOOK: return
	_t = 0.0
	if player.on_ground and not player.flying: _walk(player.get_instance_id(), "you", p, 1.0, 1.35 if player.sprinting else 1.0)
	else: _walkers.erase(player.get_instance_id())
	if mobs != null:
		for m: Mob in mobs.mobs:
			if not WALKS.has(m.type) or not m.alive(): continue
			if m.body.on_ground and not m.body.in_liquid: _walk(m.get_instance_id(), m.type, m.body.pos, _size(m), 1.0)
			elif m.type != "slime": _walkers.erase(m.get_instance_id())
		if _walkers.size() > mobs.mobs.size() + 24: _walkers.clear()
	# what has thawed is gone, and so is what the snow has filled
	for k in (60 if _live > 0 else 0):
		_check = (_check + 1) % _mm.visible_instance_count
		var s = _spots[_check]
		if s != null and (fell - float(s[1]) > COVER or (world.is_ready_at(floori(s[0].x), floori(s[0].z)) and not snow_on(s[0]))): _forget(_check)

func _snow(dt: float, rain: float) -> void:
	if rain > 0.2 and Seasons.current.freezing(player.position.x, player.position.y, player.position.z): fell += dt * rain

static func _size(m: Mob) -> float:
	return m.body.half_w / 0.45 if m.type == "slime" else m.small

func _walk(id: int, type: String, at: Vector3, big: float, far: float) -> void:
	var was: Array = _walkers.get(id, [])
	if was.is_empty() or absf(was[0].y - at.y) > 1.3 or was[0].distance_squared_to(at) > 16.0:
		_walkers[id] = [at, false]
		return
	var way := Vector3(at.x - was[0].x, 0.0, at.z - was[0].z)
	var step: float = float(WALKS[type][1]) * maxf(big, 0.4) * far
	var n := int(way.length() / step)
	if n == 0: return
	if type == "slime": n = 1          # (it comes down once, however far it leapt)
	var one := way.normalized() * step
	for k in range(1, n + 1):
		var q := Vector3(was[0].x, at.y, was[0].z) + one * k if type != "slime" else at
		was[1] = not was[1]
		lay(type, q, way, was[1], big)
	was[0] = Vector3(was[0].x, at.y, was[0].z) + one * n if type != "slime" else at

# ── the night you slept through ──
const ROUND := 2               # so many go right round where you sleep
const PASS := 3                # and so many more come by
const HERD := 6
const PACE := 0.5

## the weather goes on while you sleep (world/weather.gd)
func asleep(dt: float, rain: float) -> void:
	if Seasons.current == null or player == null: return
	_snow(dt, rain)
	_night.append(fell)

## morning: those who are about have walked here in the dark. They stand where they stood, so their tracks end at them
func morning() -> void:
	var hours := _night
	_night = []
	_walkers.clear()
	if mobs == null or hours.is_empty() or Seasons.current == null or not Seasons.current.over: return
	var bed := player.position
	var near := mobs.mobs.filter(func(m: Mob) -> bool: return m.alive() and WALKS.has(m.type) and m.type != "villager" and m.body.on_ground \
		and m.body.pos.distance_to(bed) < 90.0 and snow_on(m.body.pos))
	near.sort_custom(func(a: Mob, b: Mob) -> bool: return a.body.pos.distance_squared_to(bed) < b.body.pos.distance_squared_to(bed))
	var ways := _ways(bed)
	var foes := 0
	var herd := 0
	for m: Mob in near:
		var at := m.body.pos
		var way: Array[Vector3] = [at]
		var out := Vector3(at.x - bed.x, 0.0, at.z - bed.z)
		if m.hostile:
			foes += 1
			if foes <= ROUND:
				_follow(way, ways)
				var a := atan2(way[-1].z - bed.z, way[-1].x - bed.x)
				var turn := (1.0 if rnd.randf() < 0.5 else -1.0) * TAU / 10.0
				var r := rnd.randf_range(6.0, 9.0)
				for k in rnd.randi_range(6, 11): _go(way, bed + Vector3(cos(a + turn * k), 0.0, sin(a + turn * k)) * r * rnd.randf_range(0.85, 1.2), 24)
				a = rnd.randf() * TAU
				_go(way, bed + Vector3(cos(a), 0.0, sin(a)) * 45.0, 90)
			elif foes <= ROUND + PASS:
				_go(way, at + Vector3(rnd.randf_range(-30, 30), 0.0, rnd.randf_range(-30, 30)), 80)
		else:
			herd += 1
			if herd > HERD: continue
			# from somewhere near the house to wherever it has drifted
			if not _follow(way, ways): _go(way, bed + out.normalized().rotated(Vector3.UP, rnd.randf_range(-0.5, 0.5)) * minf(12.0, out.length() * 0.5), 200)
		way.reverse()
		var when: float = hours[rnd.randi() % hours.size()]
		var how: Array = WALKS[m.type]
		var big: float = _size(m)
		var gone := 0.0
		var left := false
		for k in way.size() - 1:
			var d := way[k + 1] - way[k]
			gone += Vector2(d.x, d.z).length()
			if gone < float(how[1]) * big: continue
			gone = 0.0
			left = not left
			lay(m.type, way[k + 1], d, left, big, when)

const WIDE := 46               # blocks round the house that the ways are looked for in
const YARD := 7.5              # and how near to it they lead
const BY := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

## the way to the house from everywhere about it that one can walk from: a column -> [the height one stands at, the next column]
func _ways(bed: Vector3) -> Dictionary:
	var found := {}
	var todo: Array[Vector2i] = []
	for k in 16:
		var x := floori(bed.x + cos(k * TAU / 16.0) * YARD)
		var z := floori(bed.z + sin(k * TAU / 16.0) * YARD)
		var y := Spawner.ground_y(world, x, z) + 1
		var c := Vector2i(x, z)
		if y < 1 or absf(y - bed.y) > 6.0 or found.has(c) or not snow_on(Vector3(x + 0.5, y, z + 0.5)): continue
		found[c] = [y, c]
		todo.append(c)
	var i := 0
	var middle := Vector2i(floori(bed.x), floori(bed.z))
	while i < todo.size():
		var c := todo[i]
		i += 1
		var here := Vector3(c.x + 0.5, found[c][0], c.y + 0.5)
		for by: Vector2i in BY:
			var to := c + by
			if found.has(to) or absi(to.x - middle.x) > WIDE or absi(to.y - middle.y) > WIDE: continue
			if by.x != 0 and by.y != 0 and not (found.has(c + Vector2i(by.x, 0)) and found.has(c + Vector2i(0, by.y))): continue
			var q := _stand(here, Vector3(by.x, 0.0, by.y))
			if q == Vector3.INF: continue
			found[to] = [int(q.y), c]
			todo.append(to)
	return found

## walks on from the end of `way` to the house; false if no way leads there
func _follow(way: Array[Vector3], ways: Dictionary) -> bool:
	var c := Vector2i(floori(way[-1].x), floori(way[-1].z))
	if not ways.has(c): return false
	var cells: Array[Vector3] = [way[-1]]
	while ways[c][1] != c:
		c = ways[c][1]
		cells.append(Vector3(c.x + 0.5, ways[c][0], c.y + 0.5))
	# nobody walks from square to square: the corners are rounded off
	for k in 3:
		for i in range(1, cells.size() - 1):
			var a := (cells[i - 1] + cells[i + 1] + cells[i] * 2.0) / 4.0
			if cells[i - 1].y == cells[i].y and cells[i + 1].y == cells[i].y: cells[i] = a
	for i in range(1, cells.size()):
		var a := cells[i - 1]
		var b := cells[i]
		way.append(Vector3((a.x + b.x) / 2.0, b.y if Vector2i(floori((a.x + b.x) / 2.0), floori((a.z + b.z) / 2.0)) == Vector2i(floori(b.x), floori(b.z)) else a.y, (a.z + b.z) / 2.0))
		way.append(b)
	return true

## goes on from the end of `way` towards a place, over ground one can walk on, for so many paces at most
func _go(way: Array[Vector3], to: Vector3, most: int) -> void:
	var lean := 0.0
	var sway := rnd.randf() * TAU
	for i in most:
		var at := way[-1]
		var d := Vector2(to.x - at.x, to.z - at.z)
		if d.length() < 1.0: return
		var a := d.angle() + sin(i * 0.17 + sway) * 0.35
		var found := false
		for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.2, -2.2]:
			var b: float = a + (turn if lean >= 0.0 else -turn)
			var q := _stand(at, Vector3(cos(b), 0.0, sin(b)) * PACE)
			if q == Vector3.INF: continue
			if turn != 0.0: lean = b - a
			way.append(q)
			found = true
			break
		if not found: return

func _stand(at: Vector3, by: Vector3) -> Vector3:
	var q := at + by
	var x := floori(q.x)
	var z := floori(q.z)
	if not world.is_ready_at(x, z): return Vector3.INF
	for up in [0, 1, -1]:
		var y := floori(at.y + 0.1) + int(up)
		var under := world.get_block(x, y - 1, z)
		if Blocks.solid[under] == 0 or Items.is_leaves(under): continue
		if Blocks.solid[world.get_block(x, y, z)] == 1 or Blocks.solid[world.get_block(x, y + 1, z)] == 1 or Blocks.model[world.get_block(x, y, z)] == Blocks.M_LIQUID: continue
		var side := Vector3(-by.z, 0.0, by.x).normalized() * 0.3
		if Blocks.solid[world.get_block(floori(q.x + side.x), y, floori(q.z + side.z))] == 1 and up == 0: continue
		return Vector3(q.x, y, q.z)
	return Vector3.INF
