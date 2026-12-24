extends SceneTree
## Stage 7c measurement, not a test: how much of the terrain mesh is cave (faces that no sky light reaches),
## to decide whether cave culling is worth its cost. Headless:
##   godot --headless --path godot -s res://tests/cave_share.gd -- [seed] [radius] [center_cx] [center_cz]
## Meshes (2·radius−1)² chunks around the centre (radius 4 → 7 × 7) and prints, for the solid and cut-out
## layers, quads in total and quads whose four corners have sky light 0, with the share.

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var seed_v := int(args[0]) if args.size() > 0 else 4242
	var r := int(args[1]) if args.size() > 1 else 4
	var ccx := int(args[2]) if args.size() > 2 else 0
	var ccz := int(args[3]) if args.size() > 3 else 0
	var gen := WorldGen.new(seed_v)
	var chunks := {}
	for cz in range(ccz - r, ccz + r + 1):
		for cx in range(ccx - r, ccx + r + 1):
			var c := Chunk.new(cx, cz)
			gen.generate(c)
			c.finish_generation()
			chunks[Vector2i(cx, cz)] = c
	var total := [0, 0]
	var dark := [0, 0]
	var t0 := Time.get_ticks_msec()
	for cz in range(ccz - r + 1, ccz + r):
		for cx in range(ccx - r + 1, ccx + r):
			var nine := []
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					nine.append(chunks[Vector2i(cx + dx, cz + dz)])
			var out := ChunkMesher.new(nine).build()
			for li in 2:
				if out[li] == null:
					continue
				var uv2: PackedVector2Array = out[li][Mesh.ARRAY_TEX_UV2]
				for q in uv2.size() / 4:
					total[li] += 1
					if uv2[q * 4].x == 0.0 and uv2[q * 4 + 1].x == 0.0 and uv2[q * 4 + 2].x == 0.0 and uv2[q * 4 + 3].x == 0.0:
						dark[li] += 1
	var n := (2 * r - 1) * (2 * r - 1)
	print("seed %d, %d chunks around (%d, %d), meshed in %d ms" % [seed_v, n, ccx, ccz, Time.get_ticks_msec() - t0])
	for li in 2:
		print("%s: %d quads, %d with no sky light at any corner (%.1f%%)" % [["solid", "cutout"][li], total[li], dark[li], 100.0 * dark[li] / maxf(1.0, total[li])])
	quit()
