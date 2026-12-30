extends Node
## Root of the game: owns the UI, and while a world is open, the world, the player and the sky.
## Flow: title menus → "play_world" → LOADING (until the area around the spawn is meshed) → PLAYING.

const DAY_LENGTH := 1200.0          # seconds for a full day
const FOG_SKY_AFFECT := 0.6    # how much the distance fog covers the sky (above water)
const FOG_AERIAL := 0.4        # how much of the fog's colour comes from the sky behind it (above water; not on OpenGL)
const LOAD_RADIUS := 2              # chunks around the spawn that must be visible before play starts
const AUTOSAVE_SECONDS := 60.0
const MOB_SCRIPT := "res://entities/mob_manager.gd"
const JournalScript := preload("res://world/journal.gd")

var ui: UIRoot
var sharpen: SharpenLayer       # 8a: the OpenGL sharpen pass (world/sharpen_layer.gd)
var world: VoxelWorld
var player: Player
var interaction: Interaction
var surveyor: Surveyor = null         # the Surveyor's Quill
var inventory: Inventory
var survival: Survival
var drops: DropManager
var felling: Felling                 # trees that come down when you cut them
var chips: ChipEffects
var sim: WorldSim
var view: PlayerView
var weather: Weather
var weapons: Weapons
var block_entities: BlockEntities
var mobs: Node3D = null             # MobManager, when present
var dims: Dimensions = null         # the Emberdeep and the Skyreach: portals, travel, bosses, their skies
var water_gear: WaterGear = null     # Mireplate and the Warden's Lantern
var hollows: HollowManager = null   # the Drowned Hollows and the Mire Warden's fight (world gen 3)
var noonwells: NoonwellManager = null   # the wells near the equator that wait for the sun, and their glass (world gen 4)
var barrows: BarrowManager = null    # the Barrows' guards and shrines (world gen 2)
var beasts: BeastManager = null      # the creatures with a name of their own (docs/design/NAMED-BEASTS.md)
var echo: EchoManager = null         # your death echo and the Second Wind charm (docs/design/NEXT-UPDATE.md)
var progression: Progression = null  # the boss chain: what each boss changes and opens (docs/design/NEXT-UPDATE.md)
var _bench: Node = null                 # the speed test or the test run, once it has been started
var capture: PlaytestCapture = null    # playtest builds only
var graphics_change: GraphicsChange = null
var traps: Traps = null              # pressure plates, dart walls and crumbling floors
var journal: Node = null            # the Field Journal's quest progress (world/journal.gd, J)
var nav: Navigation = null          # waypoints, the death point and the explored map (compass, minimap, map screen)
var trails: Trails = null             # paths worn into the grass
var works: Works = null               # what is built from your blueprints
var towns: Towns = null               # the villages that grow with your help
var almanac: Almanac = null           # says when a season turns
var seasons: Seasons = null           # the calendar, the climate, the sun and the moon
var fishes: Fishes
var angling: Angling
var rivers: RiverMap = null           # which way the rivers run, for the water
var care: Care = null                 # how you have treated the land
var skyglass: Skyglass = null         # the polar winter's lights, and what they leave
var scars: Scars = null               # burnt ground and what grows back on it
var burrows: Burrows = null           # your Mossling's burrow trips
var overgrowth: Overgrowth = null     # ivy on what you built long ago
var far: FarTerrain = null          # low-detail land beyond the render distance (Overworld)
var contact: ContactShade = null      # corners and the foot of things a little darker (Settings "ssao")
var shafts: LightShafts = null       # sunlight between the trees (Settings "light_shafts")
var meadow: Meadow = null           # blades of grass round the player (Settings "meadow")
var save: WorldSave
var company: Company = null          # friends in the same world: net/host.gd when it's yours, net/guest.gd when it's theirs
var joining: Guest = null            # on the way into somebody's world
var valley: MenuValley = null       # the main menu's own little world, while it shows (then there is no player)
var _autosave_t := AUTOSAVE_SECONDS
## 3D resolution = render scale × high-DPI factor × dynamic factor
var _dyn_scale := 1.0
var _dyn_t := 0.0
var _dpi_t := 0.0
var _dpi_factor := 1.0
var env: WorldEnvironment
var sun: DirectionalLight3D
var time_of_day := 0.3              # 0..1, 0.25 sunrise-ish, 0.5 noon... (0 = midnight)
var day := 1
var debug_on := false
var hud_hidden := false
var _debug_t := 0.0
var _wind_set := false

func _ready() -> void:
	_fit_window_to_dpi()
	ui = UIRoot.new()
	add_child(ui)
	sharpen = SharpenLayer.new()
	add_child(sharpen)
	sharpen.set_look(String(Settings.get_value("color_look")))
	Events.on("play_world", _on_play_world)
	Events.on("quit_to_menu", _on_quit_to_menu)
	Events.on("setting_changed", _on_setting_changed)
	Events.on("state_changed", _on_state_changed)
	Events.on("sleep_requested", _on_sleep)
	Events.on("company_lost", _on_company_lost)
	SaveRoom.keep()
	_apply_all_settings()
	# Highloam -- --bench=low,medium : the built-in benchmark (debug/bench.gd)
	# drawing, and waiting for the graphics card, as its own line in the frame timings
	RenderingServer.frame_pre_draw.connect(func() -> void: _draw_from = Perf.start())
	RenderingServer.frame_post_draw.connect(func() -> void: Perf.add("draw+wait", _draw_from))
	# and what waits for the end of a physics tick (deferred calls: screens laying out and redrawing themselves)
	get_tree().physics_frame.connect(func() -> void: _tick_ended.call_deferred())
	var bench := Bench.requested()
	if not bench.is_empty():
		add_child(Bench.new(self, bench))
	elif Together.requested():
		_bench = Together.new(self)          # playtest builds only: hosts or joins from the command line (debug/together.gd)
		add_child(_bench)
	elif TestRun.requested():
		_bench = TestRun.new(self)           # playtest builds only: the game plays itself (debug/test_run.gd)
		add_child(_bench)
	else:
		var opening := Opening.new()
		opening.behind = func() -> bool: return valley != null and valley.shown
		add_child(opening)
		opening.gone.connect(func() -> void:
			if ui != null and Game.state == Game.State.MENU: ui._open_title(true))
		get_tree().create_timer(0.2).timeout.connect(_start_valley)

## Godot sizes windows in physical pixels, so on a Retina screen (or with Windows display scaling) the default
## window would open small: grow it by the screen's scale (within the usable screen area) and centre it.
func _fit_window_to_dpi() -> void:
	if DisplayServer.get_name() == "headless" or DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var screen := DisplayServer.window_get_current_screen()
	var sc := Settings.screen_scale(screen)
	if sc <= 1.0:
		return
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var want := Vector2i(Vector2(DisplayServer.window_get_size()) * sc)
	want = Vector2i(mini(want.x, int(usable.size.x * 0.92)), mini(want.y, int(usable.size.y * 0.92)))
	DisplayServer.window_set_size(want)
	DisplayServer.window_set_position(usable.position + (usable.size - want) / 2)

