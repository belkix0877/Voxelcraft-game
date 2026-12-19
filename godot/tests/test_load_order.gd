extends RefCounted
## The chunk load order is sorted once per render distance, not on every chunk crossing (that re-sort was a
## stutter when walking or flying at high render distances), and Perf keeps per-system peaks so a one-frame
## hitch shows in the F3 screen instead of being averaged away.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_want_offsets_sorted_and_cached() -> String:
	var world := VoxelWorld.new(1)
	var err := ""
	var a: Array = world.want_offsets(9)
	if a.size() != 19 * 19: err = "radius 9 gave %d offsets, expected 361" % a.size()
	elif a[0][1] != Vector2i.ZERO: err = "the nearest offset isn't the player's own chunk"
	else:
		var seen := {}
		for i in a.size():
			var o: Vector2i = a[i][1]
			if int(a[i][0]) != o.x * o.x + o.y * o.y: err = "offset %s carries distance %d" % [o, a[i][0]]; break
			if i > 0 and int(a[i][0]) < int(a[i - 1][0]): err = "offsets aren't nearest first at %d" % i; break
			if absi(o.x) > 9 or absi(o.y) > 9: err = "offset %s is outside radius 9" % o; break
			seen[o] = true
		if err == "" and seen.size() != a.size(): err = "duplicate offsets"
	if err == "" and not is_same(world.want_offsets(9), a): err = "the same radius was sorted again"
	if err == "" and world.want_offsets(5).size() != 11 * 11: err = "a new radius didn't rebuild the order"
	world.free()
	return err

func test_crossing_no_longer_sorts() -> String:
	var src := FileAccess.get_file_as_string("res://world/world.gd")
	var at := src.find("func update(")
	var upd := src.substr(at, src.find("\nfunc ", at + 10) - at)
	if upd.find("sort_custom") >= 0: return "world.update still sorts on a chunk crossing"
	if upd.find("Perf.add(\"world cross\"") < 0 or upd.find("Perf.add(\"world apply\"") < 0:
		return "the crossing and upload steps aren't timed"
	return ""

func test_perf_peak_keeps_a_one_frame_hitch() -> String:
	var k := "zz_test_hitch"
	Perf._frame[k] = 70.0
	Perf.flush()
	var smoothed := float(Perf.ms.get(k, 0.0))
	var pk := float(Perf.peak.get(k, 0.0))
	var err := ""
	if pk < 69.9: err = "peak after a 70 ms frame is %.1f" % pk
	elif Perf.text().find("Peaks ms:") < 0 or Perf.text().find(k) < 0: err = "the peak isn't shown"
	else:
		for i in 120:
			Perf._frame[k] = 0.0
			Perf.flush()
		if float(Perf.peak.get(k, 0.0)) > 1.0: err = "peak didn't decay (%.2f after 120 quiet frames)" % Perf.peak[k]
	Perf.ms.erase(k)
	Perf.peak.erase(k)
	return err if err != "" else ("" if smoothed <= 70.0 else "smoothed value above the frame")
