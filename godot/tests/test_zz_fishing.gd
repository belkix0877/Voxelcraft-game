extends RefCounted
## Fishing for a fish you can see (docs/design/FISHING.md), in a running world at a real river: the float goes where the water
## goes, a fish takes what drifts past its nose and shoots off from what falls on it, heavy feet and your shadow frighten it.

const JournalScreen := preload("res://ui/journal_screen.gd")
const JournalScript := preload("res://world/journal.gd")
const UITheme := preload("res://ui/theme.gd")
const DT := 1.0 / 60.0
var tree: SceneTree
var main
var p: Player
var a: Angling
var f: Fishes
var mid := Vector3.ZERO            # on the water, in mid-stream
var way := Vector3.ZERO
var said: Array = []

func setup(t: SceneTree) -> void: tree = t

func _frames(n: int) -> void:
	for i in n: await tree.physics_frame

func _on_toast(d: Dictionary) -> void: said.append(String(d.get("text", "")))

func test_models_and_items() -> String:
	for n in ["HAND_LINE", "WORM", "BROOK_TROUT", "SILVER_PERCH", "GLASSEYE", "COOKED_FISH", "AMBER_ROD", "MUD_CARP", "REEDPIKE", "SUNFIN", "STORMBACK", "SANDLING", "FROSTLING", "OLD_BOOT", "TANGLED_WEED", "CREEL"]:
		var id := int(Data.item_ids.get(n, -1))
		if id < 0 or FishModels.of(id) == "": return n
		if ItemMesh.for_item(id).get_aabb().size.length() < 0.5: return "%s has no body" % n
		var img := FishModels.icon(id).get_image()
		var full := 0
		for y in 64:
			for x in 64: full += int(img.get_pixel(x, y).a > 0.5)
		if full < 250 or full > 3000: return "%s's picture has %d dots" % [n, full]
	for k in Fish.KINDS:
		if int(Data.smelting.get(int(Data.item_ids[Fish.KINDS[k].item]), 0)) != int(Data.item_ids.COOKED_FISH): return "%s can't be cooked" % k
	return ""

## the journal's page: blanks with a hint, the biggest and how many, and it isn't counted with the quests
func test_the_journals_page() -> String:
	var kept = Game.world_info.duplicate(true)
	Game.world_info.erase("fish"); Game.world_info.erase("beasts")
	var pages: int = JournalScreen.pages().size()
	var err := ""
	for k in Fish.KINDS:
		if not FishLog.HINTS.has(k): err = "%s isn't on the page" % k
	if FishLog.HINTS.size() != Fish.KINDS.size(): err = "the page has other fish"
	if not FishLog.add("trout", 30, Vector3(-12.5, 46, 8), 3) or FishLog.add("trout", 22, Vector3.ZERO, 4) or not FishLog.add("trout", 41, Vector3(90, 46, -7), 6): err = "the biggest isn't told from the others"
	var e := FishLog.of("trout")
	if err == "" and (int(e.n) != 3 or int(e.cm) != 41 or int(e.x) != 90 or int(e.day) != 6): err = "noted: %s" % e
	Game.world_info["fish"] = JSON.parse_string(JSON.stringify(Game.world_info.fish))       # (as it comes out of a save)
	var j := JournalScript.new()
	j.inv = Inventory.new()
	var s: Control = JournalScreen.new()
	s.theme = UITheme.build()
	tree.root.add_child(s)
	s.open(j)
	s.select_chapter(pages)
	await tree.process_frame
	var had: Node = s.quest_list.get_node_or_null("Fish_trout")
	var not_yet: Node = s.quest_list.get_node_or_null("Fish_sunfin")
	if err == "" and (JournalScreen.pages().size() != pages + 1 or s.heading.text != "Fish" or had == null or not_yet == null): err = "the page: %s" % s.heading.text
	if err == "" and ((had.find_child("Name", true, false) as Label).text != "Brook Trout" or (not_yet.find_child("Name", true, false) as Label).text != "?"): err = "the names"
	if err == "" and (s.chapter_buttons[-1].find_child("Count", true, false) as Label).text != "1/%d" % Fish.KINDS.size(): err = "it counts %s" % (s.chapter_buttons[-1].find_child("Count", true, false) as Label).text
	s.close(); s.queue_free()
	Game.world_info = kept
	return err

