extends RefCounted
## Blades of grass round the player (world/meadow.gd, High and Ultra): where they grow, where they don't, and that they
## come and go with the land.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _chunk(cx := 0, cz := 0) -> Chunk:
	var c := Chunk.new(cx, cz)
	c.tints.resize(Blocks.CS * Blocks.CS * 3); c.tints.fill(120)
	for x in 16:
		for z in 16: c.set_block(x, 10, z, Blocks.GRASS)
	return c

func test_it_grows_on_open_grass_only() -> String:
	var c := _chunk()
	c.set_block(1, 10, 1, Blocks.STONE)                 # not grass
	c.set_block(2, 11, 2, Blocks.STONE)                 # built over
	c.set_block(3, 11, 3, Blocks.WATER)                 # flooded
	c.set_block(4, 11, 4, int(Data.block_ids.TALL_GRASS))   # among taller plants: yes
	c.set_block(5, 10, 5, int(Data.block_ids.SKYMOSS))
	c.finish_generation()
	var b := Meadow.bed(c)
	if b.size() % 20 != 0: return "the buffer is %d numbers" % b.size()
	if b.size() / 20 != 256 - 3: return "%d blocks with blades, want 253" % (b.size() / 20)
	var moss := 0
	for i in range(0, b.size(), 20):
		# each stays on its block, whichever way it's turned
		var t := Transform3D(Vector3(b[i], b[i + 4], b[i + 8]), Vector3(b[i + 1], b[i + 5], b[i + 9]), Vector3(b[i + 2], b[i + 6], b[i + 10]), Vector3(b[i + 3], b[i + 7], b[i + 11]))
		var p := t * Vector3(0.0, 0.0, 0.0)
		var q := t * Vector3(1.0, 0.0, 1.0)
		var lo := Vector2(minf(p.x, q.x), minf(p.z, q.z))
		if not lo.is_equal_approx(lo.round()) or absf(absf(p.x - q.x) - 1.0) > 0.001 or p.y != 11.0: return "blades off their block: %s to %s" % [p, q]
		if absf(t.basis.determinant() - 1.0) > 0.001: return "a mirrored tuft"
		if b[i + 19] > 0.5: moss += 1
	return "" if moss == 1 else "%d tufts of skymoss, want 1" % moss

## a lantern lights the blades as it lights the ground: over a chunk's edge too, and however many lights burn far below
func test_lamps_light_the_blades() -> String:
	var nine := []
	for z in range(-1, 2):
		for x in range(-1, 2):
			var c := _chunk(x, z)
			for bx in 16:
				for bz in 16: c.set_block(bx, 40, bz, Blocks.GRASS)
			nine.append(c)
	var here: Chunk = nine[4]
	var lantern: int = Data.block_ids.LANTERN
	for i in 80: here.set_block(i % 16, 12, i / 16, lantern)      # a lit hall under the meadow
	(nine[3] as Chunk).set_block(15, 41, 8, lantern)              # a post just over the edge
	for c in nine: c.finish_generation()
	var m := ChunkMesher.new(nine, {})
	m.build()
	here.glow = m.glow
	var b := Meadow.bed(here)
	var at := func(x: int, z: int) -> float: return b[(x + z * 16) * 20 + 17] * 15.0
	var want := float(Blocks.emit[lantern] - 1)
	if absf(at.call(0, 8) - want) > 0.1: return "beside the lantern the blades have light %.1f, want %.1f" % [at.call(0, 8), want]
	if at.call(5, 8) >= at.call(0, 8) or at.call(5, 8) < 1.0: return "five blocks on: %.1f" % at.call(5, 8)
	return "" if at.call(15, 0) < 0.1 else "a far corner has light %.1f from the hall below" % at.call(15, 0)

func test_they_are_few_triangles() -> String:
	for m in Meadow.BLADES:
		var tris: int = (Meadow._blades(Meadow.BLADES[m]).surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		if tris > 80: return "%s: %d triangles a block" % [m, tris]
		if tris * PI * pow(Meadow.REACH[m], 2) > 450000.0: return "%s: %d triangles on a full meadow" % [m, tris * PI * pow(Meadow.REACH[m], 2)]
	return ""

func test_beds_follow_the_player_and_the_land() -> String:
	var w := VoxelWorld.new(1, 2)
	tree.root.add_child(w)
	w.set_process(false)
	for x in range(-4, 5):
		for z in range(-4, 5):
			var c := _chunk(x, z)
			c.finish_generation()
			c.stage = Chunk.Stage.READY
			c.shown_seq = 1
			w.chunks[Vector2i(x, z)] = c
	var m := Meadow.new()
	tree.root.add_child(m)
	m.setup(w)
	var err := _follow(w, m)
	m.free()
	w.free()
	return err

func _follow(w: VoxelWorld, m: Meadow) -> String:
	var body := Node3D.new()
	tree.root.add_child(body)
	m.update(Vector3(8, 12, 8), body, [])
	if m.get_child_count() > 0: return "blades while the setting is off"
	m.set_mode("near")
	for i in 30: m.update(Vector3(8, 12, 8), body, [])
	if m._beds.size() != 25: return "%d beds, want 25" % m._beds.size()
	# a block placed on the grass takes its blades away
	var bed: MultiMeshInstance3D = m._beds[Vector2i(0, 0)][0]
	if bed.multimesh.instance_count != 256: return "%d tufts, want 256" % bed.multimesh.instance_count
	w.set_block(3, 11, 3, Blocks.STONE)
	m.update(Vector3(8, 12, 8), body, [])
	if bed.multimesh.instance_count != 255: return "a block was placed and the grass grows through it"
	for i in 40: m.update(Vector3(56, 12, 8), body, [])
	if m._beds.has(Vector2i(-2, 0)): return "beds left behind aren't cleared away"
	m.set_mode("off")
	body.free()
	return "" if m._beds.is_empty() else "switched off, but the beds stay"
