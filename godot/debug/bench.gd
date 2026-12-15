class_name Bench
extends Node
## Built-in benchmark (stage 6a): measures frame time per graphics preset on a fixed route, so the presets
## can be checked against their targets on real hardware. Run the game with
##     Voxelcraft -- --bench=low,medium,high
## (on a Mac: Voxelcraft.app/Contents/MacOS/Voxelcraft -- --bench=low,medium). For each preset it opens a
## throwaway Creative world (seed 4242), flies up to y 98, travels about like a player would (so chunks are
## left behind), waits for the world to finish loading, then turns a full circle looking out from high up and
## another near the ground. Results go to stdout and to user://bench.txt. The player's own settings and worlds
## are left exactly as they were. V-Sync and the frame cap are off while measuring (capacity, not the cap).

const FRAMES := 180
const SETTLE_CAP_MS := 90000

var main: Node
var presets: PackedStringArray
var lines: PackedStringArray = []

static func requested() -> PackedStringArray:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bench"):
			var v := a.get_slice("=", 1) if a.contains("=") else "low,medium,high"
			return v.split(",", false)
	return PackedStringArray()

func _init(m: Node, which: PackedStringArray) -> void:
	main = m
	presets = which

func _ready() -> void:
	_run.call_deferred()

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _settle(p: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	await _wait(20)
	while Time.get_ticks_msec() - t0 < SETTLE_CAP_MS:
		var m: Vector2i = main.world.meshed_around(p.position, main.world.render_distance - 1)
		var fj: int = main.far.pending_jobs() if main.far != null else 0
		if m.x >= m.y and main.world.pending_jobs() == 0 and fj == 0:
			break
		await _wait(5)
	await _wait(30)

## one full turn: [avg ms, p50, p95, draw calls]
func _turn(p: Node3D, pitch: float) -> Array:
	var times: Array[float] = []
	var dc := 0
	var prev := Time.get_ticks_usec()
	for i in FRAMES:
		p.yaw = TAU * float(i) / FRAMES
		p.pitch = pitch
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		times.append((t - prev) / 1000.0)
		prev = t
		dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var avg := 0.0
	for x in times:
		avg += x
	avg /= FRAMES
	times.sort()
	return [avg, times[FRAMES / 2], times[int(FRAMES * 0.95)], dc / FRAMES]

func _line(s: String) -> void:
	print(s)
	lines.append(s)

func _run() -> void:
	var saved: Dictionary = Settings.values.duplicate(true)
	_line("Voxelcraft %s bench · %s · %s · %s · window %s" % [ProjectSettings.get_setting("application/config/version"),
		OS.get_name(), RenderingServer.get_video_adapter_name(), Settings.current_api_name(), get_viewport().get_visible_rect().size])
	var info: Dictionary = Game.create_world("Benchmark", "4242", "creative", {})
	for pr in presets:
		if not Settings.PRESETS.has(pr):
			_line("unknown preset %s" % pr)
			continue
		Settings.apply_preset(pr)
		Settings.set_value("vsync", false)
		Settings.set_value("fps_cap", 0)
		Settings.set_value("dynamic_resolution", false)
		Settings.set_value("controls_hint", false)
		Game.play_world(info)
		while Game.state != Game.State.PLAYING:
			await get_tree().process_frame
		main.mobs.clear()
		main.mobs.spawning = false
		Game.time_of_day = 0.42
		main.time_of_day = 0.42
		var p: Node3D = main.player
		p.flying = true
		p.position.y = 98.0
		await _settle(p)
		# travel about, as a player does, so chunks are left behind
		p.position.x += 100.0
		await _settle(p)
		p.position.z += 60.0
		await _settle(p)
		var high := await _turn(p, -0.45)
		p.position.y = float(main.world.gen.surface_height(floori(p.position.x), floori(p.position.z))) + 3.0
		await _settle(p)
		var low := await _turn(p, -0.05)
		_line("%-7s high up: %5.1f fps (avg %5.1f ms, p50 %5.1f, worst 5%% %5.1f, %d draws) · ground: %5.1f fps (avg %5.1f ms, p50 %5.1f, worst 5%% %5.1f, %d draws)" % [
			pr, 1000.0 / high[0], high[0], high[1], high[2], high[3], 1000.0 / low[0], low[0], low[1], low[2], low[3]])
		Game.quit_to_menu()
		await _wait(10)
	Game.delete_world(info.id)
	# put the player's settings back exactly as they were
	for k in saved:
		Settings.values[k] = saved[k]
	Settings.save_settings()
	var f := FileAccess.open("user://bench.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
	_line("bench written to %s" % ProjectSettings.globalize_path("user://bench.txt"))
	get_tree().quit()
