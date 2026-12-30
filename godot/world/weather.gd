class_name Weather
extends Node3D
## Weather and the sky's moving parts:
##   • rain and storms come in stages you can see coming (world/storm.gd): this draws what falls, slanted by the wind,
##     snow instead of rain in cold biomes, and brings the lightning flashes and the thunder;
##   • with the classic light, a flat cloud layer drifting overhead (Settings: clouds);
##   • the ambience state for the sound system ("audio_ambient": outdoors, cave depth, rain, lava, water…).
## Rain doesn't fall through roofs, and from under one you see it fall outside (world/rain_cover.gd).

var world: VoxelWorld
var seasons: Seasons             # whether it is cold enough for snow (null: only the cold lands)
var player: Player
var storm := Storm.new()        # what the weather is doing, and will do
var rain: float:                # 0..1 now
	get: return storm.rain
	set(v): storm.rain = v
var target: float:
	get: return storm.target
	set(v): storm.target = v
var timer: float:
	get: return storm.timer
	set(v): storm.timer = v
var damp := 0.0                 # 1 while it rains, then drying out over a few minutes: mist rises (world/air.gd)
var flash := 0.0                # lightning flash 0..1 (main.gd brightens the sky with it)
var fire: Wildfire
var lightning: Lightning
var runs := true                # false in a friend's world: lightning strikes where the host's game says
var _thunder_t := 30.0
var _pending_thunder := -1.0
var _strike_far := 0.0          # 0 overhead … 1 miles off: the longer after the flash, the further away
var _rain_fx: CPUParticles3D
var _snow_fx: CPUParticles3D
var _clouds: MeshInstance3D
var overworld := true      # set by main: other dimensions have no weather, clouds or birds (the overworld's keeps turning)
var _cloud_mat: ShaderMaterial
var _amb_t := 0.0
var _cold := false
var _cold_t := 0.0

func setup(w: VoxelWorld, p: Player, saved := {}) -> void:
	world = w
	player = p
	storm = Storm.new(saved)
	CloudSky.blown = float(saved.get("blown", 0.0))
	var off = saved.get("carried", [0.0, 0.0])
	Breeze.carried = Vector2(float(off[0]), float(off[1])) if off is Array and off.size() == 2 else Vector2.ZERO
	_rain_fx = particles(false)
	_snow_fx = particles(true)
	add_child(_rain_fx)
	add_child(_snow_fx)
	_drift_fx = particles(false)     # what a gale drives along: flakes or dust
	_drift_fx.amount = DRIFT_AMOUNT
	_drift_fx.lifetime = 1.1
	_drift_fx.spread = 5.0
	_drift_fx.initial_velocity_min = 13.0
	_drift_fx.initial_velocity_max = 20.0
	_drift_fx.emission_box_extents = Vector3(9, 7, 9)
	var dm := _drift_fx.mesh.surface_get_material(0) as ShaderMaterial
	dm.set_shader_parameter("half_long", 0.10)
	dm.set_shader_parameter("thick", 0.034)
	add_child(_drift_fx)
	fire = Wildfire.new()
	add_child(fire)
	fire.setup(w, p)
	fire.drought = clampf(float(saved.get("drought", 0.5)), 0.0, 1.0)
	fire.from_list(WorldSave.unpack(saved.get("burnt", [])))
	lightning = Lightning.new()
	add_child(lightning)
	lightning.setup(w, p, fire)
	_build_clouds()
	apply_settings()
	unseen = Unseen.new()
	add_child(unseen)
	unseen.setup(w, p, saved.get("unseen"))
	signs = YearSigns.new()
	add_child(signs)
	signs.setup(w, p)

func _exit_tree() -> void:
	Game.gloom = 0.0
	Game.rain = 0.0

## a night goes by unseen: the weather goes on through it, and the snow with it
func sleep(seconds: float) -> void:
	while seconds > 0.0:
		var dt := minf(seconds, 1.0)
		storm.step(dt)
		fire.weathered(dt, rain)
		if seasons != null: seasons.step(dt, rain)
		if signs != null: signs.prints.asleep(dt, rain)
		seconds -= dt
	if signs != null: signs.prints.morning()

## about half of them come down where you can see it; the rest only light the clouds from miles off
func _lightning() -> void:
	var at := lightning.choose() if randf() < 0.5 else Vector3i(0, -1, 0)
	_struck(lightning.strike(at) if at.y >= 0 else 160.0 + randf() * 200.0)