## each has its water and its time, and nobody is about when it isn't
func test_who_is_about() -> String:
	var spots := {"lake": {"deep": 6, "run": 0.0, "edge": false}, "bank": {"deep": 2, "run": 0.0, "edge": true}, "river": {"deep": 3, "run": 0.9, "edge": true}, "ice": {"deep": 5, "run": 0.0, "edge": false, "ice": true}}
	var seen := {}                     # kind -> the moments it's about
	for place in spots:
		for sun in [0.02, 0.25, 0.35, 0.5, 0.75]:
			for season in 4:
				for lat in [2.0, 35.0]:
					for storm in [false, true]:
						var when := Fishes.time_of(sun, season, lat, storm)
						var most := 0.0
						for k in Fish.KINDS:
							var w := Fishes.wants(k, spots[place], when)
							most = maxf(most, w)
							if w > 0.0: seen[k] = seen.get(k, []) + [{"place": place, "part": when.part, "season": season, "lat": lat, "storm": storm}]
						if most <= 0.0 and place != "bank": return "nobody at all: %s, %s" % [place, when]
	for k in Fish.KINDS:
		if not seen.has(k): return "%s is never about" % k
	var only := {"glasseye": func(s) -> bool: return s.part == "night" and s.place == "lake", "reedpike": func(s) -> bool: return s.part == "dusk" and s.place == "bank",
		"stormback": func(s) -> bool: return s.storm and s.place == "lake", "trout": func(s) -> bool: return s.place == "river",
		"pebble": func(s) -> bool: return s.season == 0 and s.place == "bank", "sunfin": func(s) -> bool: return s.part == "noon" and (s.lat < 25.0 or s.season == 1),
		"frostling": func(s) -> bool: return s.place == "ice",
		"carp": func(s) -> bool: return s.lat < 25.0 or s.season == 1}
	for k in only:
		for s in seen[k]:
			if not only[k].call(s): return "%s is about at %s" % [k, s]
	return ""

func test_shadow() -> String:
	var fish := Vector3(0, 46, 0)
	var noon := Vector3(0.1, 1, 0).normalized()
	var low := Vector3(1, 0.35, 0).normalized()
	if not Fishes.in_shadow(fish, Vector3(4, 47, 0), 1.8, low): return "the low sun behind you throws no shadow on it"
	if Fishes.in_shadow(fish, Vector3(-4, 47, 0), 1.8, low): return "a shadow towards the sun"
	if Fishes.in_shadow(fish, Vector3(4, 47, 2), 1.8, low): return "a shadow two blocks wide"
	if Fishes.in_shadow(fish, Vector3(4, 47, 0), 1.8, noon): return "a long shadow at noon"
	if Fishes.in_shadow(fish, Vector3(12, 47, 0), 1.8, low): return "a shadow longer than the sun makes it"
	if Fishes.in_shadow(fish, Vector3(4, 47, 0), 1.8, Vector3(1, -0.2, 0).normalized()): return "a shadow at night"
	return ""

func test_at_the_river() -> String:
	Events.on("toast", _on_toast)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Fishing test", "4242", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000: await _frames(1)
	var bad := "never reached PLAYING"
	if Game.state == Game.State.PLAYING:
		p = main.player; a = main.angling; f = main.fishes
		main.mobs.spawning = false
		main.mobs.clear()
		bad = await _go_there()
		if bad == "":
			for part: Callable in [_seeds, _drifts, _takes, _too_late, _bare, _on_its_head, _feet, _breaks, _lines_end, _waited_out, _from_inland, _put_away, _through_a_floor, _frozen, _ice, _snags, _rod, _an_old_one, _digs, _through_a_portal]:
				bad = await part.call()
				if bad != "":
					bad = "%s: %s" % [part.get_method(), bad]
					break
				_fresh()
	Events.off("toast", _on_toast)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return bad

