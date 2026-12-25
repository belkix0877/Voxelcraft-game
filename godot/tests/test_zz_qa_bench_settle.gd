extends RefCounted
## The benchmark waits until the world around it is drawn. Only chunks inside the view circle ever are, so it must not
## wait for the corners of a square: it used to sit out its 90-second limit at every stop.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_view_circle_fills() -> String:
	var world := VoxelWorld.new(4242)
	world.render_distance = 4
	tree.root.add_child(world)
	var focus := Vector3(8, 98, 8)
	var r := world.render_distance - 1
	var t0 := Time.get_ticks_msec()
	var m := Vector2i(0, 1)
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(focus)
		m = world.meshed_around(focus, r, true)
		if m.x >= m.y and world.pending_jobs() == 0:
			break
		await tree.process_frame
	var err := ""
	if m.x < m.y:
		err = "the view circle never filled: %d of %d" % [m.x, m.y]
	elif m.y != 45:
		err = "counted %d chunks, not the 45 of the 7x7 square inside the circle" % m.y
	elif world.meshed_around(focus, r).y != 49:
		err = "the loading screen's square count changed"
	world.queue_free()
	await tree.process_frame
	return err

## the "creatures" view: every one of the herd stands apart, in front of you, whatever its size
func test_herd_stands_in_front() -> String:
	for kind in ["mossling", "zombie", "cow", "thornback", "warden"]:
		var d: Dictionary = MobManager.defs()[kind]
		var spots := Bench.herd_spots(Vector3(0.5, 121, 0.5), float(d.w), float(d.h))
		if spots.size() != Bench.HERD:
			return "%d places for %d of %s" % [spots.size(), Bench.HERD, kind]
		for i in spots.size():
			if spots[i].z > -3.0:
				return "%s number %d stands on top of the camera" % [kind, i]
			for j in i:
				if spots[i].distance_to(spots[j]) < float(d.w) * 1.2:
					return "%s %d and %d stand inside each other" % [kind, i, j]
	return ""
