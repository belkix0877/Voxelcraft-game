class_name TestRun
extends Node
## Playtest builds only: the game plays itself for about ten minutes and says what it found. T on the title screen, or
##     Highloam -- --test-run            (on a Mac: Highloam.app/Contents/MacOS/Highloam -- --test-run)
## It opens throwaway worlds of its own and plays through the same keys as a player: walks, digs, builds, opens the screens,
## fights a night out, goes through a year, falls through the ice, saves and opens again, then travels: the pole, a
## Noonwell, the Emberdeep, Skyreach. Every step says OK or LOOK HERE, with its frame times, and leaves pictures. All of it is in
## playtest_shots/test_run_<date>/. Your worlds and settings stay as they are. The mouse is left alone, so you can use the
## computer meanwhile, as long as the window can be seen (nothing is drawn, or measured, in a hidden one).
## --test-run=year,ice plays only those parts (PARTS); --test-run=strong (strong:zombie; strong:zombie:2, the third nearest) only when asked for: the higher named beasts, each fought
## by somebody who just swings and by somebody who steps out of the way; --test-run=long (long:20) plays an hour, or so many minutes,
## in one world, round after round, and says what creeps up (Census); --test-run=pad plays what 1.4 brought with a controller alone; --test-run=fire sets a forest alight just before a storm; --blind draws only the pictures, for a computer without a graphics card.

const PARTS := ["start", "build", "screens", "village", "night", "beast", "year", "ice", "again", "fly", "pole", "well", "ember", "sky"]
const HOME_PARTS := 9              # so many of them in the first world (Survival), the rest in the second (Creative)
const SLOW := 100.0                # ms: a frame this long is felt
const HOUR_CAP := 90.0             # seconds nothing may take longer than

static var on := false             # one is running: the mouse isn't caught and the game doesn't pause behind other windows

var main: Node
var parts: PackedStringArray = PackedStringArray(PARTS)
var folder := ""
var lines: PackedStringArray = []
var wrong := 0
var note: Label
var p: Player
var _n := 0
var _times: PackedFloat32Array = []
var _slow: PackedStringArray = []
var _prev := 0
var _timing := false
var _worlds: PackedStringArray = []      # the throwaway worlds, to be deleted
var _said: PackedStringArray = []        # what the game told the player since the step began
var _died := ""
var _hurt := {}                          # what hurt you since the step began, and how much

static func requested() -> bool:
	return PlaytestCapture.enabled() and _arg() != ""

static func _arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--test-run" or a.begins_with("--test-run="): return a
	return ""

static func _blind() -> bool:
	return "--blind" in OS.get_cmdline_user_args()

func _init(m: Node) -> void:
	main = m
	var a := _arg()
	if a.contains("="): parts = a.get_slice("=", 1).split(",", false)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	on = true
	RenderingServer.render_loop_enabled = not _blind()
	var layer := CanvasLayer.new()
	layer.layer = 121
	note = Label.new()
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 110)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 16)
	note.add_theme_constant_override("outline_size", 6)
	note.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.text = "Test run: starting…"
	layer.add_child(note)
	add_child(layer)
	Events.on("toast", _on_toast)
	Events.on("player_died", _on_died)
	Events.on("player_hurt", _on_hurt)
	_run.call_deferred()

func _exit_tree() -> void:
	on = false
	Events.off("toast", _on_toast)
	Events.off("player_died", _on_died)
	Events.off("player_hurt", _on_hurt)

func _on_toast(d: Dictionary) -> void:
	_said.append(String(d.get("text", "")))

func _on_died(d: Dictionary) -> void:
	_died = String(d.get("cause", "?"))

func _on_hurt(d: Dictionary) -> void:
	var c := String(d.get("cause", "?"))
	_hurt[c] = snappedf(float(_hurt.get(c, 0.0)) + float(d.get("amount", 0.0)), 0.1)

func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _timing and _prev > 0:
		var ms := (now - _prev) / 1000.0
		_times.append(ms)
		if ms > SLOW: _slow.append("%.0f ms (%s)" % [ms, PlaytestCapture._top_systems()])
	_prev = now

# ── the report ──
func say(s: String) -> void:
	print(s)
	lines.append(s)
	var f := FileAccess.open(folder + "/report.txt", FileAccess.WRITE)      # (as it goes, so a crash leaves what was found)
	if f != null: f.store_string("\n".join(lines) + "\n")

func check(what: String, ok: bool, more := "") -> bool:
	if not ok: wrong += 1
	say("  %s  %s%s" % ["OK       " if ok else "LOOK HERE", what, (": " + more) if more != "" else ""])
	return ok

func begin(what: String) -> void:
	say("")
	say(what.to_upper())
	note.text = "Test run: %s. The game plays by itself; leave this window where it can be seen." % what
	_said.clear()
	_hurt.clear()
	_times.clear()
	_slow.clear()
	_prev = 0
	_timing = true

func finish() -> void:
	_timing = false
	if _times.is_empty(): return
	var t := _times.duplicate()
	t.sort()
	var sum := 0.0
	for x in t: sum += x
	say("  frames: %d, %.0f fps, middle %.1f ms, worst 1%% %.1f, worst %.0f%s" % [t.size(), 1000.0 * t.size() / maxf(sum, 0.1), t[t.size() / 2], t[int(t.size() * 0.99)], t[-1],
		("; felt: " + ", ".join(_slow.slice(0, 6)) + (" and %d more" % (_slow.size() - 6) if _slow.size() > 6 else "")) if not _slow.is_empty() else ""])

## a picture, without the line about the test run. What it takes isn't counted against the game
func shot(what: String) -> void:
	if DisplayServer.get_name() == "headless": return
	var was := _timing
	_timing = false
	await _seen()
	note.visible = false
	RenderingServer.render_loop_enabled = true
	if _blind(): await frames(3)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	note.visible = true
	RenderingServer.render_loop_enabled = not _blind()
	if img != null and not img.is_empty():
		_n += 1
		var s := PlaytestCapture.saved_size(img.get_width(), img.get_height())
		if s.x != img.get_width(): img.resize(s.x, s.y, Image.INTERPOLATE_BILINEAR)
		var file := "%02d_%s.jpg" % [_n, what.replace(" ", "_")]
		img.save_jpg(folder + "/" + file, 0.85)
		say("  picture %s" % file)
	await frames(2)
	_prev = 0
	_timing = was

func _seen() -> void:
	var t0 := Time.get_ticks_msec()
	while not DisplayServer.window_can_draw() and Time.get_ticks_msec() - t0 < 20000:
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_move_to_foreground()
		await frames(20)

# ── a player's hands ──
func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func wait(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second): await get_tree().physics_frame

func until(what: Callable, cap := HOUR_CAP) -> bool:
	var t0 := Time.get_ticks_msec()
	while not what.call():
		if Time.get_ticks_msec() - t0 > cap * 1000.0: return false
		await get_tree().process_frame
	return true

func press(action: String, down: bool) -> void:
	if action in ["move_forward", "move_left", "move_back", "sprint", "jump", "sneak", "attack"]:      # (what is held down; a made-up event lets go of the others)
		if down: Input.action_press(action)
		else: Input.action_release(action)
		return
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	Input.parse_input_event(e)

func tap(action: String) -> void:
	press(action, true)
	await wait(0.06)
	press(action, false)
	await wait(0.06)

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)

func let_go() -> void:
	for a in ["move_forward", "move_left", "move_back", "sprint", "jump", "sneak", "attack", "use"]:
		press(a, false)

func aim(at: Vector3) -> void:
	var d := at - p.eye_position()
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())

