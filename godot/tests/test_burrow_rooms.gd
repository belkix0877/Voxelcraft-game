extends RefCounted
## The rooms under a Mossling's scrap of map (world/burrow_rooms.gd, world/burrows.gd): each kind closed all round and with
## a chest you can get to, what counts as untouched ground and what doesn't, a room dug as you come near and never into
## anything somebody built, looked at again when you dig meanwhile, one ring on the map at a time, found once, saved, and
## the Mossling leading you there. On real land: seed 4242.

const DT := 1.0 / 60.0

class Home extends RefCounted:
	var spawn_point := Vector3.ZERO

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var chests: BlockEntities
var home := Home.new()
var toasts: Array = []
var place := Vector3i.ZERO            # a floor where a room fits
var _saved_info := {}
var _state: int

func _on_toast(d: Dictionary) -> void:
	toasts.append(String(d.get("text", "")))

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	_state = Game.state
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	world = VoxelWorld.new(4242, 3)
	world.render_distance = 5
	tree.root.add_child(world)
	var at := world.gen.find_spawn()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(at, 50.0)
		await tree.process_frame
		var ready := true
		for z in range(-4, 5):
			for x in range(-4, 5): ready = ready and world.is_ready_at(floori(at.x) + x * 16, floori(at.z) + z * 16)
		if ready: break
	for n in 40:
		var s := BurrowRooms.spot({"x": floori(at.x), "z": floori(at.z), "hx": floori(at.x), "hz": floori(at.z)}, n)
		var y := BurrowRooms.solid_depth(world.gen, s.x, s.y, _now(Vector3i(s.x, 0, s.y))) if BurrowRooms.fits(world.gen, s.x, s.y) else -1
		if y > 0:
			place = Vector3i(s.x, y, s.y)
			break
	player = Player.new()
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.home_source = home
	chests = BlockEntities.new()
	chests.setup(world)
	Events.on("toast", _on_toast)

func _now(o: Vector3i) -> Array:
	return BurrowRooms.chunks_of(o).map(func(k): return [k.x, k.y, world.chunks[k].blocks])

func test_there_is_a_place_for_one() -> String:
	return "" if place != Vector3i.ZERO else "no solid ground in the first ring tried"

## a fresh record, with a ring whose first place is `place`, and you standing above it
func _ring(kind := "store") -> Dictionary:
	mm.clear()
	mm.spawning = false
	mm.spawner.dim = "over"
	mm.burrows = Burrows.new(4242)
	mm.burrows.mobs = mm
	mm.burrows.chests = chests
	mm.burrows.today = 3.5
	toasts.clear()
	Game.state = Game.State.PLAYING
	Game.daylight = 1.0
	player.position = _above(place.x, place.z)
	home.spawn_point = player.position
	var c := {"whose": Burrows.YOU, "name": "Pip", "kind": kind, "x": place.x, "z": place.z, "hx": place.x + 8, "hz": place.z, "seed": 5, "n": 0, "at": []}
	mm.burrows.circles.append(c)
	return c

func _above(x: int, z: int) -> Vector3:
	return Vector3(x + 0.5, Spawner.ground_y(world, x, z) + 1, z + 0.5)

