extends RefCounted
## From village to town (docs/design/TOWNS.md): the wall, the map maker, what they chart.

var tree: SceneTree
var world: VoxelWorld
var player: Player
var v: Dictionary
var id := ""
var mid := Vector2i.ZERO
const Y := 100                           # the floor the walls stand on lies under this
var toasts: Array = []
var told: Array = []
var _info := {}

func setup(t: SceneTree) -> void:
	tree = t
	_info = Game.world_info
	Game.world_info = {"gen": 3, "progress": {"knight": true}}
	world = VoxelWorld.new(4242, 3)
	world.render_distance = 6
	tree.root.add_child(world)
	v = world.gen.structures.nearest_village(0, 0)
	id = String(v.id)
	mid = Vector2i(int(v.x), int(v.z))
	var at := Vector3(mid.x, 70, mid.y)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(at, 4).x < 81:
		world.update(at, 50.0)
		await tree.process_frame
	player = Player.new()
	player.position = Vector3(mid.x + 6.0, Y, mid.y)
	var floor: Array[Vector3i] = []
	for z in range(-54, 55):
		for x in range(-54, 55): floor.append(Vector3i(mid.x + x, Y - 1, mid.y + z))
	world.fill(floor, Blocks.STONE)
	Events.on("toast", _toast)
	Events.on("town", _town)

func _toast(d: Dictionary) -> void: toasts.append(String(d.text))
func _town(d: Dictionary) -> void: told.append(String(d.what))

func _put(x: int, y: int, z: int, b: int, m := 0) -> void: world.set_block(mid.x + x, Y + y, mid.y + z, b, m)

## a square wall so far from the well, so high
func _wall(r: int, high: int, b := Blocks.STONE) -> void:
	var all: Array[Vector3i] = []
	for y in high:
		for i in range(-r, r + 1):
			for q: Vector2i in [Vector2i(i, -r), Vector2i(i, r), Vector2i(-r, i), Vector2i(r, i)]: all.append(Vector3i(mid.x + q.x, Y + y, mid.y + q.y))
	world.fill(all, b)

func _round() -> TownWall:
	var w := TownWall.new(world, mid.x, mid.y)
	w.finish()
	return w

func test_what_is_a_wall() -> String:
	var w := _round()
	if w.unsure or w.closed or not w.open_wide or not w.gaps.is_empty(): return "open ground: %s" % [[w.unsure, w.closed, w.open_wide, w.gaps]]
	_wall(15, 1)
	w = _round()
	if w.closed or not w.open_wide: return "a wall one block high holds"
	_wall(15, 2)
	w = _round()
	if not w.closed or w.inside < 800: return "a wall two high: closed %s, %d inside" % [w.closed, w.inside]
	# steps up to it from inside are for you to look out; from outside they're a way in
	_put(14, 0, 3, Blocks.STONE)
	if not _round().closed: return "steps inside open the wall"
	_put(14, 0, 3, Blocks.AIR)
	_put(16, 0, 3, Blocks.STONE)
	w = _round()
	if w.closed or w.gaps.size() != 1: return "a step outside: %s %s" % [w.closed, w.gaps]
	if absi(w.gaps[0].x - mid.x - 15) > 1 or w.gaps[0].z != mid.y + 3: return "the step is at 16, 3, not %s" % (w.gaps[0] - Vector3i(mid.x, Y, mid.y))
	_put(16, 0, 3, Blocks.AIR)
	return ""

func test_gaps_are_found() -> String:
	_wall(15, 2)
	for y in 2: _put(4, y, -15, Blocks.AIR)
	var w := _round()
	if w.closed or w.gaps.size() != 1 or w.gaps[0] != Vector3i(mid.x + 4, Y, mid.y - 15): return "one gap: %s" % [w.gaps]
	if not w.where().begins_with("a gap to the north, 16 blocks"): return "in words: " + w.where()
	for y in 2:
		_put(-15, y, 2, Blocks.AIR)
		_put(-15, y, 3, Blocks.AIR)
	w = _round()
	if w.gaps.size() != 3: return "three places open: %s" % [w.gaps]
	# a door is a gate, open or shut, and thorns keep them out
	_put(4, 0, -15, Structures.DOOR, 0)
	_put(4, 1, -15, Structures.DOOR, Structures.DOOR_TOP)
	_put(-15, 0, 2, int(Data.block_ids.BRAMBLE_HEDGE))
	_put(-15, 0, 3, int(Data.block_ids.BRAMBLE_HEDGE))
	w = _round()
	if not w.closed: return "a gate and a hedge: %s" % [w.gaps]
	_wall(15, 2, Blocks.AIR)
	_wall(6, 2)
	_wall(5, 2)
	w = _round()
	_wall(6, 2, Blocks.AIR)
	_wall(5, 2, Blocks.AIR)
	if w.closed or w.inside >= TownWall.LEAST: return "a box round the well is a town: %d" % w.inside
	return ""