func _go_there() -> String:
	var gen: WorldGen = main.world.gen
	seed(1)
	for i in 100000:
		var x := randi_range(-1500, 1500); var z := randi_range(-1500, 1500)
		if gen.river_way(x + 0.5, z + 0.5).length() < 0.95 or int(gen.column_info(x, z).x) > Blocks.SEA - 3: continue
		mid = Vector3(x + 0.5, 0, z + 0.5)
		break
	var w2 := gen.river_way(mid.x, mid.z).normalized()
	way = Vector3(w2.x, 0, w2.y)
	p.spawn_at(Vector3(mid.x, 60, mid.z))
	p.flying = true
	for i in 1500:
		await _frames(1)
		p.position = Vector3(mid.x, 60, mid.z); p.vel = Vector3.ZERO
		if main.world.is_ready_at(int(mid.x) - 20, int(mid.z) - 20) and main.world.is_ready_at(int(mid.x) + 20, int(mid.z) + 20) and main.world.is_ready_at(int(mid.x) + 20, int(mid.z) - 20) and main.world.is_ready_at(int(mid.x) - 20, int(mid.z) + 20): break
	var top := Fishes.top_of(main.world, floori(mid.x), floori(mid.z))
	if top < 0: return "no water at %s" % mid
	mid.y = Angling.surface(top)
	f.set_physics_process(false); a.set_physics_process(false); p.set_physics_process(false)      # (this test turns their wheels itself)
	_fresh()
	return ""

func _fresh() -> void:
	a.come_home()
	f.clear()
	said.clear()
	p.flying = false
	p.sneaking = true; p.sprinting = false; p.vel = Vector3.ZERO
	var side := Vector3(-way.z, 0, way.x)
	p.position = mid + side * 5.0 + Vector3(0, 0.2, 0)
	f.to_sun = Vector3.UP
	for i in main.inventory.slots.size(): main.inventory.slots[i] = null
	main.inventory.slots[main.interaction.selected] = Items.mk_stack(Angling.line_id())
	main.inventory.slots[(main.interaction.selected + 1) % 9] = Items.mk_stack(int(Data.item_ids.WORM), 5)

func _fish(at: Vector3, kind := "trout", cm := 24) -> Fish:
	var top := Fishes.top_of(main.world, floori(at.x), floori(at.z))
	var fi := Fish.new(main.world, main.sim, {"kind": kind, "cm": cm, "at": Vector3(at.x, top - 0.6, at.z), "cell": Vector2i(900, 900)})
	f.add(fi)
	return fi

## both go on by so many ticks, or until `until` says so; `pull` is asked each time
func _go(seconds: float, until: Callable, pull := func() -> bool: return false) -> bool:
	for i in int(seconds / DT):
		for q: Fish in f.fish.duplicate():
			if q.state != Fish.HOOKED: f._shade(q, DT)
			q.step(DT)
		f._feel_steps(DT)
		a.step(DT, pull.call())
		if until.call(): return true
	return false

func _throw(to: Vector3) -> void:
	a.cast(Vector3(to.x, mid.y, to.z))
	_go(2.0, func() -> bool: return a.state == Angling.OUT)

func _seeds() -> String:
	var seen := 0
	var at := Vector2i(floori(mid.x / 8), floori(mid.z / 8))
	for z in range(-2, 3):
		for x in range(-2, 3):
			for sun in [0.05, 0.25, 0.35, 0.5]:
				var when := Fishes.time_of(sun)
				var one := Fishes.who(main.world, at + Vector2i(x, z), when)
				if str(one) != str(Fishes.who(main.world, at + Vector2i(x, z), when)): return "another fish the second time"
				if one.is_empty(): continue
				seen += 1
				if main.world.get_block(floori(one.at.x), floori(one.at.y), floori(one.at.z)) != Blocks.WATER: return "%s stands in block %d" % [one, main.world.get_block(floori(one.at.x), floori(one.at.y), floori(one.at.z))]
				if one.at.y < mid.y - Angling.HANG: return "it stands %.1f down, where no bait hangs and nobody sees it" % (mid.y - one.at.y)
	return "" if seen > 0 else "no fish in 25 squares of river"

