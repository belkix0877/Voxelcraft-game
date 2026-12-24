extends RefCounted
## The sounds of creatures moving and fighting: a step as each foot comes down, by the block underfoot and only
## near you; strikes, leaps, hops, landings and the pull of a bow; and every sound the code asks for exists.
## Same raised stone platform as test_mobs.gd, driving MobManager.tick() and the models by hand at 60 Hz.

const DT := 1.0 / 60.0
const R := 10

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var spawn := Vector3.ZERO
var c := Vector3i.ZERO
var damage: Array = []
var drops: Array = []
var heard: Array = []
var _saved_info := {}

func setup(t: SceneTree) -> void:
	tree = t
	Dims.register_mobs()
	_saved_info = Game.world_info
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	world = VoxelWorld.new(4242)
	world.render_distance = 3
	tree.root.add_child(world)
	spawn = world.gen.find_spawn()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(spawn, 50.0)
		await tree.process_frame
		if _ready_around(spawn, 3):
			break
	# the platform, 24 blocks east of the spawn
	var cx := floori(spawn.x) + 24
	var cz := floori(spawn.z)
	var top := 0
	for z in range(cz - R - 2, cz + R + 3):
		for x in range(cx - R - 2, cx + R + 3):
			top = maxi(top, Spawner.ground_y(world, x, z))
	var h := mini(top + 7, Blocks.CH - 12)
	c = Vector3i(cx, h, cz)
	for z in range(cz - R - 2, cz + R + 3):
		for x in range(cx - R - 2, cx + R + 3):
			for y in range(h - 6, h + 8):
				var inside := absi(x - cx) <= R and absi(z - cz) <= R
				world.set_block(x, y, z, Blocks.STONE if inside and y == h else Blocks.AIR)
	player = Player.new()           # not in the tree: a stationary target
	player.position = _at(0, 0)
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	Events.on("player_damage", func(d): damage.append(d))
	Events.on("spawn_drop", func(d): drops.append(d))
	Events.on("sfx", func(d): heard.append(d))

func _ready_around(p: Vector3, r: int) -> bool:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if not world.is_ready_at(floori(p.x) + dx * 16, floori(p.z) + dz * 16):
				return false
	return true

## a spot on the platform (feet position), offset from its centre
func _at(dx: float, dz: float) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + 1, c.z + 0.5 + dz)

func _reset(day := 1.0, difficulty := "normal") -> void:
	mm.clear()
	mm.spawning = false
	damage.clear()
	drops.clear()
	heard.clear()
	Game.daylight = day
	Game.world_info.rules.difficulty = difficulty
	player.creative = false
	player.position = _at(0, 0)

func _run(seconds: float, until := Callable()) -> bool:
	for i in int(seconds / DT):
		mm.tick(DT)
		for m in mm.mobs:
			m.model.animate(m, DT)      # (the frame's part: this is where feet come down)
		if until.is_valid() and until.call():
			return true
	return false


func _named(n: String) -> Array:
	return heard.filter(func(d): return d.name == n)

func _floor(id: int) -> void:
	for z in range(c.z - R, c.z + R + 1):
		for x in range(c.x - R, c.x + R + 1):
			world.set_block(x, c.y, z, id)

func test_steps_match_the_stride_and_the_block() -> String:
	for pair in [[Blocks.STONE, "stone"], [Blocks.SAND, "sand"]]:
		_reset(0.0)
		_floor(pair[0])
		player.position = _at(0, 7)
		var z := mm.spawn("zombie", _at(0, -7))
		if z == null: return "no zombie"
		_run(0.5)
		heard.clear()
		var p0: float = z.model.phase
		_run(2.0)
		var feet := roundi((z.model.phase - p0) / PI)
		var steps := _named("step")
		if feet < 3: return "it barely walked (%d feet)" % feet
		if absi(steps.size() - feet) > 1: return "%d steps for %d feet" % [steps.size(), feet]
		for d in steps:
			if d.mat != pair[1]: return "a step on %s sounds like %s" % [pair[1], d.mat]
			if d.get("foot", "") != "foe" or not d.has("pos"): return "a step without its place or its own voice: %s" % d
	_floor(Blocks.STONE)
	return ""

