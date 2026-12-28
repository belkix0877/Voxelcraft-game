extends RefCounted
## The picture of the rivers' way that the water's shader reads holds what WorldGen.river_way says, wherever you go.

var tree: SceneTree
func setup(t: SceneTree) -> void: tree = t

func test_it_shows_what_carries_you() -> String:
	var w := VoxelWorld.new(4242)
	w.render_distance = 2
	tree.root.add_child(w)
	var m := RiverMap.new(w)
	var bad := ""
	var ran := 0
	var worst := 0
	# there, a few steps on, back across, and far away
	for eye: Vector3 in [Vector3(-814, 50, 244), Vector3(-790, 50, 239), Vector3(-823, 50, 300), Vector3(2400, 50, -1700), Vector3(2397, 50, -1701)]:
		for i in 400:
			var t0 := Time.get_ticks_usec()
			m.tell(eye, true)
			if i > 0: worst = maxi(worst, Time.get_ticks_usec() - t0)
			if m._todo.is_empty(): break
		if not m._todo.is_empty(): bad = "never done: %d left" % m._todo.size()
		var c := m._at
		for y in range(c.y - 64, c.y + 64, 3):
			for x in range(c.x - 64, c.x + 64, 3):
				var want := w.gen.river_way((x + 0.5) * RiverMap.DOT, (y + 0.5) * RiverMap.DOT)
				var has := m._img.get_pixel(posmod(x, 128), posmod(y, 128))
				if want.length() > 0.5: ran += 1
				if Vector2(has.r, has.g).distance_to(want) > 0.01 and bad == "": bad = "at %s, dot %d, %d: %s, the river %s" % [eye, x, y, has, want]
	if bad == "" and ran < 30: bad = "hardly a river seen: %d dots" % ran
	if bad == "" and RiverMap.REACH * 2.0 != 384.0: bad = "the shader's RIVER_SPAN is another"
	# half a river's step stays nearest first: what you see is there at once
	m._at = Vector2i(1 << 20, 0)
	m.tell(Vector3(-814, 50, 244), true)
	var near := Vector2i(-272, 81)
	if bad == "" and m._img.get_pixel(posmod(near.x, 128), posmod(near.y, 128)).r == 0.0: bad = "the river at your feet comes last"
	m.tell(Vector3(-814, 50, 244), false)
	var mat := w._materials[2] as ShaderMaterial
	if bad == "" and float(mat.get_shader_parameter("river_on")) != 0.0: bad = "it runs on in the Emberdeep"
	print("  river map: the longest look took %d us" % worst)
	w.free()
	return bad
