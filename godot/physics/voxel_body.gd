class_name VoxelBody
extends RefCounted
## Axis-aligned box movement against the block world, shared by mobs, dropped items and arrows
## (the player has its own copy in player.gd with sneak and coyote-time rules on top).
##
##   var body := VoxelBody.new(world, 0.3, 1.8)   # half width, height; position = feet centre
##   body.pos = Vector3(...); body.vel = Vector3(...)
##   body.step(dt, gravity)                       # moves, collides, sets on_ground / hit_wall
##
## Chunks that are not loaded count as solid, so nothing falls through the world while it streams in.

var world: VoxelWorld
var half_w := 0.3
var height := 1.8
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var on_ground := false
var hit_wall := false          # blocked horizontally during the last step (mobs use it to jump)
var in_liquid := false         # feet in water or lava
var liquid_id := 0
var step_height := 0.0         # auto step-up for walkers (e.g. 0.6 lets mobs climb slabs)

func _init(w: VoxelWorld, hw := 0.3, h := 1.8) -> void:
	world = w
	half_w = hw
	height = h

func aabb() -> AABB:
	return AABB(Vector3(pos.x - half_w, pos.y, pos.z - half_w), Vector3(half_w * 2, height, half_w * 2))

## moves by vel*dt with gravity (pass 0 for none), resolving collisions axis by axis
func step(dt: float, gravity := 28.0, terminal := 40.0) -> void:
	var feet_id := world.get_block(floori(pos.x), floori(pos.y + 0.1), floori(pos.z))
	in_liquid = Blocks.model[feet_id] == Blocks.M_LIQUID
	liquid_id = feet_id if in_liquid else 0
	vel.y = max(vel.y - gravity * dt, -terminal)
	hit_wall = false
	var was_ground := on_ground
	_move_axis(1, vel.y * dt)
	var before := pos
	var want := vel                       # before a wall zeroes a component
	_move_axis(0, vel.x * dt)
	_move_axis(2, vel.z * dt)
	# step up onto low ledges (only from the ground)
	if hit_wall and step_height > 0.0 and was_ground:
		var try_pos := Vector3(before.x, before.y + step_height, before.z)
		if not blocked_at(try_pos):
			var saved := pos
			var saved_vel := vel
			pos = try_pos
			hit_wall = false
			_move_axis(0, want.x * dt)
			_move_axis(2, want.z * dt)
			if hit_wall:
				pos = saved
				vel = saved_vel
				hit_wall = true
			else:
				vel.x = want.x
				vel.z = want.z
				_move_axis(1, -step_height)   # settle back down onto the step

