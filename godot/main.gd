extends Node
## Root of the game: owns the UI, and while a world is open, the world, the player and the sky.
## Flow: title menus → "play_world" → LOADING (until the area around the spawn is meshed) → PLAYING.

const DAY_LENGTH := 1200.0          # seconds for a full day
const LOAD_RADIUS := 2              # chunks around the spawn that must be visible before play starts

var ui: UIRoot
var world: VoxelWorld
var player: Player
var interaction: Interaction
var env: WorldEnvironment
var sun: DirectionalLight3D
var time_of_day := 0.3              # 0..1, 0.25 sunrise-ish, 0.5 noon... (0 = midnight)
var day := 1
var debug_on := false
var hud_hidden := false
var _debug_t := 0.0

func _ready() -> void:
	ui = UIRoot.new()
	add_child(ui)
	Events.on("play_world", func(d): _start_world(d.info))
	Events.on("quit_to_menu", func(_d): _close_world())
	Events.on("setting_changed", func(d): _apply_setting(d.key))
	_apply_all_settings()

# ── world lifecycle ──
func _start_world(info: Dictionary) -> void:
	_close_world()
	Game.set_state(Game.State.LOADING)
	Events.emit_event("loading_progress", {"done": 0, "total": 1, "text": "Generating terrain…"})
	_build_sky()
	world = VoxelWorld.new(int(info.seed))
	world.render_distance = int(Settings.get_value("render_distance"))
	world.mesh_opts = {"smooth": Settings.get_value("smooth_lighting"), "ao": true, "fancy": Settings.get_value("fancy_leaves")}
	add_child(world)
	world.set_brightness(float(Settings.get_value("brightness")))
	player = Player.new()
	player.world = world
	player.creative = info.get("mode", "survival") == "creative"
	add_child(player)
	var spawn: Vector3 = info.get("spawn", null) if info.get("spawn", null) is Vector3 else world.gen.find_spawn()
	player.spawn_at(spawn)
	interaction = Interaction.new()
	add_child(interaction)
	interaction.setup(player, world, player.creative)
	time_of_day = float(info.get("time", 0.3))
	day = int(info.get("day", 1))
	# stream with a big budget until the spawn area is ready
	var my_world := world
	var t0 := Time.get_ticks_msec()
	while true:
		world.update(player.position, 30.0)
		var m := world.meshed_around(player.position, LOAD_RADIUS)
		Events.emit_event("loading_progress", {"done": m.x, "total": m.y, "text": "Building the world… %d of %d" % [m.x, m.y]})
		if m.x >= m.y or Time.get_ticks_msec() - t0 > 60000:
			break
		await get_tree().process_frame
		if world != my_world or world == null:
			return  # the world was closed while loading
	# stand on the ground, not in it
	while world.is_solid(floori(player.position.x), floori(player.position.y), floori(player.position.z)) or world.is_solid(floori(player.position.x), floori(player.position.y + 1), floori(player.position.z)):
		player.position.y += 1.0
	Game.set_state(Game.State.PLAYING)
	Events.emit_event("hud_info", {"world": info.get("name", ""), "day": day})
	Events.emit_event("toast", {"text": "Creative mode" if player.creative else "Survival"})

func _close_world() -> void:
	if world == null:
		return
	_save_world_info()
	world.shutdown()
	for n in [interaction, player, world, env, sun]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	world = null; player = null; interaction = null; env = null; sun = null
	if Game.state != Game.State.MENU:
		Game.set_state(Game.State.MENU)

func _save_world_info() -> void:
	if Game.world_info.is_empty() or player == null:
		return
	var info := Game.world_info
	info.time = time_of_day
	info.day = day
	Game.save_info(info)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_world_info()

