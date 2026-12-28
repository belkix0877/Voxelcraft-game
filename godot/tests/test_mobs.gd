extends RefCounted
## Creatures: spawning on the ground, wandering without walking off edges, zombies chasing and hitting,
## skeleton arrows, raycast + hit + drops, shearing, peaceful, save/load, burning by day, slime splits.
## A real VoxelWorld is streamed in; most tests run on a raised stone platform (open sky, a sheer drop
## at the edges) built next to the spawn, and drive MobManager.tick() directly at 60 Hz.

const DT := 1.0 / 60.0
const R := 10                    # platform half size

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var spawn := Vector3.ZERO
var c := Vector3i.ZERO           # platform centre block (the stone under your feet)
var damage: Array = []
var drops: Array = []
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
	Game.daylight = day
	Game.world_info.rules.difficulty = difficulty
	player.creative = false
	player.position = _at(0, 0)

func _run(seconds: float, until := Callable()) -> bool:
	for i in int(seconds / DT):
		mm.tick(DT)
		if until.is_valid() and until.call():
			return true
	return false

func _standing_ok(m: Mob) -> String:
	var p := m.body.pos
	# it may be mid-hop or mid-jump: give it a moment to land
	for i in 90:
		if m.body.on_ground or m.body.in_liquid:
			break
		mm.tick(DT)
	p = m.body.pos
	# spiders climb walls (mob.gd): one pressed against a wall is holding on, not floating
	if m.type == "spider" and not m.body.on_ground:
		for o in [Vector3(0.2, 0, 0), Vector3(-0.2, 0, 0), Vector3(0, 0, 0.2), Vector3(0, 0, -0.2)]:
			if m.body.blocked_at(p + o):
				return ""
	if not m.body.on_ground and not m.body.in_liquid: return "%s not on the ground at %s" % [m.type, p]
	if m.body.blocked_at(p): return "%s inside a block at %s" % [m.type, p]
	return ""

## a long way down hurts them as it hurts you; what's made for it, and what falls into water, is none the worse
func test_falls_hurt() -> String:
	_reset(0.0)
	var drop := func(type: String, up: float) -> Mob:
		mm.clear()
		player.position = _at(9, 9)
		player.creative = true
		var m := mm.spawn(type, _at(0, 0) + Vector3(0, up, 0))
		m.ai_t = 99.0            # (it falls straight down)
		m.walking = false
		_run(0.1)
		_run(4.0, func(): return m.dead > 0.0 or m.body.on_ground)
		_run(0.05)
		return m
	var m: Mob = drop.call("zombie", 3.2)
	if m.hp < float(m.def.hp): return "3 blocks down cost a zombie %.0f" % (float(m.def.hp) - m.hp)
	m = drop.call("zombie", 7.0)
	if not is_equal_approx(float(m.def.hp) - m.hp, 4.0) and not is_equal_approx(float(m.def.hp) - m.hp, 3.0): return "7 blocks down cost a zombie %.1f" % (float(m.def.hp) - m.hp)
	m = drop.call("pig", 14.5)
	if m.dead <= 0.0: return "a pig lived through 14 blocks (%.1f left)" % m.hp
	m = drop.call("slime", 14.5)
	if m.dead > 0.0 or m.hp < 1.0: return "a slime was hurt by a fall"
	m = drop.call("spider", 9.0)
	if float(m.def.hp) - m.hp > 3.5: return "a spider falls too hard: %.1f" % (float(m.def.hp) - m.hp)
	for x in range(-2, 3):
		for z in range(-2, 3):
			for y in 3: world.set_block(c.x + x, c.y + 1 + y, c.z + z, Blocks.WATER if maxi(absi(x), absi(z)) < 2 else Blocks.STONE)
	m = drop.call("cow", 14.5)
	var lost := float(m.def.hp) - m.hp
	for x in range(-2, 3):
		for z in range(-2, 3):
			for y in 3: world.set_block(c.x + x, c.y + 1 + y, c.z + z, Blocks.AIR)
	player.creative = false
	if lost > 0.0: return "a cow was hurt falling into water: %.1f" % lost
	return ""

