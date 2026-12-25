extends RefCounted
## The solid terrain's shader tells lava and grass from their tiles (terrain_common.gdshaderinc) and draws them in a way of
## their own: molten rock, and a meadow with gusts running over it. The cells named there have to be those blocks' tiles.

func _cell(name: String) -> int:
	var src := FileAccess.get_file_as_string("res://world/terrain_common.gdshaderinc")
	var re := RegEx.create_from_string("const vec2 %s = vec2\\((\\d+)\\.0, (\\d+)\\.0\\);" % name)
	var m := re.search(src)
	return int(m.get_string(1)) + int(m.get_string(2)) * 16 if m != null else -1

func test_cells_are_the_right_tiles() -> String:
	var want := {"LAVA_CELL": Blocks.LAVA, "LAWN_CELL": Blocks.GRASS, "MOSS_CELL": int(Data.block_ids.SKYMOSS)}
	for name in want:
		var tile: int = Blocks.tex[want[name] * 4]
		if _cell(name) != tile: return "%s is tile %d, the block's is %d" % [name, _cell(name), tile]
	return ""

## with shadows and without: the same ground
func test_both_shaders_know_them() -> String:
	for f in ["terrain.gdshader", "terrain_lite.gdshader"]:
		var src := FileAccess.get_file_as_string("res://world/" + f)
		if not src.contains("is_cell(UV, LAVA_CELL)") or not src.contains("molten("): return "%s draws lava as a plain tile" % f
		if not src.contains("is_cell(UV, LAWN_CELL)") or not src.contains("lawn("): return "%s draws grass as a plain tile" % f
	return ""

func test_no_blue_in_caves() -> String:
	var src := FileAccess.get_file_as_string("res://world/air.gdshaderinc")
	if not src.contains("air_reach.z * lit") or not src.contains("sky_air(d), lit)"): return "the blue of far hills doesn't ask how much sky a place sees"
	return ""
