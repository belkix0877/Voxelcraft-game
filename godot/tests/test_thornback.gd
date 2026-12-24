extends RefCounted
## The Thornback, the mid-game boss (entities/thornback.gd, world/progression.gd): its data and model, the charge
## (stand still and it runs you down; step aside and it skids to a stop, winded and open to harder blows), the
## bramble ring (on the band hurts, inside or outside is safe, it withers), shedding its bark at half health (plates
## hidden, every blow then staggers it), the Bramble Horn (Overworld only, after the Knight, one at a time, used up),
## the meadow blooming when it falls, and Thornhide armour from its tusks (four pieces whose thorns prick a creature
## that strikes you), and the Bramble Hedge block that slows and pricks hostile creatures. Same raised stone platform as test_echo.gd.

const DT := 1.0 / 60.0
const R := 14
const RING_R := 4.5        # Thornback.RING_R

class FakeDims extends RefCounted:
	var dim := "over"
	var beaten := {}
	var mm: MobManager
	func bosses_beaten() -> Dictionary:
		return beaten
	func spawn_boss(type: String, pos: Vector3) -> Mob:
		return mm.spawn(type, pos)

class FakeMain extends Node:
	var player: Player
	var world: VoxelWorld
	var mobs: MobManager
	var dims: FakeDims
	var progression: Progression

class FakeIx extends RefCounted:
	var inv: Inventory
	var selected := 0

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var fake: FakeMain
var pr: Progression
var c := Vector3i.ZERO
var hurts: Array = []
var toasts: Array = []
var _saved_info := {}
var _saved_state := 0

func _on_damage(d: Dictionary) -> void:
	hurts.append(d)

func _on_toast(d: Dictionary) -> void:
	toasts.append(String(d.get("text", "")))

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	_saved_state = Game.state
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	world = VoxelWorld.new(4245)
	world.render_distance = 3
	tree.root.add_child(world)
	var spawn := world.gen.find_spawn()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(spawn, 50.0)
		await tree.process_frame
		if _ready_around(spawn, 3):
			break
	var cx := floori(spawn.x) + 20
	var cz := floori(spawn.z)
	var top := 0
	for z in range(cz - R - 2, cz + R + 3):
		for x in range(cx - R - 2, cx + R + 3):
			top = maxi(top, Spawner.ground_y(world, x, z))
	var h := mini(top + 7, Blocks.CH - 12)
	c = Vector3i(cx, h, cz)
	_platform(Blocks.STONE)
	player = Player.new()           # not in the tree: a stationary target
	player.position = _at(0, 0)
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	fake = FakeMain.new()
	fake.player = player
	fake.world = world
	fake.mobs = mm
	fake.dims = FakeDims.new()
	fake.dims.mm = mm
	pr = Progression.new()
	pr.setup(fake)
	fake.progression = pr
	Events.on("player_damage", _on_damage)
	Events.on("toast", _on_toast)

func _platform(floor_id: int) -> void:
	for z in range(c.z - R - 2, c.z + R + 3):
		for x in range(c.x - R - 2, c.x + R + 3):
			for y in range(c.y - 6, c.y + 8):
				var inside := absi(x - c.x) <= R and absi(z - c.z) <= R
				world.set_block(x, y, z, floor_id if inside and y == c.y else Blocks.AIR)

func _ready_around(p: Vector3, r: int) -> bool:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if not world.is_ready_at(floori(p.x) + dx * 16, floori(p.z) + dz * 16):
				return false
	return true

func _at(dx: float, dz: float) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + 1, c.z + 0.5 + dz)

func _reset() -> void:
	mm.clear()
	mm.spawning = false
	hurts.clear()
	toasts.clear()
	Game.world_info.erase("progress")
	Game.state = Game.State.PLAYING
	Game.daylight = 1.0
	player.creative = false
	player.position = _at(0, 0)
	fake.dims.dim = "over"
	fake.dims.beaten = {}
	_platform(Blocks.STONE)

func _run(seconds: float, until := Callable()) -> bool:
	for i in int(seconds / DT):
		mm.tick(DT)
		if until.is_valid() and until.call():
			return true
	return false

func _boss(at: Vector3) -> Mob:
	var m := mm.spawn("thornback", at)
	return m