func _drifts() -> String:
	_throw(mid)
	if a.state != Angling.OUT: return "the float never landed"
	var from := a.pos
	_go(3.0, func() -> bool: return false)
	var gone := (a.pos - from).dot(way)
	if gone < 2.0: return "the float went %.1f blocks down the river in 3 s" % gone
	_go(30.0, func() -> bool: return a.state == Angling.IDLE)
	if a.state != Angling.IDLE and Vector2(a.pos.x - p.position.x, a.pos.z - p.position.z).length() > float(a.tool().line) + 0.5: return "more line than there is"
	_go(40.0, func() -> bool: return a.state == Angling.IDLE, func() -> bool: return true)
	return "" if a.state == Angling.IDLE else "drawn in for 40 s, the line isn't home (at %s, you at %s)" % [a.pos, p.position]

func _bite(cm := 24) -> Fish:
	var fi := _fish(mid + way * 1.0, "trout", cm)
	_throw(mid - way * 2.0)
	_go(8.0, func() -> bool: return fi.state == Fish.BIT)
	return fi

func _takes() -> String:
	var fi := _bite()
	if fi.ahead().dot(-way) < 0.8: return "it doesn't look upstream: %s, the river %s" % [fi.ahead(), way]
	if fi.state != Fish.BIT: return "the bait drifted past its nose, it's %d (float %s, fish %s)" % [fi.state, a.pos, fi.pos]
	_go(0.2, func() -> bool: return false)
	a.lift()
	if a.state != Angling.FIGHT: return "lifted in time, no fish on: %d" % a.state
	_go(40.0, func() -> bool: return a.state == Angling.IDLE, func() -> bool: return not a.running and a.tension < 0.8)
	if main.inventory.count(int(Data.item_ids.BROOK_TROUT)) != 1: return "no trout in the pack (%s)" % [said]
	if main.inventory.count(int(Data.item_ids.WORM)) != 4: return "%d worms left of 5" % main.inventory.count(int(Data.item_ids.WORM))
	if not said.has("Brook Trout, 24 cm · noted in your Journal") or int(FishLog.of("trout").get("cm", 0)) != 24: return "said %s" % [said]
	if not f.caught.has(Vector2i(900, 900)) or not f.to_dict().has("900,900"): return "it's not remembered as caught"
	f.caught.clear()
	return ""

func _too_late() -> String:
	var fi := _bite()
	_go(Angling.LIFT + 0.1, func() -> bool: return false)
	if fi.state != Fish.LIE or fi.shy < 5.0: return "it still has it: %d" % fi.state
	a.lift()
	return "" if a.state == Angling.IDLE else "lifted too late, and yet %d" % a.state

func _bare() -> String:
	main.inventory.take(int(Data.item_ids.WORM), 5)
	var fi := _bite()
	return "" if fi.state == Fish.LIE and said.size() == 1 else "a bare hook: fish %d, said %s" % [fi.state, said]

func _on_its_head() -> String:
	var fi := _fish(mid)
	_throw(fi.pos)
	if fi.state != Fish.FLED: return "a float on its head and it stays"
	var from := fi.pos
	_go(3.0, func() -> bool: return false)
	if fi.pos.distance_to(from) < 1.5: return "it only went %.1f blocks" % fi.pos.distance_to(from)
	_go(60.0, func() -> bool: return fi.state == Fish.LIE and fi.pos.distance_to(fi.lie) < 1.2)
	return "" if fi.state == Fish.LIE and fi.pos.distance_to(fi.lie) < 1.2 else "it never came back: %.1f off" % fi.pos.distance_to(fi.lie)

