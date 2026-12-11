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
	_move_axis(0, vel.x * dt)
	_move_axis(2, vel.z * dt)
	# step up onto low ledges (only from the ground)
	if hit_wall and step_height > 0.0 and was_ground:
		var try_pos := Vector3(before.x, before.y + step_height, before.z)
		if hits_at(try_pos).is_empty():
			var saved := pos
			var saved_vel := vel
			pos = try_pos
			hit_wall = false
			_move_axis(0, saved_vel.x * dt)
			_move_axis(2, saved_vel.z * dt)
			if hit_wall:
				pos = saved
				vel = saved_vel
				hit_wall = true
			else:
				vel.x = saved_vel.x
				vel.z = saved_vel.z
				_move_axis(1, -step_height)   # settle back down onto the step

func _move_axis(axis: int, d: float) -> void:
	if d == 0.0:
		return
	pos[axis] += d
	var hits := hits_at(pos)
	if hits.is_empty():
		if axis == 1: on_ground = false
		return
	const EPS := 0.001
	for b: AABB in hits:
		match axis:
			0: pos.x = min(pos.x, b.position.x - half_w - EPS) if d > 0 else max(pos.x, b.end.x + half_w + EPS)
			2: pos.z = min(pos.z, b.position.z - half_w - EPS) if d > 0 else max(pos.z, b.end.z + half_w + EPS)
			1: pos.y = max(pos.y, b.end.y) if d < 0 else min(pos.y, b.position.y - height - EPS)
	if axis == 1:
		on_ground = d < 0
		vel.y = 0.0
	else:
		hit_wall = true
		vel[axis] = 0.0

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