## walks there, jumping when something is in the way, then round it. Gives back whether you arrived
func go(to: Vector3, near := 1.0, cap := 20.0) -> bool:
	var was := p.position
	var i := 0
	var stuck := 0
	var turn := 0.0
	press("move_forward", true)
	while Vector2(to.x - p.position.x, to.z - p.position.z).length() > near and i < cap * 60.0 and _died == "":
		aim(Vector3(to.x, p.eye_position().y, to.z))
		p.yaw += turn
		await get_tree().physics_frame
		i += 1
		if i % 12 == 0:
			var held_up := Vector2(p.position.x - was.x, p.position.z - was.z).length() < 0.3
			press("jump", held_up or p.in_water)
			stuck = stuck + 1 if held_up else 0
			if stuck == 0 and i % 60 == 0: turn = 0.0
			if stuck > 0 and stuck % 4 == 0: turn = [1.2, -1.2, 2.4, -2.4][stuck / 4 % 4]
			was = p.position
	let_go()
	return Vector2(to.x - p.position.x, to.z - p.position.z).length() <= near

func ground(x: float, z: float) -> int:
	return Spawner.ground_y(main.world, floori(x), floori(z))

func block(q: Vector3i) -> int:
	return main.world.get_block(q.x, q.y, q.z)

func in_a_wall() -> bool:
	return Blocks.solid[block(Vector3i(p.eye_position().floor()))] == 1

