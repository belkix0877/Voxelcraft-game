class_name FishModels
extends RefCounted
## Fish, the hand line, its float and the worm as small voxel models (assets/fish.json, made by tools/paint_fish.py). One model
## serves the water, the hand, a drop and the slot's picture; the colours sit in the atlas as the trophies' do
## (TrophyModels), so whatever draws an item can draw one of these. A model's nose looks to -z.

const FILE := "res://assets/fish.json"
const CELL := 246                # keep in step with FISH_COLOURS in tools/build_atlas_hd.py

static var _data := {}
static var _icons := {}
static var _by_id := {}

static func data() -> Dictionary:
	if _data.is_empty(): _data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data

## an item's model, "" for all the other items
static func of(id: int) -> String:
	if _by_id.is_empty():
		var names := {"HAND_LINE": "line", "WORM": "worm", "BROOK_TROUT": "trout", "SILVER_PERCH": "perch", "GLASSEYE": "glasseye", "COOKED_FISH": "cooked", "AMBER_ROD": "rod",
			"MUD_CARP": "carp", "REEDPIKE": "reedpike", "SUNFIN": "sunfin", "STORMBACK": "stormback", "SANDLING": "pebble",
			"FROSTLING": "frostling", "OLD_BOOT": "boot", "TANGLED_WEED": "weed", "CREEL": "creel"}
		for k in names: _by_id[int(Data.item_ids.get(k, -1))] = names[k]
	return _by_id.get(id, "")

static func at(m: Dictionary, x: int, y: int, z: int) -> int:
	if x < 0 or y < 0 or z < 0 or x >= int(m.size[0]) or y >= int(m.size[1]) or z >= int(m.size[2]): return -1
	return TrophyModels.LETTERS.find(String(m.layers[y])[z * int(m.size[0]) + x])

## the model `long` from nose to tail (or as high, if it's higher than long), its middle at nought; only the voxels from
## z0 up to z1 if given, those with z0's edge at nought, for a part that turns there
static func mesh(name: String, long: float, z0 := -1, z1 := -1) -> ArrayMesh:
	var m: Dictionary = data().models[name]
	var w := int(m.size[0]); var h := int(m.size[1]); var l := int(m.size[2])
	var s := long / maxi(l, h)
	var from := maxi(z0, 0)
	var to := l if z1 < 0 else z1
	var mid := Vector3(w * 0.5, h * 0.5, l * 0.5 if z0 < 0 else float(z0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in h:
		for z in range(from, to):
			for x in w:
				var c := at(m, x, y, z)
				if c < 0: continue
				var uv := Vector2((CELL % 16) * 64 + (c % 32) * 2 + 1, (CELL / 16) * 64 + (c / 32) * 2 + 1) / 1024.0
				var own := 0.4 if data().shine.has(float(c)) else 1.0      # (alpha: how much of its light comes from outside)
				for f in 6:
					var d: Vector3i = TrophyModels.DIRS[f]
					if at(m, x + d.x, y + d.y, z + d.z) >= 0 and z + d.z >= from and z + d.z < to: continue
					for k in [0, 2, 1, 0, 3, 2]:
						var shade: float = [0.86, 0.86, 1.0, 0.6, 0.78, 0.78][f]
						st.set_color(Color(shade, shade, shade, own))
						st.set_uv(uv)
						st.add_vertex((Vector3(x, y, z) + TrophyModels.CORNERS[f][k] - mid) * s)
	return st.commit()

## the rod as an item lies as tools do in their pictures, its grip low on the left, but longer than its square
const ROD_LONG := 2.3
const ROD_MID := Vector3(0.52, 1.02, 0)
static func rod_tip() -> Vector3:
	return ROD_MID + Vector3(1, 1, 0).normalized() * ROD_LONG * 0.5

## as whatever holds or drops an item wants it: one high, its foot at y = 0, a fish on its side to you
static func item_mesh(id: int, size := 1.0) -> Mesh:
	var name := of(id)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m: Dictionary = data().models[name]
	var tall: float = float(m.size[1]) / maxi(int(m.size[1]), int(m.size[2]))
	if name == "rod": st.append_from(mesh(name, size * ROD_LONG), 0, Transform3D(Basis(Vector3.BACK, PI * 0.25) * Basis(Vector3.UP, -PI * 0.5), ROD_MID * size))
	else: st.append_from(mesh(name, size), 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, tall * 0.5 * size, 0)))
	return st.commit()

