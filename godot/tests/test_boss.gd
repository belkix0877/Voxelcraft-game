extends RefCounted
## The dimensions' creatures, driven by MobManager.tick() at 60 Hz in a real Emberdeep world on a stone
## platform in the air: imps fly at head height and set you alight; stalkers blink to you and away when
## struck; fireballs and void orbs burst and hurt; the Cinder Tyrant hovers, throws fireballs, calls imps,
## enrages and drops its loot at your feet; the Void Wyrm's body follows its head and can be struck;
## the Skyreach and Emberdeep spawn groups.

const DT := 1.0 / 60.0
const R := 10

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var c := Vector3i.ZERO
var damage: Array = []
var drops: Array = []
var _saved_info := {}

func setup(t: SceneTree) -> void:
	tree = t
	Dims.register_mobs()
	_saved_info = Game.world_info
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	world = VoxelWorld.new(5150)
	world.gen = Dims.make_gen(Dims.EMBER, 5150)
	world.render_distance = 3
	tree.root.add_child(world)
	var spawn := world.gen.find_spawn()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(spawn, 50.0)
		await tree.process_frame
		var ready := true
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				if not world.is_ready_at(floori(spawn.x) + dx * 16, floori(spawn.z) + dz * 16): ready = false
		if ready: break
	var cx := floori(spawn.x)
	var cz := floori(spawn.z)
	var h := 110
	c = Vector3i(cx, h, cz)
	for z in range(cz - R - 2, cz + R + 3):
		for x in range(cx - R - 2, cx + R + 3):
			for y in range(h - 2, h + 10):
				var inside := absi(x - cx) <= R and absi(z - cz) <= R
				world.set_block(x, y, z, Blocks.STONE if inside and y == h else Blocks.AIR)
	player = Player.new()           # not in the tree: a stationary target
	player.world = world
	player.position = _at(0, 0)
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	Events.on("player_damage", func(d): damage.append(d))
	Events.on("spawn_drop", func(d): drops.append(d))

func _at(dx: float, dz: float, dy := 0.0) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + 1 + dy, c.z + 0.5 + dz)

func _reset() -> void:
	mm.clear()
	damage.clear()
	drops.clear()
	Game.daylight = 0.45
	player.creative = false
	player.position = _at(0, 0)

func _run(seconds: float, until := Callable()) -> bool:
	for i in int(seconds / DT):
		mm.tick(DT)
		if until.is_valid() and until.call():
			return true
	return false