func _feet() -> String:
	var fi := _fish(mid)
	p.on_ground = true
	p.sneaking = true; p.vel = Vector3(1.3, 0, 0)
	_go(1.0, func() -> bool: return false)
	if fi.state != Fish.LIE: return "it felt you creep"
	p.sneaking = false; p.vel = Vector3(4.3, 0, 0)
	_go(1.0, func() -> bool: return false)
	if fi.state != Fish.LIE: return "it felt you walk five blocks off"
	p.sprinting = true
	_go(1.0, func() -> bool: return false)
	if fi.state != Fish.FLED: return "it didn't feel you run"
	return ""

func _breaks() -> String:
	var fi := _bite(46)
	a.lift()
	if a.state != Angling.FIGHT: return "no bite: %d" % fi.state
	fi.cm = 80                       # as big as they come
	a.tired = 9.0
	_go(20.0, func() -> bool: return a.state == Angling.IDLE, func() -> bool: return true)
	if not said.has("The line broke"): return "holding on to a big one all the time: %s" % [said]
	var s = main.inventory.slots[main.interaction.selected]
	return "" if s != null and int(s.get("dur", 0)) < int(Data.items[Angling.line_id()].dur) else "a broken line costs nothing"

## the line's end strains it too, with nobody pulling: it says so before it breaks (it broke in silence)
func _lines_end() -> String:
	var fi := _bite(46)
	a.lift()
	if a.state != Angling.FIGHT: return "no bite: %d" % fi.state
	var says: String = a.hud().say
	if not says.contains("groans"): return "the fight says %s" % says
	fi.cm = 150
	a.tired = 30.0
	fi.pos = p.position + way * (float(a.tool().line) + 0.5)
	fi.pos.y = mid.y - 0.5
	a.running = true
	a._spell = 5.0
	var heard := [0]
	var hear := func(d: Dictionary) -> void: heard[0] += int(d.get("name", "") == "bow_draw")
	Events.on("sfx", hear)
	_go(0.05, func() -> bool: return false)
	says = a.hud().say
	_go(6.0, func() -> bool: return a.state == Angling.IDLE)
	Events.off("sfx", hear)
	if not says.contains("walk after it"): return "at the line's end it says %s" % says
	return "" if heard[0] >= 2 else "the line groaned %d times before %s" % [heard[0], said]

## it doesn't tire of itself: let it be until it's worn out, and it has shaken the hook off
func _waited_out() -> String:
	_bite(34)
	a.lift()
	var let := [false]
	_go(60.0, func() -> bool: return a.state == Angling.IDLE, func() -> bool:
		if a.tired <= 0.0 and not a.running: let[0] = true
		return let[0])
	return "" if a.state == Angling.IDLE and said.has("It shook the hook off") else "nothing done until it was tired: line %d, said %s" % [a.state, said]

## some way back from the water: it's lifted out over the bank, and doesn't hang there for good
func _from_inland() -> String:
	var side := Vector3(-way.z, 0, way.x)
	var out := 0.0
	while Fishes.top_of(main.world, floori(mid.x + side.x * out), floori(mid.z + side.z * out)) >= 0: out += 0.1
	p.position = mid + side * (out + 3.0)
	_bite()
	a.lift()
	_go(40.0, func() -> bool: return a.state == Angling.IDLE, func() -> bool: return not a.running and a.tension < 0.8)
	return "" if main.inventory.count(int(Data.item_ids.BROOK_TROUT)) == 1 else "three blocks back from the water: line %d, fish %.1f off, said %s" % [a.state, a.flat_to_you().length(), said]

## the worms put away once it's thrown: a bare hook
func _put_away() -> String:
	var fi := _fish(mid + way * 1.0)
	_throw(mid - way * 2.0)
	main.inventory.take(int(Data.item_ids.WORM), 5)
	_go(8.0, func() -> bool: return fi.state == Fish.BIT)
	return "it took a worm that wasn't there" if fi.state == Fish.BIT else ""

