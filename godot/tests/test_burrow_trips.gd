extends RefCounted
## The Mossling's burrow trips (world/burrows.gd, entities/mossling.gd): the odds in all three columns, a better lunch
## never making it worse, the first trip always good, never two empty ones running, the scrap by the sixth bag at the
## latest, the same trip after loading an older save, who may go and when, gone and back the next morning, home after
## nights away and beside a bed that has moved, hurt until it's fed, a full pouch, and saves from before there were trips.
## A platform of earth in the air, as in test_mossling.gd.

const DT := 1.0 / 60.0
const R := 10
const APPLE := 133
const BREAD := 109

class Home extends RefCounted:
	var spawn_point := Vector3.ZERO

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var home := Home.new()
var c := Vector3i.ZERO
var toasts: Array = []
var _saved_info := {}

func _on_toast(d: Dictionary) -> void:
	toasts.append(String(d.get("text", "")))

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	world = VoxelWorld.new(4242)
	world.render_distance = 2
	tree.root.add_child(world)
	c = Vector3i(8, 100, 8)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(Vector3(c), 50.0)
		await tree.process_frame
		var ready := true
		for d in [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1), Vector2i.ZERO]:
			ready = ready and world.is_ready_at(c.x + d.x * 16, c.z + d.y * 16)
		if ready: break
	var air: Array[Vector3i] = []
	var earth: Array[Vector3i] = []
	for z in range(c.z - R - 2, c.z + R + 3):
		for x in range(c.x - R - 2, c.x + R + 3):
			for y in range(c.y - 4, c.y + 8):
				(earth if y == c.y and absi(x - c.x) <= R and absi(z - c.z) <= R else air).append(Vector3i(x, y, z))
	world.fill(air, Blocks.AIR)
	world.fill(earth, Blocks.DIRT)
	player = Player.new()
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.home_source = home
	Events.on("toast", _on_toast)

func _at(dx: float, dz: float) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + 1, c.z + 0.5 + dz)

func _hour(day: int, hour: float) -> void:
	mm.burrows.today = float(day) + hour
	Game.time_of_day = hour

## a befriended Mossling with a bond of 2, fit, at noon of day 3, your bed four blocks off
func _pip(seed_value := 7) -> Mossling:
	mm.clear()
	mm.spawning = false
	mm.spawner.dim = "over"
	for old in mm.get_children():
		if old is FindsBag: old.free()
	mm.burrows = Burrows.new(seed_value)
	mm.burrows.mobs = mm
	toasts.clear()
	Game.daylight = 1.0
	player.position = _at(0, 0)
	home.spawn_point = _at(-4, 0)
	_hour(3, 0.5)
	var m := mm.spawn("mossling", _at(2, 0)) as Mossling
	m.fav = "APPLE"
	m.owned = true
	m.pet_name = "Pip"
	m.bond_xp = Mossling.BOND_2
	_run(0.3)
	return m

func _run(seconds: float) -> void:
	for i in int(seconds / DT): mm.tick(DT)

func _heard(part: String) -> bool:
	return toasts.any(func(t): return String(t).contains(part))

# ── the rules ──
func test_the_odds_are_the_ones_agreed() -> String:
	var want := {"none": [65, 17, 13, 5], "food": [70, 15, 11, 4], "favourite": [75, 13, 9, 3]}
	for lunch in want:
		var got := [0, 0, 0, 0]
		for i in 10000:
			var o := Burrows.outcome(i / 100.0, lunch)
			got[(2 if o.hurt else 0) + (0 if o.finds else 1)] += 1
		for k in 4:
			if got[k] != want[lunch][k] * 100: return "%s: %s of 10000, wanted %s of 100" % [lunch, got, want[lunch]]
	return ""

