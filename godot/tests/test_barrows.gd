extends RefCounted
## Barrows (world gen 2): layouts are pure and deterministic, fit their reach, every room can be walked to, the
## loot tables are valid, old worlds (gen 1) never get one, and the blocks really come out underground.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

## some Barrows of a seed (gen 2), searched over a square of regions
func _find(seed_value: int, want: int) -> Array:
	var g := WorldGen.new(seed_value)
	g.gen_version = 2
	var out := []
	for rz in range(-4, 5):
		for rx in range(-4, 5):
			var b := g.structures.barrows.barrow_at(rx, rz)
			if not b.is_empty():
				out.append(b)
				if out.size() >= want:
					return out
	return out

func test_found_and_deterministic() -> String:
	var a := _find(4242, 6)
	if a.size() < 4: return "only %d Barrows in 81 regions of seed 4242" % a.size()
	var g2 := WorldGen.new(4242)
	g2.gen_version = 2
	for b: Dictionary in a:
		var again := g2.structures.barrows.barrow_at(b.rx, b.rz)
		if JSON.stringify(again) != JSON.stringify(b): return "region %d,%d came out differently the second time" % [b.rx, b.rz]
	return ""

func test_layout_rules() -> String:
	for seed_value in [4242, 1, 77]:
		for b: Dictionary in _find(seed_value, 5):
			if b.floors.size() != 3: return "%d floors" % b.floors.size()
			var e := _vault_rules(b)
			if e != "": return e
			for f in 2:
				var fl: Dictionary = b.floors[f]
				var n: int = fl.rooms.size()
				if n < 4 or n > 6: return "floor %d has %d rooms" % [f, n]
				var types := {}
				var cells := {}
				for room: Dictionary in fl.rooms:
					types[room.type] = int(types.get(room.type, 0)) + 1
					if cells.has(room.cell): return "two rooms in cell %s" % room.cell
					cells[room.cell] = true
					# reach: rooms and walls within REACH of the centre
					if absi(room.x0 - 1 - int(b.x)) > Barrows.REACH or absi(room.x1 + 1 - int(b.x)) > Barrows.REACH: return "a room pokes out of reach"
				if int(types.get(Barrows.STAIR, 0)) != 1 or int(types.get(Barrows.LANDING, 0)) != 1: return "floor %d: stairs %s" % [f, types]
				if f == 0 and not types.has(Barrows.STORE): return "floor 1 has no storeroom"
				if f == 1 and not types.has(Barrows.GUARD): return "floor 2 has no guard room"
				# every room reachable from the entry along the corridors
				var seen := {0: true}
				var grew := true
				while grew:
					grew = false
					for l: Array in fl.links:
						if seen.has(l[0]) != seen.has(l[1]):
							seen[l[0]] = true
							seen[l[1]] = true
							grew = true
				if seen.size() != n: return "floor %d: only %d of %d rooms can be reached" % [f, seen.size(), n]
				# the stair room sits on the grid's edge, not next to the entry
				var s: Vector2i = fl.rooms[fl.stair].cell
				if not (s.x == 0 or s.y == 0 or s.x == 4 or s.y == 4): return "stair room off the edge"
				if Barrows._grid_dist(s, fl.rooms[fl.entry].cell) < 3: return "stair room next to the entry"
			# floor 2 starts where floor 1's stairs go down
			if b.floors[1].rooms[0].cell != b.floors[0].rooms[b.floors[0].stair].cell: return "floor 2's landing isn't under the stairs"
			if int(b.floors[1].y) < 9 + 10: return "floor 2 too deep to leave room for floor 3"
	return ""