## stands you there once the land has come. High: that far above the ground, flying
func put_down(x: float, z: float, high := 0.0) -> bool:
	var was := _timing
	_timing = false
	p.vel = Vector3.ZERO
	p.flying = high > 0.0
	p.spawn_at(Vector3(x, Blocks.CH - 4.0, z))
	var t0 := Time.get_ticks_msec()
	var ok := await until(func() -> bool:
		p.position = Vector3(x, Blocks.CH - 4.0, z)
		p.vel = Vector3.ZERO
		var m: Vector2i = main.world.meshed_around(p.position, main.world.render_distance - 1, true)
		return m.x >= m.y and ground(x, z) > 0)
	say("  the land there took %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	p.spawn_at(Vector3(x, ground(x, z) + 1.05 + high, z))
	await wait(1.0)
	_prev = 0
	_timing = was
	return ok

## the day of the year and the hour
func clock(year_day: int, hour: float) -> void:
	var s: Seasons = main.seasons
	s.from = posmod(year_day - (int(main.day) - 1), Seasons.YEAR)
	main.time_of_day = hour / 24.0
	Game.time_of_day = hour / 24.0
	s.move(float(main.day) + hour / 24.0, p.position, main.dims == null or main.dims.dim == Dims.OVER)
	s.settle()

func fair_weather() -> void:
	var s: Storm = main.weather.storm
	s.stage = 0; s.brews = false; s.timer = 1500.0; s.target = 0.0; s.rain = 0.0; s.gloom = 0.0

func open(world_name: String, mode: String) -> bool:
	var t0 := Time.get_ticks_msec()
	if mode != "":
		var info := Game.create_world(world_name, "4242", mode, {"difficulty": "normal"})
		_worlds.append(String(info.id))
		Game.play_world(info)
	else:
		for w: Dictionary in Game.list_worlds():
			if String(w.id) == world_name:
				Game.play_world(w)
				break
	var ok := await until(func() -> bool: return Game.state == Game.State.PLAYING)
	p = main.player
	check("the world opens", ok, "%.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	return ok

# ── the run ──
func _run() -> void:
	var d := Time.get_datetime_dict_from_system()
	folder = "%s/test_run_%04d-%02d-%02d_%02d%02d" % [PlaytestCapture.ROOT, d.year, d.month, d.day, d.hour, d.minute]
	DirAccess.make_dir_recursive_absolute(folder)
	var saved: Dictionary = Settings.values.duplicate(true)
	Settings.hold_saves = true
	Settings.set_value("controls_hint", false)
	say("Highloam %s, test run · %s · %s · %s · graphics %s, view %d · window %s · %d threads" % [ProjectSettings.get_setting("application/config/version"), OS.get_name(),
		RenderingServer.get_video_adapter_name(), Settings.current_api_name(), Settings.get_value("preset"), int(Settings.get_value("render_distance")), get_viewport().get_visible_rect().size, OS.get_processor_count()])
	var t0 := Time.get_ticks_msec()
	for i in 2:
		var here := Array(parts).filter(func(x: String) -> bool: return i == 0 if x.begins_with("strong") or x.begins_with("long") or x in ["pad", "fire"] else PARTS.has(x) and (PARTS.find(x) < HOME_PARTS) == (i == 0))
		if here.is_empty(): continue
		begin("a new %s world" % ["Survival", "Creative"][i])
		if not await open("Test run %d" % (i + 1), ["survival", "creative"][i]): break
		await wait(2.0)
		finish()
		for part: String in here:
			begin({"start": "first steps", "build": "digging and building", "screens": "the screens", "village": "a village", "night": "a night out", "beast": "a beast", "year": "a year", "ice": "on the ice",
				"again": "saving and opening again", "fly": "a long flight", "pole": "the far north", "well": "the Noonwell", "ember": "the Emberdeep", "sky": "Skyreach", "pad": "a controller alone", "fire": "fire before the rain"}.get(part, "a long run" if part.begins_with("long") else "the strong beasts"))
			if part.begins_with("strong"): await _part_strong(part.get_slice(":", 1) if part.contains(":") else "", int(part.get_slice(":", 2)) if part.count(":") > 1 else 0)
			elif part.begins_with("long"): await _part_long(float(part.get_slice(":", 1)) if part.contains(":") else 60.0)
			else: await call("_part_" + part)
			let_go()
			if _died != "":
				check("you stay alive", part == "night", _died)
				await _get_up()
			if Game.state != Game.State.PLAYING:
				check("the game goes on after it", false, "it is in state %s" % Game.NAMES[Game.state])
				Game.set_state(Game.State.PLAYING)
			finish()
			if not _hurt.is_empty(): say("  hurt by: %s" % str(_hurt))
			if not _said.is_empty(): say("  the game said: " + " | ".join(_said.slice(0, 8)))
		await leave()
	for id in _worlds: Game.delete_world(id)
	for k in saved: Settings.values[k] = saved[k]
	Settings.hold_saves = false
	Settings.save_settings()
	say("")
	say("%s after %d minutes. Memory %d MB, %d things left over" % ["ALL WELL" if wrong == 0 else "%d TO LOOK AT" % wrong, roundi((Time.get_ticks_msec() - t0) / 60000.0),
		OS.get_static_memory_usage() / 1048576, int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])
	say("report: " + ProjectSettings.globalize_path(folder + "/report.txt"))
	if DisplayServer.get_name() != "headless" and _arg() == "":
		OS.shell_show_in_file_manager(ProjectSettings.globalize_path(folder + "/report.txt"), false)
	get_tree().quit(1 if wrong > 0 else 0)

func _get_up() -> void:
	await until(func() -> bool: return main.ui.death.buttons_enabled(), 10.0)
	await shot("the end of a life")
	main.ui.death.respawn_button.pressed.emit()
	check("you get back up", await until(func() -> bool: return Game.state == Game.State.PLAYING, 40.0))
	await wait(1.0)
	_died = ""

func leave() -> void:
	Game.quit_to_menu()
	await until(func() -> bool: return Game.state == Game.State.MENU, 30.0)
	await wait(1.0)

func _part_start() -> void:
	check("you stand on the ground", p.on_ground and not in_a_wall(), "at %s" % p.position.round())
	await shot("first look")
	# the way with the levellest ground
	var from := p.position
	var best := INF
	var dir := Vector3.FORWARD
	for a in 32:
		var v := Vector3(sin(TAU * a / 32.0), 0, cos(TAU * a / 32.0))
		var bad := 0.0
		var y := ground(from.x, from.z)
		for s in range(1, 41):
			var g := ground(from.x + v.x * s, from.z + v.z * s)
			bad += absf(g - y) + (9.0 if g < Blocks.SEA else 0.0)
			for up in [1, 2]: bad += 6.0 * Blocks.solid[block(Vector3i(floori(from.x + v.x * s), g + up, floori(from.z + v.z * s)))]
			y = g
		if bad < best:
			best = bad
			dir = v
	await go(from + dir * 40.0, 1.5, 25.0)
	var far := Vector2(p.position.x - from.x, p.position.z - from.z).length()
	check("walking gets you there", far > 30.0, "%.0f blocks" % far)
	check("you're not in a wall", not in_a_wall())
	var y0 := p.position.y
	press("jump", true)
	await wait(0.25)
	var roof: bool = Blocks.solid[block(Vector3i(p.position.floor()) + Vector3i(0, 2, 0))] == 1
	check("you can jump", p.position.y > y0 + 0.6 or p.in_water or roof, "%.1f high%s" % [p.position.y - y0, ", under a roof" if roof else ""])
	let_go()

func _part_build() -> void:
	var inv: Inventory = main.inventory
	inv.slots[0] = Items.mk_stack(PlaytestCapture._named("Iron Pickaxe"), 1)
	inv.slots[1] = Items.mk_stack(Blocks.PLANKS, 64)
	inv.changed()
	# dig the block in front of your feet
	main.interaction.select(0)
	p.pitch = -1.0
	await wait(0.3)
	var t: Dictionary = main.interaction.target
	if not check("the crosshair finds the ground", not t.is_empty()): return
	var q: Vector3i = t.pos
	press("attack", true)
	var t0 := Time.get_ticks_msec()
	var dug := await until(func() -> bool: return block(q) != int(t.id), 12.0)
	press("attack", false)
	check("digging works", dug, "%s in %.1f s" % [Data.name_of(int(t.id)), (Time.get_ticks_msec() - t0) / 1000.0])
	# and a wall of planks with a roof, by hand: look, click
	main.interaction.select(1)
	await wait(0.2)
	var had: int = inv.count(Blocks.PLANKS)
	for i in 12:
		p.yaw += 0.35
		p.pitch = -0.75 if i % 2 == 0 else -0.45
		await wait(0.1)
		await tap("use")
		await wait(0.25)
	var laid: int = had - inv.count(Blocks.PLANKS)
	check("building works", laid >= 5, "%d of 12 blocks stand" % laid)
	p.pitch = -0.5
	await shot("built")

func _part_screens() -> void:
	for s: Array in [["inventory", "inventory"], ["map", "map"], ["journal", "journal"]]:
		await tap(s[0])
		await wait(0.8)
		var there: bool = Game.state == Game.State.INVENTORY
		check("%s opens with its key" % s[1], there)
		await shot(String(s[1]))
		await key(KEY_ESCAPE)
		await wait(0.5)
		if not check("one Esc closes it", Game.state == Game.State.PLAYING, Game.NAMES[Game.state]) and Game.state == Game.State.PAUSED:
			Game.set_state(Game.State.PLAYING)
	await key(KEY_ESCAPE)
	await wait(1.2)
	check("Esc pauses", Game.state == Game.State.PAUSED)
	await shot("pause")
	await key(KEY_ESCAPE)
	await wait(0.5)
	check("and Esc goes on", Game.state == Game.State.PLAYING)

func _part_village() -> void:
	var v: Dictionary = main.world.gen.nearest_village(p.position.x, p.position.z)
	if not check("there's a village", not v.is_empty()): return
	clock(12, 10.0)
	fair_weather()
	await put_down(float(v.x) + 0.5, float(v.z) + 14.5)
	p.yaw = 0.0
	p.pitch = -0.05
	await wait(6.0)
	var people: int = main.mobs.mobs.filter(func(m: Mob) -> bool: return m.type == "villager").size()
	check("people live there", people > 0, "%d" % people)
	await shot("village")
	await go(Vector3(float(v.x) + 0.5, 0, float(v.z) - 14.0), 3.0, 12.0)
	check("you're not in a wall", not in_a_wall())

func _part_night() -> void:
	var inv: Inventory = main.inventory
	for i in 4: inv.armor[i] = Items.mk_stack(PlaytestCapture._named("Iron " + ["Helmet", "Chestplate", "Leggings", "Boots"][i]), 1)
	inv.slots[0] = Items.mk_stack(PlaytestCapture._named("Iron Sword"), 1)
	inv.changed()
	main.interaction.select(0)
	clock(12, 21.5)
	fair_weather()
	main.survival.health = 20.0
	main.mobs.spawning = false                 # one at a time, on open ground
	main.mobs.clear()
	var at0 := _open_ground()
	await put_down(at0.x, at0.y)
	for kind: String in ["zombie", "spider", "skeleton"]:
		if _died != "": break
		main.survival.health = 20.0
		main.survival.hunger = 20.0
		var m: Mob = null
		for a in 24:
			var at := p.position + Vector3(sin(TAU * a / 24.0), 0, cos(TAU * a / 24.0)) * 9.0
			var y := ground(at.x, at.z)
			if absf(y + 1 - p.position.y) > 2.5: continue
			m = main.mobs.spawn(kind, Vector3(floorf(at.x) + 0.5, y + 1.02, floorf(at.z) + 0.5))
			if m != null: break
		if not check("a %s comes" % kind, m != null): continue
		var t := await _fight(m, 40.0)
		var won := not is_instance_valid(m) or not m.alive()
		check("iron and a sword against a %s" % kind, _died == "" and (won or main.survival.health > 12.0), "%s after %.0f s, health %.0f of 20" % ["won" if won else "it kept out of reach", t, main.survival.health])
		if is_instance_valid(m) and m.alive(): main.mobs.remove(m)
	if _died == "":
		main.survival.health = 20.0
		say("  " + PlaytestCapture.storm_comes(main))
		await wait(50.0)
		check("the storm breaks", main.weather.storm.stage in [Storm.LIGHT, Storm.FULL], "stage %d, rain %.1f" % [main.weather.storm.stage, main.weather.storm.rain])
		await shot("storm at night")
	fair_weather()
	main.mobs.spawning = true

## the nearest beast with a name: to its home after dark, beat it, and its trophy on the ground at your feet. The world shut
## and opened again, it's still beaten
func _part_beast() -> void:
	var rm: BeastManager = main.beasts
	var inv: Inventory = main.inventory
	fair_weather()
	main.mobs.spawning = false
	main.mobs.clear()
	var near := rm.around(p.position.x, p.position.z, 1500.0).filter(func(o) -> bool: return not BeastManager.is_beaten(o.id))
	if not check("there's one not too far off", not near.is_empty()): return
	var r: Dictionary = near[0]
	say("  %s: a %s, strength %d, %s, at %d, %d" % [BeastManager.title(r), r.type, r.strength, ", ".join(r.traits), r.x, r.z])
	for i in 4: inv.armor[i] = Items.mk_stack(PlaytestCapture._named("Iron " + ["Helmet", "Chestplate", "Leggings", "Boots"][i]), 1)
	inv.slots[0] = Items.mk_stack(PlaytestCapture._named("Iron Sword"), 1)
	inv.changed()
	main.interaction.select(0)
	main.survival.health = 20.0
	main.survival.hunger = 20.0
	clock(12, 22.0)
	await put_down(float(r.x) + 14.5, float(r.z) + 0.5)
	if not check("it's at its home", await until(func() -> bool: return rm.out.has(r.id), 15.0)): return
	aim(rm.out[r.id].body.pos + Vector3(0, 1, 0))
	# (it may be about behind its trees, where neither sees the other: go and look for it)
	var told := func() -> bool: return Array(_said).any(func(t: String) -> bool: return t.contains("You have found " + String(r.name)))
	for i in 8:
		if await until(told, 1.5) or not rm.out.has(r.id): break
		await go(rm.out[r.id].body.pos, 5.0, 3.0)
	if not check("you see its name, and you're told", told.call() and rm.out.has(r.id)): return
	var m: Beast = rm.out[r.id]
	var t := await _fight(m, 60.0)
	if not check("you beat it", _died == "" and BeastManager.is_beaten(r.id), "after %.0f s, health %.0f of 20" % [t, main.survival.health]): return
	var id := TrophyModels.block_for(r.type)
	await wait(1.0)
	for d in main.drops.drops:
		if int(d.stack.id) == id: await go(d.body.pos, 0.4, 8.0); break
	if not check("its trophy is yours", await until(func() -> bool: return inv.count(id) > 0, 6.0), _where_lies(id)): return
	# down on the ground before you, and read it
	var slot := 0
	while slot < 9 and (inv.slots[slot] == null or int(inv.slots[slot].id) != id): slot += 1
	if not check("it's in your hotbar", slot < 9): return
	main.interaction.select(slot)
	for i in 8:
		p.pitch = -0.75
		await wait(0.3)
		await tap("use")
		await wait(0.3)
		if inv.count(id) == 0: break
		p.yaw += 0.8
	var stands: Array = rm.trophies.nodes.keys().filter(func(q: Vector3i) -> bool: return rm.trophies.whose(q).get("id") == r.id)
	if not check("you can put it down, and it's the same one's", stands.size() == 1, "%d stand" % stands.size()): return
	# (a slime's small ones may still be at you and knock your eye off it: look again)
	var reads := func() -> bool:
		aim(Vector3(stands[0]) + Vector3(0.5, 0.25, 0.5))
		return rm.trophies.tag.visible
	var read: bool = await until(reads, 5.0)
	check("it says whose it was", read and rm.trophies.tag.text.contains(String(r.name)), rm.trophies.tag.text.replace("\n", ", "))
	await shot("the trophy")
	main.mobs.spawning = true
	_timing = false
	await leave()
	if not await open(_worlds[0], ""): return
	await wait(3.0)
	_prev = 0
	_timing = true
	rm = main.beasts
	check("the world opened again, it's still beaten", BeastManager.is_beaten(r.id) and not rm.out.has(r.id) and String(rm.find(r.id).name) == String(r.name))
	check("and its trophy still says whose it was", String(rm.trophies.whose(stands[0]).get("name", "")) == String(r.name))

# ── a controller's hands ──
func pad(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b as JoyButton
	e.pressed = down
	Input.parse_input_event(e)

func pad_tap(b: int, held := 0.08) -> void:
	pad(b, true)
	await wait(held)
	pad(b, false)
	await wait(0.15)

func stick(x: int, y: int, v: Vector2) -> void:
	for a: Array in [[x, v.x], [y, v.y]]:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0] as JoyAxis
		e.axis_value = a[1]
		Input.parse_input_event(e)

func trigger(a: int, held := 0.1) -> void:
	for v: float in [1.0, 0.0]:
		var e := InputEventJoypadMotion.new()
		e.axis = a as JoyAxis
		e.axis_value = v
		Input.parse_input_event(e)
		await wait(held)

## the button the player has for it
func bound(action: String) -> int:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton: return e.button_index
	return -1

func focus() -> Control: return get_viewport().gui_get_focus_owner()

## lightning ahead of the rain, into a wood after a long fair spell: the fire goes before the wind till it has nothing left to reach, or the storm puts it out
func _part_fire() -> void:
	main.mobs.spawning = false
	var gen: WorldGen = main.world.gen
	var at := Vector2.INF
	for i in range(1, 4000):
		var q := Vector2.from_angle(i * 2.4) * sqrt(i) * 24.0
		if [Vector2.ZERO, Vector2(40, 0), Vector2(-40, 0), Vector2(0, 40), Vector2(0, -40)].all(func(o: Vector2) -> bool: return gen.biome_at(floori(q.x + o.x), floori(q.y + o.y)) == WorldGen.BIOME_FOREST):
			at = q; break
	if not check("there's a wood", at != Vector2.INF): return
	clock(17, 14.0)
	fair_weather()
	await put_down(at.x, at.y)
	await wait(6.0)
	# a post to watch from
	var foot := Vector3i(p.position.floor())
	for y in 24: main.world.set_block(foot.x, foot.y + y, foot.z, Blocks.STONE)
	p.position = Vector3(foot) + Vector3(0.5, 24.1, 0.5)
	p.vel = Vector3.ZERO
	var w: Weather = main.weather
	var fire := w.fire
	fire.drought = 1.0
	w.storm.enter(Storm.CLEAR)
	w.storm.brews = true
	w.storm.enter(Storm.GATHER)
	w.storm.timer = 100.0; w.storm.length = 100.0
	w._thunder_t = 1000.0                       # (this part throws the bolt itself)
	await wait(12.0)
	var tree := Vector3i(0, -1, 0)
	for i in 40:
		var t := w.lightning.choose_tree()
		if t.y >= 0 and (tree.y < 0 or Vector3(t).distance_to(p.position) < Vector3(tree).distance_to(p.position)): tree = t
	if not check("it finds a tree", tree.y >= 0): return
	aim(Vector3(tree))
	w._struck(w.lightning.strike(tree))
	check("not beside you", Vector2(tree.x - p.position.x, tree.z - p.position.z).length() >= Lightning.DRY_NEAR - 1.0)
	var most := 0
	var ate := 0
	var far := 0.0
	var back := 0.0
	var secs := 0.0
	var shots := 0
	while secs < 240.0 and not fire.fires.is_empty():
		await wait(0.5)
		secs += 0.5
		most = maxi(most, fire.fires.size())
		ate = maxi(ate, fire._eaten)
		for q: Vector3i in fire.fires:
			var along := Vector2(q.x - tree.x, q.z - tree.z).dot(Breeze.way)
			far = maxf(far, along); back = minf(back, along)
		if secs >= [6.0, 25.0, 50.0, 999.0][shots]:
			shots += 1
			await shot("the fire after %d seconds" % int(secs))
	say("  %d blocks eaten, %d alight at most, out after %d s; it got %.0f blocks before the wind and %.0f against it (wind %.2f)" % [ate, most, secs, far, -back, Breeze.wind])
	if far - back > 16.0: check("it goes before the wind", far > -back)      # (a tree that stands alone burns out where it is)
	check("it goes out", fire.fires.is_empty(), "%s; %d alight" % ["in the rain" if w.rain > 0.05 else "by itself, before the rain", fire.fires.size()])
	await shot("afterwards")
	check("you stay unhurt on your post", main.survival.health > 18.0)

## the beasts' page, their circles, a trophy and the Music slider, all by controller
func _part_pad() -> void:
	var rm: BeastManager = main.beasts
	var inv: Inventory = main.inventory
	fair_weather()
	clock(12, 10.0)
	main.mobs.spawning = false
	main.mobs.clear()
	# (after a fight you stand where a beast lives, and it doesn't wait until you've read your map)
	if not rm.around(p.position.x, p.position.z, 100.0).is_empty(): await put_down(p.position.x + 160.0, p.position.z)
	var near: Array = rm.around(p.position.x, p.position.z, 6000.0).slice(0, 9)
	for i in near.size(): rm._note(near[i].id, ["found", "heard", "beaten"][i % 3])
	say("  %d beasts known; journal is on button %d, map on %d, use on %d" % [near.size(), bound("journal"), bound("map"), bound("use")])
	stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, Vector2(0.9, 0.0))
	await wait(0.1)
	stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, Vector2.ZERO)
	check("the controller is what counts", Pad.active)
	# the journal
	var js = main.ui.journal_screen
	await pad_tap(bound("journal"))
	await wait(0.6)
	if check("the journal opens", js.is_open):
		await pad_tap(JOY_BUTTON_LEFT_SHOULDER)
		check("LB goes round to the beasts", js.heading.text == "Named Beasts", js.heading.text)
		await wait(0.3)
		await shot("pad beasts")
		var bar: VScrollBar = js.quest_scroll.get_v_scroll_bar()
		stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, Vector2(0.0, 1.0))
		await wait(3.0)
		stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, Vector2.ZERO)
		check("the right stick reaches the last one", js.quest_scroll.scroll_vertical >= bar.max_value - bar.page - 2.0, "%d of %d" % [js.quest_scroll.scroll_vertical, bar.max_value - bar.page])
		await shot("pad beasts end")
		var f := focus()
		check("something is selected", f != null and js.is_ancestor_of(f), str(f.name) if f != null else "nothing")
		await pad_tap(JOY_BUTTON_A)
		check("A leaves you on the page", js.is_open and js.heading.text == "Named Beasts")
		await pad_tap(JOY_BUTTON_B)
		await wait(0.4)
		check("B closes it", Game.state == Game.State.PLAYING)
	# the map
	var ms = main.ui.map_screen
	await pad_tap(bound("map"))
	await wait(0.8)
	if check("the map opens", ms.is_open):
		await shot("pad map")
		var ring: Dictionary = rm.rings()[0]
		var row: Control = null
		for c in ms.list.get_children():
			if ms._controls(c).any(func(n) -> bool: return n is Label and n.text == ring.beast): row = c
		if check("the beast is in the list", row != null):
			for i in 30:
				if row.get_global_rect().has_point(ms.vcursor.pos): break
				await pad_tap(JOY_BUTTON_DPAD_RIGHT if not ms.panel.get_global_rect().has_point(ms.vcursor.pos) else (JOY_BUTTON_DPAD_UP if ms.vcursor.pos.y > row.get_global_rect().end.y else JOY_BUTTON_DPAD_DOWN))
			check("the D-pad gets to it", row.get_global_rect().has_point(ms.vcursor.pos), "%s, row %s" % [ms.vcursor.pos, row.get_global_rect()])
			await pad_tap(JOY_BUTTON_A)
			await wait(0.4)
			check("Find shows its circle", ms.center.distance_to(ring.centre) < 2.0)
			await shot("pad map found")
			var mid: Vector2 = ms.canvas.get_global_transform_with_canvas() * (ms.canvas.size * 0.5)
			for i in 240:
				var d: Vector2 = mid - ms.vcursor.pos
				if d.length() < 12.0: break
				stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, d.normalized() * clampf(d.length() / 150.0, 0.35, 1.0))
				await frames(2)
			stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, Vector2.ZERO)
			await wait(0.3)
			check("on the circle it says whose it is", ms.readout.text.contains(ring.text), ms.readout.text)
			await shot("pad map circle")
			await pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
			await pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
			await wait(0.3)
			await shot("pad map closer")
		await pad_tap(JOY_BUTTON_B)
		await wait(0.4)
		for i in 20: main.nav.waypoints.add(Vector3i(40 * i - 400, 70, 300), Dims.OVER, "Place %d" % (i + 1))
		await pad_tap(bound("map"))
		await wait(0.8)
		# the last of the beasts, further down than the panel shows, then the last waypoint
		var last: Dictionary = rm.rings()[-1]
		await pad_tap(JOY_BUTTON_Y)
		for i in 40:
			if ms.panel.get_global_rect().has_point(ms.vcursor.pos): break
			await pad_tap(JOY_BUTTON_DPAD_RIGHT)
		for i in 16:
			await pad_tap(JOY_BUTTON_DPAD_DOWN)
			await pad_tap(JOY_BUTTON_A)
			if ms.center.distance_to(last.centre) < 2.0: break
			if i == 5: await shot("pad map list")
		check("down reaches the last of a long list", ms.center.distance_to(last.centre) < 2.0, "pointer at %s, the list is at %s" % [ms.vcursor.pos, ms.scroll.get_global_rect()])
		await shot("pad map last")
		check("and the line below names it", ms.readout.text.contains(last.text), ms.readout.text)
		pad(JOY_BUTTON_DPAD_DOWN, true)
		await wait(8.0)
		pad(JOY_BUTTON_DPAD_DOWN, false)
		var end: Control = ms.list.get_child(-1)
		check("held down, it gets to the last of twenty waypoints", end.get_global_rect().has_point(ms.vcursor.pos) and ms.scroll.get_global_rect().has_point(ms.vcursor.pos), str(ms.vcursor.pos))
		await shot("pad map waypoints")
		pad(JOY_BUTTON_DPAD_UP, true)
		await wait(8.0)
		pad(JOY_BUTTON_DPAD_UP, false)
		check("and held up, to the top again", ms.scroll.scroll_vertical == 0 and ms.vcursor.pos.y < ms.scroll.get_global_rect().position.y, str(ms.vcursor.pos))
		await pad_tap(JOY_BUTTON_B)
		await wait(0.4)
		check("B closes it", Game.state == Game.State.PLAYING)
	# the journal, for a controller without a button for it
	await pad_tap(JOY_BUTTON_START)
	await wait(0.8)
	await pad_tap(JOY_BUTTON_DPAD_DOWN)
	await pad_tap(JOY_BUTTON_A)
	await wait(0.6)
	if check("the journal opens from the pause menu", js.is_open): await pad_tap(JOY_BUTTON_B)
	await wait(0.4)
	check("and B leads back to the game", Game.state == Game.State.PLAYING)
	# a trophy
	var r: Dictionary = near.filter(func(o) -> bool: return BeastManager.is_beaten(o.id))[0]
	var id := TrophyModels.block_for(r.type)
	inv.slots[2] = Items.mk_stack(id, 1)
	inv.changed()
	main.interaction.select(0)
	for i in 2: await pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check("RB takes it in hand", main.interaction.selected == 2, "slot %d" % main.interaction.selected)
	p.pitch = 0.0
	stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, Vector2(0.0, 0.8))
	await until(func() -> bool: return p.pitch < -0.75, 5.0)
	stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, Vector2.ZERO)
	for i in 6:
		await trigger(JOY_AXIS_TRIGGER_LEFT)
		if inv.count(id) == 0: break
		p.yaw += 0.8
		await wait(0.2)
	await wait(0.4)
	if check("LT sets it down", inv.count(id) == 0):
		# (whose it is: the first one beaten of its kind. The stick may have come to rest on the grass before it, or beside it)
		var near_you := func(a: Vector3i, b: Vector3i) -> bool: return Vector3(a).distance_to(p.position) < Vector3(b).distance_to(p.position)
		var stands: Array = rm.trophies.nodes.keys()
		stands.sort_custom(near_you)
		if not stands.is_empty():
			r = rm.trophies.whose(stands[0])
			var reads := func() -> bool:
				aim(Vector3(stands[0]) + Vector3(0.5, 0.25, 0.5))
				return rm.trophies.tag.visible
			await until(reads, 5.0)
		check("you can read it as you stand", rm.trophies.tag.visible and rm.trophies.tag.text.contains(String(r.name)), rm.trophies.tag.text.replace("\n", ", "))
		await shot("pad trophy")
		var e := InputEventJoypadMotion.new()
		e.axis = JOY_AXIS_TRIGGER_RIGHT
		e.axis_value = 1.0
		Input.parse_input_event(e)
		await until(func() -> bool: return rm.trophies.nodes.is_empty(), 12.0)
		e = e.duplicate()
		e.axis_value = 0.0
		Input.parse_input_event(e)
		check("RT takes it back", await until(func() -> bool: return inv.count(id) == 1, 6.0), _where_lies(id))
	# the Music slider
	var before := int(Settings.get_value("music"))
	await pad_tap(JOY_BUTTON_START)
	await wait(1.2)
	await shot("pad pause")
	for i in 8:
		var f := focus()
		if f != null and f.name == "SettingsButton": break
		await pad_tap(JOY_BUTTON_DPAD_DOWN)
	if not check("down gets to Settings", focus() != null and focus().name == "SettingsButton", str(focus())): return
	await pad_tap(JOY_BUTTON_A)
	await wait(0.6)
	if check("Settings open", main.ui.current_screen() == "settings", main.ui.current_screen()):
		for i in 8:
			var f := focus()
			if f != null and f.name == "master": break
			await pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
		for i in 5:
			var f := focus()
			if f != null and f.name == "music": break
			await pad_tap(JOY_BUTTON_DPAD_DOWN)
		var on := focus()
		if check("RB and down get to Music", on != null and on.name == "music", str(on)):
			await pad_tap(JOY_BUTTON_DPAD_RIGHT)
			say("  one press right: %d to %d" % [before, int(Settings.get_value("music"))])
			var t0 := Time.get_ticks_msec()
			pad(JOY_BUTTON_DPAD_LEFT, true)
			await until(func() -> bool: return int(Settings.get_value("music")) == 0, 15.0)
			pad(JOY_BUTTON_DPAD_LEFT, false)
			check("held left, it goes to Off in good time", int(Settings.get_value("music")) == 0 and Time.get_ticks_msec() - t0 < 5000, "%d after %.1f s" % [Settings.get_value("music"), (Time.get_ticks_msec() - t0) / 1000.0])
			check("and it still has the focus", focus() == on)
			await wait(0.3)
			await shot("pad music")
	for i in 3:
		if Game.state != Game.State.PLAYING: await pad_tap(JOY_BUTTON_B)
		await wait(0.5)
	check("B leads back to the game", Game.state == Game.State.PLAYING)
	Settings.set_value("music", before)
	main.mobs.spawning = true