func _move_axis(axis: int, d: float) -> void:
	if d == 0.0:
		return
	# where it stood before: a block it's already inside (you built one into it) doesn't stop it rising or going
	# sideways, or the far side of that block would throw it under the floor or through a wall. Falling still puts it on top
	var ox0 := pos.x - half_w
	var ox1 := pos.x + half_w
	var oy0 := pos.y
	var oy1 := pos.y + height
	var oz0 := pos.z - half_w
	var oz1 := pos.z + half_w
	var free_inside := axis != 1 or d > 0.0
	pos[axis] += d
	# resolve against every solid block box the moved body overlaps (no allocations: this runs for
	# every mob, drop and arrow on every tick)
	const EPS := 0.001
	var ax0 := pos.x - half_w
	var ax1 := pos.x + half_w
	var ay0 := pos.y
	var ay1 := pos.y + height
	var az0 := pos.z - half_w
	var az1 := pos.z + half_w
	var hit := false
	var np := pos
	for z in range(floori(az0), floori(az1) + 1):
		for x in range(floori(ax0), floori(ax1) + 1):
			var c: Chunk = world.chunks.get(Vector2i(x >> 4, z >> 4))
			var ready := c != null and c.stage == Chunk.Stage.READY
			var col := (x & 15) + (z & 15) * Blocks.CS
			for y in range(floori(ay0), floori(ay1) + 1):
				var id := 0
				if y < 0:
					id = Blocks.BEDROCK
				elif y >= Blocks.CH:
					continue
				elif not ready:
					id = Blocks.STONE     # unloaded ground holds things up while it streams in
				else:
					id = c.blocks[col + y * Blocks.AREA]
				if Blocks.solid[id] == 0:
					continue
				var o := id * 6
				var bx0 := x + Blocks.box[o]
				var by0 := y + Blocks.box[o + 1]
				var bz0 := z + Blocks.box[o + 2]
				var bx1 := x + Blocks.box[o + 3]
				var by1 := y + Blocks.box[o + 4]
				var bz1 := z + Blocks.box[o + 5]
				if Blocks.shape[id] == Blocks.S_DOOR:   # doors follow their open/closed meta
					var db := Blocks.box_of(id, c.meta[col + y * Blocks.AREA])
					bx0 = x + db[0]; by0 = y + db[1]; bz0 = z + db[2]; bx1 = x + db[3]; by1 = y + db[4]; bz1 = z + db[5]
				if ax1 <= bx0 or ax0 >= bx1 or ay1 <= by0 or ay0 >= by1 or az1 <= bz0 or az0 >= bz1:
					continue
				if free_inside and ready and y >= 0 and ox1 > bx0 + EPS and ox0 < bx1 - EPS and oy1 > by0 + EPS and oy0 < by1 - EPS and oz1 > bz0 + EPS and oz0 < bz1 - EPS:
					continue
				hit = true
				match axis:
					0: np.x = min(np.x, bx0 - half_w - EPS) if d > 0 else max(np.x, bx1 + half_w + EPS)
					2: np.z = min(np.z, bz0 - half_w - EPS) if d > 0 else max(np.z, bz1 + half_w + EPS)
					1: np.y = max(np.y, by1) if d < 0 else min(np.y, by0 - height - EPS)
	if not hit:
		if axis == 1: on_ground = false
		return
	pos = np
	if axis == 1:
		on_ground = d < 0
		vel.y = 0.0
	else:
		hit_wall = true
		vel[axis] = 0.0

## true if a body standing at p would overlap a solid block (no allocations)
func blocked_at(p: Vector3) -> bool:
	var ax0 := p.x - half_w
	var ax1 := p.x + half_w
	var az0 := p.z - half_w
	var az1 := p.z + half_w
	for z in range(floori(az0), floori(az1) + 1):
		for x in range(floori(ax0), floori(ax1) + 1):
			var c: Chunk = world.chunks.get(Vector2i(x >> 4, z >> 4))
			var ready := c != null and c.stage == Chunk.Stage.READY
			var col := (x & 15) + (z & 15) * Blocks.CS
			for y in range(floori(p.y), floori(p.y + height) + 1):
				var id := 0
				if y < 0: id = Blocks.BEDROCK
				elif y >= Blocks.CH: continue
				elif not ready: id = Blocks.STONE
				else: id = c.blocks[col + y * Blocks.AREA]
				if Blocks.solid[id] == 0:
					continue
				var bb := Blocks.box_of(id, c.meta[col + y * Blocks.AREA]) if (ready and Blocks.shape[id] == Blocks.S_DOOR) else Blocks.box.slice(id * 6, id * 6 + 6)
				if ax1 <= x + bb[0] or ax0 >= x + bb[3] \
						or p.y + height <= y + bb[1] or p.y >= y + bb[4] \
						or az1 <= z + bb[2] or az0 >= z + bb[5]:
					continue
				return true
	return false

## the solid block boxes overlapping a body standing at p
func hits_at(p: Vector3) -> Array:
	var hits := []
	var me := AABB(Vector3(p.x - half_w, p.y, p.z - half_w), Vector3(half_w * 2, height, half_w * 2))
	for y in range(floori(p.y), floori(p.y + height) + 1):
		for z in range(floori(p.z - half_w), floori(p.z + half_w) + 1):
			for x in range(floori(p.x - half_w), floori(p.x + half_w) + 1):
				var id := world.get_block(x, y, z)
				if y >= 0 and y < Blocks.CH and not world.is_ready_at(x, z): id = Blocks.STONE
				if Blocks.solid[id] == 0: continue
				var o := id * 6
				var b := AABB(Vector3(x + Blocks.box[o], y + Blocks.box[o + 1], z + Blocks.box[o + 2]),
					Vector3(Blocks.box[o + 3] - Blocks.box[o], Blocks.box[o + 4] - Blocks.box[o + 1], Blocks.box[o + 5] - Blocks.box[o + 2]))
				if me.intersects(b): hits.append(b)
	return hits