# ── sky, sun, fog ──
func _build_sky() -> void:
	env = WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.32, 0.55, 0.92)
	mat.sky_horizon_color = Color(0.68, 0.80, 0.95)
	mat.ground_horizon_color = Color(0.68, 0.80, 0.95)
	mat.ground_bottom_color = Color(0.68, 0.80, 0.95)
	mat.sun_angle_max = 8.0
	mat.sun_curve = 0.12
	sky.sky_material = mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.fog_enabled = true
	# distance fog: clear up close (caves, rooms), fading into the sky at the edge of the loaded world
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_depth_curve = 1.6
	e.fog_light_color = Color(0.68, 0.80, 0.95)
	e.fog_density = 1.0
	e.fog_sky_affect = 0.6
	e.fog_aerial_perspective = 0.4
	env.environment = e
	add_child(env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_blur = 1.5
	add_child(sun)
	_apply_all_settings()

func _process(dt: float) -> void:
	if world == null:
		return
	if Game.simulating():
		time_of_day += dt / DAY_LENGTH
		if time_of_day >= 1.0:
			time_of_day -= 1.0
			day += 1
	if player != null:
		world.update(player.position)
	_update_sky()
	_debug_t -= dt
	if _debug_t <= 0.0 and player != null:
		_debug_t = 0.25
		_update_hud_text()

func _update_sky() -> void:
	if sun == null:
		return
	var ang := (time_of_day - 0.25) * TAU     # 0.25 sunrise, 0.5 noon, 0.75 sunset
	var h := sin(ang)
	var day_k := smoothstep(-0.08, 0.25, h)
	var dusk: float = clamp(1.0 - abs(h) / 0.3, 0.0, 1.0)
	# one light: the sun by day, the moon by night
	var dir := Vector3(cos(ang), sin(ang), 0.25).normalized()
	if h < 0.0: dir = -dir
	sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if abs(dir.y) < 0.99 else Vector3.FORWARD)
	var sun_col := Color(1.0, lerp(0.62, 0.96, smoothstep(0.0, 0.35, h)), lerp(0.4, 0.9, smoothstep(0.0, 0.35, h)))
	sun.light_color = sun_col if h >= 0.0 else Color(0.55, 0.65, 0.95)
	sun.light_energy = (0.9 * smoothstep(-0.03, 0.1, h)) if h >= 0.0 else 0.08 * smoothstep(-0.03, 0.12, -h)
	var e := env.environment
	var mat := e.sky.sky_material as ProceduralSkyMaterial
	var top := Color(0.012, 0.02, 0.06).lerp(Color(0.32, 0.55, 0.92), day_k)
	var hor := Color(0.04, 0.06, 0.13).lerp(Color(0.68, 0.80, 0.95), day_k).lerp(Color(1.0, 0.55, 0.3), dusk * 0.5)
	mat.sky_top_color = top
	mat.sky_horizon_color = hor
	# below the horizon the sky matches the horizon, so the far edge of the world fades into it
	mat.ground_horizon_color = hor
	mat.ground_bottom_color = hor
	e.ambient_light_energy = lerp(0.15, 0.8, day_k)
	e.fog_light_color = hor
	# terrain's own ambient light (it ignores the engine's): bright blue-white by day, dim blue at night
	var amb := Color(0.03, 0.04, 0.075).lerp(Color(0.33, 0.37, 0.45), day_k).lerp(Color(0.42, 0.33, 0.3), dusk * 0.3)
	world.set_ambient(amb)
	# underwater: thick blue fog close by
	var far := float(world.render_distance * Blocks.CS)
	if player != null and player.head_in_water:
		e.fog_light_color = Color(0.08, 0.22, 0.45)
		e.fog_depth_begin = 0.0
		e.fog_depth_end = 18.0
		e.fog_density = 1.0
	else:
		e.fog_depth_begin = far * 0.5
		e.fog_depth_end = far * 0.95
		e.fog_density = 1.0 if Settings.get_value("fog") else 0.0

# ── settings ──
func _apply_all_settings() -> void:
	for k in ["render_distance", "shadows", "ssao", "glow", "render_scale", "vsync", "fps_cap", "brightness"]:
		_apply_setting(k)

