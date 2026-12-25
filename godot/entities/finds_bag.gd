class_name FindsBag
extends Mob
## The bag a Mossling brings home from a burrow trip (world/burrows.gd): a tied sack that's flung up out of the ground
## and lies by your bed until you've emptied it. It isn't a creature: it's a Mob only so that the crosshair, a press of
## "use" and blows find it the way they find a Mossling, and it isn't in the MobManager's list, so nothing counts it,
## hunts it or saves it. Burrows keeps what's in it and where it is.

const SLOTS := 9
const WIDE := 0.36
const TALL := 0.36

var bag: Dictionary                    # Burrows.bags' own record: {"whose", "slots", "scrap", "at"}
var title := ""
var opened: Callable                   # called with the bag's record as it's opened
var rests := false                     # lying still: it only looks now and then whether the ground is still there
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _squash := 0.0
var _look_t := 0.0

static var _shape: ArrayMesh = null
static var _cloth: ImageTexture = null

func lie(record: Dictionary, w: VoxelWorld, at: Vector3) -> void:
	type = "finds_bag"
	bag = record
	body = VoxelBody.new(w, WIDE * 0.5, TALL)
	head_y = TALL * 0.5
	place(at)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://entities/drop_item.gdshader")
	_mat.set_shader_parameter("atlas", cloth())
	_mesh = MeshInstance3D.new()
	_mesh.mesh = shape()
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.rotation.y = float(hash([roundi(at.x), roundi(at.z)]) % 628) * 0.01
	add_child(_mesh)
	light()

## thrown up out of the ground, over to one side
func fling(v: Vector3) -> void:
	body.vel = v
	rests = false

func player_hits_count() -> bool:
	return false

## using it opens it like a chest
func use_by_player(_stack, _player_pos: Vector3) -> Dictionary:
	if opened.is_valid():
		opened.call(bag)
	return {"handled": true, "eat": false, "open": "chest", "data": {"slots": bag.slots, "title": title}}

func empty() -> bool:
	return (bag.slots as Array).all(func(s): return s == null)

## falls, slides and comes to rest; called by Burrows while the game runs and the ground is loaded
func settle(dt: float) -> void:
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.5
		light()
		if rests and not body.blocked_at(body.pos - Vector3(0, 0.06, 0)):
			rests = false              # dug out from under it
		elif rests and body.blocked_at(body.pos + Vector3(0, 0.06, 0)):
			rests = false              # walled in: it comes to lie on top
	if rests:
		_squash = maxf(0.0, _squash - dt * 3.5)
	else:
		var falling := body.vel.y
		body.step(dt, 18.0 if not body.in_liquid else -2.0, 20.0)
		if body.in_liquid: body.vel *= exp(-3.0 * dt)
		if body.on_ground:
			if falling < -2.0:
				_squash = 1.0
				if manager != null: manager.sfx("cloth", body.pos, 0.7, {"pitch": 0.8})
			body.vel *= exp(-9.0 * dt)
			rests = Vector2(body.vel.x, body.vel.z).length() < 0.1
			bag.at = WorldSave.v3(body.pos)
	position = body.pos
	var s := sin(_squash * PI) * 0.22
	_mesh.scale = Vector3(1.0 + s * 0.6, 1.0 - s, 1.0 + s * 0.6)

func light() -> void:
	var l := body.world.approx_light(body.pos + Vector3(0, 0.25, 0))
	_mat.set_shader_parameter("light_level", clampf(maxf(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0), 0.06, 1.0))

func _process(_dt: float) -> void:
	pass                               # (no model to move)

# ── how it looks: a sack, 64 pixels to a block like the tiles ──
static func shape() -> ArrayMesh:
	if _shape != null:
		return _shape
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# from the ground up: [height, half its width, half its depth, the row of the cloth]
	_sack(st, [[0.0, 0.125, 0.11, 30], [0.045, 0.165, 0.145, 27], [0.12, 0.172, 0.15, 22], [0.19, 0.14, 0.122, 17], [0.235, 0.085, 0.075, 13], [0.262, 0.052, 0.047, 11]], Vector2.ZERO, 0.0)
	_box(st, Vector3(-0.066, 0.252, -0.06), Vector3(0.066, 0.278, 0.06), Vector2(34, 2))       # the cord
	_sack(st, [[0.272, 0.05, 0.045, 10], [0.31, 0.085, 0.07, 7], [0.345, 0.105, 0.09, 4]], Vector2(0.012, -0.01), 0.35)
	_box(st, Vector3(0.05, 0.16, 0.045), Vector3(0.068, 0.262, 0.063), Vector2(34, 2))         # its end, hanging
	_box(st, Vector3(-0.045, 0.335, -0.03), Vector3(0.025, 0.36, 0.035), Vector2(34, 18))      # a bit of moss off its back
	_shape = st.commit()
	return _shape