func test_standing_far_or_dead_makes_no_steps() -> String:
	_reset()
	var cow := mm.spawn("cow", _at(3, 3))
	for i in 120:
		cow.ai_t = 5.0; cow.walking = false
		_run(DT)
	if not _named("step").is_empty(): return "a standing cow stepped"
	cow.walking = true
	cow.body.pos = _at(-8, 0); cow.target_yaw = PI * 0.5; cow.yaw = PI * 0.5
	player.position = _at(0, 0) + Vector3(0, 0, 40)
	for i in 120:
		cow.ai_t = 5.0
		_run(DT)
	if not _named("step").is_empty(): return "steps heard from 40 blocks"
	player.position = _at(0, 5)
	cow.body.pos = _at(-8, 0)
	for i in 120:
		cow.ai_t = 5.0; cow.walking = true
		_run(DT)
	if _named("step").is_empty(): return "a cow walking by made no steps"
	heard.clear()
	mm.kill(cow, false)
	heard.clear()
	_run(0.5)
	return "" if _named("step").is_empty() else "a dead cow stepped"

func test_strikes_and_bows_are_heard() -> String:
	_reset(0.0)
	mm.spawn("zombie", _at(0, 2))
	_run(6.0)
	if damage.is_empty(): return "it never hit"
	if _named("throw").size() != damage.size(): return "%d swings for %d blows" % [_named("throw").size(), damage.size()]
	var calls := _named("zombie_attack").size()
	if calls < 1 or calls > 3: return "%d growls in 6 s of blows" % calls
	_reset(0.0)
	mm.spawn("skeleton", _at(0, 8))
	var order := []
	_run(6.0)
	for d in heard:
		if d.name in ["bow_draw", "bow"]: order.append(d.name)
	if order.size() < 2 or order[0] != "bow_draw": return "the bow isn't drawn before it's loosed: %s" % str(order)
	return ""

func test_slimes_slap() -> String:
	_reset(0.0)
	var one := mm.spawn("slime", _at(0, 8))
	var lands := [0]
	var up := [false]
	for i in 240:
		_run(DT)
		if up[0] and one.body.on_ground: lands[0] += 1
		up[0] = not one.body.on_ground
	var slaps := _named("slime_land").size()
	if lands[0] < 2: return "%d landings" % lands[0]
	if slaps != lands[0]: return "%d slaps for %d landings" % [slaps, lands[0]]
	if not _named("step").is_empty(): return "a slime has no feet"
	# six of them: only the two nearest are heard
	_reset(0.0)
	for i in 6:
		mm.spawn("slime", _at(i * 1.2, 5))
	for m in mm.mobs: m.walking = true
	var n := mm.mobs.filter(func(m): return mm.is_stepper(m, 2, true)).size()
	if n != 2: return "%d slimes heard at once" % n
	# nearer zombies don't silence them
	for i in 3:
		mm.spawn("zombie", _at(i * 1.2, 2)).walking = true
	n = mm.mobs.filter(func(m): return m.type == "slime" and mm.is_stepper(m, 2, true)).size()
	return "" if n == 2 else "%d slimes heard beside zombies" % n

func test_the_tyrant_warns_before_his_fire() -> String:
	_reset(0.0)
	var t := mm.spawn("tyrant", _at(0, 8) + Vector3(0, 3, 0))
	if t == null: return "no Tyrant"
	var at := []          # [seconds, is it the warning]
	for i in 480:
		var n := heard.size()
		_run(DT)
		for d in heard.slice(n):
			if d.name == "fireball": at.append([i * DT, d.has("tell")])
	if at.size() < 4: return "%d fire sounds in 8 s" % at.size()
	for i in range(1, at.size()):
		if at[i][1]: continue
		if not at[i - 1][1]: return "a fireball without a rumble before it"
		var gap: float = at[i][0] - at[i - 1][0]
		if gap < 0.3 or gap > 0.8: return "the rumble comes %.2f s before the fireball" % gap
	return ""