func test_a_better_lunch_never_makes_it_worse() -> String:
	for i in 1000:
		var a := Burrows.outcome(i / 10.0, "none")
		var b := Burrows.outcome(i / 10.0, "food")
		var d := Burrows.outcome(i / 10.0, "favourite")
		if (b.hurt and not a.hurt) or (d.hurt and not b.hurt): return "a throw of %.1f is hurt only with the better lunch" % (i / 10.0)
	if Burrows.lunch_kind(0, "APPLE") != "none" or Burrows.lunch_kind(BREAD, "APPLE") != "food" or Burrows.lunch_kind(APPLE, "APPLE") != "favourite": return "lunches are told apart wrongly"
	return "" if Burrows.lunch_kind(132, "APPLE") == "none" and Burrows.lunch_kind(Blocks.DIRT, "APPLE") == "none" else "spoiled meat or dirt counts as a lunch"

## as played: 400 Mosslings of 30 trips each. The shares move a little, because two empty ones never run
func test_many_trips_as_played() -> String:
	var n := 0; var hurt := 0; var finds := 0; var scraps := 0; var diamonds := 0; var cold := 0
	for who in 400:
		var b := Burrows.new(who * 31 + 5)
		var empty := false
		var since := 0
		for k in 30:
			var land: String = ["green", "sand", "cold"][(k + who) % 3]
			var t := b.plan(Burrows.YOU, "none", land)
			var got: bool = not t.items.is_empty()
			if k == 0 and (t.hurt or not got or not t.scrap): return "a first trip went wrong: %s" % t
			if k == 0 and t.items.size() < Burrows.FIRST_KINDS: return "a first bag with %d kinds of things in it" % t.items.size()
			if empty and not got: return "two empty trips running"
			if t.scrap and not got: return "a scrap without a bag"
			empty = not got
			if got:
				since = 0 if t.scrap else since + 1
				if since >= Burrows.SCRAP_LATEST: return "%d bags running without a scrap" % since
				var things := 0
				for s in t.items:
					things += 1
					if int(s.id) <= 0: return "a find that isn't an item: %s" % s
					if int(s.id) == 104: diamonds += 1
				if things < 1 or things > 5: return "%d kinds in a bag" % things
				if land == "cold": cold += 1
			if k > 0:
				n += 1; hurt += int(t.hurt); finds += int(got); scraps += int(t.scrap)
	var h := 100.0 * hurt / n
	var f := 100.0 * finds / n
	if h < 16.0 or h > 20.0: return "%.1f in 100 come home hurt" % h
	if f < 78.0 or f > 86.0: return "%.1f in 100 bring something" % f
	if scraps * 3 > n or scraps * 6 < n: return "%d scraps in %d trips" % [scraps, n]
	return "" if diamonds * 100 < cold * 4 and diamonds > 0 else "%d diamonds in %d bags from the cold" % [diamonds, cold]

func test_an_older_save_gives_the_same_trip() -> String:
	var b := Burrows.new(99)
	for i in 4: b.plan(Burrows.YOU, "none", "green")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(b.to_dict()))
	b.today = 9.4
	var first := b.plan(Burrows.YOU, "food", "sand")
	for i in 5:
		var again := Burrows.new(99, saved)
		again.today = 9.4
		if again.plan(Burrows.YOU, "food", "sand") != first: return "loaded again, the trip came out differently"
	return "" if Burrows.tidy(JSON.parse_string(JSON.stringify(first))) == first else "a saved trip isn't the same: %s" % first

func test_the_land_it_leaves_from() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var seen := {}
	for land in Burrows.FINDS:
		var share := 0.0
		for x in Burrows.FINDS[land].common: share += float(x[3])
		if absf(share - 1.0) > 0.001: return "the weights of %s add up to %.2f" % [land, share]
		for i in 3000:
			for s in Burrows.fill_bag(land, rng): seen["%s %s" % [land, Mossling.item_key(int(s.id))]] = true
	for w in ["green AMBER", "green SEEDS", "sand CLAY_BALL", "sand GOLD_DUST", "cold DIAMOND", "cold COAL"]:
		if not seen.has(w): return "never found: %s" % w
	if seen.has("green DIAMOND") or seen.has("sand DIAMOND"): return "a diamond from the wrong land"
	return "" if Burrows.land_of(WorldGen.BIOME_BIRCH) == "green" and Burrows.land_of(WorldGen.BIOME_DESERT) == "sand" and Burrows.land_of(WorldGen.BIOME_TAIGA) == "cold" else "a biome counts as the wrong land"

