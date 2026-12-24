class_name ChipEffects
extends Node3D
## Little block chips that fly off when a block is dug or broken. They are tiny textured cubes with their
## own simple physics (they land on blocks instead of falling through), lit by the world light like
## dropped items. Listens for "vfx_burst" {pos: Vector3, tile: int, n: int}.

const MAX_CHIPS := 240
const SIZE := 0.085

var world: VoxelWorld
var chips: Array = []         # {node: MeshInstance3D, vel: Vector3, age, life}
var _meshes := {}             # tile -> Mesh
var _materials: Array[ShaderMaterial] = []

func setup(w: VoxelWorld) -> void:
	world = w
	Events.on("vfx_burst", _on_burst)

func _ready() -> void:
	var shader: Shader = load("res://entities/drop_item.gdshader")
	var atlas: Texture2D = load("res://assets/textures/atlas.png")
	for i in 16:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("atlas", atlas)
		m.set_shader_parameter("light_level", max(float(i) / 15.0, 0.06))
		_materials.append(m)

func _exit_tree() -> void:
	Events.off("vfx_burst", _on_burst)

func _on_burst(d: Dictionary) -> void:
	burst(d.pos, int(d.tile), int(d.get("n", 12)))

func burst(at: Vector3, tile: int, n: int) -> void:
	if world == null:
		return
	n = Settings.scaled_count(n, Settings.particle_density())   # 8e
	var l := world.approx_light(at)
	var level: float = max(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0)
	var mat := _materials[clampi(roundi(level * 15.0), 0, 15)]
	var mesh := _mesh_for(tile)
	for i in n:
		if chips.size() >= MAX_CHIPS:
			(chips[0].node as Node3D).queue_free()
			chips.remove_at(0)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		node.position = at + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		node.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
		var s := randf_range(0.6, 1.2)
		node.scale = Vector3(s, s, s)
		var v := Vector3(randf_range(-1.0, 1.0), randf_range(1.5, 3.5), randf_range(-1.0, 1.0))
		chips.append({"node": node, "vel": v, "age": 0.0, "life": randf_range(0.45, 0.8), "size": s})

func _process(dt: float) -> void:
	var __t := Perf.start()
	_perf__process(dt)
	Perf.add("chips", __t)

func _perf__process(dt: float) -> void:
	var i := chips.size() - 1
	while i >= 0:
		var c: Dictionary = chips[i]
		c.age += dt
		var node: MeshInstance3D = c.node
		if c.age >= c.life:
			node.queue_free()
			chips.remove_at(i)
			i -= 1
			continue
		var v: Vector3 = c.vel
		v.y -= 16.0 * dt
		var p := node.position + v * dt
		# land on whatever block is below instead of falling through it
		if v.y < 0.0 and world.is_solid(floori(p.x), floori(p.y - SIZE * 0.5), floori(p.z)):
			p.y = floorf(p.y - SIZE * 0.5) + 1.0 + SIZE * 0.5
			v = Vector3(v.x * 0.4, 0.0, v.z * 0.4)
		node.position = p
		c.vel = v
		var k: float = c.age / c.life
		var s: float = c.size * (1.0 if k < 0.6 else 1.0 - (k - 0.6) / 0.4)
		node.scale = Vector3(s, s, s)
		i -= 1

func clear() -> void:
	for c in chips:
		(c.node as Node3D).queue_free()
	chips.clear()

## a tiny cube showing an 8×8 piece from the middle of the tile on every face
func _mesh_for(tile: int) -> Mesh:
	if _meshes.has(tile):
		return _meshes[tile]
	var a := ChunkMesher.ATLAS
	var u0 := (float(tile % 16) * ChunkMesher.CELL + ChunkMesher.GUT + 12.0) / a
	var v0 := (float(tile / 16) * ChunkMesher.CELL + ChunkMesher.GUT + 12.0) / a
	var us := 8.0 / a
	var uvs := [Vector2(u0, v0 + us), Vector2(u0 + us, v0 + us), Vector2(u0 + us, v0), Vector2(u0, v0)]
	var shade := [0.8, 0.8, 1.0, 0.55, 0.7, 0.7]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in 6:
		var pts := []
		for k in 4:
			var c: Array = ChunkMesher.corner(f, k)
			pts.append((Vector3(c[0], c[1], c[2]) - Vector3(0.5, 0.5, 0.5)) * SIZE)
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(Color(shade[f], shade[f], shade[f]))
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])
	var m := st.commit()
	_meshes[tile] = m
	return m
