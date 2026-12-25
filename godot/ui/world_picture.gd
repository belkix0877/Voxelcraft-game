class_name WorldPicture
extends RefCounted
## The small picture on a world's card: the view from where you last stood, taken each time the pause menu opens (saving
## and quitting goes through it) and kept in the world's own folder.

const FILE := "picture.jpg"
const SIZE := Vector2i(400, 225)

static func path(id: String) -> String:
	return "%s/%s/%s" % [Game.WORLDS_DIR, id, FILE]

## the middle of a frame, cut to the card's shape and made small
static func small(img: Image) -> Image:
	var k := minf(float(img.get_width()) / SIZE.x, float(img.get_height()) / SIZE.y)
	var cut := Vector2i((Vector2(SIZE) * k).floor()).max(Vector2i.ONE)
	var out := img.get_region(Rect2i((img.get_size() - cut) / 2, cut))
	out.convert(Image.FORMAT_RGB8)
	out.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_TRILINEAR if cut.x > SIZE.x * 2 else Image.INTERPOLATE_BILINEAR)
	return out

## runs on a worker thread. A world deleted meanwhile stays deleted: the picture never makes its folder
static func store(img: Image, to: String) -> void:
	if not DirAccess.dir_exists_absolute(to.get_base_dir()): return
	if small(img).save_jpg(to + ".new", 0.86) == OK:
		DirAccess.rename_absolute(to + ".new", to)

## the whole frame made tiny: stretched over the window again, it is the world out of focus (ui/soft_view.gdshader)
static func soft(img: Image) -> Image:
	var out := img.duplicate() as Image
	if out.is_compressed(): out.decompress()
	out.convert(Image.FORMAT_RGB8)
	out.resize(160, clampi(roundi(160.0 * img.get_height() / img.get_width()), 16, 320), Image.INTERPOLATE_TRILINEAR)
	out.clear_mipmaps()
	return out

static func read(id: String) -> Texture2D:
	if not FileAccess.file_exists(path(id)): return null
	var img := Image.new()
	if img.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path(id))) != OK or img.is_empty(): return null
	return ImageTexture.create_from_image(img)