## one of each kind at strength 2 and at 3, in iron: how long it lasts, what it costs you, and whether it ever stands
## where you can't get at it
func _part_strong(only: String, nth: int) -> void:
	var rm: BeastManager = main.beasts
	var inv: Inventory = main.inventory
	fair_weather()
	main.mobs.spawning = false
	for strength in [2, 3]:
		for kind: String in BeastManager.KINDS:
			if only != "" and kind != only: continue
			var r := _a_beast(kind, strength, nth)
			if not check("there's a %s of strength %d" % [kind, strength], not r.is_empty()): continue
			say("  %s: %s, at %d, %d" % [BeastManager.title(r), ", ".join(r.traits), r.x, r.z])
			for careful in [false, true]:
				main.mobs.clear()
				rm.out.clear()
				for i in 4: inv.armor[i] = Items.mk_stack(PlaytestCapture._named("Iron " + ["Helmet", "Chestplate", "Leggings", "Boots"][i]), 1)
				inv.slots[0] = Items.mk_stack(PlaytestCapture._named("Iron Sword"), 1)
				inv.changed()
				main.interaction.select(0)
				clock(12, 22.0)
				await put_down(float(r.x) + 14.5, float(r.z) + 0.5)
				var floor_ := BeastManager.spot(main.world, r.x + 14, r.z)      # (not in a treetop)
				if floor_ != Vector3.ZERO: p.spawn_at(floor_ + Vector3(0, 0.05, 0))
				main.survival.health = 20.0
				main.survival.hunger = 20.0
				if not check("it's at its home", await until(func() -> bool: return rm.out.has(r.id), 15.0)): break
				var m: Beast = rm.out[r.id]
				_hurt.clear()
				_seen_do = {"far": 0.0, "up": 0.0}
				var t := await _duel(m, 75.0, careful)
				var won := BeastManager.is_beaten(r.id)
				var left := 0.0 if won or not is_instance_valid(m) else m.hp / m.max_hp
				check("%s, %s" % ["stepping out of its way" if careful else "just swinging", "you win" if won else "it wins" if _died != "" else "nobody wins"], won or _died != "",
					"%.0f s, health %.0f of 20, %.0f%% of its own; its moves %s; hurt by %s" % [t, main.survival.health, left * 100.0, _seen_do, _hurt])
				if _died != "": await _get_up()
				BeastManager.notes().erase(r.id)           # (alive again, for the next one)
	main.mobs.spawning = true