# ── world lifecycle ──
func _start_world(info: Dictionary) -> void:
	_close_world()
	var guest: Guest = joining if info.has("visit") else null
	company = guest
	joining = null
	Game.world_info = info        # the land and the folder it is saved in are always the same world's
	# each world starts at full resolution: a scale lowered in the last one would otherwise carry over
	_dyn_scale = 1.0
	_dyn_t = 0.0
	Game.set_state(Game.State.LOADING)
	Events.emit_event("loading_progress", {"done": 0, "total": 1, "text": "Shaping the land…"})
	_build_sky()
	WorldSave.open(Game.world_dir())
	save = guest.land if guest != null else WorldSave.new(Game.world_dir())
	_unsaved = false
	_ignored_ms = -IGNORED_FOR
	_saved_ms = Time.get_ticks_msec()
	world = VoxelWorld.new(int(info.seed), int(info.get("gen", 1)))
	world.save = save
	if guest != null: guest.settle(world)
	_build_land()
	player = Player.new()
	player.world = world
	player.creative = info.get("mode", "survival") == "creative"
	add_child(player)
	inventory = Inventory.new()
	survival = Survival.new()
	player.add_child(survival)
	survival.setup(player, inventory)
	block_entities = BlockEntities.new()
	add_child(block_entities)
	block_entities.setup(world)
	drops = DropManager.new()
	add_child(drops)
	drops.setup(world, player, inventory)
	chips = ChipEffects.new()
	add_child(chips)
	chips.setup(world)
	interaction = Interaction.new()
	add_child(interaction)
	interaction.setup(player, world, inventory, survival, block_entities)
	sim = WorldSim.new()
	add_child(sim)
	sim.setup(world, player)
	interaction.sim = sim
	player.sim = sim
	drops.sim = sim
	felling = Felling.new()
	add_child(felling)
	felling.setup(world, player, info.get("grown", []))
	felling.survival = survival; felling.sim = sim; sim.felling = felling; interaction.felling = felling; felling.hands = interaction
	weapons = Weapons.new()
	add_child(weapons)
	if guest == null:
		barrows = BarrowManager.new()   # gen 2 worlds: each Barrow room's guards once, shrines
		add_child(barrows)
		barrows.setup(self)
	hollows = HollowManager.new()
	add_child(hollows)
	water_gear = WaterGear.new()
	add_child(water_gear)
	water_gear.setup(self)
	hollows.setup(self)
	noonwells = NoonwellManager.new()
	add_child(noonwells)
	noonwells.setup(self)
	if guest != null:
		hollows.watching = true
		noonwells.watching = true
	else:
		traps = Traps.new()
		add_child(traps)
		traps.setup(self)
	graphics_change = GraphicsChange.new()
	add_child(graphics_change)
	graphics_change.setup(self)
	if PlaytestCapture.enabled():   # playtest builds only: a screenshot every 10 s (ui/playtest_capture.gd)
		capture = PlaytestCapture.new()
		capture.main = self
		add_child(capture)
	weapons.setup(player, world, inventory, interaction)
	interaction.weapons = weapons
	fishes = Fishes.new()
	add_child(fishes)
	fishes.setup(world, player, sim, info.get("fished"))
	angling = Angling.new()
	angling.setup(player, world, sim, inventory, interaction, fishes)
	add_child(angling)
	interaction.angling = angling
	view = PlayerView.new()
	add_child(view)
	view.setup(player, inventory, world, survival, interaction)
	angling.view = view
	seasons = Seasons.new(world, info)
	rivers = RiverMap.new(world)
	weather = Weather.new()
	add_child(weather)
	weather.seasons = seasons
	almanac = Almanac.new()
	almanac.setup(seasons, player)
	add_child(almanac)
	weather.setup(world, player, info.get("weather", {}))
	felling.fire = weather.fire
	fishes.weather = weather
	trails = Trails.new(world, WorldSave.unpack(info.get("trails", [])))
	overgrowth = Overgrowth.new(world, WorldSave.unpack(info.get("built", [])))
	scars = Scars.new(world, info.get("scars", {}))
	skyglass = Skyglass.new(world, seasons, player, info.get("skyglass"))
	care = Care.new(world, info.get("care", {}))
	care.player = player; care.inv = inventory; care.trails = trails; care.overgrowth = overgrowth
	trails.care = care; scars.care = care; world.care = care
	care.repaint = meadow.repaint; far.set_care(care.map)      # (the land is built before it's known how it was treated)
	towns = Towns.new(world, info.get("towns"))
	towns.player = player; towns.care = care; towns.survival = survival; care.towns = towns
	towns.old = towns.old or (not info.has("towns") and Towns._knight_down())
	works = Works.new(world, info.get("works"))
	works.player = player; works.towns = towns; works.care = care; works.overgrowth = overgrowth; works.chests = block_entities; works.fire = weather.fire
	works.creative = player.creative; works.today = float(info.get("day", 1)) + float(info.get("time", 0.3))
	surveyor = Surveyor.new()
	add_child(surveyor)
	surveyor.setup(player, world, works)
	interaction.surveyor = surveyor
	view.weapons = weapons
	if ResourceLoader.exists(MOB_SCRIPT):
		mobs = load(MOB_SCRIPT).new()
		add_child(mobs)
		mobs.setup(world, player)
		mobs.sim = sim
		mobs.shadow_range = mob_shadow_range(String(Settings.get_value("shadows")))
		interaction.mobs = mobs
		felling.mobs = mobs
		mobs.held_source = interaction   # creatures that react to what you hold (a Mossling and food)
		care.mobs = mobs; mobs.care = care
		towns.mobs = mobs; mobs.towns = towns
		works.mobs = mobs; mobs.works = works
		mobs.home_source = survival      # where a downed Mossling comes back in the morning (your bed)
		mobs.drop_source = drops         # a bonded Mossling fetches dropped items
		weapons.mobs = mobs
		weather.signs.mobs = mobs
		weather.unseen.mobs = mobs       # nothing is heard in the deep while something hunts you
	burrows = Burrows.new(world.world_seed, info.get("burrows"))
	if mobs != null: mobs.burrows = burrows; burrows.mobs = mobs; burrows.chests = block_entities
	# the dimension the player is in picks the world's generator and save folder (before anything streams)
	dims = Dimensions.new()
	add_child(dims)
	dims.begin(self, info)
	if mobs != null and guest == null:
		echo = EchoManager.new()
		add_child(echo)
		echo.setup(self)
		beasts = BeastManager.new()
		add_child(beasts)
		beasts.setup(self)
		mobs.beasts = beasts; mobs.fishes = fishes
		fishes.beasts = beasts
	if guest == null:
		progression = Progression.new()
		add_child(progression)
		progression.setup(self)
	else:
		_only_visit()
		survival.spare_hook = func(cause: String) -> bool: return EchoManager.wind_holds(self, cause)
	nav = Navigation.new()
	add_child(nav)
	nav.setup(self)
	journal = JournalScript.new()
	add_child(journal)
	journal.setup(inventory, player.creative, Game.world_dir(), nav, player)
	journal.care = care; journal.towns = towns; journal.beasts = beasts; journal.fishes = fishes
	survival.food_hook = journal.food_waiting
	nav.care = care; nav.towns = towns; nav.burrows = burrows; towns.charts.nav = nav
	time_of_day = float(info.get("time", 0.3))
	day = int(info.get("day", 1))
	_biome_shown = -1
	Game.time_of_day = time_of_day
	# where the player was, or a fresh spawn
	var pd = save.load_json("player.json")
	if pd is Dictionary:
		_load_player(pd)
		if guest != null and player.creative and not pd.has("inventory"): interaction.give_creative_palette()
	else:
		var spawn := world.gen.find_spawn()
		player.spawn_at(spawn)
		survival.spawn_point = spawn
		survival.world_spawn = spawn
		if player.creative:
			interaction.give_creative_palette()
		elif PlaytestCapture.enabled():
			PlaytestCapture.boss_kit(self)
			PlaytestCapture.try_kit(self)
	var ed = world.save.load_json("entities.json")
	if ed is Dictionary:
		block_entities.load_data(ed.get("blocks", {}))
		drops.load_data(ed.get("drops", []))
	_autosave_t = AUTOSAVE_SECONDS
	# (the climate goes by where you are: the lakes around you are frozen, or not, before you see them)
	seasons.move(float(day) + time_of_day, player.position, dims.dim == Dims.OVER)
	world.frost_line = seasons.frost.line() if seasons.over else -99.0
	# (you may have left the game in the water: then it stays open at your feet and over them. Ice you stand on is under them)
	world.swimmer = Vector3i((player.position + Vector3(0, 0.03, 0)).floor()) + Vector3i(0, Frost.WARMS, 0)
	# stream with a big budget until the spawn area is ready
	var my_world := world
	var t0 := Time.get_ticks_msec()
	while true:
		world.update(player.position, 30.0)
		var m := world.meshed_around(player.position, LOAD_RADIUS)
		Events.emit_event("loading_progress", {"done": m.x, "total": m.y, "text": "Growing the world… %d of %d" % [m.x, m.y]})
		if m.x >= m.y or Time.get_ticks_msec() - t0 > 60000:
			break
		await get_tree().process_frame
		if world != my_world or world == null:
			return  # the world was closed while loading
	# stand on the ground, not in it
	while in_ground(world, player.position):
		player.position.y += 1.0
	if mobs != null and ed is Dictionary:
		mobs.load_data(ed.get("mobs", []))
	# 7g: compile every shader now, behind the loading screen, not the first time each thing is drawn in play
	if bool(Settings.get_value("shader_warmup")):
		Events.emit_event("loading_progress", {"done": 1, "total": 1, "text": "Preparing shaders…"})
		await ShaderWarmup.run(self, player.camera)
		if world != my_world or world == null:
			return  # the world was closed while loading
	Game.set_state(Game.State.PLAYING)
	interaction.announce()
	survival.send_vitals(true)
	if hud_hidden: Events.emit_event("hud_hidden", {"hidden": true})      # (F1 is still on from the world before)
	Events.emit_event("hud_info", {"world": info.get("name", ""), "day": day})
	Events.emit_event("toast", {"text": "Creative mode" if player.creative else "Survival"})
	if guest == null: _open_if_asked()

## a friend's world: what happens in it happens in the host's game, and here only what that says
func _only_visit() -> void:
	sim.runs = false
	mobs.runs = false
	weather.runs = false
	block_entities.set_physics_process(false)
	interaction.felling = null
	weather.fire.guided = true
	company.ready_to_play()

## the land itself, at the player's settings: the same for a world you play and for the valley behind the main menu
func _build_land() -> void:
	world.render_distance = int(Settings.get_value("render_distance"))
	if valley != null: world.render_distance = mini(world.render_distance, MenuValley.DISTANCE)
	world.mesh_opts = mesh_opts()
	world.set_lite(Settings.get_value("shadows") == "off")
	world.surfaces = String(Settings.get_value("surfaces"))
	world.lite_beyond = lite_ring(String(Settings.get_value("shadows")))
	world.batch_far = bool(Settings.get_value("batch_far"))
	world.texture_filter = String(Settings.get_value("texture_filter"))
	world.alpha_coverage = get_viewport().msaa_3d != Viewport.MSAA_DISABLED
	world.water_quality = String(Settings.get_value("water_quality"))
	world.water_compat = Settings.opengl_srgb
	Settings.apply_anisotropy(get_viewport())
	add_child(world)
	world.set_brightness(float(Settings.get_value("brightness")))
	far = FarTerrain.new()
	add_child(far)
	far.setup(world)
	far.set_mode(String(Settings.get_value("far_terrain")))
	contact = ContactShade.new()
	contact.visible = bool(Settings.get_value("ssao"))
	add_child(contact)
	shafts = LightShafts.new()
	shafts.on = bool(Settings.get_value("light_shafts"))
	add_child(shafts)
	meadow = Meadow.new()
	add_child(meadow)
	meadow.setup(world)
	meadow.set_mode(String(Settings.get_value("meadow")))