func test_loud_fights_dont_crackle() -> String:
	for i in AudioServer.get_bus_effect_count(0):
		var fx := AudioServer.get_bus_effect(0, i)
		if fx is AudioEffectHardLimiter:
			return "" if fx.ceiling_db <= -0.5 else "the limit is at %.1f dB" % fx.ceiling_db
	return "nothing holds the loudest moments down"

func test_landing_thumps_once() -> String:
	_reset()
	var cow := mm.spawn("cow", _at(4, 4) + Vector3(0, 3, 0))
	for i in 120:
		cow.ai_t = 5.0; cow.walking = false
		_run(DT)
	var n := _named("step").size()
	return "" if n == 1 else "%d thumps for one landing" % n

func test_a_herd_cant_take_every_voice() -> String:
	Audio._hush_until = 0
	for p in Audio.step_players + Audio.players_3d: p.stop()
	for i in 40:
		Audio.play("step", {"mat": "grass", "pos": Vector3.ZERO, "foot": "calm"})
	var busy := Audio.step_players.filter(func(p): return p.playing).size()
	if busy != Audio.CALM_STEPS: return "a herd holds %d voices, not %d" % [busy, Audio.CALM_STEPS]
	if Audio.step_voice("foe") == null: return "no voice left for what hunts you"
	if Audio.step_voice("calm") != null: return "a herd could take more"
	var others := Audio.players_3d.filter(func(p): return p.playing).size()
	for p in Audio.step_players: p.stop()
	return "" if others == 0 else "steps took %d of the other sounds' voices" % others

## ten of a kind round you: Mike counted 13 (cows) to 31 (zombies) feet a second with every foot heard
func test_a_crowd_is_a_few_steps_a_second() -> String:
	var seconds := 4.0
	for spec in [["cow", 4.0], ["villager", 7.0], ["spider", 6.0], ["zombie", 16.0]]:
		_reset(0.0)
		for i in 10:
			var a := TAU * i / 10.0
			mm.spawn(spec[0], _at(cos(a) * 6.0, sin(a) * 6.0))
		for i in int(seconds * 60.0):
			player.position = _at(0, 0)
			for m in mm.mobs:
				if not m.hostile:       # round and round, near you
					m.ai_t = 5.0; m.walking = true; m.hold = 0.0
					m.target_yaw = atan2(m.body.pos.x - player.position.x, m.body.pos.z - player.position.z) + PI * 0.55
			_run(DT)
		var rate := _named("step").size() / seconds
		print("  ten of %s: %.1f steps a second" % [spec[0], rate])
		if rate > float(spec[1]): return "%.1f steps a second from ten of %s" % [rate, spec[0]]
		if rate < 0.5: return "ten of %s are silent" % spec[0]
	return ""

func test_what_hunts_you_is_heard_first() -> String:
	_reset(0.0)
	for i in 6:
		mm.spawn("cow", _at(2 + i * 0.7, 3)).walking = true
	var z := mm.spawn("zombie", _at(0, -7))
	z.walking = true
	if not mm.is_stepper(z, MobManager.STEPPERS): return "a zombie behind you is lost among the cows"
	var cows := mm.mobs.filter(func(m): return m.type == "cow" and mm.is_stepper(m, MobManager.CALM_STEPPERS)).size()
	if cows != MobManager.CALM_STEPPERS - 1: return "%d cows heard beside it, not %d" % [cows, MobManager.CALM_STEPPERS - 1]
	z.body.pos = _at(0, -9); mm.mobs[0].body.pos = _at(0, 9)
	if not mm.is_stepper(z, MobManager.STEPPERS): return "a zombie at 9 blocks isn't heard"
	return "" if not mm.is_stepper(mm.mobs[0], MobManager.CALM_STEPPERS) else "a cow at 9 blocks is heard"

func test_ten_cows_share_one_clock() -> String:
	_reset()
	for i in 10:
		var m := mm.spawn("cow", _at(i - 5, 4))
		m.sound_t = randf() * 6.0
	_run(60.0)
	var calls := heard.filter(func(d): return d.name == "cow" and d.has("call")).size()
	if calls < 4 or calls > 13: return "%d moos in a minute from ten cows" % calls
	return ""