## rings of cloth, one above another, joined up into sides that swell and draw in
static func _sack(st: SurfaceTool, rings: Array, lean: Vector2, turn: float) -> void:
	for i in rings.size() - 1:
		var lo: Array = rings[i]
		var hi: Array = rings[i + 1]
		for k in 4:
			var shade: float = [0.88, 0.76, 0.66, 0.8][k]
			var slope := clampf((float(lo[1]) - float(hi[1])) / (float(hi[0]) - float(lo[0])) * 0.16, -0.2, 0.2)       # what leans back catches the light
			var p := []
			for c in [[lo, -1.0], [lo, 1.0], [hi, 1.0], [hi, -1.0]]:
				var r: Array = c[0]
				var v := Vector3(float(r[1]) * float(c[1]), 0, r[2]) if k % 2 == 0 else Vector3(float(r[2]) * float(c[1]), 0, r[1])
				v = v.rotated(Vector3.UP, k * PI * 0.5 + turn)
				p.append(v + Vector3(lean.x, 0, lean.y) * (float(r[0]) / 0.345) + Vector3(0, r[0], 0))
			var w := Vector2(float(lo[1 if k % 2 == 0 else 2]), float(hi[1 if k % 2 == 0 else 2])) * 64.0
			var t := [Vector2(16 - w.x, lo[3]), Vector2(16 + w.x, lo[3]), Vector2(16 + w.y, hi[3]), Vector2(16 - w.y, hi[3])]
			for j in [0, 2, 1, 0, 3, 2]:
				var b := shade + slope
				st.set_color(Color(b, b, b, 1.0))
				st.set_uv((t[j] + Vector2(0, 0 if k == 0 else 32)) / 64.0)      # the patch is on one side only
				st.add_vertex(p[j])

static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, uv: Vector2) -> void:
	for f in [[Vector3.UP, 1.0], [Vector3.DOWN, 0.5], [Vector3.RIGHT, 0.78], [Vector3.LEFT, 0.78], [Vector3.BACK, 0.88], [Vector3.FORWARD, 0.68]]:
		var n: Vector3 = f[0]
		var c := (lo + hi) * 0.5 + n * (hi - lo) * 0.5
		var a := Vector3.UP if n.y == 0.0 else Vector3.FORWARD         # up along the face...
		var b := a.cross(n)                                            # ...and across it
		var ha := absf((hi - lo).dot(a)) * 0.5
		var hb := absf((hi - lo).dot(b)) * 0.5
		var low := 1.0 if n.y != 0.0 else 0.86                         # a little darker towards the ground
		var p := [c - a * ha - b * hb, c - a * ha + b * hb, c + a * ha + b * hb, c + a * ha - b * hb]
		var t := [Vector2(0, ha * 2.0), Vector2(hb * 2.0, ha * 2.0), Vector2(hb * 2.0, 0), Vector2.ZERO]
		for i in [0, 2, 1, 0, 3, 2]:
			var k: float = f[1] * (low if i < 2 else 1.0)
			st.set_color(Color(k, k, k, 1.0))
			st.set_uv((uv + t[i] * 64.0) / 64.0)
			st.add_vertex(p[i])

static func cloth() -> ImageTexture:
	if _cloth != null:
		return _cloth
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var weave := Color(0.50, 0.385, 0.25)
	for y in 64:
		for x in 64:
			var k := 1.0 + rng.randf_range(-0.045, 0.045)
			if x % 2 == 0: k -= 0.035                                  # the threads
			if y % 2 == 0: k += 0.03
			var row := y % 32
			if row < 18: k -= 0.16 * maxf(0.0, sin(x * 1.25)) * (1.0 - row / 18.0)      # drawn into folds towards the cord
			if row > 26: k -= 0.12 * (row - 26) / 5.0    # dirt from below
			img.set_pixel(x, y, Color(weave.r * k, weave.g * k, weave.b * k))
	for y in range(19, 26):                                            # a patch, sewn on
		for x in range(9, 16):
			var rim := x == 9 or x == 15 or y == 19 or y == 25
			var k := rng.randf_range(0.95, 1.05)
			img.set_pixel(x, y, Color(0.66, 0.55, 0.37) if rim and (x + y) % 2 == 0 else Color(0.36 * k, 0.29 * k, 0.24 * k))
	for y in 16:                                                       # the cord: twisted
		for x in range(32, 64):
			var k := [1.0, 0.86, 0.7][(x + y) % 3] as float
			img.set_pixel(x, y, Color(0.74 * k, 0.62 * k, 0.42 * k))
	for y in range(16, 32):                                            # moss
		for x in range(32, 64):
			var k := rng.randf_range(0.75, 1.15)
			img.set_pixel(x, y, Color(0.29 * k, 0.45 * k, 0.17 * k))
	_cloth = ImageTexture.create_from_image(img)
	return _cloth