## the living valley behind the main menu (world/menu_valley.gd): a world with nobody in it and nothing saved
func _start_valley() -> void:
	if world != null or Game.state != Game.State.MENU or _bench != null or not MenuValley.wanted():
		return
	valley = MenuValley.new()
	_build_sky()
	world = VoxelWorld.new(int(valley.spot.seed), int(valley.spot.gen))
	_build_land()
	add_child(valley)
	valley.setup(world)
	_wet = 0.0
	_apply_frame_cap()

## a setting changed that decides whether the menu shows the valley or its picture
func _check_valley() -> void:
	if Game.state != Game.State.MENU: return
	if valley != null and valley.leaving < 0.0 and not MenuValley.wanted(): _close_world()
	elif valley == null: _start_valley()

func _run_valley(dt: float) -> void:
	valley.update(dt)
	time_of_day = valley.hour
	day = valley.days
	var eye := valley.eye()
	world.update(eye, 5.0)
	if far != null: far.update(eye, true)
	if meadow != null: meadow.update(eye, null, [])
	Breeze.tell(dt, Breeze.FAIR + 0.35 * valley.rain)
	_update_sky(dt)
	if not valley.shown and valley.ready_to_show():
		valley.shown = true
		ui.show_valley()
	if valley.leaving >= 1.0:
		var info := valley.going_to
		_start_world(info)

## are these feet, or the head above them, inside something? (On a worn path or a slab you stand lower than the block is high.)
static func in_ground(w: VoxelWorld, at: Vector3) -> bool:
	var x := floori(at.x)
	var y := floori(at.y + 0.03)
	var z := floori(at.z)
	if w.is_solid(x, y + 1, z): return true
	return w.is_solid(x, y, z) and at.y + 0.03 < y + Blocks.box[w.get_block(x, y, z) * 6 + 4]

func _close_world() -> void:
	_wind_set = false
	if world == null:
		return
	save_game()
	if company != null:
		company.stop()
		company.queue_free()
		company = null
	_wake_up()
	if nav != null:
		nav.shutdown()
	world.shutdown()
	if far != null:
		far.clear()
	if mobs != null and is_instance_valid(mobs):
		mobs.clear()
	# everything _start_world adds: one left out lives on in the next world (test_zz_world_leftovers)
	if valley != null: ui.hide_valley()
	for n in [angling, fishes, valley, surveyor, graphics_change, barrows, hollows, noonwells, water_gear, traps, capture, progression, echo, beasts, far, meadow, shafts, contact, nav, journal, dims, weather, view, weapons, interaction, drops, chips, felling, sim, mobs, block_entities, player, world, env, sun]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	if overgrowth != null: overgrowth.stop()
	# (those that point at each other have to let go, or neither ever leaves the memory)
	if care != null:
		care.stop()
		care.trails = null; care.towns = null
	if seasons != null:
		seasons.stop()
		seasons.frost = null
	seasons = null
	rivers = null
	angling = null; fishes = null
	if almanac != null: almanac.queue_free()
	almanac = null
	if towns != null: towns.stop()
	if burrows != null: burrows.stop()
	burrows = null
	if works != null: works.stop()
	valley = null; graphics_change = null; barrows = null; hollows = null; noonwells = null; water_gear = null; traps = null; capture = null
	progression = null; echo = null; beasts = null; world = null; player = null; interaction = null; env = null; sun = null; dims = null; nav = null; journal = null; far = null; meadow = null; shafts = null; contact = null
	drops = null; chips = null; felling = null; sim = null; view = null; weapons = null; weather = null; trails = null; overgrowth = null; scars = null; skyglass = null; care = null; towns = null; works = null; surveyor = null; mobs = null; block_entities = null; survival = null; inventory = null; save = null
	WorldSave.close()
	if Game.state != Game.State.MENU:
		Game.set_state(Game.State.MENU)

## you leave while the screen goes dark: the next world, or the menu's valley, must not stay black
func _wake_up() -> void:
	if not _sleeping: return
	_sleeping = false
	_night += 1
	Events.emit_event("hud_fade", {"on": false, "seconds": 1.4})      # (longer than the way into the dark, which still runs)

## writes everything: world info (time), edited chunks, the player, furnaces/chests, drops and mobs. All of it or, on a full disk,
## nothing: then the save before stays as it was (world/save.gd)
func save_game() -> bool:
	if world == null or player == null or save == null or Game.state == Game.State.LOADING:
		return false
	var t0 := Time.get_ticks_msec()
	var n := _write_all()
	if WorldSave.failed and SaveRoom.held() == SaveRoom.PARTS and SaveRoom.give_up():
		n = _write_all()                      # (the other part is for "Overwrite")
		if not WorldSave.failed:
			Events.emit_event("toast", {"text": "Your disk is full. Your world was saved in the space the game keeps for that: please make some room.", "kind": "warn", "key": "unsaved"})
	if WorldSave.failed:
		if not _unsaved or Time.get_ticks_msec() - _ignored_ms >= IGNORED_FOR:
			Events.emit_event("toast", {"text": "Your disk is full: the world isn't being saved. Pause to choose what to do.", "kind": "warn", "key": "unsaved"})
		_unsaved = true
		return false
	if _unsaved:
		_unsaved = false
		Events.emit_event("toast", {"text": "Your world is saved again.", "key": "unsaved"})
	_saved_ms = Time.get_ticks_msec()
	SaveRoom.keep()
	Events.emit_event("game_saved", {"chunks": n, "ms": Time.get_ticks_msec() - t0})
	return true

## returns how many chunks there were. WorldSave.failed: it didn't fit, and nothing has changed on the disk
func _write_all() -> int:
	if Game.visiting():                     # (what you carry is the host's to keep; your map and journal of it are yours)
		if company is Guest: company.tell_things()
		DirAccess.make_dir_recursive_absolute(Game.world_dir())
		WorldSave.begin(Game.world_dir())
		if nav != null: nav.save()
		if journal != null: journal.save()
		WorldSave.commit()
		return 0
	WorldSave.begin(Game.world_dir())
	if company is Host: save.save_json("guests.json", company.book)
	if dims != null:
		dims.before_save()
	_save_world_info()
	if sim != null:
		sim.settle_falling()   # falling sand/gravel lands before it is saved
	var n := world.save_chunks()
	save.save_json("player.json", _player_data())
	var ed := {"blocks": block_entities.save_data(), "drops": drops.save_data() + (felling.save_data() if felling != null else [])}
	if mobs != null:
		ed.mobs = mobs.save_data()
	world.save.save_json("entities.json", ed)   # each dimension keeps its own (dims/<name>/)
	if nav != null:
		nav.save()
	if journal != null:
		journal.save()
	WorldSave.commit()
	return n

# ── a disk with no room (world/save_room.gd) ──
const IGNORED_FOR := 600000              # ms: how long "Ignore" holds before you're asked again
var _unsaved := false                    # the last save didn't fit
var _ignored_ms := -IGNORED_FOR
var _saved_ms := 0
var _told_low := false                   # once each time the game runs

## before a world opens: is there room to save it? True when the question is up (then `go` opens it)
func _ask_low(go: Callable, back := Callable()) -> bool:
	if _told_low or ui == null or not SaveRoom.low(): return false
	_told_low = true
	var n := SaveRoom.free_space()
	ui.confirm("Your disk is almost full: %s left. There may not be enough space to save your world." % ("about %d MB" % (n / 1000000) if n >= 1000000 else "less than 1 MB"),
		"Play anyway", go, false, back, "Back")
	return true

## before a world opens that a newer Highloam has saved: what this version doesn't know turns to air, and it's saved like that
func _ask_newer(info: Dictionary, go: Callable, back: Callable) -> void:
	var by := Game.saved_by(info)
	ui.confirm("%s was last played in a newer Highloam%s. This is %s.\n\nIf you open it here, anything this version doesn't know will be lost for good, and new land may not match the old. To keep it safe, go back and copy the world's folder first." % [
		String(info.get("name", "This world")), " (%s)" % by if Game.version_above(by, Game.app_version()) else "", Game.app_version()],
		"Open anyway", go, true, back, "Back")

## while the game is paused: the world couldn't be saved. The save before is safe either way
func _ask_full() -> void:
	if not _unsaved or ui == null or Game.state != Game.State.PAUSED or Time.get_ticks_msec() - _ignored_ms < IGNORED_FOR: return
	if SaveRoom.held() == 0:
		_ask_again("Your disk is full, so your world couldn't be saved.")
		return
	ui.confirm("Your disk is full, so your world couldn't be saved.\n\nIgnore: play on. Your last save (%s) stays as it is.\nOverwrite: replace it with your world as it is now, using the space the game keeps for saves." % _ago(), "Overwrite", _overwrite, false, _ignore, "Ignore")

func _ago() -> String:
	var n := roundi((Time.get_ticks_msec() - _saved_ms) / 60000.0)
	return "a moment ago" if n < 1 else ("a minute ago" if n == 1 else "%d minutes ago" % n)

func _ignore() -> void:
	_ignored_ms = Time.get_ticks_msec()

func _overwrite() -> void:
	while SaveRoom.give_up(): pass
	if not save_game(): _ask_again("It still doesn't fit.")

func _ask_again(what: String) -> void:
	ui.confirm("%s Your last save (%s) is kept as it was.\n\nMake some room on your disk, then try again." % [what, _ago()], "Try again", _overwrite, false, _ignore, "Ignore")

