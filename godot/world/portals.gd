class_name Portals
## Portals between dimensions (ported from legacy-web/game/js/17_game.js lightPortal, collapsePortalsNear,
## findPortalNear, buildPortal, arrivalGround):
##   light()        an Ember Striker on a basalt frame makes an Ember Portal, a Rift Key on an ember brick
##                  frame makes a Rift: any rectangular opening from 2 wide × 3 tall up to MAX × MAX
##                  (frame corners optional). Portal blocks carry the plane in meta bit 0
##                  (0: the sheet runs along x, 1: along z).
##   collapse_near()  breaking a frame (or anything next to a portal) collapses the connected sheet
##   find_near() / build() / arrival_ground()   where a traveller arrives in the other dimension

const MAX := 16                       # largest opening (web: 5 × 6)
const DIR6 := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

## air, or something that a portal may replace (tall grass, flowers, torches...) but not liquids
static func _open(world: VoxelWorld, p: Vector3i) -> bool:
	var id := world.get_block(p.x, p.y, p.z)
	return id == Blocks.AIR or (Blocks.replaceable[id] == 1 and not Blocks.is_liquid(id))

static func _at(s: Vector3i, axis: int, i: int, j: int) -> Vector3i:
	return Vector3i(s.x + (0 if axis else i), s.y + j, s.z + (i if axis else 0))

## lights the frame whose inside face was clicked (block + normal = the cell in front of that face).
## Returns true if a portal sheet was made.
static func light(world: VoxelWorld, block: Vector3i, normal: Vector3i, frame: int, portal: int) -> bool:
	if world.get_block(block.x, block.y, block.z) != frame:
		return false
	var s := block + normal
	if not _open(world, s):
		return false
	for axis in [0, 1]:
		# down to the frame's floor
		var y0 := 0
		while y0 > -MAX and _open(world, _at(s, axis, 0, y0 - 1)):
			y0 -= 1
		if world.get_block(_at(s, axis, 0, y0 - 1).x, _at(s, axis, 0, y0 - 1).y, _at(s, axis, 0, y0 - 1).z) != frame:
			continue
		# along the floor to both sides, then up the left side
		var i0 := 0
		while i0 > -MAX and _open(world, _at(s, axis, i0 - 1, y0)):
			i0 -= 1
		var i1 := 0
		while i1 < MAX and _open(world, _at(s, axis, i1 + 1, y0)):
			i1 += 1
		var j1 := y0
		while j1 < y0 + MAX + 1 and _open(world, _at(s, axis, i0, j1 + 1)):
			j1 += 1
		var w := i1 - i0 + 1
		var h := j1 - y0 + 1
		if w < 2 or w > MAX or h < 3 or h > MAX:
			continue
		var ok := true
		for i in range(i0 - 1, i1 + 2):
			for j in range(y0 - 1, j1 + 2):
				var side := i < i0 or i > i1
				var cap := j < y0 or j > j1
				if side and cap:
					continue          # corners don't matter
				var q := _at(s, axis, i, j)
				if side or cap:
					if world.get_block(q.x, q.y, q.z) != frame:
						ok = false
				elif not _open(world, q):
					ok = false
				if not ok:
					break
			if not ok:
				break
		if not ok:
			continue
		for i in range(i0, i1 + 1):
			for j in range(y0, j1 + 1):
				var q := _at(s, axis, i, j)
				world.set_block(q.x, q.y, q.z, portal, axis)
		return true
	return false

