class_name Bench
extends Node
## Built-in benchmark (stage 6a): measures frame time per graphics preset on a fixed route, so the presets
## can be checked against their targets on real hardware. Run the game with
##     Highloam -- --bench=low,medium,high
## (on a Mac: Highloam.app/Contents/MacOS/Highloam -- --bench=low,medium). For each preset it opens a
## throwaway Creative world (seed 4242), flies up to y 98, travels about like a player would (so chunks are
## left behind), waits for the world to finish loading, then turns a full circle looking out from high up and
## another near the ground. Results go to stdout and to user://bench.txt. The player's own settings and worlds
## are left exactly as they were. A variant can change settings (medium+shadows=off) and, to find out what costs
## what, things that aren't settings (see KNOBS): medium+x_splits=1, medium+x_leafshadow=off.
## medium+creatures=zombie measures one kind of creature instead of the route: 20 of them walking on the spot in front
## of the camera on a bare floor in the sky, against the same view without them (villager, cow, thornback ...: any kind in mobs.json). V-Sync and the frame cap are off while measuring (capacity, not the cap).

const FRAMES := 180
const SETTLE_CAP_MS := 90000
## x_splits: 1, 2 or 4 shadow maps · x_shadowdist: how far shadows reach (blocks) · x_shadowsize: shadow map size ·
## x_filter: 0 hard .. 5 softest · x_casters: how many chunks out still cast (the rest only receive) ·
## x_ring: how many chunks out use the full, shadow-receiving shaders · x_scripts: off stops the game's own work
const KNOBS := ["x_splits", "x_shadowdist", "x_shadowsize", "x_filter", "x_casters", "x_ring", "x_scripts"]
var knobs := {}
const HERD := 20
## medium+compare=on: what each part of the picture costs the GPU. Same world, same views, one thing changed at a time
## and changed back, several rounds, so a computer that warms up or slows down doesn't favour any of them
const COMPARE := [
	["as it is", {}],
	["no clouds", {"clouds": false}],
	["a sky of one colour", {"x_sky": "plain"}],
	["the sky's reflection drawn once, not each frame", {"x_radiance": "once"}],
	["1.1.0's light", {"lighting": "classic"}],
	["textures crisp", {"texture_filter": "crisp"}],
	["textures balanced", {"texture_filter": "balanced"}],
	["1.1.0's light, crisp, no clouds", {"lighting": "classic", "texture_filter": "crisp", "clouds": false}],
	["no glow", {"glow": false}],
	["no shadows", {"shadows": "off"}],
	["a quarter of the pixels", {"render_scale": 0.5}],
]
const ROUNDS := 3
## medium+loading=on: how long land you've never seen takes to appear, and how smooth a fast flight over it is, as it was up
## to 1.2.0 (one job of land at a time on four cores) and with VoxelWorld.spread, turn about
const LOADS := [[0, false], [1, true], [0, true], [1, false]]      # [place, spread]: land left behind is forgotten
const FLIGHT := 8.0               # seconds
const FLY := 18.0                 # blocks a second, a sprint in Creative
var loading := false
const LOOKS := 60                 # frames a time: the same directions for each (compare=12: fewer, and one round)
var compare := 0
var herd := ""          # the kind of creature to measure, "" for the usual route

var main: Node
var presets: PackedStringArray
var lines: PackedStringArray = []
var _slowest := 0.0            # the lower of the last preset's two frame rates
var note: Label = null       # the speed test a player starts (B on the title screen of a playtest build) says how far it is
const SPEED_TEST := ["low", "medium", "high", "high+loading=on", "ultra", "realistic"]
const STRONG_FPS := 30.0        # a computer that runs Ultra slower than this skips Realistic in the player's speed test
const SPEED_FILE := PlaytestCapture.ROOT + "/speed_test.txt"

## playtest builds: the whole run with one key. It tells the player what it's doing, leaves the results beside the
## screenshots, shows them the folder, and closes the game
static func speed_test(m: Node, which := PackedStringArray(SPEED_TEST)) -> Bench:
	var b := Bench.new(m, which)
	var layer := CanvasLayer.new()
	layer.layer = 121
	b.note = Label.new()
	b.note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 28)
	b.note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	b.note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.note.add_theme_font_size_override("font_size", 20)
	b.note.add_theme_constant_override("outline_size", 6)
	b.note.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	b.note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.note.text = "Speed test: starting…"
	layer.add_child(b.note)
	b.add_child(layer)
	return b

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

