extends RefCounted
## Stage 7c: cave culling. The mesher splits each chunk into an upper part (from its lowest open-sky section up)
## and a lower part, and records which sides of each 16-block section connect through open cells. The world
## walks from the camera's section through connected sides only, never back against a direction already taken,
## and hides a part when no section of it with faces was reached.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

## stone to y 40, dirt to 43, grass at 44 (air from 45), bedrock at 0
func _flat_chunk(x: int, z: int) -> Chunk:
	var c := Chunk.new(x, z)
	for y in 45:
		var id := Blocks.STONE if y <= 40 else (Blocks.DIRT if y < 44 else Blocks.GRASS)
		if y == 0: id = Blocks.BEDROCK
		for zx in Blocks.AREA:
			c.blocks[zx + y * Blocks.AREA] = id
	for k in Blocks.AREA * 3:
		c.tints[k] = 120
	return c

func _carve(c: Chunk, x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> void:
	for y in range(y0, y1 + 1):
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				c.blocks[x + z * Blocks.CS + y * Blocks.AREA] = Blocks.AIR

## 3 × 3 flat chunks around (0, 0); carve(mid) shapes the centre one before the height maps are built
func _nine(carve: Callable) -> Array:
	var nine := []
	for i in 9:
		nine.append(_flat_chunk(i % 3 - 1, i / 3 - 1))
	carve.call(nine[4])
	for c in nine:
		c.finish_generation()
	return nine

## total area of a layer's quads, in block faces
func _area(arr) -> float:
	if arr == null:
		return 0.0
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var area := 0.0
	for q in verts.size() / 4:
		var v0 := verts[q * 4]
		area += (verts[q * 4 + 1] - v0).cross(verts[q * 4 + 3] - v0).length()
	return area

func test_split_parts_and_connectivity() -> String:
	# a sealed cave at y 20-23 (section 1) under flat ground
	var nine := _nine(func(c: Chunk): _carve(c, 4, 11, 20, 23, 4, 11))
	var parts := ChunkMesher.new(nine).build_parts()
	if int(parts["split"]) != 2: return "split at section %d, expected 2 (grass at y 44)" % int(parts["split"])
	var up: Array = parts["up"]
	var lo: Array = parts["lo"]
	if roundi(_area(up[0])) != 256: return "upper part has %.1f block faces, expected the 256 grass tops" % _area(up[0])
	if roundi(_area(lo[0])) != 256: return "lower part has %.1f block faces, expected the cave's 64 + 64 + 128" % _area(lo[0])
	if int(parts["faces"]) != 6: return "faces in sections %d, expected sections 1 and 2 (6)" % int(parts["faces"])
	var conn: PackedByteArray = parts["conn"]
	if conn.size() != ChunkMesher.SECTIONS * 6: return "connectivity has %d bytes" % conn.size()
	for e in 6:
		if conn[e] != 0: return "solid section 0 connects side %d" % e
		if conn[6 + e] != 0: return "the sealed cave in section 1 connects side %d (%d)" % [e, conn[6 + e]]
		var want := 0 if e == 3 else 55   # the air over the grass touches every side but the bottom
		if conn[12 + e] != want: return "section 2, side %d connects %d, expected %d" % [e, conn[12 + e], want]
		for s in range(3, ChunkMesher.SECTIONS):
			if conn[s * 6 + e] != 63: return "air section %d isn't fully open" % s
	# the joined mesh is both parts
	var whole := ChunkMesher.new(nine).build()
	if whole.size() != 4: return "build() gave %d layers" % whole.size()
	if roundi(_area(whole[0])) != 512: return "build() has %.1f block faces, expected 512" % _area(whole[0])
	return ""

## a wall of the same face running up through split_y is cut there, so each quad is all upper or all lower
func test_greedy_quads_stop_at_the_split() -> String:
	var nine := _nine(func(c: Chunk): _carve(c, 4, 11, 28, 36, 4, 11))
	var parts := ChunkMesher.new(nine).build_parts()
	if int(parts["split"]) != 2: return "split at section %d, expected 2" % int(parts["split"])
	var lo: Array = parts["lo"]
	var up: Array = parts["up"]
	if lo[0] == null or up[0] == null: return "the cave should have faces in both parts"
	for v in (lo[0][Mesh.ARRAY_VERTEX] as PackedVector3Array):
		if v.y > 32.0: return "a lower quad reaches y %.1f, above the split at 32" % v.y
	for v in (up[0][Mesh.ARRAY_VERTEX] as PackedVector3Array):
		if v.y < 32.0: return "an upper quad reaches down to y %.1f, below the split at 32" % v.y
	var whole := roundi(_area(lo[0]) + _area(up[0]))
	# grass 256, cave floor and ceiling 64 each, walls 4 × 8 × 9
	if whole != 256 + 128 + 288: return "the parts hold %d block faces, expected %d" % [whole, 256 + 128 + 288]
	return ""

# ── the search, in a small world ──

## 7 × 7 flat chunks around (0, 0) (render distance 2 searches 3 chunks out), with:
##   (1, 0): a shaft from the grass down to y 5, opening into a tunnel at y 4-7 running east
##   (2, 0): the tunnel's end (no opening of its own): a cave mouth seen from the surface
##   (-1, 0): a sealed cave at y 4-9
## Chunks (-1..2, 0) are meshed for real; the rest only get their connectivity.
func _world() -> VoxelWorld:
	var world := VoxelWorld.new(1)
	world.render_distance = 2
	tree.root.add_child(world)
	world._want_key = Vector3i(0, 0, world.render_distance)
	for z in range(-3, 4):
		for x in range(-3, 4):
			var c := _flat_chunk(x, z)
			if x == 1 and z == 0:
				_carve(c, 8, 9, 5, 44, 8, 9)
				_carve(c, 8, 15, 4, 7, 8, 9)
			elif x == 2 and z == 0:
				_carve(c, 0, 7, 4, 7, 8, 9)
			elif x == -1 and z == 0:
				_carve(c, 4, 11, 4, 9, 4, 11)
			c.finish_generation()
			c.stage = Chunk.Stage.READY
			c.dirty = false
			c.conn = ChunkMesher.connectivity(c)
			c.split = ChunkMesher.split_section(c)
			world.chunks[Vector2i(x, z)] = c
	for x in range(-1, 3):
		var nine := []
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				nine.append(world.chunks[Vector2i(x + dx, dz)])
		var parts := ChunkMesher.new(nine).build_parts()
		var c: Chunk = world.chunks[Vector2i(x, 0)]
		world._show_mesh(c, parts["up"], parts)
	return world

func _at(world: VoxelWorld, x: int) -> Chunk:
	return world.chunks[Vector2i(x, 0)]

## what the lower and upper nodes of chunk (x, 0) show, as text for messages
func _state(world: VoxelWorld, x: int) -> String:
	var c := _at(world, x)
	return "upper %s, lower %s" % [_drawn(c.node), c.low.visible if c.low != null else "none"]

## drawn in the main pass (a shadows-only part is still in the shadow map, so the sun can't leak into caves)
func _drawn(mi: GeometryInstance3D) -> bool:
	return mi != null and mi.visible and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func test_cave_mouth_seen_from_the_surface_stays_visible() -> String:
	var world := _world()
	var err := ""
	world.cave_cull = true
	world.cave_search(Vector3(8.5, 46.6, 8.5))    # standing on the grass in chunk (0, 0)
	var home := _at(world, 0)
	var shaft := _at(world, 1)
	var tunnel := _at(world, 2)
	var sealed := _at(world, -1)
	if tunnel.low == null or sealed.low == null:
		err = "the tunnel's and the sealed cave's chunks should have lower parts (%s / %s)" % [_state(world, 2), _state(world, -1)]
	elif not _drawn(home.node): err = "the camera's own chunk is hidden"
	elif not _drawn(shaft.node): err = "the shaft's chunk is hidden"
	elif not _drawn(tunnel.node): err = "the tunnel chunk's surface is hidden"
	elif not tunnel.low.visible: err = "the tunnel end, seen down the shaft, is hidden"
	elif sealed.low.visible: err = "the sealed cave next door is drawn (%s)" % _state(world, -1)
	elif not _drawn(sealed.node): err = "the sealed cave chunk's surface is hidden"
	# turning culling off shows everything again
	if err == "":
		world.set_cave_cull(false)
		if not sealed.low.visible: err = "culling off left the sealed cave hidden"
	world.queue_free()
	return err

func test_sealed_cave_under_the_camera_is_hidden_and_underground_hides_the_surface() -> String:
	var world := _world()
	var err := ""
	world.cave_cull = true
	var sealed := _at(world, -1)
	# on the surface right above the sealed cave
	world.cave_search(Vector3(-7.5, 46.6, 8.5))
	if sealed.low == null: err = "the sealed cave has no lower part"
	elif sealed.low.visible: err = "the sealed cave under the camera is drawn"
	elif not _drawn(sealed.node): err = "the ground the camera stands on is hidden"
	# inside the sealed cave: its own walls are drawn, the surface above and the tunnel two chunks east aren't
	if err == "":
		world.cave_search(Vector3(-7.5, 5.6, 8.5))
		if not sealed.low.visible: err = "the cave the camera is in is hidden"
		elif _drawn(sealed.node): err = "the surface over a sealed cave is drawn from inside it"
		elif _drawn(_at(world, 0).node): err = "the next chunk's surface is drawn from inside a sealed cave"
		elif not world.lite and not world.far_lite(-1, 0) and not sealed.node.visible:
			err = "the ground over the cave left the shadow map, so the sun would shine into the cave"
		elif _at(world, 2).low.visible: err = "a tunnel two chunks away is drawn from inside a sealed cave"
	# the camera inside a block (it can't tell where it is): everything is drawn
	if err == "":
		world.cave_search(Vector3(-7.5, 20.5, 8.5))
		if not sealed.low.visible or not _drawn(sealed.node) or not _at(world, 2).low.visible:
			err = "a camera inside stone hid something"
	world.queue_free()
	return err

## a hole dug from the surface into the sealed cave: once the chunk is meshed again, the cave shows
func test_digging_into_a_cave_shows_it() -> String:
	var world := _world()
	var err := ""
	world.cave_cull = true
	var sealed := _at(world, -1)
	var eye := Vector3(-7.5, 46.6, 8.5)
	world.cave_search(eye)
	if sealed.low == null or sealed.low.visible: err = "the sealed cave should start hidden"
	if err == "":
		for y in range(10, 45):
			sealed.set_block(8, y, 8, Blocks.AIR)
		var nine := []
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				nine.append(world.chunks[Vector2i(-1 + dx, dz)])
		var parts := ChunkMesher.new(nine).build_parts()
		if not world._show_mesh(sealed, parts["up"], parts): err = "the dug chunk's connectivity didn't change"
		else:
			world.cave_search(eye)
			if sealed.low != null and not sealed.low.visible: err = "the cave stays hidden after digging into it"
			if sealed.low == null and not _drawn(sealed.node): err = "the dug chunk is hidden"
	world.queue_free()
	return err
