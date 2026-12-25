class_name Meadow
extends Node3D
## Blades of grass on the grass and skymoss round the player (Settings "meadow"; High and Ultra have it on). One MultiMesh a
## chunk, one instance a block; world/meadow.gdshader bends them in the gusts that also run over the ground's own colour, and
## out of the way of whoever walks through. Built a chunk at a time as you go, and again where a block changes.

const REACH := {"near": 26.0, "far": 44.0}
const BLADES := {"near": 26, "far": 24}
const FEET := 8                       # the shader's list of who is walking there

var world: VoxelWorld
var mode := "off"
var _beds := {}                       # Vector2i -> [MultiMeshInstance3D, the Chunk it was built from]
var _stale := {}                      # Vector2i -> true: a block changed there
var _tuft: ArrayMesh
var _feet := PackedVector4Array()

func setup(w: VoxelWorld) -> void:
	world = w
	Events.on("block_changed", _on_block_changed)
	_feet.resize(FEET)

func _exit_tree() -> void:
	Events.off("block_changed", _on_block_changed)

func _on_block_changed(d: Dictionary) -> void:
	if mode != "off":
		_stale[Vector2i(d.pos.x >> 4, d.pos.z >> 4)] = true

func set_mode(m: String) -> void:
	if not REACH.has(m): m = "off"
	if m == mode: return
	mode = m
	for k in _beds: _beds[k][0].queue_free()
	_beds.clear(); _stale.clear()
	if mode == "off": return
	_tuft = _blades(BLADES[mode])
	(world._materials[VoxelWorld.MEADOW] as ShaderMaterial).set_shader_parameter("reach", REACH[mode])

## a block's worth of blades: tapering, a little curved, scattered evenly and turned every way
static func _blades(count: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var idx := PackedInt32Array()
	for i in count:
		# the plastic number's sequence: no clumps, no rows
		var at := Vector2(fposmod(0.5 + 0.7548777 * i, 1.0), fposmod(0.5 + 0.5698403 * i, 1.0)) * 0.94 + Vector2(0.03, 0.03)
		var turn := rng.randf() * TAU
		var side := Vector3(cos(turn), 0, sin(turn)) * rng.randf_range(0.015, 0.030)
		var tip := Vector3(-sin(turn), 0, cos(turn)) * rng.randf_range(0.03, 0.17)
		var tall := rng.randf_range(0.18, 0.44)
		var root := Vector3(at.x, 0, at.y)
		var own := rng.randf()
		var b := v.size()
		for p in [[root - side, 0.0], [root + side, 0.0], [root - side * 0.72 + tip * 0.35 + Vector3(0, tall * 0.55, 0), 0.55],
				[root + side * 0.72 + tip * 0.35 + Vector3(0, tall * 0.55, 0), 0.55], [root + tip + Vector3(0, tall, 0), 1.0]]:
			v.append(p[0]); uv.append(Vector2(own, p[1])); uv2.append(at)
		idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2, b + 2, b + 3, b + 4])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = uv2; arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## once a frame: beds for the chunks in reach, one new one at most, and who is walking through them
func update(eye: Vector3, player: Node3D, mobs: Array) -> void:
	if mode == "off" or world == null: return
	var reach: float = REACH[mode]
	var c0 := Vector2i(floori((eye.x - reach) / 16.0), floori((eye.z - reach) / 16.0))
	var c1 := Vector2i(floori((eye.x + reach) / 16.0), floori((eye.z + reach) / 16.0))
	for k in _beds.keys():
		if k.x < c0.x - 1 or k.y < c0.y - 1 or k.x > c1.x + 1 or k.y > c1.y + 1 or world.chunks.get(k) != _beds[k][1]:
			_beds[k][0].queue_free()
			_beds.erase(k)
	var next := Vector2i.ZERO
	var best := INF
	for x in range(c0.x, c1.x + 1):
		for z in range(c0.y, c1.y + 1):
			var k := Vector2i(x, z)
			if _beds.has(k) and not _stale.has(k): continue
			var c: Chunk = world.chunks.get(k)
			if c == null or c.stage != Chunk.Stage.READY or c.shown_seq == 0: continue
			var d := Vector2(x * 16 + 8 - eye.x, z * 16 + 8 - eye.z).length_squared()
			if d < best:
				best = d; next = k
	if best < INF: _plant(next)
	var n := 0
	for body in [player] + mobs:
		if n >= FEET: break
		if not is_instance_valid(body): continue
		var at: Vector3 = body.position
		if body != player and at.distance_squared_to(eye) > 26.0 * 26.0: continue
		_feet[n] = Vector4(at.x, at.y, at.z, 0.55 if body == player else maxf(0.45, (body as Mob).body.half_w * 1.5))
		n += 1
	var m := world._materials[VoxelWorld.MEADOW] as ShaderMaterial
	m.set_shader_parameter("feet", _feet)
	m.set_shader_parameter("feet_n", n)