## an old one on its board: a dark plank with two pins, the fish over it, nose to the left as you look at its front (+z)
static func mounted(kind: String, size: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(-0.72, 0.0, -0.22) * size, Vector3(0.72, 0.12, 0.22) * size, WOOD)
	_box(st, Vector3(-0.66, 0.12, -0.16) * size, Vector3(0.66, 0.18, 0.16) * size, PALE)
	for x in [-0.28, 0.24]: _box(st, Vector3(x - 0.03, 0.18, -0.03) * size, Vector3(x + 0.03, 0.68, 0.03) * size, BRASS)
	var m: Dictionary = data().models[kind]
	var long := 1.5 * size
	st.append_from(mesh(kind, long), 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.46 * size + long * 0.5 * float(m.size[1]) / float(m.size[2]), 0)))
	return st.commit()

const WOOD := Color8(84, 58, 38)
const PALE := Color8(128, 92, 58)
const BRASS := Color8(214, 160, 62)

## the palette's nearest to a colour: where that is in the atlas
static func _nearest(c: Color) -> Vector2:
	var best := 0
	var off := INF
	var pal: Array = data().palette
	for i in pal.size():
		var d := Vector3(pal[i][0], pal[i][1], pal[i][2]).distance_squared_to(Vector3(c.r8, c.g8, c.b8))
		if d < off: off = d; best = i
	return Vector2((CELL % 16) * 64 + (best % 32) * 2 + 1, (CELL / 16) * 64 + (best / 32) * 2 + 1) / 1024.0

static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, c: Color) -> void:
	var uv := _nearest(c)
	for f in 6:
		var shade: float = [0.86, 0.86, 1.0, 0.6, 0.78, 0.78][f]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(Color(shade, shade, shade))
			st.set_uv(uv)
			st.add_vertex(lo + TrophyModels.CORNERS[f][k] * (hi - lo))

static func mounted_icon() -> Texture2D:
	if _icons.has(-1): return _icons[-1]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(3, 48, 58, 7), WOOD)
	img.fill_rect(Rect2i(6, 45, 52, 3), PALE)
	for x in [20, 41]: img.fill_rect(Rect2i(x, 28, 3, 17), BRASS)
	var m: Dictionary = data().models.carp
	var l := int(m.size[2]); var h := int(m.size[1])
	var k := 60.0 / l
	for py in 64:
		for px in 64:
			var z := floori((px - 2) / k); var y := floori((40 - py) / k)
			for x in int(m.size[0]):
				var c := at(m, x, y, z)
				if c < 0: continue
				var rgb: Array = data().palette[c]
				img.set_pixel(px, py, Color8(int(rgb[0]), int(rgb[1]), int(rgb[2])) * Color(1.0 - 0.07 * x, 1.0 - 0.07 * x, 1.0 - 0.07 * x))
				break
	_icons[-1] = ImageTexture.create_from_image(img)
	return _icons[-1]

## its picture for a slot: seen from its side, a fish and a worm nose up to the left
static func icon(id: int) -> Texture2D:
	if _icons.has(id): return _icons[id]
	var m: Dictionary = data().models[of(id)]
	var n := 64
	var short := 0.55 if of(id) == "rod" else 1.0      # (all of a rod's length, and it would be a hair)
	var l := float(m.size[2]) * short; var h := float(m.size[1])
	var lie := 0.6 if l > h and of(id) != "creel" else 0.0
	if of(id) == "rod": lie = -PI * 0.25
	var k := (n - 4) / ((l * cos(lie) + h * absf(sin(lie))) if l > h else maxf(h, l))
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for py in n:
		for px in n:
			var p := (Vector2(px + 0.5, py + 0.5) - Vector2(n, n) * 0.5).rotated(-lie) / k
			var z := floori(((-p.x if lie < 0.0 else p.x) + l * 0.5) / short)
			var y := floori(h * 0.5 - p.y)
			for x in int(m.size[0]):
				var c := at(m, x, y, z)
				if c < 0: continue
				var rgb: Array = data().palette[c]
				var lit := 1.0 - 0.07 * x + (0.1 if at(m, x, y + 1, z) < 0 else 0.0)
				img.set_pixel(px, py, Color(minf(1.0, rgb[0] / 255.0 * lit), minf(1.0, rgb[1] / 255.0 * lit), minf(1.0, rgb[2] / 255.0 * lit)))
				break
	_icons[id] = ImageTexture.create_from_image(img)
	return _icons[id]