## a blow moves what it hits by its weight and by what struck it, and lifts it only off its feet
func test_weight_in_a_blow() -> String:
	_reset(0.0)
	player.creative = true
	player.position = _at(-9, 0)
	var shoved := func(type: String, push: float, times: int) -> Vector2:      # (how far, how high)
		mm.clear()
		var m := mm.spawn(type, _at(-4, 0))
		m.hp = 9999.0
		_run(0.3)
		var a := m.body.pos
		var high := 0.0
		for i in 90:
			m.ai_t = 9.0
			m.walking = false
			m.panic = 0.0
			if i % 6 == 0 and i / 6 < times: mm.hit(m, 4.0, a - Vector3(3, 0, 0), false, push)
			mm.tick(DT)
			high = maxf(high, m.body.pos.y - a.y)
		return Vector2(m.body.pos.x - a.x, high)
	var zombie: Vector2 = shoved.call("zombie", -1.0, 1)
	var cow: Vector2 = shoved.call("cow", -1.0, 1)
	var bones: Vector2 = shoved.call("skeleton", -1.0, 1)
	print("    a blow: zombie %.2f, cow %.2f, skeleton %.2f blocks" % [zombie.x, cow.x, bones.x])
	if zombie.x < 0.9 or zombie.x > 2.2: return "a blow moves a zombie %.2f" % zombie.x
	if cow.x > zombie.x * 0.6 or cow.x < 0.1: return "a cow goes %.2f, a zombie %.2f" % [cow.x, zombie.x]
	if bones.x < zombie.x * 1.15: return "a skeleton goes %.2f, a zombie %.2f" % [bones.x, zombie.x]
	if zombie.y < 0.2 or zombie.y > 0.7: return "a blow lifts a zombie %.2f" % zombie.y
	var round: Vector2 = shoved.call("zombie", 1.6, 1)
	var burst: Vector2 = shoved.call("zombie", 1.6, 15)
	if round.x > 0.6: return "one round shoves a zombie %.2f" % round.x
	if burst.y > 0.05: return "a burst juggles it %.2f up" % burst.y
	var hands: Vector2 = shoved.call("zombie", -1.0, 15)
	player.creative = false
	if hands.y > 0.8: return "blow after blow carries it %.2f up" % hands.y
	return ""

func test_spawns_stand_on_ground() -> String:
	_reset(1.0)
	player.position = spawn
	mm.spawning = true
	for i in 300:
		mm.spawner.timer = 0.0
		mm.spawner.update(DT, mm)
		if mm.count(false) >= 3: break
	if mm.count(false) == 0: return "no animals spawned by day around %s" % spawn
	for m in mm.mobs:
		var p := m.body.pos
		if m.hostile and MobLight.effective(world, floori(p.x), floori(p.y), floori(p.z), 1.0) > 6:
			return "%s spawned by day in the light at %s" % [m.type, p]
	mm.spawning = false
	_run(1.0)
	for m in mm.mobs:
		var e := _standing_ok(m)
		if e != "": return "animal: " + e
		var d := Vector2(m.body.pos.x - spawn.x, m.body.pos.z - spawn.z).length()
		if d < 20.0: return "%s spawned too close (%.1f)" % [m.type, d]
	var animals := mm.mobs.size()
	# night: monsters in the dark
	Game.daylight = 0.0
	mm.spawning = true
	for i in 300:
		mm.spawner.timer = 0.0
		mm.spawner.update(DT, mm)
		if mm.count(true) >= 3: break
	mm.spawning = false
	if mm.count(true) == 0: return "no monsters spawned at night"
	_run(1.0)
	for m in mm.mobs:
		if m.hostile and m.alive():
			var e := _standing_ok(m)
			if e != "": return "monster: " + e
	print("    spawned %d animals by day, %d monsters by night" % [animals, mm.count(true)])
	return ""

