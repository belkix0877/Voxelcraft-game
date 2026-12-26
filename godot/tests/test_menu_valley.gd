extends RefCounted
## The living valley behind the main menu (world/menu_valley.gd) and the title over it (ui/ui_root.gd, ui/menu_row.gd).

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_the_hours_run_on_without_a_jump() -> String:
	var total := MenuValley.loop_seconds()
	if total < 180.0 or total > 300.0: return "one round takes %d seconds" % int(total)
	var last := MenuValley.hour_at(0.0)
	for i in range(1, int(total * 4.0) * 2):       # two rounds, four times a second
		var h := MenuValley.hour_at(i * 0.25)
		if h < last: return "time runs back at %.2f s" % (i * 0.25)
		if h - last > 0.02: return "time jumps by %.3f at %.2f s" % [h - last, i * 0.25]
		last = h
	if absf(MenuValley.hour_at(total) - 1.0 - MenuValley.hour_at(0.0)) > 0.001: return "the second evening starts at another hour"
	return ""

func test_the_camera_goes_and_comes_back() -> String:
	if MenuValley.way_at(0.0, 50.0, 4.0) != 0.0: return "doesn't start at the start"
	if absf(MenuValley.way_at(52.0, 50.0, 4.0) - 1.0) > 0.001: return "doesn't rest at the far end"
	if MenuValley.way_at(107.0, 50.0, 4.0) > 0.001: return "doesn't come back"
	var last := 0.0
	for i in 1200:
		var k := MenuValley.way_at(i * 0.1, 50.0, 4.0)
		if absf(k - last) > 0.004: return "a jerk at %.1f s" % (i * 0.1)
		last = k
	return ""

func test_everyone_stands_on_dry_land() -> String:
	var spot := MenuValley.spot_data()
	for k in ["seed", "gen", "from", "to", "fire", "graze"]:
		if not spot.has(k): return "menu_valley.json has no \"%s\"" % k
	var gen := WorldGen.new(int(spot.seed))
	gen.gen_version = int(spot.gen)
	var where := [["the fire", spot.fire[0], spot.fire[1]]]
	for g in spot.graze:
		if not MobModel.has_model(String(g[0])): return "nobody is called %s" % g[0]
		where.append(["a " + String(g[0]), g[1], g[2]])
	for w in where:
		if _column(gen, floori(w[1]), floori(w[2])) != Blocks.GRASS: return "%s at %s, %s isn't on grass" % w
	for end in ["from", "to"]:
		var at: Array = spot[end].at
		if float(at[1]) < _top + 2.0 and _column(gen, floori(at[0]), floori(at[2])) != -1 and float(at[1]) < _top + 2.0:
			return "the camera is in the ground at \"%s\"" % end
	return ""

## the heron's beat is one or two blocks of water from end to end
func test_the_heron_wades_in_shallow_water() -> String:
	var spot := MenuValley.spot_data()
	var gen := WorldGen.new(int(spot.seed))
	gen.gen_version = int(spot.gen)
	var a: Array = spot.heron[0]; var b: Array = spot.heron[1]
	for i in 27:
		var x := lerpf(a[0], b[0], i / 26.0); var z := lerpf(a[1], b[1], i / 26.0)
		_column(gen, floori(x), floori(z))
		if _top < Blocks.SEA - 2 or _top >= Blocks.SEA: return "at %.1f, %.1f the ground is at %d" % [x, z, _top]
	return ""

func test_the_heron_fishes_and_rests() -> String:
	var h := Heron.new(Vector3(0, 10, 0), Vector3(12, 10, 0), 0.9, 5)
	var err := ""
	var seen := {}
	var deepest := 1.0
	var stood := false
	for i in 60 * 240:
		var was := h.position
		var faced := h.rotation.y
		h.live(1.0 / 60.0, false)
		seen[h.doing] = true
		stood = stood or h.one_leg > 0.95
		if h.position.distance_to(was) > 0.02: err = "it jumped"
		if absf(wrapf(h.rotation.y - faced, -PI, PI)) > Heron.TURN / 60.0 + 0.001: err = "it spun round"
		if h.position.y != 10.0 or h.position.x < -0.01 or h.position.x > 12.01 or absf(h.position.z) > 0.01: err = "it left the shallows: %s" % h.position
		if h.doing == "strike": deepest = minf(deepest, h.bill_tip().y)
	for d in ["stand", "look", "wade", "stalk", "strike", "gulp"]:
		if not seen.has(d): err = "never did: " + d
	if not stood: err = "never stood on one leg"
	if deepest > -0.02: err = "its bill stops %.2f above the water" % deepest
	for i in 60 * 6: h.live(1.0 / 60.0, true)
	if h.doing != "hunch" or h.one_leg < 0.95: err = "it doesn't rest at night"
	h.free()
	return err

func test_a_light_rain_passes_in_one_loop_of_three() -> String:
	var loop := MenuValley.loop_seconds()
	for which in 3:
		var wet := 0
		var last := 0.0
		for i in int(loop * 3.0 * 4.0):
			var r := MenuValley.rain_at(i * 0.25, which)
			if r > MenuValley.SHOWER_RAIN + 0.001: return "it pours"
			if absf(r - last) > 0.05: return "it starts or stops at once"
			last = r
			if r > 0.1: wet += 1
		if wet * 0.25 < 25.0 or wet * 0.25 > 45.0: return "%.0f s of rain in three loops" % (wet * 0.25)
	return ""

