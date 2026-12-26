extends RefCounted
## Where you are between the poles (world/globe.gd): in words, on the map, the compass and under the coordinates, and the
## Journal's chapter of the year, which counts what you do with it.

const JournalScript := preload("res://world/journal.gd")
const MapScreen := preload("res://ui/map_screen.gd")
const Compass := preload("res://ui/compass.gd")
const O := Vector3i(8, 108, 8)

class Nav extends Navigation:
	var at := Vector3(2, 60, 2)
	var d := Dims.OVER
	func dim() -> String: return d
	func player_pos() -> Vector3: return at
	func rumour_rings() -> Array[Dictionary]: return []
	func creative() -> bool: return false

var tree: SceneTree
var world: VoxelWorld
var seasons: Seasons
var p: Player
var said: Array = []
var did := {}

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99, 4)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame
	seasons = Seasons.new(world, {"day": 1, "time": 0.5})
	p = Player.new()
	p.world = world
	Events.on("toast", _hear)
	Events.on("year", _see)

func _hear(d: Dictionary) -> void: said.append(String(d.text))
func _see(d: Dictionary) -> void: did[String(d.what)] = int(did.get(String(d.what), 0)) + int(d.get("count", 1))

func _fresh() -> Almanac:
	said.clear()
	did.clear()
	var a := Almanac.new()
	a.setup(seasons, p)
	return a

func test_the_way_to_the_equator_and_the_poles() -> String:
	for w: Array in [[0.0, true, "The north pole", 5500.0], [0.0, false, "The equator", 3500.0], [3500.0, true, "The north pole", 9000.0],
			[4000.0, true, "The equator", 500.0], [4000.0, false, "The south pole", 8500.0], [-6000.0, false, "The north pole", 500.0],
			[-6000.0, true, "The equator", 8500.0], [13000.0, false, "The equator", 8500.0]]:
		var m := Globe.ahead(w[0], w[1])
		if m.name != w[2] or absf(m.far - w[3]) > 0.1: return "from %d going %s: %s, %d" % [w[0], "north" if w[1] else "south", m.name, m.far]
	for w: Array in [[0.0, "the mild north", "35° north"], [3500.0, "on the equator", "0°"], [2500.0, "near the equator", "10° north"], [-2500.0, "the cold north", "60° north"],
			[-5490.0, "at the north pole", "90° north"], [7000.0, "the mild south", "35° south"], [-3500.0, "the far north", "70° north"]]:
		var got := [Globe.belt(Globe.lat(w[0])), Globe.degrees(Globe.lat(w[0]))]
		if got != [w[1], w[2]]: return "at %d: %s" % [w[0], got]
	var names := Globe.lines(-10000, 16000).map(func(l: Dictionary) -> String: return "%s %d" % [l.name, l.z])
	names.sort()
	return "" if names == ["Equator 3500", "North pole -5500", "Polar circle -3150", "Polar circle -7850", "Polar circle 10150", "Polar circle 14850", "South pole 12500"] else str(names)

## the map tells the date and how far it is; an older world and the Emberdeep know nothing of poles
func test_the_map_says_where_you_are() -> String:
	var nav := Nav.new()
	nav.waypoints = Waypoints.new()
	var map: MapScreen = MapScreen.new()
	tree.root.add_child(map)
	map.open(nav)
	seasons.today = 1.5
	var here := map.whereabouts(nav.at)
	nav.d = Dims.EMBER
	var ember := map.whereabouts(nav.at)
	nav.d = Dims.OVER
	world.gen_version = 3
	var old := map.whereabouts(nav.at)
	world.gen_version = 4
	map.close()
	map.free()
	nav.free()
	if here != "You: 2, 60, 2 · the mild north\nSpring, the 8th of Thaw\nThe north pole: 5.5 km north\nThe equator: 3.5 km south": return here
	if ember != "You: 2, 60, 2": return "in the Emberdeep: " + ember
	return "" if old == "You: 2, 60, 2\nSpring, the 8th of Thaw" else "in an old world: " + old

func test_the_compass_says_what_lies_that_way() -> String:
	var nav := Nav.new()
	var c: Compass = Compass.new()
	c.nav = nav
	var got := [c._globe(0.0, 3.0), c._globe(0.0, 357.0), c._globe(0.0, 180.0), c._globe(0.0, 90.0), c._globe(0.0, 20.0)]
	nav.d = Dims.SKY
	got.append(c._globe(0.0, 0.0))
	c.free()
	nav.free()
	return "" if got == ["The north pole · 5.5 km", "The north pole · 5.5 km", "The equator · 3.5 km", "", "", ""] else str(got)

