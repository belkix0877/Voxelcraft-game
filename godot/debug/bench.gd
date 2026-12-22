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
			# everything after the first "=" (variants such as medium+shadows=off have more)
			var v := a.substr(a.find("=") + 1) if a.contains("=") else "low,medium,high"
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
		var m: Vector2i = main.world.meshed_around(p.position, main.world.render_distance - 1, true)
		var fj: int = main.far.pending_jobs() if main.far != null else 0
		if m.x >= m.y and main.world.pending_jobs() == 0 and fj == 0:
			break
		await _wait(5)
	await _wait(30)

## one full turn: [avg ms, p50, p95, draw calls, triangles]
func _turn(p: Node3D, pitch: float) -> Array:
	var times: Array[float] = []
	var dc := 0
	var tris := 0
	var prev := Time.get_ticks_usec()
	await _visible()
	for i in FRAMES:
		p.yaw = TAU * float(i) / FRAMES
		p.pitch = pitch
		await get_tree().process_frame
		if not DisplayServer.window_can_draw():
			# macOS skips drawing a hidden window: the frame measured nothing, so start the turn again
			await _visible()
			return await _turn(p, pitch)
		var t := Time.get_ticks_usec()
		times.append((t - prev) / 1000.0)
		prev = t
		dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var avg := 0.0
	for x in times:
		avg += x
	avg /= FRAMES
	times.sort()
	return [avg, times[FRAMES / 2], times[int(FRAMES * 0.95)], dc / FRAMES, tris / FRAMES]

## a setting's text from the command line, as the type its default has
static func bench_value(def: Variant, text: String) -> Variant:
	match typeof(def):
		TYPE_BOOL: return text in ["true", "on", "1", "yes"]
		TYPE_INT: return int(text)
		TYPE_FLOAT: return float(text)
	return text

## waits while the window is hidden or minimised (nothing is drawn then, so nothing could be measured)
func _visible() -> void:
	var told := false
	while not DisplayServer.window_can_draw():
		if not told:
			_line("  (window hidden: bringing it back on screen)")
			told = true
		# un-minimise and raise it
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_move_to_foreground()
		await _wait(30)
	if told:
		await _wait(30)

func _line(s: String) -> void:
	print(s)
	lines.append(s)
	# written as it goes, so a run that is stopped partway still leaves what it measured
	var f := FileAccess.open("user://bench.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")

func _run() -> void:
	var saved: Dictionary = Settings.values.duplicate(true)
	Settings.hold_saves = true
	_line("Voxelcraft %s bench · %s · %s · %s · window %s" % [ProjectSettings.get_setting("application/config/version"),
		OS.get_name(), RenderingServer.get_video_adapter_name(), Settings.current_api_name(), get_viewport().get_visible_rect().size])
	var info: Dictionary = Game.create_world("Benchmark", "4242", "creative", {})
	for pr in presets:
		# "medium+shadows=off+glow=false": a preset with some settings changed (stage 6b: what costs what)
		var parts := pr.split("+")
		if not Settings.PRESETS.has(parts[0]):
			_line("unknown preset %s" % pr)
			continue
		Settings.apply_preset(parts[0])
		for kv in parts.slice(1):
			var k := kv.get_slice("=", 0)
			if not Settings.DEFAULTS.has(k) or not kv.contains("="):
				_line("unknown setting %s" % kv)
				continue
			Settings.set_value(k, bench_value(Settings.DEFAULTS[k], kv.get_slice("=", 1)))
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
		_line("%-7s high up: %5.1f fps (avg %5.1f ms, p50 %5.1f, worst 5%% %5.1f, %d draws, %dk tris) · ground: %5.1f fps (avg %5.1f ms, p50 %5.1f, worst 5%% %5.1f, %d draws, %dk tris)" % [
			pr, 1000.0 / high[0], high[0], high[1], high[2], high[3], high[4] / 1000, 1000.0 / low[0], low[0], low[1], low[2], low[3], low[4] / 1000])
		Game.quit_to_menu()
		await _wait(10)
	Game.delete_world(info.id)
	# put the player's settings back exactly as they were
	for k in saved:
		Settings.values[k] = saved[k]
	Settings.hold_saves = false
	Settings.save_settings()
	var f := FileAccess.open("user://bench.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
	_line("bench written to %s" % ProjectSettings.globalize_path("user://bench.txt"))
	get_tree().quit()