func test_wanders_without_falling() -> String:
	_reset(1.0)
	player.creative = true            # nothing to chase
	player.position = _at(0, 0)
	var pig := mm.spawn("pig", _at(0, 0))
	var sheep := mm.spawn("sheep", _at(3, -3))
	if pig == null or sheep == null: return "spawn failed"
	var moved := 0.0
	var last := pig.body.pos
	for s in 120:
		_run(1.0)
		moved += pig.body.pos.distance_to(last)
		last = pig.body.pos
		for m in [pig, sheep]:
			var mob: Mob = m
			if mob.body.pos.y < c.y + 0.5: return "%s walked off the platform after %d s (%s)" % [mob.type, s, mob.body.pos]
	if moved < 5.0: return "the pig barely wandered: %.1f blocks in 120 s" % moved
	# on natural ground near the spawn
	var cow := mm.spawn("cow", Vector3(spawn.x + 0.5, Spawner.ground_y(world, floori(spawn.x), floori(spawn.z)) + 1, spawn.z + 0.5))
	if cow == null: return "cow spawn failed at %s" % spawn
	_run(60.0)
	if cow.body.pos.y < 5.0 or not world.is_ready_at(floori(cow.body.pos.x), floori(cow.body.pos.z)): return "cow lost at %s" % cow.body.pos
	var e := _standing_ok(cow)
	if e != "": return e
	print("    pig wandered %.1f blocks in 120 s without leaving the platform" % moved)
	return ""

func test_zombie_chases_and_hits() -> String:
	_reset(0.0)
	var z := mm.spawn("zombie", _at(8, 2))
	if z == null: return "spawn failed"
	var start := z.body.pos.distance_to(player.position)
	var hit := _run(10.0, func(): return not damage.is_empty())
	if not hit: return "no hit in 10 s (state %s, at %s)" % [z.state_name(), z.body.pos]
	if z.state != Mob.State.CHASE: return "not chasing: " + z.state_name()
	var d: Dictionary = damage[0]
	if not is_equal_approx(float(d.amount), 3.0): return "damage %s, wanted 3 on normal" % d.amount
	if String(d.cause) != "A zombie got you.": return "cause: " + String(d.cause)
	if not d.has("from") or not d.from is Vector3: return "no 'from' for knockback"
	# hits come at most once a second
	damage.clear()
	_run(2.0)
	if damage.size() > 2: return "%d hits in 2 s" % damage.size()
	# a creative player is ignored
	player.creative = true
	damage.clear()
	_run(3.0)
	if not damage.is_empty(): return "attacked a creative player"
	print("    zombie closed %.1f blocks and hit" % start)
	return ""

func test_skeleton_arrow_reaches_player() -> String:
	_reset(0.0)
	var s := mm.spawn("skeleton", _at(-9, 3))
	if s == null: return "spawn failed"
	var seen := {"shot": false}
	var got := _run(15.0, func():
		if not mm.arrows.is_empty(): seen.shot = true
		return damage.any(func(d): return String(d.cause) == "An arrow got you."))
	if not seen.shot: return "never shot (state %s)" % s.state_name()
	if not got: return "arrows never hit the player"
	if s.state != Mob.State.KITE: return "skeleton not kiting: " + s.state_name()
	# arrows that miss stick into blocks and eventually go
	var a := mm.shoot_arrow(_at(0, 4) + Vector3(0, 1, 0), _at(0, 6) + Vector3(0, -1.5, 0), "mob", 1.0)
	_run(1.0)
	if not a.stuck: return "arrow into the floor didn't stick (at %s)" % a.pos
	_run(21.0)
	if mm.arrows.has(a): return "stuck arrow never despawned"
	return ""

func test_raycast_hit_kills_pig() -> String:
	_reset(1.0)
	var pig := mm.spawn("pig", _at(3, 0))
	if pig == null: return "spawn failed"
	_run(0.2)
	pig.speed = 0.0
	var eye := player.eye_position()
	var aim := (pig.body.pos + Vector3(0, 0.45, 0) - eye).normalized()
	var r := mm.raycast(eye, aim, 5.0)
	if r.is_empty() or r.mob != pig: return "raycast missed the pig: %s" % r
	if float(r.dist) < 1.5 or float(r.dist) > 3.5: return "odd distance %.2f" % r.dist
	if not mm.raycast(eye, -aim, 5.0).is_empty(): return "raycast hit something behind"
	if not mm.raycast(eye, aim, 1.0).is_empty(): return "raycast ignored max_dist"
	if mm.hit(pig, 4.0, eye, false): return "4 damage killed a 10 hp pig"
	if pig.state != Mob.State.FLEE and pig.panic <= 0.0: return "pig didn't panic"
	if pig.kb.length() < 1.0: return "no knockback"
	if not mm.hit(pig, 100.0, eye, true): return "hit didn't report the kill"
	var pork := int(Data.item_ids.PORK)
	var n := 0
	for d in drops:
		if int(d.id) == pork: n += int(d.count)
	if n < 1 or n > 3: return "pork dropped: %d" % n
	if not mm.raycast(eye, aim, 5.0).is_empty(): return "raycast hit a dead pig"
	_run(1.2)
	if mm.mobs.has(pig): return "dead pig never removed"
	return ""

