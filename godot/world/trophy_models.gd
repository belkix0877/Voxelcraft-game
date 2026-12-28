class_name TrophyModels
extends RefCounted
## The four trophies a beaten beast leaves (docs/design/NAMED-BEASTS.md), built from John's voxels: assets/trophies.json, made
## by tools/paint_trophies.py. 12 voxels each way, half a block, the face to +z. The colours sit in the empty
## rim of an item's cell in the texture atlas (tools/build_atlas_hd.py), so whatever draws an item can draw one of these: the hand, a drop, a shelf.

const KINDS := ["zombie", "skeleton", "spider", "slime"]
const FILE := "res://assets/trophies.json"
const CELL := 245                # keep in step with TROPHY_COLOURS in build_atlas_hd.py
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
const N := 12
const SHADE := [0.8, 0.8, 1.0, 0.5, 0.78, 0.65]        # by face: +x, -x, +y, -y, +z, -z
const DIRS := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
## each face's corners, counter-clockwise from outside
const CORNERS := [
	[Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1)], [Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(0, 1, 0)], [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1)], [Vector3(1, 0, 0), Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0)]]

static var _data := {}
static var _icons := {}

static func is_one(id: int) -> bool:
	return id >= Blocks.TROPHY and id <= Blocks.MOUNTED

static func block_for(type: String) -> int:
	return Blocks.TROPHY + KINDS.find(type)

static func type_of(id: int) -> String:
	return "fish" if id == Blocks.MOUNTED else KINDS[id - Blocks.TROPHY]

static func data() -> Dictionary:
	if _data.is_empty(): _data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data

## which colour is at a voxel, -1 for none
static func at(type: String, x: int, y: int, z: int) -> int:
	if x < 0 or y < 0 or z < 0 or x >= N or y >= N or z >= N: return -1
	return LETTERS.find(String(data().trophies[type][y])[z * N + x])

## the model `size` high and wide, its middle at x = z = 0 and its foot at y = 0, a face only where a voxel meets air
static func mesh(id: int, size: float) -> Mesh:
	var type := type_of(id)
	if type == "fish": return load("res://items/fish_models.gd").mounted("carp", size)      # (not by name: that one names this)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := size / N
	for y in N:
		for z in N:
			for x in N:
				var c := at(type, x, y, z)
				if c < 0: continue
				var uv := Vector2((CELL % 16) * 64 + (c % 32) * 2 + 1, (CELL / 16) * 64 + (c / 32) * 2 + 1) / 1024.0
				for f in 6:
					var d: Vector3i = DIRS[f]
					if at(type, x + d.x, y + d.y, z + d.z) >= 0: continue
					for k in [0, 2, 1, 0, 3, 2]:
						st.set_color(Color(SHADE[f], SHADE[f], SHADE[f]))
						st.set_uv(uv)
						st.add_vertex((Vector3(x - N * 0.5, y, z - N * 0.5) + CORNERS[f][k]) * s)
	return st.commit()

## its picture for a slot: the same voxels seen from the front, a little from above and from the right
static func icon(id: int) -> Texture2D:
	if _icons.has(id): return _icons[id]
	var type := type_of(id)
	if type == "fish": return load("res://items/fish_models.gd").mounted_icon()
	var img := Image.create(N * 4, N * 4, false, Image.FORMAT_RGBA8)
	for y in N:
		for z in N:
			for x in N:
				var c := at(type, x, y, z)
				if c < 0: continue
				var rgb: Array = data().palette[c]
				var col := Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
				var px := (x - z + N - 1) * 2
				var py := (x + z) + (N - 1 - y) * 2
				for f in [[px, py, 4, 2, 1.0], [px, py + 2, 2, 2, 0.88], [px + 2, py + 2, 2, 2, 0.68]]:
					img.fill_rect(Rect2i(f[0], f[1], f[2], f[3]), Color(col.r * f[4], col.g * f[4], col.b * f[4]))
	_icons[id] = ImageTexture.create_from_image(img)
	return _icons[id]
