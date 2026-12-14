extends RefCounted
## Stage 5a: the first-launch preset follows the graphics adapter, presets are complete, and the world
## swaps to the lite terrain shaders exactly while shadows are off.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_first_launch_preset_follows_the_graphics() -> String:
	var cases := [
		["llvmpipe (LLVM 15.0.7, 256 bits)", "Mesa", "low"],
		["Intel(R) Iris(R) Plus Graphics 655", "Intel Inc.", "low"],
		["Intel(R) UHD Graphics 630", "Intel", "low"],
		["AMD Radeon Pro 5500M OpenGL Engine", "ATI Technologies Inc.", "medium"],
		["NVIDIA GeForce GTX 1660/PCIe/SSE2", "NVIDIA Corporation", "medium"],
		["Apple M1", "Apple", "medium"],
		["", "", "medium"],
	]
	for c in cases:
		var got := Settings.auto_preset_for(c[0], c[1])
		if got != c[2]: return "%s → %s, expected %s" % [c[0], got, c[2]]
	return ""

func test_presets_set_the_same_keys() -> String:
	var keys: Array = Settings.PRESETS.low.keys()
	keys.sort()
	for name in Settings.PRESETS:
		var k: Array = Settings.PRESETS[name].keys()
		k.sort()
		if k != keys: return "preset %s sets %s, low sets %s" % [name, k, keys]
		for key in k:
			if not Settings.DEFAULTS.has(key): return "preset key %s has no default" % key
	# the defaults are the Medium preset
	for key in Settings.PRESETS.medium:
		if Settings.DEFAULTS[key] != Settings.PRESETS.medium[key]: return "default %s = %s, Medium has %s" % [key, Settings.DEFAULTS[key], Settings.PRESETS.medium[key]]
	return ""

func test_lite_shaders_only_without_shadows() -> String:
	var world := VoxelWorld.new(1)
	world.set_lite(true)      # before _ready: applied when the materials are made
	tree.root.add_child(world)
	var m0 := world._materials[0] as ShaderMaterial
	var m1 := world._materials[1] as ShaderMaterial
	if m0.shader.resource_path != VoxelWorld.LITE_SHADERS[0] or m1.shader.resource_path != VoxelWorld.LITE_SHADERS[1]: return "lite not applied at start"
	world.set_sun(Vector3.UP, Color(0.5, 0.4, 0.3))
	if m0.get_shader_parameter("sun_dir") != Vector3.UP: return "sun not passed to the lite shader"
	world.set_brightness(0.8)
	world.set_lite(false)
	if m0.shader.resource_path != VoxelWorld.SHADERS[0]: return "full shader not restored"
	if not is_equal_approx(float(m0.get_shader_parameter("brightness")), 0.8): return "brightness lost in the swap"
	if m0.get_shader_parameter("atlas") == null: return "atlas lost in the swap"
	world.queue_free()
	await tree.process_frame
	return ""
