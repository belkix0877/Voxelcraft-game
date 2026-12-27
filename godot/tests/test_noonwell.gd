extends RefCounted
## Noonwells (world gen 4, world/noonwells.gd) as they're built: only near the equator and only in gen 4, the same every time,
## the dots stand where the real sun's noon light reaches, you can walk in from the grass and out again, nothing but the door
## leads to the chest, and the chest always holds the Noonglass.

var tree: SceneTree
var _chunks := {}

func setup(t: SceneTree) -> void:
	tree = t

func _gen(seed_value: int, gen := 4) -> WorldGen:
	var g := WorldGen.new(seed_value)
	g.gen_version = gen
	return g

func _find(g: WorldGen, want: int) -> Array:
	var out := []
	for rz in range(5, 12):
		for rx in range(-3, 4):
			var w := g.structures.noonwells.well_at(rx, rz)
			if not w.is_empty() and out.size() < want: out.append(w)
	return out

## the blocks round a well, as a lookup (x, y, z from the middle of its floor) -> id
func _area(g: WorldGen, w: Dictionary) -> Callable:
	_chunks = {}
	var r := Noonwells.REACH + 8
	for cz in range(floori((int(w.z) - r) / 16.0), floori((int(w.z) + r) / 16.0) + 1):
		for cx in range(floori((int(w.x) - r) / 16.0), floori((int(w.x) + r) / 16.0) + 1):
			var c := Chunk.new(cx, cz)
			g.generate(c)
			c.finish_generation()
			_chunks[Vector2i(cx, cz)] = c
	return func(p: Vector3i) -> int:
		var x := int(w.x) + p.x
		var z := int(w.z) + p.z
		var c: Chunk = _chunks.get(Vector2i(floori(x / 16.0), floori(z / 16.0)))
		return -1 if c == null or int(w.y0) + p.y < 0 else c.get_block(x - c.cx * 16, int(w.y0) + p.y, z - c.cz * 16)

func test_where_they_are() -> String:
	var g := _gen(4242)
	var a := _find(g, 40)
	if a.size() < 8: return "only %d wells in 49 regions" % a.size()
	var again := _find(_gen(4242), 40)
	for i in a.size():
		var w: Dictionary = a[i]
		if w != again[i]: return "another well the second time at %d %d" % [w.x, w.z]
		if absf(Seasons.latitude(w.z, 4)) > Noonwells.BELT: return "a well at %.1f degrees" % Seasons.latitude(w.z, 4)
	for rx in range(-3, 4):
		for rz in [-20, 0, 3, 14]:
			if not g.structures.noonwells.well_at(rx, rz).is_empty(): return "a well far from the equator, region %d %d" % [rx, rz]
	# an older world never gets one
	var w0: Dictionary = a[0]
	var old := _area(_gen(4242, 3), w0)
	for q: Vector3i in Noonwells.door({"x": 0, "y0": 0, "z": 0}):
		if old.call(q) == Blocks.BARROW_SEAL: return "a door in a gen 3 world"
	return ""

func test_the_dots_are_the_suns() -> String:
	for lat: float in [-11.5, -5.0, 0.0, 3.3, 5.8, 11.9]:
		var noon := Noonwells.noon_of(lat)
		for n: int in [8, 5, 4, 3, 2, 0, -3, -8]:
			var lean := Seasons.sun_lean(noon - n)
			var slope := tan(deg_to_rad(lat - lean))
			if absf(slope - Noonwells.noon_slope(lat, n)) > 0.001: return "lat %.1f, %d days before: the slope is off" % [lat, n]
		if absf(Noonwells.noon_slope(lat, 0)) * (Noonwells.DEPTH + Noonwells.RIM) > 1.5: return "lat %.1f: the sun misses the middle stone on its own day" % lat
		if absf(Noonwells.noon_slope(lat, 4)) * (Noonwells.DEPTH + Noonwells.RIM) < 2.5: return "lat %.1f: the light lies on the stone four days before" % lat
		# lower every day, and each count has its dots
		var last := 99.0
		for n: int in [8, 5, 4]:
			var at := Noonwells.reaches(Noonwells.noon_slope(lat, n))
			if at.y >= last and last > 0.0: return "lat %.1f: the light doesn't come down by day %d" % [lat, n]
			last = at.y
		var seen := {}
		for d: Vector3i in Noonwells.dots(lat):
			if seen.has(d): return "lat %.1f: two dots in one place, %s" % [lat, d]
			seen[d] = true
			if absi(d.x) > 3 or absi(d.z) > Noonwells.HALF + 1 or d.y < -1 or d.y >= Noonwells.DEPTH: return "lat %.1f: a dot outside the well, %s" % [lat, d]
			if d.y == -1 and absi(d.z) > Noonwells.HALF: return "lat %.1f: a floor dot under the wall, %s" % [lat, d]
		if not seen.has(Vector3i(0, -1, 0)) or seen.size() < 35: return "lat %.1f: %d dots" % [lat, seen.size()]
	return ""

