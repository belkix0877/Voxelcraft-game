class_name MapSnow
extends RefCounted
## What a map needs to show the winter (world/map_snow.gdshaderinc): how warm each place on it is of itself, and how far
## the snow came. The warmth never changes, so it's worked out once and only added to at the edges as the map moves.

const DOTS := 64

var _img: Image
var _tex: ImageTexture
var _dot := 0                      # blocks to a dot of it, 32 or more
var _at := Vector2i.ZERO           # the dot in its middle
var _world: WeakRef = weakref(null)
var _told := Vector3(-9, -9, -9)
var worked := 0                    # (tests: dots worked out so far)

## before a map is drawn: at: the block in its middle, across: how many blocks it shows
func tell(mat: ShaderMaterial, at: Vector2, across: float, overworld: bool) -> void:
	var s := Seasons.current
	var year: bool = overworld and s != null and s.world != null and s.world.gen != null
	var lies := Vector3(snappedf(s.lies[0], 0.002), snappedf(s.lies[1], 0.002), 1.0) if year else Vector3(1, 1, 0)
	if lies != _told:
		_told = lies
		mat.set_shader_parameter("lies", lies)
	if not year: return
	var dot := 32
	while dot * (DOTS - 4) < across: dot *= 2
	var c := Vector2i(floori(at.x / dot), floori(at.y / dot))
	var fresh: bool = _world.get_ref() != s.world or dot != _dot
	if not fresh and c == _at: return
	if _img == null: _img = Image.create(DOTS, DOTS, false, Image.FORMAT_RF)
	var h := DOTS / 2
	for z in range(c.y - h, c.y + h):
		for x in range(c.x - h, c.x + h):
			if not fresh and x >= _at.x - h and x < _at.x + h and z >= _at.y - h and z < _at.y + h: continue
			_img.set_pixel(posmod(x, DOTS), posmod(z, DOTS), Color(s.world.gen.warmth_at((x + 0.5) * dot, (z + 0.5) * dot), 0, 0))
			worked += 1
	_at = c
	if _tex == null: _tex = ImageTexture.create_from_image(_img)
	else: _tex.update(_img)
	if fresh:
		_world = weakref(s.world)
		_dot = dot
		mat.set_shader_parameter("own_map", _tex)
		mat.set_shader_parameter("own_size", float(DOTS * dot))
		mat.set_shader_parameter("poles", 1.0 if s.world.gen_version >= 4 else 0.0)
