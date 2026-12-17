extends RefCounted
## Stage 7d: far chunks are merged into region meshes (world.batch_far). Chunks past the batched ring are drawn
## by their region with the lite shaders and no shadow, each chunk in its own place; their own nodes are hidden
## while the region draws them; they get their own mesh back the moment they leave it (the player came near,
## they left the render distance, batching was turned off), and far terrain still counts them as drawn.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

## a 1 × 1 quad on the ground at the chunk's corner, with every attribute the mesher gives
func _quad() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(64, 64), Vector2(65, 64), Vector2(65, 65), Vector2(64, 65)])
	a[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(1, 0), Vector2(1, 0), Vector2(1, 0), Vector2(1, 0)])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	return a

func _add(world: VoxelWorld, x: int, z: int) -> Chunk:
	var c := Chunk.new(x, z)
	c.stage = Chunk.Stage.READY
	c.dirty = false
	world.chunks[Vector2i(x, z)] = c
	world._show_mesh(c, [_quad(), null, _quad(), null])   # solid and water
	return c

## builds every region that is waiting, without the settle delay, and waits for the workers
func _rebuild(world: VoxelWorld) -> String:
	for rk in world._region_dirty.keys():
		world._region_dirty[rk] = 0
	world._start_region_jobs()
	for i in 300:
		if world._region_jobs.is_empty():
			return ""
		await tree.process_frame
		world._apply_done(100.0)
	return "a region job never finished"

func _mesh_of(c: Chunk) -> Mesh:
	return (c.node as MeshInstance3D).mesh