var _chunks := {}
var _top := 0
func _column(gen: WorldGen, x: int, z: int) -> int:
	var k := Vector2i(x >> 4, z >> 4)
	if not _chunks.has(k):
		var n := Chunk.new(k.x, k.y)
		gen.generate(n)
		n.finish_generation()
		_chunks[k] = n
	var c: Chunk = _chunks[k]
	_top = c.heights[(x & 15) + (z & 15) * 16]
	return c.blocks[(x & 15) + (z & 15) * 16 + _top * Blocks.AREA]

func test_a_very_wide_window_sees_no_further_to_the_sides() -> String:
	var side := func(shape: float) -> float: return tan(deg_to_rad(MenuValley.fov_for(60.0, shape)) * 0.5) * shape
	if MenuValley.fov_for(60.0, 16.0 / 9.0) != 60.0: return "16:9 changed"
	return "" if absf(side.call(2.37) - side.call(MenuValley.WIDEST)) < 0.001 and absf(side.call(3.56) - side.call(MenuValley.WIDEST)) < 0.001 else "it does"

## the world draws a circle of chunks, not a square: waiting for the corners would keep the picture up for ever
func test_the_valley_shows_at_every_render_distance() -> String:
	var err := ""
	for rd in [4, 5, 6]:
		var w := VoxelWorld.new(77, 3)
		w.render_distance = rd
		var v := MenuValley.new()
		v.world = w
		v._waiting = []
		v._fire = Campfire.new()
		var at := Vector2i(floori(v.eye().x / 16.0), floori(v.eye().z / 16.0))
		if v.ready_to_show(): err = "it shows before its land is there"
		for z in range(-rd, rd + 1):
			for x in range(-rd, rd + 1):
				if x * x + z * z > rd * rd + 1: continue
				var c := Chunk.new(at.x + x, at.y + z)
				c.shown_seq = 1
				w.chunks[at + Vector2i(x, z)] = c
		if not v.ready_to_show(): err = "never at a render distance of %d" % rd
		w.chunks.clear()
		v._fire.free()
		v.free()
		w.free()
		if err != "": return err
	return ""

func test_the_picture_when_the_valley_is_too_much() -> String:
	var was = Settings.get_value("menu_scene")
	Settings.set_value("menu_scene", "living")
	var got := MenuValley.wanted()
	Settings.set_value("menu_scene", was)
	if DisplayServer.get_name() == "headless" and got: return "the valley was wanted with nothing to draw it"
	if not ResourceLoader.exists("res://assets/look/menu_valley.jpg"): return "there's no picture of the valley"
	return ""

func test_continue_opens_the_last_world() -> String:
	var ui := UIRoot.new()
	tree.root.add_child(ui)
	await tree.process_frame
	var bad := ""
	var worlds := Game.list_worlds()
	if worlds.is_empty():
		if ui.title_continue.words != "New world": bad = "with no world it says %s" % ui.title_continue.words
	elif not ui.title_continue.sub.contains(String(worlds[0].name)): bad = "Continue doesn't name the last world"
	var made := Game.create_world("Valley test", "5", "creative")
	made.day = 12
	made.last_played = int(Time.get_unix_time_from_system()) + 60
	Game.save_info(made)
	ui.show_screen("title")
	if bad == "" and ui.title_continue.words != "Continue": bad = "it says %s" % ui.title_continue.words
	if bad == "" and not (ui.title_continue.sub.contains("Valley test") and ui.title_continue.sub.contains("Day 12")): bad = "it says %s" % ui.title_continue.sub
	var asked := []
	var hear := func(d: Dictionary) -> void: asked.append(d.info.id)
	Events.on("play_world", hear)
	ui.title_continue.pressed.emit()
	Events.off("play_world", hear)
	if bad == "" and asked != [made.id]: bad = "pressing it opened %s" % [asked]
	Game.world_info = {}
	Game.opening = false          # (there's no game behind this menu to open it)
	Game.delete_world(made.id)
	ui.queue_free()
	await tree.process_frame
	return bad

func test_the_menu_leaves_and_comes_back_whole() -> String:
	var ui := UIRoot.new()
	tree.root.add_child(ui)
	await tree.process_frame
	ui.show_screen("worlds")
	var s: Control = ui.screens.worlds
	ui.leave_valley(0.2)
	await tree.create_timer(0.55).timeout
	var bad := ""
	if s.position.x > -20.0 or s.modulate.a > 0.05: bad = "the screen didn't slide out (%s, %s)" % [s.position.x, s.modulate.a]
	ui._back_from_leaving()
	if bad == "" and (s.position.x != 0.0 or s.modulate.a != 1.0 or not is_equal_approx(ui.dim.color.a, UIRoot.DIM)): bad = "it didn't come back whole"
	ui.queue_free()
	await tree.process_frame
	return bad