func _apply_knobs() -> void:
	var sun: DirectionalLight3D = main.sun
	for k in knobs:
		var v := String(knobs[k])
		match k:
			"x_splits": sun.directional_shadow_mode = {"1": DirectionalLight3D.SHADOW_ORTHOGONAL, "2": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS}.get(v, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
			"x_shadowdist": sun.directional_shadow_max_distance = float(v)
			"x_shadowsize": RenderingServer.directional_shadow_atlas_set_size(int(v), true)
			"x_filter": RenderingServer.directional_soft_shadow_filter_set_quality(int(v))
			"x_ring": main.world.set_lite_beyond(int(v))
			"x_casters":
				var at := Vector2(main.player.position.x, main.player.position.z) / 16.0 - Vector2(0.5, 0.5)
				for p in main.world.chunks:
					var n = main.world.chunks[p].node
					if n != null:
						n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Vector2(p).distance_to(at) <= float(v) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## stops or restarts the game's own scripts (world, creatures, interface), so only drawing is left
func _scripts(on: bool) -> void:
	main.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED

## where a turn's time went, from Godot's own counters: each frame (drawing is in it), each physics step, and the
## CPU's share of drawing (GPU too where the driver tells: OpenGL on a Mac doesn't)
var parts := {}

## one full turn: [avg ms, p50, p95, draw calls, triangles]
func _turn(p: Node3D, pitch: float, still := false) -> Array:
	var times: Array[float] = []
	var dc := 0
	var tris := 0
	var prev := Time.get_ticks_usec()
	await _visible()
	_apply_knobs()
	if String(knobs.get("x_scripts", "on")) == "off":
		_scripts(false)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	parts = {"process": 0.0, "physics": 0.0, "draw cpu": 0.0, "draw gpu": 0.0}
	for i in FRAMES:
		p.yaw = 0.0 if still else TAU * float(i) / FRAMES
		p.pitch = pitch
		await get_tree().process_frame
		if not DisplayServer.window_can_draw():
			# macOS skips drawing a hidden window: the frame measured nothing, so start the turn again
			await _visible()
			return await _turn(p, pitch, still)
		var t := Time.get_ticks_usec()
		times.append((t - prev) / 1000.0)
		prev = t
		dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		parts["process"] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 / FRAMES
		parts["physics"] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0 / FRAMES
		parts["draw cpu"] += (RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()) / FRAMES
		parts["draw gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(vp) / FRAMES
	_scripts(true)
	var avg := 0.0
	for x in times:
		avg += x
	avg /= FRAMES
	times.sort()
	return [avg, times[FRAMES / 2], times[int(FRAMES * 0.95)], dc / FRAMES, tris / FRAMES]

## the parts line: where the last turn's time went
func _parts_line(what: String) -> void:
	_line("        %s, ms a frame: scripts and the rest %.1f · physics steps %.1f · drawing on the CPU %.1f · drawing on the GPU %s" % [
		what, maxf(0.0, parts["process"] - parts["draw cpu"]), parts["physics"], parts["draw cpu"], ("%.1f" % parts["draw gpu"]) if parts["draw gpu"] > 0.01 else "not told"])

## where the herd stands, seen from `eye` looking along -z: rows of five, wider and further off for bigger creatures
static func herd_spots(eye: Vector3, width: float, height: float) -> Array[Vector3]:
	var gap := maxf(1.5, width * 1.6)
	var near := maxf(4.0, height * 2.2)
	var out: Array[Vector3] = []
	for i in HERD:
		out.append(eye + Vector3((float(i % 5) - 2.0) * gap, 0.0, -near - float(i / 5) * gap))
	return out

## changes one line of COMPARE, or puts it back
func _change(what: Dictionary, back: Dictionary) -> void:
	for k in what:
		match k:
			"x_sky":
				main.env.environment.background_mode = Environment.BG_SKY if back.has(k) else Environment.BG_COLOR
			"x_radiance":
				main.env.environment.sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC if back.has(k) else Sky.PROCESS_MODE_QUALITY
			_:
				Settings.set_value(k, back.get(k, what[k]))

func _compare(p: Node3D, pitch: float, where: String) -> void:
	await _visible()
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var ms: Array[PackedFloat32Array] = []
	for i in COMPARE.size():
		ms.append(PackedFloat32Array())
	for r in (ROUNDS if compare >= LOOKS else 1):
		for i in COMPARE.size():
			var what: Dictionary = COMPARE[i][1]
			var was := {}
			for k in what:
				was[k] = "" if String(k).begins_with("x_") else Settings.get_value(k)
			_change(what, {})
			await _wait(mini(20, compare))
			for f in compare:
				p.yaw = TAU * float(f) / compare
				p.pitch = pitch
				await get_tree().process_frame
				if f >= 4:           # (the GPU's answer comes a few frames late)
					ms[i].append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			_change(what, was)
	var base := _middle(ms[0])
	_line("%s, GPU ms a frame:" % where)
	for i in COMPARE.size():
		var m := _middle(ms[i])
		_line("  %6.2f  %+6.2f  %s" % [m, m - base, COMPARE[i][0]])

## the mean of the middle half, so a hiccup doesn't count
static func _middle(v: PackedFloat32Array) -> float:
	var a := v.duplicate()
	a.sort()
	var n := a.size() / 4
	var sum := 0.0
	for i in range(n, a.size() - n):
		sum += a[i]
	return sum / maxi(1, a.size() - 2 * n)

func _loading(p: Node3D) -> void:
	var w: VoxelWorld = main.world
	var got := {false: [], true: []}
	p.pitch = -0.25
	p.yaw = -PI / 2.0
	for i in LOADS.size():
		var place: int = LOADS[i][0]
		w.spread = LOADS[i][1]
		# a jump to new land (the same two places for everybody)
		p.position = Vector3(4000.0 + 3000.0 * place, 98.0, 0.0)
		var t0 := Time.get_ticks_usec()
		await _wait(2)
		var seconds := 0.0
		while seconds < 90.0:
			var m := w.meshed_around(p.position, w.render_distance - 1, true)
			seconds = (Time.get_ticks_usec() - t0) / 1000000.0
			if m.x >= m.y: break
			await get_tree().process_frame
		await _settle(p)
		# and a flight, straight on
		var times: Array[float] = []
		t0 = Time.get_ticks_usec()
		var prev := t0
		var from := p.position.x
		while prev - t0 < FLIGHT * 1000000.0:
			await get_tree().process_frame
			var t := Time.get_ticks_usec()
			times.append((t - prev) / 1000.0)
			prev = t
			p.position.x = from + (t - t0) / 1000000.0 * FLY
		var m := w.meshed_around(p.position, w.render_distance - 1, true)
		times.sort()
		var sum := 0.0
		for x in times: sum += x
		got[LOADS[i][1]].append([place + 1, seconds, sum / times.size(), times[int(times.size() * 0.99)], times[-1], 100.0 * m.x / m.y])
	w.spread = true
	_line("loading land at render distance %d, %d threads:" % [w.render_distance, OS.get_processor_count()])
	for on: bool in got:
		for g: Array in got[on]:
			_line("  %s, place %d: all there after %5.1f s · flying: avg %5.1f ms, worst 1%% %5.1f, worst %5.1f, %3.0f%% of the view there" % (["several jobs" if on else "as in 1.2.0 "] + g))

## one kind of creature: the bare floor first, then with the herd. Their thinking is off (it isn't what a new model
## changes), so they walk on the spot and every run draws the same picture: models, animation, light and shadows
func _creatures(p: Node3D, pr: String) -> void:
	var eye := Vector3(floorf(p.position.x) + 0.5, 121.0, floorf(p.position.z) + 0.5)
	var floor_id: int = main.world.get_block(floori(eye.x), 1, floori(eye.z))
	var def: Dictionary = MobManager.defs()[herd]
	var spots := herd_spots(eye, float(def.w), float(def.h))
	var back := ceili(eye.z - spots[-1].z) + 3
	for x in range(-10, 11):
		for z in range(-back, 3):
			main.world.set_block(floori(eye.x) + x, 120, floori(eye.z) + z, floor_id)
	p.position = eye + Vector3(0, maxf(0.6, float(def.h) * 0.5), 0)
	await _settle(p)
	var bare := await _turn(p, -0.12, true)
	var mm: MobManager = main.mobs
	mm.set_physics_process(false)
	for at in spots:
		var m := mm.spawn(herd, at)
		if m == null:
			continue
		m.yaw = 0.0
		m.on_ground = true
		m.hspeed = m.speed
	await _wait(30)
	var full := await _turn(p, -0.12, true)
	_line("%-7s %d x %s: %5.1f fps (avg %5.2f ms, worst 5%% %5.2f, %d draws, %dk tris) · without them: %5.1f fps (avg %5.2f ms, %d draws, %dk tris) · they cost %.2f ms" % [
		pr, mm.mobs.size(), herd, 1000.0 / full[0], full[0], full[2], full[3], full[4] / 1000, 1000.0 / bare[0], bare[0], bare[3], bare[4] / 1000, full[0] - bare[0]])
	_parts_line("with them")
	mm.clear()
	mm.set_physics_process(true)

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
	_line("Highloam %s bench · %s · %s · %s · window %s" % [ProjectSettings.get_setting("application/config/version"),
		OS.get_name(), RenderingServer.get_video_adapter_name(), Settings.current_api_name(), get_viewport().get_visible_rect().size])
	var info: Dictionary = Game.create_world("Benchmark", "4242", "creative", {})
	for pr in presets:
		# "medium+shadows=off+glow=false": a preset with some settings changed (stage 6b: what costs what)
		if note != null:
			note.text = "Speed test: %s (%d of %d). Please leave the mouse and keyboard alone." % ["Loading land" if pr.contains("loading") else pr.capitalize(), presets.find(pr) + 1, presets.size()]
		if note != null and pr == "realistic" and (Settings.opengl_srgb or _slowest < STRONG_FPS):
			_line("realistic left out: %s" % ("it needs Metal, Vulkan or DirectX 12" if Settings.opengl_srgb else "Ultra is slow enough here"))
			continue
		var bits := pr.split("+")
		if not Settings.PRESETS.has(bits[0]):
			_line("unknown preset %s" % pr)
			continue
		Settings.apply_preset(bits[0])
		knobs = {}
		herd = ""
		compare = 0
		loading = false
		for kv in bits.slice(1):
			var k := kv.get_slice("=", 0)
			if KNOBS.has(k) and kv.contains("="):
				knobs[k] = kv.get_slice("=", 1)
				continue
			if k == "compare":
				compare = int(kv.get_slice("=", 1)) if int(kv.get_slice("=", 1)) > 0 else LOOKS
				continue
			if k == "loading":
				loading = true
				continue
			if k == "creatures" and MobManager.has_type(kv.get_slice("=", 1)):
				herd = kv.get_slice("=", 1)
				continue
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
		if herd != "":
			await _creatures(p, pr)
			Game.quit_to_menu()
			await _wait(10)
			continue
		if loading:
			await _loading(p)
			Game.quit_to_menu()
			await _wait(10)
			continue
		# travel about, as a player does, so chunks are left behind
		p.position.x += 100.0
		await _settle(p)
		p.position.z += 60.0
		await _settle(p)
		if compare > 0:
			await _compare(p, -0.45, "high up")
			p.position.y = float(main.world.gen.surface_height(floori(p.position.x), floori(p.position.z))) + 3.0
			await _settle(p)
			await _compare(p, -0.05, "ground")
			Game.quit_to_menu()
			await _wait(10)
			continue
		var high := await _turn(p, -0.45)
		p.position.y = float(main.world.gen.surface_height(floori(p.position.x), floori(p.position.z))) + 3.0
		await _settle(p)
		var low := await _turn(p, -0.05)
		_line("%-7s high up: %5.1f fps (avg %5.1f ms, p50 %5.1f, worst 5%% %5.1f, %d draws, %dk tris) · ground: %5.1f fps (avg %5.1f ms, p50 %5.1f, worst 5%% %5.1f, %d draws, %dk tris)" % [
			pr, 1000.0 / high[0], high[0], high[1], high[2], high[3], high[4] / 1000, 1000.0 / low[0], low[0], low[1], low[2], low[3], low[4] / 1000])
		_parts_line("ground")
		_slowest = minf(1000.0 / high[0], 1000.0 / low[0])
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
	if note != null:
		DirAccess.make_dir_recursive_absolute(PlaytestCapture.ROOT)
		DirAccess.copy_absolute("user://bench.txt", SPEED_FILE)
		if DisplayServer.get_name() != "headless":
			OS.shell_show_in_file_manager(ProjectSettings.globalize_path(SPEED_FILE), false)
	get_tree().quit()
