extends SceneTree
## how far does the standing leg move over the ground while the bird wades, at the water line and at the foot?
func _initialize() -> void:
	await process_frame
	var deep := 1.9; var long := 0.42 - 0.02 - 0.24
	var way := 0.0; var net := {"water line": 0.0, "foot": 0.0}; var most := {"water line": 0.0, "foot": 0.0}; var sum := {"water line": 0.0, "foot": 0.0}
	for luck in range(1, 21):
		var h := Heron.new(Vector3(-582.5, 62.9, 1098.7), Vector3(-571.5, 62.9, 1098.7), deep, luck); root.add_child(h); var was := {}
		for n in 60 * 900:
			var p: Vector3 = h.position; h.live(1.0 / 60, false); var d := h.position - p
			for i in 2:
				var down: bool = cos(h._steps + PI * i) < 0.0 and h._going > 0.95 and d.length() > 0
				for w in net:
					var g: Transform3D = h._shins[i].global_transform; var a: Vector3 = g.origin; var b: Vector3 = g * Vector3(0, -(long + deep / 1.6), 0)
					var at := b if w == "foot" else a.lerp(b, (a.y - 62.9) / (a.y - b.y))
					var k := "%s%d" % [w, i]
					if down and was.get(k) != null:
						var m: Vector3 = at - was[k]; m.y = 0; sum[w] += m.length(); net[w] += m.dot(d.normalized()); most[w] = maxf(most[w], m.length() * 60)
						if w == "foot": way += d.length()
					was[k] = at if down else null
		h.free()
	for w in net: print("%s: moves %.0f%% of the way the body does, net %.0f%%, fastest %.2f blocks/s (body 0.30)" % [w, 100 * sum[w] / way, 100 * net[w] / way, most[w]])
	quit()