func test_shears_on_sheep() -> String:
	_reset(1.0)
	var sheep := mm.spawn("sheep", _at(2, 2))
	var shears := Items.mk_stack(int(Data.item_ids.SHEARS))
	var wool := int(Data.block_ids.WOOL)
	if mm.use_item(sheep, Items.mk_stack(int(Data.item_ids.PORK))): return "pork sheared a sheep"
	if not mm.use_item(sheep, shears): return "shears did nothing"
	if drops.size() != 1 or int(drops[0].id) != wool or int(drops[0].count) < 1 or int(drops[0].count) > 3: return "wrong wool drop: %s" % [drops]
	if not sheep.sheared: return "not marked sheared"
	if mm.use_item(sheep, shears): return "sheared twice"
	if mm.use_item(mm.spawn("pig", _at(-2, -2)), shears): return "sheared a pig"
	drops.clear()
	mm.hit(sheep, 100.0, player.position, false)
	for d in drops:
		if int(d.id) == wool: return "a sheared sheep dropped wool"
	# wool grows back
	var s2 := mm.spawn("sheep", _at(-3, 3))
	mm.use_item(s2, shears)
	s2.regrow = 0.5
	_run(1.0)
	if s2.sheared: return "wool never grew back"
	return ""

func test_peaceful_removes_hostiles() -> String:
	_reset(0.0, "peaceful")
	mm.spawn("zombie", _at(4, 0))
	mm.spawn("skeleton", _at(-4, 0))
	mm.spawn("pig", _at(0, 4))
	mm.spawner.timer = 0.0
	if mm.count(false) != 1: return "pig didn't spawn"
	mm.spawner.update(DT, mm)
	if mm.count(true) != 0: return "hostiles kept on peaceful"
	if not mm.mobs.any(func(m): return m.type == "pig"): return "the pig was removed too"
	player.position = spawn
	for i in 200:
		mm.spawner.timer = 0.0
		mm.spawner.update(DT, mm)
	if mm.count(true) != 0: return "hostiles spawned on peaceful"
	return ""

func test_save_load_round_trip() -> String:
	_reset(0.0)
	player.creative = true
	var pig := mm.spawn("pig", _at(1, 1))
	var sheep := mm.spawn("sheep", _at(-1, 1))
	mm.use_item(sheep, Items.mk_stack(int(Data.item_ids.SHEARS)))
	var slime := mm.spawn("slime", _at(2, -2))
	slime.set_size(1)
	var zombie := mm.spawn("zombie", _at(-3, -3))
	zombie.hp = 7.0
	_run(0.5)
	var data := mm.save_data()
	var text := JSON.stringify(data)
	var back = JSON.parse_string(text)
	if not back is Array or back.size() != 4: return "save data didn't survive JSON: %s" % text
	var before := []
	for m in mm.mobs: before.append([m.type, m.body.pos, m.hp, m.sheared, m.size])
	mm.clear()
	mm.load_data(back)
	if mm.mobs.size() != 4: return "loaded %d mobs" % mm.mobs.size()
	for i in 4:
		var m := mm.mobs[i]
		var b: Array = before[i]
		if m.type != b[0]: return "type %s != %s" % [m.type, b[0]]
		if m.body.pos.distance_to(b[1]) > 0.001: return "%s moved: %s -> %s" % [m.type, b[1], m.body.pos]
		if not is_equal_approx(m.hp, b[2]): return "%s hp %s != %s" % [m.type, m.hp, b[2]]
		if m.sheared != b[3]: return "sheared lost"
		if m.size != b[4]: return "slime size lost"
	if mm.mobs[3].body.height > 1.0 and mm.mobs[2].body.height > 0.5: return "small slime box not restored"
	return ""

