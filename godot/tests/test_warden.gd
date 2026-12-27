extends RefCounted
## The Mire Warden's moves (entities/warden.gd), each against the answer the design promises: step back from the swipe;
## stand dry in the Lantern Pulse; sidestep the lunge and hit back three times as hard; three blows free you from the grab;
## jump or dive under the sweep's wave; high ground crumbles under the smash. And: it floats with its head out, breaks
## through walls you build, goes round pillars, and never starts two big moves at once. A stone floor in the air
## with a Tide on it (no walls: with a Tide holding it the water stays put).

const DT := 1.0 / 60.0
const R := 16

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var tide: Tide
var c := Vector3i.ZERO           # the middle cell of the lowest air
var hurts: Array = []
var _saved_info := {}
var _saved_state := 0

func _on_damage(d: Dictionary) -> void:
	hurts.append(d)

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	_saved_state = Game.state
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	if not MobManager.defs().has("warden"):      # until its own entry is in mobs.json
		MobManager.defs()["warden"] = {"w": 1.8, "h": 4.0, "hp": 420, "speed": 2.0, "hostile": true, "dmg": 6, "boss": true, "name": "The Mire Warden", "drops": []}
	world = VoxelWorld.new(4245)
	world.render_distance = 3
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(Vector3(8, 90, 8), 50.0)
		await tree.process_frame
		if _ready_all(): break
	c = Vector3i(8, 101, 8)
	player = Player.new()           # not in the tree: it stands where it's put
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	mm.set_physics_process(false)
	tide = Tide.new()
	tree.root.add_child(tide)
	tide.setup(world, null)
	tide.set_physics_process(false)
	Events.on("player_damage", _on_damage)

func _ready_all() -> bool:
	for dz in range(-1, 3):
		for dx in range(-1, 3):
			if not world.is_ready_at(dx * 16, dz * 16): return false
	return true

func _at(dx: float, dy: float, dz: float) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + dy, c.z + 0.5 + dz)

## a clean floor with `level` layers of water, the Warden at its middle and you at p; every move on hold
func _begin(level: int, p: Vector3) -> Mob:
	mm.clear()
	tide.let_go()
	var clear: Array[Vector3i] = []
	var floor_cells: Array[Vector3i] = []
	for z in range(-R, R + 1):
		for x in range(-R, R + 1):
			floor_cells.append(c + Vector3i(x, -1, z))
			for y in 16: clear.append(c + Vector3i(x, y, z))
	world.fill(clear, Blocks.AIR)
	world.fill(floor_cells, Blocks.STONE)
	tide.hold(c, 14, 9)
	if level > 0:
		tide.rise(level, 0.1)
		for i in 60: tide.tick(DT)
	player.position = p
	player.vel = Vector3.ZERO
	var m := mm.spawn("warden", _at(0, 0, 0))
	m.arena = {"x": c.x, "y0": c.y, "z": c.z, "dir": Vector2i(1, 0)}
	m.tide = tide
	m.big = 0.0
	m.pulse_cd = 99.0
	m.grab_cd = 99.0
	m.sweep_cd = 99.0
	m.lure_cd = 99.0
	m.yaw = atan2(p.x - m.body.pos.x, p.z - m.body.pos.z)
	hurts.clear()
	return m

func _step(seconds: float, until := Callable()) -> bool:
	for i in int(seconds / DT):
		mm.tick(DT)
		tide.tick(DT)
		if until.is_valid() and until.call(): return true
	return not until.is_valid()

## a platform of planks `half` blocks round, its top at height y
func _deck(x: int, z: int, y: int, half: int) -> void:
	for dz in range(-half, half + 1):
		for dx in range(-half, half + 1):
			world.set_block(c.x + x + dx, c.y + y - 1, c.z + z + dz, Blocks.STONE)

func _dealt() -> float:
	var n := 0.0
	for d: Dictionary in hurts: n += float(d.amount)
	return n

func _air() -> float:
	var n := 0.0
	for d: Dictionary in hurts: n += float(d.get("air", 0.0))
	return n

