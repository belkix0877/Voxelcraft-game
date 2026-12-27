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
	var uvs: PackedVector2Array = out[0][Mesh.ARRAY_TEX_UV]
	# top layer: 256 grass tops; plus the cave's inner faces: floor + ceiling 64 each, walls 4*8*4 = 128.
	# Greedy meshing merges like faces, so count block faces by area: every quad is a whole number of them.
	var quads := verts.size() / 4
	var area := 0.0
	for q in quads:
		var v0 := verts[q * 4]
		var e1 := verts[q * 4 + 1] - v0
		var e3 := verts[q * 4 + 3] - v0
		area += e1.cross(e3).length()
		# the texture repeats once per block: the UV runs as far as the quad's edges, in blocks
		var du1 := (uvs[q * 4 + 1] - uvs[q * 4]).abs()
		var du3 := (uvs[q * 4 + 3] - uvs[q * 4]).abs()
		if not is_equal_approx(du1.x + du1.y, e1.length()) or not is_equal_approx(du3.x + du3.y, e3.length()):
			return "quad %d: texture doesn't repeat once per block (%s / %s for edges %s / %s)" % [q, du1, du3, e1, e3]
		# the tile is the same at every corner
		for k in 4:
			if floorf(uvs[q * 4 + k].x / 256.0) != floorf(uvs[q * 4].x / 256.0) or floorf(uvs[q * 4 + k].y / 256.0) != floorf(uvs[q * 4].y / 256.0):
				return "quad %d: the tile changes between corners" % q
	if roundi(area) != 256 + 64 + 64 + 128: return "expected 512 block faces, got %.1f" % area
	# the open grass top is all alike (same light, AO, tint): one quad
	if quads > 200: return "greedy meshing merged too little: %d quads" % quads
	var tops := 0
	for q in quads:
		if verts[q * 4].y == 45.0 and verts[q * 4 + 1].y == 45.0 and verts[q * 4 + 2].y == 45.0:
			tops += 1
	if tops != 1: return "the flat grass top took %d quads, not 1" % tops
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

## water next to ice: ice owns the face between them (one quad, not two blended quads in the same plane),
## and water under ice fills up to it (no second surface 1/9 below the ice). Both used to show as thin
## bright lines where water meets ice.
func test_water_meets_ice_without_double_faces() -> String:
	var nine := _flat()
	var mid: Chunk = nine[4]
	# a pool two deep at x 4..11, z 4..11 (y 43-44), frozen over on its west half (x 4..7 at y 44)
	for z in range(4, 12):
		for x in range(4, 12):
			mid.set_block(x, 43, z, Blocks.WATER)
			mid.set_block(x, 44, z, Blocks.ICE if x < 8 else Blocks.WATER)
	mid.finish_generation()
	var out := ChunkMesher.new(nine).build()
	if out[2] == null: return "no translucent mesh"
	var verts: PackedVector3Array = out[2][Mesh.ARRAY_VERTEX]
	var on_border := 0       # quads in the plane x = 8 between the ice and the open water (y 44..45)
	var under_ice := 0       # water surfaces under the ice (y between 43.5 and 44)
	for q in verts.size() / 4:
		var xs := []
		var ys := []
		for k in 4:
			var v := verts[q * 4 + k]
			xs.append(v.x)
			ys.append(v.y)
		if xs.all(func(x): return is_equal_approx(x, 8.0)) and ys.all(func(y): return y >= 44.0 - 0.001):
			on_border += 1
		if ys.all(func(y): return y > 43.5 and y < 43.999) and xs.all(func(x): return x <= 8.0):
			under_ice += 1
	if on_border != 8: return "expected 8 faces (ice only) between the ice and the water, got %d" % on_border
	if under_ice != 0: return "%d water surfaces under the ice" % under_ice
	return ""

## the sides of what stands in the open are marked for the snow that hangs over their edge (COLOR.a, solid_year): a post, a
## slab half way up, and not what stands under a roof, nor the stone below another
func test_snow_edges() -> String:
	var nine := _flat()
	var mid: Chunk = nine[4]
	mid.set_block(2, 45, 2, Blocks.COBBLE); mid.set_block(2, 46, 2, Blocks.COBBLE); mid.set_block(2, 47, 2, Blocks.TORCH)
	mid.set_block(6, 45, 2, 55)      # (a plank slab)
	mid.set_block(12, 45, 12, Blocks.COBBLE)
	for x in range(9, 16):
		for z in range(9, 16): mid.set_block(x, 48, z, Blocks.PLANKS)
	for on in [false, true]:
		var arr: Array = ChunkMesher.new(nine, {"rims": on}).build()[0]
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var seen := {}
		for q in range(0, verts.size(), 4):
			var top := -1.0
			var at := Vector3.ZERO
			for k in 4:
				top = maxf(top, verts[q + k].y); at += verts[q + k] * 0.25
			var a := snappedf(cols[q].a, 0.1)
			if norms[q].y != 0.0 or at.y < 45.0:
				if a != 0.0: return "a top, an underside or a cave wall is marked: %s" % at
				continue
			var what := "post" if at.x < 4.0 else ("slab" if at.x < 8.0 else ("roof" if at.y > 48.0 else "sheltered"))
			seen["%s %.1f" % [what, top]] = a
		var want := {"post 47.0": 1.0, "post 46.0": 0.0, "slab 45.5": 0.5, "roof 49.0": 1.0, "sheltered 46.0": 0.0}
		for k in want:
			if not seen.has(k): return "no side like \"%s\": %s" % [k, seen]
			if seen[k] != (want[k] if on else 0.0): return "%s is marked %.1f (rims %s)" % [k, seen[k], on]
	return ""

## a path, a field and a chest are nearly whole blocks: with something on top, no snow hangs from under it
func test_snow_not_under_a_block_on_a_path() -> String:
	for id in [Blocks.FARMLAND, Trails.PATH_BLOCK, Blocks.CHEST]:
		for on_top in [Blocks.AIR, Blocks.COBBLE]:
			var nine := _flat()
			var mid: Chunk = nine[4]
			mid.set_block(5, 45, 5, id)
			mid.set_block(5, 46, 5, on_top)
			var arr: Array = ChunkMesher.new(nine, {"rims": true}).build()[0]
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			var sides := 0
			for q in range(0, verts.size(), 4):
				var at := (verts[q] + verts[q + 1] + verts[q + 2] + verts[q + 3]) * 0.25
				if norms[q].y != 0.0 or at.y < 45.0 or at.y > 46.0: continue
				sides += 1
				if (cols[q].a > 0.5) != (on_top == Blocks.AIR): return "%s with %s on it: its side is marked %.2f" % [Blocks.names[id], Blocks.names[on_top], cols[q].a]
			if sides != 4: return "%s: %d sides found" % [Blocks.names[id], sides]
	return ""