func _through_a_floor() -> String:
	var w: VoxelWorld = main.world
	var y := floori(mid.y) + 6
	p.position = Vector3(mid.x, y + 1.0, mid.z)
	p.yaw = atan2(-way.x, -way.z); p.pitch = 0.5
	var free = a.where()
	for x in range(-12, 13):
		for z in range(-12, 13): w.set_block(floori(mid.x) + x, y, floori(mid.z) + z, Blocks.PLANKS)
	var under = a.where()
	for x in range(-12, 13):
		for z in range(-12, 13): w.set_block(floori(mid.x) + x, y, floori(mid.z) + z, Blocks.AIR)
	if free == null: return "nothing in the way, and yet it can't be thrown"
	return "" if under == null else "the line goes through the floor you stand on"

## the ice closes over it: the line's off, and no fish are made and dropped again under the ice
func _frozen() -> String:
	var w: VoxelWorld = main.world
	_bite(46)
	a.lift()
	f._known.clear()
	for i in 200: f.step(DT)
	var were := {}
	for x in range(-32, 33):
		for z in range(-32, 33):
			var q := Vector3i(floori(mid.x) + x, Blocks.SEA, floori(mid.z) + z)
			if w.get_block(q.x, q.y, q.z) == Blocks.WATER:
				were[q] = true
				w.set_block(q.x, q.y, q.z, Blocks.ICE)
	a.step(DT, true)
	var made := [0]
	var born := func(_n: Node) -> void: made[0] += 1
	f.child_entered_tree.connect(born)
	for i in 300: f.step(DT)
	f.child_entered_tree.disconnect(born)
	for q: Vector3i in were: w.set_block(q.x, q.y, q.z, Blocks.WATER)
	if a.state != Angling.IDLE: return "frozen over, and the line goes on: %d" % a.state
	return "" if made[0] <= Fishes.MOST else "%d fish made under the ice in 5 s" % made[0]

## through a hole: a frostling comes to it, runs beneath the ice, and comes out by the hole
func _ice() -> String:
	var w: VoxelWorld = main.world
	_fresh()
	var were := {}
	var at := Vector3i.ZERO
	for x in range(-32, 33):
		for z in range(-32, 33):
			var q := Vector3i(floori(mid.x) + x, Blocks.SEA, floori(mid.z) + z)
			if w.get_block(q.x, q.y, q.z) != Blocks.WATER: continue
			were[q] = true
			w.set_block(q.x, q.y, q.z, Blocks.ICE, Frost.MARK)
	at = Vector3i(floori(mid.x), Blocks.SEA, floori(mid.z))
	var bad := ""
	var kinds := {}
	for x in range(-3, 4):
		for z in range(-3, 4):
			var one := Fishes.who(w, Vector2i(floori(mid.x / 8) + x, floori(mid.z / 8) + z), Fishes.time_of(0.5, 3))
			if not one.is_empty(): kinds[one.kind] = one.ice
	if not kinds.has("frostling") or kinds.has("trout"): bad = "under the ice: %s" % kinds
	w.set_block(at.x, at.y, at.z, Blocks.AIR)
	if bad == "" and (w.get_block(at.x, at.y, at.z) != Blocks.WATER or not Seasons.current.frost.holes.has(at)): bad = "a hole you cut isn't one"
	var over := Vector3(at) + Vector3(0.5, 0, 0.5)
	p.position = over + Vector3(1.4, 1.0, 0)
	var fi := Fish.new(w, main.sim, {"kind": "frostling", "cm": 30, "at": over + way * 5.0 + Vector3(0, -0.55, 0), "cell": Vector2i(9000, 0), "ice": true})
	f.fish.append(fi); f.add_child(fi)
	main.inventory.slots[main.interaction.selected] = Items.mk_stack(Angling.line_id())
	var had: int = main.inventory.count(int(Data.item_ids.FROSTLING))
	a.cast(Vector3(over.x, Angling.surface(at.y), over.z))
	var far := 0.0
	var t := 0
	while bad == "" and t < 60 * 60 and fi.state != Fish.BIT:
		a.step(DT, false); fi.gather(over); fi.step(DT); t += 1
	if bad == "" and fi.state != Fish.BIT: bad = "it never came to the hole: %s from %s, %d" % [fi.pos, over, fi.state]
	if bad == "":
		a.lift()
		if a.state != Angling.FIGHT or a._hole == null: bad = "no fight through the hole: %d" % a.state
		for i in 60 * 40:
			if a.state != Angling.FIGHT: break
			a.step(DT, not a.running and a.tension < 0.8)
			far = maxf(far, Vector2(fi.pos.x - over.x, fi.pos.z - over.z).length())
			if w.get_block(floori(fi.pos.x), floori(fi.pos.y), floori(fi.pos.z)) != Blocks.WATER: bad = "in the ice at %s" % fi.pos; break
		for i in 60: a.step(DT, false)
		if bad == "" and main.inventory.count(int(Data.item_ids.FROSTLING)) != had + 1: bad = "not landed: %s" % [said]
		if bad == "" and far < 0.8: bad = "it never ran beneath the ice: %.1f" % far
	a.come_home()
	Seasons.current.frost.holes.clear()
	for q: Vector3i in were: w.set_block(q.x, q.y, q.z, Blocks.WATER)
	return bad

