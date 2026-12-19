extends RefCounted
## With shadows off (the lite terrain shaders), the sun is softened near the horizon so sun-facing sides
## don't glow red-orange at dawn and dusk; see VoxelWorld.low_sun_scale.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_low_sun_scale_shape() -> String:
	if not is_equal_approx(VoxelWorld.low_sun_scale(0.0), VoxelWorld.LOW_SUN_FLOOR):
		return "at the horizon the scale is %f, expected %f" % [VoxelWorld.low_sun_scale(0.0), VoxelWorld.LOW_SUN_FLOOR]
	for h in [0.3, 0.5, 1.0]:
		if not is_equal_approx(VoxelWorld.low_sun_scale(h), 1.0):
			return "a sun at h = %.2f is scaled by %f (should be full)" % [h, VoxelWorld.low_sun_scale(h)]
	for h in [-0.01, -0.5, -1.0]:
		if not is_equal_approx(VoxelWorld.low_sun_scale(h), 1.0):
			return "the moon (h = %.2f) is scaled by %f" % [h, VoxelWorld.low_sun_scale(h)]
	var last := 0.0
	for i in 31:
		var v := VoxelWorld.low_sun_scale(i * 0.01)
		if v < last - 1e-6: return "the scale drops as the sun rises (h = %.2f)" % (i * 0.01)
		if v < VoxelWorld.LOW_SUN_FLOOR - 1e-6 or v > 1.0 + 1e-6: return "scale %f out of range" % v
		last = v
	return ""

func test_main_softens_only_the_lite_sun() -> String:
	# the scale is applied once, only while the lite shaders are in use, and only in the overworld
	var src := FileAccess.get_file_as_string("res://main.gd")
	if src.count("VoxelWorld.low_sun_scale(") != 1: return "main.gd should call low_sun_scale exactly once"
	if src.find("if world.lite and (dims == null or dims.dim == Dims.OVER):") < 0:
		return "main.gd's low-sun scale isn't gated on world.lite and the overworld"
	return ""