## after the block at p changed: any portal sheet touching it collapses. Returns blocks removed.
static func collapse_near(world: VoxelWorld, p: Vector3i) -> int:
	var removed := 0
	for d: Vector3i in DIR6:
		var q := p + d
		var id := world.get_block(q.x, q.y, q.z)
		if not Dims.is_portal(id):
			continue
		var todo: Array[Vector3i] = [q]
		var n := 0
		while not todo.is_empty() and n < MAX * MAX * 2:
			var c: Vector3i = todo.pop_back()
			if world.get_block(c.x, c.y, c.z) != id:
				continue
			world.set_block(c.x, c.y, c.z, Blocks.AIR)
			n += 1
			for e: Vector3i in DIR6:
				todo.append(c + e)
		removed += n
		Events.emit_event("sfx", {"name": "fizz", "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
	return removed

## the portal of this kind nearest to (x0, z0) within r blocks: {pos: Vector3i (a bottom block of the
## sheet), axis: int} or {} — reads the loaded chunks' block arrays directly (fast)
static func find_near(world: VoxelWorld, x0: int, z0: int, id: int, r: int) -> Dictionary:
	var best := {}
	var best_d := 1 << 30
	for cz in range((z0 - r) >> 4, ((z0 + r) >> 4) + 1):
		for cx in range((x0 - r) >> 4, ((x0 + r) >> 4) + 1):
			var c: Chunk = world.chunks.get(Vector2i(cx, cz))
			if c == null or c.stage != Chunk.Stage.READY:
				continue
			var i := c.blocks.find(id)
			while i >= 0:
				var lx := i & 15
				var lz := (i >> 4) & 15
				var y := i >> 8
				var x := cx * 16 + lx
				var z := cz * 16 + lz
				if absi(x - x0) <= r and absi(z - z0) <= r and (y == 0 or c.blocks[i - Blocks.AREA] != id):
					var d := (x - x0) * (x - x0) + (z - z0) * (z - z0)
					if d < best_d:
						best_d = d
						best = {"pos": Vector3i(x, y, z), "axis": c.meta[i] & 1}
				i = c.blocks.find(id, i + 1)
	return best

## builds a 4 × 5 frame with a 2 × 3 opening facing +z, standing on g, with a small landing in front and
## behind; returns {pos, axis}
static func build(world: VoxelWorld, g: Vector3i, frame: int, portal: int, dim: String) -> Dictionary:
	var floor_id := Dims.floor_block(dim)
	for dz in range(-2, 3):
		for i in range(-2, 4):
			if Blocks.solid[world.get_block(g.x + i, g.y - 1, g.z + dz)] == 0:
				world.set_block(g.x + i, g.y - 1, g.z + dz, floor_id)
			if dz != 0:
				for j in range(0, 4):
					world.set_block(g.x + i, g.y + j, g.z + dz, Blocks.AIR)
	for i in range(-1, 3):
		for j in range(-1, 4):
			var edge := i == -1 or i == 2 or j == -1 or j == 3
			world.set_block(g.x + i, g.y + j, g.z, frame if edge else portal, 0)
	return {"pos": g, "axis": 0}

## solid, dry ground with three blocks of headroom near (x0, z0) (the feet cell is returned); in the
## void or over a lava sea, a small platform is made
static func arrival_ground(world: VoxelWorld, x0: int, z0: int, dim: String) -> Vector3i:
	for r in 15:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var x := x0 + dx
				var z := z0 + dz
				if not world.is_ready_at(x, z):
					continue
				var c: Chunk = world.get_chunk(x >> 4, z >> 4)
				for y in range(mini(c.top, Blocks.CH - 4), 2, -1):
					var id := world.get_block(x, y, z)
					if id == Blocks.AIR or Blocks.replaceable[id] == 1 or Blocks.solid[id] == 0:
						continue
					if id == Blocks.LAVA or Items.is_leaves(id) or world.get_block(x, y + 1, z) != Blocks.AIR \
							or world.get_block(x, y + 2, z) != Blocks.AIR or world.get_block(x, y + 3, z) != Blocks.AIR:
						break
					return Vector3i(x, y + 1, z)
	var y := Dims.LAVA_Y + 10 if dim == Dims.EMBER else (roundi(40.0 * Dims.VS) if dim == Dims.SKY else Blocks.SEA + 4)
	var pad := Dims.floor_block(dim)
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			world.set_block(x0 + dx, y - 1, z0 + dz, pad)
			for k in 5:
				world.set_block(x0 + dx, y + k, z0 + dz, Blocks.AIR)
	return Vector3i(x0, y, z0)
