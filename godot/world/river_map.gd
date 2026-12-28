class_name RiverMap
extends RefCounted
## Which way the rivers round you run, as a picture for the water's shader (water_common.gdshaderinc): the same
## WorldGen.river_way that carries you and what floats, so what you see is what pushes you. A dot each three blocks,
## going round and round as you move; new dots are looked up a few at a time, so it never costs a frame.

const MAP := 128
const DOT := 3
const REACH := MAP * DOT * 0.5          # blocks; the shader lets it fade out before that
const EACH_FRAME := 192                 # dots (1 to 6 microseconds each)

var world: VoxelWorld
var _img: Image
var _tex: ImageTexture
var _at := Vector2i(1 << 20, 0)
var _todo: Array = []         # the furthest first: taken from the end
var _on := false

func _init(w: VoxelWorld) -> void:
	world = w
	_img = Image.create(MAP, MAP, false, Image.FORMAT_RGH)
	_tex = ImageTexture.create_from_image(_img)

func tell(eye: Vector3, overworld: bool) -> void:
	if world == null: return
	if overworld != _on:
		_on = overworld
		world.set_river_map(_tex, _on)
	if not _on: return
	var c := Vector2i(floori(eye.x / DOT), floori(eye.z / DOT))
	if c != _at: _move(c)
	if _todo.is_empty(): return
	for i in mini(EACH_FRAME, _todo.size()):
		var d: Vector2i = _todo.pop_back()
		var w := world.gen.river_way((d.x + 0.5) * DOT, (d.y + 0.5) * DOT)
		_img.set_pixel(posmod(d.x, MAP), posmod(d.y, MAP), Color(w.x, w.y, 0.0))
	_tex.update(_img)

func _covers(c: Vector2i, d: Vector2i) -> bool:
	return d.x >= c.x - MAP / 2 and d.x < c.x + MAP / 2 and d.y >= c.y - MAP / 2 and d.y < c.y + MAP / 2

func _move(c: Vector2i) -> void:
	var was := _at
	_at = c
	_todo = _todo.filter(func(d): return _covers(c, d))
	var fresh := maxi(absi(c.x - was.x), absi(c.y - was.y)) >= MAP / 2
	var new: Array = []
	if fresh:
		_img.fill(Color(0, 0, 0))
		_todo.clear()
		for y in range(c.y - MAP / 2, c.y + MAP / 2):
			for x in range(c.x - MAP / 2, c.x + MAP / 2): new.append(Vector2i(x, y))
		new.sort_custom(func(a, b): return (a - c).length_squared() > (b - c).length_squared())
	else:
		# only the strips it has come to
		for y in range(c.y - MAP / 2, c.y + MAP / 2):
			for x in _news(c.x, was.x): new.append(Vector2i(x, y))
		for y in _news(c.y, was.y):
			for x in range(c.x - MAP / 2, c.x + MAP / 2):
				if x >= was.x - MAP / 2 and x < was.x + MAP / 2: new.append(Vector2i(x, y))
		for d in new: _img.set_pixel(posmod(d.x, MAP), posmod(d.y, MAP), Color(0, 0, 0))      # (what stood there is from the other side)
	_todo = new + _todo      # what was still to do is nearer to you

func _news(now: int, was: int) -> Array:
	return range(was + MAP / 2, now + MAP / 2) if now > was else range(now - MAP / 2, was - MAP / 2)