func _player_data() -> Dictionary:
	var pos := player.position
	var vit := survival.to_dict()
	if survival.dead:
		# saved while dead: come back respawned (the death screen's buttons do the same)
		pos = survival.spawn_point
		vit.health = Survival.MAX_HEALTH; vit.hunger = Survival.MAX_HUNGER; vit.air = Survival.MAX_AIR
	if Game.visiting(): vit.wind = int(Game.world_info.get("second_wind_day", -1))      # (their own, not the host's)
	return {"version": 1, "pos": WorldSave.v3(pos), "yaw": player.yaw, "pitch": player.pitch, "flying": player.flying,
		"selected": interaction.selected, "inventory": inventory.to_dict(), "vitals": vit}

func _load_player(d: Dictionary) -> void:
	player.spawn_at(WorldSave.to_v3(d.get("pos"), world.gen.find_spawn()))
	player.yaw = float(d.get("yaw", 0.0))
	player.pitch = float(d.get("pitch", 0.0))
	player.flying = bool(d.get("flying", false)) and player.creative
	inventory.load_dict(d.get("inventory", {}))
	survival.spawn_point = player.position
	survival.load_dict(d.get("vitals", {}))
	if Game.visiting(): Game.world_info["second_wind_day"] = Wire.whole(Wire.dict(d.get("vitals")).get("wind"), -1, 1 << 30, -1)
	interaction.selected = clampi(int(d.get("selected", 0)), 0, 8)

func _save_world_info() -> void:
	if Game.world_info.is_empty() or player == null:
		return
	var info := Game.world_info
	info.time = time_of_day
	info.day = day
	if weather != null:
		info.weather = weather.to_dict()
	if trails != null:
		info.trails = WorldSave.pack(trails.to_list())
	if seasons != null:
		info.seasons = seasons.to_dict()
		if dims == null or dims.dim == Dims.OVER: info.date = seasons.date()      # (for the world's card)
	if care != null:
		info.care = care.to_dict()
	if towns != null:
		info.towns = towns.to_dict()
	if works != null:
		info.works = works.to_dict()
	if scars != null:
		info.scars = scars.to_dict()
	if felling != null:
		info.grown = felling.trees.to_list()
	if skyglass != null:
		info.skyglass = skyglass.to_dict()
	if fishes != null:
		info.fished = fishes.to_dict()
	if burrows != null:
		info.burrows = burrows.to_dict()
	if overgrowth != null:
		info.built = WorldSave.pack(overgrowth.to_list())
	if barrows != null:
		info.barrows = barrows.to_dict()
	if hollows != null and not hollows.down.is_empty():
		info.hollows = hollows.to_dict()
	Game.mark_version(info)
	Game.save_info(info)

var _sleeping := false
var _night := 0                     # which sleep this is: one that a closed world cut short is over
var _picture_task := -1             # the world card's picture being saved
var _shot_tasks: Array[int] = []   # screenshots being encoded
var _shots_in_burst := 0
var _last_shot_ms := -100000

## a bed sets your spawn point; at night (with no monsters close by) you sleep through to morning
func _on_sleep(d: Dictionary) -> void:
	if world == null or _sleeping:
		return
	var p: Vector3i = d.pos
	if dims != null and dims.dim != Dims.OVER:
		Events.emit_event("toast", {"text": "Bedrolls only work in the Overworld.", "kind": "warn"})
		return
	# you wake up standing beside the bedroll's foot: it needs two blocks of room above it
	if Blocks.solid[world.get_block(p.x, p.y + 1, p.z)] == 1 or Blocks.solid[world.get_block(p.x, p.y + 2, p.z)] == 1:
		Events.emit_event("toast", {"text": "There's no room to sleep here: the bedroll needs two blocks of air above it.", "kind": "warn"})
		return
	survival.spawn_point = Vector3(p.x + 0.5, p.y + 1, p.z + 0.5)
	survival.bed_spawn = true
	if company is Guest: company.tell_things()      # (the host has to know where you may get up)
	if _broad_day():
		Events.emit_event("toast", {"text": "You'll wake up here from now on. It's too light to sleep yet."})
		return
	if _morning_already():
		Events.emit_event("toast", {"text": "You'll wake up here from now on. It's morning already, too late to sleep."})
		return
	if mobs != null and mobs.hostiles_near(player.position, 10.0) > 0:
		Events.emit_event("toast", {"text": "You'll wake up here from now on. Something is prowling close by: nobody could sleep.", "kind": "warn"})
		return
	if company != null and Game.together:
		company.to_bed()                 # (the night goes by when everybody lies in one)
		return
	night_passes(night_ahead())

func _broad_day() -> bool: return Game.daylight > 0.5 and time_of_day > 0.2 and time_of_day < 0.85      # (in a polar summer it never gets dark)
func _morning_already() -> bool: return time_of_day >= _wakes_at() and time_of_day < 0.5 and seasons.sunrise() < 0.5      # (in a polar night there's no morning)
func too_light_to_sleep() -> bool: return _broad_day() or _morning_already()

## the morning you'd wake up on, were you to sleep now
func night_ahead() -> Dictionary:
	var wakes := _wakes_at()
	return {"day": day + int(time_of_day >= wakes), "wakes": wakes}      # (to bed before sunrise: it's this one)

func night_passes(ahead: Dictionary) -> void:
	if _sleeping: return
	var morning := int(ahead.day)
	var wakes := float(ahead.wakes)
	_sleeping = true
	_night += 1
	var mine := _night
	Events.emit_event("hud_fade", {"on": true, "seconds": 1.2})
	await get_tree().create_timer(2.6).timeout
	if _night != mine:         # you left for the menu meanwhile: _wake_up() has seen to it
		return
	if weather != null: weather.sleep(maxf(morning + wakes - day - time_of_day, 0.0) * DAY_LENGTH)      # (it rained on while you slept)
	var today := day == morning
	day = morning
	seasons.move(day + 0.26, player.position, true)
	time_of_day = maxf(time_of_day, _wakes_at()) if today else _wakes_at()      # (never back in time)
	Game.time_of_day = time_of_day
	Events.emit_event("hud_fade", {"on": false, "seconds": 1.0})
	Events.emit_event("toast", {"text": "Good morning! Day %d. %s." % [day, seasons.date()]})
	_sleeping = false

## the hour a sleeper wakes: with the sun, late in winter
func _wakes_at() -> float:
	return clampf(seasons.sunrise() + 0.01, 0.2, 0.36)

func _on_play_world(d: Dictionary) -> void:
	if not d.get("newer_ok", false) and Game.is_newer(d.info) and ui != null:
		var go := d.duplicate()
		go["newer_ok"] = true
		_ask_newer(d.info, _on_play_world.bind(go), func() -> void: Game.opening = false)
		return
	if _ask_low(_on_play_world.bind(d), func() -> void: Game.opening = false): return
	if valley != null and valley.shown:
		if valley.leaving < 0.0:       # the way in: the camera glides down to the water while the menu goes
			valley.leaving = 0.0
			valley.going_to = d.info
			ui.leave_valley(1.1)
		return
	_start_world(d.info)

# ── playing together (net/, docs/design/MULTIPLAYER.md) ──
## opens this world to friends: "" or why not
func open_to_friends(my_name: String, port := Link.PORT) -> String:
	if world == null or player == null or company != null: return "There is no world open."
	var h := Host.new()
	add_child(h)
	var err := h.open(self, my_name, port)
	if err == OK:
		company = h
		return ""
	h.stop()
	h.queue_free()
	return "This computer wouldn't open port %d. Another game may be using it." % port

func close_to_friends() -> void:
	if not company is Host: return
	save_game()
	company.stop()
	company.queue_free()
	company = null

## goes into a friend's world; `done` hears "" or why it didn't work
func join_friend(address: String, my_name: String, port := Link.PORT, done := Callable()) -> void:
	stop_joining()
	var g := Guest.new()
	joining = g
	add_child(g)
	g.answered.connect(func(why: String) -> void:
		if joining != g: return
		if done.is_valid(): done.call(why)
		if why != "": stop_joining()
		else: _on_play_world.call_deferred({"info": g.info}))
	if g.join(self, my_name, address, port) != OK:
		stop_joining()
		if done.is_valid(): done.call("That doesn't look like an address.")

func stop_joining() -> void:
	if joining == null: return
	joining.link.stop()
	joining.queue_free()
	joining = null

func _on_company_lost(d: Dictionary) -> void:
	if not company is Guest: return
	_leave.call_deferred()
	if ui != null: ui.confirm.call_deferred(String(d.why), "All right", func() -> void: pass, false, Callable(), "")

## Highloam -- --host=<name>[:port] (debug/together.gd)
func _open_if_asked() -> void:
	var a := Together.asked("--host=")
	if a == "" or not Together.requested(): return
	var parts := a.split(":")
	var why := open_to_friends(parts[0], int(parts[1]) if parts.size() > 1 else Link.PORT)
	print("HOST: %s" % (why if why != "" else "open"))

func _on_quit_to_menu(_d: Dictionary) -> void:
	if (Game.state == Game.State.DEAD or (Game.state == Game.State.PAUSED and _unsaved)) and world != null and not save_game():
		_ignored_ms = -IGNORED_FOR            # (whoever stays is asked again)
		ui.confirm("Your disk is full, so your world can't be saved. What you've done since your last save (%s) would be lost." % _ago(), "Leave without saving", _leave, true, Callable(), "Stay")
		return
	_leave()

func _leave() -> void:
	_close_world()
	_start_valley()

func _on_setting_changed(d: Dictionary) -> void:
	if graphics_change != null and graphics_change.holds(d.key):
		return   # it shows "Applying graphics…" first, then applies it
	_apply_setting(d.key)