var _seen_do := {}

func _a_beast(kind: String, strength: int, nth: int) -> Dictionary:
	var some: Array = main.beasts.around(main.beasts.start().x, main.beasts.start().y, 3200.0).filter(func(r) -> bool: return r.type == kind and r.strength == strength)
	return some[nth] if nth < some.size() else {}

## like _fight; careful: aside when it shows its move, and away from where a slime comes down
func _duel(m: Beast, cap: float, careful: bool) -> float:
	var t := 0.0
	var was := ""
	var stood := p.position
	var aside_till := 0.0
	var pictured := false
	while t < cap and _died == "" and is_instance_valid(m) and m.alive():
		var to := m.body.pos - p.position
		var away := Vector2(to.x, to.z).length()
		var mv := m.move
		if mv != was and mv != "": _seen_do[mv] = int(_seen_do.get(mv, 0)) + 1
		was = mv
		if mv == "tell" and m._move_t > 0.45 and not pictured:       # (how plainly it warns you)
			pictured = true
			await shot("%s %d warns you" % [m.type, m.strength])
		if away > 6.0: _seen_do.far += 0.15
		if to.y > 2.0: _seen_do.up += 0.15
		aim(m.body.pos + Vector3(0, float(m.def.get("h", 1.6)) * 0.6, 0))
		var dodge := careful and mv in ["tell", "charge", "volley", "leap"]
		var back := dodge and m.type == "slime"
		var round_it := t < aside_till
		if fmod(t, 1.5) < 0.15:            # (against a tree: round it, as anybody would)
			if away > 3.0 and Vector2(p.position.x - stood.x, p.position.z - stood.z).length() < 0.6: aside_till = t + 1.2
			stood = p.position
		press("move_left", (dodge and not back) or round_it)
		press("move_back", back)
		press("move_forward", not dodge and not round_it and away > 2.4)
		press("sprint", not dodge and not round_it and away > 4.0)
		press("jump", p.hit_wall or p.in_water)
		press("attack", away < 3.6)
		await wait(0.1)
		press("attack", false)
		await wait(0.05)
		t += 0.15
	let_go()
	if t >= cap:
		var under := func(q: Vector3) -> String: return Data.name_of(block(Vector3i((q - Vector3(0, 0.1, 0)).floor())))
		say("  after all that you stand at %s on %s, a wall before you %s; it's at %s on %s, sees you %s, after you %s, on its way home %s" % [p.position.snappedf(0.1), under.call(p.position), p.hit_wall,
			m.body.pos.snappedf(0.1), under.call(m.body.pos), m.sees, m.chasing, m.going_home])
		await shot("nobody wins")
	return t