func test_way_in_and_the_shut_room() -> String:
	var g := _gen(4242)
	for w: Dictionary in _find(g, 5):
		var at := _area(g, w)
		var name := "well %d %d: " % [w.x, w.z]
		var bad := _open(at, name)
		if bad != "": return bad
		for d: Vector3i in w.dots:
			if at.call(d) != Noonwells.BASALT: return name + "no dot at %s" % d
		# on foot from the floor to the grass, a step up at a time
		var free := func(p: Vector3i) -> bool: return Blocks.solid[maxi(int(at.call(p)), 0)] == 0
		var stand := func(p: Vector3i) -> bool: return free.call(p) and free.call(p + Vector3i.UP) and Blocks.solid[maxi(int(at.call(p + Vector3i.DOWN)), 0)] == 1
		var todo: Array[Vector3i] = [Vector3i(0, 0, 0)]
		var been := {todo[0]: true}
		var out := false
		var up := 0
		while not todo.is_empty() and not out:
			var p: Vector3i = todo.pop_front()
			up = maxi(up, p.y)
			if maxi(absi(p.x), absi(p.z)) > Noonwells.REACH + 3: out = true
			for d: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
				for dy: int in [0, 1, -1]:
					var q := p + d + Vector3i(0, dy, 0)
					if been.has(q) or not stand.call(q) or (dy == 1 and not free.call(p + Vector3i(0, 2, 0))) or (dy == -1 and not free.call(q + Vector3i(0, 2, 0))): continue
					been[q] = true
					todo.append(q)
		if not out: return name + "no way up from the floor (came %d high of %d)" % [up, Noonwells.DEPTH]
		if been.has(Vector3i(-10, 0, 0)): return name + "you can walk into the room with the door shut"
	return ""

func _open(at: Callable, name: String) -> String:
	for y in Noonwells.DEPTH + 4:
		for z in range(-1, 2):
			for x in range(-1, 2):
				if at.call(Vector3i(x, y, z)) != Blocks.AIR: return name + "something in the light's way at %s" % Vector3i(x, y, z)
	for q: Vector3i in Noonwells.door({"x": 0, "y0": 0, "z": 0}):
		if at.call(q) != Blocks.BARROW_SEAL: return name + "the door isn't sealed at %s" % q
	# the room's shell has no hole: from inside, air never reaches the seal's outside
	var todo: Array[Vector3i] = [Vector3i(-10, 0, 0)]
	var been := {todo[0]: true}
	while not todo.is_empty():
		var p: Vector3i = todo.pop_back()
		if p.x < -13 or p.x > -4 or absi(p.z) > 4: return name + "the room is open at %s" % p
		for d: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK, Vector3i.UP, Vector3i.DOWN]:
			var q := p + d
			if been.has(q) or at.call(q) == Blocks.BARROW_SEAL: continue
			been[q] = true
			todo.append(q)
	if at.call(Vector3i(-11, 0, 0)) != Blocks.CHEST: return name + "no chest"
	return ""

func test_the_glass_is_always_in_the_chest() -> String:
	for i in 50:
		var n := 0
		for s: Array in StructureLoot.roll_loot(Noonwells.LOOT, i * 31, 30, 3500 - i, 4242):
			if int(s[0]) == Noonglass.id(): n += int(s[1])
		if n != 1: return "%d Noonglasses in chest %d" % [n, i]
	return ""
