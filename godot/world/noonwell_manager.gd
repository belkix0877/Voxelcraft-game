class_name NoonwellManager
extends Node3D
## The living part of a Noonwell (world/noonwells.gd; docs/design/NOONWELL.md): the sunlight in it, and the door that opens
## when the sun shines on the middle stone, or, at night, the moon on any stone of the floor's middle row (north to south). The
## moon passes over a well every few nights, so nobody waits half a year for the sun. It keeps nothing: an open door is
## blocks that are gone.

const NEAR := 60.0               # the light is drawn from this near on
const TICK := 0.25
const WAKES := 3.0               # seconds the sun lies on the stone before the door moves
const SLIDES := 0.7              # and between one layer of it and the next
const RAIN := 0.5                # under more rain than this there's no sun and no moon
const ON_STONE: Array[Vector2] = [Vector2.ZERO, Vector2(0.9, 0), Vector2(-0.9, 0), Vector2(0, 0.9), Vector2(0, -0.9)]
const ON_ROW: Array[Vector2] = [Vector2.ZERO, Vector2(0, 1), Vector2(0, -1), Vector2(0, 2), Vector2(0, -2), Vector2(0, 3), Vector2(0, -3)]
const GOLD := Vector3(1.0, 0.84, 0.52)
const SILVER := Vector3(0.62, 0.77, 1.0)

var main: Node
var glass: Noonglass
var well := {}                   # the one you're near
var wake := 0.0                  # 0 .. 1
var _t := 0.0
var folk: Everybody = null            # you, and friends in this world
var watching := false            # in a friend's world: its light is shown here, its door is the host's to open
var _slide := 0.0
var _lit := false
var _by_moon := false            # what lies on the stone now is the moon's
var _patch := MeshInstance3D.new()
var _beam := MeshInstance3D.new()


func _init() -> void:
	name = "Noonwells"
	var sh: Shader = preload("res://world/noonlight.gdshader")
	for n: MeshInstance3D in [_patch, _beam]:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("beam", n == _beam)
		m.set_shader_parameter("lid", float(Noonwells.DEPTH))
		m.set_shader_parameter("thick", float(Noonwells.RIM))
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		add_child(n)
	var half := Noonwells.HALF + 0.5
	_patch.mesh = _box(half - 0.015, 0.015, 0)
	_beam.mesh = _box(Noonwells.EYE + 0.5, 0.0, 32)
	_beam.custom_aabb = AABB(Vector3(-half, 0, -half), Vector3(half * 2.0, Noonwells.DEPTH, half * 2.0))