## where a thing on the ground is, for the report
func _where_lies(id: int) -> String:
	if main.inventory.count(id) > 0: return ""
	for d in main.drops.drops:
		if int(d.stack.id) == id: return "it lies at %s in %s, you're at %s" % [d.body.pos.snappedf(0.1), Data.name_of(block(Vector3i(d.body.pos.floor()))), p.position.snappedf(0.1)]
	return "it's nowhere"

## the levellest dry place not far off, with nothing standing on it
func _open_ground() -> Vector2:
	var best := Vector2(p.position.x, p.position.z)
	var least := INF
	for gz in range(-56, 57, 8):
		for gx in range(-56, 57, 8):
			var y := ground(p.position.x + gx, p.position.z + gz)
			if y <= Blocks.SEA: continue
			var bad := Vector2(gx, gz).length() * 0.05
			for dz in range(-10, 11, 2):
				for dx in range(-10, 11, 2):
					var at := Vector3i(floori(p.position.x) + gx + dx, 0, floori(p.position.z) + gz + dz)
					var g := ground(at.x, at.z)
					bad += absf(g - y) + (6.0 if g < Blocks.SEA else 0.0)
					for up in [1, 2]: bad += 3.0 * Blocks.solid[block(Vector3i(at.x, g + up, at.z))]
			if bad < least:
				least = bad
				best = Vector2(floorf(p.position.x) + gx + 0.5, floorf(p.position.z) + gz + 0.5)
	return best

