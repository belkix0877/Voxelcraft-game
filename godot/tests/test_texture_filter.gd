extends RefCounted
## 8b: texture filtering (Crisp / Balanced / Smooth) and anisotropic filtering. Crisp is the default and leaves
## the terrain materials and the shader lookups exactly as they were before 8b.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _new_world(filter := "") -> VoxelWorld:
	var world := VoxelWorld.new(1)
	if filter != "":
		world.texture_filter = filter
	tree.root.add_child(world)
	return world

func _param(world: VoxelWorld, i: int, name: String):
	return (world._materials[i] as ShaderMaterial).get_shader_parameter(name)

func test_defaults() -> String:
	# 1.2.0: blocks have twice the detail, which shimmers in the distance unless it's filtered
	if Settings.DEFAULTS.texture_filter != "smooth": return "the default filter is %s, not smooth" % Settings.DEFAULTS.texture_filter
	if Settings.DEFAULTS.anisotropy != "4x": return "anisotropy is %s by default, not 4x" % Settings.DEFAULTS.anisotropy
	if Settings.ANISO_LEVELS["4x"] != 2 or not FileAccess.get_file_as_string("res://project.godot").contains(Settings.ANISO_KEY + "=2"): return "project.godot has another level than the default"
	for p in Settings.PRESETS:
		if Settings.PRESETS[p].has("texture_filter") or Settings.PRESETS[p].has("anisotropy"):
			return "preset %s changes the filtering (that is the player's own choice)" % p
	return ""

## Crisp always reads the sharpest texels, whatever the distance; the shader's sizes are the atlas's
func test_shader_lookups() -> String:
	var inc := FileAccess.get_file_as_string("res://world/terrain_common.gdshaderinc")
	if inc.count("if (texture_filter == 0) {\n\t\treturn textureLod(atlas, uv, 0.0);") != 2: return "Crisp doesn't read the sharpest texels"
	if not inc.contains("ATLAS_PX = %d.0;" % (Blocks.ATLAS_CELL * 16)): return "the shader has another atlas size"
	if not inc.contains("GUTTER_PX = %d.0;" % Blocks.ATLAS_GUTTER): return "the shader has another gutter"
	# the water's body is in water_common.gdshaderinc (9b), shared by water and water_ssr
	for f in ["terrain_cutout.gdshader", "terrain_cutout_lite.gdshader", "water_common.gdshaderinc"]:
		var src := FileAccess.get_file_as_string("res://world/%s" % f)
		if not src.contains("atlas_texture(UV)") and not src.contains("cutout_texture(UV, COLOR.a)"): return "%s doesn't go through atlas_texture" % f
	return ""

func test_each_filter_sets_the_materials() -> String:
	var world := _new_world()
	var err := ""
	for pair in [["balanced", 1], ["smooth", 2], ["crisp", 0], ["nonsense", 0]]:
		world.set_texture_filter(pair[0])
		for i in VoxelWorld.ATLAS_MATERIALS:
			if int(_param(world, i, "texture_filter")) != pair[1]:
				err = "%s: material %d has texture_filter %s, expected %d" % [pair[0], i, _param(world, i, "texture_filter"), pair[1]]
			elif pair[1] > 0 and (_param(world, i, "atlas_mip") == null or _param(world, i, "atlas_smooth") == null):
				err = "%s: material %d has no mip atlas" % [pair[0], i]
			if err != "": break
		if err != "": break
	if err == "" and _param(world, 3, "texture_filter") != null: err = "the portal material got a filter (it has its own atlas)"
	# the shadows-off (lite) shaders swap in on the same materials and keep the value
	if err == "":
		world.set_texture_filter("smooth")
		world.set_lite(true)
		if int(_param(world, 0, "texture_filter")) != 2: err = "the lite shader swap lost the filter"
		world.set_lite(false)
	world.queue_free()
	await tree.process_frame
	return err

func test_filter_set_before_the_world_is_added() -> String:
	var world := _new_world("balanced")
	var err := ""
	if int(_param(world, 0, "texture_filter")) != 1: err = "a filter chosen before _ready wasn't applied"
	world.queue_free()
	await tree.process_frame
	return err

static func _pixels(path: String) -> Image:
	var img: Image = (load(path) as Texture2D).get_image()
	if img.is_compressed(): img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img

