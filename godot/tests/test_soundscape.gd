extends RefCounted
## The space around you (world/soundscape.gd) and the echo made from it (audio.gd): what a tunnel, a cavern, a wooden
## house, a wood and open land read as, what the rain lands on and drums on, how it sounds inside and out, walls
## between you and a sound, thunder near and far, doors and roofs, land that isn't loaded, the cost, and the echo's shape.
## Rooms are cut into a solid block of stone high above a real world's ground.

const O := Vector3i(8, 90, 8)

var tree: SceneTree
var world: VoxelWorld
var scape: Soundscape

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
	scape = Soundscape.new()
	scape.setup(world, null)
	tree.root.add_child(scape)

## a box of blocks from a to b (offsets from O)
func _fill(a: Vector3i, b: Vector3i, id: int) -> void:
	var cells: Array[Vector3i] = []
	for y in range(a.y, b.y + 1):
		for z in range(a.z, b.z + 1):
			for x in range(a.x, b.x + 1):
				cells.append(O + Vector3i(x, y, z))
	world.fill(cells, id)

func _clear() -> void:
	_fill(Vector3i(-22, -14, -22), Vector3i(22, 24, 22), Blocks.AIR)

## a room: walls one block thick of `id` around the air from a to b
func _room(a: Vector3i, b: Vector3i, id: int) -> void:
	_clear()
	_fill(a - Vector3i.ONE, b + Vector3i.ONE, id)
	_fill(a, b, Blocks.AIR)

func _feel() -> Dictionary:
	scape._at = Vector3.INF
	scape.step(Vector3(O) + Vector3(0.5, 1.6, 0.5), 0.016)
	return scape.space()

func _tunnel() -> Dictionary:
	_room(Vector3i(-20, 0, 0), Vector3i(20, 1, 0), Blocks.STONE)
	return _feel()

func _cavern() -> Dictionary:
	_room(Vector3i(-20, -8, -20), Vector3i(20, 14, 20), Blocks.STONE)
	return _feel()

func _house() -> Dictionary:
	_room(Vector3i(-3, 0, -2), Vector3i(3, 2, 2), Blocks.PLANKS)
	return _feel()

func _plain() -> Dictionary:
	_clear()
	_fill(Vector3i(-22, -1, -22), Vector3i(22, -1, 22), Blocks.GRASS)
	return _feel()

func test_each_space_reads_as_what_it_is() -> String:
	var tunnel := _tunnel()
	var cavern := _cavern()
	var house := _house()
	var plain := _plain()
	var all := "tunnel %s, cavern %s, house %s, plain %s" % [tunnel, cavern, house, plain]
	if OS.get_environment("TEST_VERBOSE") != "": print(all)
	for s in [tunnel, cavern, house]:
		if s.open > 0.0: return "a sealed room is open: " + all
	if plain.open < 0.85: return "open land isn't open: " + all
	if not (tunnel.size < house.size and house.size < cavern.size): return "sizes out of order: " + all
	if tunnel.size > 0.3 or cavern.size < 0.75: return "sizes too close together: " + all
	if tunnel.hard < 0.95 or house.hard > 0.6: return "stone and wood give back the same: " + all
	return ""

func test_a_door_lets_the_outside_in() -> String:
	var shut := _house()
	var at := O + Vector3i(4, 0, 0)
	for dy in 2: world.set_block(at.x, at.y + dy, at.z, Blocks.DOOR, 3 | (Blocks.DOOR_TOP if dy == 1 else 0))
	var closed := _feel()
	if closed.open > 0.0: return "a shut door is a hole: %s" % closed
	_fill(Vector3i(4, 0, -2), Vector3i(4, 1, 2), Blocks.DOOR)
	for z in range(-2, 3):
		for dy in 2: world.set_meta_at(at.x, at.y + dy, O.z + z, 3 | Blocks.DOOR_OPEN)
	var opened := _feel()
	if opened.open <= shut.open: return "open doors let nothing in: %s" % opened
	if opened.open > 0.4: return "open doors took the whole wall down: %s" % opened
	return ""

