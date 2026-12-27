extends RefCounted
## prints in the snow (world/snow_prints.gd)

var _s: Seasons
var _w: VoxelWorld
var _p: Player
var _mm: MobManager
var _sp: SnowPrints

## flat land, five chunks wide, in the depth of winter
func _setup(day := 46) -> void:
	_w = VoxelWorld.new(4242, 4)
	(Engine.get_main_loop() as SceneTree).root.add_child(_w)
	for cz in range(-2, 3):
		for cx in range(-2, 3):
			var c := Chunk.new(cx, cz)
			for i in Blocks.AREA * 64: c.blocks[i] = Blocks.STONE if i < Blocks.AREA * 63 else Blocks.GRASS
			c.finish_generation()
			c.stage = Chunk.Stage.READY
			_w.chunks[Vector2i(cx, cz)] = c
	_s = Seasons.new(_w, {})
	_s.today = float(day) + 0.5
	_s.settle()
	_p = Player.new()
	_w.add_child(_p)
	_p.set_physics_process(false); _p.set_process(false)
	_p.world = _w
	_p.position = Vector3(8.5, 64.0, 8.5)
	_mm = MobManager.new()
	_mm.setup(_w, _p)
	_mm.spawning = false
	_w.add_child(_mm)
	_mm.set_physics_process(false); _mm.set_process(false)
	_sp = SnowPrints.new()
	_w.add_child(_sp)
	_sp.setup(_w, _p)
	_sp.mobs = _mm
	_sp.rnd.seed = 7

func _done(err: String) -> String:
	_mm.clear()
	_w.free()
	_s.world = null
	_s.stop()
	return err

func _go(m: Mob, blocks: float) -> void:
	m.body.on_ground = true
	for i in int(blocks / 0.1):
		m.body.pos.x += 0.1
		_sp.update(SnowPrints.LOOK)

## every foot is a picture of 8 by 8 dots, and whoever roams the open land leaves prints
func test_everyone_has_feet() -> String:
	for f in SnowPrints.FEET:
		if SnowPrints.FEET[f].size() != 8: return "%s has %d rows" % [f, SnowPrints.FEET[f].size()]
		for r in SnowPrints.FEET[f]: if r.length() != 8: return "%s: a row of %d" % [f, r.length()]
	for t in SnowPrints.WALKS: if not SnowPrints.FEET.has(SnowPrints.WALKS[t][0]): return t + " has no foot"
	for g in Spawner.new().rules.get("groups", []):
		if not Array(g.get("dims", ["over"])).has("over"): continue
		for k in g.types: if not SnowPrints.WALKS.has(k[0]): return "%s leaves no prints" % k[0]
	return ""

func test_prints_lie_only_in_snow() -> String:
	_setup()
	var m := _mm.spawn("cow", Vector3(2.5, 64.0, 4.5))
	_go(m, 6.0)
	var n := _sp.count()
	if n < 7 or n > 12: return _done("a cow left %d prints in 6 blocks" % n)
	for i in Blocks.CS: for z in Blocks.CS: _w.chunks[Vector2i(0, 0)].blocks[i + z * 16 + 63 * Blocks.AREA] = Blocks.ICE
	_go(m, 4.0)
	if _sp.count() > n: return _done("prints on ice")
	_sp.clear()
	_s.today = 16.5; _s.settle()
	m.body.pos = Vector3(18.5, 64.0, 4.5)
	_go(m, 6.0)
	return _done("prints in summer" if _sp.count() > 0 else "")

