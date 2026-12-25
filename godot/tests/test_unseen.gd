extends RefCounted
## The sounds that aren't you (world/unseen.gd): only deep, in the dark, with nothing hunting you; minutes apart and never on
## a beat; each once before any twice; the cries where the cave is large; your own steps going on after you stop.

const O := Vector3i(8, 30, 8)

var tree: SceneTree
var world: VoxelWorld
var player: Player
var un: Unseen
var steps := []

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(Vector3(8, 70, 8), 50.0)
		var ready := 0
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if world.is_ready_at(dx * 16 + 8, dz * 16 + 8): ready += 1
		if ready == 25: break
		await tree.process_frame
	_fill(Vector3i(-14, -4, -14), Vector3i(14, 14, 14), Blocks.STONE)
	_fill(Vector3i(-9, 0, -9), Vector3i(9, 9, 9), Blocks.AIR)
	player = Player.new()
	player.world = world
	tree.root.add_child(player)
	player.set_physics_process(false)
	player.position = Vector3(O) + Vector3(0.5, 0.0, 0.5)
	player.on_ground = true
	Events.on("sfx", _sfx)
	_new()

func _sfx(_d) -> void: pass

func _new(saved = null) -> void:
	if un != null: un.free()
	un = Unseen.new()
	tree.root.add_child(un)
	un.setup(world, player, saved)
	un._quiet = 100.0
	player.vel = Vector3.ZERO

func _fill(a: Vector3i, b: Vector3i, id: int) -> void:
	var cells: Array[Vector3i] = []
	for y in range(a.y, b.y + 1):
		for z in range(a.z, b.z + 1):
			for x in range(a.x, b.x + 1): cells.append(O + Vector3i(x, y, z))
	world.fill(cells, id)

func _st(size := 0.8, more := {}) -> Dictionary:
	return {"depth": 1.0, "wild": true, "underwater": false, "space": {"size": size, "hard": 1.0, "open": 0.0}}.merged(more, true)

func _total() -> int:
	var n := 0
	for h in un.heard: n += h
	return n

## so many seconds down there; returns when each was heard
func _stay(seconds: float, st: Dictionary) -> Array:
	var at := []
	var n := _total()
	for i in int(seconds * 2.0):
		un.voice.stop()
		un.update(0.5, st)
		if _total() > n:
			n = _total()
			at.append(i * 0.5)
	return at

func test_rare_and_never_on_a_beat() -> String:
	_new()
	var at := _stay(10.0 * 3600.0, _st())
	if at.size() < 60 or at.size() > 130: return "%d in ten hours down there" % at.size()
	var least := INF; var most := 0.0
	for i in range(1, at.size()):
		least = minf(least, at[i] - at[i - 1])
		most = maxf(most, at[i] - at[i - 1])
	return "" if least >= 60.0 and least < 150.0 and most > 600.0 else "they come %.0f to %.0f seconds apart" % [least, most]

func test_only_where_it_belongs() -> String:
	for w in [["in daylight", _st(0.8, {"depth": 0.0})], ["in the Emberdeep", _st(0.8, {"wild": false})], ["under water", _st(0.8, {"underwater": true})],
			["in a cellar of boards", _st(0.8, {"space": {"size": 0.3, "hard": 0.45, "open": 0.0}})]]:
		_new()
		if not _stay(3600.0, w[1]).is_empty(): return "heard %s" % w[0]
	_new()
	var p := O + Vector3i(2, 0, 0)
	world.set_block(p.x, p.y, p.z, Blocks.TORCH)
	var lit := _stay(3600.0, _st())
	world.set_block(p.x, p.y, p.z, Blocks.AIR)
	return "" if lit.is_empty() else "heard beside your torch"

## a blow, a shot or a warning: whatever sounds is gone within a second, and nothing comes for a while
func test_never_near_a_fight() -> String:
	_new()
	un.wait = 0.0
	un.update(0.5, _st())
	if un._armed > 0.0:
		un._armed = 0.0
		un._listen = 0.0
		un.wait = 0.0
		un.update(0.5, _st())
	if not un.voice.playing: return "nothing is heard"
	Events.emit_event("sfx", {"name": "zombie", "tell": true, "pos": player.position})
	for i in 60: un.update(1.0 / 60.0, _st())
	if un.voice.playing: return "it goes on through a fight"
	un.wait = 0.0
	var n := _total()
	for i in 40: un.update(0.5, _st())
	if _total() != n: return "heard twenty seconds after a warning"
	# something that hunts you
	var mm := MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	un.mobs = mm
	var z := mm.spawn("zombie", player.position + Vector3(5, 0, 0))
	un._quiet = 100.0
	z.chasing = true
	var hunted := un.hunted()
	z.chasing = false
	var calm := not un.hunted()
	un.mobs = null
	mm.free()
	if not hunted: return "a zombie that hunts you doesn't count"
	return "" if calm else "a zombie that hasn't seen you counts"

func test_each_once_before_any_twice() -> String:
	_new()
	for cave in [[_st(0.8), 10], [_st(0.2), 10]]:
		_new()
		var large: bool = cave[0].space.size > 0.5
		_fill(Vector3i(-9, 0, -9), Vector3i(9, 9, 9), Blocks.AIR if large else Blocks.STONE)
		if not large: _fill(Vector3i(-1, 0, -1), Vector3i(1, 2, 1), Blocks.AIR)
		for i in 260:
			un.voice.stop()
			un.wait = 0.0
			# half the time you walk, and stop
			_walk_and_stop()
			un.update(0.5, cave[0])
			var most := 0; var least := 1 << 30
			for k in Unseen.KINDS.size():
				if Unseen.KINDS[k][1] != "" and not large:
					if un.heard[k] > 0: return "%s in a crawlspace" % ["a cry" if k < 3 else "a pebble"]
					continue
				most = maxi(most, un.heard[k])
				least = mini(least, un.heard[k])
			if most - least > 1: return "one was heard %d times and another %d, in a %s cave: %s" % [most, least, "large" if large else "small", un.heard]
		if _total() < 100: return "only %d" % _total()
	_fill(Vector3i(-9, 0, -9), Vector3i(9, 9, 9), Blocks.AIR)
	return ""

