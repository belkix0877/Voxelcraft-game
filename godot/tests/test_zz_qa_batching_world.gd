extends RefCounted
## QA, far-chunk batching (7d, batch_far on) in a running world at render distance 8, seed 4242:
## once streaming settles, every chunk in view is drawn exactly once, by its own mesh or by its region
## (no holes, nothing doubled); a block placed far out shows up in its region's mesh while the chunk's own
## node stays hidden; and the same holds after walking across region borders (every 64 blocks).
## Prints the slowest frame while crossing borders (headless, so main-thread CPU only, no GPU).

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

## waits until no worker job, region rebuild or in-view chunk mesh is pending; false on timeout
func _settle(w: VoxelWorld, max_ms := 60000) -> bool:
	var t0 := Time.get_ticks_msec()
	var quiet := 0
	while Time.get_ticks_msec() - t0 < max_ms:
		await tree.process_frame
		var busy := w.pending_jobs() > 0 or not w._region_dirty.is_empty() or not w._region_jobs.is_empty()
		if not busy:
			for p in w.chunks:
				var c: Chunk = w.chunks[p]
				if w.in_view(p.x, p.y) and (c.meshing or c.dirty or c.node == null):
					busy = true
					break
		quiet = 0 if busy else quiet + 1
		if quiet >= 10:
			return true
	return false

## "" if every in-view chunk is drawn exactly once, else what's wrong (first few)
func _check_drawn_once(w: VoxelWorld) -> String:
	var errs: Array = []
	var own := 0
	var batched := 0
	for p in w.chunks:
		var c: Chunk = w.chunks[p]
		if c.node == null:
			continue
		var self_drawn: bool = c.node.visible and (c.node as MeshInstance3D).mesh != null
		var rk = w._region_of.get(p)
		var in_region: bool = rk != null and w._regions.has(rk) and (w._regions[rk] as MeshInstance3D).visible
		if not w.in_view(p.x, p.y):
			if self_drawn: errs.append("chunk %s drawn outside the render distance" % p)
			continue
		if self_drawn and in_region: errs.append("chunk %s doubled (own mesh and region %s)" % [p, rk])
		elif not self_drawn and not in_region: errs.append("chunk %s not drawn (hole)" % p)
		elif not w.chunk_drawn(c): errs.append("chunk %s drawn but chunk_drawn() says no (far terrain would cover it)" % p)
		if self_drawn: own += 1
		if in_region: batched += 1
	if batched == 0: errs.append("nothing was batched (%d chunks on their own)" % own)
	return "" if errs.is_empty() else "%d problem(s): %s" % [errs.size(), ", ".join(errs.slice(0, 4))]

## vertex count of each surface (layer). Per layer, not a total: an edit can move vertices from one layer
## to another (a pillar where a flower stood: +24 solid, -24 cut-out) and leave the total unchanged.
func _region_verts(w: VoxelWorld, rk: Vector2i) -> Array:
	var mi: MeshInstance3D = w._regions.get(rk)
	if mi == null or mi.mesh == null:
		return []
	var n := []
	for s in mi.mesh.get_surface_count():
		n.append((mi.mesh as ArrayMesh).surface_get_array_len(s))
	return n

func test_batching_in_a_running_world() -> String:
	var saved: Dictionary = Settings.values.duplicate(true)
	Settings.values["render_distance"] = 8
	Settings.values["batch_far"] = true
	Settings.values["shadows"] = "low"
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA batching test", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		err = await _run(main)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	Settings.values = saved
	await _frames(2)
	return err

func _run(main: Node) -> String:
	var w: VoxelWorld = main.world
	var p: Player = main.player
	if not w.batch_far: return "batch_far is off in the game"
	p.flying = true
	if not await _settle(w): return "streaming never settled at the start"
	var e := _check_drawn_once(w)
	if e != "": return "at the start: " + e

	# a block placed far out, in a batched chunk: its region rebuilds with it, the chunk stays hidden
	var target := Vector2i.ZERO
	var best := -1
	for q in w._region_of:
		var d: int = w._d2(q)
		if d > best:
			best = d
			target = q
	var rk: Vector2i = w._region_of[target]
	var before := _region_verts(w, rk)
	var x := target.x * Blocks.CS + 8
	var z := target.y * Blocks.CS + 8
	var y := w.gen.surface_height(x, z) + 1
	for i in 6:
		w.set_block(x, y + i, z, Blocks.STONE)
	if not await _settle(w): return "never settled after the edit"
	var after := _region_verts(w, rk)
	var c: Chunk = w.chunks[target]
	if after == before: return "region %s didn't rebuild after a pillar went up in chunk %s (vertices per layer %s)" % [rk, target, after]
	if c.node.visible: return "the edited batched chunk %s draws itself as well as its region" % target
	if not w.chunk_drawn(c): return "the edited batched chunk %s isn't counted as drawn" % target
	e = _check_drawn_once(w)
	if e != "": return "after the edit: " + e

	# cross region borders: 3 steps of 48 blocks east, checking after each
	var worst := 0.0
	for step in 3:
		p.spawn_at(p.position + Vector3(48, 0, 0))
		var t := Time.get_ticks_msec()
		var last := Time.get_ticks_usec()
		while Time.get_ticks_msec() - t < 1500:
			await tree.process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
		if not await _settle(w): return "never settled after step %d" % (step + 1)
		e = _check_drawn_once(w)
		if e != "": return "after walking %d blocks: %s" % [48 * (step + 1), e]
	print("  QA batching: slowest frame while crossing region borders %.1f ms (headless CPU only)" % worst)
	return ""