func test_swipe() -> String:
	var told := []
	var hear := func(d: Dictionary) -> void:
		if d.has("tell"): told.append(d.name)
	Events.on("sfx", hear)
	var m := _begin(0, _at(0, 0, 2.4))
	var began := _step(1.0, func() -> bool: return m.mode == "swipe_up")
	Events.off("sfx", hear)
	if not began: return "no swipe at 2.4 blocks (%s)" % m.mode
	if told.size() != 1: return "the swipe gives %d warnings you can hear, not one" % told.size()
	_step(0.7)
	if not hurts.is_empty(): return "hit before the tell was over"
	_step(0.4)
	if absf(_dealt() - 6.0) > 0.01: return "the swipe dealt %.1f" % _dealt()
	m = _begin(0, _at(0, 0, 2.4))
	_step(1.0, func() -> bool: return m.mode == "swipe_up")
	player.position = _at(0, 0, 4.6)
	_step(1.1)
	return "" if hurts.is_empty() else "it hit you after you stepped back"

func test_pulse_spares_the_dry() -> String:
	var m := _begin(3, _at(0, 1, 8))
	m.pulse_cd = 0.0
	if not _step(0.5, func() -> bool: return m.mode == "pulse_up"): return "no pulse with water in the hall (%s)" % m.mode
	_step(1.0)
	if not hurts.is_empty(): return "it burned before the tell was over"
	_step(0.4)
	if absf(_dealt() - 5.0) > 0.01 or absf(_air() - 3.0) > 0.01: return "in the water it cost %.1f health and %.1f air" % [_dealt(), _air()]
	if m.pulse_cd < 8.0: return "the next pulse is %.1f s away in the first tide" % m.pulse_cd
	# in a hole in the floor the rest of you is still in the water
	m = _begin(3, _at(0, -1, 8))
	m.pulse_cd = 0.0
	_step(1.6)
	if hurts.is_empty(): return "a hole in the floor keeps the pulse off"
	# on a deck level with the water
	m = _begin(3, _at(0, 3, 8))
	_deck(0, 8, 3, 1)
	m.pulse_cd = 0.0
	_step(0.5, func() -> bool: return m.mode == "pulse_up")
	_step(1.5)
	if not hurts.is_empty(): return "it burned you on a dry deck"
	m = _begin(0, _at(0, 0, 8))
	m.pulse_cd = 0.0
	_step(1.0)
	return "" if m.mode != "pulse_up" and hurts.is_empty() else "a pulse with no water"

func test_lunge() -> String:
	# you stay: hit, and the deck breaks under you
	var m := _begin(3, _at(0, 4, 4))
	_deck(0, 4, 4, 2)
	if not _step(2.0, func() -> bool: return m.mode == "lunge_up"): return "no lunge at you on a deck 1 above the water (%s)" % m.mode
	if not _step(1.2, func() -> bool: return m.mode == "hang"): return "it never came down"
	if absf(_dealt() - 7.0) > 0.01: return "the lunge dealt %.1f" % _dealt()
	if world.get_block(c.x, c.y + 3, c.z + 4) != Blocks.AIR: return "the deck is still whole"
	# you step aside once its aim is set: safe, and it hangs there within reach, wide open
	m = _begin(3, _at(0, 4, 4))
	_deck(0, 4, 4, 2)
	_step(2.0, func() -> bool: return m.mode == "lunge_up")
	_step(0.6)
	player.position = _at(2.2, 4, 4)
	if not _step(0.8, func() -> bool: return m.mode == "hang"): return "it didn't come down the second time"
	if not hurts.is_empty(): return "it hit you 2 blocks beside the blow"
	_step(1.0)
	var box: AABB = m.body.aabb()
	var eye := player.position + Vector3(0, 1.62, 0)
	var near := eye.clamp(box.position, box.end)
	if near.distance_to(eye) > 3.5: return "it hangs %.1f away, out of a sword's reach" % near.distance_to(eye)
	var hp: float = m.hp
	mm.hit(m, 10.0, player.position, false)
	if absf(hp - m.hp - 30.0) > 0.01: return "hanging, a blow of 10 did %.1f" % (hp - m.hp)
	_step(2.3)
	return "" if m.mode != "hang" else "it hangs for longer than 3 s"

