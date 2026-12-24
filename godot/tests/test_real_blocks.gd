extends RefCounted
## The Realistic preset's own block pictures (world/real_blocks.gd): the picture, the list and the lookup fit each other,
## and only that preset ever loads them.

func test_the_picture_fits_the_list() -> String:
	var sheet := (load(RealBlocks.PICTURE) as Texture2D).get_image()
	var n := RealBlocks.SIZE
	if sheet.get_size() != Vector2i(n, n * RealBlocks.TILES.size()): return "the picture is %s for %d tiles: run tools/build_blocks_real.py" % [sheet.get_size(), RealBlocks.TILES.size()]
	var i := 0
	for tile: String in RealBlocks.TILES:
		# the same block as the painted one (natural ones have their broad patches evened out, so by its middle colour)
		var painted := Image.load_from_file(ProjectSettings.globalize_path("res://assets/textures/blocks_real/%s.png" % tile))
		if painted == null: return "%s isn't painted: run tools/paint_blocks_real.py" % tile
		painted.convert(Image.FORMAT_RGBA8)
		var ours := sheet.get_region(Rect2i(0, i * n, n, n))
		var lo := 255
		var hi := 0
		for y in range(0, n, 2):
			for x in range(0, n, 2):
				var h := ours.get_pixel(x, y).a8
				lo = mini(lo, h); hi = maxi(hi, h)
		if hi - lo < 100: return "%s has no relief: its height goes from %d to %d" % [tile, lo, hi]
		painted.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		for y in n:
			for x in n:
				var c := ours.get_pixel(x, y); c.a = 1.0; ours.set_pixel(x, y, c)
		ours.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		var a := painted.get_pixel(0, 0)
		var b := ours.get_pixel(0, 0)
		if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.12: return "%s isn't the painted one (%s, %s): run tools/build_blocks_real.py" % [tile, a, b]
		i += 1
	return ""

func test_each_tile_finds_its_picture() -> String:
	var im := RealBlocks.lookup()
	var names: Array = Data.tiles.names
	var tiles := RealBlocks.TILES.keys()
	for t: String in tiles:
		if not names.has(t): return "the atlas has no tile called %s" % t
		if RealBlocks.TILES[t] <= 0.0 or RealBlocks.TILES[t] > RealBlocks.DEEPEST: return "%s is %s deep" % [t, RealBlocks.TILES[t]]
	for t in 256:
		var c := im.get_pixel(t % 16, t / 16)
		var want := tiles.find(names[t]) + 1 if t < names.size() else 0
		if c.r8 != want: return "tile %d points at picture %d, not %d" % [t, c.r8, want]
	var src := FileAccess.get_file_as_string("res://world/rich.gdshaderinc")
	return "" if src.contains("w.y * %s)" % RealBlocks.DEEPEST) else "the shader reads another depth than RealBlocks.DEEPEST"

func test_only_realistic_loads_them() -> String:
	var w := VoxelWorld.new(5)
	w._materials.append(ShaderMaterial.new())
	w.set_surfaces("rich")
	var m := w._materials[0] as ShaderMaterial
	var err := "" if m.get_shader_parameter("real_blocks") == null else "High loads the Realistic pictures"
	w.set_surfaces("real")
	if m.get_shader_parameter("real_blocks") == null or m.get_shader_parameter("real_which") == null: err = "Realistic goes without its pictures"
	w._materials.clear()
	w.free()
	return err