func test_daylight_burning() -> String:
	_reset(1.0)
	player.creative = true
	var sk := mm.spawn("skeleton", _at(-5, 0))
	var zb := mm.spawn("zombie", _at(5, 5))
	# a zombie in the shade of a roof stays cool
	var under := _at(-5, -6)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			world.set_block(floori(under.x) + dx, c.y + 3, floori(under.z) + dz, Blocks.STONE)
	var shaded := mm.spawn("zombie", under)
	var pig := mm.spawn("pig", _at(5, -5))
	for m in [sk, zb, shaded, pig]:
		(m as Mob).speed = 0.0
	_run(3.0)
	if sk.burn <= 0.0 or sk.hp >= sk.max_hp: return "skeleton not burning in the sun"
	if zb.burn <= 0.0 or zb.hp >= zb.max_hp: return "zombie not burning in the sun"
	if shaded.burn > 0.0 or shaded.hp < shaded.max_hp: return "zombie burned under a roof (sky %d)" % shaded.sky_raw
	if pig.hp < pig.max_hp: return "the sun hurt a pig"
	_run(8.0)
	if sk.alive() or zb.alive(): return "the sun didn't finish them"
	if not drops.is_empty(): return "burned mobs dropped loot (the web version drops nothing)"
	# at night nobody burns
	_reset(0.0)
	player.creative = true
	var z2 := mm.spawn("zombie", _at(0, 3))
	z2.speed = 0.0
	_run(3.0)
	if z2.hp < z2.max_hp: return "burned at night"
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			world.set_block(floori(under.x) + dx, c.y + 3, floori(under.z) + dz, Blocks.AIR)
	return ""

func test_slime_hops_and_splits() -> String:
	_reset(0.0)
	var s := mm.spawn("slime", _at(6, 0))
	var peak := 0.0
	var y0 := s.body.pos.y
	# an idle slime may stand still for a random while before it starts hopping: allow 10 s
	for i in 600:
		mm.tick(DT)
		peak = maxf(peak, s.body.pos.y - y0)
		if peak >= 0.5: break
	if peak < 0.5: return "slime never hopped (peak %.2f)" % peak
	var before := mm.mobs.size()
	mm.hit(s, 100.0, player.position, false)
	var small := mm.mobs.size() - before
	if small < 2 or small > 3: return "split into %d" % small
	for m in mm.mobs:
		if m != s and (m.size != 1 or m.body.height > 0.5): return "child slime not small"
	if not drops.is_empty(): return "a big slime dropped bog jelly"
	var kid: Mob = mm.mobs[mm.mobs.size() - 1]
	mm.hit(kid, 100.0, player.position, false)
	return ""

func test_spider_climbs_a_wall() -> String:
	_reset(0.0)
	# a 3-high wall between the spider and the player
	for dz in range(-3, 4):
		for y in range(1, 4):
			world.set_block(c.x + 3, c.y + y, c.z + dz, Blocks.STONE)
	var sp := mm.spawn("spider", _at(7, 0))
	sp.angry = 30.0                  # provoked: it hunts you even without seeing you
	var top := {"y": 0.0}
	var got := _run(12.0, func():
		top.y = maxf(top.y, sp.body.pos.y)
		return not damage.is_empty())
	for dz in range(-3, 4):
		for y in range(1, 4):
			world.set_block(c.x + 3, c.y + y, c.z + dz, Blocks.AIR)
	if top.y < c.y + 3.5: return "spider never climbed (top %.1f)" % top.y
	if not got: return "spider didn't reach the player"
	return ""

func test_light_estimate() -> String:
	var x := c.x + 4
	var z := c.z - 4
	if MobLight.sky(world, x, c.y + 1, z) != 15: return "open platform not sky 15"
	world.set_block(x, c.y + 2, z, Blocks.TORCH)
	var b := MobLight.block(world, x + 1, c.y + 2, z)
	world.set_block(x, c.y + 2, z, Blocks.AIR)
	if b != Blocks.emit[Blocks.TORCH] - 1: return "torch light next to it: %d" % b
	var edge := MobLight.sky(world, c.x + R, c.y - 2, c.z)
	if edge != 14: return "under the platform edge: sky %d, wanted 14" % edge
	if MobLight.sky(world, c.x, c.y - 2, c.z) != 0: return "deep under the platform should be dark"
	return ""