func test_a_warning_hushes_steps_and_calls() -> String:
	var busy := func(pool: Array) -> int: return pool.filter(func(p): return p.playing).size()
	for p in Audio.step_players + Audio.players_3d + Audio.tell_players: p.stop()
	Audio._hush_until = 0
	var here := {"pos": Vector3.ZERO}
	for i in Audio.POOL_3D + 8:
		Audio.play("boom", here)
	Audio.play("roar", here.merged({"tell": true}))
	if busy.call(Audio.tell_players) != 1: return "the warning has no voice of its own"
	Audio.play("step", here.merged({"mat": "stone", "foot": "foe"}))
	if busy.call(Audio.step_players) != 0: return "a step over the warning"
	for p in Audio.players_3d: p.stop()
	Audio.play("cow", here.merged({"call": true}))
	if busy.call(Audio.players_3d) != 0: return "a moo over the warning"
	Audio._hush_until = 0
	Audio.play("step", here.merged({"mat": "stone", "foot": "foe"}))
	var ok: bool = busy.call(Audio.step_players) == 1
	for p in Audio.step_players + Audio.tell_players: p.stop()
	return "" if ok else "still hushed afterwards"

func test_nothing_walks_behind_the_pause_menu() -> String:
	_reset(0.0)
	player.position = _at(0, 7)
	var z := mm.spawn("zombie", _at(0, -5))
	_run(1.0)
	var was := Game.state
	var p0: float = z.model.phase
	Game.state = Game.State.PAUSED
	for i in 60: z._process(DT)
	var moved: float = z.model.phase - p0
	Game.state = Game.State.PLAYING
	for i in 10: z._process(DT)
	var after: float = z.model.phase - p0 - moved
	Game.state = was
	if moved != 0.0: return "it walks on the spot while paused"
	return "" if after > 0.0 else "it never walks again"

## the Thornback's scrapes, the Hollow's falling stone and the Mossling's dig were once asked for by names that
## have no recording, so nothing played
func test_every_sound_the_code_asks_for_exists() -> String:
	var re := RegEx.create_from_string("(?:sfx\\(|_sfx\\(|tell\\(|\"sfx\", \\{\"name\": )\"([a-z_]+)\"(.?)")
	var seen := 0
	for dir in ["entities", "world", "player", "items", "ui"]:
		for f in DirAccess.get_files_at("res://" + dir):
			if not f.ends_with(".gd"): continue
			for hit in re.search_all(FileAccess.get_file_as_string("res://%s/%s" % [dir, f])):
				var n := hit.get_string(1)
				if n == "door" or n.ends_with("_"): continue
				seen += 1
				if not Audio.has_sound(n): return "%s/%s plays \"%s\", which has no recording" % [dir, f, n]
	if seen < 40: return "only %d sounds found in the code" % seen
	for t in Audio.map.creature_steps:
		if not MobManager.defs().has(t): return "steps for an unknown creature: %s" % t
	return ""

# ── villagers at work ──
func _villager(prof: String, at: Vector3) -> Villager:
	var v: Villager = mm.spawn("villager", at)
	v.set_villager(prof, Vector2(c.x, c.z), "t:1", 0, [])
	return v

## every trade has its own model with jointed arms and a tool, and its stroke is heard once each time it lands
func test_villagers_work_and_sound() -> String:
	for prof in Villager.TRADE:
		_reset()
		player.position = _at(0, 6)
		var v := _villager(prof, _at(0, 0))
		if MobModel.source_model(v.model_name()) != "villager_%s_v2" % prof: return "%s has no new model" % prof
		for tag in ["foreL", "foreR", "prop"]:
			if v.model.part_index(tag) < 0: return "%s has no %s" % [prof, tag]
		v._start_work(world)
		if v.spot != null: return "%s found a place to work on bare stone" % prof
		v.work_t = 60.0
		_run(1.0)
		if v.work < 0.99 or v.walking: return "%s isn't working (%.2f)" % [prof, v.work]
		heard.clear()
		_run(float(Villager.TRADE[prof].stroke) * 4.0)
		var want: int = 0 if Villager.TRADE[prof].sound.is_empty() else 4
		var sound: String = "" if want == 0 else String(Villager.TRADE[prof].sound[0])
		var n := heard.filter(func(d): return d.name == sound).size()
		if n != want: return "%s: %d blows heard in 4 strokes" % [prof, n]
		# out of earshot it's silent; beside you it stops, and turns to you
		player.position = _at(0, 6) + Vector3(0, 0, 20)
		heard.clear()
		_run(4.0)
		if want > 0 and not _named(sound).is_empty(): return "%s heard from 26 blocks away" % prof
		player.position = _at(0, 2)
		_run(1.0)
		if v.work > 0.01: return "%s works on with you beside it" % prof
		if absf(wrapf(v.yaw, -PI, PI)) > 0.3: return "%s doesn't turn to you" % prof
	return ""

