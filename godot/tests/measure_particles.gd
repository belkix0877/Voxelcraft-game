extends SceneTree
## 7e particles (Mike): CPU per frame and draw calls for block chips (entities/chips.gd, one MeshInstance per
## chip) and creature effects (MobFx, one MultiMesh) under heavy mining (a block broken every 0.25 s game time,
## 14 chips each), a gunfight (a shot every 0.15 s: casing + 2 smoke puffs; a death poof + sparks every second)
## and both. Seed 4242, Medium, midnight pinned. Not part of the suite. Run under xvfb with OpenGL, like
## tests/measure_mobs.gd (headless reports 0 draw calls).

var main

func _pin() -> void:
	if main != null:
		main.time_of_day = 0.0
		root.get_node("Game").time_of_day = 0.0

func _frames(n: int) -> void:
	for i in n:
		_pin()
		await process_frame

func _settle(w) -> void:
	var quiet := 0
	var t0 := Time.get_ticks_msec()
	while quiet < 20 and Time.get_ticks_msec() - t0 < 180000:
		await process_frame
		var busy: bool = w.pending_jobs() > 0 or not w._region_dirty.is_empty() or not w._region_jobs.is_empty()
		if not busy:
			for p in w.chunks:
				var c = w.chunks[p]
				if w.in_view(p.x, p.y) and (c.meshing or c.dirty or c.node == null):
					busy = true
					break
		quiet = 0 if busy else quiet + 1

## runs a case for `n` frames; mining/fight emit at game-time rates
func _case(label: String, mining: bool, fight: bool, n := 150) -> void:
	var fx = main.mobs.fx
	var chips = main.chips
	var perf = load("res://autoload/perf.gd")
	var p = main.player
	var at: Vector3 = p.eye_position() + p.look_dir() * 3.0
	var tile: int = Blocks.face_tile(Blocks.STONE, 2, 0)
	fx.set_process(false)              # timed by hand below (MobFx has no Perf label)
	var t_mine := 0.0
	var t_shot := 0.0
	var t_kill := 0.0
	var dc := 0.0
	var chips_ms := 0.0
	var fx_ms := 0.0
	var max_chips := 0
	var max_fx := 0
	var warm := 40
	for f in n + warm:
		_pin()
		await process_frame
		var dt: float = main.get_process_delta_time()
		if mining:
			t_mine += dt
			while t_mine >= 0.25:
				t_mine -= 0.25
				chips.burst(at + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), tile, 14)
		if fight:
			t_shot += dt
			while t_shot >= 0.15:
				t_shot -= 0.15
				fx.casing(at, Vector3.RIGHT)
				fx.muzzle_smoke(at, -Vector3.FORWARD)
			t_kill += dt
			while t_kill >= 1.0:
				t_kill -= 1.0
				fx.poof(at + Vector3(0, 0, -6), Vector3(0.4, 0.5, 0.4), Color(0.85, 0.85, 0.85), 1.0)
				fx.sparks(at + Vector3(0, 0, -6))
		var t0 := Time.get_ticks_usec()
		fx._process(dt)
		var fx_t := (Time.get_ticks_usec() - t0) / 1000.0
		if f >= warm:
			fx_ms += fx_t
			chips_ms += float(perf._frame.get("chips", perf.ms.get("chips", 0.0)))
			dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			max_chips = maxi(max_chips, chips.chips.size())
			max_fx = maxi(max_fx, fx._n)
	fx.set_process(true)
	print("PART %-22s draw calls %6.1f  chips %.3f ms/frame (max %d alive)  mob fx %.3f ms/frame (max %d alive)" % [label, dc / n, chips_ms / n, max_chips, fx_ms / n, max_fx])
	chips.clear()
	fx.clear()
	await _frames(20)

func _initialize() -> void:
	await _frames(2)
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.apply_preset("medium")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	var info = game.create_world("particle measure", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await _frames(1)
	var p = main.player
	var w = main.world
	main.mobs.spawning = false
	main.mobs.clear()
	p.flying = true
	var x := floori(p.position.x)
	var z := floori(p.position.z)
	p.spawn_at(Vector3(x + 0.5, w.gen.surface_height(x, z) + 1, z + 0.5))
	p.yaw = 0.0
	p.pitch = -0.3
	await _settle(w)
	await _frames(30)
	await _case("idle", false, false)
	await _case("heavy mining", true, false)
	await _case("gunfight", false, true)
	await _case("mining + gunfight", true, true)
	await _case("idle again (control)", false, false)
	game.quit_to_menu()
	await _frames(10)
	game.delete_world(info.id)
	quit()
