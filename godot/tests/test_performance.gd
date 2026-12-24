extends RefCounted
## Stage 5a: the first-launch preset follows the graphics adapter, presets are complete, and the world
## swaps to the lite terrain shaders exactly while shadows are off.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

## first launch picks a preset by GPU class (stage 6c): the reference Mac (Iris Plus 655) gets Low, good integrated
## graphics and weak dedicated cards Medium, dedicated cards High, and only clearly high-end cards Ultra
func test_first_launch_preset_follows_the_graphics() -> String:
	var cases := [
		["llvmpipe (LLVM 15.0.7, 256 bits)", "Mesa", "low"],
		["", "", "medium"],
		["Intel(R) Iris(TM) Plus Graphics 655", "Intel Inc.", "low"],
		["Intel(R) Iris(R) Plus Graphics 655", "Intel", "low"],
		["Intel(R) UHD Graphics 630", "Intel", "low"],
		["Intel(R) HD Graphics 620", "Intel", "low"],
		["Mesa Intel(R) UHD Graphics 620 (KBL GT2)", "Intel", "low"],
		["Intel(R) Iris(TM) Pro Graphics 5200", "Intel Inc.", "low"],
		["Intel(R) Iris(R) Xe Graphics", "Intel", "medium"],
		["Mesa Intel(R) Xe Graphics (TGL GT2)", "Intel", "medium"],
		["Mesa Intel(R) Graphics (ADL GT2)", "Intel", "medium"],
		["Intel(R) Arc(TM) Graphics", "Intel", "medium"],
		["Intel(R) Arc(TM) 140V GPU (16GB)", "Intel", "medium"],
		["Intel(R) Arc(TM) A370M Graphics", "Intel", "medium"],
		["Intel(R) Arc(TM) Pro A60 Graphics", "Intel", "medium"],
		["Intel(R) Arc(TM) A750 Graphics", "Intel", "high"],
		["Intel(R) Arc(TM) A770 Graphics", "Intel", "high"],
		["Intel(R) Arc(TM) B580 Graphics", "Intel", "high"],
		["llvmpipe (LLVM 15.0.7, 256 bits)", "Mesa", "low"],
		["SwiftShader Device (Subzero)", "Google", "low"],
		["Microsoft Basic Render Driver", "Microsoft", "low"],
		["ANGLE (Intel, Intel(R) UHD Graphics 620 Direct3D11 vs_5_0 ps_5_0, D3D11)", "Google Inc. (Intel)", "low"],
		["Apple M1", "Apple", "medium"],
		["Apple M2", "Apple", "medium"],
		["Apple M4", "Apple", "medium"],
		["Apple M1 Pro", "Apple", "high"],
		["Apple M3 Max", "Apple", "high"],
		["Apple M2 Ultra", "Apple", "high"],
		["AMD Radeon Pro 5500M OpenGL Engine", "ATI Technologies Inc.", "high"],
		["AMD Radeon Pro 560X OpenGL Engine", "ATI Technologies Inc.", "medium"],
		["AMD Radeon Pro Vega 20", "AMD", "high"],
		["AMD Radeon Pro 580X", "AMD", "high"],
		["AMD Radeon R9 M370X OpenGL Engine", "ATI Technologies Inc.", "low"],
		["AMD Radeon HD 6750M OpenGL Engine", "ATI Technologies Inc.", "low"],
		["AMD Radeon(TM) Graphics", "AMD", "medium"],
		["AMD Radeon(TM) Vega 8 Graphics", "AMD", "medium"],
		["AMD Radeon(TM) Vega 3 Graphics", "AMD", "low"],
		["AMD Radeon(TM) RX Vega 11 Graphics", "AMD", "medium"],
		["AMD Radeon RX Vega 64", "AMD", "high"],
		["AMD Radeon 680M", "AMD", "medium"],
		["AMD Radeon 780M Graphics", "AMD", "medium"],
		["AMD Radeon(TM) 890M Graphics", "AMD", "medium"],
		["AMD Radeon(TM) 610M", "AMD", "low"],
		["AMD Radeon(TM) 8060S Graphics", "AMD", "high"],
		["AMD Radeon Graphics (radeonsi, raphael_mendocino, LLVM 17.0.6, DRM 3.57)", "AMD", "low"],
		["AMD Custom GPU 0405 (radeonsi, vangogh, LLVM 15.0.7, DRM 3.54)", "AMD", "medium"],
		["Radeon RX 560 Series", "ATI Technologies Inc.", "medium"],
		["AMD Radeon RX 580 Series", "ATI Technologies Inc.", "high"],
		["AMD Radeon RX 6400", "AMD", "medium"],
		["AMD Radeon RX 6500 XT", "AMD", "high"],
		["AMD Radeon RX 7900 GRE", "AMD", "high"],
		["AMD Radeon RX 7900 XT", "AMD", "ultra"],
		["AMD Radeon RX 7900 XTX (RADV NAVI31)", "radv", "ultra"],
		["AMD Radeon RX 9070", "AMD", "high"],
		["AMD Radeon RX 9070 XT", "AMD", "ultra"],
		["NVIDIA GeForce MX250", "NVIDIA", "medium"],
		["NVIDIA GeForce MX450", "NVIDIA", "medium"],
		["NVIDIA GeForce 940MX", "NVIDIA", "low"],
		["NVIDIA GeForce GT 1030", "NVIDIA", "medium"],
		["NVIDIA GeForce GT 750M OpenGL Engine", "NVIDIA Corporation", "low"],
		["NVIDIA GeForce GTX 750 Ti", "NVIDIA", "medium"],
		["NVIDIA GeForce GTX 960M", "NVIDIA", "medium"],
		["NVIDIA GeForce GTX 980M", "NVIDIA", "medium"],
		["NVIDIA GeForce GTX 960", "NVIDIA", "medium"],
		["NVIDIA GeForce GTX 970", "NVIDIA", "high"],
		["NVIDIA GeForce GTX 1050 Ti with Max-Q Design/PCIe/SSE2", "NVIDIA Corporation", "medium"],
		["NVIDIA GeForce GTX 1060 6GB", "NVIDIA", "high"],
		["NVIDIA GeForce GTX 1650", "NVIDIA", "high"],
		["NVIDIA GeForce GTX 1660/PCIe/SSE2", "NVIDIA Corporation", "high"],
		["NVIDIA GeForce RTX 2050", "NVIDIA", "medium"],
		["NVIDIA GeForce RTX 3050 Laptop GPU", "NVIDIA", "high"],
		["NVIDIA GeForce RTX 4070 Ti SUPER", "NVIDIA", "high"],
		["NVIDIA GeForce RTX 4080 SUPER", "NVIDIA", "ultra"],
		["NVIDIA GeForce RTX 4090 Laptop GPU", "NVIDIA", "ultra"],
		["NVIDIA GeForce RTX 5090/PCIe/SSE2", "NVIDIA Corporation", "ultra"],
		["NVIDIA RTX A500 Laptop GPU", "NVIDIA", "medium"],
		["NVIDIA RTX A4000", "NVIDIA", "high"],
		["Quadro RTX 5000", "NVIDIA", "high"],
		["NVIDIA TITAN Xp", "NVIDIA", "high"],
		["D3D12 (NVIDIA GeForce RTX 3080)", "Microsoft Corporation", "high"],
		["NVIDIA Tegra X1", "NVIDIA", "low"],
		["Adreno (TM) 650", "Qualcomm", "low"],
		["Qualcomm(R) Adreno(TM) X1-85 GPU", "Qualcomm", "medium"],
		["Mali-G78", "ARM", "low"],
		["V3D 4.2", "Broadcom", "low"],
		["", "", "medium"],
		["Some Future GPU 9000", "Unknown", "medium"],
		["NVIDIA GeForce MX130", "NVIDIA", "low"],
		["NVIDIA GeForce MX150", "NVIDIA", "medium"],
		["NVIDIA GeForce GTX 770", "NVIDIA", "medium"],
		["NVIDIA GeForce GTX 650", "NVIDIA", "low"],
		["GeForce GTX TITAN", "NVIDIA", "medium"],
		["NVIDIA GeForce GTX TITAN X", "NVIDIA", "high"],
		["NVIDIA TITAN RTX", "NVIDIA", "high"],
		["NVIDIA RTX 500 Ada Generation Laptop GPU", "NVIDIA", "medium"],
		["NVIDIA GeForce GTX 780M OpenGL Engine", "NVIDIA Corporation", "medium"],
		["NVIDIA GeForce GTX 680MX OpenGL Engine", "NVIDIA Corporation", "low"],
		["NVIDIA GeForce GTX 950M", "NVIDIA", "medium"],
		["AMD FirePro D700 OpenGL Engine", "ATI Technologies Inc.", "medium"],
		["AMD FirePro W4100", "AMD", "low"],
		["AMD Radeon R9 M395X OpenGL Engine", "ATI Technologies Inc.", "medium"],
		["AMD Radeon R9 M290X OpenGL Engine", "ATI Technologies Inc.", "medium"],
		["AMD Radeon HD 7970", "AMD", "medium"],
		["AMD Radeon HD 6970M OpenGL Engine", "ATI Technologies Inc.", "low"],
		["AMD Radeon 530", "AMD", "low"],
		["AMD Radeon 540X", "AMD", "medium"],
		["AMD Radeon(TM) 625", "AMD", "low"],
		["AMD Radeon Graphics (radeonsi, raven, LLVM 15.0.7, DRM 3.49)", "AMD", "medium"],
		["AMD Radeon Graphics (radeonsi, raven2, LLVM 15.0.7, DRM 3.49)", "AMD", "low"],
		["AMD Radeon PRO W6400", "AMD", "medium"],
		["AMD Radeon PRO W7600", "AMD", "high"],
		["AMD Radeon Pro W5700X", "AMD", "high"],
		["AMD Radeon PRO Graphics", "AMD", "medium"],
		["AMD Radeon Pro 5300M OpenGL Engine", "ATI Technologies Inc.", "high"],
		["AMD Radeon RX 5300M", "AMD", "high"],
		["Mesa Intel(R) Graphics (ADL-N)", "Intel", "low"],
		["Intel(R) UHD Graphics (TGL GT1)", "Intel", "low"],
		["Intel(R) Arc(TM) Pro Graphics", "Intel", "medium"],
		["ANGLE (Apple, ANGLE Metal Renderer: Apple M1 Pro, Unspecified Version)", "Google Inc. (Apple)", "high"],
		["ANGLE (Apple, ANGLE Metal Renderer: Apple M2, Unspecified Version)", "Google Inc. (Apple)", "medium"],
		["ANGLE (Intel Inc., ANGLE Metal Renderer: Intel(R) Iris(TM) Plus Graphics 655, Unspecified Version)", "Google Inc. (Intel Inc.)", "low"],
		["ANGLE (Intel, Intel(R) HD Graphics 520 Direct3D11 vs_5_0 ps_5_0, D3D11)", "Google Inc. (Intel)", "low"],
		["ANGLE (Intel, Intel(R) Iris(R) Xe Graphics (0x00009A49) Direct3D11 vs_5_0 ps_5_0, D3D11-30.0.101.1660)", "Google Inc. (Intel)", "medium"],
		["zink Vulkan 1.3(NVIDIA GeForce RTX 3060 (NVIDIA_PROPRIETARY))", "Mesa", "high"],
		["AMD Radeon Pro 5500M", "AMD", "high"],
		["Radeon RX Vega 8", "AMD", "medium"],
		["AMD Radeon RX 7900M", "AMD", "high"],
		["NVIDIA GeForce RTX 3050 Ti Laptop GPU", "NVIDIA", "high"],
		["Apple M2 Max", "Apple", "high"],
	]
	var wrong: PackedStringArray = []
	for c in cases:
		var got := Settings.auto_preset_for(c[0], c[1])
		if got != c[2]: wrong.append("%s → %s, expected %s" % [c[0], got, c[2]])
	# with the device type (Vulkan / DirectX 12): CPU and virtual adapters are Low; unknown names follow the type
	var dev := [
		["Some Future GPU 9000", "Unknown", RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "high"],
		["Some Future GPU 9000", "Unknown", RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "medium"],
		["Some Future GPU 9000", "Unknown", RenderingDevice.DEVICE_TYPE_OTHER, "medium"],
		["llvmpipe (LLVM 15.0.7, 256 bits)", "Mesa", RenderingDevice.DEVICE_TYPE_CPU, "low"],
		["NVIDIA GeForce RTX 3060", "NVIDIA", RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU, "low"],
		["Apple M1 Pro", "Apple", RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "high"],
	]
	for c in dev:
		var got := Settings.auto_preset_for_device(c[0], c[1], c[2])
		if got != c[3]: wrong.append("%s (type %d) → %s, expected %s" % [c[0], c[2], got, c[3]])
	return "; ".join(wrong)

