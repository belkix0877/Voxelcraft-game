extends SceneTree
## 7e "before" numbers (Mike): the cost of 20 mobs at 10, 30 and 60 blocks in front of the camera, seed 4242,
## Medium preset, at night (zombies don't burn). Per case: draw calls, primitives, and the Perf breakdown
## ("mobs ai", "mobs anim", whole frame). Not part of the suite (no test_ prefix). Headless reports 0 draw
## calls, so run it under xvfb with OpenGL:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver opengl3 \
##   --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/measure_mobs.gd
## Software rendering in the cloud: counts and CPU ms are comparable run to run, GPU time is not.

var main
var mob_script

## keeps the clock at midnight: the moving sun/moon changes what the shadow cascades cover (Mike's control
## run drifted +22k primitives and +9 draw calls with no mobs at all over one run)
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

func _sample(label: String) -> void:
	await _frames(60)
	var perf = load("res://autoload/perf.gd")
	var dc := 0.0
	var prim := 0.0
	var frame := 0.0
	var ai := 0.0
	var anim := 0.0
	var n := 120
	mob_script.tick_prof_us.clear()
	mob_script.tick_prof_n = 0
	var last := Time.get_ticks_usec()
	for i in n:
		_pin()
		await process_frame
		var now := Time.get_ticks_usec()
		frame += (now - last) / 1000.0
		last = now
		dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prim += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		ai += float(perf.ms.get("mobs ai", 0.0))
		anim += float(perf.ms.get("mobs anim", 0.0))
	if OS.get_environment("MOB_PROF") != "":
		var tot := 0
		for k in mob_script.tick_prof_us: tot += int(mob_script.tick_prof_us[k])
		var parts := []
		for k in mob_script.tick_prof_us:
			parts.append("%s %.0f%%" % [k, 100.0 * mob_script.tick_prof_us[k] / maxf(1.0, tot)])
		print("PROF %-26s %.3f ms per mob tick over %d ticks: %s" % [label, tot / 1000.0 / maxf(1.0, mob_script.tick_prof_n), mob_script.tick_prof_n, ", ".join(parts)])
	print("MOBS t=%.3f %-26s draw calls %6.1f  primitives %8.0f  frame %6.1f ms  mobs ai %5.2f ms  mobs anim %5.2f ms  alive %d" % [main.time_of_day, label, dc / n, prim / n, frame / n, ai / n, anim / n, main.mobs.mobs.size()])

func _initialize() -> void:
	await _frames(2)
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.apply_preset("medium")
	mob_script = load("res://entities/mob.gd")
	mob_script.tick_prof = OS.get_environment("MOB_PROF") != ""
	if OS.get_environment("SHADOWS") != "":
		settings.values["shadows"] = OS.get_environment("SHADOWS")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	var info = game.create_world("mob measure", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await _frames(1)
	var p = main.player
	var w = main.world
	var mm = main.mobs
	mm.spawning = false
	mm.clear()
	p.flying = true
	main.time_of_day = 0.0          # midnight: zombies don't burn
	game.time_of_day = 0.0
	var x := floori(p.position.x)
	var z := floori(p.position.z)
	var top: int = w.gen.surface_height(x, z)
	p.spawn_at(Vector3(x + 0.5, top + 3, z + 0.5))
	p.yaw = 0.0                      # looking along -z
	p.pitch = -0.12
	await _settle(w)
	await _sample("no mobs")
	for type in ["pig", "zombie"]:
		for d in [10, 30, 60]:
			mm.clear()
			await _frames(5)
			for i in 20:
				# a loose crowd centred d blocks ahead, 4 wide and 5 deep, on the ground
				var mx: int = x + (i % 4) * 2 - 3
				var mz: int = z - d - (i / 4) * 2
				mm.spawn(type, Vector3(mx + 0.5, w.gen.surface_height(mx, mz) + 1, mz + 0.5))
			await _sample("20 %s at %d blocks" % [type, d])
	mm.clear()
	await _frames(5)
	await _sample("no mobs again (control)")
	game.quit_to_menu()
	await _frames(10)
	game.delete_world(info.id)
	quit()
