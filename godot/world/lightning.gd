class_name Lightning
extends Node3D
## Lightning that goes somewhere: it finds the tallest thing about, and what it hits it hits (a tree goes up in flames, a
## roof may catch, whoever stands beside it is burnt). world/weather.gd says when.

const NEAR := 12.0                      # never closer to you than this by choice; it may still take you if you're what's tallest
const FAR := 110.0
const LOOKS := 7                        # places it feels out before it comes down
const HURTS := 2.6                      # blocks round the strike
const TALL := 150.0                     # where it leaves the cloud

var world: VoxelWorld
var player: Player
var fire: Wildfire
var others: Array = []                  # friends in this world: it may come down near them too
var _bolt: MeshInstance3D
var _left := 0.0

func setup(w: VoxelWorld, p: Player, f: Wildfire) -> void:
	world = w
	player = p
	fire = f
	_bolt = MeshInstance3D.new()
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	_bolt.material_override = m
	_bolt.visible = false
	add_child(_bolt)

## the block it would strike in this column (the first thing that isn't air or a plant), or y -1 where the land isn't loaded
static func top(w: VoxelWorld, x: int, z: int) -> Vector3i:
	var y := MobLight.height_at(w, x, z)
	if y >= 999: return Vector3i(x, -1, z)
	for up in range(mini(y + 16, Blocks.CH - 1), y, -1):          # (leaves don't count towards a column's height)
		if Blocks.solid[w.get_block(x, up, z)] == 1: return Vector3i(x, up, z)
	return Vector3i(x, y, z)

## where the next one comes down: the tallest of a few places, some way off; y -1 when none is loaded
func choose() -> Vector3i:
	var a := randf() * TAU
	var r := lerpf(NEAR, FAR, sqrt(randf()))
	var who: Player = ([player] + others).pick_random()
	var best := Vector3i(0, -1, 0)
	for i in LOOKS:
		var p := top(world, floori(who.position.x + cos(a) * r + randf_range(-9, 9)), floori(who.position.z + sin(a) * r + randf_range(-9, 9)))
		if p.y > best.y: best = p
	# you are what sticks out, when you stand on open ground above everything there
	if best.y >= 0 and r < NEAR * 2.0 and who.position.y > best.y + 3.0 and not Cover.covered(world, who.position) and randf() < 0.25:
		return Vector3i((who.position + Vector3(0, -0.5, 0)).floor())
	return best

## a tree some way off, for the lightning that runs ahead of the rain; y -1 when it finds none. Never a roof, and never close
## enough to one that the first flames reach it
const DRY_NEAR := 32.0
const ROOFLESS := 6
func choose_tree() -> Vector3i:
	for i in LOOKS * 2:
		var a := randf() * TAU
		var r := lerpf(DRY_NEAR, FAR, sqrt(randf()))
		var p := top(world, floori(player.position.x + cos(a) * r), floori(player.position.z + sin(a) * r))
		if p.y >= 0 and Wildfire.burns(world.get_block(p.x, p.y, p.z)) == "leaf" and _roofless(p): return p
	return Vector3i(0, -1, 0)

func _roofless(p: Vector3i) -> bool:
	for z in range(-ROOFLESS, ROOFLESS + 1, 2):
		for x in range(-ROOFLESS, ROOFLESS + 1, 2):
			var t := top(world, p.x + x, p.z + z)
			if t.y >= 0 and Wildfire.burns(world.get_block(t.x, t.y, t.z)) == "plank": return false
	return true

## it strikes; returns how far away, in blocks
func strike(at: Vector3i) -> float:
	var p := Vector3(at) + Vector3(0.5, 1.0, 0.5)
	_show(p)
	fire.touch(at)
	if fire.scars != null: fire.scars.struck(at)
	var chest := player.position + Vector3(0, 0.9, 0)
	if chest.distance_to(p) < HURTS and not Cover.covered(world, player.position):
		Events.emit_event("player_damage", {"amount": 7.0, "cause": "Lightning found you.", "from": p, "fire": 3.0})
	Events.emit_event("lightning_struck", {"pos": p, "radius": HURTS})
	return chest.distance_to(p)

func update(dt: float) -> void:
	if _left <= 0.0: return
	_left -= dt
	# it flickers: two or three strokes down the same way
	_bolt.visible = _left > 0.0 and (_left > 0.26 or (_left < 0.20 and _left > 0.12) or _left < 0.05)

func _show(p: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var eye := player.eye_position()
	var from := p + Vector3(rng.randf_range(-22, 22), TALL - p.y, rng.randf_range(-22, 22))
	var way := path(from, p, 26, 4.5, rng)
	_ribbon(verts, cols, way, eye, 0.30, 1.0)
	for i in 5:
		var k := rng.randi_range(4, 20)
		var out := Vector3(rng.randf_range(-26, 26), rng.randf_range(-34, -12), rng.randf_range(-26, 26))
		_ribbon(verts, cols, path(way[k], way[k] + out, 9, 3.0, rng), eye, 0.13, 0.55)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_bolt.mesh = m
	_bolt.visible = true
	_left = 0.34

## a jagged way from a to b, in n steps, both ends kept
static func path(a: Vector3, b: Vector3, n: int, wild: float, rng: RandomNumberGenerator) -> PackedVector3Array:
	var out := PackedVector3Array([a])
	var off := Vector3.ZERO
	for i in range(1, n):
		off = off * 0.75 + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.4), rng.randf_range(-1, 1)) * wild * 0.55
		out.append(a.lerp(b, float(i) / n) + off * smoothstep(0.0, 0.25, 1.0 - float(i) / n))
	out.append(b)
	return out

## a strip along the way that faces the eye: a white core in a wide blue glow, never thinner than you could see
static func _ribbon(verts: PackedVector3Array, cols: PackedColorArray, way: PackedVector3Array, eye: Vector3, wide: float, bright: float) -> void:
	for pass_i in 2:
		for i in way.size() - 1:
			var a := way[i]
			var b := way[i + 1]
			var w := maxf(wide, eye.distance_to((a + b) * 0.5) * 0.0022 * (wide / 0.30)) * (7.0 if pass_i == 0 else 1.0)
			var side := (b - a).cross(eye - a).normalized() * w * 0.5
			var c := Color(0.35, 0.45, 1.0, 0.16 * bright) if pass_i == 0 else Color(0.95, 0.97, 1.0, bright)
			var none := Color(c.r, c.g, c.b, 0.0)
			for s: float in [-1.0, 1.0]:
				verts.append_array([a, b, b + side * s, a, b + side * s, a + side * s])
				cols.append_array([c, c, none if pass_i == 0 else c, c, none if pass_i == 0 else c, none if pass_i == 0 else c])