## dynamic resolution aims at what the frame cap and the screen allow, so it can raise the scale again under a
## 30 fps cap or on a 50 Hz screen (it used to wait for 60 fps, which those never reach)
func test_dynamic_resolution_ceiling() -> String:
	var M = load("res://main.gd")
	var cases := [[0, false, 60.0, 60.0], [0, true, 60.0, 60.0], [0, true, 50.0, 50.0], [30, true, 60.0, 30.0],
		[30, false, 0.0, 30.0], [144, false, 144.0, 60.0], [0, true, 120.0, 60.0], [0, true, -1.0, 60.0]]
	for c in cases:
		var got: float = M.dyn_res_ceiling(c[0], c[1], c[2])
		if not is_equal_approx(got, c[3]): return "cap %d vsync %s %.0f Hz → %.1f, expected %.1f" % [c[0], c[1], c[2], got, c[3]]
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

## with shadows on, chunks past the shadowed ring draw with the lite shaders (on OpenGL a shadowed sun draws
## every lit object twice), and swap back as the player comes near; with shadows off every chunk is lite anyway
func test_far_chunks_use_lite_shaders() -> String:
	var world := VoxelWorld.new(1)
	world.lite_beyond = 2
	tree.root.add_child(world)
	world._want_key = Vector3i(0, 0, world.render_distance)
	var tri := []
	tri.resize(Mesh.ARRAY_MAX)
	tri[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	var near := Chunk.new(1, 1)
	var far := Chunk.new(3, 0)
	for c in [near, far]:
		world.chunks[Vector2i(c.cx, c.cz)] = c
		world._show_mesh(c, [tri, tri, tri])   # solid, cut-out, water
	var err := ""
	var nm: Mesh = (near.node as MeshInstance3D).mesh
	var fm: Mesh = (far.node as MeshInstance3D).mesh
	if nm.surface_get_material(0) != world._materials[0] or nm.surface_get_material(1) != world._materials[1]:
		err = "a chunk in the shadowed ring lost the full shaders"
	elif fm.surface_get_material(0) != world._materials[VoxelWorld.FAR_LITE] or fm.surface_get_material(1) != world._materials[VoxelWorld.FAR_LITE + 1]:
		err = "a chunk past the ring kept the full shaders"
	elif fm.surface_get_material(2) != world._materials[2]:
		err = "water changed material"
	if err == "":
		# the player walks over: the far chunk is now near, and back
		world._want_key = Vector3i(3, 0, world.render_distance)
		world._refresh_far_lite()
		if fm.surface_get_material(0) != world._materials[0]: err = "didn't swap back to the full shaders up close"
		elif nm.surface_get_material(0) != world._materials[VoxelWorld.FAR_LITE]: err = "(1,1) didn't go lite from (3,0)"
	if err == "":
		world.set_lite_beyond(-1)
		if fm.surface_get_material(0) != world._materials[0] or nm.surface_get_material(1) != world._materials[1]: err = "ring off left lite chunks"
	if err == "":
		world.set_sun(Vector3.UP, Color(0.5, 0.4, 0.3))
		if (world._materials[VoxelWorld.FAR_LITE] as ShaderMaterial).get_shader_parameter("sun_dir") != Vector3.UP: err = "far lite shaders get no sun"
	var M = load("res://main.gd")
	if err == "" and M.lite_ring("low") != 4: err = "Low's ring is %d chunks, expected 4 (48 m)" % M.lite_ring("low")
	if err == "" and M.lite_ring("off") != -1: err = "shadows off still has a ring"
	world.queue_free()
	await tree.process_frame
	return err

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

func test_ultra_at_full_density_only_on_strong_cards() -> String:
	for c in [["NVIDIA GeForce GTX 960M", "NVIDIA", false], ["NVIDIA GeForce GTX 1060 6GB", "NVIDIA", false], ["Intel(R) Iris(TM) Plus Graphics 655", "Intel", false],
			["NVIDIA GeForce GTX 1080 Ti", "NVIDIA", true], ["NVIDIA GeForce RTX 3080", "NVIDIA", true], ["Apple M5 Pro", "Apple", true], ["Apple M1", "Apple", false]]:
		if Settings.draws_4k(c[0], c[1]) != c[2]: return "%s: full density %s" % [c[0], not c[2]]
	return ""
