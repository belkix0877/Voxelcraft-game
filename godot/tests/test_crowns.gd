extends RefCounted
## The crowns of trees (fancy leaves, chunk_mesher.gd): leaf blocks at the edge of a crown are drawn as one round, lumpy thing
## with ragged sprigs sticking out. Neighbouring blocks have to go on meeting exactly, also where two chunks meet.

func _nine(put: Callable) -> Array:
	var nine := []
	for z in range(-1, 2):
		for x in range(-1, 2):
			var c := Chunk.new(x, z)
			c.tints.resize(Blocks.CS * Blocks.CS * 3); c.tints.fill(200)
			put.call(c)
			c.finish_generation()
			nine.append(c)
	return nine

## a ball of leaves across the edge between chunk 0 and chunk 1 (world x = 16)
func _ball(c: Chunk) -> void:
	for x in Blocks.CS:
		for z in Blocks.CS:
			for y in range(20, 32):
				var at := Vector3(c.cx * Blocks.CS + x + 0.5, y + 0.5, c.cz * Blocks.CS + z + 0.5)
				if at.distance_to(Vector3(16, 26, 8)) < 4.2:
					c.set_block(x, y, z, Blocks.LEAVES)

func _corners(arr: Array, shift: float) -> Dictionary:
	var out := {}
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	for i in range(0, v.size(), 4):
		if absf(uv[i].x - uv[i + 1].x) > 0.05 or absf(uv[i].y - uv[i + 2].y) > 0.05: continue      # a sprig: a whole cell
		for k in 4:
			out[(v[i + k] + Vector3(shift, 0, 0)).snapped(Vector3.ONE * 0.001)] = true
	return out

func test_a_crown_is_one_piece() -> String:
	var nine := _nine(_ball)
	var a: Array = ChunkMesher.new(nine).build()[1]
	# the same crown seen from the chunk next door
	var east := []
	for z in range(-1, 2):
		for x in range(0, 3):
			east.append(nine[(z + 1) * 3 + x + 1] if x < 2 else Chunk.new(2, z))
	var b: Array = ChunkMesher.new(east).build()[1]
	var left := _corners(a, 0.0)
	var right := _corners(b, 16.0)
	var shared := 0
	for p in left:
		if absf(p.x - 16.0) > 0.2: continue
		if right.has(p): shared += 1
	# the ring of corners on the plane between the two chunks: each is used from both sides
	if shared < 16: return "only %d corners meet across the chunk edge" % shared
	var tight := 0
	for p in left:
		if p.x < 15.8: tight += 1
	if tight < 40: return "the crown has only %d corners" % tight
	return ""

func test_crowns_are_round_and_ragged() -> String:
	var arr: Array = ChunkMesher.new(_nine(_ball)).build()[1]
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var slanted := 0
	for i in v.size():
		if not v[i].is_finite() or absf(n[i].length() - 1.0) > 0.01: return "a broken corner at %s" % v[i]
		if v[i].distance_to(Vector3(16, 26, 8)) > 7.5: return "a leaf hangs in the air at %s" % v[i]
		if absf(c[i].a - 0.5) > 0.01: return "leaves that don't sway"
		if maxf(absf(n[i].x), maxf(absf(n[i].y), absf(n[i].z))) < 0.95: slanted += 1
	if slanted < v.size() / 3: return "the crown is lit like a stack of boxes"
	return ""

## no faces inside a crown, so it takes fewer triangles than whole cubes did
func test_crowns_are_cheap() -> String:
	var fancy: Array = ChunkMesher.new(_nine(_ball)).build()[1]
	var blocks := 0
	for x in range(-5, 0):
		for y in range(-5, 5):
			for z in range(-5, 5):
				if Vector3(x + 0.5, y + 0.5, z + 0.5).length() < 4.2: blocks += 1
	var tris: int = fancy[Mesh.ARRAY_INDEX].size() / 3
	if tris > blocks * 7: return "%d triangles for half a crown of %d blocks" % [tris, blocks]
	return ""

## with full tree crowns off (Low) they are as round, with one sprig through a block at the edge instead of two
func test_low_has_round_crowns_with_fewer_sprigs() -> String:
	var full: Array = ChunkMesher.new(_nine(_ball)).build()[1]
	var low: Array = ChunkMesher.new(_nine(_ball), {"simple": true}).build()[1]
	var cubes: Array = ChunkMesher.new(_nine(_ball), {"fancy": false}).build()[1]
	var a: int = full[Mesh.ARRAY_INDEX].size() / 3; var b: int = low[Mesh.ARRAY_INDEX].size() / 3; var c: int = cubes[Mesh.ARRAY_INDEX].size() / 3
	if b >= a or b > c * 3 / 2: return "%d triangles, %d with full crowns and %d as cubes" % [b, a, c]
	for p in low[Mesh.ARRAY_VERTEX]:
		if p != p.round(): return ""
	return "Low's crowns are boxes"

## the mesher can still leave them as plain cubes (the golden meshes are taken so)
func test_plain_leaves_are_cubes() -> String:
	var arr: Array = ChunkMesher.new(_nine(_ball), {"fancy": false}).build()[1]
	for p in arr[Mesh.ARRAY_VERTEX]:
		if p != p.round(): return "a corner moved to %s" % p
	return ""

func test_every_leaf_has_its_sprig() -> String:
	for id in Blocks.count:
		if Blocks.wave[id] == 2 and Blocks.model[id] == Blocks.M_CUBE and not Blocks.TUFTS.has(int(Blocks.tex[id * 4])): return "%s has no sprig" % Blocks.names[id]
	var img: Image = (load(Blocks.ATLAS) as Texture2D).get_image()
	for t in Blocks.TUFTS.values():
		var got := 0
		for i in 1024:
			if img.get_pixel((t % 16) * 128 + (i % 32) * 4, (t / 16) * 128 + (i / 32) * 4).a > 0.5: got += 1
		if got < 150 or got > 800: return "sprig %d fills %d of 1024: run tools/build_atlas_hd.py" % [t, got]
	return ""
