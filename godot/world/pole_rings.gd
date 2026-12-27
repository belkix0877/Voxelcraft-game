class_name PoleRings
extends RefCounted
## The rings of stones at the poles (docs/design/POLES.md): a tall stone and twelve round it. While the sun stays up all
## night the tall one's shadow goes round the twelve, two hours to each; midnight's stands highest. Nothing in the game says so.
##
## One in each STEP blocks along each pole, in worlds with poles (generation 4). Decided from the seed and the place alone
## and drawn into each chunk it reaches, on worker threads, like the other structures (world/structures.gd).

const STEP := 400
const AWAY := 25                  # no farther than this from the pole
const R := 8.0                    # how far out the twelve stand
const FLAT := 10                  # the ground is level this far out
const SLOPE := 4                   # then it goes over into the land, a block a step
const CLEAR := 15                 # and no tree roots nearer than this
const TALL := 9
const MIDNIGHT := 5
const LOW := 3
const TRIES := 24
const HEAD := 16                  # blocks of air over it
const POLE_STEP := int(Globe.HALF)
const POLE := int(Globe.POLE)

var _st: WeakRef                  # (held weakly: the two refer to each other)
var _mutex := Mutex.new()
var _cache := {}                  # Vector2i (which along the pole, which pole) -> {x, z, y, north}

func _init(s: Structures) -> void:
	_st = weakref(s)

## where the twelve stand round the tall one, midnight's first: where its shadow points on midsummer's day
static func stones(north: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var side := 1.0 if north else -1.0
	for i in 12:
		var sun := Seasons.on_sky(Seasons.SUN_LIMIT * side, (i / 12.0 - 0.5) * TAU, Seasons.TILT * side)
		var to := -Vector2(sun.x, sun.z).normalized() * R
		out.append(Vector2i(roundi(to.x), roundi(to.y)))
	return out

## the rings that reach the box [x0, x1) x [z0, z1), m blocks round it
func near(x0: int, z0: int, x1: int, z1: int, m := CLEAR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pole := roundi(float((z0 + z1) / 2 - POLE) / POLE_STEP)
	var pz := POLE + pole * POLE_STEP
	if z1 + m + AWAY < pz or z0 - m - AWAY > pz: return out
	for k in range(roundi(float(x0 - m) / STEP) - 1, roundi(float(x1 + m) / STEP) + 2):
		var r := ring_at(k, pole)
		if r.x + m >= x0 and r.x - m < x1 and r.z + m >= z0 and r.z - m < z1: out.append(r)
	return out

func ring_at(k: int, pole: int) -> Dictionary:
	var key := Vector2i(k, pole)
	_mutex.lock()
	var r: Dictionary = _cache.get(key, {})
	_mutex.unlock()
	if not r.is_empty(): return r
	r = _make(k, pole)
	_mutex.lock()
	if _cache.has(key): r = _cache[key]
	else: _cache[key] = r
	_mutex.unlock()
	return r

## the levellest dry place of those it tries; where all is water, an islet
func _make(k: int, pole: int) -> Dictionary:
	var st: Structures = _st.get_ref()
	var best := {}
	var least := 1 << 20
	for i in TRIES:
		var x := k * STEP + int((st._hf(k, 61 + i, pole, 911) - 0.5) * STEP * 0.7)
		var z := POLE + pole * POLE_STEP + int((st._hf(k, 61 + i, pole, 912) - 0.5) * 2.0 * AWAY)
		var lo := 999
		var hi := 0
		for dz in range(-FLAT, FLAT + 1, 5):
			for dx in range(-FLAT, FLAT + 1, 5):
				var h := st.gen.surface_height(x + dx, z + dz)
				lo = mini(lo, h)
				hi = maxi(hi, h)
		var bad := hi - lo + maxi(0, Structures.SEA + 1 - lo) * 4 + maxi(0, hi - 90) * 4
		if bad >= least or _taken(st, x, z): continue
		least = bad
		best = {"x": x, "z": z, "y": maxi((lo + hi) / 2, Structures.SEA + 1), "north": posmod(pole, 2) == 0}
		if bad <= 1: break
	if best.is_empty():                                     # (24 places, and something stands at each: there is none here)
		best = {"x": k * STEP, "z": 1 << 28, "y": 0, "north": true}
	return best

func _taken(st: Structures, x: int, z: int) -> bool:
	var a := x - CLEAR
	var b := z - CLEAR
	var c := x + CLEAR
	var d := z + CLEAR
	if not st.villages_near(a, b, c, d).is_empty() or not st.barrows.barrows_near(a, b, c, d).is_empty(): return true
	if not st.hollows.hollows_near(a, b, c, d).is_empty(): return true
	var far := CLEAR + Structures.STRUCT_REACH
	for gz in range(floori(float(z - far) / Structures.STRUCT_CELL), floori(float(z + far) / Structures.STRUCT_CELL) + 1):
		for gx in range(floori(float(x - far) / Structures.STRUCT_CELL), floori(float(x + far) / Structures.STRUCT_CELL) + 1):
			var s := st.structure_at(gx, gz)
			if not s.is_empty() and absi(int(s.x) - x) < far and absi(int(s.z) - z) < far: return true
	return false

func build(r: Dictionary, c: Structures.Canvas) -> void:
	var y: int = r.y
	var gen: WorldGen = (_st.get_ref() as Structures).gen
	var m := FLAT + SLOPE
	for z in range(maxi(r.z - m, c.z0), mini(r.z + m + 1, c.z0 + Structures.CS)):
		for x in range(maxi(r.x - m, c.x0), mini(r.x + m + 1, c.x0 + Structures.CS)):
			var off := ceili(Vector2(x - r.x, z - r.z).length() - FLAT - 0.2)
			if off > SLOPE: continue
			var top := y
			if off > 0:
				var h := gen.surface_height(x, z)
				top = clampi(h, y - off, y + off)
				if top == h: continue                    # (the land is as it should be here)
			for up in range(top + 1, y + HEAD + 1): c.put(x, up, z, Structures.AIR)
			c.put(x, top, z, Structures.SNOW_GRASS)
			for down in range(1, 40):
				var id := c.at(x, top - down, z)
				if down > 3 and id > 0 and Blocks.solid[id] == 1: break
				c.put(x, top - down, z, Structures.DIRT if down < 4 else 3)
	_stone(c, r.x, y, r.z, TALL)
	var i := 0
	for s in stones(r.north):
		_stone(c, r.x + s.x, y, r.z + s.y, MIDNIGHT if i == 0 else LOW)
		i += 1

func _stone(c: Structures.Canvas, x: int, y: int, z: int, high: int) -> void:
	c.put(x, y, z, Structures.COBBLE)
	for up in range(1, high + 1): c.put(x, y + up, z, Structures.MOSSY_COBBLE if up == 1 else 3)