const DRY_STRIKE := 0.2         # how often the thunder ahead of a storm comes down, when the land is dry
func _struck(off: float) -> void:
	_strike_far = clampf((off - 15.0) / 130.0, 0.0, 1.0)
	flash = lerpf(1.0, 0.45, _strike_far)
	_pending_thunder = 0.05 + off / 130.0        # (sound is slow, and here a little slower still, so you can count it)

func to_dict() -> Dictionary:
	return storm.to_dict().merged({"blown": snappedf(CloudSky.blown, 0.1), "carried": [snappedf(Breeze.carried.x, 0.1), snappedf(Breeze.carried.y, 0.1)], "drought": snappedf(fire.drought, 0.001), "burnt": WorldSave.pack(fire.to_list()), "unseen": unseen.to_dict()})

func apply_settings() -> void:
	if _clouds:
		_clouds.visible = flat_clouds()
	# 8e: fewer rain streaks and snowflakes on Decreased and Minimal (rain is the overdraw on weak graphics)
	var k := Settings.particle_density()
	for pair in [[_rain_fx, RAIN_AMOUNT], [_snow_fx, SNOW_AMOUNT], [_drift_fx, DRIFT_AMOUNT]]:
		var p := pair[0] as CPUParticles3D
		var n := Settings.scaled_count(pair[1], k)
		if p and p.amount != n:
			p.amount = n

## the classic light keeps 1.1.0's flat cloud layer; the natural sky has clouds of its own (world/cloud_sky.gd)
static func flat_clouds() -> bool:
	return bool(Settings.get_value("clouds")) and not NaturalLight.on()

const RAIN_AMOUNT := 700
const SNOW_AMOUNT := 240

const DRIFT_AMOUNT := 520

## blizzards and dust storms: how thick the air is about you (eased, so walking out of the desert walks you out of it)
var white := 0.0
var dust := 0.0
var _desert := false
var _parched := 0.0             # 1: this storm brings dust here, not rain
var _open := 1.0                # whether open land lies near you, whatever is over your head: deep in a cave the air is clear
var cover := RainCover.new()
var _drift_fx: CPUParticles3D

## what it does to the view: its colour, and how much of it there is (a)
func veil(day: float) -> Color:
	if not overworld or not Settings.get_value("fog"): return Color(0, 0, 0, 0)
	var k := maxf(white, dust) * _open
	if k < 0.004: return Color(0, 0, 0, 0)
	var c := Color(0.045, 0.055, 0.085).lerp(Color(0.72, 0.765, 0.83), day)
	c = c.lerp(Color(0.055, 0.038, 0.026).lerp(Color(0.69, 0.53, 0.35), day), dust / maxf(white + dust, 0.001))
	return Color(c, k)

## how far you see in it, from how far you'd see without: a: the veil's strength
static func sight(clear: float, a: float) -> float:
	return clear * pow(30.0 / maxf(clear, 30.0), a)

func _rage(dt: float, sky: float, outside: bool) -> void:
	var r := storm.rage(_desert)
	white = move_toward(white, r if _cold else 0.0, dt * 0.2)
	dust = move_toward(dust, r if _desert else 0.0, dt * 0.2)
	_parched = move_toward(_parched, 1.0 if _desert and storm.thunder else 0.0, dt * 0.2)
	_open = move_toward(_open, clampf(cover.open / 12.0, 0.0, 1.0) if cover.at.w > 0.0 else clampf((sky - 5.0) / 8.0, 0.0, 1.0), dt * 0.8)
	var k := maxf(white, dust)
	_drift_fx.emitting = overworld and k > 0.05 and outside and not player.head_in_water
	if _drift_fx.emitting:
		var way := Vector3(Breeze.way.x, -0.16 if white > dust else -0.05, Breeze.way.y).normalized()
		fall(_drift_fx, k, way)
		var m := _drift_fx.mesh.surface_get_material(0) as ShaderMaterial
		m.set_shader_parameter("dark_tint", Color(0.47, 0.52, 0.61) if white > dust else Color(0.76, 0.72, 0.68))
		m.set_shader_parameter("dark", 0.36)      # (white flakes on a white sky would be a blank card)
		m.set_shader_parameter("tint", Color(0.96, 0.98, 1.0) if white > dust else Color(0.78, 0.58, 0.38))
		_drift_fx.global_position = player.eye_position() - way * 9.0 + player.vel * 0.4