func _exit_tree() -> void:
	for id in _shot_tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	if _picture_task >= 0: WorkerThreadPool.wait_for_task_completion(_picture_task)
	_shot_tasks.clear()
	# (the window closed with a world open: whoever still works for these two in the background has to be done first, or it crashes)
	if towns != null: towns.stop()
	if burrows != null: burrows.stop()
	SaveRoom.stop()
	for pair in [["play_world", _on_play_world], ["quit_to_menu", _on_quit_to_menu], ["setting_changed", _on_setting_changed],
			["state_changed", _on_state_changed], ["sleep_requested", _on_sleep], ["company_lost", _on_company_lost]]:
		Events.off(pair[0], pair[1])

func _on_state_changed(d: Dictionary) -> void:
	# save when the game is paused (and so before quitting from the pause menu)
	if int(d.to) == Game.State.PAUSED:
		save_game()
		_ask_full.call_deferred()          # (once the pause screen is there)
		_take_world_picture()
	elif int(d.to) == Game.State.DEAD:
		_take_world_picture(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = what == NOTIFICATION_APPLICATION_FOCUS_IN
		if bool(Settings.get_value("battery_saver")) or valley != null:
			_apply_frame_cap()
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# an open screen first puts its crafting grid and cursor back in the inventory, so they are saved
		if ui != null and ui.has_method("close_container"):
			ui.close_container()
		save_game()

# ── sky, sun, fog ──
func _build_sky() -> void:
	env = WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	sky.sky_material = VoxelSky.new()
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
	e.fog_sky_affect = FOG_SKY_AFFECT
	e.fog_aerial_perspective = FOG_AERIAL
	env.environment = e
	add_child(env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_blur = 1.5
	add_child(sun)
	_apply_all_settings()

func _process(dt: float) -> void:
	Perf.flush()
	_update_dynamic_resolution(dt)
	if world == null:
		return
	if valley != null:
		_run_valley(dt)
		return
	if Game.simulating():
		Game.world_info.played = float(Game.world_info.get("played", 0.0)) + dt
		time_of_day += dt / DAY_LENGTH
		if time_of_day >= 1.0:
			time_of_day -= 1.0
			day += 1
		Game.time_of_day = time_of_day
		_autosave_t -= dt
		if _autosave_t <= 0.0:
			_autosave_t = AUTOSAVE_SECONDS
			save_game()
	var t := Perf.start()
	var ours := not Game.visiting()          # (in a friend's world the land's own life is the host's)
	if burrows != null and ours: burrows.update(dt, float(day) + time_of_day, dims == null or dims.dim == Dims.OVER)
	Perf.add("burrows", t)
	t = Perf.start()
	if player != null:
		world.update(player.position)
	Perf.add("world", t)
	# a torch or lava bucket in your hand lights the blocks around you
	if player != null and interaction != null:
		var lv := Interaction.hand_light_of(interaction.held_id()) if Game.state != Game.State.DEAD else 0
		if noonwells != null: lv = maxi(lv, noonwells.glass.level())
		world.set_hand_light(lv, player.position + Vector3(0, player.eye_height(), 0))
	if far != null and player != null:
		t = Perf.start()
		far.update(player.position, dims == null or dims.dim == Dims.OVER)
		Perf.add("far", t)
	if meadow != null and player != null:
		meadow.update(player.eye_position(), player, mobs.mobs if mobs != null else [])
	if seasons != null and player != null:
		seasons.move(float(day) + time_of_day, player.position, dims == null or dims.dim == Dims.OVER)
		seasons.tell(player.eye_position())
		rivers.tell(player.eye_position(), dims == null or dims.dim == Dims.OVER)
		fishes.overworld = dims == null or dims.dim == Dims.OVER
		fishes.today = day
		if Game.simulating() or Game.state == Game.State.LOADING: seasons.frost.update(dt, player, Game.state == Game.State.LOADING)
		Game.sun_time = seasons.sun_time(time_of_day)
	if weather != null:
		weather.overworld = dims == null or dims.dim == Dims.OVER
		weather.fire.today = float(day) + time_of_day
		weather.fire.scars = scars
		t = Perf.start()
		weather.update(dt, Game.simulating())
		Perf.add("weather", t)
		t = Perf.start()
		if trails != null and ours and weather.overworld and Game.simulating():
			trails.update(dt, player, mobs.mobs if mobs != null else [], float(day) + time_of_day)
		if scars != null and ours and weather.overworld and Game.simulating():
			scars.update(dt, float(day) + time_of_day)
		if skyglass != null and ours and weather.overworld and Game.simulating():
			skyglass.update(dt, _lights)
		Perf.add("land", t)
		t = Perf.start()
		if care != null: care.here = weather.overworld
		if care != null and ours and weather.overworld and Game.simulating():
			care.update(dt, float(day) + time_of_day)
		Perf.add("care", t)
		t = Perf.start()
		if towns != null: towns.here = weather.overworld
		if towns != null and ours and weather.overworld and Game.simulating():
			towns.update(dt, float(day) + time_of_day)
		Perf.add("towns", t)
		t = Perf.start()
		if works != null:
			works.here = weather.overworld
			if works.view != null and not works.here: works.view.show_sites(works, dt)
		if works != null and ours and weather.overworld and Game.simulating():
			works.update(dt, float(day) + time_of_day)
		Perf.add("works", t)
		t = Perf.start()
		if overgrowth != null: overgrowth.here = weather.overworld
		if overgrowth != null and ours and weather.overworld and Game.simulating():
			overgrowth.update(dt, float(day) + time_of_day)
		Perf.add("land", t)
		mobs.windy = weather.overworld
		if weather.overworld:
			var to := Breeze.heading(float(day) + time_of_day, world.world_seed, weather.storm.veer())
			if _wind_set: Breeze.turn(dt if Game.simulating() else 0.0, to)
			else: Breeze.set_out(to); _wind_set = true
		Breeze.tell(dt, weather.storm.wind if weather.overworld else Breeze.FAIR)
	_update_sky(dt if Game.simulating() else 0.0)
	if player != null and Game.state == Game.State.PLAYING:
		_update_biome(dt)
	_debug_t -= dt
	if _debug_t <= 0.0 and player != null:
		_debug_t = 0.25
		_update_hud_text()

var _wet := -1.0                      # how wet the open ground is, 0..1 (-1: whatever the weather is as the world opens)

var _lights := 0.0                    # how bright the polar lights are

func _update_sky(dt := 0.0) -> void:
	if sun == null:
		return
	var ang := (time_of_day - 0.25) * TAU     # 0.25 sunrise, 0.5 noon, 0.75 sunset
	var natural := NaturalLight.on()
	# over a world you play they go as over a real one (world/seasons.gd); the menu's valley has an evening of its own
	var to_sun := Vector3(cos(ang), sin(ang), NaturalLight.tilt()).normalized()
	var to_moon := -to_sun
	var h := sin(ang)
	if seasons != null:
		to_sun = seasons.sun_dir(time_of_day)
		if fishes != null: fishes.to_sun = to_sun
		to_moon = seasons.moon_dir(time_of_day)
		h = to_sun.y
	var day_k := smoothstep(-0.08, 0.25, h)
	Game.daylight = day_k
	var dusk: float = clamp(1.0 - abs(h) / 0.3, 0.0, 1.0)
	# one light: the sun by day, the moon by night
	var dir := to_sun if h >= 0.0 else to_moon
	sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if abs(dir.y) < 0.99 else Vector3.FORWARD)
	var sun_col := Color(1.0, lerp(0.62, 0.96, smoothstep(0.0, 0.35, h)), lerp(0.4, 0.9, smoothstep(0.0, 0.35, h)))
	sun.light_color = sun_col if h >= 0.0 else Color(0.55, 0.65, 0.95)
	# what falls, and how grey the sky is: the clouds close before the rain and break up after it
	var falls := weather.visible_rain() if weather != null else (valley.rain if valley != null else 0.0)
	var rain := weather.overcast() if weather != null else falls
	var bolt := weather.flash if weather != null else 0.0
	# the moon lights the night more when it's full (as in the web version)
	var moon_k := 1.0
	if seasons != null: moon_k = (0.25 + 0.75 * seasons.moon_lit()) * smoothstep(0.0, 0.2, to_moon.y)
	sun.light_energy = ((0.75 * smoothstep(-0.03, 0.1, h)) if h >= 0.0 else 0.25 * moon_k * smoothstep(-0.03, 0.12, -h)) * (1.0 - 0.6 * rain)
	var e := env.environment
	var mat := e.sky.sky_material as VoxelSky
	# the sun, the moon (opposite it) and the stars, which turn with the night and hide behind rain
	mat.sun_dir = to_sun
	mat.moon_dir = to_moon
	mat.sun_alpha = 1.0 - rain * 0.8
	# golden low down, pale yellow-white when high (like the sunlight itself)
	mat.sun_color = Color(1.0, lerpf(0.72, 0.96, smoothstep(0.0, 0.35, h)), lerpf(0.45, 0.8, smoothstep(0.0, 0.35, h)))
	mat.moon_alpha = 1.0 - rain * 0.8
	mat.rainbow = weather.storm.rainbow(h) if weather != null and weather.overworld and natural and not weather.snowing() else 0.0
	var fair := weather != null and weather.overworld and natural
	# (an evening's sign: near a pole the winter sun hangs that low from noon on)
	var red := weather.storm.red_dusk(h, time_of_day > 0.5) * smoothstep(0.57, 0.64, time_of_day) if fair else 0.0
	mat.moon_ring = weather.storm.moon_ring(h, weather.snowing()) if fair else 0.0
	if fair: weather.told(red, mat.moon_ring, dt)
	_lights = Skyglass.lights(seasons, time_of_day, 1.0 - smoothstep(0.1, 0.6, rain)) if weather != null and weather.overworld else 0.0
	mat.lights = _lights
	mat.star_alpha = clampf(-h * 3.0, 0.0, 1.0) * (1.0 - rain)
	mat.star_spin = ang
	mat.star_axis = -seasons.star_pole() if seasons != null else Vector3(0, 0, 1)
	var top := Color(0.012, 0.02, 0.06).lerp(Color(0.32, 0.55, 0.92), day_k)
	var hor := Color(0.04, 0.06, 0.13).lerp(Color(0.68, 0.80, 0.95), day_k).lerp(Color(1.0, 0.55, 0.3), dusk * 0.5)
	# overcast in rain: the sky greys over; lightning lights it up for a moment
	var grey := Color(0.36, 0.39, 0.44) * lerpf(0.15, 1.0, day_k)
	top = top.lerp(grey * 0.85, rain * 0.75).lerp(Color(0.85, 0.88, 1.0), bolt * 0.6)
	hor = hor.lerp(grey, rain * 0.7).lerp(Color(0.9, 0.92, 1.0), bolt * 0.6)
	var nl := {}
	if natural:
		nl = NaturalLight.at(h, rain, moon_k, bolt, red)
		sun.light_color = nl.sun
		sun.light_energy = nl.energy
		top = nl.top
		hor = nl.horizon
	var veil := weather.veil(day_k) if weather != null else Color(0, 0, 0, 0)
	if veil.a > 0.0:
		top = top.lerp(veil * 1.02, veil.a * 0.96)
		hor = hor.lerp(veil, veil.a)
		if natural:
			nl.top = top
			nl.horizon = hor
			nl.shade = (nl.shade as Color).lerp(veil * 0.62, veil.a * 0.55)
	mat.veil = veil
	mat.sky_top_color = top
	mat.sky_horizon_color = hor
	var over := dims == null or dims.dim == Dims.OVER
	var clock := (float(day) + time_of_day) * DAY_LENGTH
	mat.natural = natural and over
	if natural:
		if over:
			CloudSky.tell(mat, player.eye_position() if player != null else (valley.eye() if valley != null else Vector3(0, 60, 0)), clock, world.world_seed, rain, h, mat.sun_dir, nl, weather.storm.front() if weather != null else 0.0)
		CloudSky.shade_land(over, clock, world.world_seed, rain, h, mat.sun_dir)
	elif CloudSky._land.w != 0.0:
		CloudSky.shade_land(false, 0.0, 0, 0.0, 0.0, Vector3.UP)
	# below the horizon the sky matches the horizon, so the far edge of the world fades into it
	mat.ground_horizon_color = hor
	mat.ground_bottom_color = hor
	e.ambient_light_energy = lerp(0.15, 0.8, day_k)
	e.fog_light_color = hor
	# terrain's own ambient light (it ignores the engine's): bright blue-white by day, dim blue at night
	var amb := Color(0.03, 0.04, 0.075).lerp(Color(0.40, 0.44, 0.52), day_k).lerp(Color(0.42, 0.33, 0.3), dusk * 0.3)
	amb = amb * (1.0 - 0.3 * rain) + Color(0.5, 0.52, 0.6) * bolt * 0.8
	if natural:
		amb = nl.shade
	world.set_ambient(amb)
	# the ground gets wet within half a minute of rain and dries over two
	var pouring := falls > 0.3 and not (weather != null and weather.snowing())
	_wet = float(pouring) if _wet < 0.0 else move_toward(_wet, float(pouring), dt / (25.0 if pouring else 120.0))
	world.set_wet(_wet if natural and over else 0.0)
	NaturalLight.tell(float(nl.night) if natural and over else 0.0, _wet if natural and over else 0.0, falls if natural and over else 0.0,
		Dims.UNDER_LIGHT if natural and dims != null and dims.dim == Dims.EMBER else Vector4.ZERO)
	# underwater: thick blue fog close by
	var fog_far := float(world.render_distance * Blocks.CS)
	var far_reach := far.reach() if far != null else 0.0
	if player != null and player.head_in_water:
		# and in a Drowned Hollow brown-green, so you see half as far
		var mk := hollows.murk(player.position) if hollows != null else 0.0
		var clear := water_gear.sight() if water_gear != null else 1.0   # the Warden's Lantern and Mireplate push it back
		e.fog_light_color = Color(0.08, 0.22, 0.45).lerp(Color(0.085, 0.115, 0.05), mk) * lerpf(1.0, 1.25, minf(1.0, clear - 1.0))
		e.fog_depth_begin = 0.0
		e.fog_depth_end = lerpf(18.0, 12.0, mk) * clear
		e.fog_density = 1.0
		# all water colour, on every renderer: aerial perspective (Vulkan, DirectX and Metal only; OpenGL has
		# none) took 40% of the fog's colour from the sky, so the water looked paler and greener there than on
		# OpenGL; and the sky seen up through the surface is fully fogged on both
		e.fog_aerial_perspective = 0.0
		e.fog_sky_affect = 1.0
	else:
		e.fog_aerial_perspective = FOG_AERIAL
		e.fog_sky_affect = 0.0 if natural and over else FOG_SKY_AFFECT   # (the natural sky has its own haze)
		# far terrain carries the land on past the loaded chunks: the fog ends at its edge instead
		var reach := far_reach if far_reach > 0.0 else fog_far
		# (with the natural light the blue haze fills the distance, so the fog that hides the edge can start late)
		e.fog_depth_begin = lerpf(reach * 0.55 if natural and over else fog_far * 0.5, fog_far * 0.15, falls)
		e.fog_depth_end = reach * lerpf(0.95, 0.6, falls)
		if veil.a > 0.0:
			e.fog_depth_begin = Weather.sight(e.fog_depth_begin, veil.a) * lerpf(1.0, 0.06, veil.a)
			e.fog_depth_end = Weather.sight(e.fog_depth_end, veil.a)
		e.fog_density = 1.0 if Settings.get_value("fog") else 0.0
	# at dawn and dusk the fog warms toward the sun, so the land's far edge matches the sky's glow there
	# (only while the sun, not the moon, is the light; only in the overworld, and not under water)
	e.fog_sun_scatter = (0.3 * Weather.dusk_glow(h) * (1.0 - 0.8 * rain)) if (over and h >= 0.0 and not (player != null and player.head_in_water)) else 0.0
	if dims != null:
		dims.apply_sky(env, sun, world, player)
	var above := over and not (player != null and player.head_in_water)
	Air.tell(e, natural and above, mat.sky_top_color, mat.sun_dir, mat.sun_color if natural else sun.light_color, mat.sun_alpha,
		Air.mist(h, time_of_day < 0.5, day, weather.damp if weather != null else 0.0))
	if shafts != null:
		shafts.update(h, 1.0 - rain if natural and above else 0.0, sun.light_color)
	# the reflective water mirrors the sky as it's drawn now (a dimension's own sky included)
	world.set_sky_colors(mat.sky_top_color, mat.sky_horizon_color)
	# the lite terrain shaders and far terrain light the sun per vertex
	var sc := sun.light_color.srgb_to_linear() * (sun.light_energy if sun.visible else 0.0)
	# with shadows off, soften the low sun so sun-facing sides don't glow at dawn and dusk (near and far
	# terrain alike, so they still match; with shadows on, the far terrain keeps the full sun, as the shaded
	# near terrain does beyond its shadow range)
	if world.lite and (dims == null or dims.dim == Dims.OVER):
		sc *= VoxelWorld.low_sun_scale(h)
	world.set_sun(sun.global_transform.basis.z, sc)
	if far != null:
		far.set_lighting(amb, float(Settings.get_value("brightness")), sun.global_transform.basis.z, sc, hor)

# ── settings ──
func _apply_all_settings() -> void:
	for k in ["render_distance", "shadows", "ssao", "glow", "render_scale", "vsync", "fps_cap", "brightness", "anti_aliasing", "shadow_softness", "lighting"]:
		_apply_setting(k)

## On a Retina / high-DPI screen the window has 2× (or more) the pixels in each direction; unless the player
## asks for full-density 3D, the world is drawn at normal density (a quarter of the work) and scaled up,
## while menus and the HUD stay sharp.
func _apply_render_scale() -> void:
	var screen_scale := Settings.screen_scale(DisplayServer.window_get_current_screen())
	# Windows' 125% / 150% scaling would mean a blurry fractional upscale: there the world is drawn at full
	# density below 200%
	var lower := screen_scale >= (2.0 if OS.get_name() == "Windows" else 1.01)
	_dpi_factor = 1.0 if Settings.get_value("hidpi_3d") or not lower else 1.0 / screen_scale
	var s := float(Settings.get_value("render_scale")) * _dpi_factor * _dyn_scale
	var vp := get_viewport()
	vp.scaling_3d_scale = clampf(s, 0.25, 1.0)
	_apply_sharpen()

## 8a: while the 3D image is drawn below the window's resolution, sharpen it as it is scaled up: FSR 1 on
## Forward+ (Vulkan, DirectX 12, Metal), the sharpen pass on OpenGL, which has no FSR. Off, or at 100%, the
## plain bilinear scaling of the project settings, as before 8a. And where render scale or dynamic resolution made the
## picture coarser than the screen setting alone, its stair-stepped edges are smoothed (SharpenLayer), on every renderer
## unless FSR is at work.
func _apply_sharpen() -> void:
	var vp := get_viewport()
	var on := bool(Settings.get_value("sharpen"))
	var below := vp.scaling_3d_scale < 0.999
	var coarse: bool = Settings.mends and below and float(Settings.get_value("render_scale")) * _dyn_scale < 0.999      # (more than the screen's density alone)
	if not Settings.opengl_srgb:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if on and below else int(ProjectSettings.get_setting("rendering/scaling_3d/mode", 0))
		vp.fsr_sharpness = FSR_SHARPNESS
	if sharpen:
		sharpen.update(on and Settings.opengl_srgb, vp.scaling_3d_scale, coarse and (Settings.opengl_srgb or not on))

## FSR 1's sharpness: 0 is the sharpest, 2 the softest; Godot's default is 0.2
const FSR_SHARPNESS := 0.2
const GLOW_LEVELS := [0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0]   # Godot's default glow levels 1-7

## 8c: the anti-aliasing setting on the viewport, limited to what this renderer has (Settings.aa_choices)
func _apply_aa() -> void:
	var vp := get_viewport()
	var v := Settings.effective_aa(String(Settings.get_value("anti_aliasing")), Settings.opengl_srgb)
	vp.msaa_3d = Viewport.MSAA_2X if v == "msaa2" else (Viewport.MSAA_4X if v == "msaa4" else Viewport.MSAA_DISABLED)
	if not Settings.opengl_srgb:
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if v == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.use_taa = false   # TAA isn't offered (see Settings.aa_choices); this clears it if something set it
	if world: world.set_alpha_coverage(vp.msaa_3d != Viewport.MSAA_DISABLED)

var _draw_from := 0
var _defer_from := 0

## runs first among a physics tick's deferred calls, and queues one that runs last
func _tick_ended() -> void:
	_defer_from = Perf.start()
	(func() -> void: Perf.add("deferred", _defer_from)).call_deferred()

## dynamic resolution: keep the frame rate up by trading 3D resolution, between 50% and 100% of the setting
func _update_dynamic_resolution(dt: float) -> void:
	_dpi_t -= dt
	if _dpi_t <= 0.0:
		_dpi_t = 2.0
		var before := _dpi_factor
		_apply_render_scale()    # the window may have moved to another screen
		if before != _dpi_factor: return
	if not Settings.get_value("dynamic_resolution") or not Game.is_playing():
		return
	_dyn_t -= dt
	if _dyn_t > 0.0:
		return
	var fps := Engine.get_frames_per_second()
	var ceiling := dyn_res_ceiling(frame_cap(int(Settings.get_value("fps_cap")), bool(Settings.get_value("battery_saver")), _focused), bool(Settings.get_value("vsync")),
		DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen()))
	var floor_k := dyn_res_floor(float(Settings.get_value("render_scale")) * _dpi_factor, DisplayServer.window_get_size().y)
	if fps < ceiling * 0.92 and _dyn_scale > floor_k + 0.001:
		_dyn_scale = maxf(floor_k, _dyn_scale - 0.1)
		_dyn_t = 1.0
		_apply_render_scale()
	elif fps >= ceiling - 1.5 and _dyn_scale < 1.0:
		_dyn_scale = min(1.0, _dyn_scale + 0.05)
		_dyn_t = 3.0
		_apply_render_scale()
	else:
		_dyn_t = 1.0

