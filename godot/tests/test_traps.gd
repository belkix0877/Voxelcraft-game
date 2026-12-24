extends RefCounted
## Barrows M2: trap blocks. A pressure plate fires the dart walls that face it down an open line; cracked stone
## bricks crumble a moment after you stand on them, taking their neighbours; every Barrow has a trap hall,
## never the first room, whose darts can reach their plates and whose cracked floor has a pit and a ladder.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

## a few blocks in a dictionary, enough for the trap code (everything else is air)
class FakeWorld:
	var b := {}
	var m := {}
	func get_block(x: int, y: int, z: int) -> int:
		return int(b.get(Vector3i(x, y, z), 0))
	func get_meta_at(x: int, y: int, z: int) -> int:
		return int(m.get(Vector3i(x, y, z), 0))
	func set_block(x: int, y: int, z: int, id: int, mt := 0) -> bool:
		b[Vector3i(x, y, z)] = id
		m[Vector3i(x, y, z)] = mt
		return true

func test_trap_blocks() -> String:
	if Blocks.names[Blocks.PRESSURE_PLATE] != "Pressure Plate": return "block 81 is %s" % Blocks.names[81]
	if Blocks.solid[Blocks.PRESSURE_PLATE] != 0: return "you'd bump into a pressure plate"
	if Blocks.solid[Blocks.DART_WALL] != 1 or Blocks.orient[Blocks.DART_WALL] != 1: return "the dart wall isn't a solid facing block"
	if Blocks.solid[Blocks.CRACKED_BRICK] != 1 or Blocks.opaque[Blocks.CRACKED_BRICK] != 1: return "cracked bricks aren't solid"
	if Blocks.face_tile(Blocks.DART_WALL, 0, 3) == Blocks.face_tile(Blocks.DART_WALL, 1, 3): return "the dart wall's holes aren't on its front"
	return ""

func test_dart_walls_answer_their_plate() -> String:
	var w := FakeWorld.new()
	var plate := Vector3i(0, 10, 0)
	w.b[plate] = Blocks.PRESSURE_PLATE
	# north of the plate at chest height, shooting south: answers
	w.set_block(0, 11, -5, Blocks.DART_WALL, 0)
	# east, at feet height, but facing away (east): doesn't
	w.set_block(6, 10, 0, Blocks.DART_WALL, 3)
	# west, facing the plate, but a stone block in the way: doesn't
	w.set_block(-6, 11, 0, Blocks.DART_WALL, 3)
	w.b[Vector3i(-3, 11, 0)] = Blocks.STONE
	# south, facing the plate, too far: doesn't
	w.set_block(0, 10, Traps.REACH + 1, Blocks.DART_WALL, 2)
	var got := Traps.dart_walls_facing(w, plate)
	if got.size() != 1: return "%d dart walls answered, expected 1: %s" % [got.size(), got]
	if got[0][0] != Vector3i(0, 11, -5) or got[0][1] != Vector2i(0, 1) or got[0][2] != 5: return "wrong wall answered: %s" % [got[0]]
	return ""

func test_cracked_floor_caves_in_from_where_you_stood() -> String:
	var w := FakeWorld.new()
	for x in 3:
		for z in 3:
			w.b[Vector3i(x, 9, z)] = Blocks.CRACKED_BRICK
	w.b[Vector3i(5, 9, 5)] = Blocks.CRACKED_BRICK   # not touching the patch: stays
	var t := Traps.new()
	t._crumble[Vector3i(0, 9, 0)] = Traps.HOLD
	t.time = Traps.HOLD - 0.01
	t._run_crumbles(w)
	if w.get_block(0, 9, 0) != Blocks.CRACKED_BRICK: return "the brick gave way before HOLD"
	var gone_at := {}
	for i in 40:
		t.time += 0.05
		t._run_crumbles(w)
		for x in 3:
			for z in 3:
				var q := Vector3i(x, 9, z)
				if not gone_at.has(q) and w.get_block(x, 9, z) == Blocks.AIR:
					gone_at[q] = t.time
	t.free()
	if gone_at.size() != 9: return "%d of 9 cracked bricks fell" % gone_at.size()
	if w.get_block(5, 9, 5) != Blocks.CRACKED_BRICK: return "a separate cracked brick fell too"
	if float(gone_at[Vector3i(2, 9, 2)]) - float(gone_at[Vector3i(0, 9, 0)]) < 3 * Traps.CHAIN: return "the far corner fell as soon as the first brick"
	return ""