func test_a_wood_is_not_a_room() -> String:
	_plain()
	_fill(Vector3i(-15, 4, -15), Vector3i(15, 6, 15), Blocks.LEAVES)
	var s := _feel()
	return "" if s.open > 0.85 else "leaves overhead read as a roof: %s" % s

func test_glass_and_slabs_are_a_roof() -> String:
	for id in [Blocks.GLASS, Structures.PLANK_SLAB]:
		_house()
		_fill(Vector3i(-3, 3, -2), Vector3i(3, 3, 2), id)
		var s := _feel()
		if s.open > 0.0: return "%s lets the sky in: %s" % [Blocks.names[id], s]
	return ""

func test_land_that_isnt_loaded_is_left_alone() -> String:
	var before := world.chunks.size()
	scape._at = Vector3.INF
	var was := scape.space()
	scape.step(Vector3(5000.5, 70.0, 5000.5), 0.016)
	if scape.space() != was: return "it felt around in land that isn't there"
	# at the edge of what's loaded: feelers cross into nothing, and that's open, not a wall
	scape.step(Vector3(8.5, 125.0, 8.5), 0.016)
	if scape.space().open < 0.99: return "the edge of the loaded land is a wall: %s" % scape.space()
	if world.chunks.size() != before: return "it asked for land to be loaded"
	return ""

## one or two feelers a frame, a full turn in half a second, and a jump (a portal) is felt at once
func test_the_work_is_spread_out() -> String:
	_house()
	_feel()
	var eye := Vector3(O) + Vector3(0.5, 1.6, 0.5)
	for fps in [30, 60, 144]:
		var turned := 0
		for i in fps / 2:
			var from := scape._next
			scape.step(eye, 1.0 / fps)
			var n := posmod(scape._next - from, Soundscape.FEELERS)
			if n > 3: return "%d feelers in one frame at %d FPS" % [n, fps]
			turned += n
		if absi(turned - Soundscape.FEELERS) > 1: return "%d feelers in half a second at %d FPS" % [turned, fps]
	scape.step(eye, 3.0)
	_clear()
	scape.step(eye + Vector3(0, 12, 0), 0.016)
	return "" if scape.space().open > 0.9 else "a jump kept the old room: %s" % scape.space()

func test_it_costs_next_to_nothing() -> String:
	_cavern()      # the longest feelers
	var eye := Vector3(O) + Vector3(0.5, 1.6, 0.5)
	var best := INF
	for k in 5:
		var t := Time.get_ticks_usec()
		for i in 60: scape.step(eye, 1.0 / 60.0)
		best = minf(best, (Time.get_ticks_usec() - t) / 60.0)
	if OS.get_environment("TEST_VERBOSE") != "": print("%.1f us a frame" % best)
	return "" if best < 100.0 else "%.0f microseconds a frame" % best

func test_the_echo_fits() -> String:
	var e := {}
	for pair in [["tunnel", _tunnel()], ["cavern", _cavern()], ["house", _house()], ["plain", _plain()]]:
		e[pair[0]] = Audio.echo_for(pair[1])
	if OS.get_environment("TEST_VERBOSE") != "": print(e)
	if e.plain.wet > 0.04: return "open land rings: %s" % e.plain
	if e.cavern.room_size < e.tunnel.room_size + 0.4 or e.cavern.predelay_feedback < e.tunnel.predelay_feedback + 0.2: return "a cavern should ring far longer than a tunnel"
	if e.house.damping < e.tunnel.damping + 0.2 or e.house.wet > e.tunnel.wet * 0.5: return "a wooden house should be warmer and closer than a tunnel"
	for k in e:
		for key in e[k]:
			if Audio._reverb.get(key) == null: return "the reverb has no %s" % key
			if e[k][key] < 0.0 or e[k][key] > 1.0: return "%s %s is %.2f" % [k, key, e[k][key]]
	return ""

func _rain_in(space: Dictionary, rain := 1.0, snow := false) -> Dictionary:
	return Audio.rain_mix(rain, snow, space)

static func _bed(m: Dictionary) -> float:
	var p := 0.0
	for n in Audio.OPEN_RAIN:
		p += pow(float(m.get(n, 0.0)), 2.0)
	return sqrt(p)