# ── going and coming ──
func test_who_may_go() -> String:
	var m := _pip()
	if m.trip_refusal() != "": return "it won't go though it could: " + m.trip_refusal()
	m.bond_xp = 0.0
	if m.trip_refusal() == "": return "it goes at bond 1"
	m.bond_xp = Mossling.BOND_2
	m.hp = m.max_hp * 0.5
	if not m.trip_refusal().contains("feed"): return "a hurt one goes"
	m.hp = m.max_hp
	_hour(3, 0.9)
	if m.trip_refusal() == "": return "it goes at night"
	_hour(3, 0.5)
	mm.spawner.dim = "ember"
	if m.trip_refusal() == "": return "it goes in the Emberdeep"
	mm.spawner.dim = "over"
	var under := Vector3i(floori(m.body.pos.x), c.y, floori(m.body.pos.z))
	world.set_block(under.x, under.y, under.z, Blocks.STONE)
	var stone := m.trip_refusal()
	world.set_block(under.x, under.y, under.z, Blocks.DIRT)
	if stone == "": return "it digs into stone"
	var z := mm.spawn("zombie", _at(5, 5))
	var foe := m.trip_refusal()
	mm.remove(z)
	if foe == "": return "it leaves with a monster close by"
	return "" if m.trip.is_empty() and m.send_digging() == "" and not m.trip.is_empty() else "it didn't set out"

func test_gone_and_back_in_the_morning() -> String:
	var m := _pip()
	m.pouch_slots()
	for i in Mossling.POUCH_SIZE: m.pouch[i] = {"id": 101, "count": 64}
	m.send_digging()
	if not m.visible or not m.hit_boxes().is_empty() or m.travels_with(m.body.pos): return "on its way down it can be hit or taken along"
	if not Burrows.tidy(m.save().get("trip")).has("due") or not m.save().get("downed", false): return "saved on its way down, the trip would be lost"
	_run(2.0)
	if m.visible or not m.downed: return "it's still about"
	if not (m.trip_refusal() != "" and m.send_digging() != ""): return "it went twice"
	_hour(3, 0.95); _run(0.1)
	_hour(4, 0.1); _run(0.1)
	if m.trip.is_empty(): return "home before dawn"
	_hour(4, 0.26); _run(0.1)
	if not m.trip.is_empty() or not m.visible or m.downed: return "not home in the morning"
	if m.body.pos.distance_to(home.spawn_point) > 3.0: return "it came up %.1f from the bed" % m.body.pos.distance_to(home.spawn_point)
	if mm.burrows.bags.size() != 1 or not mm.burrows.bags[0].scrap or mm.burrows.bags[0].whose != Burrows.YOU: return "the first bag: %s" % [mm.burrows.bags]
	for s in m.pouch:
		if s == null or int(s.count) != 64: return "the full pouch was touched"
	return "" if _heard("off digging") and _heard("brought you a bag") else "said: %s" % [toasts]

## you're in another world for three nights and the bed moves meanwhile: it's where home is when you're back
func test_home_after_nights_away() -> String:
	var m := _pip()
	m.send_digging()
	var d: Dictionary = JSON.parse_string(JSON.stringify(m.save()))
	mm.remove(m)
	_hour(6, 0.8)
	home.spawn_point = _at(6, 6)
	var n := mm.spawn("mossling", _at(-8, -8)) as Mossling
	n.restore(d)
	if n.visible or n.trip.is_empty(): return "the trip was lost in the save: %s" % d.get("trip")
	_run(0.1)
	if n.downed or not n.trip.is_empty(): return "not home after three nights"
	if n.body.pos.distance_to(home.spawn_point) > 3.0: return "it went to the old bed"
	return "" if mm.burrows.bags.size() == 1 else "%d bags" % mm.burrows.bags.size()

