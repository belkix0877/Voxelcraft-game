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
	mm.spawn("slime", _at(0, 8))
	_run(4.0)
	var hops := _named("slime_hop").size()
	var lands := _named("slime_land").size()
	if hops < 2: return "%d hops" % hops
	if absi(hops - lands) > 1: return "%d hops, %d landings" % [hops, lands]
	if not _named("step").is_empty(): return "a slime has no feet"
	return ""

func test_landing_thumps_once() -> String:
	_reset()
	var cow := mm.spawn("cow", _at(4, 4) + Vector3(0, 3, 0))
	for i in 120:
		cow.ai_t = 5.0; cow.walking = false
		_run(DT)
	var n := _named("step").size()
	return "" if n == 1 else "%d thumps for one landing" % n

func test_a_herd_cant_take_every_voice() -> String:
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

## the Thornback's scrapes, the Hollow's falling stone and the Mossling's dig were once asked for by names that
## have no recording, so nothing played
func test_every_sound_the_code_asks_for_exists() -> String:
	var re := RegEx.create_from_string("(?:sfx\\(|_sfx\\(|\"sfx\", \\{\"name\": )\"([a-z_]+)\"(.?)")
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

func test_zz_cleanup() -> String:
	mm.clear()
	mm.queue_free()
	world.shutdown()
	world.queue_free()
	player.free()
	Game.world_info = _saved_info
	Game.daylight = 1.0
	return ""