## what's left of the highs behind these walls (each shelf's gain counts, 1 = all of it)
static func _highs(space: Dictionary) -> float:
	var g := 1.0
	for t in Audio.wall_tone(space): g *= t[1]
	return g

func test_rain_drums_on_the_roof_and_is_crisp_outside() -> String:
	var plain_space := _plain()
	var house_space := _house()
	var plain := _rain_in(plain_space)
	var house := _rain_in(house_space)
	_room(Vector3i(-3, 0, -2), Vector3i(3, 2, 2), Blocks.STONE)
	var hut_space := _feel()
	var hut := _rain_in(hut_space)
	if absf(_bed(plain) - Audio.RAIN) > 0.001: return "the open air is at %.3f, not %.3f" % [_bed(plain), Audio.RAIN]
	if _highs(plain_space) < 0.98 or plain.rain_roof_wood + plain.rain_roof_stone > 0.0: return "outside isn't crisp: %s" % plain
	# what the player chose by ear: only the roof, wood 4 dB under the open rain, stone 7, and no other rain with it
	if _bed(house) + _bed(hut) > 0.0001: return "open rain in a shut house: %.3f" % _bed(house)
	var wood := linear_to_db(house.rain_roof_wood / Audio.RAIN)
	var stone := linear_to_db(hut.rain_roof_stone / Audio.RAIN)
	if absf(wood + 4.0) > 0.3 or house.rain_roof_stone > 0.0: return "a wooden roof is at %.1f dB: %s" % [wood, house]
	if absf(stone + 7.0) > 0.3 or hut.rain_roof_wood > 0.0: return "a stone roof is at %.1f dB: %s" % [stone, hut]
	for loop in ["rain_roof_wood", "rain_roof_stone"]:      # they already hold what a roof lets through
		if Audio._amb[loop].bus != &"Ambient": return "%s is muffled a second time" % loop
	# wind and thunder come through the walls dull, but never like under water: some of the highs always get through
	for s in [house_space, hut_space]:
		if _highs(s) > 0.4 or _highs(s) < 0.05: return "the highs through the walls are at %.2f" % _highs(s)
	if Audio.wall_tone(hut_space)[0][0] > Audio.wall_tone(house_space)[0][0] * 0.8: return "stone isn't duller than wood"
	return ""

func test_an_attic_softens_it_and_a_cave_is_silent() -> String:
	var one := _rain_in(_house())
	_fill(Vector3i(-4, 6, -3), Vector3i(4, 6, 3), Blocks.PLANKS)
	var two := _rain_in(_feel())
	if two.rain_roof_wood > one.rain_roof_wood * 0.7: return "an upper floor changes nothing"
	_cavern()
	_fill(Vector3i(-3, 15, -3), Vector3i(3, 15 + Soundscape.THICK, 3), Blocks.STONE)
	var deep := _rain_in(_feel())
	if _bed(deep) + deep.rain_roof_stone > 0.0001: return "rain deep underground: %s" % deep
	_clear()
	return ""

func test_an_open_door_lets_the_rain_in() -> String:
	var was := _house()
	var shut := _rain_in(was)
	_fill(Vector3i(4, 0, 0), Vector3i(4, 1, 0), Blocks.AIR)
	var now := _feel()
	var some := _rain_in(now)
	if _bed(some) < Audio.RAIN * 0.15 or some.rain_roof_wood < shut.rain_roof_wood * 0.7 or _highs(now) < _highs(was) * 1.2: return "a doorway changes nothing: loudness %.3f to %.3f, highs %.2f to %.2f" % [_bed(shut), _bed(some), _highs(was), _highs(now)]
	if _highs(now) > 0.7 or _bed(some) > Audio.RAIN * 0.6: return "one doorway and the wall is gone: %.2f, %.3f" % [_highs(now), _bed(some)]
	return ""