func _walk_and_stop() -> void:
	player.vel = Vector3(4, 0, 0)
	for k in 7:
		un._t += 0.45
		Events.emit_event("sfx", {"name": "step", "mat": "stone", "vol": 0.55})
	player.vel = Vector3.ZERO

## the two doors take turns, and the recordings are all there
func test_the_doors_take_turns() -> String:
	if Audio.takes.get("unseen", []).size() != 10: return "%d recordings" % Audio.takes.get("unseen", []).size()
	_new()
	var cave := un.look(player.eye_position(), 0.8)
	var got := []
	for i in 4:
		un._play(6, cave)
		got.append(Audio.takes.unseen.find(un.voice.stream))
	if got != [6, 9, 6, 9]: return "the doors: %s" % [got]
	var d := un.voice.position.distance_to(player.eye_position())
	if absf(un.voice.unit_size - d) > 0.1: return "it isn't as loud as it was recorded"
	un.voice.stop()
	return ""

## a long and narrow one: two of the cries, not the third, not the pebble
func test_a_long_narrow_cave() -> String:
	_new()
	_fill(Vector3i(-9, 0, -9), Vector3i(9, 9, 9), Blocks.STONE)
	_fill(Vector3i(0, 0, -14), Vector3i(1, 2, 14), Blocks.AIR)
	player.position = Vector3(O) + Vector3(1.0, 0, -12.5)
	var cave := un.look(player.eye_position(), 0.2)
	var short := un.look(Vector3(O) + Vector3(1.0, 1.6, 0.5), 0.2)
	player.position = Vector3(O) + Vector3(0.5, 0.0, 0.5)
	_fill(Vector3i(-14, 0, -14), Vector3i(14, 9, 14), Blocks.STONE)
	_fill(Vector3i(-9, 0, -9), Vector3i(9, 9, 9), Blocks.AIR)
	if cave.large or not cave.long: return "it isn't taken for long and narrow: %s" % [cave.ways[0]]
	if short.long: return "14 blocks count as long"
	var seen := {}
	for i in 500: seen[un.choose(cave)] = true
	return "" if seen.has(1) and seen.has(2) and not seen.has(0) and not seen.has(7) else "it holds %s" % [seen.keys()]

## you stop, and your steps go on: two or three, at your pace, each softer, behind you. Walk on, and they're gone
func test_your_steps_go_on() -> String:
	_new()
	for p in Audio.players_3d: p.stop()
	var heard := []
	var run := func(walk_on: bool) -> void:
		heard.clear()
		un._quiet = 100.0
		un.wait = 900.0
		un._echo.clear()
		player.vel = Vector3(4, 0, 0)
		for k in 8:
			for i in 27: un.update(1.0 / 60.0, _st())
			Events.emit_event("sfx", {"name": "step", "mat": "stone", "vol": 0.55})
			un._armed = 40.0
		player.vel = Vector3.ZERO
		for i in 180:
			if walk_on and i == 40: player.vel = Vector3(4, 0, 0)
			var was := un._echo.size()
			un.update(1.0 / 60.0, _st())
			if un._echo.size() < was and not (walk_on and i >= 40): heard.append(i / 60.0)
	run.call(false)
	if heard.size() < 2 or heard.size() > 3: return "%d steps after you've stopped: %s" % [heard.size(), heard]
	if absf(heard[0] - 0.45) > 0.05: return "the first comes %.2f seconds after your last, your pace is 0.45" % heard[0]
	if absf(heard[1] - heard[0] - 0.45) > 0.12: return "they don't keep your pace: %s" % [heard]
	var on := Audio.players_3d.filter(func(p): return p.playing or p.stream in Audio.takes.step_stone)
	if on.is_empty(): return "nothing is played"
	var v: AudioStreamPlayer3D = on[0]
	if absf(v.position.distance_to(player.position) - Unseen.BEHIND) > 0.1 or v.position.x > player.position.x: return "they come from %s, you walked east to %s" % [v.position, player.position]
	if v.bus != &"SFX": return "they don't get the cave's echo"
	run.call(true)
	if heard.size() > 1: return "you walk on and they still do: %s" % [heard]
	player.vel = Vector3.ZERO
	# never when it wasn't to be them
	un._armed = 0.0
	un._echo.clear()
	_walk_and_stop()
	un._t += 0.46
	un.update(0.01, {})
	return "" if un._echo.is_empty() else "they go on every time you stop"

func test_the_world_remembers() -> String:
	_new()
	_stay(4000.0, _st())
	var saved: Dictionary = JSON.parse_string(JSON.stringify(un.to_dict()))
	var had := un.heard.duplicate()
	_new(saved)
	if un.heard != had or absf(un.wait - float(saved.wait)) > 0.01: return "loaded with %s, not %s" % [un.heard, had]
	for bad in [3, {"heard": 5, "wait": -4}, {"heard": [1, 2]}, {"heard": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 7]}]:
		_new(bad)
		if un.heard.size() != Unseen.KINDS.size() or un.wait < 0.0: return "a strange record breaks it: %s" % [bad]
	return ""

func test_zz_cleanup() -> String:
	Events.off("sfx", _sfx)
	un.free()
	player.free()
	world.queue_free()
	for p in Audio.players_3d: p.stop()
	await tree.process_frame
	return ""
