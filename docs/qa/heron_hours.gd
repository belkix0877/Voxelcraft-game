extends SceneTree
## the heron for many hours, fast: does it leave its beat, jump, spin or slide?
func _initialize() -> void:
	await process_frame
	for fps in [60.0, 30.0, 5.0]:
		var far := 0.0; var jump := 0.0; var spin := 0.0; var off := 0.0; var acts := {}; var slip := []; var walked := 0.0; var bill := 9.0; var strikes := 0; var still_move := 0.0; var bend := 0.0
		for luck in range(1, 21):
			var a := Vector3(-582.5, 62.9, 1098.7); var b := Vector3(-571.5, 62.9, 1098.7)
			var h := Heron.new(a, b, 0.9, luck); root.add_child(h); var foot := [null, null]
			for n in int(1800 * fps):
				var was: Vector3 = h.position; var turn: float = h.rotation.y; var did: String = h.doing; var pose: PackedFloat32Array = h._pose.duplicate()
				h.live(1.0 / fps, int(n / fps) % 600 > 500)
				var d: float = h.position.distance_to(was); jump = maxf(jump, d * fps); spin = maxf(spin, absf(wrapf(h.rotation.y - turn, -PI, PI)) * fps); walked += d
				off = maxf(off, maxf(maxf(a.x - h.position.x, h.position.x - b.x), absf(h.position.z - a.z) + absf(h.position.y - a.y)))
				if h.doing != did: acts[h.doing] = acts.get(h.doing, 0) + 1
				if d > 0 and h.doing != "wade": still_move += d
				for i in 5: bend = maxf(bend, absf(h._pose[i] - pose[i]) * fps)
				bill = minf(bill, h.to_global(h.bill_tip()).y - a.y)
				# the foot that carries: how far does it creep over the ground?
				for i in 2:
					var down: bool = cos(h._steps + PI * i) < -0.2 and h._going > 0.95
					var at: Vector3 = h._shins[i].global_transform * Vector3(0, -(0.42 - 0.02 - 0.24 + 0.9 / 1.6), 0)
					if down and foot[i] != null: slip.append([d, Vector2(at.x - foot[i].x, at.z - foot[i].z).length()])
					foot[i] = at if down else null
			strikes += h.strikes; h.free()
		var body := 0.0; var feet := 0.0
		for s in slip: body += s[0]; feet += s[1]
		print("%d fps, 10 hours: beyond its line %.3f, fastest %.2f blocks/s, turns %.1f rad/s at most, joint %.1f rad/s, moved while not wading %.3f, walked %.0f, bill lowest %.2f, strikes %d | the standing foot creeps %.0f%% of the way walked" % [fps, off, jump, spin, bend, still_move, walked, bill, strikes, 100 * feet / maxf(body, .001)], " ", acts)
	quit()