func repaint(k: Vector2i) -> void:
	if _beds.has(k): _stale[k] = true

func _plant(k: Vector2i) -> void:
	_stale.erase(k)
	var c: Chunk = world.chunks[k]
	var data := bed(c, world.care.corners(k.x, k.y) if world.care != null and world.care.here else PackedFloat32Array())
	var node: MultiMeshInstance3D
	if _beds.has(k): node = _beds[k][0]
	else:
		node = MultiMeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.material_override = world._materials[VoxelWorld.MEADOW]
		node.position = Vector3(k.x * 16, 0, k.y * 16)
		add_child(node)
	_beds[k] = [node, c]
	var count := data.size() / 20
	node.visible = count > 0
	if count == 0: return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _tuft
	mm.instance_count = count
	mm.buffer = data
	node.multimesh = mm

## a chunk's blocks with grass on them, as a MultiMesh's buffer: 12 numbers of transform, 4 of tint, 4 of light and chance
static func bed(c: Chunk, care := PackedFloat32Array()) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var tints := Care.tints(c.tints, care)
	var moss: int = Data.block_ids.SKYMOSS
	var lamps := c.emitters if c.emitters.size() < 60 else PackedInt32Array()
	for z in 16:
		for x in 16:
			var col := x + z * 16
			var y := c.heights[col]
			if y < 0 or y >= Blocks.CH - 1: continue
			var i := col + y * Blocks.AREA
			var id := c.blocks[i]
			if id != Blocks.GRASS and id != moss: continue
			var above := c.blocks[i + Blocks.AREA]
			if above != Blocks.AIR and Blocks.model[above] != Blocks.M_CROSS: continue
			# leaves overhead take a little of the light, as in the mesher (which knows it exactly)
			var sky := 15
			for up in range(y + 1, mini(c.top + 1, y + 24)):
				var b := c.blocks[col + up * Blocks.AREA]
				if b != Blocks.AIR and sky > 11: sky -= mini(Blocks.atten[b], 1)
			var lamp := 0
			for e in lamps:
				lamp = maxi(lamp, Blocks.emit[c.blocks[e]] - absi((e & 15) - x) - absi(((e >> 4) & 15) - z) - absi((e >> 8) - y - 1))
			var h := hash(Vector3i(c.cx * 16 + x, y, c.cz * 16 + z))
			# turned a quarter, a half or three quarters about the middle of its block, so the same few blades don't show
			var cs: float = [1.0, 0.0, -1.0, 0.0][h & 3]
			var sn: float = [0.0, 1.0, 0.0, -1.0][h & 3]
			var t := Color.WHITE
			if id == Blocks.GRASS:
				t = Color8(tints[col * 3], tints[col * 3 + 1], tints[col * 3 + 2])
			out.append_array([cs, 0.0, sn, x + 0.5 - 0.5 * (cs + sn), 0.0, 1.0, 0.0, y + 1.0, -sn, 0.0, cs, z + 0.5 - 0.5 * (cs - sn),
				t.r, t.g, t.b, 1.0, sky / 15.0, lamp / 15.0, ((h >> 4) & 255) / 255.0, 1.0 if id == moss else 0.0])
	return out