## the frame rate dynamic resolution aims for: 60, or less when the frame cap or V-Sync on a slower screen
## stops the game going faster (a 30 cap, a 50 Hz screen), so the scale can climb back once frames are quick
## enough instead of waiting for a rate the cap never allows
## how far (in chunks from the player's) terrain keeps the full, shadow-receiving shaders for a shadows setting;
## past it shadows have faded out, so chunks there use the cheaper lite shaders (world.lite_beyond). A chunk n
## away has its nearest edge (n - 1) × 16 blocks off, so the ring reaches one chunk past the shadow distance.
static func lite_ring(shadows: String) -> int:
	if shadows == "off":
		return -1
	return ceili(shadow_distance(shadows) / 16.0) + 1

## how far from the camera creatures still cast a shadow: the shadow distance (past it the sun's shadow map
## doesn't reach, but Godot still draws far casters into it: about 1.5 draw calls and 1,700 primitives a mob, 7e).
## -1 when shadows are off.
static func mob_shadow_range(shadows: String) -> float:
	return -1.0 if shadows == "off" else shadow_distance(shadows)

## 8d: shadow softness. Normal is today's shadows (blur 1.5, the project's filter quality); Soft also raises
## the filter quality (more taps, so softer edges without banding). OpenGL knows no blur: there the filter alone makes
## the three (one tap, five, thirteen)
static func shadow_blur(softness: String) -> float:
	return {"sharp": 0.6, "soft": 3.0}.get(softness, 1.5)