func _until(f: Callable, seconds := 20.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		mm.burrows.update(0.25, 3.5, true)
		if f.call(): return true
		await tree.process_frame
	return false

## what's there now, to put back afterwards
func _keep(o: Vector3i) -> Dictionary:
	var out := {}
	for k in BurrowRooms.chunks_of(o): out[k] = [world.chunks[k].blocks.duplicate(), world.chunks[k].meta.duplicate()]
	return out

func _put_back(kept: Dictionary) -> void:
	for k in kept:
		world.chunks[k].blocks = kept[k][0]
		world.chunks[k].meta = kept[k][1]
		world.chunks[k].finish_generation()

# ── what they look like ──
func test_every_room_is_closed_and_its_chest_in_reach() -> String:
	for kind in BurrowRooms.KINDS:
		for s in 30:
			var c := BurrowRooms.layout(kind, s * 77 + 3)
			var chest: Vector3i = BurrowRooms.CHEST_AT[kind]
			var what := "%s %d" % [kind, s]
			var room := 0
			for p: Vector3i in c:
				var id: int = c[p][0]
				if p != p.clamp(BurrowRooms.LO, BurrowRooms.HI): return "%s: a block at %s, outside its box" % [what, p]
				room += int(id == Blocks.AIR)
				for d in [Vector3i.UP, Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
					var next: int = c.get(p + d, [-1])[0]
					if Blocks.opaque[id] == 0 and next == -1: return "%s: open to the ground at %s" % [what, p]
					if id == Blocks.WATER and d != Vector3i.UP and next == Blocks.AIR: return "%s: water runs out at %s" % [what, p]
				if id == BurrowRooms.GLOWCAP and c[p + Vector3i.DOWN][0] != Blocks.DIRT: return "%s: a glowcap on %d" % [what, c[p + Vector3i.DOWN][0]]
				if BurrowRooms.LOOSE.has(id): return "%s: loose ground at %s" % [what, p]
			if c[chest][0] != Blocks.CHEST or c.values().filter(func(e): return e[0] == Blocks.CHEST).size() != 1: return "%s: its chest isn't where it should be" % what
			for up in 2:
				if c[chest + Vector3i(1, up, 0)][0] != Blocks.AIR: return "%s: something stands in front of the chest" % what
			if c[chest + Vector3i.UP][0] != Blocks.AIR or Blocks.opaque[c[chest + Vector3i(1, -1, 0)][0]] == 0: return "%s: the chest can't be opened, or there's no floor before it" % what
			if room < 40: return "%s: only %d blocks of room" % [what, room]
	return ""

func test_what_is_in_the_chests() -> String:
	for kind in BurrowRooms.KINDS:
		var slots := []
		slots.resize(27)
		BurrowRooms.fill_chest(kind, slots, 9)
		var n := slots.filter(func(s): return s != null).size()
		if n < 4: return "%s holds %d things" % [kind, n]
	return ""

# ── untouched ──
func test_what_counts_as_untouched() -> String:
	var k := Vector2i(place.x >> 4, place.z >> 4)
	var made := Chunk.new(k.x, k.y)
	world.gen.generate(made)
	made.finish_generation()
	var lx := place.x & 15
	var lz := place.z & 15
	var at := func(y: int) -> int: return Blocks.index(lx, y, lz)
	if not BurrowRooms.same(made, made.blocks, place): return "a chunk isn't the same as itself"
	var up := 0
	for y in range(place.y, 127):
		if BurrowRooms.GROUND.has(made.blocks[at.call(y)]) and Blocks.opaque[made.blocks[at.call(y + 1)]] == 0: up = y
	if up == 0: return "no grass above the place (seed 4242)"
	var high := Vector3i(place.x, up - 6, place.z)          # so that the surface is within the edge
	for t in [["a torch underground", place.y + 3, 38, false], ["a block taken out underground", place.y - 6, Blocks.AIR, false], ["a path", up, 64, true], ["burnt ground", up, Blocks.BURNT_GROUND, true],
			["a flower", up + 1, 32, true], ["a hole in the grass", up, Blocks.AIR, false], ["a wall on the grass", up + 1, Blocks.COBBLE, false], ["a chest on the grass", up + 1, Blocks.CHEST, false]]:
		var now := made.blocks.duplicate()
		now[at.call(t[1])] = t[2]
		var o: Vector3i = place if t[1] < up else high
		if BurrowRooms.same(made, now, o) != t[3]: return "%s counts as %s" % [t[0], "touched" if t[3] else "untouched"]
	return ""

func test_the_ground_as_it_is_now_is_untouched() -> String:
	return "" if BurrowRooms.untouched(world.gen, place, _now(place)) else "made again, the chunks came out differently"

# ── dug, found, saved ──
func test_dug_as_you_come_near_and_found_once() -> String:
	for kind in BurrowRooms.KINDS:
		var c := _ring(kind)
		var kept := _keep(place)
		player.position.x += 200.0
		if await _until(func(): return not c.at.is_empty() or c.n > 0, 0.5): return "it was dug with nobody near"
		player.position.x -= 200.0
		var ok := await _until(func(): return not c.at.is_empty() or c.n > 0)
		if not ok or c.at != [place.x, place.y, place.z]:
			_put_back(kept)
			return "%s wasn't dug: %s" % [kind, c]
		var chest: Vector3i = place + BurrowRooms.CHEST_AT[kind]
		var bad := ""
		if world.get_block(chest.x, chest.y, chest.z) != Blocks.CHEST or world.get_meta_at(chest.x, chest.y, chest.z) != BurrowRooms.FACES_EAST: bad = "no chest there"
		elif not world.chunks[Vector2i(chest.x >> 4, chest.z >> 4)].modified: bad = "its chunk wouldn't be saved"
		elif mm.burrows.rings().size() != 1: bad = "the ring went before it was found"
		# saved and loaded: still there, and not dug twice
		var again := Burrows.new(4242, JSON.parse_string(JSON.stringify(mm.burrows.to_dict())))
		if again.circles != mm.burrows.circles: bad = "loaded as %s" % [again.circles]
		player.position = Vector3(chest) + Vector3(1.5, 0, 0.5)
		await _until(func(): return mm.burrows.circles.is_empty(), 3.0)
		var things: int = chests.chests.get(chest, {"slots": []}).slots.filter(func(s): return s != null).size()
		if bad == "" and (not mm.burrows.circles.is_empty() or things < 4): bad = "standing in it: %d rings, %d things in the chest" % [mm.burrows.circles.size(), things]
		if bad == "" and (mm.burrows.had.get(Burrows.YOU, []) != [kind] or not toasts.any(func(t): return t.contains("You've found"))): bad = "it isn't remembered: %s %s" % [mm.burrows.had, toasts]
		chests.clear()
		_put_back(kept)
		if bad != "": return "%s: %s" % [kind, bad]
	return ""

func test_never_into_anything_built() -> String:
	var c := _ring()
	var kept := _keep(place)
	world.set_block(place.x + 9, place.y + 1, place.z, 38)      # a torch in somebody's tunnel, in the edge only
	await _until(func(): return c.n > 0 or not c.at.is_empty())
	var bad := "" if c.at.is_empty() and c.n > 0 else "it was dug beside somebody's torch"
	mm.burrows.stop()
	_put_back(kept)
	return bad

## you dig there while it's being looked at: the answer no longer counts
func test_dug_into_meanwhile() -> String:
	var c := _ring()
	var kept := _keep(place)
	mm.burrows.update(0.25, 3.5, true)
	if mm.burrows._job.is_empty(): return "nothing is being looked at"
	world.set_block(place.x, place.y, place.z, Blocks.AIR)
	WorkerThreadPool.wait_for_task_completion(mm.burrows._job.id)
	mm.burrows._job.id = WorkerThreadPool.add_task(func(): pass)
	OS.delay_msec(5)
	mm.burrows.update(0.25, 3.5, true)
	var bad := "" if c.at.is_empty() else "the room went into your digging"
	await _until(func(): return c.n > 0 or not c.at.is_empty())
	if bad == "" and not c.at.is_empty() and c.at[0] == place.x and c.at[2] == place.z and c.at[1] == place.y: bad = "looked at again, your digging wasn't seen"
	mm.burrows.stop()
	_put_back(kept)
	return bad

## the game ended after the record was saved and before the chunk was: the room is dug again
func test_a_room_that_was_never_saved() -> String:
	var c := _ring()
	c.at = [place.x, place.y, place.z]
	var kept := _keep(place)
	await _until(func(): return world.get_block(place.x - 3, place.y, place.z) == Blocks.CHEST)
	var bad := "" if world.get_block(place.x - 3, place.y, place.z) == Blocks.CHEST else "the ring stays with no room in it"
	_put_back(kept)
	return bad

# ── the scrap and the ring ──
func test_one_ring_at_a_time() -> String:
	_ring()
	var b := mm.burrows
	b.circles.clear()
	var bag := {"whose": Burrows.YOU, "name": "Pip", "slots": Burrows._nine(), "scrap": true, "at": [0, 0, 0]}
	b.bags.append(bag)
	for i in 12:
		if b.plan(Burrows.YOU, "none", "green").scrap: return "a second scrap while the first lies unread"
	b.read_scrap(bag)
	var told := func() -> bool: return toasts.any(func(t): return t.contains("ring to the"))
	if bag.scrap or b.circles.size() != 1: return "the scrap didn't make a ring"
	# you're told once the bag's window is closed, and only once
	var was := Game.state
	Game.state = Game.State.INVENTORY
	b.update(0.1, b.today, false)
	var behind: bool = told.call()
	Game.state = Game.State.PLAYING
	b.update(0.1, b.today, false)
	b.update(0.1, b.today, false)
	Game.state = was
	if behind: return "you're told behind the bag's window"
	if toasts.filter(func(t): return t.contains("ring to the")).size() != 1: return "you're told of the ring: %s" % [toasts]
	b.read_scrap(bag)
	if b.circles.size() != 1: return "one scrap made two rings"
	for i in 12:
		if b.plan(Burrows.YOU, "none", "green").scrap: return "a second scrap with a ring still open"
	var c: Dictionary = b.circles[0]
	var far := Vector2(c.hx - home.spawn_point.x, c.hz - home.spawn_point.z).length()
	if far < 150.0 or far > 400.0: return "the ring is %.0f blocks off" % far
	if Vector2(c.x - c.hx, c.z - c.hz).length() > BurrowRooms.RING - 10: return "the place isn't in its ring"
	b.circles.clear()
	b.bags.clear()
	var soon := false
	for i in 4: soon = soon or b.plan(Burrows.YOU, "favourite", "green").scrap
	return "" if soon else "after the ring is done it takes more than four trips to the next scrap"

## the three finds are things of their own, with a picture and a line to them
func test_each_room_has_its_find() -> String:
	for w in [["store", "DIGGERS_WHISTLE"], ["grotto", "GLOWCAP_JAR"], ["nook", "PEBBLE_FISH"]]:
		var id := int(Data.item_ids.get(w[1], -1))
		if id < 0 or not Data.item_tiles.has(id) or String(Data.items[id].get("desc", "")) == "": return "no %s" % w[1]
		var slots := []
		slots.resize(27)
		BurrowRooms.fill_chest(w[0], slots, 4)
		if slots.filter(func(x): return x != null and int(x.id) == id).size() != 1: return "the %s has no %s in its chest" % w
	return ""

func test_each_kind_before_any_comes_twice() -> String:
	var b := Burrows.new(77)
	var seen := {}
	for i in 3:
		b.log_of(Burrows.YOU).trips += 1
		var c := b.new_circle(Burrows.YOU, "Pip", world.gen, home.spawn_point)
		if c.is_empty(): return "no place for a ring"
		seen[c.kind] = true
		b.had[Burrows.YOU] = seen.keys()
		b.circles.clear()
	return "" if seen.size() == 3 else "found: %s" % [seen.keys()]

# ── the way there ──
func test_it_leads_you_there() -> String:
	var c := _ring()
	var kept := _keep(place)
	await _until(func(): return not c.at.is_empty())
	var start := _above(place.x + 18, place.z)
	player.position = start
	var m := mm.spawn("mossling", start) as Mossling
	m.owned = true; m.pet_name = "Pip"; m.bond_xp = Mossling.BOND_2
	var pointed := false
	var ahead := 0.0
	for i in int(60.0 / DT):
		mm.tick(DT)
		pointed = pointed or m.pose_point > 0.0
		var gap := Vector2(m.body.pos.x - player.position.x, m.body.pos.z - player.position.z).length()
		ahead = maxf(ahead, gap)
		if gap > 4.0:                                       # you walk after it
			var step := (m.body.pos - player.position) * Vector3(1, 0, 1)
			var to := player.position + step.normalized() * 4.3 * DT
			player.position = Vector3(to.x, _above(floori(to.x), floori(to.z)).y, to.z)
		if m._here_t > 1.0: break
	var off := Vector2(m.body.pos.x - place.x - 0.5, m.body.pos.z - place.z - 0.5).length()
	var dug := m.pose_dig > 0.0
	for i in int(2.0 / DT): mm.tick(DT)
	var bad := ""
	if not pointed: bad = "it never points"
	elif off > 1.5: bad = "after a minute it's still %.1f blocks from the spot" % off
	elif not dug or not toasts.any(func(t): return t.contains("right under here")): bad = "it doesn't dig at the spot: %s" % [toasts]
	elif ahead > Mossling.LEAD_MOST + 2.0: bad = "it ran %.1f blocks ahead" % ahead
	mm.remove(m)
	_put_back(kept)
	return bad

func test_zz_cleanup() -> String:
	Events.off("toast", _on_toast)
	mm.burrows.stop()
	mm.clear()
	mm.queue_free()
	chests.free()
	world.shutdown()
	world.queue_free()
	player.free()
	Game.world_info = _saved_info
	Game.state = _state
	return ""