func test_data_and_model() -> String:
	var ids: Dictionary = Data.item_ids
	if int(ids.get("BRAMBLE_HORN", 0)) != 204 or int(ids.get("BOAR_TUSK", 0)) != 205: return "item ids"
	if not Data.items.has(204) and not Data.items.has("204"): return "no Bramble Horn item"
	var found := false
	for r in Data.recipes:
		if int(r.out[0]) == 204:
			found = true
	if not found: return "no Bramble Horn recipe"
	var def: Dictionary = MobManager.defs().get("thornback", {})
	if def.is_empty() or not bool(def.get("boss", false)): return "no boss def"
	if not MobModel.has_model("thornback"): return "no model"
	var plates := false
	for p in MobModel.characters().geo.thornback:
		if bool(p.get("wool", false)):
			plates = true
	if not plates: return "the bark plates aren't a part it can shed"
	if not Progression.CHAIN.has("thornback"): return "not in the chain"
	return ""

func test_standing_still_gets_you_run_down() -> String:
	_reset()
	var tb = _boss(_at(0, -10))
	if tb == null: return "no Thornback"
	tb.gore_cd = 99.0
	tb.stamp_cd = 99.0
	tb.charge_cd = 0.0
	player.position = _at(0, 2)
	if not _run(3.0, func(): return tb.mode == "charge"): return "it never charged (mode %s)" % tb.mode
	if not _run(3.0, func(): return not hurts.is_empty()): return "the charge never hit you"
	if String(hurts[0].cause) != "The Thornback ran you down.": return "cause: %s" % hurts[0].cause
	return ""

func test_stepping_aside_winds_it() -> String:
	_reset()
	var tb = _boss(_at(0, -10))
	tb.gore_cd = 99.0
	tb.stamp_cd = 99.0
	tb.charge_cd = 0.0
	player.position = _at(0, 2)
	if not _run(3.0, func(): return tb.mode == "charge"): return "it never charged"
	player.position = _at(6, 2)      # sidestep as it starts its run
	if not _run(3.0, func(): return tb.mode == "winded"): return "it never got winded (mode %s)" % tb.mode
	if not hurts.is_empty(): return "it hit you anyway"
	if absf(tb.damage_taken(player.position) - 1.6) > 0.01: return "winded, blows should land harder"
	if not _run(2.5, func(): return tb.mode != "winded"): return "it stayed winded"
	return ""

func test_bramble_ring() -> String:
	_reset()
	var tb = _boss(_at(0, 0))
	tb.gore_cd = 99.0
	tb.charge_cd = 99.0
	tb.stamp_cd = 0.0
	player.position = _at(0, RING_R)          # on the band
	if not _run(3.0, func(): return not tb.ring.is_empty()): return "it never stamped"
	if hurts.is_empty() or String(hurts.back().cause).find("brambles") < 0: return "the band didn't hurt you"
	player.position = _at(0, 1.6)                # inside the ring
	hurts.clear()
	tb.stamp_cd = 99.0
	_run(2.0)
	for h in hurts:
		if String(h.cause).find("brambles") >= 0: return "inside the ring still hurt"
	if not tb.on_ring(Vector3(float(tb.ring.x), float(tb.ring.y), float(tb.ring.z) + RING_R)): return "on_ring"
	if tb.on_ring(Vector3(float(tb.ring.x), float(tb.ring.y), float(tb.ring.z) + RING_R + 3.0)): return "outside counted as on it"
	if not _run(10.0, func(): return tb.ring.is_empty()): return "the brambles never withered"
	return ""

func test_shed_at_half_health() -> String:
	_reset()
	var tb = _boss(_at(0, -5))
	tb.charge_cd = 99.0
	tb.stamp_cd = 99.0
	tb.gore_cd = 99.0
	tb.hp = tb.max_hp * 0.45
	if not _run(1.0, func(): return tb.mode == "shed"): return "it didn't rear to shed"
	if not _run(2.0, func(): return tb.shed): return "it never shed"
	if not tb.sheared: return "the plates are still showing"
	if absf(tb.damage_taken(player.position) - 1.0) > 0.01: return "shed, blows should land in full"
	_run(0.1)
	mm.hit(tb, 1.0, player.position, false)
	if not _run(0.3, func(): return tb.mode == "stagger"): return "a blow didn't stagger it (mode %s)" % tb.mode
	var d: Dictionary = tb.save()
	if not bool(d.get("shed", false)): return "shed isn't saved"
	return ""