func test_rain_sounds_like_what_it_lands_on() -> String:
	for want in [["leaves", Blocks.LEAVES], ["stone", Blocks.STONE], ["water", Blocks.WATER]]:
		_plain()
		var y := 4 if want[0] == "leaves" else -1
		_fill(Vector3i(-12, y, -12), Vector3i(12, y, 12), want[1])
		var s := _feel()
		var m := _rain_in(s)
		if s[want[0]] < 0.9: return "rain on %s isn't seen: %s" % [want[0], s]
		if absf(_bed(m) - _bed(_rain_in({}))) > 0.02: return "%s changes how loud it rains" % want[0]
		for other in ["leaves", "stone", "water"]:
			if (m["rain_" + other] > 0.03) != (other == want[0]): return "on %s: %s" % [want[0], m]
	_clear()
	return ""

func test_snow_falls_in_silence() -> String:
	return "" if _bed(_rain_in(_plain(), 1.0, true)) == 0.0 else "snow sounds like rain"

func test_under_water_is_not_a_tunnel() -> String:
	_clear()
	_fill(Vector3i(-12, -1, -12), Vector3i(12, 6, 12), Blocks.WATER)
	var s := _feel()
	_clear()
	if s.open < 0.5: return "water around you reads as walls: %s" % s
	return "" if s.roof_wood + s.roof_stone == 0.0 else "the lake is a roof: %s" % s

class Ears extends Player:
	var at := Vector3.ZERO
	func eye_position() -> Vector3: return at

func _ears(at: Vector3) -> Ears:
	var e := Ears.new()
	e.at = at
	scape.player = e
	return e

func test_walls_are_counted() -> String:
	_plain()
	var eye := Vector3(O) + Vector3(0.5, 1.6, 0.5)
	var ears := _ears(eye)
	var there := Vector3(O) + Vector3(8.5, 0.9, 0.5)
	var r := ""
	if scape.walls_to(there) != 0: r = "a wall on open ground"
	_fill(Vector3i(4, 0, -4), Vector3i(4, 0, 4), Blocks.STONE)
	if r == "" and scape.walls_to(there) != 0: r = "one block high hides what's behind it"
	_fill(Vector3i(4, 0, -4), Vector3i(4, 3, 4), Blocks.STONE)
	if r == "" and scape.walls_to(there) != 1: r = "one wall counts as %d" % scape.walls_to(there)
	_fill(Vector3i(3, 0, -4), Vector3i(7, 3, 4), Blocks.STONE)
	if r == "" and scape.walls_to(there) != Soundscape.WALL_MOST: r = "five blocks count as %d" % scape.walls_to(there)
	_fill(Vector3i(3, 0, -4), Vector3i(7, 3, 4), Blocks.LEAVES)
	if r == "" and scape.walls_to(there) != 0: r = "leaves are a wall"
	if r == "" and scape.walls_to(eye) != 0: r = "a sound in your own ears is behind a wall"
	if r == "":
		_fill(Vector3i(3, 0, -4), Vector3i(7, 3, 4), Blocks.STONE)
		var best := INF
		for k in 5:
			var t := Time.get_ticks_usec()
			for i in 50: scape.walls_to(there)
			best = minf(best, (Time.get_ticks_usec() - t) / 50.0)
		if best > 200.0: r = "looking for a wall takes %.0f microseconds" % best
	scape.player = null
	ears.free()
	_clear()
	return r

func test_what_hunts_you_is_dull_behind_a_wall() -> String:
	var asked := [0]
	Audio._amb_seen = 0.0
	Audio._amb_state = {"walls_to": func(_at: Vector3) -> int: asked[0] += 1; return 2}
	Audio._hush_until = 0
	for p in Audio.players_3d + Audio.step_players + Audio.tell_players: p.stop()
	var at := Vector3(3, 0, 0)
	var r := ""
	Audio.play("roar", {"pos": at, "tell": true})
	if Audio.tell_players[0].bus != &"Behind": r = "a warning through a wall is on %s" % Audio.tell_players[0].bus
	Audio._hush_until = 0
	Audio.play("step", {"mat": "stone", "pos": at, "foot": "foe"})
	if r == "" and not Audio.step_players.any(func(p): return p.playing and p.bus == &"Behind"): r = "a hunter's steps come clear through the wall"
	asked[0] = 0
	Audio.play("step", {"mat": "stone", "pos": at, "foot": "calm"})
	Audio.play("pop", {"pos": at})
	if r == "" and asked[0] != 0: r = "walls are looked for behind every little sound"
	Audio._amb_seen = 5.0      # the world is gone: nothing to ask
	Audio.play("roar", {"pos": at, "tell": true})
	if r == "" and asked[0] != 0: r = "it asks a world that's gone"
	Audio._amb_seen = 0.0
	Audio._amb_state = {}
	Audio._hush_until = 0
	for p in Audio.tell_players: p.stop()
	Audio.play("roar", {"pos": at, "tell": true})
	if r == "" and not Audio.tell_players.any(func(p): return p.playing and p.bus == &"SFX"): r = "a voice stays dull once it was behind a wall"
	for p in Audio.players_3d + Audio.step_players + Audio.tell_players: p.stop()
	Audio._hush_until = 0
	return r