## you go to another dimension with a fish on: the line is home before you leave, whole, and nothing of the water comes along
func _through_a_portal() -> String:
	_fresh()
	var fi := _fish(mid)
	_throw(mid)
	a.on = fi
	a._hook()
	if a.state != Angling.FIGHT: return "it isn't on"
	var whole: Dictionary = main.inventory.slots[main.interaction.selected].duplicate()
	said.clear()
	for n: Node in [a, f, p]: n.set_physics_process(true)
	await main.dims.travel(Dims.EMBER)
	await _frames(20)
	var bad := ""
	if main.dims.dim != Dims.EMBER: bad = "you aren't there"
	elif a.state != Angling.IDLE or p.drag != Vector3.ZERO: bad = "the line is still out"
	elif said.any(func(t: String) -> bool: return "line" in t or "hook" in t): bad = "it says %s" % [said]
	elif main.inventory.slots[main.interaction.selected] != whole: bad = "the line is worn: %s" % main.inventory.slots[main.interaction.selected]
	elif not f.fish.is_empty(): bad = "%d fish came along" % f.fish.size()
	await main.dims.travel(Dims.OVER, 0, mid + Vector3(0, 3, 0))
	return bad

## one with a name: seen, fought with the rod, landed once and for all, and up on its board
func _an_old_one() -> String:
	_fresh()
	Game.world_info.erase("old_fish"); Game.world_info.erase("trophies")
	var o := {}
	for x in range(-6, 7):
		for z in range(-6, 7):
			var one: Dictionary = f.old_at(Vector2i(x, z))
			if not one.is_empty() and one.kind == "trout": o = one
	if o.is_empty(): return "no old trout in 169 squares"
	if f.old_one(o.id) != o: return "asked again it's another"
	var when := Fishes.time_of(0.35, o.season, 35.0, false, o.wet)
	if not OldFish.out(o, when) or OldFish.out(o, Fishes.time_of(0.02, o.season, 35.0, false, o.wet)) or OldFish.out(o, Fishes.time_of(0.35, 3, 35.0, false, o.wet)) or OldFish.out(o, Fishes.time_of(0.35, o.season, 35.0, false, not o.wet)): return "its hours: %s" % o
	var got := {}
	for id in [Angling.rod_id(), Angling.line_id()]:
		_fresh()
		main.inventory.slots[main.interaction.selected] = Items.mk_stack(id)
		var fi := _bite(int(o.cm))
		fi.old = o
		a.lift()
		if a.state != Angling.FIGHT: return "no bite"
		got[id] = _go(90.0, func() -> bool: return a.state == Angling.IDLE, func() -> bool: return not a.running and a.tension < 0.8)
		if id == Angling.rod_id():
			if main.inventory.count(Blocks.MOUNTED) != 1 or not OldFish.is_caught(o.id): return "not landed with the rod: %s" % [said]
			if f.caught.has(fi.cell): return "its square is empty of the others too"
	if f.old_known().size() != 1 or not f.old_rings().is_empty(): return "caught, and still on the map"
	# (its water is empty now, whatever the hour)
	var at := Vector3i(floori(p.position.x) + 2, 90, floori(p.position.z))
	main.world.set_block(at.x, at.y, at.z, Blocks.MOUNTED)
	var t: Trophies = main.beasts.trophies
	var bad := ""
	if t.whose(at) != o or not t.nodes.has(at): bad = "on its board: %s" % t.whose(at)
	main.world.set_block(at.x, at.y, at.z, Blocks.AIR)
	if bad == "" and not Trophies.names().is_empty(): bad = "it kept its place"
	Game.world_info.erase("old_fish"); Game.world_info.erase("trophies")
	return bad

