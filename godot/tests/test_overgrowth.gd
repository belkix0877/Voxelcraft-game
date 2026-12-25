extends RefCounted
## Old walls grow ivy (world/overgrowth.gd), by the player's own numbers: stone after 20 days, anything else after 40, then
## slowly up the house; a shovel takes it off.

var tree: SceneTree
var world: VoxelWorld
const O := Vector3i(8, 88, 8)

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame

## a hut of `id`, 5 x 5 and 4 high, with a door in its south side, a window in the east, and a roof; told as if just built
func _hut(o: Overgrowth, id: int) -> void:
	for z in range(-8, 9):
		for x in range(-8, 9):
			world.set_block(O.x + x, O.y, O.z + z, Blocks.GRASS)
			for y in range(1, 9): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)
	for y in range(1, 6):
		for z in range(-2, 3):
			for x in range(-2, 3):
				if y < 5 and absi(x) < 2 and absi(z) < 2: continue
				var p := O + Vector3i(x, y, z)
				var what := id
				if x == 0 and z == 2 and y < 3: what = Blocks.DOOR
				if x == 2 and z == 0 and y == 2: what = Blocks.GLASS
				world.set_block(p.x, p.y, p.z, what, (Blocks.DOOR_TOP if y == 2 else 0) if what == Blocks.DOOR else 0)
				if o != null and what == id: Events.emit_event("block_placed", {"id": id, "pos": p})

func _ivy() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for y in range(1, 8):
		for z in range(-7, 8):
			for x in range(-7, 8):
				if world.get_block(O.x + x, O.y + y, O.z + z) == Blocks.IVY: out.append(Vector3i(x, y, z))
	return out

func _live(o: Overgrowth, from: float, to: float) -> void:
	var d := from
	while d <= to:
		o.today = d
		for c in o.corners.keys(): o.grow(c)
		d += 0.5

func test_ivy_climbs_old_walls() -> String:
	var o := Overgrowth.new(world)
	o.today = 5.0
	_hut(o, Blocks.COBBLE)
	var err := ""
	_live(o, 5.0, 24.5)
	if not _ivy().is_empty(): err = "ivy before 20 days"
	_live(o, 25.0, 31.0)
	var young := _ivy().size()
	var high := 0
	for p in _ivy(): high = maxi(high, p.y)
	if err == "" and (young < 2 or young > 40): err = "%d shoots after 26 days" % young
	if err == "" and high > 4: err = "at the eaves in four days"
	_live(o, 31.0, 90.0)
	var old := _ivy()
	if err == "" and old.size() < young * 2: err = "it hardly grows: %d, then %d" % [young, old.size()]
	for p in old:
		if absi(p.x) < 2 and absi(p.z) < 2: err = "ivy indoors at %s" % p
		if p.z == 3 and p.x == 0 and p.y < 3: err = "ivy on the doorstep"
		if p.x == 3 and p.z == 0 and p.y == 2: err = "ivy over the window"
		var f := world.get_meta_at(O.x + p.x, O.y + p.y, O.z + p.z) & 3
		var d: Vector2i = Blocks.FACING_DIR[f]
		if world.get_block(O.x + p.x - d.x, O.y + p.y, O.z + p.z - d.y) != Blocks.COBBLE: err = "ivy on nothing at %s" % p
	# the shovel
	if err == "":
		var at := O + old[0]
		Events.emit_event("ivy_scraped", {"pos": at})
		if world.get_block(at.x, at.y, at.z) == Blocks.IVY: err = "a shovel doesn't take it off"
		var left := 0
		for dy in range(-1, 2):
			if world.get_block(at.x, at.y + dy, at.z) == Blocks.IVY: left += 1
		if left > 0: err = "it leaves the ivy right beside"
	# take a wall down and the ivy on it goes
	if err == "" and not _ivy().is_empty():
		var p := O + _ivy()[0]
		var d: Vector2i = Blocks.FACING_DIR[world.get_meta_at(p.x, p.y, p.z) & 3]
		world.set_block(p.x - d.x, p.y, p.z - d.y, Blocks.AIR)
		if world.get_block(p.x, p.y, p.z) == Blocks.IVY: err = "ivy hangs in the air"
	o.stop()
	return err