func test_thunder_near_and_far() -> String:
	Audio._amb_state = {}
	Audio._tore = false
	var over := Audio._thunder({"vol": 0.6, "far": 0.0})
	var again := Audio._thunder({"vol": 0.6, "far": 0.0})
	var third := Audio._thunder({"vol": 0.6, "far": 0.0})
	if over.rec != "thunder_near" or again.rec != "thunder" or third.rec != "thunder_near": return "overhead: %s, %s, %s" % [over.rec, again.rec, third.rec]
	if not Audio.takes.has("thunder_near") or absf(over.vol - 0.42) > 0.001: return "thunder overhead plays at %.2f" % over.vol
	var near := Audio._thunder({"vol": 0.6, "far": 0.3})
	var far := Audio._thunder({"vol": 0.6, "far": 1.0})
	Audio._amb_state = {"space": {"open": 0.0, "through": 1.0}}
	var inside := Audio._thunder({"vol": 0.6, "far": 0.3})
	Audio._amb_state = {"space": {"open": 0.0, "through": 0.0}}
	var deep := Audio._thunder({"vol": 0.6, "far": 0.3})
	Audio._amb_state = {}
	if near.rec != "thunder" or far.rec != "thunder_far": return "near %s, far %s" % [near.rec, far.rec]
	if not Audio.takes.has("thunder_far"): return "no far thunder"
	if not (near.vol > far.vol and near.vol > inside.vol and inside.vol > deep.vol * 3.0): return "near %.2f, far %.2f, inside %.2f, deep %.2f" % [near.vol, far.vol, inside.vol, deep.vol]
	if absf(near.vol - 0.6 * lerpf(1.0, 0.55, 0.3)) > 0.001: return "thunder nearby isn't as loud as it was"
	return "" if near.bus == "Thunder" else "thunder comes through walls untouched"

## the weather tells the sound system about the space five times a second, and the reverb really moves
func test_the_echo_hears_about_it() -> String:
	_cavern()
	var player := Player.new()
	player.world = world
	tree.root.add_child(player)
	player.set_physics_process(false)
	player.position = Vector3(O) + Vector3(0.5, 0.0, 0.5)
	var w := Weather.new()
	tree.root.add_child(w)
	w.setup(world, player)
	var eye := player.eye_position()
	w._ambient(eye, 0.0)
	w._scape.step(eye, 0.016)
	var said := w._ambient(eye, 0.0)
	var r := ""
	if not said.has("space") or said.space.size < 0.75: r = "the ambience report says %s" % said.get("space", "nothing")
	Audio._amb_state = said
	for i in 60:
		Audio._amb_seen = 0.0
		Audio._process(1.0 / 60.0)
	if r == "" and Audio._reverb.wet < 0.2: r = "a second in a cavern and the echo is at %.2f" % Audio._reverb.wet
	Audio._amb_seen = 10.0
	Audio._process(1.0 / 60.0)
	if r == "" and Audio._reverb.wet > 0.03: r = "the menu rings: %.2f" % Audio._reverb.wet
	# drips only where there's water near
	if r == "" and w._ambient(eye, 0.0).damp: r = "a dry cavern drips"
	_fill(Vector3i(-3, -1, -3), Vector3i(3, -1, 3), Blocks.WATER)
	if r == "" and not w._ambient(eye, 0.0).damp: r = "a cavern with a pool stays dry"
	w.free()
	player.free()
	_clear()
	return r

