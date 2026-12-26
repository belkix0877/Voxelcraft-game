class_name MobLight
## Approximate light at a point, for entities (mob shading) and spawning rules. The real light grid lives
## only inside the mesher, so this estimates it from data every chunk keeps:
##   sky light   — 15 in a column above its height map (highest opaque block); below it, 15 minus the
##                 distance to the nearest column that is open at that height (overhangs, cave mouths)
##   block light — max over nearby light sources (chunk.emitters) of (emit − manhattan distance)
## Neither sees walls, so light can leak a little through them; that is fine for shading and spawning.

const SKY_REACH := 6        # columns searched for open sky around a covered point

static var _ring_dx := PackedInt32Array()
static var _ring_dz := PackedInt32Array()
static var _ring_d := PackedInt32Array()

static func _rings() -> void:
	if not _ring_d.is_empty():
		return
	for d in range(1, SKY_REACH + 1):
		for dx in range(-d, d + 1):
			var rest := d - absi(dx)
			_ring_dx.append(dx); _ring_dz.append(rest); _ring_d.append(d)
			if rest != 0:
				_ring_dx.append(dx); _ring_dz.append(-rest); _ring_d.append(d)

## height map value at a world column, or 999 if the chunk isn't ready (counts as covered)
static func height_at(world: VoxelWorld, x: int, z: int) -> int:
	var c: Chunk = world.chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.stage != Chunk.Stage.READY:
		return 999
	return c.heights[(x & 15) + (z & 15) * Blocks.CS]

## true if the block at (x, y, z) sees the open sky straight up
static func open_sky(world: VoxelWorld, x: int, y: int, z: int) -> bool:
	return y > height_at(world, x, z)

## sky light 0..15 (not scaled by daylight)
static func sky(world: VoxelWorld, x: int, y: int, z: int) -> int:
	if y >= Blocks.CH:
		return 15
	if y > height_at(world, x, z):
		return 15
	_rings()
	for i in _ring_d.size():
		var cx := x + _ring_dx[i]
		var cz := z + _ring_dz[i]
		if y > height_at(world, cx, cz):
			return 15 - _ring_d[i]
	return 0

## block light 0..15 from light sources (torches, lava, glowing blocks) in the chunks within reach
static func block(world: VoxelWorld, x: int, y: int, z: int) -> int:
	var best := 0
	var pcx := x >> 4
	var pcz := z >> 4
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = world.chunks.get(Vector2i(pcx + dx, pcz + dz))
			if c == null or c.stage != Chunk.Stage.READY or c.emitters.is_empty():
				continue
			# skip chunks whose footprint is out of reach
			var x0 := c.cx * Blocks.CS
			var z0 := c.cz * Blocks.CS
			var ddx := maxi(0, maxi(x0 - x, x - (x0 + 15)))
			var ddz := maxi(0, maxi(z0 - z, z - (z0 + 15)))
			if ddx + ddz >= 15:
				continue
			for i in c.emitters:
				var ey := i >> 8
				var dy := absi(ey - y)
				if dy >= 15:
					continue
				var id := c.blocks[i]
				var e := Blocks.light_of(id, c.meta[i]) if id == Blocks.SKYGLASS else Blocks.emit[id]
				var dist := dy + absi(x0 + (i & 15) - x) + absi(z0 + ((i >> 4) & 15) - z)
				var l := e - dist
				if l > best:
					best = l
					if best >= 14:
						return best
	return best

## what the web version called effective light: max(block, sky × daylight), 0..15
static func effective(world: VoxelWorld, x: int, y: int, z: int, daylight: float) -> int:
	var b := block(world, x, y, z)
	if b >= 15:
		return b
	return maxi(b, roundi(sky(world, x, y, z) * daylight))