## seeing where it aims leaves a person time to walk out from under it (it was a quarter of a second)
func test_lunge_can_be_walked_out_of() -> String:
	var m := _begin(3, _at(0, 4, 4))
	_deck(0, 4, 4, 4)
	if not _step(2.0, func() -> bool: return m.mode == "lunge_up"): return "no lunge (%s)" % m.mode
	_step(m.LUNGE_AIM + 0.25)
	for i in 90:
		if m.mode == "hang": break
		player.position.x += 4.3 * DT
		_step(DT)
	if m.mode != "hang": return "it never came down (%s)" % m.mode
	return "" if hurts.is_empty() else "a quarter of a second to see it, then walking aside: it hit you all the same"

## its water takes the weight out of a blow; on a dry floor it feels all of it
func test_water_softens_blows() -> String:
	for level: int in [0, 3]:
		var m := _begin(level, _at(0, level + 1, 6))
		_step(0.2)
		var hp: float = m.hp
		mm.hit(m, 10.0, player.position, false)
		var want: float = 10.0 * (m.SOFT if level > 0 else 1.0)
		if absf(hp - m.hp - want) > 0.01: return "with %d layers of water a blow of 10 did %.1f, not %.1f" % [level, hp - m.hp, want]
	return ""

func test_grab() -> String:
	var m := _begin(6, _at(0, 3.5, 2.2))
	m.grab_cd = 0.0
	_step(1.5, func() -> bool: return m.mode == "grab_up")
	if m.mode != "grab_up": return "no grab 2 blocks away in the water (%s)" % m.mode
	if not _step(0.8, func() -> bool: return m.mode == "hold"): return "it didn't hold you"
	var t := 0.0
	while m.mode == "hold" and t < 6.0:
		mm.tick(DT)
		player.position += player.vel * DT
		t += DT
	if absf(t - 4.0) > 0.2: return "it held you for %.1f s" % t
	if absf(_air() - 4.0) > 0.2 or _dealt() > 0.0: return "held, it took %.1f extra air and %.1f health" % [_air(), _dealt()]
	if player.position.y > c.y + 1.5: return "it held you %.1f above the floor" % (player.position.y - c.y)
	# three blows
	m = _begin(6, _at(0, 3.5, 2.2))
	m.grab_cd = 0.0
	_step(3.0, func() -> bool: return m.mode == "hold")
	for i in 3:
		if m.mode != "hold": return "free after %d blows" % i
		mm.hit(m, 1.0, player.position, false)
	_step(0.1)
	if m.mode == "hold": return "three blows didn't free you"
	# out of its reach during the tell
	m = _begin(6, _at(0, 3.5, 2.2))
	m.grab_cd = 0.0
	_step(1.5, func() -> bool: return m.mode == "grab_up")
	player.position = _at(0, 3.5, 6)
	_step(0.8)
	return "" if m.mode != "hold" else "it grabbed you from 6 blocks away"

func _wave_hits(level: int, y: float, deck := 0) -> int:
	var m := _begin(level, _at(0, y, 9))
	if deck > 0: _deck(0, 9, deck, 1)
	m.sweep_cd = 0.0
	if not _step(0.5, func() -> bool: return m.mode == "sweep_up"): return -1
	_step(3.5)
	return hurts.size()

func test_sweep() -> String:
	var n := _wave_hits(3, 2.0)
	if n != 1: return "swimming at the surface: hit %d times" % n
	n = _wave_hits(3, 3.0, 3)
	if n != 1: return "standing on a deck level with the water: hit %d times" % n
	n = _wave_hits(3, 4.0, 3)
	if n != 0: return "a jump didn't clear it (%d)" % n
	n = _wave_hits(6, 1.0)
	return "" if n == 0 else "diving under it didn't help (%d)" % n

