extends RefCounted
## The villagers' daily rounds: the way they find goes round walls, water and the crops, keeps to the paths there are,
## is the same every time, and they walk it from door to place and home again.

class Land:                              # flat grass at height 0, feet at 1; put() lays other blocks
	var other := {}
	func put(x: int, y: int, z: int, id: int) -> void: other[Vector3i(x, y, z)] = id
	func get_block(x: int, y: int, z: int) -> int:
		return other.get(Vector3i(x, y, z), Blocks.GRASS if y == 0 else (Blocks.STONE if y < 0 else Blocks.AIR))

class Folk:                              # walks straight where it's told
	class Body:
		var pos := Vector3(0.5, 1, 0.5)
	var body := Body.new()
	var work_t := 0.0
	var ai_t := 0.0
	var walking := false
	var target_yaw := 0.0
	var hold := 0.0
	var worked := []
	func set_state(_s) -> void: pass
	func _start_work(_w) -> void:
		work_t = 5.0
		worked.append(Vector3i(body.pos.floor()))

func _way(w, from: Vector3i, to: Vector3i, near := 0) -> Array:
	var way := Rounds.Way.new(from, to, near)
	for i in 200:
		if way.look(w, 40): return way.found
	return ["never done"]

## each step is one block on, up or down one at the most, and stands on something
func _walkable(w, way: Array) -> bool:
	for i in way.size():
		if not Rounds.Way.stands(w, way[i]): return false
		if i > 0 and (absi(way[i].x - way[i - 1].x) > 1 or absi(way[i].z - way[i - 1].z) > 1 or absi(way[i].y - way[i - 1].y) > 1): return false
	return true

func test_the_way_goes_round_things() -> String:
	var w := Land.new()
	for z in range(-6, 5):               # a wall two high with its open end at z 5, water before it, crops behind it
		for y in [1, 2]: w.put(5, y, z, Blocks.STONE)
		w.put(3, 0, z - 4, Blocks.WATER)
		w.put(8, 0, z - 2, Blocks.FARMLAND)
	var a := Vector3i(0, 1, 0)
	var b := Vector3i(12, 1, 0)
	var way := _way(w, a, b)
	if way.is_empty() or way[0] != a or way[-1] != b: return "found no way round: %s" % [way]
	if not _walkable(w, way): return "that can't be walked: %s" % [way]
	if way != _way(w, a, b): return "another way the second time"
	w.put(20, 1, 1, Blocks.STONE)        # a step up of one is climbed, one of two isn't
	way = _way(w, Vector3i(20, 1, 0), Vector3i(20, 2, 1))
	if way.size() != 2: return "doesn't climb one block"
	w.put(20, 2, 1, Blocks.STONE)
	if not _way(w, Vector3i(20, 1, 0), Vector3i(20, 3, 1)).is_empty(): return "climbs a wall"
	return ""

## a farmer's spot in the second row of a field is reached from beside the field
func test_the_way_to_a_field() -> String:
	var w := Land.new()
	for z in range(-3, 4):
		for x in range(8, 15): w.put(x, 0, z, Blocks.FARMLAND)
	var way := _way(w, Vector3i(0, 1, 0), Vector3i(9, 1, 0), 2)
	if way.is_empty(): return "no way to the field"
	if way[-1].x != 7: return "ends at %s, not beside it" % way[-1]
	return "" if _walkable(w, way) else "walks over the crops"

## a place beside water: they won't step up to the edge, and as near as they dare is there
func test_a_place_by_the_water() -> String:
	var w := Land.new()
	for x in range(1, 12): w.put(x, 0, 2, Blocks.WATER)
	var way := _way(w, Vector3i(0, 1, 1), Vector3i(12, 1, 1))
	var wet := way.filter(func(p): return p.z == 1 and p.x > 1 and p.x < 11).size()
	if wet > 0: return "%d steps along the edge of the water" % wet
	var v := Folk.new()
	var r := Rounds.new()
	r.line = [Vector3i(0, 1, 0), Vector3i(1, 1, 0), Vector3i(2, 1, 0), Vector3i(3, 1, 0)]
	r.wait = 0.0
	for i in 60 * 40:
		v.walking = false
		r.step(v, w, 1.0 / 60.0)
		v.hold = 0.35 if v.body.pos.x > 2.6 and r.leg == Rounds.OUT else 0.0      # (the shore: here they stop)
		if v.walking and v.hold <= 0.0: v.body.pos += Vector3(sin(v.target_yaw), 0, cos(v.target_yaw)) * 1.3 / 60.0
		if not v.worked.is_empty(): return ""
	return "never got to the place"

func test_the_way_keeps_to_paths() -> String:
	var w := Land.new()
	for x in range(0, 13): w.put(x, 0, 2, Trails.PATH_BLOCK)
	var way := _way(w, Vector3i(0, 1, 0), Vector3i(12, 1, 0))
	var on := way.filter(func(p): return p.z == 2).size()
	if on < 8: return "only %d of %d steps on the path beside it" % [on, way.size()]
	way = _way(w, Vector3i(0, 1, -9), Vector3i(12, 1, -9))
	if way.any(func(p): return p.z > -7): return "goes far out of its way for a path"
	return ""

func test_there_and_home_again() -> String:
	var w := Land.new()
	for z in range(-3, 4): w.put(6, 1, z, Blocks.STONE)
	for z in range(-3, 4): w.put(6, 2, z, Blocks.STONE)
	var v := Folk.new()
	var r := Rounds.new()
	r.line = _way(w, Vector3i(2, 1, 0), Vector3i(11, 1, 1))
	r.wait = 1.0
	var trod := {}
	var rounds := 0
	var was := Vector3i.ZERO
	for i in 60 * 420:
		if v.work_t > 0.0: v.work_t -= 1.0 / 60.0
		v.walking = false
		var leg := r.leg
		var on := r.step(v, w, 1.0 / 60.0)
		if leg == Rounds.BACK and r.leg == Rounds.REST: rounds += 1
		if on and v.walking: v.body.pos += Vector3(sin(v.target_yaw), 0, cos(v.target_yaw)) * 1.3 / 60.0
		var p := Vector3i(v.body.pos.floor())
		if p != was: trod[p] = trod.get(p, 0) + 1
		was = p
	if rounds < 4 or rounds > 9: return "%d rounds in seven minutes" % rounds
	if v.worked.is_empty() or v.worked[0] != Vector3i(11, 1, 1): return "didn't get there: %s" % [v.worked]
	for p in r.line:
		if trod.get(p, 0) < rounds: return "walked over %s %d times in %d rounds" % [p, trod.get(p, 0), rounds]
	for p in trod:                       # (across a corner a foot comes down beside the line, but no further off)
		if trod[p] > 1 and not r.line.any(func(q): return absi(p.x - q.x) <= 1 and absi(p.z - q.z) <= 1): return "strays to %s" % p
	return ""
