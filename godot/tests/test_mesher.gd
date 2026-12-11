extends RefCounted
## Chunk meshing and lighting on a hand-built terrain (independent of the world generator).

## 3×3 flat chunks: stone to y 40, dirt to 43, grass at 44; a sealed cave at y 20-23 under the centre
func _flat() -> Array:
	var nine := []
	for i in 9:
		var c := Chunk.new(i % 3 - 1, i / 3 - 1)
		for y in 45:
			var id := Blocks.STONE if y <= 40 else (Blocks.DIRT if y < 44 else Blocks.GRASS)
			if y == 0: id = Blocks.BEDROCK
			for zx in Blocks.AREA:
				c.blocks[zx + y * Blocks.AREA] = id
		for k in Blocks.AREA * 3:
			c.tints[k] = 120
		nine.append(c)
	var mid: Chunk = nine[4]
	for y in range(20, 24):
		for z in range(4, 12):
			for x in range(4, 12):
				mid.set_block(x, y, z, Blocks.AIR)
	for c in nine:
		c.finish_generation()
	return nine

func test_flat_surface_faces() -> String:
	var nine := _flat()
	var out := ChunkMesher.new(nine).build()
	if out[0] == null: return "no solid mesh"
	var verts: PackedVector3Array = out[0][Mesh.ARRAY_VERTEX]
	# top layer: 256 grass tops; plus the cave's inner faces: floor + ceiling 64 each, walls 4*8*4 = 128
	var quads := verts.size() / 4
	if quads != 256 + 64 + 64 + 128: return "expected 512 quads, got %d" % quads
	return ""

func test_sky_and_cave_light() -> String:
	var nine := _flat()
	var L := VoxelLight.new()
	L.compute(nine)
	var M := VoxelLight.M
	if L.sky_at(8 + M, 45, 8 + M) != 15: return "open sky not 15"
	if L.sky_at(8 + M, 22, 8 + M) != 0: return "sealed cave is lit: %d" % L.sky_at(8 + M, 22, 8 + M)
	return ""

func test_torch_light() -> String:
	var nine := _flat()
	var mid: Chunk = nine[4]
	mid.set_block(8, 20, 8, Blocks.TORCH)
	var L := VoxelLight.new()
	L.compute(nine)
	var M := VoxelLight.M
	var at_torch := L.blk_at(8 + M, 20, 8 + M)
	var near := L.blk_at(10 + M, 20, 8 + M)
	if at_torch < 13: return "torch cell light %d" % at_torch
	if near != at_torch - 2: return "light falloff %d -> %d" % [at_torch, near]
	if L.blk_at(8 + M, 30, 8 + M) != 0: return "torch light leaked through rock"
	return ""

func test_overhang_sky_light() -> String:
	var nine := _flat()
	var mid: Chunk = nine[4]
	# a roof one block above the grass: cells under it get sky light from the side
	for x in range(6, 10):
		for z in range(6, 10):
			mid.set_block(x, 46, z, Blocks.STONE)
	mid.finish_generation()
	var L := VoxelLight.new()
	L.compute(nine)
	var M := VoxelLight.M
	var edge := L.sky_at(6 + M, 45, 6 + M)
	var inner := L.sky_at(7 + M, 45, 7 + M)
	if edge != 14 or inner != 13: return "under-roof light edge %d inner %d" % [edge, inner]
	return ""

func test_mesh_speed() -> String:
	var nine := _flat()
	var t0 := Time.get_ticks_usec()
	for i in 5:
		ChunkMesher.new(nine).build()
	var ms := float(Time.get_ticks_usec() - t0) / 5000.0
	print("  mesh + light: %.1f ms per flat chunk" % ms)
	return "" if ms < 400.0 else "too slow: %.1f ms" % ms
