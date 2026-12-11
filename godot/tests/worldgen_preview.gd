extends SceneTree
## Renders a top-down colour map of generated terrain to a PNG (headless):
##   godot --headless --path godot -s res://tests/worldgen_preview.gd -- <out.png> [seed] [size] [center_x] [center_z] [mode]
## mode "surface" (default): generates every chunk and draws the top block (grass tinted per column),
## water shaded by depth, with hill shading. Mode "biome": flat biome colours from the column
## function only (fast). Mode "height": greyscale height, water blue (fast).

const COLORS := {
	1: Color(0.42, 0.62, 0.30), 2: Color(0.47, 0.34, 0.22), 3: Color(0.44, 0.44, 0.45), 4: Color(0.45, 0.45, 0.45),
	5: Color(0.86, 0.81, 0.58), 7: Color(0.4, 0.3, 0.18), 8: Color(0.24, 0.48, 0.2), 10: Color(0.2, 0.2, 0.2),
	15: Color(0.93, 0.95, 0.97), 16: Color(0.3, 0.55, 0.2), 17: Color(0.55, 0.52, 0.5), 21: Color(0.85, 0.78, 0.55),
	24: Color(0.85, 0.85, 0.8), 25: Color(0.45, 0.6, 0.25), 27: Color(0.3, 0.22, 0.14), 28: Color(0.18, 0.34, 0.24),
	30: Color(0.45, 0.66, 0.3), 31: Color(0.85, 0.15, 0.1), 32: Color(0.95, 0.85, 0.1), 33: Color(0.3, 0.4, 0.95),
	34: Color(0.55, 0.42, 0.25), 42: Color(0.62, 0.64, 0.7), 51: Color(1.0, 0.4, 0.0), 52: Color(0.7, 0.85, 1.0),
	53: Color(0.4, 0.5, 0.38), 11: Color(0.2, 0.2, 0.2), 12: Color(0.6, 0.5, 0.45), 13: Color(0.8, 0.7, 0.3), 14: Color(0.4, 0.75, 0.75),
}

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://worldgen_preview.png"
	var seed_v := int(args[1]) if args.size() > 1 else 12345
	var size := int(args[2]) if args.size() > 2 else 512
	var cxw := int(args[3]) if args.size() > 3 else 0
	var czw := int(args[4]) if args.size() > 4 else 0
	var mode := args[5] if args.size() > 5 else "surface"
	var gen := WorldGen.new(seed_v)
	if mode != "surface":
		_quick_map(gen, out, size, cxw, czw, mode)
		quit()
		return
	var n := size / 16
	var c0x := floori(float(cxw) / 16.0) - n / 2
	var c0z := floori(float(czw) / 16.0) - n / 2
	var hmap := PackedInt32Array()
	hmap.resize(size * size)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var t0 := Time.get_ticks_msec()
	var counts := {}
	for cz in n:
		for cx in n:
			var ch := Chunk.new(c0x + cx, c0z + cz)
			gen.generate(ch)
			for lz in 16:
				for lx in 16:
					var ci := lx + lz * 16
					var bio: int = ch.biome[ci]
					counts[bio] = int(counts.get(bio, 0)) + 1
					var y := 127
					while y > 0 and ch.blocks[ci + y * 256] == 0:
						y -= 1
					var id: int = ch.blocks[ci + y * 256]
					var c: Color
					if id == Blocks.WATER or id == Blocks.ICE:
						var fy := y
						while fy > 0 and (ch.blocks[ci + fy * 256] == Blocks.WATER or ch.blocks[ci + fy * 256] == Blocks.ICE):
							fy -= 1
						var depth := y - fy
						c = Color(0.16, 0.36, 0.78).lerp(Color(0.04, 0.1, 0.35), clampf(depth / 24.0, 0.0, 1.0))
						if id == Blocks.ICE:
							c = Color(0.72, 0.85, 0.98)
					else:
						c = COLORS.get(id, Color(1, 0, 1))
						if id == Blocks.GRASS or id == Blocks.LEAVES or id == Blocks.TALL_GRASS:
							var tc := Color(ch.tints[ci * 3] / 255.0, ch.tints[ci * 3 + 1] / 255.0, ch.tints[ci * 3 + 2] / 255.0)
							c = Color(0.55, 0.62, 0.4) * tc if id == Blocks.GRASS or id == Blocks.TALL_GRASS else Color(0.3, 0.5, 0.25) * tc
					var px := cx * 16 + lx
					var pz := cz * 16 + lz
					hmap[px + pz * size] = y
					img.set_pixel(px, pz, c)
	var gen_ms := Time.get_ticks_msec() - t0
	# hill shading (light from the north-west) and a gentle height brightness
	for pz in size:
		for px in size:
			var hgt := hmap[px + pz * size]
			var hw := hmap[maxi(px - 1, 0) + pz * size]
			var hn := hmap[px + maxi(pz - 1, 0) * size]
			var shade := clampf(1.0 + float((hgt - hw) + (hgt - hn)) * 0.12, 0.6, 1.35)
			var c := img.get_pixel(px, pz)
			var lift := clampf(float(hgt - 46) / 160.0, -0.1, 0.2)
			c = Color(c.r * shade + lift * 0.3, c.g * shade + lift * 0.3, c.b * shade + lift * 0.3)
			img.set_pixel(px, pz, c)
	var err := img.save_png(out)
	print("preview %s (%d chunks in %d ms, %.1f ms/chunk) err=%d" % [out, n * n, gen_ms, float(gen_ms) / (n * n), err])
	var names := []
	for k in counts:
		names.append("%s %.1f%%" % [WorldGen.BIOME_NAMES[k], 100.0 * counts[k] / (size * size)])
	print(", ".join(names))
	print("spawn: ", gen.find_spawn())
	quit()


const BIOME_COLORS := [Color(0.1, 0.2, 0.6), Color(0.9, 0.85, 0.6), Color(0.55, 0.75, 0.3), Color(0.15, 0.45, 0.15),
	Color(0.95, 0.8, 0.4), Color(0.95, 0.95, 1.0), Color(0.5, 0.5, 0.5), Color(0.6, 0.8, 0.5), Color(0.2, 0.4, 0.35),
	Color(0.3, 0.5, 1.0)]

func _quick_map(gen: WorldGen, out: String, size: int, cxw: int, czw: int, mode: String) -> void:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var hist := PackedInt32Array()
	hist.resize(13)
	for pz in size:
		for px in size:
			var wx := cxw - size / 2 + px
			var wz := czw - size / 2 + pz
			var col := gen._column(float(wx), float(wz))
			var h := gen._height_of(col)
			hist[h / 10] += 1
			var c: Color
			if mode == "biome":
				c = BIOME_COLORS[gen._biome_of(col, h)]
			elif h < 46:
				c = Color(0.1, 0.25, 0.6).lerp(Color(0.02, 0.05, 0.25), clampf((46 - h) / 25.0, 0.0, 1.0))
			else:
				var v := clampf(float(h - 46) / 70.0, 0.0, 1.0)
				c = Color(0.2 + v * 0.8, 0.45 + v * 0.55, 0.2 + v * 0.8)
			img.set_pixel(px, pz, c)
	img.save_png(out)
	var parts := []
	for i in hist.size():
		parts.append("%d-%d: %.1f%%" % [i * 10, i * 10 + 9, 100.0 * hist[i] / (size * size)])
	print("height histogram: ", ", ".join(parts))