## at it with the sword until one of you is down: how long it took
func _fight(m: Mob, cap: float) -> float:
	var t := 0.0
	var pictured := false
	while t < cap and _died == "" and is_instance_valid(m) and m.alive():
		var away := m.body.pos.distance_to(p.position)
		aim(m.body.pos + Vector3(0, float(m.def.get("h", 1.6)) * 0.6, 0))
		press("move_forward", away > 2.4)
		press("sprint", away > 4.0)
		press("jump", p.hit_wall)
		press("attack", away < 3.6)
		if away < 4.0 and not pictured:
			pictured = true
			await shot("against a " + m.type)
		await wait(0.1)
		press("attack", false)
		await wait(0.05)
		t += 0.15
	let_go()
	return t

func _part_year() -> void:
	main.mobs.spawning = false
	var v: Dictionary = main.world.gen.nearest_village(p.position.x, p.position.z)
	if not v.is_empty() and Vector2(p.position.x - float(v.x), p.position.z - float(v.z)).length() > 40.0: await put_down(float(v.x) + 0.5, float(v.z) + 14.5)
	main.survival.health = 20.0
	p.yaw = 0.0
	p.pitch = 0.0
	clock(3, 11.0)
	fair_weather()
	var snow := []
	for i in 12:
		if i > 0: PlaytestCapture.year_turns(main)
		await wait(4.0)
		var at: float = main.seasons.snow_at(p.position.x, p.position.y, p.position.z)
		snow.append(at)
		if i % 2 == 1 or i == 0: await shot("year_" + String(main.seasons.date()).to_lower().replace(",", ""))
	check("snow lies in winter and not in summer", snow.max() > 0.5 and float(snow[4]) < 0.05, str(snow.map(func(x: float) -> float: return snappedf(x, 0.1))))

## a place where the water is two deep and more, for some blocks round
func _lake() -> Vector3i:
	var gen: WorldGen = main.world.gen
	for r in range(16, 1200, 16):
		for a in maxi(8, r / 12):
			var x := floori(p.position.x + sin(TAU * a / maxi(8, r / 12)) * r)
			var z := floori(p.position.z + cos(TAU * a / maxi(8, r / 12)) * r)
			var ok := true
			for s: Vector2i in [Vector2i.ZERO, Vector2i(7, 0), Vector2i(-7, 0), Vector2i(0, 7), Vector2i(0, -7), Vector2i(5, 5), Vector2i(-5, -5)]:
				if gen.surface_height(x + s.x, z + s.y) > Blocks.SEA - 4: ok = false; break
			if ok: return Vector3i(x, Blocks.SEA, z)
	return Vector3i.ZERO

func _part_ice() -> void:
	var l := _lake()
	if not check("there's a lake", l != Vector3i.ZERO): return
	clock(52, 11.0)
	fair_weather()
	main.mobs.spawning = false
	main.survival.health = 20.0
	await put_down(l.x + 0.5, l.z + 0.5)
	await wait(4.0)
	if not check("it's frozen, and it holds you", block(l) == Blocks.ICE and p.on_ground and not p.in_water, "%s under %s" % [Data.name_of(block(l)), p.position.round()]): return
	var from := p.position
	await go(from + Vector3(5, 0, 0), 0.6, 6.0)
	check("you can walk on it", p.position.y > Blocks.SEA + 0.5 and p.position.distance_to(from) > 3.0)
	await shot("on the ice")
	# a hole under your feet, and in
	var inv: Inventory = main.inventory
	inv.slots[0] = Items.mk_stack(PlaytestCapture._named("Iron Pickaxe"), 1)
	inv.changed()
	main.interaction.select(0)
	p.pitch = -1.55
	await wait(1.0)                       # (you glide a little)
	var hole := Vector3i(floori(p.position.x), Blocks.SEA, floori(p.position.z))
	press("attack", true)
	var broke := await until(func() -> bool: return block(hole) != Blocks.ICE, 10.0)
	press("attack", false)
	check("the ice breaks and leaves water", broke and block(hole) == Blocks.WATER, Data.name_of(block(hole)))
	await wait(1.5)
	check("you're in the water", p.in_water)
	p.pitch = 0.3
	press("jump", true)
	await wait(8.0)
	await shot("in the hole")
	check("the hole stays open while you swim", block(Vector3i(floori(p.position.x), Blocks.SEA, floori(p.position.z))) == Blocks.WATER)
	press("move_forward", true)
	var out := await until(func() -> bool: return p.position.y > Blocks.SEA + 0.9 and p.on_ground, 12.0)
	let_go()
	check("you can climb out again", out)
	# and the thaw, standing on it
	clock(20, 11.0)
	await wait(12.0)
	check("summer takes the ice", block(l) == Blocks.WATER, "%s, warmth %.2f" % [Data.name_of(block(l)), main.seasons.warmth_now(l.x, l.y, l.z)])
	check("the thaw doesn't hurt you", main.survival.health > 10.0 and not in_a_wall(), "health %.0f, %s" % [main.survival.health, "in the water" if p.in_water else "dry"])

func _part_again() -> void:
	if p.in_water:
		var v: Dictionary = main.world.gen.nearest_village(p.position.x, p.position.z)
		await put_down(float(v.get("x", 0)) + 0.5, float(v.get("z", 0)) + 14.5)
		main.survival.health = 15.0
	clock(50, 10.0)
	fair_weather()
	await wait(3.0)
	main.mobs.clear()          # (whatever still hits you, a big slime's pieces, wears your armour while the bag is compared)
	var q := Vector3i(p.position.floor()) + Vector3i(2, 6, 0)
	main.world.set_block(q.x, q.y, q.z, Blocks.PLANKS)
	var had := JSON.stringify(main.inventory.to_dict())
	var at := p.position
	var date: String = main.seasons.date()
	var life: float = main.survival.health
	_timing = false
	await leave()
	if not await open(_worlds[0], ""): return
	await wait(1.5)
	_prev = 0
	_timing = true
	check("you are where you were", p.position.distance_to(at) < 3.0, "%s, was %s" % [p.position.round(), at.round()])
	check("what you built is there", block(q) == Blocks.PLANKS)
	var has := JSON.stringify(main.inventory.to_dict())
	check("your bag is as it was", has == had, "" if has == had else _differs(had, has))
	check("it's the same day", main.seasons.date() == date, "%s, was %s" % [main.seasons.date(), date])
	check("and you're as well as before", absf(main.survival.health - life) < 2.5, "health %.1f, was %.1f" % [main.survival.health, life])
	await shot("opened again")

## where two texts part: the word before, and what the one and the other say from there
static func _differs(a: String, b: String) -> String:
	var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]: i += 1
	return "it was ...%s, it is ...%s" % [a.substr(maxi(0, i - 40), 80), b.substr(maxi(0, i - 40), 80)]

func _part_fly() -> void:
	clock(33, 10.0)
	fair_weather()
	await put_down(p.position.x, p.position.z, 30.0)
	p.yaw = -PI / 2.0
	p.pitch = -0.2
	var from := p.position
	_times.clear()
	_slow.clear()
	_prev = 0
	press("move_forward", true)
	press("sprint", true)
	await wait(20.0)
	var m: Vector2i = main.world.meshed_around(p.position, main.world.render_distance - 1, true)
	let_go()
	check("you get far", p.position.distance_to(from) > 200.0, "%.0f blocks in 20 s" % p.position.distance_to(from))
	check("the land keeps up with you", 100.0 * m.x / m.y > 40.0, "%.0f%% of the view is there" % (100.0 * m.x / m.y))
	await shot("after the flight")