static func shadow_filter_quality(softness: String, compat: bool) -> int:
	var base := int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", RenderingServer.SHADOW_QUALITY_SOFT_LOW))
	if softness == "real" and not compat:
		return maxi(base, RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	if softness == "soft" or softness == "real":
		return maxi(base, RenderingServer.SHADOW_QUALITY_SOFT_HIGH if compat else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	if softness == "sharp" and compat:
		return RenderingServer.SHADOW_QUALITY_HARD
	return base

static func shadow_distance(shadows: String) -> float:
	return {"low": 48.0, "high": 96.0, "ultra": 160.0, "real": 160.0}.get(shadows, 64.0)

## 8e: the frame cap in effect: the player's cap (0 = none), or with the battery saver 30 (or the player's
## lower cap) and 15 while the window isn't focused. Only frames are capped: the 60 Hz world tick, audio and
## everything else carry on. 15 is the floor because the project allows 5 physics steps a frame
## (max_physics_steps_per_frame): at 10 fps the world would need 6 and fall behind real time.
static func frame_cap(cap: int, battery_saver: bool, focused: bool) -> int:
	if not battery_saver:
		return cap
	if not focused:
		return BACKGROUND_FPS
	return SAVER_FPS if cap <= 0 or cap > SAVER_FPS else cap

const SAVER_FPS := 30
const BACKGROUND_FPS := 15
var _focused := true

func _apply_frame_cap() -> void:
	var cap := frame_cap(int(Settings.get_value("fps_cap")), bool(Settings.get_value("battery_saver")), _focused)
	if valley != null:      # nobody needs more behind a menu
		var most := 60 if _focused else 30
		cap = most if cap <= 0 else mini(cap, most)
	Engine.max_fps = cap

## the lowest dynamic factor allowed: never below half, and never so low that the world is drawn with fewer than
## DYN_MIN_LINES rows (unless the base scale is already below that). On a Retina Mac the world is already drawn at
## half density, so the old fixed floor of 0.5 took a 1840-row window down to 460 rows: the "pixel mess" the
## player saw in the 1.0.10 play-test, worse still on Low (render scale 0.8). base is render scale x DPI factor.
const DYN_MIN_LINES := 720
static func dyn_res_floor(base: float, window_h: int) -> float:
	if base <= 0.0 or window_h <= 0:
		return 0.5
	return clampf(float(DYN_MIN_LINES) / (base * float(window_h)), 0.5, 1.0)

static func dyn_res_ceiling(cap: int, vsync: bool, refresh: float) -> float:
	var c := 60.0
	if cap > 0:
		c = minf(c, float(cap))
	if vsync and refresh >= 20.0:
		c = minf(c, refresh)
	return c

static func mesh_opts() -> Dictionary:
	return {"smooth": Settings.get_value("smooth_lighting"), "ao": true, "fancy": true, "simple": not Settings.get_value("fancy_leaves")}

func _apply_setting(key: String) -> void:
	var v = Settings.get_value(key)
	match key:
		"render_distance":
			if world: world.render_distance = mini(int(v), MenuValley.DISTANCE) if valley != null else int(v)
		"far_terrain":
			if far: far.set_mode(String(v))
		"sim_distance":
			pass
		"batch_far":
			if world: world.set_batch_far(bool(v))
		"shadows":
			_check_valley.call_deferred()
			if sun:
				sun.shadow_enabled = v != "off"
				# OpenGL draws a shadow-casting sun in its own pass; the terrain, water and mob shaders adjust for it
				RenderingServer.global_shader_parameter_set("sun_additive", Settings.opengl_srgb and v != "off")
				sun.directional_shadow_max_distance = shadow_distance(String(v))
				# Realistic: a shadow is sharp where it begins and softens with distance, as the sun is a disc (Forward+).
				# Keep it small: at 0.15 a tree's shadow is a faint smear, at 0.6 there is none
				sun.light_angular_distance = 0.05 if v == "real" else 0.0
				RenderingServer.directional_soft_shadow_filter_set_quality(shadow_filter_quality("real" if v == "real" else String(Settings.get_value("shadow_softness")), Settings.opengl_srgb))
				# each split draws the world again for the shadow map: two are plenty over Low's short reach
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if v == "low" else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				RenderingServer.directional_shadow_atlas_set_size({"low": 2048, "high": 4096, "ultra": 8192, "real": 8192}.get(v, 2048), true)
			if world:
				world.set_lite(v == "off")
				world.set_lite_beyond(lite_ring(String(v)))
			if mobs:
				mobs.shadow_range = mob_shadow_range(String(v))
		"ssao":
			# (Godot's own SSAO changed nothing you could see: our shaders light themselves, ambient_light_disabled.
			# Since 1.2.0 the setting is our own pass, world/contact_shade.gd.)
			if contact: contact.visible = bool(v)
		"glow":
			if env:
				# On OpenGL (Compatibility) the tonemap seems to ride on the glow post pass: with glow off, Filmic was
				# skipped and the whole picture washed out (Mike's glow_pair capture). There, "off" keeps the pass
				# with no glow in it: one small level at zero strength.
				var on := bool(v)
				var keep_pass := not on and Settings.opengl_srgb
				env.environment.glow_enabled = on or keep_pass
				env.environment.glow_intensity = 0.4 if on else 0.0
				env.environment.glow_bloom = 0.05 if on else 0.0
				for i in 7:
					env.environment.set_glow_level(i, (1.0 if i == 0 else 0.0) if keep_pass else GLOW_LEVELS[i])
		"anti_aliasing":
			_apply_aa()
		"sharpen":
			_apply_sharpen()
		"lighting":
			if env: NaturalLight.finish(env.environment)
		"color_look":
			if sharpen: sharpen.set_look(String(v))
		"shadow_softness":
			if sun: sun.shadow_blur = shadow_blur(String(v))
			RenderingServer.directional_soft_shadow_filter_set_quality(shadow_filter_quality("real" if Settings.get_value("shadows") == "real" else String(v), Settings.opengl_srgb))
		"render_scale", "hidpi_3d", "dynamic_resolution":
			if key == "dynamic_resolution" and not v:
				_dyn_scale = 1.0
			_apply_render_scale()
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v else DisplayServer.VSYNC_DISABLED)
		"fps_cap", "battery_saver":
			_apply_frame_cap()
		"particles":
			if weather: weather.apply_settings()   # chips and mob effects read it as they spawn
		"brightness":
			if world: world.set_brightness(float(v))
		"light_shafts":
			if shafts: shafts.on = bool(v)
		"surfaces":
			if world: world.set_surfaces(String(v))
		"meadow":
			if meadow != null:
				meadow.set_mode(String(Settings.get_value("meadow")))
		"clouds":
			if weather: weather.apply_settings()
		"texture_filter":
			if world: world.set_texture_filter(String(v))
		"menu_scene":
			_check_valley()
		"water_quality":
			if world: world.set_water_quality(String(v), Settings.opengl_srgb)
		"anisotropy":
			Settings.apply_anisotropy(get_viewport())   # at once where the engine allows it, else at the next start
		"smooth_lighting", "fancy_leaves":
			if world:
				world.mesh_opts = mesh_opts()
				for c in world.chunks.values(): (c as Chunk).dirty = true

# ── input that isn't movement or building ──
func _unhandled_input(event: InputEvent) -> void:
	if (world == null or valley != null) and _bench == null and PlaytestCapture.enabled() and event is InputEventKey and event.pressed and event.keycode in [KEY_B, KEY_F9, KEY_T]:
		# playtest builds only, on the title screen: B (or F9) measures every preset, T has the game play itself
		_bench = TestRun.new(self) if event.keycode == KEY_T else Bench.speed_test(self)
		add_child(_bench)
		return
	if world == null or not Game.is_playing():
		return
	if event.is_action_pressed("debug"):
		debug_on = not debug_on
		Events.emit_event("hud_debug", {"visible": debug_on, "text": ""})
		_update_hud_text()
	elif event.is_action_pressed("chat") and Game.state == Game.State.PLAYING and Game.together:
		get_viewport().set_input_as_handled()
		Events.emit_event("chat_asked")
	elif event.is_action_pressed("hide_hud"):
		hud_hidden = not hud_hidden
		Events.emit_event("hud_hidden", {"hidden": hud_hidden})
	elif event.is_action_pressed("screenshot"):
		_screenshot()

## F2: the image is read back here and encoded on a worker thread (a 2560 px PNG took long enough on the main
## thread to show as a hitch); shots in a burst share one toast with a count
func _screenshot() -> void:
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var name := "highloam-%s-%03d.png" % [Time.get_datetime_string_from_system().replace(":", "-"), Time.get_ticks_msec() % 1000]
	var path := "user://screenshots/" + name
	for id in _shot_tasks.duplicate():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_shot_tasks.erase(id)
	_shot_tasks.append(WorkerThreadPool.add_task(func() -> void: img.save_png(path), false, "screenshot"))
	var now := Time.get_ticks_msec()
	_shots_in_burst = _shots_in_burst + 1 if now - _last_shot_ms < 5000 else 1
	_last_shot_ms = now
	var text := ("Screenshot saved: screenshots/" + name) if _shots_in_burst == 1 else ("%d screenshots saved in screenshots/" % _shots_in_burst)
	Events.emit_event("toast", {"text": text, "key": "screenshot"})

## the picture on the world's card, and the one out of focus behind the pause menu (or behind the end of a life, which isn't
## what you want on the card): one frame without the interface or your hands. The frame is
## read back here; the rest happens on a worker thread
func _take_world_picture(for_card := true) -> void:
	if world == null or valley != null or player == null or view == null or ui == null or DisplayServer.get_name() == "headless": return
	if _picture_task >= 0:
		if not WorkerThreadPool.is_task_completed(_picture_task): return
		WorkerThreadPool.wait_for_task_completion(_picture_task)
		_picture_task = -1
	var to := WorldPicture.path(String(Game.world_info.get("id", "none")))
	await RenderingServer.frame_pre_draw          # (everything has had its say about what shows: this is the last word)
	if world == null or valley != null or view == null: return    # (left the world in the very frame it was paused)
	var away: Array[Node3D] = [view._fp, interaction._outline]
	var was: Array[bool] = [away[0].visible, away[1].visible]
	for n in away: n.visible = false
	ui.root.modulate.a = 0.0
	await RenderingServer.frame_post_draw
	ui.root.modulate.a = 1.0
	for i in 2:
		if is_instance_valid(away[i]): away[i].visible = was[i]
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty(): return
	_picture_task = WorkerThreadPool.add_task(func() -> void:
		ui.set_pause_view.call_deferred(WorldPicture.soft(img))
		if for_card: WorldPicture.store(img, to), false, "world picture")

## the biome under the player (-1 while its chunk isn't loaded)
func biome_here() -> int:
	var p := player.position
	var c: Chunk = world.get_chunk(floori(p.x / 16.0), floori(p.z / 16.0))
	if c == null or c.stage != Chunk.Stage.READY:
		return -1   # a generating chunk's arrays are being replaced on a worker thread
	return c.biome[(floori(p.x) & 15) + (floori(p.z) & 15) * 16]

static func biome_name(b: int) -> String:
	if b < 0:
		return ""
	if b == Dims.BIOME_EMBER or b == Dims.BIOME_SKY:
		return Dims.display_name(Dims.EMBER if b == Dims.BIOME_EMBER else Dims.SKY)
	return WorldGen.BIOME_NAMES[b] if b < WorldGen.BIOME_NAMES.size() else str(b)

## the biome's name shows when you walk into a new one (as in the web version), once you've been in it
## for two checks a second apart, so a border or a narrow river doesn't flash names back and forth.
## Not on arrival (a world or a dimension) and not in the other dimensions (each is one biome).
var _biome_t := 0.0
var _biome_shown := -1
var _biome_seen := -1

func _update_biome(dt: float) -> void:
	_biome_t -= dt
	if _biome_t > 0.0:
		return
	_biome_t = 1.0
	if dims != null and dims.dim != Dims.OVER:
		_biome_shown = -1
		return
	var b := biome_here()
	if b < 0:
		return
	if _biome_shown < 0:
		_biome_shown = b
		_biome_seen = b
		return
	if b != _biome_shown and b == _biome_seen:
		_biome_shown = b
		Events.emit_event("biome_entered", {"name": biome_name(b), "biome": b})
	_biome_seen = b

## the date and how far north you are, under the coordinates
func _date_line() -> String:
	if seasons == null or not seasons.over: return ""
	return "\n" + seasons.date() + (" · " + Globe.degrees(seasons.lat) if Globe.known() else "")

func _update_hud_text() -> void:
	var p := player.position
	var facing: String = ["north", "west", "south", "east"][posmod(roundi(player.yaw / (PI / 2)), 4)]
	var clock := "%02d:%02d" % [int(fmod(time_of_day * 24.0, 24.0)), int(fmod(time_of_day * 1440.0, 60.0))]
	Events.emit_event("hud_info", {"coords": "%d, %d, %d · facing %s\nDay %d · %s%s" % [floori(p.x), floori(p.y), floori(p.z), facing, day, clock, _date_line()], "world": Game.world_info.get("name", ""), "day": day})
	if not debug_on:
		return
	var biome := biome_name(biome_here())
	var t := interaction.target
	var lines := [
		"Highloam %s · %d fps · %s · %s" % [ProjectSettings.get_setting("application/config/version"), Engine.get_frames_per_second(), Settings.current_api_name(), RenderingServer.get_video_adapter_name()],
		"XYZ %.2f %.2f %.2f · facing %s" % [p.x, p.y, p.z, facing],
		"Chunk %d %d · biome %s · %d chunks loaded · %d jobs" % [floori(p.x / 16.0), floori(p.z / 16.0), biome, world.chunks.size(), world.pending_jobs()],
		"Day %d %s · %s" % [day, clock, "flying" if player.flying else ("in water" if player.in_water else ("on ground" if player.on_ground else "in air"))],
		"Draw calls %d · objects %d · %dx%d at %d%%" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), get_viewport().size.x, get_viewport().size.y, roundi(get_viewport().scaling_3d_scale * 100.0)],
		"Frame ms, worst in the last second: whole frame %.1f (drawing included) · physics %.1f\nAverage ms: %s" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Perf.text()],
	]
	if not t.is_empty():
		lines.append("Looking at %s %d %d %d" % [Blocks.names[int(t.id)], t.pos.x, t.pos.y, t.pos.z])
	Events.emit_event("hud_debug", {"visible": true, "text": "\n".join(lines)})