## the atlas has mip levels; level 5 (the deepest the shader uses) holds only one tile's colours in each 2 x 2 tile, since the
## gutters round it are its own
func test_atlas_mips() -> String:
	var img := _pixels(Blocks.ATLAS)
	if img.get_width() != Blocks.ATLAS_CELL * 16 or img.get_height() != img.get_width(): return "the atlas is %d x %d" % [img.get_width(), img.get_height()]
	if Blocks.ATLAS_GUTTER * 2 + Blocks.ATLAS_TILE != Blocks.ATLAS_CELL: return "tile and gutters don't fill a cell"
	if not img.has_mipmaps(): return "no mip levels"
	var ofs := img.get_mipmap_offset(5)
	var l5 := Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, img.get_data().slice(ofs, ofs + 64 * 64 * 4))
	# tile column 1, row 0 (art at x 160..223, y 32..95): level-5 texel (5, 1) covers x 160..191, y 32..63
	var sum := Color(0, 0, 0, 0)
	for y in 32:
		for x in 32:
			sum += img.get_pixel(160 + x, 32 + y)
	var avg := sum / 1024.0
	var got := l5.get_pixel(5, 1)
	if absf(got.r - avg.r) > 0.03 or absf(got.g - avg.g) > 0.03 or absf(got.b - avg.b) > 0.03:
		return "level 5 texel is %s, the texels under it average %s" % [got, avg]
	return ""

## atlas_hd.png is built from atlas.png and the 64 px tiles: whoever repaints either has to build it again
func test_atlas_is_up_to_date() -> String:
	var hd := _pixels(Blocks.ATLAS)
	var old := _pixels("res://assets/textures/atlas.png")
	var done: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tiles_hd.json"))
	if done.size() < 50: return "only %d tiles have twice the detail" % done.size()
	for t in 256:
		if float(t) in done: continue
		var x0 := (t % 16) * 64 + 16
		var y0 := (t / 16) * 64 + 16
		for i in range(0, 32, 3):
			for j in range(0, 32, 5):
				var a := old.get_pixel(x0 + j, y0 + i)
				var b := hd.get_pixel((x0 + j) * 2, (y0 + i) * 2)
				if a.a > 0.0 and not a.is_equal_approx(b): return "tile %d differs from atlas.png: run tools/build_atlas_hd.py" % t
	return ""

## anisotropy goes in the settings override for the next start, next to the renderer choice, and 4x, the game's own, removes it
func test_anisotropy_override() -> String:
	var path := Settings.override_path()
	var saved := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var had := FileAccess.file_exists(path)
	var api_before := String(Settings.get_value("graphics_api"))
	var aniso_before := String(Settings.get_value("anisotropy"))
	var err := ""
	Settings.set_value("anisotropy", "8x")
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK: err = "8x wrote no override"
	elif int(cfg.get_value("rendering", Settings.ANISO_KEY, -1)) != 3: err = "8x stored as %s, expected 3" % cfg.get_value("rendering", Settings.ANISO_KEY, -1)
	if err == "":
		Settings.set_graphics_api("opengl")   # the renderer choice must keep the anisotropy, and back
		cfg = ConfigFile.new(); cfg.load(path)
		if int(cfg.get_value("rendering", Settings.ANISO_KEY, -1)) != 3: err = "choosing a renderer dropped the anisotropy"
		elif String(cfg.get_value("rendering", "renderer/rendering_method", "")) != "gl_compatibility": err = "the renderer choice wasn't written"
	if err == "":
		Settings.set_graphics_api("auto")
		cfg = ConfigFile.new(); cfg.load(path)
		if int(cfg.get_value("rendering", Settings.ANISO_KEY, -1)) != 3: err = "Automatic dropped the anisotropy"
		elif cfg.has_section_key("rendering", "renderer/rendering_method"): err = "Automatic left a renderer key"
	if err == "":
		Settings.set_value("anisotropy", "off")
		cfg = ConfigFile.new(); cfg.load(path)
		if int(cfg.get_value("rendering", Settings.ANISO_KEY, -1)) != 0: err = "Off wasn't stored"
	if err == "":
		Settings.set_value("anisotropy", "4x")
		if FileAccess.file_exists(path) and ConfigFile.new().load(path) == OK:
			cfg = ConfigFile.new(); cfg.load(path)
			if cfg.has_section_key("rendering", Settings.ANISO_KEY): err = "4x left the anisotropy key"
		if err == "" and FileAccess.file_exists(path) and not had: err = "an empty override file was left behind"
	# put everything back as it was
	Settings.values.graphics_api = api_before
	Settings.values.anisotropy = aniso_before
	Settings.save_settings()
	if had:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(saved)
		f.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return err
