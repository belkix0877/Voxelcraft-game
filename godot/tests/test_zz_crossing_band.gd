extends RefCounted
## Crossing into the next chunk visits only a band of chunks near the edge circles (render distance, the lite
## ring, the batching ring) instead of all of them (the play test's stutter). This walks a real world chunk by
## chunk and checks that a full pass afterwards changes nothing: same visibility, same far-lite materials, same
## batching state, nothing left loaded beyond the keep square.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func test_band_offsets_cover_every_chunk_that_can_flip() -> String:
	var w := VoxelWorld.new(1)
	var err := ""
	var band: Array = w.band_offsets([10, 14])
	var inband := {}
	for o in band:
		inband[o] = true
	for dz in range(-17, 18):
		for dx in range(-17, 18):
			var d := sqrt(float(dx * dx + dz * dz))
			var near := absf(d - 10.0) <= 1.5 or absf(d - 14.0) <= 1.5
			if near and not inband.has(Vector2i(dx, dz)):
				err = "offset %d,%d (%.2f) is near a circle but not in the band" % [dx, dz, d]
	if err == "" and band.size() >= 35 * 35 / 2: err = "the band holds %d offsets: hardly a band" % band.size()
	if err == "" and not is_same(w.band_offsets([10, 14]), band): err = "the band wasn't cached"
	w.free()
	return err

func _state(w: VoxelWorld) -> Dictionary:
	var vis := {}
	var lite := {}
	for p in w.chunks:
		var c: Chunk = w.chunks[p]
		if c.node != null:
			vis[p] = c.node.visible
			lite[p] = c.node.get_meta("far_lite", false)
	return {"vis": vis, "lite": lite, "regions": w._region_of.duplicate(), "arrays": w._arrays.keys()}

func test_walking_with_bands_matches_full_passes() -> String:
	var saved := Settings.values.duplicate(true)
	Settings.apply_preset("high")
	Settings.set_value("render_distance", 10)
	Settings.set_value("batch_far", true)   # the default, whatever this machine's saved settings say
	var main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Band test", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		main.mobs.spawning = false
		main.player.flying = true
		var w: VoxelWorld = main.world
		var pos: Vector3 = main.player.global_position
		pos.y = 110.0
		main.player.global_position = pos
		t0 = Time.get_ticks_msec()
		while (w.pending_jobs() > 0 or w.chunks.size() < 300) and Time.get_ticks_msec() - t0 < 90000:
			await _frames(5)
		# a walk with turns: east, north-east, then south, one chunk per few frames
		for i in 18:
			var d := Vector3(16, 0, 0) if i < 8 else (Vector3(16, 0, -16) if i < 12 else Vector3(0, 0, 16))
			pos += d
			main.player.global_position = pos
			await _frames(12)
		await _frames(30)
		# regions are built once they've been still for REGION_SETTLE_MS of real time, however fast the frames go by
		t0 = Time.get_ticks_msec()
		while (w.pending_jobs() > 0 or not w._region_dirty.is_empty() or not w._region_jobs.is_empty()) and Time.get_ticks_msec() - t0 < 20000:
			await _frames(5)
		var before := _state(w)
		var pc := Vector2i(w._want_key.x, w._want_key.y)
		w._unload_far(pc.x, pc.y, false)
		w._cull_range(pc.x, pc.y, false)
		w._refresh_far_lite(false)
		var after := _state(w)
		var r := w.render_distance + 3
		for p in w.chunks:
			if absi(p.x - pc.x) > r or absi(p.y - pc.y) > r:
				if not w._unload_busy.has(p):
					err = "chunk %s was left loaded beyond the keep square" % p
		for k in ["vis", "lite"]:
			for p in before[k]:
				if after[k].has(p) and after[k][p] != before[k][p]:
					err = "chunk %s: %s was %s after the band passes, %s after a full pass" % [p, k, before[k][p], after[k][p]]
					break
		if err == "" and before.regions != after.regions: err = "a full pass changed which chunks are batched"
		# a batched chunk is drawn by its region's mesh, with its own node hidden: it counts as drawn too
		var drawn: int = before.vis.keys().filter(func(p): return before.vis[p] or before.regions.has(p)).size()
		if err == "" and drawn < 100: err = "only %d chunks drawn: the walk checked too little" % drawn
		if err == "" and before.regions.is_empty(): err = "nothing was batched: the walk checked too little"
		print("  band walk: %d chunks, %d drawn (%d batched)" % [w.chunks.size(), drawn, before.regions.size()])
	if Game.state != Game.State.MENU:
		Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	Settings.values = saved
	Settings.save_settings()
	await _frames(2)
	return err