## killed by the Knight, your death echo waits in the room before the arena (clear of the stair, and out of its own
## 16-block reach from the arena), never inside it; with no fight on it stays where you fell
func test_echo_waits_outside_the_arena() -> String:
	var bm := BarrowManager.new()
	var err := ""
	for b: Dictionary in _find(4242, 6):
		var fl: Dictionary = b.floors[2]
		var ar: Dictionary = fl.rooms[fl.arena]
		var died := Vector3(ar.cx + 0.5, fl.y, ar.cz + 0.5)
		bm._fight = {}
		if bm.echo_spot(died) != died:
			err = "moved with no fight on"
			break
		bm._fight = {"fl": fl}
		var at := bm.echo_spot(died)
		var landing: Dictionary = fl.rooms[fl.entry]
		if at.x < landing.x0 or at.x > landing.x1 + 1 or at.z < landing.z0 or at.z > landing.z1 + 1:
			err = "%s isn't in the room before the arena" % at
			break
		var gap := Vector2(maxf(absf(at.x - ar.cx) - Barrows.ARENA_HALF, 0.0), maxf(absf(at.z - ar.cz) - Barrows.ARENA_HALF, 0.0)).length()
		if gap < 10.0:
			err = "only %.1f blocks from the arena" % gap
			break
	bm.free()
	return err

func test_loot_tables() -> String:
	for table in [Barrows.LOOT_HALLS, Barrows.LOOT_CRYPTS, Barrows.LOOT_VAULT]:
		var got := StructureLoot.roll_loot(table, 10, 20, 30, 4242)
		if got.is_empty(): return "table %d rolled nothing" % table
		for e: Array in got:
			if int(e[0]) <= 0: return "table %d has an unknown item" % table
	return ""

func test_old_worlds_have_none() -> String:
	var g := WorldGen.new(4242)   # gen 1, as every world made before 1.0.10
	var b: Dictionary = _find(4242, 1)[0]
	var c := Chunk.new(floori(float(b.x) / 16.0), floori(float(b.z) / 16.0))
	g.generate(c)
	c.finish_generation()
	var y1: int = b.floors[0].y
	var lx := int(b.x) - c.cx * 16
	var lz := int(b.z) - c.cz * 16
	if c.get_block(lx, y1 + 1, lz) == Structures.LANTERN: return "a gen 1 world built a Barrow's landing"
	return ""

func test_blocks_come_out() -> String:
	var b: Dictionary = _find(4242, 1)[0]
	var g := WorldGen.new(4242)
	g.gen_version = 2
	# the landing room under the shaft: air in the room, a pillar in the middle, the surface ring at the top
	var c := Chunk.new(floori(float(b.x) / 16.0), floori(float(b.z) / 16.0))
	g.generate(c)
	c.finish_generation()
	var lx := int(b.x) - c.cx * 16
	var lz := int(b.z) - c.cz * 16
	var y1: int = b.floors[0].y
	var room: Dictionary = b.floors[0].rooms[0]
	var rx: int = room.x1 - 1 - c.cx * 16
	if rx >= 0 and rx < 16:
		if c.get_block(rx, y1 + 1, lz) != Blocks.AIR: return "no air inside the landing room"
	if c.get_block(lx, y1 + 2, lz) == Blocks.AIR: return "no centre pillar in the stairwell"
	var any_step := false
	for p: Vector2i in Barrows.RING:
		for y in range(y1, int(b.top)):
			var id := c.get_block(lx + p.x, y, lz + p.y)
			if id == Blocks.COBBLE or id == Structures.COBBLE_SLAB:
				any_step = true
	if not any_step: return "no steps in the spiral"
	return ""

## floor 3: the antechamber under floor 2's stairs, the arena round the centre with its door where the corridor
## comes in, the vault on the far side (never linked: its only way in is the sealed door), all within reach
func _vault_rules(b: Dictionary) -> String:
	var fl: Dictionary = b.floors[2]
	if fl.rooms[0].cell != b.floors[1].rooms[b.floors[1].stair].cell: return "floor 3's antechamber isn't under floor 2's stairs"
	if int(fl.y) < 10: return "floor 3 too deep: y %d" % fl.y
	var ar: Dictionary = fl.rooms[fl.arena]
	var vt: Dictionary = fl.rooms[fl.vault]
	if ar.type != Barrows.ARENA or vt.type != Barrows.VAULT: return "floor 3 rooms: %s %s" % [ar.type, vt.type]
	if int(ar.cx) != int(b.x) or int(ar.cz) != int(b.z): return "the arena isn't at the Barrow's centre"
	if fl.links.size() != 1: return "floor 3 has %d corridors" % fl.links.size()
	for room: Dictionary in fl.rooms:
		for v in [room.x0 - 1 - int(b.x), room.x1 + 1 - int(b.x), room.z0 - 1 - int(b.z), room.z1 + 1 - int(b.z)]:
			if absi(v) > Barrows.REACH: return "a floor 3 room pokes out of reach"
	# the door is where the corridor's last leg meets the arena wall, the seal is on the opposite wall
	var door := Barrows.gate(fl, "door")
	var seal := Barrows.gate(fl, "seal")
	var legs := Barrows.link_legs(fl, fl.links[0])
	for p: Vector3i in door:
		var on := false
		for leg: Array in legs:
			if p.x >= leg[0] - 1 and p.x <= leg[2] + 1 and p.z >= leg[1] - 1 and p.z <= leg[3] + 1:
				on = true
		if not on: return "the arena door at %s isn't on the corridor" % p
	for p: Vector3i in seal:
		var nx: int = clampi(p.x, vt.x0, vt.x1)
		var nz: int = clampi(p.z, vt.z0, vt.z1)
		if absi(p.x - nx) + absi(p.z - nz) != 1: return "the vault's seal at %s isn't in the vault's wall" % p
	return ""