## with the ground at home not loaded it says so once and waits, and never comes up inside a wall
func test_it_waits_for_the_ground_at_home() -> String:
	var m := _pip()
	m.send_digging()
	_run(2.0)
	home.spawn_point = Vector3(5000, 70, 5000)
	_hour(4, 0.3); _run(0.5)
	if m.trip.is_empty(): return "it came up on land that isn't there"
	if toasts.filter(func(t): return String(t).contains("by your bed")).size() != 1: return "said: %s" % [toasts]
	home.spawn_point = _at(0, 0)
	var walls: Array[Vector3i] = []
	for off in [Vector3i(1, 1, 0), Vector3i(-1, 1, 0), Vector3i(0, 1, 1), Vector3i(1, 1, 1), Vector3i(-1, 1, 1), Vector3i(1, 1, -1), Vector3i(-1, 1, -1)]:
		for up in 3: walls.append(c + off + Vector3i(0, up, 0))
	world.fill(walls, Blocks.STONE)
	_run(0.05)
	var stuck: bool = m.body.blocked_at(m.body.pos)
	world.fill(walls, Blocks.AIR)
	return "it came up inside a wall" if stuck or m.downed else ""

## far from your bed in the morning you're told, and it comes up when you get there; then it shows you how it went
func test_it_comes_up_when_you_are_there_to_see() -> String:
	for empty in [false, true]:
		var m := _pip()
		m.send_digging()
		if empty: m.trip.items = []; m.trip.scrap = false
		_run(2.0)
		player.position = _at(80, 0)
		_hour(4, 0.3); _run(0.3)
		if m.visible or m.trip.is_empty(): return "it came up with nobody there"
		player.position = _at(0, 0)
		_run(0.1)
		if not m.visible or m.pose_sink < 0.9: return "it didn't start from under the ground (%.2f)" % m.pose_sink
		_run(1.2)
		if m.pose_sink != 0.0: return "it's stuck in the ground (%.2f)" % m.pose_sink
		if (m.pose_shame if empty else m.pose_proud) != 1.0: return "%s, and it doesn't show" % ("empty-handed" if empty else "with finds")
		_run(4.0)
		if m._act != "" or m.pose_shame + m.pose_proud > 0.0 or m._scrap_shown != null: return "it never stops showing it"
	return ""

func test_hurt_until_it_is_fed() -> String:
	var m := _pip()
	m.send_digging()
	m.trip.hurt = true
	_run(2.0)
	_hour(4, 0.3); _run(0.1)
	if not m.limp or absf(m.hp - m.max_hp * Burrows.HURT) > 0.01: return "home with %.1f health, limping: %s" % [m.hp, m.limp]
	var z := mm.spawn("zombie", _at(0, 6))
	mm.last_attacker = z
	mm.last_attacker_ms = Time.get_ticks_msec()
	mm._fill_ctx()
	var fights := m.pick_foe(mm.ctx) != null
	var d: Dictionary = JSON.parse_string(JSON.stringify(m.save()))
	if not bool(d.get("limp", false)): return "the limp isn't saved"
	_run(6.0)                      # (it has come up and shown you its bag)
	for i in 12: m.use_by_player({"id": APPLE, "count": 1}, player.position)
	mm.remove(z)
	z = mm.spawn("zombie", m.body.pos + Vector3(2, 0, 0))
	mm.last_attacker = z
	mm.last_attacker_ms = Time.get_ticks_msec()
	mm._fill_ctx()
	var fights_fed := m.pick_foe(mm.ctx) != null
	mm.remove(z)
	if fights: return "it fights with a limp"
	if m.limp or not fights_fed: return "fed up to %.1f of %.1f and still limping" % [m.hp, m.max_hp]
	_run(1.0)
	return "" if m.trip_refusal() == "" else "fed and it still won't go: " + m.trip_refusal()