func test_far_chunks_draw_from_region_meshes() -> String:
	var world := VoxelWorld.new(1)
	world.lite_beyond = 1          # lite shaders past 1 chunk, so batching starts past 2
	world.batch_far = true
	tree.root.add_child(world)
	world._want_key = Vector3i(0, 0, world.render_distance)
	var home := _add(world, 0, 0)
	var edge := _add(world, 2, 0)     # lite, not batched yet (keeps its arrays)
	var a := _add(world, 4, 0)        # region (1, 0) at its corner
	var b := _add(world, 5, 0)
	var d := _add(world, 4, 1)
	var west := _add(world, -5, 0)    # region (-2, 0)
	var err := ""
	if not world._arrays.has(Vector2i(2, 0)): err = "a chunk in the lite ring didn't keep its arrays"
	elif world._arrays.has(Vector2i(0, 0)): err = "a near chunk kept its arrays"
	elif not world._region_dirty.has(Vector2i(1, 0)) or not world._region_dirty.has(Vector2i(-2, 0)): err = "far chunks didn't ask for their regions"
	elif world._region_dirty.has(Vector2i(0, 0)): err = "a near chunk asked for a region"
	if err == "": err = await _rebuild(world)
	if err == "":
		var r: MeshInstance3D = world._regions.get(Vector2i(1, 0))
		if r == null: err = "no region mesh for (1, 0)"
		elif r.position != Vector3(64, 0, 0): err = "region at %s, expected (64, 0, 0)" % r.position
		elif r.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: err = "a region casts shadows"
		elif r.mesh.get_surface_count() != 2: err = "region has %d surfaces, expected solid + water" % r.mesh.get_surface_count()
		elif (r.mesh as ArrayMesh).surface_get_array_len(0) != 12: err = "region solid has %d vertices, expected 3 chunks × 4" % (r.mesh as ArrayMesh).surface_get_array_len(0)
		elif (r.mesh as ArrayMesh).surface_get_array_index_len(0) != 18: err = "region solid has %d indexes, expected 18" % (r.mesh as ArrayMesh).surface_get_array_index_len(0)
		elif (r.mesh.get_aabb().end - Vector3(17, 0, 17)).length() > 0.001:   # Godot pads a flat box a hair err = "chunks not in their places: region box ends at %s" % r.mesh.get_aabb().end
		elif r.mesh.surface_get_material(0) != world._materials[VoxelWorld.FAR_LITE]: err = "region solid isn't on the lite shader"
		elif r.mesh.surface_get_material(1) != world._materials[2]: err = "region water isn't on the water shader"
	if err == "":
		for c in [a, b, d, west]:
			if c.node.visible or _mesh_of(c) != null: err = "chunk %d,%d still draws itself inside a region" % [c.cx, c.cz]
			elif not world.chunk_drawn(c): err = "far terrain would draw under batched chunk %d,%d" % [c.cx, c.cz]
	if err == "":
		if not home.node.visible or _mesh_of(home) == null: err = "the player's chunk isn't drawn on its own"
		elif not edge.node.visible or world._region_of.has(Vector2i(2, 0)): err = "a chunk inside the batched ring went into a region"
	# an edit far out: the chunk is meshed again while in its region; it stays hidden and the region rebuilds
	if err == "":
		world._show_mesh(b, [_quad(), _quad(), null, null])
		if b.node.visible or _mesh_of(b) != null: err = "a remeshed batched chunk drew itself too"
		elif not world._region_dirty.has(Vector2i(1, 0)): err = "a remeshed batched chunk didn't rebuild its region"
		else:
			err = await _rebuild(world)
			var r: MeshInstance3D = world._regions.get(Vector2i(1, 0))
			if err == "" and r.mesh.get_surface_count() != 3: err = "region didn't pick up the new cut-out layer"
	# the player walks to (4, 0): its region's chunks are near now and draw themselves again, full shaders
	if err == "":
		world._want_key = Vector3i(4, 0, world.render_distance)
		world._cull_range(4, 0)
		world._refresh_far_lite()
		if not home.dirty: err = "a chunk that became batchable without arrays wasn't sent to be meshed again"
		if err == "": err = await _rebuild(world)
	if err == "":
		if world._regions.has(Vector2i(1, 0)): err = "an emptied region wasn't freed"
		elif world._regions.has(Vector2i(-2, 0)): err = "a region past the render distance wasn't freed"
		for c in [a, b, d]:
			if err != "": break
			if not c.node.visible or _mesh_of(c) == null: err = "chunk %d,%d wasn't given its mesh back" % [c.cx, c.cz]
			elif world.chunk_drawn(c) == false: err = "chunk %d,%d not counted as drawn" % [c.cx, c.cz]
		if err == "" and _mesh_of(a).surface_get_material(0) != world._materials[0]: err = "the player's new chunk isn't on the full shader"
		if err == "" and west.node.visible: err = "a chunk past the render distance is drawn after leaving its region"
	# back home, batch again, then turn batching off: everything back on its own mesh at once
	if err == "":
		world._want_key = Vector3i(0, 0, world.render_distance)
		world._cull_range(0, 0)
		world._refresh_far_lite()
		# they dropped their arrays up close, so they're meshed again (the streaming loop does this in the game)
		for c in [a, b, d, west]:
			if not c.dirty:
				err = "chunk %d,%d far again without arrays wasn't sent to be meshed" % [c.cx, c.cz]
				break
			c.dirty = false
			world._show_mesh(c, [_quad(), null, _quad(), null])
		if err == "": err = await _rebuild(world)
	if err == "" and not world._region_of.has(Vector2i(4, 0)): err = "chunks didn't go back into their region"
	if err == "":
		world.set_batch_far(false)
		if not world._regions.is_empty() or not world._region_of.is_empty() or not world._arrays.is_empty(): err = "batching off left regions or arrays"
		for c in [a, b, d]:
			if err != "": break
			if not c.node.visible or _mesh_of(c) == null: err = "batching off left chunk %d,%d undrawn" % [c.cx, c.cz]
	world.shutdown()
	world.queue_free()
	await tree.process_frame
	return err

## with shadows off every chunk is lite, so batching starts a short way out (BATCH_NEAR_LITE)
func test_batching_without_shadows() -> String:
	var world := VoxelWorld.new(1)
	world.set_lite(true)
	world.batch_far = true
	tree.root.add_child(world)
	world._want_key = Vector3i(0, 0, world.render_distance)
	var ring := VoxelWorld.BATCH_NEAR_LITE + 1
	var inside := _add(world, ring, 0)
	var out := _add(world, ring + 1, 0)
	var err := ""
	if world._region_dirty.has(world._region_key(Vector2i(ring, 0))) and world._region_key(Vector2i(ring, 0)) != world._region_key(Vector2i(ring + 1, 0)):
		err = "a chunk at the edge of the ring asked for a region"
	if err == "": err = await _rebuild(world)
	if err == "":
		if world._region_of.has(Vector2i(ring, 0)): err = "a chunk %d out was batched" % ring
		elif not world._region_of.has(Vector2i(ring + 1, 0)): err = "a chunk %d out wasn't batched with shadows off" % (ring + 1)
		elif not inside.node.visible or out.node.visible: err = "the wrong chunk is hidden"
	world.shutdown()
	world.queue_free()
	await tree.process_frame
	return err
