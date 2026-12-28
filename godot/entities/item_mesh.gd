class_name ItemMesh
extends RefCounted
## 3D meshes for items: blocks are small cubes with their face textures; flat items (tools, food...) are
## their 32×32 icon extruded into a thin slab, one pixel deep — front and back faces for every opaque
## pixel and side walls only where a pixel borders transparency. Built once per item and cached.
## Mesh space: 1 unit tall, centred on x/z, feet at y = 0 (items stand upright facing +z).

const DEPTH := 1.0 / 16.0
static var _cache := {}
static var _atlas_img: Image

static func for_item(id: int) -> Mesh:
	if _cache.has(id):
		return _cache[id]
	var m: Mesh
	if FishModels.of(id) != "":
		m = FishModels.item_mesh(id)
	elif not is_flat(id):
		m = DropManager.block_mesh(id, 1.0)
	else:
		m = extruded(Data.icon_tile(id), _key(id))
	_cache[id] = m
	return m

## blocks shown as 3D models in the hand and on the ground: whole cubes and the solid box shapes (slabs,
## chests, bedrolls, farmland, paths, lanterns); everything else is its icon extruded
const BOX_MODELS := ["slab", "chest", "bed", "farmland", "lantern", "trophy"]

static func is_flat(id: int) -> bool:
	if FishModels.of(id) != "": return true
	if not Data.is_block(id) or Data.item_tiles.has(id):
		return true
	return not (Blocks.model[id] == Blocks.M_CUBE or BOX_MODELS.has(String(Data.blocks[id].get("model", ""))))

## items whose brightest pixels (a flame, a lantern's glass) shine in the dark, in the hand and on the ground
const GLOWING := ["TORCH", "WARDEN_LANTERN", "DROWNED_CORE"]

static func _key(id: int) -> String:
	for k in GLOWING:
		if int(Data.item_ids.get(k, Data.block_ids.get(k, -1))) == id:
			return k
	return ""

static func _atlas() -> Image:
	if _atlas_img == null:
		var tex: Texture2D = load(Blocks.ATLAS)
		_atlas_img = tex.get_image()
		if _atlas_img.is_compressed():
			_atlas_img.decompress()
	return _atlas_img

## an atlas tile as a pixel-deep slab
static func extruded(tile: int, glows := "") -> Mesh:
	var img := _atlas()
	var n := 32                                  # items are drawn 32 pixels wide; the atlas has each one twice as large
	var k := Blocks.ATLAS_TILE / n
	var px0 := ((tile % 16) * Blocks.ATLAS_CELL + Blocks.ATLAS_GUTTER) / k
	var py0 := ((tile / 16) * Blocks.ATLAS_CELL + Blocks.ATLAS_GUTTER) / k
	var solid := PackedByteArray()
	solid.resize(n * n)
	for y in n:
		for x in n:
			solid[y * n + x] = 1 if img.get_pixel((px0 + x) * k, (py0 + y) * k).a > 0.5 else 0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := 1.0 / n
	var a := float(ChunkMesher.ATLAS)
	var z0 := -DEPTH * 0.5
	var z1 := DEPTH * 0.5
	for y in n:
		for x in n:
			if solid[y * n + x] == 0:
				continue
			# texture: the middle of this pixel (so neighbours never bleed in)
			var uv := Vector2((px0 + x + 0.5) / a, (py0 + y + 0.5) / a)
			var px := img.get_pixel((px0 + x) * k, (py0 + y) * k)
			var a_ := 0.0 if glows != "" and maxf(px.r, px.g) > 0.72 and px.s > 0.12 and (glows == "TORCH" or px.g > px.r) else 1.0
			var x0 := x * s - 0.5
			var x1 := x0 + s
			var y1 := 1.0 - y * s
			var y0 := y1 - s
			_quad(st, [Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)], uv, 1.0, a_)   # front (+z)
			_quad(st, [Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0)], uv, 0.8, a_)   # back
			if x == 0 or solid[y * n + x - 1] == 0:
				_quad(st, [Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0)], uv, 0.7, a_)
			if x == n - 1 or solid[y * n + x + 1] == 0:
				_quad(st, [Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1)], uv, 0.7, a_)
			if y == 0 or solid[(y - 1) * n + x] == 0:
				_quad(st, [Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0)], uv, 0.95, a_)
			if y == n - 1 or solid[(y + 1) * n + x] == 0:
				_quad(st, [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1)], uv, 0.55, a_)
	return st.commit()

## a quad given counter-clockwise when seen from outside; drawn with Godot's clockwise front faces
static func _quad(st: SurfaceTool, p: Array, uv: Vector2, shade: float, alpha := 1.0) -> void:
	var c := Color(shade, shade, shade, alpha)
	for k in [0, 2, 1, 0, 3, 2]:
		st.set_color(c)
		st.set_uv(uv)
		st.add_vertex(p[k])