func _hd(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func test_imp_flies_and_ignites() -> String:
	_reset()
	var imp := mm.spawn("imp", _at(7, 0, 1.5))
	if imp == null: return "couldn't spawn an imp"
	if imp.get_script() != MobManager.TYPE_SCRIPTS["imp"]: return "the imp has no brain of its own"
	var hit := _run(10.0, func(): return not damage.is_empty())
	if not hit: return "the imp never struck (at %s, player %s)" % [imp.body.pos, player.position]
	if not damage[0].has("fire"): return "the imp's blow didn't set you alight: %s" % damage[0]
	# it flies: hovering about a block above your feet, never landing on the platform
	if imp.body.pos.y < c.y + 1.6: return "the imp isn't flying (y %.2f, floor %d)" % [imp.body.pos.y, c.y + 1]
	# with nobody to hunt (creative) it doesn't drop out of the air
	player.creative = false
	player.position = _at(0, 0)
	var y0 := imp.body.pos.y
	player.creative = true
	_run(3.0)
	if imp.body.pos.y < y0 - 1.5: return "an idle imp fell from %.1f to %.1f" % [y0, imp.body.pos.y]
	return ""

func test_stalker_blinks() -> String:
	_reset()
	var s := mm.spawn("stalker", _at(9.5, 9.5))
	if s == null: return "couldn't spawn a stalker"
	var start := s.body.pos
	var came := _run(12.0, func(): return _hd(s.body.pos, player.position) < 4.0)
	if not came: return "the stalker never closed in (at %s)" % s.body.pos
	# struck: it blinks away (9 blocks out, if there's ground: the platform reaches 10)
	# (by chance, two or three tries a blow: ten blows without one is about one in a million)
	var moved := false
	for i in 10:
		var before := s.body.pos
		mm.hit(s, 1.0, player.position, false)
		_run(0.1)
		if s.body.pos.distance_to(before) > 3.0:
			moved = true
			break
		_run(1.0)
	if not moved: return "the stalker didn't blink away when struck (from %s)" % start
	return ""

## while it's only feathers nothing can touch it, and it doesn't strike until it has unfolded and you've had time to see it
func test_stalker_gust_is_fair() -> String:
	_reset()
	var s: Mob = mm.spawn("stalker", _at(6, 6))
	if s == null: return "couldn't spawn a stalker"
	_run(0.1)
	s.gust = 0.0
	s.attack_cd = 0.0
	var went := false
	for i in 40:
		if s.blink(mm.ctx):
			went = true
			break
	if not went: return "no gust in 40 tries"
	if not s.hit_boxes().is_empty(): return "it can be struck while it's only feathers"
	var at := s.body.pos
	# you stand right where it lands: still no blow until it's unfolded, and a moment after
	player.position = at + Vector3(0.9, 0, 0)
	damage.clear()
	var ready: float = Stalker.FLY + Stalker.UNFOLD + Stalker.READY
	_run(Stalker.FLY + 0.05)
	if s.hit_boxes().is_empty(): return "it can't be struck once it's there"
	if Vector2(s.body.pos.x - at.x, s.body.pos.z - at.z).length() > 0.2: return "it walked off before it had unfolded"
	_run(ready - Stalker.FLY - 0.15)
	if not damage.is_empty(): return "it struck %.2f s after it set off" % ready
	if not _run(3.0, func(): return not damage.is_empty()): return "it never struck"
	return ""

func test_fireball_and_orb() -> String:
	_reset()
	var eye := player.eye_position()
	Bolt.shoot(mm, "fire", eye + Vector3(6, 0, 0), eye, 12.0, 4.5)
	if not (mm.arrows[-1] is Bolt): return "no bolt in flight"
	_run(1.5, func(): return not damage.is_empty())
	if damage.is_empty(): return "the fireball never hurt"
	if float(damage[0].amount) <= 0.0 or float(damage[0].amount) > 4.5: return "fireball damage %s" % damage[0].amount
	if not damage[0].has("fire"): return "the fireball didn't burn"
	if mm.arrows.size() != 0: return "the fireball didn't burst"
	damage.clear()
	# a void orb fired wide curves in
	Bolt.shoot(mm, "orb", eye + Vector3(7, 2, 3), eye + Vector3(0, 0, 1.5), 11.0, 5.0)   # would pass 1.6 from your chest flying straight
	_run(3.0, func(): return not damage.is_empty())
	if damage.is_empty(): return "the void orb never found its mark"
	if damage[0].has("fire"): return "void orbs don't burn"
	return ""

func test_tyrant_fight() -> String:
	_reset()
	var t = mm.spawn("tyrant", _at(6, 0, 1))
	if t == null: t = mm._spawn_saved("tyrant", _at(6, 0, 1))
	if t == null: return "couldn't spawn the Tyrant"
	var bolts := 0
	var imps := 0
	for i in int(9.5 / DT):
		var before := mm.arrows.size()
		mm.tick(DT)
		if mm.arrows.size() > before: bolts += mm.arrows.size() - before
		player.position = _at(0, 0)   # stand still
	for m in mm.mobs:
		if m.type == "imp": imps += 1
	print("  tyrant: %d fireballs, %d imps called, hovering at %.1f above you, %d hits on you" % [bolts, imps, t.body.pos.y - player.position.y, damage.size()])
	if bolts < 2: return "the Tyrant threw %d fireballs in 9 s" % bolts
	if imps < 2: return "the Tyrant called %d imps" % imps
	var above: float = t.body.pos.y - player.position.y
	if above < 2.0 or above > 5.0: return "the Tyrant hovers %.1f above you" % above
	if _hd(t.body.pos, player.position) < 4.0 or _hd(t.body.pos, player.position) > 12.0: return "the Tyrant keeps %.1f away" % _hd(t.body.pos, player.position)
	if bool(t.enraged): return "enraged at full health"
	t.hp = t.max_hp * 0.45
	_run(0.1)
	if not bool(t.enraged): return "not enraged below half health"
	# enraged, it slams down near you
	var slammed := _run(14.0, func(): return t.boss_state == "slam_down")
	if not slammed: return "the enraged Tyrant never slammed"
	_run(2.0)
	# kill it: its spoils at your feet
	drops.clear()
	mm.hit(t, 10000.0, player.position, false)
	var ids := {}
	for d in drops:
		ids[int(d.id)] = int(ids.get(int(d.id), 0)) + int(d.count)
		if _hd(d.pos, player.position) > 1.5: return "loot landed %.1f blocks from you" % _hd(d.pos, player.position)
	for k in ["TYRANT_HEART", "AETHER_INGOT", "EMBER_SHARD", "AMBER"]:
		var id := int(Data.item_ids.get(k, Data.block_ids.get(k, -1)))
		if not ids.has(id): return "no %s in the Tyrant's loot (%s)" % [k, ids]
	if int(ids[int(Data.item_ids.TYRANT_HEART)]) != 1: return "%d hearts" % ids[int(Data.item_ids.TYRANT_HEART)]
	_run(1.0)
	if mm.mobs.has(t) and t.body.pos.y > c.y + 50: return "the dead Tyrant floats"
	return ""

## the death tip says "run": the shockwave reaches 4 blocks, so a sprint from the moment it rises gets you clear
## under a slam you're hit once: his own blow doesn't land in the same instant
func test_tyrant_slam_hits_once() -> String:
	_reset()
	var t = mm._spawn_saved("tyrant", _at(0, 0))
	if t == null: return "couldn't spawn the Tyrant"
	_run(0.05)
	t.body.pos = _at(0, 0)
	player.position = _at(1.0, 0)
	mm.ctx.feet = player.position
	t.attack_cd = 0.0
	damage.clear()
	t._land(mm.ctx)
	_run(0.5)
	return "" if damage.size() == 1 else "%d hits from one slam: %s" % [damage.size(), damage]

func test_tyrant_slam_reach() -> String:
	for far in [3.6, 4.4]:
		_reset()
		var t = mm._spawn_saved("tyrant", _at(0, 0))
		if t == null: return "couldn't spawn the Tyrant"
		_run(0.05)
		damage.clear()
		t.body.pos = _at(0, 0)
		player.position = _at(far, 0)
		mm.ctx.feet = player.position
		t._land(mm.ctx)
		var crushed := damage.any(func(d): return "crushed" in String(d.get("cause", "")))
		if crushed != (far < 4.0): return "%.1f blocks from the slam: crushed %s" % [far, crushed]
	player.position = _at(0, 0)
	return ""

## at two thirds and at one third of its health its plates shut: little gets through, it calls imps, rises and slams, and
## throws nothing; a burst past both marks shuts them once, and again only after it has been open a while
func test_tyrant_shuts_its_plates() -> String:
	_reset()
	var t = mm._spawn_saved("tyrant", _at(6, 0, 1))
	if t == null: return "couldn't spawn the Tyrant"
	var stand := func() -> void: player.position = _at(0, 0)
	stand.call()
	_run(0.2)
	mm.hit(t, 90.0, player.position, false)
	_run(0.2)
	if t.shut_t > 0.0 or t.hp != 210.0: return "at 210 of 300 it has shut its plates (%.0f)" % t.hp
	mm.hit(t, 130.0, player.position, false)           # past both marks at once
	_run(0.1)
	if t.shut_t <= 0.0 or t.boss_state != "slam_up": return "past two thirds it goes on as before"
	var before: float = t.hp
	mm.hit(t, 20.0, player.position, false, 1.6)       # a shot (it has a push of its own)
	if absf(before - t.hp - 20.0 * t.GETS_IN) > 0.01: return "%.1f of a shot's 20 got through shut plates" % (before - t.hp)
	_run(DT)
	if t.hurt > 0.0: return "it flinched at a shot that glanced off"
	mm.hit(t, 5.0, player.position, false)
	if absf(before - t.hp - 20.0 * t.GETS_IN - 5.0) > 0.01: return "a blade doesn't get between the plates"
	var thrown := 0
	var slammed := false
	for i in int((t.SHUT - 0.3) / DT):
		var n := mm.arrows.size()
		mm.tick(DT)
		thrown += maxi(0, mm.arrows.size() - n)
		slammed = slammed or t.boss_state == "slam_down"
		if i == int(0.6 / DT):
			await tree.process_frame
			await tree.process_frame
			var dark = t.model.mat.get_shader_parameter("cooled")
			if t.closed < 1.0 or dark == null or float(dark) < 0.98: return "it doesn't look shut: %.2f, its magma %s" % [t.closed, dark]
	if thrown > 0: return "it threw %d fireballs with folded arms" % thrown
	if not slammed: return "it never slammed"
	if not mm.mobs.any(func(m): return m.type == "imp"): return "it called nobody"
	if t.shut_t <= 0.0: return "open too soon"
	_run(0.4)
	if t.shut_t > 0.0 or t.shuts != 1: return "it's still shut"
	before = t.hp
	mm.hit(t, 1.0, player.position, false)
	if absf(before - t.hp - 1.0) > 0.01: return "open again, it takes %.2f of 1" % (before - t.hp)
	_run(t.OPEN_LEAST - 1.0)
	if t.shut_t > 0.0 or t.closed > 0.0: return "shut twice in a row"
	# saved with its plates shut, it's open when you come back, and this one is spent
	if not _run(8.0, func(): return t.shut_t > 0.0): return "it never shut a second time"
	var again = mm._spawn_saved("tyrant", _at(-6, 0, 1))
	again.restore(t.save())
	if again.shuts != 2 or again.shut_t > 0.0 or again.closed > 0.0: return "saved shut, it isn't open: %d" % again.shuts
	# and one saved by an older version keeps the marks still ahead of it
	for hp in {300.0: 0, 150.0: 1, 60.0: 2}:
		var d: Dictionary = t.save()
		d.hp = hp
		d.erase("shuts")
		again.restore(d)
		if again.shuts != {300.0: 0, 150.0: 1, 60.0: 2}[hp]: return "an old one with %.0f left counts %d" % [hp, again.shuts]
	return ""

func test_tyrant_imps_are_capped_and_room_is_found() -> String:
	_reset()
	var t = mm.spawn("tyrant", _at(6, 0, 1))
	if t == null: t = mm._spawn_saved("tyrant", _at(6, 0, 1))
	if t == null: return "couldn't spawn the Tyrant"
	t.enraged = true
	var most := 0
	for i in int(60.0 / DT):
		mm.tick(DT)
		player.position = _at(0, 0)
		var n := 0
		for m in mm.mobs:
			if m.type == "imp" and m.alive(): n += 1
		most = maxi(most, n)
	if most > t.MAX_IMPS: return "%d imps alive at once (cap %d)" % [most, t.MAX_IMPS]
	if most < 3: return "only %d imps called in a minute" % most
	# the effigy's spot: open platform yes; a block in the way no
	if Dimensions.tyrant_room(world, c.x, c.y + 1, c.z) != c.y + 1: return "no room found on the open platform"
	world.set_block(c.x + 1, c.y + 2, c.z, Blocks.STONE)
	var y := Dimensions.tyrant_room(world, c.x, c.y + 1, c.z)
	world.set_block(c.x + 1, c.y + 2, c.z, Blocks.AIR)
	if y == c.y + 1: return "a blocked space counted as room"
	return ""

func test_wyrm_body_follows_and_can_be_struck() -> String:
	_reset()
	var w = mm._spawn_saved("wyrm", Vector3(c.x + 20, c.y + 6, c.z))
	if w == null: return "couldn't spawn the wyrm"
	if w.segs.size() != 13: return "%d body segments" % w.segs.size()
	if w.seg_models.size() != 13: return "%d segment models" % w.seg_models.size()
	_run(4.0)
	# segments trail the head about 1.3 apart
	var prev: Vector3 = w.body.pos + Vector3(0, 0.8, 0)
	for i in w.segs.size():
		var d: float = prev.distance_to(w.segs[i])
		if d > 2.2: return "segment %d is %.2f from the one in front" % [i, d]
		prev = w.segs[i]
	if w.segs[0].distance_to(w.segs[12]) < 6.0: return "the body is bunched up"
	# a blow on a body segment hurts the wyrm
	var seg: Vector3 = w.segs[6]
	var from := seg + Vector3(0, 0, -3)
	var r := mm.raycast(from, Vector3(0, 0, 1), 5.0)
	if r.is_empty() or r.mob != w: return "a ray at body segment 6 missed the wyrm"
	var hp0: float = w.hp
	mm.hit(w, 10.0, from, false)
	if w.hp >= hp0: return "striking the body did nothing"
	# an arrow into the tail hurts it too
	var tail: Vector3 = w.segs[10]
	var a := Arrow.new(tail, Vector3(0, 0, 20), "player", 4.0)
	hp0 = w.hp
	if not mm.arrow_hits_mob(a): return "an arrow passed through the tail"
	if w.hp >= hp0: return "the arrow in the tail did nothing"
	# its orbit takes it around the home island, high up
	var goal_y := (52.0 - 4.0) * Dims.VS
	_run(8.0)
	if w.body.pos.y < goal_y - 15.0 and w.boss_state == "circle": return "the wyrm circles too low (%.1f)" % w.body.pos.y
	return ""

## its dive can be got out of: bitten if you stand or run straight away from it, missed if you run aside (once it's enraged: sprint)
func test_wyrm_dive_can_be_dodged() -> String:
	for how: Array in [["stand", 0.0, false, true], ["away", 4.3, false, true], ["aside", 4.3, false, false], ["aside", 5.6, true, false]]:
		for from: Vector3 in [Vector3(28, 18, 0), Vector3(-20, 24, 20)]:
			_reset()
			var w = mm._spawn_saved("wyrm", player.position + from)
			if w == null: return "couldn't spawn the wyrm"
			w.enraged = how[2]
			w.boss_state = "dive"
			w.st = 3.5
			w.spit_cd = 99.0
			w.dive_cd = 99.0
			var go := Vector3.ZERO
			for i in 60 * 5:
				if go == Vector3.ZERO and w.body.pos.distance_to(player.position) < 14.0:
					var d := Vector3(w.v.x, 0, w.v.z).normalized()
					go = d if how[0] == "away" else Vector3(-d.z, 0, d.x)
				player.position += go * float(how[1]) * DT
				mm.tick(DT)
			if damage.is_empty() == how[3]: return "%s at %.1f, enraged %s, from %s: %s" % [how[0], how[1], how[2], from, "not bitten" if how[3] else "bitten"]
	player.position = _at(0, 0)
	return ""

## an arrow in its open mouth as it dives brings it down beside you; nowhere else, not from a gun, not again at once
func test_wyrm_chokes_on_an_arrow() -> String:
	for what: String in ["mouth", "tail", "gun", "circling", "wary", "void"]:
		_reset()
		player.on_ground = true
		if what == "void":
			player.position = _at(R + 8, 0, -20.0)
			for y in range(c.y - 34, c.y + 5):
				for x in range(-4, 5):
					for z in range(-4, 5): world.set_block(floori(player.position.x) + x, y, floori(player.position.z) + z, Blocks.AIR)
		var w = mm._spawn_saved("wyrm", player.position + Vector3(24, 16, 0))
		if w == null: return "couldn't spawn the wyrm"
		w.boss_state = "circle" if what == "circling" else "dive"
		w.st = 3.5
		w.spit_cd = 99.0
		w.dive_cd = 99.0
		if what == "wary": w.wary = 5.0
		mm.tick(DT)
		mm.tick(DT)
		var head: Vector3 = w.body.pos + Vector3(0, 0.8, 0)
		var hp: float = w.hp
		if what == "gun": mm.hit(w, 6.0, player.position, false)
		elif not mm.arrow_hits_mob(Arrow.new(w.segs[11] if what == "tail" else head, Vector3(20, 10, 0), "player", 6.0)): return "%s: the arrow missed" % what
		var hurt: float = hp - w.hp
		if what in ["tail", "gun", "circling", "wary"]:
			if hurt > 6.01 or w.boss_state in ["fall", "down"]: return "%s: %.1f of harm, and it's in '%s'" % [what, hurt, w.boss_state]
			continue
		if absf(hurt - 6.0 * w.CHOKE) > 0.01: return "%s: an arrow of 6 in its mouth did %.1f" % [what, hurt]
		if what == "void":
			if w.boss_state != "climb": return "nothing to land on, and it's in '%s'" % w.boss_state
			continue
		if w.boss_state != "fall": return "it goes on in '%s'" % w.boss_state
		damage.clear()
		for i in 60 * 3:
			mm.tick(DT)
			if w.boss_state == "down": break
		if w.boss_state != "down": return "it never came down (%s)" % w.boss_state
		var at: Vector3 = w.body.pos
		if at.distance_to(player.position) > 3.6 or at.distance_to(player.position) < 1.5: return "it lies %.1f blocks from you" % at.distance_to(player.position)
		hp = w.hp
		mm.hit(w, 10.0, player.position, false)
		if absf(hp - w.hp - 10.0 * w.WINDED) > 0.01: return "lying there, a blow of 10 did %.1f" % (hp - w.hp)
		_run(w.DOWN_T - 0.5)
		if w.boss_state != "down": return "it got up too soon"
		if w.body.pos.distance_to(at) > 0.01: return "it slid about on the ground"
		if not damage.is_empty(): return "it bit you as it lay there: %s" % str(damage)
		for i in w.segs.size():
			if w.segs[i].y > c.y + 2.0 and _hd(w.segs[i], player.position) < R: return "segment %d hangs %.1f over the ground" % [i, w.segs[i].y - c.y]
		_run(2.0)
		if w.boss_state != "climb" and w.boss_state != "circle": return "it stays in '%s'" % w.boss_state
		if w.body.pos.distance_to(at) < 5.0: return "it hangs about where it fell"      # (here its circle is no higher than this floor)
	player.position = _at(0, 0)
	return ""

## it is only ever fought once a world, so its spoils must not follow you into the void
func test_wyrm_spoils_never_fall_into_the_void() -> String:
	for falling in [false, true]:
		_reset()
		var w = mm._spawn_saved("wyrm", Vector3(c.x + 20, c.y + 6, c.z))
		if w == null: return "couldn't spawn the wyrm"
		player.on_ground = true
		_run(0.2)
		var stood := player.position
		if falling:
			player.on_ground = false
			player.position = _at(R + 8, 0, -20.0)
			for y in range(c.y - 34, c.y - 10):   # nothing under you
				world.set_block(floori(player.position.x), y, floori(player.position.z), Blocks.AIR)
			mm.tick(DT)
		drops.clear()
		mm.hit(w, 10000.0, player.position, false)
		if drops.is_empty(): return "the Wyrm dropped nothing"
		for d in drops:
			if _hd(d.pos, stood) > 1.5 or absf(d.pos.y - stood.y) > 2.5:
				return "falling %s: spoils at %s, you last stood at %s" % [falling, d.pos, stood]
	player.position = _at(0, 0)
	return ""

func test_spawn_groups_per_dimension() -> String:
	_reset()
	var sp := Spawner.new()
	var groups := {}
	for g: Dictionary in sp.rules.get("groups", []):
		for d in g.get("dims", []):
			if not groups.has(d): groups[d] = []
			for pair in g.get("types", []):
				groups[d].append(String(pair[0]))
	if not groups.get("ember", []).has("imp"): return "no imps in the Emberdeep groups"
	if not groups.get("sky", []).has("stalker"): return "no stalkers in the Skyreach groups"
	# the spawner fills the Emberdeep around the platform with its creatures
	mm.spawner.dim = Dims.EMBER
	mm.spawning = true
	player.position = _at(0, 0)
	_run(4.0)
	mm.spawning = false
	var kinds := {}
	for m in mm.mobs:
		kinds[m.type] = true
	for k in kinds:
		if not ["imp", "skeleton"].has(k): return "a %s spawned in the Emberdeep" % k
	return ""

func test_zz_teardown() -> String:
	mm.clear()
	mm.queue_free()
	world.queue_free()
	player.free()
	Game.world_info = _saved_info
	return ""