## a sign stands in the sky: after a few seconds of it over your head, under the open sky, it's noted in your journal
var _signs := {"red_dusk": 0.0, "moon_ring": 0.0}
func told(red: float, ring: float, dt: float) -> void:
	if maxf(red, ring) < 0.6 or player == null or not Game.is_playing(): return
	var at := player.eye_position()
	if MobLight.sky(world, floori(at.x), floori(at.y), floori(at.z)) < 13: return
	for s in ["red_dusk", "moon_ring"]:
		if (red if s == "red_dusk" else ring) < 0.6: continue
		var before: float = _signs[s]
		_signs[s] = before + dt
		if before < 6.0 and before + dt >= 6.0: Events.emit_event("sky_sign", {"sign": s})

## whether what falls here is snow
func snowing() -> bool:
	return _cold

## what falls, not yet anywhere: whoever asks adds it and moves it along (the menu's valley has a light rain too)
static func particles(snow: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = SNOW_AMOUNT if snow else RAIN_AMOUNT
	p.lifetime = 5.0 if snow else 0.9
	p.preprocess = p.lifetime
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(14, 1, 14)
	p.direction = Vector3.DOWN
	p.spread = 4.0 if snow else 2.0
	p.initial_velocity_min = 1.4 if snow else 16.0
	p.initial_velocity_max = 2.4 if snow else 21.0
	p.gravity = Vector3(0, -0.5, 0) if snow else Vector3.ZERO
	p.local_coords = false
	p.emitting = false
	p.mesh = drops()
	if snow:
		var m := p.mesh.surface_get_material(0) as ShaderMaterial
		m.set_shader_parameter("flake", 1.0)
		m.set_shader_parameter("thick", 0.075)
		m.set_shader_parameter("tint", Color(0.97, 0.98, 1.0))
	return p

const DROPS := 5               # in each particle

## the drops one particle carries, spread over the two blocks round it (world/rain.gdshader draws them)
static func drops() -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var turn := PackedVector2Array()
	for i in DROPS:
		var at := Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) if i > 0 else Vector3.ZERO
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(at)
			uv.append(c)
			turn.append(Vector2(float(i) / DROPS, 0))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = turn
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/rain.gdshader")
	m.surface_set_material(0, mat)
	return m

## how hard it rains and which way: the drops of a node from particles(false)
static func fall(p: CPUParticles3D, rain: float, way: Vector3) -> void:
	p.direction = way
	var m := p.mesh.surface_get_material(0) as ShaderMaterial
	m.set_shader_parameter("way", way)
	m.set_shader_parameter("amount", clampf(rain, 0.0, 1.0))
	m.set_shader_parameter("light", lerpf(0.30, 1.0, Game.daylight))

## how much dawn/dusk colour the sky, clouds and fog get for a sun at height h (the sine of its angle): 0 at noon
## and at night, most with the sun just at the horizon. sky.gdshader uses the same curve.
static func dusk_glow(h: float) -> float:
	return smoothstep(-0.2, -0.02, h) * (1.0 - smoothstep(0.06, 0.32, h))