func _towns(saved = null) -> Towns:
	var t := Towns.new(world, saved)
	t.player = player
	return t

func test_a_map_maker_wants_a_view() -> String:
	var at := Vector3i(mid.x + 20, Y, mid.y + 20)
	var bed := PlaytestCapture.raise_tower(world, at)
	var h := Towns.home(world, bed)
	if h.lacks != "" or not h.view: return "the tower: %s" % h
	var t := _towns()
	for q: Dictionary in t._near(): t._meet(q)
	t.known[id].rank = 1
	t.beds[id] = {bed: ""}
	toasts.clear()
	told.clear()
	t.today = 5.0
	t.dawn()
	var first: String = t.known[id].people[0].prof if not t.known[id].people.is_empty() else "nobody"
	if first == "mapmaker" or first == "nobody": return "a hamlet's tower draws %s" % first
	t.known[id].people.clear()
	t.known[id].rank = 2
	t.dawn()
	if not t.has_map_maker(id) or not told.has("mapmaker"): return "a village's tower draws %s" % [t.known[id].people]
	# one is enough
	var second := PlaytestCapture.raise_tower(world, at + Vector3i(9, 0, 0))
	t.beds[id][second] = ""
	t.dawn()
	if t.known[id].people.size() != 2 or t.known[id].people[1].prof == "mapmaker": return "the second tower: %s" % [t.known[id].people]
	# without glass up there it's a home like any other
	for x in range(1, 4):
		for y in [8, 9]:
			for q: Vector2i in [Vector2i(x, 0), Vector2i(x, 4), Vector2i(0, x), Vector2i(4, x)]: world.set_block(at.x + q.x, at.y + y, at.z + q.y, Blocks.PLANKS)
	if Towns.home(world, bed).view: return "a view through planks"
	t.stop()
	return ""

func _go(t: Towns) -> void:
	for i in 1000:
		t.update(0.05, 5.5)
		if t._wall != null: t._wall.finish()

func test_a_village_becomes_a_town() -> String:
	var t := _towns()
	for q: Dictionary in t._near(): t._meet(q)
	var k: Dictionary = t.known[id]
	k.rank = 2
	toasts.clear()
	told.clear()
	var need := t.needs(id)
	if need.size() != 3 or need.any(func(n: Array) -> bool: return n[1]): return "it needs %s" % [need]
	for i in maxi(Towns.FULL, int(k.base) + Towns.GROWS_ON) - int(k.base):
		k.people.append({"prof": "mapmaker" if i == 0 else "farmer", "x": 0.0, "y": 0, "z": 0.0, "vi": Towns.NEW + i, "bed": Vector3i(i, 1, 0)})
	_wall(15, 2)
	for y in 2: _put(4, y, -15, Blocks.AIR)
	_go(t)
	if t.rank(id) != 2 or not String(t.known[id].gap).begins_with("a gap to the north"): return "with a gap: rank %d, %s" % [t.rank(id), k.gap]
	if not toasts.any(func(s: String) -> bool: return s.contains("nearly closed")): return "nobody says where the gap is: %s" % [toasts]
	for y in 2: _put(4, y, -15, Blocks.STONE)
	t._on_built({"id": Blocks.STONE, "pos": Vector3i(mid.x + 4, Y, mid.y - 15)})
	_go(t)
	if t.rank(id) != 3 or not told.has("wall") or not told.has("town"): return "closed: rank %d, %s, %s" % [t.rank(id), told, t.needs(id)]
	if not t.needs(id).is_empty() or not t.has_town() or t.more(id) != 2: return "a town has no next step yet"
	if not t.safe(mid.x + 50.0, mid.y) or t.safe(mid.x + 60.0, mid.y): return "how far a town is safe"
	# kept
	var again := _towns(JSON.parse_string(JSON.stringify(t.to_dict())))
	if again.rank(id) != 3 or not again.known[id].wall or not again.has_map_maker(id): return "after loading: %s" % [again.known[id]]
	again.stop()
	t.stop()
	_wall(15, 2, Blocks.AIR)
	return ""

