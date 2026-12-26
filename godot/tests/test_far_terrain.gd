extends RefCounted
## Far terrain (stage 5b): the generator's far sampler agrees with real terrain, tile meshes are sane, and
## the ring of tiles around the player is planned, built off the main thread, updated as the player moves
## and dropped when turned off or outside the Overworld.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_far_grid_matches_the_ground() -> String:
	MapColors.build()
	var gen := WorldGen.new(4242)
	var n := 24
	var g := gen.far_grid(-200, 300, 8, n)
	var hs: PackedInt32Array = g.heights
	var cs: PackedColorArray = g.colors
	if hs.size() != n * n or cs.size() != n * n: return "grid size %d/%d" % [hs.size(), cs.size()]
	var same := 0
	var water := 0
	var frozen := 0
	for j in n:
		for i in n:
			var k := i + j * n
			var h := gen.surface_height(-200 + i * 8, 300 + j * 8)
			if h < WorldGen.SEA:
				if hs[k] != WorldGen.SEA: return "water column at %d, not sea level" % hs[k]
				water += 1
				if cs[k].a > 0.01: frozen += 1      # ice: opaque; open water carries alpha 0 (the reflection flag)
			elif hs[k] == h:
				same += 1
			elif hs[k] < h + 4 or hs[k] > h + 6:
				return "column %d,%d: far %d vs ground %d (only canopy may differ, by 4-6)" % [i, j, hs[k], h]
			if h >= WorldGen.SEA and cs[k].a < WorldGen.GROWS: return "land flagged as water: %s" % cs[k]
			if (cs[k].r + cs[k].g + cs[k].b) < 0.05: return "colour %s" % cs[k]
	print("    far grid: %d ground, %d water, %d canopy of %d" % [same, water, n * n - same - water, n * n])
	if same == 0: return "no column showed bare ground"
	if water > 0 and frozen == water: return "no open water carried the reflection flag"
	return ""

