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

func test_defaults_keep_todays_look() -> String:
	if Settings.DEFAULTS.texture_filter != "crisp": return "the default filter is %s, not crisp" % Settings.DEFAULTS.texture_filter
	if Settings.DEFAULTS.anisotropy != "off": return "anisotropy is on by default"
	for p in Settings.PRESETS:
		if Settings.PRESETS[p].has("texture_filter") or Settings.PRESETS[p].has("anisotropy"):
			return "preset %s changes the filtering (it should stay crisp until the player picks)" % p
	return ""

## the Crisp branch of the shaders is the original lookup, word for word
func test_crisp_shader_lookups_unchanged() -> String:
	var inc := FileAccess.get_file_as_string("res://world/terrain_common.gdshaderinc")
	if not inc.contains("if (texture_filter == 0) {\n\t\treturn textureGrad(atlas, uv, dFdx(g), dFdy(g));"):
		return "the solid terrain's Crisp lookup isn't the original textureGrad(atlas, uv, dFdx(g), dFdy(g))"
	if not inc.contains("if (texture_filter == 0) {\n\t\treturn texture(atlas, uv);"):
		return "the cut-out Crisp lookup isn't the original texture(atlas, uv)"
	if not inc.contains("uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;"):
		return "the atlas sampler changed"
	if not inc.contains("uniform int texture_filter = 0;"): return "texture_filter doesn't default to 0 (Crisp)"
	# the water's body is in water_common.gdshaderinc (9b), shared by water and water_ssr
	for f in ["terrain_cutout.gdshader", "terrain_cutout_lite.gdshader", "water_common.gdshaderinc"]:
		var src := FileAccess.get_file_as_string("res://world/%s" % f)
		if not src.contains("atlas_texture(UV)"): return "%s doesn't go through atlas_texture" % f
	return ""

## a world on Crisp sets nothing new on its materials: no filter value, no mip atlas
func test_crisp_materials_unchanged() -> String:
	var world := _new_world()
	var err := ""
	var atlas: Texture2D = load("res://assets/textures/atlas.png")
	for i in VoxelWorld.ATLAS_MATERIALS:
		var tf = _param(world, i, "texture_filter")
		if tf != null and int(tf) != 0: err = "material %d has texture_filter %s on Crisp" % [i, tf]
		elif _param(world, i, "atlas_mip") != null: err = "material %d got a mip atlas on Crisp" % i
		elif _param(world, i, "atlas") != atlas: err = "material %d lost its atlas" % i
		if err != "": break
	world.queue_free()
	await tree.process_frame
	return err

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

## the mip atlas: same size, with mip levels; level 4 (the deepest the shader uses) is the box average of the
## level-0 texels it covers, so each 2 × 2 tile at that level holds only that tile's colours (the shader keeps
## its footprint inside the 16-texel gutters, which repeat the tile's edge texels)
func test_mip_atlas() -> String:
	var img := VoxelWorld.mip_atlas_image()
	if img.get_width() != 1024 or img.get_height() != 1024: return "the mip atlas is %dx%d" % [img.get_width(), img.get_height()]
	if not img.has_mipmaps(): return "no mip levels"
	var base: Image = (load("res://assets/textures/atlas.png") as Texture2D).get_image()
	if base.is_compressed(): base.decompress()
	base.convert(Image.FORMAT_RGBA8)
	var ofs := img.get_mipmap_offset(4)
	var l4 := Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, img.get_data().slice(ofs, ofs + 64 * 64 * 4))
	# tile column 1, row 0 (art at x 80..111, y 16..47): level-4 texel (5, 1) covers x 80..95, y 16..31
	var sum := Color(0, 0, 0, 0)
	for y in 16:
		for x in 16:
			sum += base.get_pixel(80 + x, 16 + y)
	var avg := sum / 256.0
	var got := l4.get_pixel(5, 1)
	if absf(got.r - avg.r) > 0.03 or absf(got.g - avg.g) > 0.03 or absf(got.b - avg.b) > 0.03:
		return "level 4 texel is %s, the 16 x 16 texels under it average %s" % [got, avg]
	return ""

## anisotropy goes in the settings override for the next start, next to the renderer choice, and Off removes it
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
		if FileAccess.file_exists(path) and ConfigFile.new().load(path) == OK:
			cfg = ConfigFile.new(); cfg.load(path)
			if cfg.has_section_key("rendering", Settings.ANISO_KEY): err = "Off left the anisotropy key"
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