## walking over a line is said once, walking along it isn't said again and again, and being put down there not at all
func test_crossing_the_lines() -> String:
	var a := _fresh()
	seasons.today = 1.5
	var z := 3400.0
	var go := func(to: float) -> void:
		while absf(z - to) > 0.5:
			z = move_toward(z, to, 10.0)
			p.position = Vector3(8, 200, z)
			seasons.lat = Globe.lat(z)
			a.look()
	go.call(3600.0)
	var over := did.duplicate()
	for i in 4:
		z += 0.0
		go.call(3480.0 if i % 2 == 0 else 3520.0)
	var words := said.duplicate()
	z = -3000.0                         # (somewhere else at once)
	go.call(-3010.0)
	go.call(-3300.0)
	go.call(-3000.0)
	go.call(-3300.0)
	var polar := said.slice(words.size())
	a.free()
	seasons.lat = Seasons.HOME
	if over != {"equator": 1} or did != over: return "counted %s, then %s" % [over, did]
	if words.size() != 1 or not String(words[0]).contains("equator"): return "at the equator: %s" % [words]
	return "" if polar.size() == 1 and String(polar[0]).contains("polar circle") else "at the circle: %s" % [polar]

func test_walking_on_a_frozen_lake() -> String:
	for x in range(-6, 7):
		for y in range(0, 6): world.set_block(O.x + x, O.y + y, O.z, Blocks.AIR)
		world.set_block(O.x + x, O.y - 1, O.z, Blocks.ICE, Frost.MARK)
	var a := _fresh()
	var walk := func() -> void:
		for i in 11:
			p.position = Vector3(O.x - 5 + i + 0.5, O.y, O.z + 0.5)
			a.look()
	p.on_ground = true
	walk.call()
	var ice := int(did.get("ice", 0))
	did.clear()
	p.on_ground = false                  # flown over
	a._ice = false
	walk.call()
	var flown := did.duplicate()
	p.on_ground = true
	for x in range(-6, 7): world.set_block(O.x + x, O.y - 1, O.z, Blocks.ICE, 0)      # a floor somebody laid
	walk.call()
	a.free()
	if ice < 9 or ice > 10: return "10 blocks of ice count as %d" % ice
	return "" if flown.is_empty() and did.is_empty() else "flown %s, laid %s" % [flown, did]

func test_the_sun_at_midnight() -> String:
	var a := _fresh()
	for y in range(0, 12): world.set_block(O.x, O.y + y, O.z, Blocks.AIR)
	p.position = Vector3(O) + Vector3(0.5, 0, 0.5)
	var counts := []
	for w: Array in [[72.0, 8.99], [72.0, 8.5], [35.0, 8.99], [72.0, 38.99], [-72.0, 38.99]]:
		did.clear()
		seasons.lat = w[0]
		seasons.today = w[1]
		a.look()
		counts.append(int(did.get("midnight_sun", 0)))
	a.free()
	seasons.lat = Seasons.HOME
	return "" if counts == [1, 0, 0, 0, 1] else str(counts)

func test_the_harvests_that_count() -> String:
	_fresh().free()
	var out := []
	for w: Array in [[1.5, false, 7], [28.5, false, 7], [28.5, false, 5], [46.5, false, 7], [46.5, true, 7], [16.5, true, 7]]:
		seasons.today = w[0]
		for y in range(0, 12): world.set_block(O.x, O.y + y, O.z, Blocks.GLASS if y == 4 and w[1] else Blocks.AIR)
		did.clear()
		Farming.reaped(world, O, Blocks.WHEAT, w[2])
		out.append(did.keys())
	return "" if out == [[], ["harvest"], [], [], ["glasshouse"], []] else str(out)

## the chapter is done by doing it, and nothing else; an old world leaves out what it can't have
func test_the_chapter() -> String:
	var keep := Game.world_info
	Game.world_info = {"gen": 4}
	seasons.today = 1.5
	var j: Node = JournalScript.new()
	tree.root.add_child(j)
	j.setup(Inventory.new(), false, "")
	var bad := ""
	var ch: Dictionary = JournalScript.chapters().filter(func(c: Dictionary) -> bool: return c.id == "turning_year")[0]
	for q: Dictionary in ch.quests:
		var t: Dictionary = q.tasks[0]
		Events.emit_event("year", {"what": t.what, "count": int(t.count) - 1})
		if j.status(q.id) == "done": bad = "%s is done too soon" % q.id
		Events.emit_event("year", {"what": t.what})
	for q: Dictionary in ch.quests:
		if j.status(q.id) != "done" and bad == "": bad = "%s: %s" % [q.id, j.status(q.id)]
	# what waits for a season isn't the next thing to do
	var harvest: Dictionary = ch.quests[0]
	var early := JournalScript.in_season(harvest)
	seasons.today = 28.5
	var autumn := JournalScript.in_season(harvest)
	Game.world_info = {"gen": 3}
	var old := JournalScript.all_quests().map(func(q: Dictionary) -> String: return q.id)
	Game.world_info = keep
	j.free()
	if bad != "": return bad
	if early or not autumn: return "the harvest is on in spring %s, in autumn %s" % [early, autumn]
	return "" if old.has("ty_ice") and not old.has("ty_equator") and not old.has("ty_sun") else "an old world lists %s" % [old]

func test_zz_cleanup() -> String:
	Events.off("toast", _hear)
	Events.off("year", _see)
	seasons.stop()
	seasons.world = null
	p.free()
	world.queue_free()
	await tree.process_frame
	return ""
