extends RefCounted
## Finding your way (stage 4b), the parts with no world: waypoints (names, colours, rename, hide, delete,
## the death point and getting back to it, saving and reading back through JSON), compass headings and
## bearings against the player's own look direction, where the compass and minimap put things, and the
## map colours of a chunk (grass, water over sand, the void).

const Compass := preload("res://ui/compass.gd")
const Minimap := preload("res://ui/minimap.gd")

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_waypoints_add_rename_hide_delete() -> String:
	var w := Waypoints.new()
	w._announce = false
	var a := w.add(Vector3i(10, 64, -5), "over")
	var b := w.add(Vector3i(0, 70, 0), "over")
	var c := w.add(Vector3i(3, 40, 3), "ember", "  Lava lake  ")
	if String(a.name) != "Waypoint 1" or String(b.name) != "Waypoint 2": return "default names %s, %s" % [a.name, b.name]
	if String(c.name) != "Lava lake": return "name not trimmed: '%s'" % c.name
	if Color(a.color).is_equal_approx(b.color): return "two new waypoints in a row share a colour"
	if w.in_dim("over").size() != 2 or w.in_dim("ember").size() != 1: return "per-dimension lists"
	if not w.rename(int(b.id), "Home") or String(w.find(int(b.id)).name) != "Home": return "rename"
	if w.rename(int(b.id), "   "): return "renamed to blank"
	if String(w.add(Vector3i.ZERO, "over").name) != "Waypoint 2": return "the next free number after renaming one"
	if not w.set_shown(int(a.id), false) or w.shown_in("over").size() != 2: return "hiding"
	var col: Color = a.color
	w.cycle_color(int(a.id))
	if Color(w.find(int(a.id)).color).is_equal_approx(col): return "colour didn't change"
	if not w.remove(int(c.id)) or not w.in_dim("ember").is_empty(): return "delete"
	if w.remove(999): return "deleted a waypoint that isn't there"
	var long := w.add(Vector3i.ZERO, "sky", "x".repeat(80))
	if String(long.name).length() != Waypoints.MAX_NAME: return "long name kept %d chars" % String(long.name).length()
	return ""

func test_pin_shapes() -> String:
	var w := Waypoints.new()
	w._announce = false
	var a := w.add(Vector3i.ZERO, "over")
	var b := w.add(Vector3i.ZERO, "over", "Way home", null, "portal")
	if String(a.shape) != "gem" or String(b.shape) != "portal": return "shapes %s, %s" % [a.shape, b.shape]
	if w.cycle_shape(int(a.id)) != "house" or w.cycle_shape(int(a.id), true) != "gem": return "cycling on and back"
	if w.cycle_shape(int(a.id), true) != Waypoints.SHAPES[-1]: return "back from the first shape isn't the last"
	var back := Waypoints.new()
	back._announce = false
	back.from_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	if String(back.list[1].shape) != "portal": return "shape lost in the file"
	# a file from before shapes, and one from a later version
	back.from_dict({"waypoints": [{"pos": [1, 2, 3]}, {"pos": [1, 2, 3], "shape": "volcano"}]})
	if String(back.list[0].shape) != "gem" or String(back.list[1].shape) != "gem": return "old or unknown shapes aren't gems"
	return ""

## a pin's first picture comes from where you stand: rock overhead means underground, a tree or the sea doesn't
func test_pin_guess() -> String:
	var world := VoxelWorld.new(4242)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while not world.is_ready_at(8, 8) and Time.get_ticks_msec() - t0 < 60000:
		world.update(Vector3(8, 98, 8))
		await tree.process_frame
	var err := "the world never loaded"
	if world.is_ready_at(8, 8):
		err = ""
		for y in range(90, Blocks.CH): world.set_block(8, y, 8, Blocks.AIR)
		var at := Vector3i(8, 90, 8)
		for c in [[Blocks.AIR, "gem"], [Blocks.LEAVES, "gem"], [Blocks.PINE_LOG, "gem"], [Blocks.WATER, "gem"], [Blocks.ICE, "gem"], [Blocks.STONE, "pick"]]:
			world.set_block(8, 100, 8, c[0])
			var got := Navigation.guess_shape(world, at, "over")
			if err == "" and got != c[1]: err = "block %d overhead gives a %s, not a %s" % [c[0], got, c[1]]
		if err == "" and Navigation.guess_shape(world, at, "ember") != "gem": err = "a pickaxe under the Emberdeep's roof"
	world.queue_free()
	await tree.process_frame
	return err

func test_death_point_and_getting_back() -> String:
	var w := Waypoints.new()
	w._announce = false
	w.set_death(Vector3i(100, 30, -40), "over")
	if not w.death_in("over") or w.death_in("ember"): return "death point dimension"
	if w.check_death_reached(Vector3(110.5, 30, -40.5), "over"): return "cleared from 10 blocks away"
	if w.check_death_reached(Vector3(100.5, 30, -40.5), "ember"): return "cleared from another dimension"
	if w.check_death_reached(Vector3(101.5, 50, -40.5), "over"): return "cleared from 20 blocks above"
	if not w.check_death_reached(Vector3(101.9, 30.5, -39.0), "over"): return "not cleared when back"
	if w.death_in("over"): return "still there"
	return ""