func _trap_room(b: Dictionary) -> Array:
	for f in b.floors.size():
		for i in b.floors[f].rooms.size():
			if b.floors[f].rooms[i].type == Barrows.TRAP:
				return [f, i]
	return []

func test_every_barrow_has_a_trap_hall() -> String:
	for seed_value in [4242, 1, 77]:
		var g := WorldGen.new(seed_value)
		g.gen_version = 2
		var n := 0
		for rz in range(-3, 4):
			for rx in range(-3, 4):
				var b := g.structures.barrows.barrow_at(rx, rz)
				if b.is_empty():
					continue
				n += 1
				if _trap_room(b).is_empty(): return "seed %d: a Barrow at %d,%d has no trap hall" % [seed_value, b.x, b.z]
				for fl: Dictionary in b.floors:
					if fl.rooms[fl.entry].type == Barrows.TRAP: return "a trap hall is the first room of a floor"
		if n == 0: return "seed %d has no Barrows to check" % seed_value
	return ""

func test_trap_hall_is_built_to_work() -> String:
	var g := WorldGen.new(4242)
	g.gen_version = 2
	var b: Dictionary = {}
	for rz in range(-3, 4):
		for rx in range(-3, 4):
			var c := g.structures.barrows.barrow_at(rx, rz)
			if not c.is_empty() and b.is_empty():
				b = c
	var fi: Array = _trap_room(b)
	var fl: Dictionary = b.floors[fi[0]]
	var room: Dictionary = fl.rooms[fi[1]]
	var y: int = fl.y
	# the chunks round the room, generated for real
	var cw := ChunkWorld.new()
	for cz in range(floori((room.z0 - 2) / 16.0), floori((room.z1 + 2) / 16.0) + 1):
		for cx in range(floori((room.x0 - 2) / 16.0), floori((room.x1 + 2) / 16.0) + 1):
			var c := Chunk.new(cx, cz)
			g.generate(c)
			c.finish_generation()
			cw.chunks[Vector2i(cx, cz)] = c
	var plates := []
	for z in range(room.z0, room.z1 + 1):
		for x in range(room.x0, room.x1 + 1):
			if cw.get_block(x, y, z) == Blocks.PRESSURE_PLATE:
				plates.append(Vector3i(x, y, z))
	if plates.size() != 2: return "%d pressure plates in the trap hall, expected 2" % plates.size()
	for p: Vector3i in plates:
		if Traps.dart_walls_facing(cw, p).is_empty(): return "no dart wall answers the plate at %s" % p
		if Blocks.solid[cw.get_block(p.x, p.y - 1, p.z)] != 1: return "the plate at %s has nothing under it" % p
	var cracked := 0
	var ladder := false
	for z in range(room.z0, room.z1 + 1):
		for x in range(room.x0, room.x1 + 1):
			if cw.get_block(x, y - 1, z) == Blocks.CRACKED_BRICK:
				cracked += 1
				for d in range(2, 5):
					if cw.get_block(x, y - d, z) != Blocks.AIR and cw.get_block(x, y - d, z) != Blocks.LADDER:
						return "no pit under the cracked floor at %d,%d (y-%d)" % [x, z, d]
				if Blocks.solid[cw.get_block(x, y - 5, z)] != 1: return "the pit has no floor"
			if cw.get_block(x, y - 2, z) == Blocks.LADDER:
				ladder = true
	if cracked < 5: return "only %d cracked floor blocks" % cracked
	if not ladder: return "no ladder out of the pit"
	return ""

## chunk lookups for the generated chunks above
class ChunkWorld:
	var chunks := {}
	func get_block(x: int, y: int, z: int) -> int:
		var c: Chunk = chunks.get(Vector2i(floori(x / 16.0), floori(z / 16.0)))
		return c.get_block(x & 15, y, z & 15) if c != null else 0
	func get_meta_at(x: int, y: int, z: int) -> int:
		var c: Chunk = chunks.get(Vector2i(floori(x / 16.0), floori(z / 16.0)))
		return c.meta[(x & 15) + (z & 15) * 16 + y * Blocks.AREA] if c != null else 0