func test_saves_from_before_there_were_trips() -> String:
	var b := Burrows.new(5, null)
	if not b.bags.is_empty() or b.plan(Burrows.YOU, "none", "green").items.is_empty(): return "a world without the record doesn't start clean"
	b = Burrows.new(5, {"logs": 3, "bags": [1, {"slots": "x"}]})
	if b.log_of(Burrows.YOU).trips != 0: return "a damaged record isn't left out"
	var m := _pip()
	m.go_down()                    # resting after a fight, as it always was
	var d: Dictionary = JSON.parse_string(JSON.stringify(m.save()))
	d.erase("limp")
	var n := mm.spawn("mossling", _at(-3, -3)) as Mossling
	n.restore(d)
	return "" if n.downed and n.trip.is_empty() and not n.limp else "resting after a fight turned into a trip"

# ── the bag ──
## time for the bags too, `here`: you're in the Overworld
func _bags(seconds: float, here := true) -> void:
	var was := Game.state
	if was != Game.State.INVENTORY: Game.state = Game.State.PLAYING
	for i in int(seconds / DT): mm.burrows.update(DT, mm.burrows.today, here)
	Game.state = was

func _brought(m: Mossling) -> FindsBag:
	m.send_digging()
	_run(2.0)
	_hour(4, 0.3)
	_run(0.05)
	return mm.burrows._lying[0] if not mm.burrows._lying.is_empty() else null

func _items(b: Dictionary) -> int:
	return (b.slots as Array).reduce(func(n, x): return n + (int(x.count) if x != null else 0), 0)

func test_the_bag_lies_by_the_bed_until_it_is_empty() -> String:
	var was := Game.state
	var m := _pip()
	var bag := _brought(m)
	if bag == null: return "no bag"
	var n := _items(bag.bag)
	_bags(2.0)
	if not bag.rests or bag.body.pos.distance_to(home.spawn_point) > 5.0 or absf(bag.body.pos.y - home.spawn_point.y) > 0.01: return "it came to lie at %s, the bed is at %s" % [bag.body.pos, home.spawn_point]
	var eye := bag.body.pos + Vector3(0, 1.6, 2.0)
	var to := bag.body.pos + Vector3(0, 0.2, 0) - eye
	var seen := mm.raycast(eye, to, 5.0)
	if seen.get("mob") != bag: return "a look at it doesn't find it: %s" % seen
	if mm.raycast(eye, to, 60.0).get("mob") == bag: return "it stops bullets"
	mm.hit(bag, 50.0, eye, false)
	if not bag.alive() or _items(bag.bag) != n: return "a blow does something to it"
	var use := mm.companion_use(bag, null, eye)
	if String(use.get("open", "")) != "chest" or use.data.title != "Pip's finds" or (use.data.slots as Array).size() != 9: return "it opens as %s" % use
	for i in 9: use.data.slots[i] = null
	Game.state = Game.State.INVENTORY
	_bags(0.2)
	var kept := mm.burrows.bags.size() == 1
	Game.state = was
	_bags(0.2)
	if not kept: return "it vanished with its window open"
	return "" if mm.burrows.bags.is_empty() and mm.burrows._lying.is_empty() else "an empty bag stays"

func test_the_bag_is_saved_as_it_lies() -> String:
	var bag := _brought(_pip())
	_bags(2.0)
	bag.bag.slots[8] = {"id": 101, "count": 5}      # you may put things in as well
	var n := _items(bag.bag)
	var at := bag.body.pos
	var again := Burrows.new(7, JSON.parse_string(JSON.stringify(mm.burrows.to_dict())))
	again.mobs = mm
	for i in 30: again.update(DT, 5.0, true)
	if again.bags.size() != 1 or _items(again.bags[0]) != n: return "loaded with %s" % [again.bags]
	var b := again._lying[0]
	if b.body.pos.distance_to(at) > 0.05 or b.title != "Pip's finds": return "it lies elsewhere after loading"
	for i in 5: again.update(DT, 5.0, false)
	var gone := not b.visible and again.looked_at(b.body.pos + Vector3(0, 1, 0), Vector3.DOWN, 5.0).is_empty()
	b.free()
	return "" if gone else "it lies in the other worlds too"