func test_waypoints_survive_json() -> String:
	var w := Waypoints.new()
	w._announce = false
	w.add(Vector3i(-12, 64, 900), "over", "Mine")
	var b := w.add(Vector3i(5, 80, 5), "sky")
	w.set_shown(int(b.id), false)
	w.set_death(Vector3i(1, 2, 3), "ember")
	var back := Waypoints.new()
	back._announce = false
	back.from_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	if back.list.size() != 2: return "%d waypoints back" % back.list.size()
	var m := back.list[0]
	if String(m.name) != "Mine" or Vector3i(m.pos) != Vector3i(-12, 64, 900) or String(m.dim) != "over": return "first: %s" % [m]
	if not Color(m.color).is_equal_approx(w.list[0].color): return "colour %s vs %s" % [m.color, w.list[0].color]
	if bool(back.list[1].shown): return "hidden came back shown"
	if not back.death_in("ember") or Vector3i(back.death.pos) != Vector3i(1, 2, 3): return "death point %s" % [back.death]
	if int(back.add(Vector3i.ZERO, "over").id) <= int(b.id): return "ids reused after loading"
	# junk is skipped, not fatal
	var junk := Waypoints.new()
	junk._announce = false
	junk.from_dict({"waypoints": [{"pos": [1, 2]}, "nope", {"pos": [1, 2, 3], "name": "ok"}], "death": {"pos": "x"}})
	if junk.list.size() != 1 or not junk.death.is_empty(): return "junk: %s %s" % [junk.list, junk.death]
	return ""

func test_headings_match_where_you_look() -> String:
	var p := Player.new()
	for deg in [0.0, 37.0, 90.0, 145.0, 180.0, 233.0, 270.0, 359.0]:
		p.yaw = deg_to_rad(deg)
		var d := p.look_dir()
		var want := Navigation.bearing(Vector3.ZERO, Vector3(d.x, 0, d.z) * 10.0)
		var got := Navigation.heading_of(p.yaw)
		if absf(Navigation.relative(want, got)) > 0.01: return "yaw %d°: heading %.1f, looking toward %.1f" % [deg, got, want]
	p.free()
	if absf(Navigation.bearing(Vector3.ZERO, Vector3(0, 0, -5)) - 0.0) > 0.01: return "north isn't -z"
	if absf(Navigation.bearing(Vector3.ZERO, Vector3(5, 0, 0)) - 90.0) > 0.01: return "east isn't +x"
	if absf(Navigation.relative(350.0, 10.0) + 20.0) > 0.01: return "relative wraps"
	return ""

func test_compass_and_minimap_placement() -> String:
	if absf(Compass.x_of(0.0) - Compass.WIDTH * 0.5) > 0.01: return "straight ahead isn't the middle"
	if Compass.x_of(45.0) <= Compass.x_of(0.0): return "right isn't to the right"
	if not is_nan(Compass.x_of(120.0)): return "behind you shows on the strip"
	if Compass.distance_text(12.4) != "12 m" or Compass.distance_text(2345.0) != "2.3 km": return "distances: %s %s" % [Compass.distance_text(12.4), Compass.distance_text(2345.0)]
	if Minimap.step_zoom(2.0, 1) != 3.0 or Minimap.step_zoom(2.0, -1) != 1.5: return "zoom steps"
	if Minimap.step_zoom(4.0, 1) != 4.0 or Minimap.step_zoom(0.5, -1) != 0.5: return "zoom limits"
	var mm := Minimap.new()
	# north up: a point north of you is above the middle, east is right
	var n := mm.to_screen(Vector3(0, 0, -10), Vector3.ZERO, 0.0)
	var e := mm.to_screen(Vector3(10, 0, 0), Vector3.ZERO, 0.0)
	if not (n.y < 0.0 and absf(n.x) < 0.01) or not (e.x > 0.0 and absf(e.y) < 0.01): return "north up: %s %s" % [n, e]
	# turning with you, facing east (90°): a point east of you is straight up
	var e2 := mm.to_screen(Vector3(10, 0, 0), Vector3.ZERO, deg_to_rad(90.0))
	if not (e2.y < 0.0 and absf(e2.x) < 0.01): return "facing east, east is at %s" % e2
	mm.free()
	return ""

func test_map_colors_of_a_chunk() -> String:
	MapColors.build()
	var c := Chunk.new(0, 0)
	# west half: grass at y 40; east half: sand at 30 under 4 of water; one corner: nothing at all
	for z in 16:
		for x in 16:
			if x == 15 and z == 15:
				continue
			if x < 8:
				for y in 41: c.set_block(x, y, z, Blocks.STONE)
				c.set_block(x, 40, z, Blocks.GRASS)
			else:
				for y in 31: c.set_block(x, y, z, Blocks.SAND)
				for y in range(31, 35): c.set_block(x, y, z, Blocks.WATER)
	c.top = 60
	for i in Blocks.AREA:
		c.tints[i * 3] = 120; c.tints[i * 3 + 1] = 200; c.tints[i * 3 + 2] = 90
	var px := MapColors.tile(MapColors.snapshot(c, null, null))
	if px.size() != 16 * 16 * 4: return "tile size %d" % px.size()
	var grass := _px(px, 3, 3)
	var water := _px(px, 12, 3)
	var empty := _px(px, 15, 15)
	if grass.a < 0.99 or grass.g <= grass.r or grass.g <= grass.b: return "grass reads %s" % grass
	if water.b <= water.r or water.b <= water.g * 0.9: return "water reads %s" % water
	if empty.a > 0.0: return "an empty column isn't see-through"
	return ""

static func _px(px: PackedByteArray, x: int, z: int) -> Color:
	var o := (x + z * 16) * 4
	return Color(px[o] / 255.0, px[o + 1] / 255.0, px[o + 2] / 255.0, px[o + 3] / 255.0)