func test_horn() -> String:
	_reset()
	var ix := FakeIx.new()
	ix.inv = Inventory.new()
	ix.inv.slots[0] = Items.mk_stack(204, 1)
	player.position = _at(0, 0)
	player.yaw = 0.0
	player.pitch = 0.0
	var gen := world.gen_version
	world.gen_version = 2
	var early := pr.use_horn(ix)
	world.gen_version = gen
	if early != null: return "it came before the Knight fell"
	if ix.inv.slots[0] == null: return "a failed call used the horn up"
	fake.dims.beaten = {"knight": true}
	fake.dims.dim = "ember"
	if pr.use_horn(ix) != null: return "it came in the Emberdeep"
	fake.dims.dim = "over"
	var tb := pr.use_horn(ix)
	if tb == null: return "it didn't come (%s)" % (toasts.back() if not toasts.is_empty() else "no toast")
	var d := Vector2(tb.body.pos.x - player.position.x, tb.body.pos.z - player.position.z).length()
	if d < 7.5 or d > 14.5: return "it came %.1f blocks away" % d
	if ix.inv.slots[0] != null: return "the horn wasn't used up"
	ix.inv.slots[0] = Items.mk_stack(204, 1)
	if pr.use_horn(ix) != null: return "a second one came while the first is alive"
	# a world from before the Barrows has no Knight: the horn alone calls it
	_reset()
	fake.dims.beaten = {}
	world.gen_version = 1
	var old := pr.use_horn(ix)
	world.gen_version = gen
	if old == null: return "in a world without Barrows nothing can ever call it"
	return ""

func test_meadow_blooms_when_it_falls() -> String:
	_reset()
	_platform(int(Data.block_ids.get("GRASS", 1)))
	# a stone patch in the middle stays bare
	for z in range(c.z - 1, c.z + 2):
		for x in range(c.x - 1, c.x + 2):
			world.set_block(x, c.y, z, Blocks.STONE)
	var n := pr.start_bloom(world, _at(0, 0))
	if n < 50: return "only %d spots to bloom" % n
	# leaving through a portal stops it: the spots belong to the world you left
	pr.clear()
	if pr.crusting() or pr.step_crust(world, 10.0) != 0: return "the bloom goes on after you leave the dimension"
	n = pr.start_bloom(world, _at(0, 0))
	pr.step_crust(world, 0.5)
	var early := _plants(4)
	for i in 160:
		pr.step_crust(world, 0.05)
	var all := _plants(Progression.BLOOM_RADIUS + 1)
	if all < 50: return "only %d plants" % all
	if early > all / 2: return "it didn't spread from the middle out"
	for z in range(c.z - 1, c.z + 2):
		for x in range(c.x - 1, c.x + 2):
			if world.get_block(x, c.y + 1, z) != Blocks.AIR: return "a plant grew on stone"
	return ""

func test_backs_off_then_charges_after_two_gores() -> String:
	_reset()
	var tb = _boss(_at(0, -2.5))
	tb.stamp_cd = 99.0
	tb.charge_cd = 0.5
	tb.gores = 2
	player.position = _at(0, 0.5)
	if not _run(1.0, func(): return tb.mode == "back_off"): return "it didn't back off after two gores (mode %s)" % tb.mode
	if not _run(4.0, func(): return tb.mode == "paw" or tb.mode == "charge"): return "it never pawed for a charge after backing off (mode %s)" % tb.mode
	return ""