func test_blueprints_grow_with_the_town() -> String:
	var t := _towns()
	for q: Dictionary in t._near(): t._meet(q)
	var w := Works.new(world)
	w.towns = t
	if w.most() != 16: return "without a town: %d" % w.most()
	t.known[id].rank = 3
	if w.most() != 32: return "with a town: %d" % w.most()
	# a hall of 30 x 20 x 26, on a floor of stone: drawn up, turned, kept and read again
	var all: Array[Vector3i] = []
	for y in 20:
		for z in 26:
			for x in 30:
				if x == 0 or z == 0 or x == 29 or z == 25 or y == 19: all.append(Vector3i(mid.x - 40 + x, Y + y, mid.y - 45 + z))
	world.fill(all, Blocks.PLANKS)
	var why := [""]
	var a := Vector3i(mid.x - 40, Y, mid.y - 45)
	if Blueprint.capture(world, a, a + Vector3i(29, 0, 25), why) != null or why[0] != "big": return "a small blueprint of a big hall: %s" % why[0]
	var t0 := Time.get_ticks_usec()
	var p := Blueprint.capture(world, a, a + Vector3i(29, 0, 25), why, w.most())
	var took := (Time.get_ticks_usec() - t0) / 1000.0
	if p == null or p.size != Vector3i(30, 21, 26): return "the hall: %s %s" % [why[0], p.size if p != null else null]
	var q := Blueprint.from_dict(JSON.parse_string(JSON.stringify(p.turned(1).to_dict())))
	if q == null or q.size != Vector3i(26, 21, 30) or q.blocks() != p.blocks(): return "turned and kept"
	t0 = Time.get_ticks_usec()
	Ghost.mesh_of(p)
	print("  a hall of 30 x 20 x 26: %.0f ms to draw up, %.0f ms for its picture" % [took, (Time.get_ticks_usec() - t0) / 1000.0])
	world.fill(all, Blocks.AIR)
	t.stop()
	w.stop()
	return ""

func test_what_the_map_maker_knows() -> String:
	var t0 := Time.get_ticks_msec()
	var all := Charts.look(world.gen, mid.x, mid.y, {"village:" + id: true})
	print("  looking for places took %d ms: %s" % [Time.get_ticks_msec() - t0, all.map(func(o: Dictionary) -> String: return "%s (%s, %d)" % [o.name, o.way, o.price])])
	var kinds := all.map(func(o: Dictionary) -> String: return o.kind)
	for k in ["hollow", "barrow", "village"]:
		if not kinds.has(k): return "no %s within reach: %s" % [k, kinds]
	var hollow: Dictionary = all[0]
	var real: Dictionary = world.gen.structures.hollows.nearest(mid.x, mid.y, Charts.FAR.hollow)
	if Vector2(hollow.x - real.pool.x, hollow.z - real.pool.y).length() > 0.5 and Vector2(hollow.x - mid.x, hollow.z - mid.y).length() > Vector2(real.pool.x - mid.x, real.pool.y - mid.y).length(): return "a nearer Hollow is left out"
	# what you have is not offered again
	var skip := {"village:" + id: true}
	for o: Dictionary in all: skip[o.key] = true
	for o: Dictionary in Charts.look(world.gen, mid.x, mid.y, skip):
		if skip.has(o.key): return "offered twice: %s" % o.key
	for o: Dictionary in all:
		if int(o.price) < 2 or int(o.price) > Charts.DEAR: return "%s costs %d" % [o.name, o.price]
	return ""

class FakeMain extends RefCounted:
	var hollows = null
class FakeNav extends RefCounted:
	var main := FakeMain.new()
	var map: WorldMap
	var waypoints := Waypoints.new()

