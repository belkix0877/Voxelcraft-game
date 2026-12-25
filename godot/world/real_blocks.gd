class_name RealBlocks
extends RefCounted
## The Realistic preset's own block pictures: 128 px with a height for every point, so bricks, boards and bark have true
## relief (world/rich.gdshaderinc, DEEP). Painted by tools/paint_blocks_real.py, put together by tools/build_blocks_real.py.
## A tile that isn't here keeps its 64 px picture, with its light and dark parts for a relief. Loaded only by that preset.

## tile -> how deep its deepest point lies, in blocks. In the order of the picture: after a change run build_blocks_real.py
const TILES := {
	"stone": 0.028,
	"bricks": 0.026,
	"oak_planks": 0.03,
	"oak_log": 0.03,
	"dirt": 0.035,
	"sand": 0.01,
	"grass_top": 0.02,
	"grass_side": 0.03,
	"cobble": 0.04,
	"gravel": 0.03,
	"birch_log": 0.015,
	"pine_log": 0.035,
	"oak_log_top": 0.012,
	"birch_log_top": 0.012,
	"pine_log_top": 0.012,
	"birch_planks": 0.03,
	"pine_planks": 0.03,
	"stonebrick": 0.026,
	"sandstone_side": 0.018,
	"sandstone_top": 0.01,
	"snow": 0.01,
	"coal_ore": 0.028,
	"iron_ore": 0.028,
	"gold_ore": 0.028,
	"diamond_ore": 0.028,
	"snow_side": 0.03,
	"mossy_cobble": 0.04,
	"basalt_side": 0.02,
	"basalt_top": 0.016,
	"clay": 0.012,
	"furnace_side": 0.024,
	"ashstone": 0.03,
	"voidstone": 0.028,
}
const PICTURE := "res://assets/textures/blocks_real.png"
const SIZE := 128
const DEEPEST := 0.1        # what 255 in the lookup's green stands for (rich.gdshaderinc)

static var _pictures: Texture2DArray
static var _which: ImageTexture

## gives a material what terrain_real.gdshader reads
static func dress(m: ShaderMaterial) -> void:
	if _pictures == null: _load()
	m.set_shader_parameter("real_blocks", _pictures)
	m.set_shader_parameter("real_which", _which)

static func _load() -> void:
	var sheet := (load(PICTURE) as Texture2D).get_image()
	var layers: Array[Image] = []
	for i in TILES.size():
		var im := sheet.get_region(Rect2i(0, i * SIZE, SIZE, SIZE))
		im.generate_mipmaps()
		layers.append(im)
	_pictures = Texture2DArray.new()
	_pictures.create_from_images(layers)
	_which = ImageTexture.create_from_image(lookup())

## 16 x 16, a pixel for each tile of the atlas: red its picture's number + 1 (0: none), green its depth
static func lookup() -> Image:
	var im := Image.create(16, 16, false, Image.FORMAT_RG8)
	var names: Array = Data.tiles.names
	var i := 0
	for tile: String in TILES:
		i += 1
		var at := names.find(tile)
		im.set_pixel(at % 16, at / 16, Color8(i, roundi(float(TILES[tile]) / DEEPEST * 255.0), 0))
	return im
