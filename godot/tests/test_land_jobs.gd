extends RefCounted
## Land loads on several cores (VoxelWorld.wide_for), but never on all of them, and every job is accounted for.
var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_some_threads_stay_free() -> String:
	for n in range(1, 65):
		var own := maxi(1, int(n * 0.3))          # what Godot lets low priority jobs have
		var play := own + VoxelWorld.wide_for(n, false)
		var load_ := own + VoxelWorld.wide_for(n, true)
		if n >= 4 and play > n - 2: return "%d threads: %d on the land while you play" % [n, play]
		if n >= 3 and load_ > n - 1: return "%d threads: %d on the land behind the loading screen" % [n, load_]
		if load_ < play: return "%d threads: fewer while loading" % n
		if play > maxi(VoxelWorld.MOST, own): return "%d threads: %d at once" % [n, play]
	if VoxelWorld.wide_for(4, false) != 1 or VoxelWorld.wide_for(8, false) != 4: return "4 threads: %d, 8: %d" % [VoxelWorld.wide_for(4, false), VoxelWorld.wide_for(8, false)]
	return ""

func test_every_job_is_counted_back() -> String:
	var w := VoxelWorld.new(4242, 4)
	w.render_distance = 3
	tree.root.add_child(w)
	var at := Vector3(8, 80, 8)
	var most := 0
	var err := ""
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		w.update(at, 30.0)
		most = maxi(most, w._wide)
		if w._wide > VoxelWorld.wide_for(OS.get_processor_count(), true): err = "%d wide jobs at once" % w._wide
		var m := w.meshed_around(at, 2)
		if m.x >= m.y and w.pending_jobs() == 0: break
		await tree.process_frame
	if err == "" and w.pending_jobs() != 0: err = "it never finished"
	if err == "" and w._wide != 0: err = "%d wide jobs were never counted back" % w._wide
	if err == "" and most == 0 and VoxelWorld.wide_for(OS.get_processor_count(), true) > 0: err = "no job had a thread of its own"
	w.queue_free()
	return err