## the boot and the weed: in the shallows, once each for some days
func _snags() -> String:
	_fresh()
	var got := {}
	for x in range(-6, 7):
		for z in range(-6, 7):
			var sq := Vector2i(floori(mid.x / 8) + x, floori(mid.z / 8) + z)
			if not main.world.is_ready_at(sq.x * 8, sq.y * 8) or not main.world.is_ready_at(sq.x * 8 + 7, sq.y * 8 + 7): continue
			var d := Fishes.snag(main.world, sq)
			if d.is_empty(): continue
			if str(d) != str(Fishes.snag(main.world, sq)): return "another snag the second time"
			got = d
	if got.is_empty(): return "nothing on the bed anywhere"
	var top := Fishes.top_of(main.world, floori(got.at.x), floori(got.at.y))
	var on_it := Vector3(got.at.x, Angling.surface(top), got.at.y)
	p.position = on_it + Vector3(3, 1.5, 0)
	var id := int(Data.item_ids[got.what])
	var had: int = main.inventory.count(id)
	for turn in 2:
		a.cast(on_it)
		for i in 60 * 3: a.step(DT, false); a.pos = on_it if a.state == Angling.OUT and a._snag.is_empty() else a.pos
		if turn == 1: break
		if a._snag.is_empty(): return "the hook went over it"
		a.lift()
		for i in 60: a.step(DT, false)
	a.come_home()
	return "" if main.inventory.count(id) == had + 1 else "%d of it, not one" % (main.inventory.count(id) - had)

## the rod: further, and it gives where the hand line breaks
func _rod() -> String:
	var gone := {}
	for id in [Angling.line_id(), Angling.rod_id()]:
		_fresh()
		main.inventory.slots[main.interaction.selected] = Items.mk_stack(id)
		var fi := _bite(34)
		a.lift()
		if a.state != Angling.FIGHT: return "no bite on %s" % Data.name_of(id)
		_go(20.0, func() -> bool: return a.state == Angling.IDLE, func() -> bool: return true)
		gone[id] = main.inventory.count(int(Data.item_ids.BROOK_TROUT))
	if gone[Angling.line_id()] != 0 or gone[Angling.rod_id()] != 1: return "34 cm, never letting go: %s" % gone
	f.caught.clear()
	p.pitch = -0.2
	main.inventory.slots[main.interaction.selected] = Items.mk_stack(Angling.rod_id())
	if float(a.tool().reach) <= 9.0 or not a.takes_use(): return "the rod isn't one"
	return "" if Angling.in_pack(main.inventory) else "the rod in the pack finds no worms"

func _digs() -> String:
	var worms: int = main.inventory.count(int(Data.item_ids.WORM))
	var at := Vector3i(floori(p.position.x), 80, floori(p.position.z))
	seed(5)
	for i in 100:
		main.world.set_block(at.x, at.y, at.z, Blocks.DIRT)
		main.interaction.remove_block_at(at, true)
	var got: int = main.inventory.count(int(Data.item_ids.WORM)) - worms
	if got < 8 or got > 36: return "%d worms in 100 blocks of earth" % got
	main.inventory.slots[main.interaction.selected] = null
	for i in 50:
		main.world.set_block(at.x, at.y, at.z, Blocks.DIRT)
		main.interaction.remove_block_at(at, true)
	return "" if main.inventory.count(int(Data.item_ids.WORM)) - worms == got else "worms without a line in the pack"