## the four sides of a box from the floor to the roof, and its floor when it isn't the beam's; cut into slices so it can bend
static func _box(half: float, y0: float, slices: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: Array[Vector2] = [Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]
	var n := maxi(slices, 1)
	for k in n:
		var a := lerpf(y0, Noonwells.DEPTH, float(k) / n)
		var b := lerpf(y0, Noonwells.DEPTH, float(k + 1) / n)
		for i in 4:
			var p := c[i]
			var q := c[(i + 1) % 4]
			for v: Vector3 in [Vector3(p.x, a, p.y), Vector3(q.x, a, q.y), Vector3(q.x, b, q.y), Vector3(p.x, a, p.y), Vector3(q.x, b, q.y), Vector3(p.x, b, p.y)]:
				st.add_vertex(v)
	if slices == 0:
		for i: int in [0, 1, 2, 0, 2, 3]: st.add_vertex(Vector3(c[i].x, y0, c[i].y))
	return st.commit()


func setup(m: Node) -> void:
	main = m
	folk = Everybody.new(m)
	glass = Noonglass.new()
	add_child(glass)
	glass.setup(m)


## towards the sun, or ZERO while there is none to see
func sun() -> Vector3:
	if main.seasons == null or Game.rain > RAIN: return Vector3.ZERO
	var s: Vector3 = main.seasons.sun_dir(main.time_of_day)
	return s if s.y > 0.02 else Vector3.ZERO


## towards a moon that counts, at least half lit and with the sun down, or ZERO
func moon() -> Vector3:
	if main.seasons == null or Game.rain > RAIN or main.seasons.sun_dir(main.time_of_day).y > 0.0 or main.seasons.moon_lit() < 0.5: return Vector3.ZERO
	var m: Vector3 = main.seasons.moon_dir(main.time_of_day)
	return m if m.y > 0.02 else Vector3.ZERO


func _process(dt: float) -> void:
	if main == null or main.world == null or main.player == null: return
	_t -= dt
	if _t <= 0.0:
		_t = TICK
		_look(_visitor())
	if well.is_empty(): return
	_draw()
	if Game.simulating() and not watching: _door(dt)


## where the light has to be looked after: where you are, unless only a friend is near a well
func _visitor() -> Vector3:
	var gen: WorldGen = main.world.gen
	if not folk.others.is_empty() and gen != null and gen.gen_version >= 4 and gen.structures != null:
		for who: Player in folk.all():
			if not gen.structures.noonwells.nearest(who.position.x, who.position.z, NEAR).is_empty(): return who.position
	return main.player.position


func _look(p: Vector3) -> void:
	var gen: WorldGen = main.world.gen
	if gen == null or gen.gen_version < 4 or gen.structures == null or (main.dims != null and main.dims.dim != Dims.OVER) or not (Noonwells.in_belt(p.z - NEAR) or Noonwells.in_belt(p.z + NEAR)):
		_leave()
		return
	var w := gen.structures.noonwells.nearest(p.x, p.z, NEAR)
	if w.is_empty() or not main.world.is_ready_at(int(w.x), int(w.z)) or not main.world.is_ready_at(int(w.x) - Noonwells.HALF - 3, int(w.z)):
		_leave()
		return
	if w.x != well.get("x") or w.z != well.get("z"):
		wake = 0.0
		well = w
		position = Vector3(int(w.x) + 0.5, int(w.y0), int(w.z) + 0.5)
	var shut := is_shut(main.world, w)
	_lit = shut and shines(main.world, w, sun())
	_by_moon = shut and not _lit and shines(main.world, w, moon(), ON_ROW)
	_lit = _lit or _by_moon
	_uniform("open", 0.0 if shut else 1.0)


func _leave() -> void:
	well = {}
	wake = 0.0
	_lit = false
	_patch.visible = false
	_beam.visible = false


static func is_shut(world: VoxelWorld, w: Dictionary) -> bool:
	for q: Vector3i in Noonwells.door(w):
		if world.get_block(q.x, q.y, q.z) == Blocks.BARROW_SEAL: return true
	return false


## does it shine on the middle stone, or right beside it (or on the other spots you ask for)? Whatever way the light comes: a shaft you dug yourself is as good
static func shines(world: VoxelWorld, w: Dictionary, to_light: Vector3, on := ON_STONE) -> bool:
	if to_light == Vector3.ZERO: return false
	for o in on:
		if sees(world, Vector3(int(w.x) + 0.5 + o.x, int(w.y0) + 0.05, int(w.z) + 0.5 + o.y), to_light): return true
	return false


static func sees(world: VoxelWorld, from: Vector3, dir: Vector3) -> bool:
	var left := minf((Blocks.CH - from.y) / dir.y, 160.0)
	for i in 12:                         # (glass and plants let it through)
		var hit := world.raycast(from, dir, left)
		if hit.is_empty(): return true
		if Blocks.opaque[int(hit.id)] == 1 or Items.is_leaves(int(hit.id)): return false
		var on := float(hit.dist) + 1.05
		from += dir * on
		left -= on
		if left <= 0.0: return true
	return false


func _uniform(what: String, v) -> void:
	for n: MeshInstance3D in [_patch, _beam]: (n.material_override as ShaderMaterial).set_shader_parameter(what, v)


func _draw() -> void:
	var s := sun()
	var k := smoothstep(0.1, 0.5, s.y)
	if s == Vector3.ZERO:
		s = moon()
		if s != Vector3.ZERO: k = 0.55 * (0.4 + 0.6 * main.seasons.moon_lit()) * smoothstep(0.1, 0.5, s.y) * smoothstep(0.0, 0.12, -main.seasons.sun_dir(main.time_of_day).y)
		_uniform("tint", SILVER)
	else: _uniform("tint", GOLD)
	k *= 1.0 - smoothstep(0.0, RAIN, Game.rain)
	_patch.visible = k > 0.0 or wake > 0.0
	_beam.visible = k > 0.0
	if not _patch.visible: return
	_uniform("slope", Vector2(s.x, s.z) / maxf(s.y, 0.1))
	_uniform("strength", k)
	_uniform("wake", wake)


func _door(dt: float) -> void:
	if _lit: wake = minf(1.0, wake + dt / WAKES)
	elif wake < 1.0: wake = maxf(0.0, wake - dt / WAKES)
	if wake < 1.0: return
	_slide -= dt
	if _slide > 0.0: return
	_slide = SLIDES
	# a layer at a time, from the well inwards
	var w: VoxelWorld = main.world
	for k in 3:
		var gone := 0
		for q: Vector3i in Noonwells.door(well).slice(k * 9, k * 9 + 9):
			if w.get_block(q.x, q.y, q.z) != Blocks.BARROW_SEAL: continue
			w.set_block(q.x, q.y, q.z, Blocks.AIR)
			gone += 1
			if gone % 2 == 1: Events.emit_event("vfx_burst", {"pos": Vector3(q) + Vector3(0.5, 0.5, 0.5), "tile": Blocks.tex[Blocks.BARROW_SEAL * 4], "n": 6})
		if gone == 0: continue
		Events.emit_event("sfx", {"name": "boom", "vol": 0.55 + 0.15 * k, "pos": position + Vector3(-Noonwells.HALF - 1 - k, 1, 0)})
		if k == 0: folk.tell_near(position, 40.0, "Moonlight lies on the stones, and the wall gives way." if _by_moon else "The sun lies on the stone, and the wall gives way.")
		if k == 2: main.call_deferred("save_game")
		return
	wake = 0.99                          # done: let the glow go out
	_lit = false
