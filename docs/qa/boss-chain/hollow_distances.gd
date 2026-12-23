extends SceneTree
func _initialize() -> void:
	await process_frame
	var ds := []; var none := 0; var a := int(OS.get_environment("A")); var t0 := Time.get_ticks_msec(); var n := 0
	for s in range(a, a + 60):
		if Time.get_ticks_msec() - t0 > 55000: break
		var g = WorldGen.new(s * 7919 + 13); g.gen_version = 3; var sp: Vector3 = g.find_spawn(); n += 1
		var h: Dictionary = g.structures.hollows.nearest(sp.x, sp.z, 2400.0)
		if h.is_empty(): none += 1; printerr("FAR none within 2400: seed ", s * 7919 + 13)
		else: ds.append(roundi(Vector2(int(h.pool.x) - sp.x, int(h.pool.y) - sp.z).length()))
	ds.sort(); printerr("FAR seeds %d, none %d: %s" % [n, none, str(ds)]); quit()
