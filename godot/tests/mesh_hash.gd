extends SceneTree
## Prints a hash of the meshes of 50 generated chunks (every layer's vertex, normal, uv, uv2, colour and
## index arrays). Works at any commit, so a mesher change can be checked for identical output:
##   godot --headless --path godot -s res://tests/mesh_hash.gd -- [seed]   (default 4242)

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var seed_v := int(args[0]) if args.size() > 0 else 4242
	print("50-chunk mesh hash (seed %d): %d" % [seed_v, mesh_hash(WorldGen.new(seed_v))])
	quit()

## chunks (0..9, 0..4) are meshed; their neighbours are generated too
static func mesh_hash(g: WorldGen) -> int:
	var made := {}
	for cz in range(-1, 6):
		for cx in range(-1, 11):
			var c := Chunk.new(cx + 40, cz - 25)
			g.generate(c)
			c.finish_generation()
			made[Vector2i(cx, cz)] = c
	var parts := []
	for cz in 5:
		for cx in 10:
			var nine := []
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					nine.append(made[Vector2i(cx + dx, cz + dz)])
			var out := ChunkMesher.new(nine, {"fancy": false}).build()
			if out[2] != null:
				# the depth and shore marks on water (1.2.0) are left out, so the hash still compares with older versions
				var cols: PackedColorArray = out[2][Mesh.ARRAY_COLOR]
				for i in cols.size():
					if cols[i].b == 0.0: cols[i] = Color(1, 1, 1, 0)
				out[2][Mesh.ARRAY_COLOR] = cols
			for layer in out:
				if layer == null:
					parts.append(0)
					continue
				for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]:
					parts.append(hash(layer[k]))
	return hash(parts)