## clouds: one big plane high above the player, blocky by sampling a noise texture in 12-block cells
func _build_clouds() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = world.world_seed
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	_cloud_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
uniform sampler2D noise_tex : filter_nearest, repeat_enable;
uniform vec2 offset = vec2(0.0);
uniform vec3 tint : source_color = vec3(1.0);
uniform float cover = 0.55;
uniform float opacity = 0.9;
uniform vec2 sun_xz = vec2(1.0, 0.0);       // the sun's direction on the ground plane
uniform float warm = 0.0;                    // dawn/dusk glow on the sun side (dusk_glow)
uniform vec3 warm_col : source_color = vec3(1.0, 0.58, 0.4);   // set from code so Vulkan/DirectX convert it too
varying vec2 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	vec2 cell = floor((wpos + offset) / 12.0);
	float n = texture(noise_tex, cell / 256.0).r;
	if (n < cover) discard;
	float dist = length(wpos - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz);
	vec2 to = normalize(wpos - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz + vec2(1e-4, 0.0));
	float toward = 0.5 + 0.5 * dot(to, normalize(sun_xz + vec2(1e-5, 0.0)));
	ALBEDO = mix(tint, warm_col, warm * (0.3 + 0.7 * toward * toward));
	ALPHA = clamp(1.0 - (dist - 180.0) / 120.0, 0.0, opacity);
}
"""
	_cloud_mat.shader = sh
	_cloud_mat.set_shader_parameter("noise_tex", tex)
	var plane := PlaneMesh.new()
	plane.size = Vector2(640, 640)
	_clouds = MeshInstance3D.new()
	_clouds.mesh = plane
	_clouds.material_override = _cloud_mat
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_mat.render_priority = -1
	add_child(_clouds)

func update(dt: float, simulating: bool) -> void:
	if player == null:
		return
	if simulating:
		storm.step(dt)
		fire.weathered(dt, rain)
		if seasons != null: seasons.step(dt, rain)
		CloudSky.blown += dt * maxf(0.0, storm.wind - 0.5) * 5.0      # a gale drives the clouds
		damp = maxf(damp - dt / 240.0, minf(rain, 1.0))
		# heavy rain brings lightning, and the thunder rolls in a moment later
		var thunders := not _cold and not _desert          # (it snows or blows there, and the lightning stays away)
		if thunders and rain > 0.85 and Game.is_playing() and overworld:
			_thunder_t -= dt
			if _thunder_t <= 0.0 and runs:
				_thunder_t = 12.0 + randf() * 32.0
				_lightning()
		elif thunders and storm.thunder and (storm.stage == Storm.GATHER or storm.stage == Storm.LIGHT) and Game.is_playing() and overworld:
			# a thunderstorm on its way: you hear it from miles off, and see its light behind the clouds
			_thunder_t -= dt * smoothstep(0.35, 0.6, storm.gloom)
			if _thunder_t <= 0.0:
				_thunder_t = 14.0 + randf() * 16.0
				# after a long fair spell one of them may come down before the first drop, into a tree: the fire has until
				# the rain is here
				var tree := lightning.choose_tree() if runs and storm.stage == Storm.GATHER and rain < 0.02 and randf() < DRY_STRIKE * smoothstep(0.4, 0.9, fire.drought) else Vector3i(0, -1, 0)
				if tree.y >= 0: _struck(lightning.strike(tree))
				else:
					flash = 0.22
					_pending_thunder = 2.5 + randf() * 2.0
					_strike_far = 1.0
		if _pending_thunder > 0.0:
			_pending_thunder -= dt
			if _pending_thunder <= 0.0 and overworld:
				Events.emit_event("sfx", {"name": "thunder", "vol": 0.6, "far": _strike_far})
	fire.visible = fire.visible and overworld
	if simulating and overworld:
		fire.update(dt)
		lightning.update(dt)
	elif not overworld:
		fire.hush(dt)
	flash = maxf(0.0, flash - dt * 3.0)
	Game.gloom = storm.gloom if overworld else 0.0
	Game.rain = visible_rain()
	var eye := player.eye_position()
	# rain or snow, around and above the player, only under the open sky
	_cold_t -= dt
	if _cold_t <= 0.0:
		_cold_t = 1.0
		var b := world.gen.biome_at(floori(eye.x), floori(eye.z))
		# (snowy land and the peaks have snow all year)
		_cold = b == WorldGen.BIOME_SNOWY or (b == WorldGen.BIOME_MOUNTAINS and eye.y > 90.0) \
			or (seasons.freezing(eye.x, eye.y, eye.z) if seasons != null else b == WorldGen.BIOME_TAIGA)
		_desert = b == WorldGen.BIOME_DESERT
	var sky := world.approx_light(eye + Vector3(0, 1.0, 0)).x
	# what falls is seen wherever open land is near, from under a roof too: the drops know what's sheltered
	if overworld and (rain > 0.02 or storm.target > 0.0 or dust > 0.0 or white > 0.0):
		cover.update(world, eye, clampi(roundi(dt * 60.0), 1, 4))
		for p: CPUParticles3D in [_rain_fx, _snow_fx, _drift_fx]:
			var m := p.mesh.surface_get_material(0) as ShaderMaterial
			m.set_shader_parameter("cover", cover.texture)
			m.set_shader_parameter("cover_at", cover.at)
	var outside := cover.open > 0 if cover.at.w > 0.0 else sky >= 14.0
	_rage(dt, sky, outside)
	var showing := overworld and visible_rain() > 0.12 and outside and not player.head_in_water
	_rain_fx.emitting = showing and not _cold
	_snow_fx.emitting = showing and _cold
	# the wind slants it, so it starts out to windward; a light rain is thinner to look at
	var lean := slant(storm.wind, _cold)
	fall(_rain_fx, visible_rain(), lean)
	fall(_snow_fx, rain, lean)
	_rain_fx.global_position = eye + Vector3(-lean.x / lean.y * -9.0, 9, -lean.z / lean.y * -9.0) + player.vel * 0.4
	_snow_fx.global_position = eye + Vector3(-lean.x / lean.y * -8.0, 8, -lean.z / lean.y * -8.0)
	# clouds drift east; greyer and fuller in rain, dim at night
	_clouds.visible = overworld and flat_clouds()
	if _clouds.visible:
		_clouds.global_position = Vector3(snappedf(eye.x, 12.0), 120.0, snappedf(eye.z, 12.0))
		var t := Time.get_ticks_msec() / 1000.0
		_cloud_mat.set_shader_parameter("offset", Vector2(t * 1.2, 0.0))
		# at night they're a dark, moonlit blue a little lighter than the sky, and thin enough for the stars
		var day := Game.daylight
		var lit := Color(0.045, 0.05, 0.075).lerp(Color(1.0, 1.0, 1.02), day) * lerpf(1.0, 0.62, rain)
		_cloud_mat.set_shader_parameter("tint", lit)
		_cloud_mat.set_shader_parameter("opacity", lerpf(lerpf(0.55, 0.9, rain), 0.9, day))
		_cloud_mat.set_shader_parameter("cover", lerpf(0.58, 0.42, rain))
		# lit warm from the sun side at dawn and dusk, like the sky behind them
		var ang := (Game.time_of_day - 0.25) * TAU
		_cloud_mat.set_shader_parameter("sun_xz", Vector2(cos(ang), NaturalLight.CLASSIC_TILT))
		_cloud_mat.set_shader_parameter("warm", dusk_glow(sin(ang)) * (1.0 - rain) * 0.85)
		_cloud_mat.set_shader_parameter("warm_col", Color(1.0, 0.58, 0.4))
	# the soundscape
	_amb_t -= dt
	if _amb_t <= 0.0:
		_amb_t = 0.2
		_told = _ambient(eye, sky)
		Events.emit_event("audio_ambient", _told)
	if simulating:
		unseen.update(dt, _told)
		signs.update(dt, storm.wind)

## which way rain or snow falls in a wind 0..1
static func slant(wind: float, snow: bool) -> Vector3:
	var k := wind * wind * (1.6 if snow else 0.55)
	return Vector3(Breeze.way.x * k, -1.0, Breeze.way.y * k).normalized()

## how grey the sky is: it closes before the rain and opens after it (none outside the overworld)
func overcast() -> float:
	return storm.overcast() if overworld else 0.0

## the rain the player sees and hears (none outside the overworld)
func visible_rain() -> float:
	return rain * (1.0 - _parched) if overworld else 0.0

var _scape: Soundscape
var _told := {}
var unseen: Unseen
var signs: YearSigns               # breath, falling leaves, the sound of snow (world/year_signs.gd)

func _ambient(eye: Vector3, sky: float) -> Dictionary:
	if _scape == null:
		_scape = Soundscape.new()
		_scape.setup(world, player)
		add_child(_scape)
	var outdoor := clampf((sky - 6.0) / 9.0, 0.0, 1.0)
	var depth := (1.0 - outdoor) * clampf((Blocks.SEA + 6.0 - eye.y) / 24.0, 0.0, 1.0)
	var lava := 0
	var water := 0
	var damp := false       # any water near, still or flowing
	var x := floori(eye.x)
	var y := floori(eye.y)
	var z := floori(eye.z)
	for dy in range(-4, 3, 2):
		for dz in range(-6, 7, 2):
			for dx in range(-6, 7, 2):
				var id := world.get_block(x + dx, y + dy, z + dz)
				if id == Blocks.LAVA:
					lava += 1
				elif id == Blocks.WATER:
					damp = true
					if world.get_meta_at(x + dx, y + dy, z + dz) != 0:
						water += 1     # flowing water babbles; still lakes are quiet
	return YearSigns.voices(eye).merged({"outdoor": outdoor, "depth": depth, "rain": visible_rain(), "gale": smoothstep(0.4, 1.0, storm.wind) if overworld else 0.0, "gloom": storm.gloom if overworld else 0.0, "snow": _cold, "wild": overworld, "lava": clampf(lava / 6.0, 0.0, 1.0),
		"water": clampf(water / 8.0, 0.0, 1.0), "damp": damp, "underwater": player.head_in_water, "daylight": Game.daylight, "height": eye.y,
		"space": _scape.space(), "walls_to": _scape.walls_to})
