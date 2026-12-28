extends Control
## Draws an item or block icon from the texture atlas (nearest filtering). Cube-shaped blocks get a small
## isometric cube (top + two shaded sides); everything else is the flat atlas tile from Data.icon_tile().
##   var icon := preload("res://ui/item_icon.gd").new(); icon.item_id = 1

const ATLAS_PATH := Blocks.ATLAS
const COLS := 16
const CELL := Blocks.ATLAS_CELL
const GUTTER := Blocks.ATLAS_GUTTER
const TILE := Blocks.ATLAS_TILE
const ATLAS_PX := float(CELL * COLS)
const CUBE_MODELS := ["cube", "slab", "chest", "bed", "farmland"]

static var atlas: Texture2D

var item_id := 0:
	set(v):
		if v != item_id:
			item_id = v
			queue_redraw()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

static func get_atlas() -> Texture2D:
	if atlas == null:
		atlas = load(ATLAS_PATH) as Texture2D
	return atlas

## pixel rect of atlas tile t (the art inside its cell)
static func tile_region(t: int) -> Rect2:
	return Rect2((t % COLS) * CELL + GUTTER, (t / COLS) * CELL + GUTTER, TILE, TILE)

## an AtlasTexture for tile t (for TextureRects, buttons, toasts...)
static func tile_texture(t: int) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = get_atlas()
	a.region = tile_region(t)
	return a

static func is_cube_icon(id: int) -> bool:
	if not Data.is_block(id):
		return false
	var b: Dictionary = Data.blocks[id]
	return Data.item_tiles.get(id, -1) == -1 and CUBE_MODELS.has(String(b.get("model", "")))

func _draw() -> void:
	if item_id <= 0 or get_atlas() == null:
		return
	var s: float = min(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	if TrophyModels.is_one(item_id):
		draw_texture_rect(TrophyModels.icon(item_id), Rect2(o, Vector2(s, s)), false)
	elif FishModels.of(item_id) != "":
		draw_texture_rect(FishModels.icon(item_id), Rect2(o, Vector2(s, s)), false)
	elif is_cube_icon(item_id):
		_draw_cube(o, s)
	else:
		draw_texture_rect_region(atlas, Rect2(o, Vector2(s, s)), tile_region(Data.icon_tile(item_id)))

## isometric cube in a 48-unit box (same proportions as the web version's icons)
func _draw_cube(o: Vector2, s: float) -> void:
	var b: Dictionary = Data.blocks[item_id]
	var tex: Array = b.get("tex", [0, 0, 0, 0])
	var model := String(b.get("model", "cube"))
	var top: int = int(tex[0])
	var side: int = int(tex[1])
	var front: int = int(tex[3]) if bool(b.get("facing", false)) else side
	var yo := 0.0
	var hs := 1.0     # side height scale
	if model == "slab":
		yo = 6.0
		hs = 0.5
	elif model == "bed":
		yo = 5.0
		hs = 9.0 / 16.0
	var k := 22.0
	var h := 11.0
	var u := s / 48.0
	var p := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * u
	# left (front) face, right face, then the top
	_face(front, [p.call(2, 13 + yo), p.call(2 + k, 13 + h + yo), p.call(2 + k, 13 + h + k * hs + yo), p.call(2, 13 + k * hs + yo)], 0.78, hs)
	_face(side, [p.call(24, 24 + yo), p.call(24 + k, 24 - h + yo), p.call(24 + k, 24 - h + k * hs + yo), p.call(24, 24 + k * hs + yo)], 0.6, hs)
	_face(top, [p.call(24, 2 + yo), p.call(24 + k, 2 + h + yo), p.call(24, 2 + 2 * h + yo), p.call(2, 2 + h + yo)], 1.0, 1.0)

## points in order: image top-left, top-right, bottom-right, bottom-left
func _face(t: int, pts: Array, shade: float, v_scale: float) -> void:
	var r := tile_region(t)
	var u0 := r.position.x / ATLAS_PX
	var v0 := r.position.y / ATLAS_PX
	var u1 := (r.position.x + r.size.x) / ATLAS_PX
	var v1 := (r.position.y + r.size.y * v_scale) / ATLAS_PX
	var poly := PackedVector2Array([pts[0], pts[1], pts[2], pts[3]])
	var uvs := PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)])
	var c := Color(shade, shade, shade)
	draw_polygon(poly, PackedColorArray([c, c, c, c]), uvs, atlas)
