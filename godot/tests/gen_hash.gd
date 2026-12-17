extends SceneTree
## Prints a hash of 50 generated chunks (blocks, meta, biomes, tints, heights, emitters, ticks, top).
## Works at any commit, so the hash from before a generator change can be compared with after:
##   godot --headless --path godot -s res://tests/gen_hash.gd -- [seed]   (default 4242)

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var seed_v := int(args[0]) if args.size() > 0 else 4242
	print("50-chunk generation hash (seed %d): %d" % [seed_v, world_hash(WorldGen.new(seed_v))])
	quit()

static func world_hash(g: WorldGen) -> int:
	var parts := []
	for i in 50:
		var c := Chunk.new(i * 11 - 270, (i % 7) * 13 - 45)
		g.generate(c)
		c.finish_generation()
		parts.append(hash(c.blocks))
		parts.append(hash(c.meta))
		parts.append(hash(c.biome))
		parts.append(hash(c.tints))
		parts.append(hash(c.heights))
		parts.append(hash(c.emitters))
		parts.append(hash(c.ticks))
		parts.append(c.top)
	return hash(parts)
