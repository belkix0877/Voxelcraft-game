class_name Cover
extends RefCounted
## Somewhere dry to stand: under a tree, an overhang, a roof. Creatures ask as the sky closes (Game.gloom).

const UP := 10                # how far up a crown or a roof still keeps the rain off
const TRIES := 7

## something stands between this block and the sky, not too far up
static func over(world: VoxelWorld, x: int, y: int, z: int) -> bool:
	for dy in range(1, UP + 1):
		if Blocks.solid[world.get_block(x, y + dy, z)] == 1:
			return true
	return false

static func covered(world: VoxelWorld, feet: Vector3) -> bool:
	return over(world, floori(feet.x), floori(feet.y + 0.1), floori(feet.z))

## a dry place it can walk to in a straight line, or its own feet when a few tries find none
static func find(world: VoxelWorld, feet: Vector3, reach: float) -> Vector3:
	for i in TRIES:
		var way := Vector2.from_angle(randf() * TAU)
		var far := randf_range(2.0, reach)
		var y := floori(feet.y + 0.1)
		var ok := true
		for s in range(1, int(far) + 1):           # up or down a block at a time, as it walks
			var x := floori(feet.x + way.x * s)
			var z := floori(feet.z + way.y * s)
			if _stands(world, x, y, z): pass
			elif _stands(world, x, y + 1, z): y += 1
			elif _stands(world, x, y - 1, z): y -= 1
			else:
				ok = false
				break
		if ok and over(world, floori(feet.x + way.x * int(far)), y, floori(feet.z + way.y * int(far))):
			return Vector3(feet.x + way.x * int(far), y, feet.z + way.y * int(far))
	return feet

static func _stands(world: VoxelWorld, x: int, y: int, z: int) -> bool:
	return Blocks.solid[world.get_block(x, y - 1, z)] == 1 and Blocks.solid[world.get_block(x, y, z)] == 0 \
		and Blocks.model[world.get_block(x, y, z)] != Blocks.M_LIQUID