## digging takes them, a fall of snow fills them, a thaw melts them
func test_prints_go() -> String:
	_setup()
	var m := _mm.spawn("zombie", Vector3(2.5, 64.0, 4.5))
	_go(m, 8.0)
	var n := _sp.count()
	var cell := Vector3i(_sp._spots[2][0].floor())
	_w.set_block(cell.x, cell.y - 1, cell.z, Blocks.AIR)
	if _sp.count() >= n: return _done("a print hangs over a hole")
	n = _sp.count()
	var at := m.body.pos
	for i in 60: _sp.asleep(1.0, 0.0)
	for i in 200: _sp.update(SnowPrints.LOOK)
	if _sp.count() != n: return _done("%d prints of %d are left after a dry minute" % [_sp.count(), n])
	for i in 80: _sp.asleep(1.0, 1.0)
	for i in 400: _sp.update(SnowPrints.LOOK)
	if _sp.count() > 0: return _done("%d prints are left after a snowfall" % _sp.count())
	_go(m, 5.0)
	if _sp.count() == 0: return _done("no prints in fresh snow")
	_s.today = 70.5; _s.settle()
	for i in 400: _sp.update(SnowPrints.LOOK)
	return _done("prints are left when the snow is gone" if _sp.count() > 0 else "")

## in the morning the tracks go round the house and end where somebody stands
func test_the_night_leaves_tracks() -> String:
	_setup()
	var z := _mm.spawn("zombie", Vector3(24.5, 64.0, 20.5))
	var cow := _mm.spawn("cow", Vector3(-20.5, 64.0, -10.5))
	# a ledge two blocks high, too long to see a way round it, with one step up to the house
	for x in range(-32, 48):
		for zz in range(14, 18):
			for h in 2: if not (x in [-10, -9] and h == 1 and zz == 14): _w.chunks[Vector2i(x >> 4, zz >> 4)].blocks[(x & 15) + (zz & 15) * 16 + (64 + h) * Blocks.AREA] = Blocks.STONE
	for c in _w.chunks.values(): c.finish_generation(); c.stage = Chunk.Stage.READY
	for x in [-10, -9]:
		_w.chunks[Vector2i(-1, 1)].blocks[(x & 15) + 2 * 16 + 64 * Blocks.AREA] = Blocks.STONE
	_w.chunks[Vector2i(-1, 1)].finish_generation(); _w.chunks[Vector2i(-1, 1)].stage = Chunk.Stage.READY
	z.body.on_ground = true; cow.body.on_ground = true
	for i in 200: _sp.asleep(1.0, 0.0)
	var t0 := Time.get_ticks_usec()
	_sp.morning()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var near := 0; var sides := {}; var at_z := INF; var at_cow := INF
	for s in _sp._spots:
		if s == null: continue
		var d := Vector2(s[0].x - 8.5, s[0].z - 8.5)
		if d.length() < 11.0: near += 1; sides[int((d.angle() + PI) / (TAU / 4.01))] = true
		at_z = minf(at_z, s[0].distance_to(z.body.pos)); at_cow = minf(at_cow, s[0].distance_to(cow.body.pos))
		if absf(s[0].y - 64.0) > 2.01 or _w.is_solid(floori(s[0].x), floori(s[0].y), floori(s[0].z)): return _done("a print at height %.2f" % s[0].y)
	if near < 15 or sides.size() < 3: return _done("%d prints about the house, on %d sides" % [near, sides.size()])
	if at_z > 1.0 or at_cow > 1.0: return _done("the tracks end %.1f and %.1f blocks from who made them" % [at_z, at_cow])
	if ms > 1000.0: return _done("it took %.0f ms" % ms)
	return _done("")

## there are never more than there is room for, and the oldest go first
func test_the_oldest_go_first() -> String:
	_setup()
	for i in _sp._most + 50:
		_sp.lay("you", Vector3(-20.0 + fmod(i * 0.37, 50.0), 64.0, -20.0 + fmod(i * 0.013, 50.0)), Vector3.RIGHT, i % 2 == 0, 1.0, float(i))
	if _sp.count() > _sp._most: return _done("%d prints" % _sp.count())
	var least := INF
	for s in _sp._spots: if s != null: least = minf(least, s[1])
	return _done("the oldest is still there" if least < 20.0 else "")