## what lies under a branch isn't black at noon (a trophy was); deep under a roof it's as dark as ever
func test_light_for_things() -> String:
	var at := Vector3(c.x + 4.5, c.y + 1.2, c.z - 3.5)
	var was := world.get_block(c.x + 4, c.y + 7, c.z - 4)
	world.set_block(c.x + 4, c.y + 7, c.z - 4, Blocks.LOG)
	var rough := world.approx_light(at).x
	var seen := world.light_for_things(at).x
	world.set_block(c.x + 4, c.y + 7, c.z - 4, was)
	if rough > 2.0: return "nothing to show: %.0f" % rough
	if seen != 14.0: return "under a branch: %.0f, wanted 14" % seen
	var deep := Vector3(c.x + 0.5, c.y - 3.5, c.z + 0.5)
	if world.light_for_things(deep) != world.approx_light(deep): return "deep under the platform it changed: %s, was %s" % [world.light_for_things(deep), world.approx_light(deep)]
	return ""

func test_tick_cost() -> String:
	_reset(0.0)
	for i in 40:
		mm.spawn(["pig", "cow", "sheep", "zombie", "skeleton", "spider", "slime"][i % 7], _at((i % 8) * 2.0 - 7.0, (i / 8) * 3.0 - 7.0))
	_run(1.0)
	var t0 := Time.get_ticks_usec()
	_run(2.0)
	var per := float(Time.get_ticks_usec() - t0) / 120.0 / 1000.0
	print("    %d mobs: %.3f ms per tick" % [mm.mobs.size(), per])
	if per > 4.0: return "too slow: %.2f ms per tick for %d mobs" % [per, mm.mobs.size()]
	return ""

## a skeleton's bones lie a few seconds; what it drops is there at once, and other bodies go as soon as ever
func test_the_bones_lie_a_while() -> String:
	mm.clear()
	var m := mm.spawn("skeleton", _at(0, -5))
	var z := mm.spawn("pig", _at(3, -5))
	if m == null or z == null: return "they don't spawn"
	for i in 30: mm.tick(DT)
	mm.kill(m, true)
	mm.kill(z, true)
	for i in int(2.0 / DT): mm.tick(DT)
	if z in mm.mobs: return "the pig is still there"
	if not m in mm.mobs: return "the bones are gone after 2 s"
	if m.alive(): return "it's alive"
	for i in int(3.0 / DT): mm.tick(DT)
	return "" if not m in mm.mobs else "the bones never go"

## with a wall beside it, what it leaves could start in the stone, and came out on top of the wall
func test_loot_stays_out_of_walls() -> String:
	_reset()
	for y in 4: world.set_block(c.x + 1, c.y + 1 + y, c.z, Blocks.STONE)
	var bad := ""
	for i in 60:
		var m := mm.spawn("cow", _at(0.05, 0))
		mm.kill(m, true)
	for d in drops:
		var p: Vector3 = d.pos
		if world.is_solid(floori(p.x + 0.12), floori(p.y), floori(p.z)): bad = "loot at %s, in the wall" % p
	for y in 4: world.set_block(c.x + 1, c.y + 1 + y, c.z, Blocks.AIR)
	if drops.size() < 60: return "only %d things from 60 cows" % drops.size()
	return bad

## what a boss leaves comes straight to you: at your feet it had time to roll off a ledge, or into the Emberdeep's lava
func test_boss_loot_comes_to_you() -> String:
	_reset()
	for t in ["thornback", "warden", "knight"]:      # (the Tyrant gets his own brain only in the Emberdeep: docs/qa/tyrant_heart.gd)
		drops.clear()
		var m := mm.spawn(t, _at(6, 0))
		if m == null: return "no %s" % t
		mm.kill(m, true)
		if drops.is_empty(): return "the %s left nothing" % t
		for d in drops:
			if (d.pos as Vector3).distance_to(player.position + Vector3(0, 0.5, 0)) > 0.01 or float(d.get("delay", 0.4)) > 0.0: return "%s: loot at %s after %s s" % [t, d.pos, d.get("delay", 0.4)]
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