## a wall at the very edge of a corner of 8 x 8 x 8: the ivy in front of it hangs in the next one
func test_what_a_shovel_cleans_stays_clean() -> String:
	var o := Overgrowth.new(world)
	o.today = 1.0
	_hut(null, Blocks.AIR)
	for y in range(1, 5):
		for z in range(-2, 3):
			for x in range(-2, 3): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.COBBLE if z == -1 else Blocks.AIR)
	for y in range(1, 5):
		for x in range(-2, 3): Events.emit_event("block_placed", {"id": Blocks.COBBLE, "pos": O + Vector3i(x, y, -1)})
	o.today = 45.0
	for c: Vector3i in o.corners.keys(): o.grow(c)
	var err := ""
	var south := func() -> Array: return _ivy().filter(func(p: Vector3i) -> bool: return p.z == 0)
	var cut := 0
	while cut < 40 and not south.call().is_empty():
		Events.emit_event("ivy_scraped", {"pos": O + south.call()[0]})
		cut += 1
	if cut == 0 or cut == 40: err = "nothing to scrape, or it won't come off"
	o.today = 45.0 + Overgrowth.CLEAN - 1.0
	for c: Vector3i in o.corners.keys(): o.grow(c)
	if err == "" and not south.call().is_empty(): err = "%d are back before the wall's clean days are over" % south.call().size()
	o.today = 45.0 + Overgrowth.CLEAN + 25.0
	for c: Vector3i in o.corners.keys(): o.grow(c)
	if err == "" and south.call().is_empty(): err = "it never comes back"
	o.stop()
	return err

func test_wood_takes_longer_and_time_away_counts() -> String:
	var o := Overgrowth.new(world)
	o.today = 1.0
	_hut(o, Blocks.PLANKS)
	_live(o, 1.0, 40.0)
	var err := "" if _ivy().is_empty() else "ivy on wood before 40 days"
	var b := Overgrowth.new(world, JSON.parse_string(JSON.stringify(o.to_list())))      # saved, and opened long after
	o.stop()
	b.today = 120.0
	for c in b.corners.keys(): b.grow(c)
	if err == "" and _ivy().size() < 12: err = "120 days away and %d shoots" % _ivy().size()
	b.stop()
	return err

func test_what_nature_makes_stays_bare() -> String:
	var o := Overgrowth.new(world)
	_hut(o, Blocks.STONE)
	var err := "" if o.corners.is_empty() else "plain stone ages"
	o.here = false
	Events.emit_event("block_placed", {"id": Blocks.COBBLE, "pos": O})
	if err == "" and not o.corners.is_empty(): err = "building in another dimension ages the Overworld"
	o.stop()
	Events.emit_event("block_placed", {"id": Blocks.COBBLE, "pos": O})
	return err

func test_ivy_is_drawn() -> String:
	var o := Overgrowth.new(world)
	_hut(o, Blocks.COBBLE)
	o.stop()
	var bare := await _leaves_drawn()
	world.set_block(O.x + 1, O.y + 1, O.z + 3, Blocks.IVY, 0)
	var one := await _leaves_drawn()
	world.set_block(O.x + 1, O.y + 2, O.z + 3, Blocks.IVY, 0)
	var two := await _leaves_drawn()
	if one - bare != 2: return "a shoot is %d triangles, not 2" % (one - bare)
	return "" if two - bare == 6 else "a shoot over ivy with a second sheet makes %d triangles, not 6" % (two - bare)

## triangles of the cut-out layer (leaves, plants, ivy) in the chunk the hut stands in
func _leaves_drawn() -> int:
	var c: Chunk = world.get_chunk(O.x >> 4, O.z >> 4)
	var nine := []
	for dz in range(-1, 2):
		for dx in range(-1, 2): nine.append(world.get_chunk((O.x >> 4) + dx, (O.z >> 4) + dz))
	var m := ChunkMesher.new(nine)
	m.build()
	await tree.process_frame
	return m.layers[1].idx.size() / 3

func test_zz_cleanup() -> String:
	world.queue_free()
	await tree.process_frame
	return ""