func test_smash_brings_down_a_tower() -> String:
	var m := _begin(0, _at(0, 6, 4))
	for y in 6: world.set_block(c.x, c.y + y, c.z + 4, Blocks.STONE)
	if not _step(3.0, func() -> bool: return m.mode == "smash_up"): return "it ignores you on a tower of 6 (%s)" % m.mode
	_step(1.2)
	var left := 0
	for y in 6:
		if world.get_block(c.x, c.y + y, c.z + 4) != Blocks.AIR: left += 1
	if left != 3: return "%d of 6 blocks left" % left
	# never the hall's own floor
	for x in range(-2, 3):
		if world.get_block(c.x + x, c.y - 1, c.z + 4) == Blocks.AIR: return "it broke the floor"
	return ""

func test_floats_and_comes_for_you() -> String:
	var m := _begin(9, _at(0, 8, 11))
	_step(4.0)
	var out: float = m.body.pos.y + m.body.height - tide.surface()
	if out < 0.8 or out > 1.8: return "%.1f of it is over the water" % out
	if absf(m.body.pos.z - player.position.z) > 3.0: return "it swam to within %.1f only" % absf(m.body.pos.z - player.position.z)
	if m.swim < 0.99: return "it doesn't know it's swimming"
	# a wall you built across its way
	m = _begin(0, _at(0, 0, 9))
	for x in range(-R, R + 1):
		for y in 5: world.set_block(c.x + x, c.y + y, c.z + 4, Blocks.STONE)
	if not _step(14.0, func() -> bool: return m.body.pos.z > c.z + 6): return "your wall stopped it for 14 s"
	# something it can't break and doesn't know about between you
	m = _begin(0, _at(0, 0, 9))
	m.arena = {"y0": c.y}
	var pillar: Array[Vector3i] = []
	for x in range(-1, 2):
		for z in range(3, 6):
			for y in 8: pillar.append(c + Vector3i(x, y, z))
	world.fill(pillar, Blocks.BARROW_SEAL)
	return "" if _step(9.0, func() -> bool: return m.body.pos.z > c.z + 5.5) else "a pillar stopped it for 9 s"

## one block built into it while it rises, sinks or stands: it stays in its hall and bursts out of the block
func test_a_block_in_its_body() -> String:
	for level in [0, 3, 6]:
		for dy in 4:
			for wait in [0.05, 0.3, 1.5]:
				var m := _begin(level, _at(0, level + 1, 11))
				m.big = 99.0
				_step(wait)
				var from: Vector3 = m.body.pos
				var q := Vector3i(floori(from.x), floori(from.y) + dy, floori(from.z))
				world.set_block(q.x, q.y, q.z, Blocks.COBBLE)
				var low := [INF]
				_step(1.0, func() -> bool:
					low[0] = minf(low[0], m.body.pos.y - c.y)
					return false)
				if low[0] < -0.1: return "level %d, block %d up after %.2f s: thrown %.1f under the floor" % [level, dy, wait, -low[0]]
				if world.get_block(q.x, q.y, q.z) == Blocks.COBBLE and m.body.blocked_at(m.body.pos): return "still stuck in the block"
	return ""

## the lights it lets out: three, only in deep water, slow enough to swim from; one blow each, or they burst on you
func test_lures() -> String:
	var lures := func() -> Array: return mm.mobs.filter(func(x) -> bool: return x.type == "lure" and x.alive())
	var m := _begin(3, _at(0, 0, 9))
	m.lure_cd = 0.0
	_step(3.0)
	if not lures.call().is_empty(): return "lures at the first tide"
	m = _begin(6, _at(0, 4, 10))
	m.lure_cd = 0.0
	if not _step(3.0, func() -> bool: return m.mode == "lure_up"): return "it never let them out (%s)" % m.mode
	if not _step(1.5, func() -> bool: return lures.call().size() == 3): return "%d lures" % lures.call().size()
	hurts.clear()
	var first: Mob = lures.call()[0]
	if not mm.hit(first, 1.0, player.position, false): return "a bare hand didn't put one out"
	mm.remove(m)
	if not _step(12.0, func() -> bool: return lures.call().is_empty()): return "%d still about after 12 s" % lures.call().size()
	if hurts.size() != 2 or not is_equal_approx(_dealt(), 4.0) or not is_equal_approx(_air(), 4.0): return "two bursts: %s" % [hurts]
	return ""

