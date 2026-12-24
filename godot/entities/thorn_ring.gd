class_name ThornRing
extends MeshInstance3D
## The Thornback's bramble ring as something you can see (Mike's QA: the old specks were nearly invisible): a dark
## trampled band on the ground and a crowd of thorn spikes, dark green with red-brown tips, leaning every way. They
## burst up in a quarter second and sink back over the last second and a half. One mesh, one draw call; the hurting
## itself stays in Thornback (on_ring), this is only the look. It follows the ground under each spike and segment.
## It wears the creatures' own shader (mob.gdshader) with a small painted palette, so day, dusk and torchlight fall on
## it as they do on the boss, on every renderer.

const SEGMENTS := 56
const SPIKES_PER_BLOCK := 3.2     # along the ring
const GROW_T := 0.25
const WITHER_T := 1.5

## the palette: one row each, root to tip
const PALETTE := [
	[Color("4a3524"), Color("463122"), Color("3f2c1e"), Color("4e3927")],      # churned earth
	[Color("3a5428"), Color("5a5a2c"), Color("944030"), Color("b04a36")],      # a thorn with a red-brown tip
	[Color("3e582c"), Color("6a6a3a"), Color("a89262"), Color("d0ba88")],      # a dry one, bone-tipped
]
static var _palette: ImageTexture

var mat: ShaderMaterial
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
		_quad(st, pts[0], pts[1], pts[3], pts[2], (float(rng.randi() % 4) + 0.5) / 4.0)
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
	mesh = st.commit()
	mat = ShaderMaterial.new()
	mat.shader = load(MobModel.SHADER_PATH)
	mat.set_shader_parameter("skin", _palette_texture())
	light(1.0, 0.0)
	material_override = mat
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

static func _palette_texture() -> ImageTexture:
	if _palette == null:
		var img := Image.create(4, PALETTE.size(), false, Image.FORMAT_RGBA8)
		for y in PALETTE.size():
			for x in 4:
				img.set_pixel(x, y, PALETTE[y][x])
		_palette = ImageTexture.create_from_image(img)
	return _palette

## the light where the boss stands (0..1 each), as MobModel sets it on the boss
func light(sky: float, block: float) -> void:
	mat.set_shader_parameter("sky_light", sky)
	mat.set_shader_parameter("block_light", block)
	mat.set_shader_parameter("sky_ambient", MobModel.shared_ambient)
	mat.set_shader_parameter("brightness", MobModel.shared_brightness)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float) -> void:
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(u, 0.5 / PALETTE.size()))
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)

## a four-sided thorn, stepped in colour from root to tip like the game's pixel art; lit mostly from above
func _spike(st: SurfaceTool, base: Vector3, h: float, w: float, lean: Vector3, rng: RandomNumberGenerator) -> void:
	var tip := base + Vector3(0, h, 0) + lean * h
	var v := ((1.0 if rng.randf() < 0.75 else 2.0) + 0.5) / PALETTE.size()
	var corners := [base + Vector3(-w, 0, -w), base + Vector3(w, 0, -w), base + Vector3(w, 0, w), base + Vector3(-w, 0, w)]
	for k in 4:
		var p0: Vector3 = corners[k]
		var p1: Vector3 = corners[(k + 1) % 4]
		var out := (p0 + p1) * 0.5 - base
		st.set_normal((out.normalized() + Vector3.UP * 0.6).normalized())
		# clockwise seen from outside (the shader draws front faces only)
		for q in [[p1, 0.02], [p0, 0.02], [tip, 0.98]]:
			st.set_uv(Vector2(q[1], v))
			st.add_vertex(q[0])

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