func test_rams_a_pillar_you_stand_on() -> String:
	_reset()
	var dirt := int(Data.block_ids.get("DIRT", 3))
	var px := c.x + 2
	var pz := c.z
	for y in range(c.y + 1, c.y + 4):
		world.set_block(px, y, pz, dirt)
	var tb = _boss(_at(-2, 0))
	tb.stamp_cd = 99.0
	tb.charge_cd = 99.0
	player.position = Vector3(px + 0.5, c.y + 4, pz + 0.5)       # on top of the 3-block pillar
	if not _run(6.0, func(): return tb.mode == "ram_paw" or tb.mode == "ram"): return "it never rammed (mode %s, perch %.1f)" % [tb.mode, tb.perch]
	_run(3.0, func(): return world.get_block(px, c.y + 1, pz) == Blocks.AIR)
	var left := 0
	for y in range(c.y + 1, c.y + 4):
		if world.get_block(px, y, pz) != Blocks.AIR:
			left += 1
	if left == 3: return "the pillar is still whole"
	return ""

## one block up is no refuge: on real ground everything is a step (it used to hop 0.87 of a block, and stand there)
func test_climbs_a_step() -> String:
	_reset()
	for z in range(c.z - R, c.z + R + 1):
		for x in range(c.x + 2, c.x + R + 1):
			world.set_block(x, c.y + 1, z, Blocks.STONE)
	var tb = _boss(_at(-4, 0))
	tb.stamp_cd = 99.0
	tb.charge_cd = 99.0
	player.position = _at(9, 0) + Vector3(0, 1, 0)
	if not _run(6.0, func(): return tb.body.pos.x > c.x + 4.0 and tb.body.pos.y > c.y + 1.9): return "it never got up one block (at %s)" % (tb.body.pos - Vector3(c))
	return ""

## knocked or charged into a deep pool, it swims up and climbs out after you (it used to lie on the bottom)
func test_swims_out_of_a_pool() -> String:
	_reset()
	for z in range(c.z - 3, c.z + 4):
		for x in range(c.x - 1, c.x + 6):
			for y in range(c.y - 3, c.y + 1): world.set_block(x, y, z, Blocks.WATER)
			world.set_block(x, c.y - 4, z, Blocks.STONE)
	var tb = _boss(_at(2, 0) + Vector3(0, -4, 0))
	tb.stamp_cd = 99.0
	tb.charge_cd = 99.0
	player.position = _at(-6, 0)
	if not _run(8.0, func(): return tb.body.pos.x < c.x - 1.0 and tb.body.pos.y > c.y + 0.9): return "still in the pool after 8 s (at %s)" % (tb.body.pos - Vector3(c))
	return ""

## out of its reach, on a tall hard pole or floating in deep water, it goes off and gets its breath; face it and it's back
func test_hiding_doesnt_pay() -> String:
	for where in ["pole", "pool"]:
		_reset()
		if where == "pole":
			for y in range(c.y + 1, c.y + 8): world.set_block(c.x + 4, y, c.z, int(Data.block_ids.IRON_BLOCK))
			player.position = _at(4, 0) + Vector3(0, 7, 0)
		else:
			for z in range(c.z - 4, c.z + 5):
				for x in range(c.x + 2, c.x + R + 1):
					world.set_block(x, c.y, z, Blocks.WATER)
					world.set_block(x, c.y - 1, z, Blocks.WATER)
					world.set_block(x, c.y - 2, z, Blocks.STONE)
			player.position = _at(8, 0) + Vector3(0, -1.4, 0)
		var tb = _boss(_at(-4, 0))
		tb.stamp_cd = 99.0
		tb.hp = 200.0
		if not _run(14.0, func(): return tb.mode == "rest"): return "%s: it never gave up (mode %s, away %.1f)" % [where, tb.mode, tb.away]
		if not hurts.is_empty(): return "%s: it hurt you out of its reach: %s" % [where, hurts[0].cause]
		if toasts.filter(func(t): return t.contains("breath")).size() != 1: return "%s: toasts %s" % [where, toasts]
		var hp0: float = tb.hp
		_run(5.0)
		if tb.hp < hp0 + 15.0: return "%s: it healed %.1f in 5 s" % [where, tb.hp - hp0]
		if world.get_block(floori(tb.body.pos.x), floori(tb.body.pos.y), floori(tb.body.pos.z)) == Blocks.WATER: return "it rests in the water"
		if tb.body.pos.y < c.y + 0.9: return "%s: it left the platform" % where
		player.position = _at(-1, 6)
		if not _run(2.0, func(): return tb.mode != "rest"): return "%s: it went on resting with you in front of it" % where
		hp0 = tb.hp
		_run(1.0)
		if tb.hp > hp0: return "%s: it heals while it fights" % where
	return ""

