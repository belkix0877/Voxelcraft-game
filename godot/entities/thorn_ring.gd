class_name ThornRing
extends MeshInstance3D
## The Thornback's bramble ring as something you can see (Mike's QA: the old specks were nearly invisible): a dark
## trampled band on the ground and a crowd of thorn spikes, dark green with red-brown tips, leaning every way. They
## burst up in a quarter second and sink back over the last second and a half. One mesh, one draw call; the hurting
## itself stays in Thornback (on_ring), this is only the look. It follows the ground under each spike and segment.

const SEGMENTS := 56
const SPIKES_PER_BLOCK := 3.2     # along the ring
const GROW_T := 0.25
const WITHER_T := 1.5

var life := 10.0
var t := 0.0

## builds the ring around `centre` (its feet), radius r, band half-width band, lasting `seconds`
func build(world: VoxelWorld, centre: Vector3, r: float, band: float, seconds: float) -> void:
	life = seconds
	position = centre
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(floori(centre.x * 4.0), floori(centre.y), floori(centre.z * 4.0)))
	# the band: a flat strip of churned earth just above the ground
	for i in SEGMENTS:
		var a0 := float(i) / SEGMENTS * TAU
		var a1 := float(i + 1) / SEGMENTS * TAU
		var pts: Array[Vector3] = []
		for a in [a0, a1]:
			for rr in [r - band, r + band]:
				var x: float = cos(a) * rr
				var z: float = sin(a) * rr
				pts.append(Vector3(x, _ground(world, centre, x, z) + 0.03, z))
		var shade := 0.85 + rng.randf() * 0.3
		var col := Color(0.24 * shade, 0.17 * shade, 0.1 * shade)
		_quad(st, pts[0], pts[1], pts[3], pts[2], col, Vector3.UP)
	# the thorns
	var n := int(TAU * r * SPIKES_PER_BLOCK)
	for i in n:
		var a := (float(i) + rng.randf() * 0.8) / n * TAU
		var rr := r + (rng.randf() * 2.0 - 1.0) * band * 0.85
		var x := cos(a) * rr
		var z := sin(a) * rr
		var y := _ground(world, centre, x, z)
		var h := 0.45 + rng.randf() * 0.65
		var w := 0.06 + rng.randf() * 0.05
		var lean := Vector3(cos(a) * (rng.randf() - 0.3), 0, sin(a) * (rng.randf() - 0.3)) * 0.45 \
			+ Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5) * 0.25
		_spike(st, Vector3(x, y, z), h, w, lean, rng)
	st.generate_normals()
	mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scale = Vector3(1, 0.01, 1)

## the height (relative to the centre's feet) of the ground at offset x, z: the top of the first solid block with air
## above it, looking a few blocks up and down from the centre's height
static func _ground(world: VoxelWorld, centre: Vector3, x: float, z: float) -> float:
	var wx := floori(centre.x + x)
	var wz := floori(centre.z + z)
	var y0 := floori(centre.y)
	for dy in [0, 1, -1, 2, -2, 3, -3, -4]:
		var y: int = y0 + dy
		if world.is_solid(wx, y - 1, wz) and not world.is_solid(wx, y, wz):
			return float(y) - centre.y
	return 0.0

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, _n: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(v)

## a four-sided thorn: dark green at the base, red-brown at the tip
func _spike(st: SurfaceTool, base: Vector3, h: float, w: float, lean: Vector3, rng: RandomNumberGenerator) -> void:
	var tip := base + Vector3(0, h, 0) + lean * h
	var g := 0.8 + rng.randf() * 0.35
	var root := Color(0.2 * g, 0.32 * g, 0.12 * g)
	var point := Color(0.6, 0.27, 0.2) if rng.randf() < 0.75 else Color(0.78, 0.7, 0.55)
	var corners := [base + Vector3(-w, 0, -w), base + Vector3(w, 0, -w), base + Vector3(w, 0, w), base + Vector3(-w, 0, w)]
	for k in 4:
		var p0: Vector3 = corners[k]
		var p1: Vector3 = corners[(k + 1) % 4]
		st.set_color(root)
		st.add_vertex(p0)
		st.set_color(root)
		st.add_vertex(p1)
		st.set_color(point)
		st.add_vertex(tip)

## advances the ring's look: bursting up, then sinking back near the end
func age(dt: float) -> void:
	t += dt
	var s := 1.0
	if t < GROW_T:
		s = t / GROW_T
		s = 1.0 - (1.0 - s) * (1.0 - s)
	elif t > life - WITHER_T:
		s = clampf((life - t) / WITHER_T, 0.05, 1.0)
	scale = Vector3(1, maxf(0.01, s), 1)