func test_tile_mesh_tops_and_walls() -> String:
	MapColors.build()
	var gen := WorldGen.new(4242)
	var a := FarTerrain.build_arrays(gen, Vector2i(3, -2), 4)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var cells := FarTerrain.TILE / 4
	var tops := 0
	for i in nm.size():
		if nm[i] == Vector3.UP: tops += 1
	if tops != cells * cells * 4: return "tops %d, expected %d" % [tops / 4, cells * cells]
	if ix.size() % 6 != 0 or v.size() % 4 != 0: return "not quads"
	for p in v:
		if p.x < -0.01 or p.x > FarTerrain.TILE + 0.01 or p.z < -0.01 or p.z > FarTerrain.TILE + 0.01: return "vertex outside its tile: %s" % p
	# every triangle faces the way its normal says (so back-face culling keeps it): Godot's front faces are clockwise
	for t in range(0, ix.size(), 3):
		var p0 := v[ix[t]]
		var p1 := v[ix[t + 1]]
		var p2 := v[ix[t + 2]]
		if (p1 - p0).cross(p2 - p0).dot(nm[ix[t]]) >= 0.0: return "triangle %d wound the wrong way" % (t / 3)
	var far := FarTerrain.build_arrays(gen, Vector2i(3, -2), 8)
	if (far[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() >= v.size(): return "the coarse tile isn't lighter"
	return ""

func test_ring_builds_moves_and_clears() -> String:
	var world := VoxelWorld.new(4242)
	world.render_distance = 6
	tree.root.add_child(world)
	var far := FarTerrain.new()
	tree.root.add_child(far)
	far.setup(world)
	far.set_mode("near")
	var focus := Vector3(8, 70, 8)
	var t0 := Time.get_ticks_msec()
	far.update(focus, true)
	while (far.pending_jobs() > 0 or far.tiles.size() < far._want.size()) and Time.get_ticks_msec() - t0 < 60000:
		await tree.process_frame
		far.update(focus, true)
	var want := far._want.size()
	if want == 0 or far.tiles.size() != want: return "built %d of %d tiles" % [far.tiles.size(), want]
	# the ring is planned round the player's 2 x 2 chunk cell (centre 16, 16 here), its hole a chunk smaller
	var hole := float(world.render_distance - 2) * Blocks.CS
	var outer := float(world.render_distance * Blocks.CS + int(FarTerrain.EXTRA.near))
	for t: Vector2i in far.tiles:
		var c := Vector2(t.x * FarTerrain.TILE + 32, t.y * FarTerrain.TILE + 32)
		var d := c.distance_to(Vector2(16, 16))
		if d > outer + 46.0: return "tile %s past the ring (%.0f)" % [t, d]
		if d + 46.0 < hole: return "tile %s hidden inside the loaded area" % t
	if absf(far.reach() - outer) > 0.1: return "reach %.0f" % far.reach()
	print("    far terrain: %d tiles in %d ms" % [want, Time.get_ticks_msec() - t0])
	# moving far drops the old tiles and builds the new ring
	var old := far.tiles.keys()
	focus = Vector3(2000, 70, -1500)
	t0 = Time.get_ticks_msec()
	far.update(focus, true)
	while (far.pending_jobs() > 0 or far.tiles.size() < far._want.size()) and Time.get_ticks_msec() - t0 < 60000:
		await tree.process_frame
		far.update(focus, true)
	for t in old:
		if far.tiles.has(t): return "old tile %s kept" % t
	if far.tiles.size() != far._want.size(): return "new ring %d of %d" % [far.tiles.size(), far._want.size()]
	# leaving the Overworld, or turning it off, clears it
	far.update(focus, false)
	if not far.tiles.is_empty() or far.reach() != 0.0: return "still shown outside the Overworld"
	far.update(focus, true)
	far.set_mode("off")
	far.update(focus, true)
	if not far.tiles.is_empty() or far.pending_jobs() != 0: return "still shown when off"
	far.queue_free()
	world.queue_free()
	await tree.process_frame
	return ""

## play test 1.0.0: real chunks are drawn only inside the render distance (chunks kept loaded past it used to be
## drawn too: up to 3× the draw calls), and far terrain is cut away exactly where a real chunk is drawn (a
## dithered band used to overlap them, so far-terrain canopy and water showed through as dots)
func test_chunks_past_render_distance_hidden_and_masked() -> String:
	var world := VoxelWorld.new(4242)
	world.render_distance = 4
	tree.root.add_child(world)
	var far := FarTerrain.new()
	tree.root.add_child(far)
	far.setup(world)
	far.set_mode("near")
	var focus := Vector3(8, 70, 8)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(focus)
		far.update(focus, true)
		var m := world.meshed_around(focus, 2)
		if m.x >= m.y and world.pending_jobs() == 0:
			break
		await tree.process_frame
	for i in 6:
		far.update(focus, true)
		await tree.process_frame
	var c0: Chunk = world.chunks.get(Vector2i(0, 0))
	if c0 == null or c0.node == null or not c0.node.visible: return "the player's chunk isn't drawn"
	if not far.masked_at(8, 8): return "far terrain not cut away over a drawn chunk"
	if far.masked_at(8 + 16 * 10, 8): return "far terrain cut away where no chunk is drawn"
	# move 4 chunks east: the chunks now past the render distance stay loaded but are hidden, and far terrain
	# fills them again
	focus = Vector3(8 + 64, 70, 8)
	world.update(focus)
	for i in 6:
		far.update(focus, true)
		await tree.process_frame
	var back: Chunk = world.chunks.get(Vector2i(-3, 0))
	if back == null or back.node == null: return "the chunk left behind was unloaded (it should stay loaded)"
	if back.node.visible: return "a chunk past the render distance is still drawn"
	if far.masked_at(-3 * 16 + 8, 8): return "far terrain still cut away over a hidden chunk"
	if not world.in_view(4, 0) or world.in_view(-1, 0): return "in_view doesn't follow the player"
	var drawn := 0
	for c: Chunk in world.chunks.values():
		if c.node != null and c.node.visible:
			if not world.in_view(c.cx, c.cz): return "chunk %d,%d drawn out of range" % [c.cx, c.cz]
			drawn += 1
	# an edit remeshes its chunk promptly through the urgent list, which then empties again
	var y := world.gen.surface_height(8, 8) + 1
	var before := c0.shown_seq
	if not world.set_block(8, y, 8, 1): return "couldn't place a block for the edit check"
	if not world._urgent.has(Vector2i(0, 0)): return "an edited chunk isn't on the urgent list"
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 20000 and (not world._urgent.is_empty() or c0.dirty or c0.meshing):
		world.update(focus)
		await tree.process_frame
	if not world._urgent.is_empty(): return "the urgent list didn't empty after the remesh"
	if c0.dirty or c0.shown_seq == before: return "the edited chunk wasn't remeshed"
	far.queue_free()
	world.queue_free()
	await tree.process_frame
	return ""

## OpenGL (no RenderingDevice) works in sRGB end to end: the global `opengl_srgb` tells every lit shader to
## put its light (and the far tiles' linear colours) through the sRGB curve there, so the Mac and "Start with
## OpenGL" on Windows look like Vulkan/DirectX/Metal; without it dusk, night and the far land were far too dark
func test_opengl_colour_space_switch() -> String:
	var want := RenderingServer.get_rendering_device() == null
	var settings := tree.root.get_node("Settings")
	if settings.opengl_srgb != want: return "Settings.opengl_srgb is %s, want %s" % [settings.opengl_srgb, want]
	# the headless dummy renderer keeps no global uniforms; a real one must hold the same value
	var got = RenderingServer.global_shader_parameter_get("opengl_srgb")
	if got != null and got != want: return "the opengl_srgb uniform is %s, want %s" % [got, want]
	for path in ["res://world/terrain_common.gdshaderinc", "res://world/far_terrain.gdshader", "res://world/sky.gdshader",
			"res://entities/mob.gdshader", "res://entities/drop_item.gdshader"]:
		if not FileAccess.get_file_as_string(path).contains("global uniform bool opengl_srgb"): return path + " ignores opengl_srgb"
	for path in ["res://world/terrain.gdshader", "res://world/terrain_lite.gdshader", "res://world/terrain_cutout.gdshader",
			"res://world/terrain_cutout_lite.gdshader"]:
		if not FileAccess.get_file_as_string(path).contains("surface(t.rgb, "): return path + " doesn't curve its tint"
	if not FileAccess.get_file_as_string("res://world/terrain_common.gdshaderinc").contains("vec3 a = tex * light_curve(look.x > 0.5 ? tint * patches(world_pos) : tint);"): return "surface() doesn't curve the tint"
	return ""