## gen 2 must stay byte-identical once players have worlds made with it (or Barrows get cut at chunk seams).
## GOLDEN2 is the hash of the 5 x 5 chunks round seed 4242's nearest Barrow; 0 means not filled in yet.
const GOLDEN2 := 1946926471   # M3: floor 3 (antechamber, arena, sealed vault)

func test_gen2_unchanged() -> String:
	var b: Dictionary = _find(4242, 1)[0]
	var g := WorldGen.new(4242)
	g.gen_version = 2
	var h := 0
	var ccx := floori(float(b.x) / 16.0)
	var ccz := floori(float(b.z) / 16.0)
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var c := Chunk.new(ccx + dx, ccz + dz)
			g.generate(c)
			c.finish_generation()
			h = (h * 31 + hash(c.blocks) + hash(c.meta) * 7) & 0x7FFFFFFF
	print("    gen 2 Barrow hash (seed 4242): %d" % h)
	if GOLDEN2 != 0 and h != GOLDEN2:
		return "gen 2 generation changed: hash %d, it was %d" % [h, GOLDEN2]
	return ""

## guards spawn once: what was spawned survives a save and load, so a cleared Barrow stays cleared
func test_spawned_rooms_saved() -> String:
	var b: Dictionary = _find(4242, 1)[0]
	var m := BarrowManager.new()
	m.spawned[BarrowManager.room_key(b, 0, 2)] = true
	m.spawned[BarrowManager.room_key(b, 1, 3)] = true
	var d: Dictionary = JSON.parse_string(JSON.stringify(m.to_dict()))   # as the world info file stores it
	var m2 := BarrowManager.new()
	m2.load_dict(d)
	var ok := m2.spawned.has(BarrowManager.room_key(b, 0, 2)) and m2.spawned.has(BarrowManager.room_key(b, 1, 3)) and m2.spawned.size() == 2
	m.free()
	m2.free()
	if not ok: return "spawned rooms didn't survive save and load"
	# every guard list names creatures the game has, and floor 1 has no stalkers
	var g := WorldGen.new(4242)
	g.gen_version = 2
	for f in 2:
		for i in b.floors[f].rooms.size():
			for t in g.structures.barrows.guards(b, f, i):
				if not String(t) in ["zombie", "skeleton", "spider", "stalker"]: return "unknown guard %s" % t
				if f == 0 and t == "stalker": return "a stalker on floor 1"
	return ""

## guards wake when you step into their room or its doorway, never through a wall from the corridor next door
func test_rooms_wake_from_inside_only() -> String:
	var room := {"x0": 10, "x1": 18, "z0": -4, "z1": 4, "cx": 14, "cz": 0}
	if not BarrowManager.in_room(room, Vector3(14.5, 40, 0.5)): return "the middle of the room doesn't wake it"
	if not BarrowManager.in_room(room, Vector3(9.2, 40, 0.5)): return "the west doorway doesn't wake it"
	if not BarrowManager.in_room(room, Vector3(14.5, 40, 5.8)): return "the south doorway doesn't wake it"
	if BarrowManager.in_room(room, Vector3(14.5, 40, 8.0)): return "it woke from 3 blocks past its south wall"
	if BarrowManager.in_room(room, Vector3(6.0, 40, 0.5)): return "it woke from 4 blocks past its west wall"
	return ""