## takes are dealt like cards: all of them before any comes back, and never the same one twice running
func test_takes_are_dealt_like_cards() -> String:
	if Audio.takes.step_stone.size() < 12: return "only %d steps on stone" % Audio.takes.step_stone.size()
	for rec in ["step_stone", "step_grass", "thunder_far", "music"]:
		var n: int = Audio.takes[rec].size()
		Audio._decks.erase(rec)
		var last := -1
		for round in 20:
			var seen := {}
			for i in n:
				var k: int = Audio.deal(rec)
				if k == last and n > 1: return "%s: take %d twice running" % [rec, k]
				last = k
				seen[k] = true
			if seen.size() != n: return "%s: %d of %d takes in a round" % [rec, seen.size(), n]
	return ""

## a cave: no steady sound of its own, your steps a little softer, a stone far off now and then, and nowhere else
func test_a_cave_is_quiet_but_not_dead() -> String:
	if Audio._amb.has("cave"): return "caves still have a steady sound"
	var cave := {"depth": 1.0, "space": _cavern(), "wild": true}
	var heard := {}
	for place in [["cave", cave], ["wooden cellar", cave.merged({"space": _house()}, true)], ["open land", {"depth": 0.0, "space": _plain(), "wild": true}],
			["Emberdeep", cave.merged({"wild": false}, true)], ["cave lake", cave.merged({"underwater": true}, true)]]:
		Audio._amb_state = place[1]
		Audio._next_stone = 30.0
		var last := -1
		var n := 0
		for i in 1200:             # ten minutes
			Audio._amb_seen = 0.0
			Audio._process(0.5)
			if Audio.last_take.get("cave_stones", -1) != last:
				last = Audio.last_take.get("cave_stones", -1)
				n += 1 if i > 0 else 0
		heard[place[0]] = n
	var loud := []
	for st in [{"depth": 0.0, "space": _plain()}, cave, {"depth": 1.0, "space": _house()}]:
		Audio._amb_state = st
		Audio._amb_seen = 0.0
		Audio.play("step", {"mat": "stone", "vol": 0.55})
		loud.append(Audio.last_2d.volume_db)
	Audio._amb_state = {}
	Audio._amb_seen = 10.0
	_clear()
	if heard.cave < 9 or heard.cave > 31: return "%d stones in ten minutes in a cave" % heard.cave
	for place in heard:
		if place != "cave" and heard[place] > 0: return "%d stones shift in the %s" % [heard[place], place]
	if absf(loud[0] - loud[1] - 4.0) > 0.2: return "steps in a cave are %.1f dB down" % (loud[0] - loud[1])
	return "" if absf(loud[0] - loud[2]) < 0.2 else "steps in a deep cellar of boards are %.1f dB down" % (loud[0] - loud[2])

## far thunder rolls to its end however many steps you take meanwhile (they once took its voice after a dozen), and
## with every voice busy it's the oldest that gives way
func test_steps_dont_cut_thunder_short() -> String:
	for p in Audio.players_2d: p.stop()
	Audio._amb_state = {}
	Audio.play("thunder", {"far": 1.0})
	var roll: AudioStreamPlayer = Audio.last_2d
	var stream := roll.stream
	for i in 40:
		Audio.play("step", {"mat": "grass"})
		var step: AudioStreamPlayer = Audio.last_2d
		if step == roll: return "step %d took the thunder's voice" % (i + 1)
		step.stop()                    # over before the next one
	if not roll.playing or roll.stream != stream: return "the thunder stopped"
	for i in Audio.POOL_2D - 1:
		Audio.play("step", {"mat": "grass"})
		Audio._started[Audio.last_2d] = Time.get_ticks_msec() + 1 + i
	if Audio.last_2d == roll: return "a voice was free and the thunder's was taken"
	Audio.play("step", {"mat": "grass"})
	var gave := Audio.last_2d == roll
	for p in Audio.players_2d: p.stop()
	return "" if gave else "with every voice busy the oldest didn't give way"