func test_thornhide_data() -> String:
	var ids: Dictionary = Data.item_ids
	var made := {}
	for key in ["THORNHIDE_HELMET", "THORNHIDE_CHESTPLATE", "THORNHIDE_LEGGINGS", "THORNHIDE_BOOTS"]:
		var id := int(ids.get(key, 0))
		if id == 0: return "no %s" % key
		var a: Dictionary = Items.info(id).get("armor", {})
		if int(a.get("mat", -1)) != 4: return "%s isn't Thornhide (mat 4)" % key
		made[id] = false
	for r in Data.recipes:
		if made.has(int(r.out[0])):
			if not r.key.values().map(func(v): return int(v)).has(int(ids.BOAR_TUSK)): return "a Thornhide recipe without a tusk"
			made[int(r.out[0])] = true
	for id in made:
		if not made[id]: return "no recipe for %d" % id
	var armor: Array = MobModel.characters().armor
	if armor.size() < 5 or (armor[4] as Array).size() != 4: return "no worn look for Thornhide"
	return ""

func test_thornhide_pricks_attackers() -> String:
	_reset()
	var inv := Inventory.new()
	var sv := Survival.new()
	sv.setup(player, inv)
	var z := mm.spawn("zombie", _at(1.2, 0))
	if z == null: return "no zombie"
	_run(0.05)
	var hp0: float = z.hp
	mm.melee(z)                                    # bare: nothing comes back
	if absf(z.hp - hp0) > 0.001: return "no armour, but the zombie got hurt"
	for i in 4:
		var id := 206 + i
		inv.armor[i] = Items.mk_stack(id, 1, 200)
	sv.health = Survival.MAX_HEALTH
	mm.melee(z)
	var lost := hp0 - z.hp
	var thrown: bool = z.kb.length() > 0.01 or z.body.vel.y > 1.0
	Events.off("player_damage", sv._on_damage_event)
	Events.off("player_landed", sv._on_landed)
	Events.off("respawn_requested", sv._on_respawn)
	sv.free()
	if absf(lost - 4 * Survival.THORNS_PER_PIECE) > 0.05: return "a full set pricked it for %.2f" % lost
	if thrown: return "the thorns threw it back like a blow of yours"
	return ""

func test_bramble_hedge() -> String:
	_reset()
	var hedge := int(Data.block_ids.get("BRAMBLE_HEDGE", 0))
	if hedge == 0 or Blocks.solid[hedge] != 0: return "no passable Bramble Hedge block"
	var found := false
	for r in Data.recipes:
		if int(r.out[0]) == hedge:
			found = true
	if not found: return "no hedge recipe"
	var sp = mm.spawn("spider", _at(-6, 0))
	var pig = mm.spawn("pig", _at(6, 0))
	if sp == null or pig == null: return "no spider or pig"
	player.position = _at(0, 12)
	for m in [sp, pig]:
		var b := Vector3i(floori(m.body.pos.x), floori(m.body.pos.y), floori(m.body.pos.z))
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				world.set_block(b.x + dx, b.y, b.z + dz, hedge)   # a patch, so wandering doesn't take it out
	if not sp.in_hedge(): return "the spider isn't in the hedge"
	var s0: float = sp.hp
	var p0: float = pig.hp
	_run(2.0)
	if s0 - sp.hp < 1.0: return "the hedge barely pricked the spider (%.2f)" % (s0 - sp.hp)
	if pig.hp < p0: return "the hedge hurt a pig"
	return ""

func _plants(r: int) -> int:
	var n := 0
	for z in range(c.z - r, c.z + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var b := world.get_block(x, c.y + 1, z)
			if b != Blocks.AIR:
				n += 1
	return n

func test_zz_cleanup() -> String:
	mm.clear()
	mm.queue_free()
	world.shutdown()
	world.queue_free()
	pr.free()
	fake.free()
	player.free()
	Events.off("player_damage", _on_damage)
	Events.off("toast", _on_toast)
	Game.world_info = _saved_info
	Game.state = _saved_state
	Game.daylight = 1.0
	return ""