## a second trip fills the same bag up; one that's full is left alone and there are two
func test_a_second_bag() -> String:
	var bag := _brought(_pip())
	var trip := {"whose": Burrows.YOU, "items": [{"id": 101, "count": 2}], "scrap": false}
	var n := _items(bag.bag)
	mm.burrows.bring(trip, _at(3, 3), "Pip")
	if mm.burrows.bags.size() != 1 or _items(bag.bag) != n + 2: return "the first bag wasn't filled up: %s" % [mm.burrows.bags]
	if not bag.bag.scrap: return "the scrap in it was lost"
	for i in 9: bag.bag.slots[i] = {"id": 131, "count": 64}
	mm.burrows.bring(trip, _at(3, 3), "Pip")
	if mm.burrows.bags.size() != 2 or mm.burrows._lying.size() != 2: return "%d bags" % mm.burrows.bags.size()
	mm.burrows.bring({"whose": "somebody else", "items": [{"id": 101, "count": 1}], "scrap": false}, _at(3, 3), "Moss")
	return "" if mm.burrows.bags.size() == 3 else "somebody else's finds went into your bag"

## the ground is dug away from under it
func test_the_bag_falls() -> String:
	var bag := _brought(_pip())
	_bags(2.0)
	var y := bag.body.pos.y
	var holes: Array[Vector3i] = []
	for x in range(-1, 2):
		for z in range(-1, 2): holes.append(Vector3i(floori(bag.body.pos.x) + x, c.y, floori(bag.body.pos.z) + z))
	world.fill(holes, Blocks.AIR)
	_bags(0.9)
	world.fill(holes, Blocks.DIRT)
	return "" if bag.body.pos.y < y - 0.5 else "it hangs in the air"

# ── its card ──
func test_the_card_sends_it_with_a_lunch() -> String:
	var m := _pip()
	var box: Control = load("res://ui/pet_name_screen.gd").new()
	var inv := Inventory.new()
	inv.add(132, 3)                # spoiled meat: not offered
	inv.add(BREAD, 2)
	inv.add(APPLE, 1)
	var was := Burrows.offered
	Burrows.offered = false
	box.open(m, true, inv)
	var hidden: bool = not box.dig.visible
	Burrows.offered = true
	box.open(m, true, inv)
	var shown: bool = box.dig.visible and not box.send.disabled
	var foods := [box.lunch_id]
	for i in 3:
		box.next_lunch()
		foods.append(box.lunch_id)
	box.next_lunch()
	var closed := [0]
	box.close_requested.connect(func() -> void: closed[0] += 1)
	var id: int = box.lunch_id
	var before := inv.count(id)
	box.send_off()
	var after := inv.count(id)
	Burrows.offered = was
	box.free()
	if was: return "the button is on for players before the trip is finished"
	if not hidden or not shown: return "hidden while it isn't finished: %s, shown when it is: %s" % [hidden, shown]
	if foods.size() != 4 or foods[0] != 0 or foods[3] != 0 or not foods.has(BREAD) or not foods.has(APPLE) or foods.has(132): return "lunches offered: %s" % [foods]
	if m.trip.is_empty() or closed[0] != 1: return "it wasn't sent, or the card stayed open"
	return "" if before - after == 1 else "%d of the lunch taken" % (before - after)

func test_zz_cleanup() -> String:
	Events.off("toast", _on_toast)
	mm.clear()
	mm.queue_free()
	world.shutdown()
	world.queue_free()
	player.free()
	Game.world_info = _saved_info
	Game.daylight = 1.0
	return ""