## a pillar right between it and you, from wherever you hide behind it, wet or dry
func test_goes_round_pillars() -> String:
	var m := _begin(0, _at(0, 0, 6))
	m.arena = {"x": c.x, "z": c.z, "y0": c.y}
	var stone: Array[Vector3i] = []
	for k in 8:
		var pl := Hollows.pillar(m.arena, k)
		for x in range(-1, 2):
			for z in range(-1, 2):
				for y in 8: stone.append(Vector3i(pl.x + x, c.y + y, pl.y + z))
	world.fill(stone, Blocks.BARROW_SEAL)
	var err := ""
	for k in 8:
		for turn in [-0.12, 0.0, 0.12]:
			var a := TAU * k / 8.0 + PI / 8.0
			m.body.pos = _at(0, 0, 0)
			player.position = _at(cos(a + turn) * 13.0, 0, sin(a + turn) * 13.0)
			if err == "" and not _step(12.0, func() -> bool: return Vector2(m.body.pos.x - player.position.x, m.body.pos.z - player.position.z).length() < 3.2):
				err = "pillar %d (%.2f): 12 s and still %.1f away" % [k, turn, Vector2(m.body.pos.x - player.position.x, m.body.pos.z - player.position.z).length()]
	world.fill(stone, Blocks.AIR)
	return err

## a niche dug in the wall just over the full flood: Mike's bot sat in one for a minute unharmed
func test_no_safe_niche() -> String:
	var m := _begin(9, _at(0, 10, 0))
	var wall: Array[Vector3i] = []
	for z in range(-17, 18):
		for x in range(-17, 18):
			var d2 := x * x + z * z
			if d2 > 14 * 14 and d2 <= 17 * 17:
				for y in 16: wall.append(c + Vector3i(x, y, z))
	world.fill(wall, Blocks.BARROW_SEAL)
	for deep in [1, 2]:
		var niche: Array[Vector3i] = []
		for k in deep:
			for y in 2: niche.append(c + Vector3i(0, 10 + y, 15 + k))
		world.fill(niche, Blocks.AIR)
		player.position = _at(0, 10, 14.0 + deep)
		m.pulse_cd = 5.0
		m.sweep_cd = 6.0
		hurts.clear()
		if not _step(20.0, func() -> bool: return not hurts.is_empty()): return "20 s in a niche %d deep and nothing came (%s, %.1f away, big %.1f)" % [deep, m.mode, Vector2(m.body.pos.x - player.position.x, m.body.pos.z - player.position.z).length(), m.big]
	world.fill(wall, Blocks.AIR)
	return ""

func test_slam_first_and_one_at_a_time() -> String:
	var m := _begin(3, _at(0, 1, 2.5))
	m.pulse_cd = 0.0
	m.grab_cd = 0.0
	m.sweep_cd = 0.0
	m.slam()
	mm.tick(DT)
	if m.mode != "slam": return "the slam waited for %s" % m.mode
	# a minute of everything: count what starts, and how close together
	var last := "slam"
	var t := 0.0
	var ended := -1.0
	var seen := {}
	while t < 60.0:
		mm.tick(DT)
		tide.tick(DT)
		t += DT
		if m.mode == last: continue
		if m.mode == "walk": ended = t
		elif m.mode.ends_with("_up"):
			seen[m.mode] = int(seen.get(m.mode, 0)) + 1
			if last != "walk": return "%s started straight out of %s" % [m.mode, last]
			if t - ended < 0.7: return "%s came %.2f s after the last move" % [m.mode, t - ended]
		last = m.mode
	if not (seen.has("pulse_up") and seen.has("grab_up")): return "in a minute it only did %s" % [seen]
	return ""

func test_zz_cleanup() -> String:
	Events.off("player_damage", _on_damage)
	tide.queue_free()
	mm.queue_free()
	player.free()
	world.shutdown()
	world.queue_free()
	Game.world_info = _saved_info
	Game.state = _saved_state
	return ""