## they stop for you, but they don't stand there for days when you do
func test_villagers_get_on_with_their_day() -> String:
	var off := 0
	for n in 6:
		_reset()
		player.position = _at(0, 0)
		var v := _villager("smith", _at(0, 2))
		_run(6.0)
		if v.body.pos.distance_to(_at(0, 2)) > 0.3: return "it walked off after a moment"
		if absf(wrapf(v.yaw - PI, -PI, PI)) > 0.3: return "it doesn't face you"
		var far := 0.0
		for i in 34:
			_run(1.0)
			far = maxf(far, v.body.pos.distance_to(player.position))
		off += int(far > 4.0)
		v.talk(player.position)                # and it's all yours again if you talk to it
		if v.walking or not v.trading: return "it won't stop to trade"
	return "" if off == 6 else "%d of 6 still stood beside you after 40 seconds" % (6 - off)

## a path lies a little lower than the grass: they walk off it without a jump, and still climb a step from it, near or far
func test_creatures_step_off_a_path() -> String:
	var said := ""
	for x in range(-8, 9): world.set_block(c.x + x, c.y, c.z, Trails.PATH_BLOCK)
	for kind in ["sheep", "villager"]:
		for every in [1, 2, 3]:              # (a creature far off moves in bigger steps of time)
			for step in [0, 1]:
				_reset()
				player.position = _at(0, 60)
				world.set_block(c.x, c.y + 1, c.z + 1, Blocks.STONE if step == 1 else Blocks.AIR)
				var m := mm.spawn(kind, _at(0, 0))
				m.body.pos.y = c.y + 1 - 0.0625
				m.yaw = 0.0
				var top := 0.0
				var on := false
				for i in 90 / every:
					m.target_yaw = 0.0
					m.walking = true
					m._physics(DT * every, mm.ctx, 1.3)
					top = maxf(top, m.body.pos.y - c.y - 1)
					if m.body.pos.z > c.z + 1.2 and m.body.pos.z < c.z + 1.9 and m.body.on_ground: on = on or absf(m.body.pos.y - c.y - 1 - step) < 0.01
				if step == 0 and top > 0.05: said = "a %s jumps %.2f to get off a path" % [kind, top]
				if not on and said == "": said = "a %s can't get from a path %s (time steps of %d)" % [kind, "up a step" if step == 1 else "onto the grass", every]
				if said != "": break
			if said != "": break
		if said != "": break
	world.set_block(c.x, c.y + 1, c.z + 1, Blocks.AIR)
	for x in range(-8, 9): world.set_block(c.x + x, c.y, c.z, Blocks.STONE)
	return said

## only the line a villager always takes wears a path, not every step about the village
func test_villagers_wear_their_line_only() -> String:
	_reset()
	var v := _villager("smith", _at(0, 0))
	for leg in [Rounds.REST, Rounds.FIND, Rounds.TO_DOOR, Rounds.THERE]:
		v.rounds.leg = leg
		if v.wears() > 0.1: return "wears the ground on leg %d" % leg
	for leg in [Rounds.OUT, Rounds.BACK]:
		v.rounds.leg = leg
		if v.wears() < 1.0: return "doesn't wear its line on leg %d" % leg
	if mm.spawn("sheep", _at(2, 2)).wears() > 0.1: return "a sheep wears a path"
	return ""