func _apply_setting(key: String) -> void:
	var v = Settings.get_value(key)
	match key:
		"render_distance":
			if world: world.render_distance = int(v)
		"sim_distance":
			pass
		"shadows":
			if sun:
				sun.shadow_enabled = v != "off"
				sun.directional_shadow_max_distance = {"low": 48.0, "high": 96.0, "ultra": 160.0}.get(v, 64.0)
				RenderingServer.directional_shadow_atlas_set_size({"low": 2048, "high": 4096, "ultra": 8192}.get(v, 2048), true)
		"ssao":
			if env: env.environment.ssao_enabled = bool(v)
		"glow":
			if env:
				env.environment.glow_enabled = bool(v)
				env.environment.glow_intensity = 0.4
				env.environment.glow_bloom = 0.05
		"render_scale":
			get_viewport().scaling_3d_scale = float(v)
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v else DisplayServer.VSYNC_DISABLED)
		"fps_cap":
			Engine.max_fps = int(v)
		"brightness":
			if world: world.set_brightness(float(v))
		"smooth_lighting", "fancy_leaves":
			if world:
				world.mesh_opts = {"smooth": Settings.get_value("smooth_lighting"), "ao": true, "fancy": Settings.get_value("fancy_leaves")}
				for c in world.chunks.values(): (c as Chunk).dirty = true

# ── input that isn't movement or building ──
func _unhandled_input(event: InputEvent) -> void:
	if world == null or not Game.is_playing():
		return
	if event.is_action_pressed("debug"):
		debug_on = not debug_on
		Events.emit_event("hud_debug", {"visible": debug_on, "text": ""})
		_update_hud_text()
	elif event.is_action_pressed("hide_hud"):
		hud_hidden = not hud_hidden
		Events.emit_event("hud_hidden", {"hidden": hud_hidden})
	elif event.is_action_pressed("screenshot"):
		_screenshot()

func _screenshot() -> void:
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/voxelcraft-%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	img.save_png(path)
	Events.emit_event("toast", {"text": "Screenshot saved to " + ProjectSettings.globalize_path(path)})

func _update_hud_text() -> void:
	var p := player.position
	var facing: String = ["north", "west", "south", "east"][posmod(roundi(player.yaw / (PI / 2)), 4)]
	var clock := "%02d:%02d" % [int(fmod(time_of_day * 24.0, 24.0)), int(fmod(time_of_day * 1440.0, 60.0))]
	Events.emit_event("hud_info", {"coords": "%d, %d, %d · facing %s\nDay %d · %s" % [floori(p.x), floori(p.y), floori(p.z), facing, day, clock], "world": Game.world_info.get("name", ""), "day": day})
	if not debug_on:
		return
	var c: Chunk = world.get_chunk(floori(p.x / 16.0), floori(p.z / 16.0))
	var biome := ""
	if c != null:
		var b := c.biome[(floori(p.x) & 15) + (floori(p.z) & 15) * 16]
		biome = WorldGen.BIOME_NAMES[b] if b < WorldGen.BIOME_NAMES.size() else str(b)
	var t := interaction.target
	var lines := [
		"Voxelcraft %s · %d fps · %s · %s" % [ProjectSettings.get_setting("application/config/version"), Engine.get_frames_per_second(), Settings.current_api_name(), RenderingServer.get_video_adapter_name()],
		"XYZ %.2f %.2f %.2f · facing %s" % [p.x, p.y, p.z, facing],
		"Chunk %d %d · biome %s · %d chunks loaded · %d jobs" % [floori(p.x / 16.0), floori(p.z / 16.0), biome, world.chunks.size(), world.pending_jobs()],
		"Day %d %s · %s" % [day, clock, "flying" if player.flying else ("in water" if player.in_water else ("on ground" if player.on_ground else "in air"))],
		"Draw calls %d · objects %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)],
	]
	if not t.is_empty():
		lines.append("Looking at %s %d %d %d" % [Blocks.names[int(t.id)], t.pos.x, t.pos.y, t.pos.z])
	Events.emit_event("hud_debug", {"visible": true, "text": "\n".join(lines)})