func test_a_place_is_charted() -> String:
	var t := _towns()
	for q: Dictionary in t._near(): t._meet(q)
	t.known[id].rank = 3
	var nav := FakeNav.new()
	nav.map = WorldMap.new()
	nav.map.world = world
	t.charts.nav = nav
	t.charts.update(id)
	if t.charts.knows(id): return "known at once: that was done on the spot"
	t.charts.stop_waiting()
	t.charts.update(id)
	var all := t.charts.offers(id)
	if all.size() < 3: return "offers: %s" % [all]
	var o: Dictionary = all[2]
	var inv := Inventory.new()
	var amber := int(Data.item_ids.AMBER)
	inv.add(amber, int(o.price) - 1)
	if t.charts.buy(o, inv) or inv.count(amber) != int(o.price) - 1: return "charted for too little"
	inv.add(amber, 3)
	# you've been in one corner of it already: that stays as you saw it
	var k := Vector2i(int(o.x) >> 4, int(o.z) >> 4)
	var seen := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	seen.fill(Color.MAGENTA)
	nav.map.put_tile(k, seen)
	if not t.charts.buy(o, inv) or inv.count(amber) != 2: return "not charted, or for the wrong price: %d left" % inv.count(amber)
	if t.charts.buy(o, inv): return "charted twice"
	if nav.waypoints.list.size() != 1 or nav.waypoints.list[0].shape != Charts.SHAPE[o.kind]: return "no pin: %s" % [nav.waypoints.list]
	var saved = JSON.parse_string(JSON.stringify(t.to_dict()))
	if saved.charts.had.size() != 1 or saved.charts.undrawn.size() != 1: return "saved: %s" % [saved.charts]
	var again := _towns(saved)                 # (the game ended before it was drawn: it is when you're back)
	again.charts.nav = nav
	again.charts.update("")
	again.charts.stop_waiting()
	again.charts.update("")
	if nav.map.color_at(o.x, o.z) != Color.MAGENTA: return "drawn over what you had seen: %s" % nav.map.color_at(o.x, o.z)
	if nav.map.color_at(o.x + 30, o.z).a < 0.5 or nav.map.color_at(o.x - 30, o.z + 10).a < 0.5: return "the land round it isn't on the map"
	for q: Vector2i in [Vector2i(0, 36), Vector2i(0, -36), Vector2i(36, 0), Vector2i(-36, 0)]:
		if nav.map.color_at(o.x + q.x, o.z + q.y).a < 0.5: return "a side of it is cut off: %s" % q
	if nav.map.color_at(o.x + 70, o.z).a > 0.5: return "more is drawn than they know"
	if not again.charts.to_dict().undrawn.is_empty(): return "drawn for ever"
	again.stop()
	t.stop()
	nav.map.shutdown()
	nav.map.free()
	return ""

func test_the_trade_screen_has_the_charts() -> String:
	var Panel_ := load("res://ui/trade_panel.gd")
	var inv := Inventory.new()
	inv.add(int(Data.item_ids.AMBER), 5)
	var got := []
	var charts := [{"kind": "hollow", "key": "hollow:1,1", "name": "The Drowned Hollow", "x": 1, "z": 1, "price": 9, "way": "north, about 900 blocks"},
		{"kind": "ruin", "key": "ruin:1,1", "name": "Old ruins", "x": 1, "z": 1, "price": 3, "way": "west, about 200 blocks"}]
	var p: Control = Panel_.new(inv, {"trades": [[int(Data.item_ids.AMBER), 1, Blocks.GLASS, 10]], "charts": charts, "chart": func(o: Dictionary, i: Inventory) -> bool:
		got.append(o.key)
		i.take(int(Data.item_ids.AMBER), int(o.price))
		return true})
	tree.root.add_child(p)
	p.refresh()
	var bad := ""
	if p.chart_rows.size() != 2 or p.rows.size() != 1: bad = "%d charts, %d offers" % [p.chart_rows.size(), p.rows.size()]
	elif not p.chart_rows[0].button.disabled or p.chart_rows[1].button.disabled: bad = "what you can pay for"
	elif not p.do_chart(1) or p.do_chart(1) or got != ["ruin:1,1"]: bad = "charted: %s" % [got]
	elif p.chart_rows[1].have.text != "On your map now" or not p.chart_rows[1].button.disabled: bad = "after it: " + p.chart_rows[1].have.text
	p.free()
	return bad

func test_zz_cleanup() -> String:
	Events.off("toast", _toast)
	Events.off("town", _town)
	player.free()
	world.shutdown()
	world.queue_free()
	Game.world_info = _info
	return ""