## a farmer walks to the field, a builder to the wall
func test_villagers_find_their_work() -> String:
	for pair in [["farmer", "FARMLAND", 0], ["builder", "PLANKS", 1]]:
		_reset()
		player.position = _at(0, 9)
		var x: int = c.x + 5
		for k in 2:
			world.set_block(x, c.y + k * int(pair[2]) + int(pair[2]), c.z - 3, int(Data.block_ids[pair[1]]))
		if int(pair[2]) == 0: world.set_block(x + 1, c.y, c.z - 3, int(Data.block_ids[pair[1]]))
		var v := _villager(pair[0], _at(0, -3))
		v._start_work(world)
		var found = v.spot
		_run(5.0, func(): return v.work > 0.9)
		var d := Vector2(v.body.pos.x - (found.x if found != null else 0.0), v.body.pos.z - (c.z - 2.5)).length()
		for k in 2:
			world.set_block(x, c.y + k + int(pair[2]), c.z - 3, Blocks.AIR)
		for k in 2: world.set_block(x + k, c.y, c.z - 3, Blocks.STONE)
		if found == null: return "the %s found nowhere to work" % pair[0]
		if v.work <= 0.9: return "the %s never got to work" % pair[0]
		if d > 1.7: return "the %s works %.1f blocks from the spot" % [pair[0], d]
	return ""

## a nod when you come by (once, not over and over), talking hands while you trade, a word in its own voice after a deal
func test_villagers_greet_and_thank() -> String:
	_reset()
	player.position = _at(0, 9)
	var v := _villager("smith", _at(0, -1))
	_run(0.5)
	if v.nod > 0.0: return "it nodded at someone 10 blocks away"
	player.position = _at(0, 3)
	_run(0.2)
	if v.nod <= 0.0: return "no nod"
	_run(1.5)
	var again := _run(5.0, func(): return v.nod > 0.0)
	if again: return "it nodded twice"
	v.sound_t = 99.0             # not one of its hellos of its own accord just now
	heard.clear()
	var was := Game.state
	Game.state = Game.State.INVENTORY
	v.talk(player.position)
	_run(0.6)
	var t := v.talking
	Game.state = was
	if t < 0.9: return "its hands are still while you trade (%.2f)" % t
	v.thank()
	var said := _named("villager")
	if said.size() != 2 or v.nod <= 0.0: return "%d words, nod %.1f" % [said.size(), v.nod]
	for d in said:
		if float(d.pitch) > 0.86: return "the smith's voice is pitched %.2f" % d.pitch
	return ""

## the stalker's beak clatters when it sees you: at once, as a warning, before any blow, and not over and over
func test_stalker_clatters_when_it_sees_you() -> String:
	_reset(0.0)
	var s: Mob = mm.spawn("stalker", _at(0, 7))
	if s == null: return "no stalker"
	if not _run(4.0, func(): return s.chasing): return "it never saw you"
	_run(DT * 2.0)
	var told := _named("stalker_clatter")
	if told.size() != 1: return "%d clatters as it saw you" % told.size()
	if not told[0].has("tell"): return "the clatter isn't played as a warning"
	if not damage.is_empty(): return "it struck before it clattered"
	# lost and found again straight away: no second clatter; much later: another
	s.chasing = false
	s._was_chasing = false
	_run(1.0)
	if _named("stalker_clatter").size() != 1: return "it clattered again within %d s" % int(Stalker.CLATTER_GAP)
	s._was_chasing = false
	s._clatter_cd = 0.0
	_run(DT * 2.0)
	if _named("stalker_clatter").size() != 2: return "it never clatters a second time"
	return ""

## the Void Wyrm's bolts keep their own sound: not the bird's croak
func test_void_bolts_are_not_the_stalker() -> String:
	_reset()
	var eye := player.eye_position()
	Bolt.shoot(mm, "orb", eye + Vector3(6, 0, 0), eye, 12.0, 1.0)
	if not _named("stalker").is_empty() or _named("void_bolt").size() != 1: return "a void bolt sounds like %s" % [heard.map(func(d): return d.name)]
	return ""

func test_zz_cleanup() -> String:
	mm.clear()
	mm.queue_free()
	world.shutdown()
	world.queue_free()
	player.free()
	Game.world_info = _saved_info
	Game.daylight = 1.0
	return ""
