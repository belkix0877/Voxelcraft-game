class_name RainCover
extends RefCounted
## What shelters the land about you: how high the topmost roof, ground or water stands in every column near the player, as a
## little picture the drops' shader looks into (world/rain.gdshader). So rain, snow and dust fall outside and are seen from
## indoors, through any door or window, and never fall in a room. Leaves don't count: they drip.
## It is redrawn a row at a time (two at 30 frames a second), a whole one in under a second.

const N := 44                            # columns each way
const ROWS := 1                          # a frame, at 60 a second
const UP := 24                           # how far above your eyes a roof is looked for
const DOWN := 18
const NEAR := 12                         # blocks: open ground this close is what you'd see through a window

var texture: ImageTexture
var at := Vector4.ZERO                   # the picture's corner (x, z), its size, and 1 once there is one
var open := 0                            # columns near you that lie under the sky, about level with you
var _tops := PackedFloat32Array()
var _corner := Vector2i.ZERO
var _eye := Vector3.ZERO
var _row := N
var _open := 0

func update(world: VoxelWorld, eye: Vector3, rows := ROWS) -> void:
	for i in rows:
		if _row >= N:
			_row = 0
			_open = 0
			_eye = eye
			_corner = Vector2i(floori(eye.x) - N / 2, floori(eye.z) - N / 2)
			_tops.resize(N * N)
		_scan(world, _row)
		_row += 1
		if _row >= N: _show()

func _show() -> void:
	open = _open
	at = Vector4(_corner.x, _corner.y, N, 1.0)
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RF, _tops.to_byte_array())
	if texture == null: texture = ImageTexture.create_from_image(img)
	else: texture.update(img)

func _scan(world: VoxelWorld, row: int) -> void:
	var z := _corner.y + row
	var cz := floori(z / 16.0)
	var from := clampi(floori(_eye.y) + UP, 1, Blocks.CH - 1)
	var to := maxi(floori(_eye.y) - DOWN, 0)
	var solid := Blocks.solid
	var wave := Blocks.wave
	var c: Chunk = null
	var had := 1 << 30
	for i in N:
		var x := _corner.x + i
		var cx := x >> 4
		if cx != had:
			c = world.get_chunk(cx, cz)
			had = cx
		var top := -1000.0
		if c != null and c.stage == Chunk.Stage.READY:
			var col := (x & 15) + (z & 15) * 16
			var h: int = c.heights[col]
			if h > from: top = h + 1
			else:
				var y := from
				var stop := maxi(h, to)
				while y > stop:
					var id: int = c.blocks[col + y * 256]
					if id != 0 and ((solid[id] == 1 and wave[id] != 2) or Blocks.is_liquid(id)): break
					y -= 1
				top = y + 1
			var dx := x + 0.5 - _eye.x
			var dz := z + 0.5 - _eye.z
			if top <= _eye.y + 3.0 and dx * dx + dz * dz < NEAR * NEAR: _open += 1
		_tops[row * N + i] = top

## how high it stands in this column, as the drops know it
func top(x: int, z: int) -> float:
	var i := x - int(at.x)
	var j := z - int(at.y)
	return _tops[j * N + i] if at.w > 0.0 and i >= 0 and j >= 0 and i < N and j < N else -1000.0