func _part_pole() -> void:
	clock(17, 23.8)
	fair_weather()
	var r: Dictionary = main.world.gen.structures.rings.ring_at(0, 0)
	var x: float = float(r.get("x", 59))
	var z: float = float(r.get("z", -5513))
	await put_down(x + 0.5, z + 26.5, 12.0)
	p.yaw = 0.0
	p.pitch = -0.35
	clock(17, 23.8)
	await wait(4.0)
	check("the midnight sun shines", main.seasons.sun_dir(main.time_of_day).y > 0.0, main.seasons.date())
	await shot("midnight at the pole in summer")
	clock(47, 18.0)
	fair_weather()
	p.pitch = 0.35
	await wait(12.0)
	check("no day in winter", main.seasons.sun_dir(0.5).y < 0.0, main.seasons.date())
	await shot("the polar night")

func _part_well() -> void:
	var w: Dictionary = main.world.gen.structures.noonwells.nearest(p.position.x, 2539.0, 1500.0)
	if not check("there's a well near the equator", not w.is_empty()): return
	clock(25, 11.9)
	fair_weather()
	await put_down(float(w.x) + 0.5, float(w.z) + 0.5)
	clock(25, 11.9)
	await wait(12.0)
	p.yaw = PI / 2.0
	p.pitch = 0.1
	check("you stand in it", not in_a_wall() and p.position.y < main.world.gen.surface_height(floori(p.position.x) + 24, floori(p.position.z)) - 4, str(p.position.round()))
	await shot("noon in the well")

func _part_ember() -> void: await _elsewhere(Dims.EMBER, "the Emberdeep")
func _part_sky() -> void: await _elsewhere(Dims.SKY, "Skyreach")

func _elsewhere(to: String, what: String) -> void:
	var t0 := Time.get_ticks_msec()
	_timing = false
	main.dims.travel(to)
	var ok := await until(func() -> bool: return Game.state == Game.State.PLAYING and main.dims.dim == to and not main.dims.traveling, 70.0)
	check("the way to %s" % what, ok, "%.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if not ok: return
	p.flying = false
	await wait(1.5)
	_prev = 0
	_timing = true
	check("you stand on firm ground", p.on_ground and not in_a_wall(), str(p.position.round()))
	await wait(5.0)
	await shot(what)
	for i in 180:
		p.yaw += TAU / 180.0
		await get_tree().physics_frame
	_timing = false
	main.dims.travel(Dims.OVER)
	check("and home again", await until(func() -> bool: return Game.state == Game.State.PLAYING and main.dims.dim == Dims.OVER and not main.dims.traveling, 70.0))
	await wait(1.0)
	check("on firm ground", not in_a_wall() and p.position.y > 1.0, str(p.position.round()))

## round after round in one world: off a long way over new land and back, a beast at night, the screens, now and then the
## Emberdeep, Skyreach, and saving and opening again. After each, back at the same spot at the same hour, everything is counted;
## and in the menu too, where nothing of the world should be left
func _part_long(minutes: float) -> void:
	var t0 := Time.get_ticks_msec()
	var at := Vector2(floorf(p.position.x) + 0.5, floorf(p.position.z) + 0.5)
	var here := []
	var menu := []
	var pieces := {}
	var round_no := 0
	while Time.get_ticks_msec() - t0 < minutes * 60000.0 and Game.state == Game.State.PLAYING:
		round_no += 1
		var did: PackedStringArray = []
		# over land nobody has seen, another way each time
		p.creative = true
		clock(12, 10.0)
		await put_down(p.position.x, p.position.z, 30.0)
		p.yaw = round_no * 2.4
		p.pitch = 0.0
		var from := p.position
		press("move_forward", true)
		press("sprint", true)
		await wait(30.0)
		let_go()
		did.append("flew %.0f" % p.position.distance_to(from))
		p.flying = false
		p.creative = false
		# the nearest beast still alive, by somebody who doesn't die of it
		did.append(await _long_beast())
		for s: String in ["inventory", "map", "journal"]:
			await tap(s)
			await wait(1.0)
			await key(KEY_ESCAPE)
			await wait(0.3)
			if Game.state != Game.State.PLAYING: Game.set_state(Game.State.PLAYING)
		if round_no % 3 == 0:
			var to: String = Dims.EMBER if round_no % 2 == 1 else Dims.SKY
			main.survival.health = 20.0
			main.dims.travel(to)
			var there := await until(func() -> bool: return Game.state == Game.State.PLAYING and main.dims.dim == to and not main.dims.traveling, 70.0)
			await wait(8.0)
			main.survival.health = 20.0
			main.dims.travel(Dims.OVER)
			var home := await until(func() -> bool: return Game.state == Game.State.PLAYING and main.dims.dim == Dims.OVER and not main.dims.traveling, 70.0)
			check("round %d: to %s and home" % [round_no, to], there and home)
			did.append(to)
		if _died != "":
			did.append("died: " + _died)
			await _get_up()
		if Audio._last_song >= 0: pieces[Audio._last_song] = true
		if round_no % 2 == 0:
			_timing = false
			await leave()
			await wait(4.0)
			menu.append(Census.take(get_tree()))
			if not await open(_worlds[0], ""): break
			_prev = 0
			_timing = true
			did.append("saved and opened again")
		main.mobs.clear()
		main.beasts.out.clear()
		main.mobs.spawning = false
		await put_down(at.x, at.y)
		clock(12, 10.0)
		fair_weather()
		await wait(8.0)
		var c := Census.take(get_tree())
		here.append(c)
		main.mobs.spawning = true
		say("  round %d, %.0f min: %s" % [round_no, (Time.get_ticks_msec() - t0) / 60000.0, ", ".join(did)])
		say("    %d MB, %d MB in all, %d objects, %d nodes, %d in no tree, %d chunks, world.json %d KB" % [c["memory (KB)"] / 1024, int(c.get("memory of the whole program (KB)", 0)) / 1024, c.objects, c.nodes, c["nodes in no tree"],
			main.world.chunks.size(), FileAccess.get_file_as_bytes(Game.world_dir() + "/world.json").size() / 1024])
		finish()
		_times.clear()
		_slow.clear()
		_prev = 0
		_timing = true
		var f := FileAccess.open(folder + "/census.json", FileAccess.WRITE)
		if f != null: f.store_string(JSON.stringify({"here": here, "menu": menu}))
	say("  %d rounds, %d pieces of music heard, %d beasts beaten" % [round_no, pieces.size(), BeastManager.notes().keys().filter(BeastManager.is_beaten).size()])
	for w: Array in [["at the same spot", here, 2], ["in the menu", menu, 1]]:      # (each second round opens the world again)
		var more := Census.creeps(w[1], w[2])
		check("nothing creeps up %s" % w[0], more.is_empty(), "%d counts%s" % [w[1].size(), "" if w[1].size() >= 5 else ", too few to say"])
		for m: Dictionary in more.slice(0, 40): say("      %s: %d, later %d" % [m.what, m.from, m.to])

func _long_beast() -> String:
	var rm: BeastManager = main.beasts
	var inv: Inventory = main.inventory
	var near := rm.around(p.position.x, p.position.z, 1500.0).filter(func(o) -> bool: return not BeastManager.is_beaten(o.id))
	if near.is_empty(): return "no beast"
	var r: Dictionary = near[0]
	for i in 4: inv.armor[i] = Items.mk_stack(PlaytestCapture._named("Iron " + ["Helmet", "Chestplate", "Leggings", "Boots"][i]), 1)
	inv.slots[0] = Items.mk_stack(PlaytestCapture._named("Iron Sword"), 1)
	inv.changed()
	main.interaction.select(0)
	clock(12, 22.0)
	await put_down(float(r.x) + 10.5, float(r.z) + 0.5)
	if not await until(func() -> bool: return rm.out.has(r.id), 15.0): return "%s wasn't home" % r.name
	_seen_do = {"far": 0.0, "up": 0.0}
	for i in 6:
		if _died != "" or not is_instance_valid(rm.out.get(r.id)) or BeastManager.is_beaten(r.id): break
		main.survival.health = 20.0
		main.survival.hunger = 20.0
		await _duel(rm.out[r.id], 8.0, true)
	return "%s %s" % ["beat" if BeastManager.is_beaten(r.id) else "fought", r.name]