class HalfLoaded extends RefCounted:
	var ready_below_x := 16   # chunks west of x 16 are loaded, the rest aren't
	func is_ready_at(x: int, _z: int) -> bool:
		return x < ready_below_x

## a room wakes only once all the ground under it is loaded: guards over unloaded ground can't stand up, and a room
## that woke anyway was marked done with nobody in it (Mike's guard test caught it when chunks were slow)
func test_room_waits_for_its_ground() -> String:
	var w := HalfLoaded.new()
	var room := {"x0": 2, "x1": 10, "z0": -4, "z1": 4, "cx": 6, "cz": 0}
	var across := {"x0": 10, "x1": 18, "z0": -4, "z1": 4, "cx": 14, "cz": 0}
	var a := BarrowManager.room_loaded_in(w, room)
	var b := BarrowManager.room_loaded_in(w, across)
	if not a: return "a room on loaded ground counts as unloaded"
	if b: return "a room half over unloaded ground counts as loaded"
	return ""


## floor 3 built into real chunks: the arena is open with its door clear, the vault is closed in Barrow Seal all round
## with its sealed door, and its chest holds the vault's loot table
func test_vault_blocks() -> String:
	var b: Dictionary = _find(4242, 1)[0]
	var g := WorldGen.new(4242)
	g.gen_version = 2
	var chunks := {}
	for cz in range(floori((int(b.z) - 20) / 16.0), floori((int(b.z) + 20) / 16.0) + 1):
		for cx in range(floori((int(b.x) - 20) / 16.0), floori((int(b.x) + 20) / 16.0) + 1):
			var c := Chunk.new(cx, cz)
			g.generate(c)
			c.finish_generation()
			chunks[Vector2i(cx, cz)] = c
	var at := func(x: int, y: int, z: int) -> int:
		var c: Chunk = chunks[Vector2i(x >> 4, z >> 4)]
		return c.get_block(x & 15, y, z & 15)
	var fl: Dictionary = b.floors[2]
	var y: int = fl.y
	var ar: Dictionary = fl.rooms[fl.arena]
	var vt: Dictionary = fl.rooms[fl.vault]
	if at.call(ar.cx + 2, y + 2, ar.cz) != Blocks.AIR: return "the arena isn't open"
	for p: Vector2i in [Vector2i(4, 4), Vector2i(-5, 4), Vector2i(4, -5), Vector2i(-5, -5)]:
		if at.call(ar.cx + p.x, y + 2, ar.cz + p.y) != Barrows.STONEBRICK: return "no pillar at %s in the arena" % p
	for p: Vector3i in Barrows.gate(fl, "door"):
		if at.call(p.x, p.y, p.z) != Blocks.AIR: return "the arena door is blocked at %s" % p
	for p: Vector3i in Barrows.gate(fl, "seal"):
		if at.call(p.x, p.y, p.z) != Blocks.BARROW_SEAL: return "the vault door isn't sealed at %s" % p
	# every block round the vault (walls, floor, roof) is seal
	for yy in range(y - 1, y + Barrows.ROOM_H + 1):
		for z in range(vt.z0 - 1, vt.z1 + 2):
			for x in range(vt.x0 - 1, vt.x1 + 2):
				var edge: bool = yy == y - 1 or yy == y + Barrows.ROOM_H or x == vt.x0 - 1 or x == vt.x1 + 1 or z == vt.z0 - 1 or z == vt.z1 + 1
				if edge and at.call(x, yy, z) != Blocks.BARROW_SEAL: return "a gap in the vault's seal at %s" % Vector3i(x, yy, z)
	if at.call(vt.cx, y, vt.cz) != Blocks.CHEST: return "no chest in the vault"
	var c: Chunk = chunks[Vector2i(int(vt.cx) >> 4, int(vt.cz) >> 4)]
	if (c.meta[(int(vt.cx) & 15) + (int(vt.cz) & 15) * Blocks.CS + y * Blocks.AREA] >> 2) & 15 != Barrows.LOOT_VAULT: return "the vault chest isn't on the vault's loot table"
	return ""
