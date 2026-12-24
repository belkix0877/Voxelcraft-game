extends RefCounted
## End to end, dimensions (with the main scene): light a basalt frame with the Ember Striker, stand in the
## portal and travel to the Emberdeep, arrive at a portal, come back through it to the first portal, both
## dimensions keep their edits, saving in the Emberdeep and reloading resumes there; the Ember Effigy calls
## the Cinder Tyrant only in the Emberdeep; water boils away there; boss bar events; the Tyrant can be killed and drops its loot
## at your feet; dying in another dimension sends you home. Named zz so it runs after the unit tests.

const GOLD_BLOCK := 59
const DIAMOND_BLOCK := 60

var tree: SceneTree
var main: Node
var info := {}
var bars: Array = []
var drops: Array = []
var portal_o := Vector3i.ZERO         # the overworld portal's bottom-left opening cell
var gold := Vector3i.ZERO             # an edit in the overworld
var diamond := Vector3i.ZERO          # an edit in the Emberdeep

func setup(t: SceneTree) -> void:
	tree = t
	Events.on("boss_bar", func(d): bars.append(d))
	Events.on("spawn_drop", func(d): drops.append(d))

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if cond.call():
			return true
		await tree.physics_frame
	return cond.call()

func _start() -> String:
	Game.play_world(info)
	if not await _until(func(): return Game.state == Game.State.PLAYING, 120.0):
		return "never reached PLAYING"
	await _frames(30)
	main.mobs.spawning = false
	main.mobs.clear()
	return ""

func _travel_done(to: String) -> Callable:
	return func(): return main.dims.dim == to and not main.dims.traveling and Game.state == Game.State.PLAYING

func _hdist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func test_a_portal_travel_and_saves() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	info = Game.create_world("Dims test", "4242", "survival", {"difficulty": "normal", "keep_inventory": false})
	var err: String = await _start()
	if err != "": return err
	var p: Player = main.player
	var w: VoxelWorld = main.world
	var dims: Dimensions = main.dims
	var ix: Interaction = main.interaction
	var inv: Inventory = main.inventory
	if dims == null or dims.dim != Dims.OVER: return "not starting in the overworld"
	# a pad with a 2×3 basalt frame on it, a few blocks east of the player
	var o := Vector3i(floori(p.position.x) + 4, floori(p.position.y) + 1, floori(p.position.z))
	for z in range(o.z - 4, o.z + 5):
		for x in range(o.x - 4, o.x + 6):
			w.set_block(x, o.y - 2, z, Blocks.STONE)
			for y in range(o.y - 1, o.y + 7):
				w.set_block(x, y, z, Blocks.STONE if y == o.y - 1 else Blocks.AIR)
	for i in range(-1, 3):
		for j in range(-1, 4):
			if i == -1 or i == 2 or j == -1 or j == 3:
				w.set_block(o.x + i, o.y + j, o.z, Dims.BASALT)
	portal_o = o
	gold = Vector3i(o.x - 3, o.y, o.z + 3)
	w.set_block(gold.x, gold.y, gold.z, GOLD_BLOCK)
	# light it with the striker
	var striker := int(Data.item_ids.EMBER_STRIKER)
	inv.slots[0] = Items.mk_stack(striker)
	ix.select(0)
	ix.target = {"pos": o + Vector3i(0, -1, 0), "normal": Vector3i(0, 1, 0), "id": Dims.BASALT, "dist": 2.0, "meta": 0}
	if not dims.use_item(ix, inv.slots[0]): return "the striker did nothing"
	if w.get_block(o.x, o.y, o.z) != Dims.EMBER_PORTAL or w.get_block(o.x + 1, o.y + 2, o.z) != Dims.EMBER_PORTAL:
		return "the frame didn't light"
	if int(inv.slots[0].dur) != int(Items.info(striker).dur) - 1: return "the striker didn't wear (%s)" % inv.slots[0]
	# stand in the portal: through to the Emberdeep
	p.position = Vector3(o.x + 1.0, o.y, o.z + 0.5)
	p.vel = Vector3.ZERO
	await _frames(30)
	if dims.in_portal <= 0.0: return "standing in the portal doesn't count (in_portal %.2f)" % dims.in_portal
	if dims.overlay.amount <= 0.0: return "no portal tint"
	if not await _until(_travel_done(Dims.EMBER), 60.0): return "never reached the Emberdeep (dim %s)" % dims.dim
	if not (w.gen is EmberGen): return "the world isn't generating the Emberdeep"
	# no overworld weather here: rain, clouds and thunder stay home
	main.weather.rain = 1.0
	await _frames(3)
	if main.weather.visible_rain() != 0.0: return "it rains in the Emberdeep"
	if main.weather._clouds.visible: return "the overworld's clouds show in the Emberdeep"
	# no sun, moon or night stars in the Emberdeep's sky
	var sky_mat := main.env.environment.sky.sky_material as VoxelSky
	if sky_mat == null: return "the sky isn't a VoxelSky"
	if sky_mat.sun_alpha != 0.0 or sky_mat.moon_alpha != 0.0 or sky_mat.star_alpha != 0.0:
		return "the Emberdeep shows the sun %.2f, moon %.2f or stars %.2f" % [sky_mat.sun_alpha, sky_mat.moon_alpha, sky_mat.star_alpha]
	main.weather.rain = 0.0
	if String(Game.world_info.get("dim", "")) != Dims.EMBER: return "world.json doesn't say ember"
	# only the Skyreach has a void below y 0 (QA: it had an invisible floor); the Emberdeep keeps its bedrock
	if w.void_below or w.get_block(0, -1, 0) != Blocks.BEDROCK: return "the Emberdeep lost its floor"
	var ep := Portals.find_near(w, floori(p.position.x), floori(p.position.z), Dims.EMBER_PORTAL, 4)
	if ep.is_empty(): return "no ember portal next to the arrival at %s" % p.position
	if _hdist(p.position, Vector3(portal_o)) > 8.0: return "arrived %.1f blocks from the overworld portal's x/z" % _hdist(p.position, Vector3(portal_o))
	print("  arrived in the Emberdeep at %s, portal at %s" % [p.position, ep.pos])
	await _frames(20)
	# an edit in the Emberdeep
	diamond = Vector3i(floori(p.position.x) - 3, floori(p.position.y) + 3, floori(p.position.z) - 3)
	w.set_block(diamond.x, diamond.y, diamond.z, DIAMOND_BLOCK)
	# back through the ember portal
	dims.cooldown = 0.0              # (normally: 4 s out of a portal after arriving)
	var epp: Vector3i = ep.pos
	p.position = Vector3(epp.x + 0.5, epp.y, epp.z + 0.5)
	p.vel = Vector3.ZERO
	if not await _until(_travel_done(Dims.OVER), 60.0): return "never came back to the overworld"
	if _hdist(p.position, Vector3(portal_o) + Vector3(1, 0, 0.5)) > 4.0: return "came back %.1f blocks from the first portal" % _hdist(p.position, Vector3(portal_o))
	if w.get_block(gold.x, gold.y, gold.z) != GOLD_BLOCK: return "the overworld lost its edit"
	if w.get_block(o.x, o.y, o.z) != Dims.EMBER_PORTAL: return "the overworld portal is gone"
	if not (w.gen is WorldGen) or w.gen is EmberGen: return "not generating the overworld"
	# the overworld's sun comes back (at night: the moon)
	await _frames(3)
	if sky_mat.sun_alpha <= 0.0 or sky_mat.moon_alpha <= 0.0: return "no sun or moon back in the overworld"
	# and once more: the Emberdeep kept its edit
	dims.cooldown = 0.0
	p.position = Vector3(o.x + 1.0, o.y, o.z + 0.5)
	if not await _until(_travel_done(Dims.EMBER), 60.0): return "second trip failed"
	if w.get_block(diamond.x, diamond.y, diamond.z) != DIAMOND_BLOCK: return "the Emberdeep lost its edit"
	if not DirAccess.dir_exists_absolute(Game.world_dir() + "/dims/ember/chunks"): return "no dims/ember folder"
	if not FileAccess.file_exists(Game.world_dir() + "/dims/ember/entities.json"): return "no Emberdeep entities file"
	# save here and reload: back in the Emberdeep where we stood
	await _frames(10)
	var before := p.position
	main.save_game()
	Game.quit_to_menu()
	await _frames(5)
	info = Game._read_info(String(info.id))
	if String(info.get("dim", "")) != Dims.EMBER: return "world.json saved dim %s" % info.get("dim", "")
	err = await _start()
	if err != "": return "reload: " + err
	if main.dims.dim != Dims.EMBER: return "reloaded into %s" % main.dims.dim
	if not (main.world.gen is EmberGen): return "reloaded world isn't the Emberdeep"
	if _hdist(main.player.position, before) > 1.0: return "reloaded at %s, saved at %s" % [main.player.position, before]
	if main.world.get_block(diamond.x, diamond.y, diamond.z) != DIAMOND_BLOCK: return "the Emberdeep edit didn't survive the reload"
	return ""

func test_b_effigy_tyrant_and_boss_bar() -> String:
	if main == null or main.dims == null or main.dims.dim != Dims.EMBER: return "needs the previous test's world"
	var dims: Dimensions = main.dims
	var ix: Interaction = main.interaction
	var inv: Inventory = main.inventory
	var p: Player = main.player
	# water boils away in the Emberdeep: the bucket comes back empty, nothing is poured
	var feet := Vector3i(floori(p.position.x), floori(p.position.y), floori(p.position.z))
	inv.slots[2] = Items.mk_stack(int(Data.item_ids.WATER_BUCKET))
	ix.select(2)
	ix.target = {"pos": feet + Vector3i(2, -1, 0), "normal": Vector3i(0, 1, 0), "id": main.world.get_block(feet.x + 2, feet.y - 1, feet.z), "dist": 2.0, "meta": 0}
	if not dims.use_item(ix, inv.slots[2]): return "pouring water in the Emberdeep did nothing"
	if inv.slots[2] == null or int(inv.slots[2].id) != int(Data.item_ids.BUCKET): return "the water bucket didn't come back empty"
	if main.world.get_block(feet.x + 2, feet.y, feet.z) == Blocks.WATER: return "water was poured in the Emberdeep"
	var effigy := int(Data.item_ids.EMBER_EFFIGY)
	inv.slots[1] = Items.mk_stack(effigy)
	ix.select(1)
	bars.clear()
	drops.clear()
	# shut in by rock, with caves beyond it: he mustn't wake where you can't see him, and the effigy is kept
	var was := {}
	for y in range(-1, 5):
		for z in range(-2, 3):
			for x in range(-2, 3):
				var b := feet + Vector3i(x, y, z)
				was[b] = main.world.get_block(b.x, b.y, b.z)
				var shell := maxi(absi(x), absi(z)) == 2 or y == -1 or y == 4
				main.world.set_block(b.x, b.y, b.z, Blocks.STONE if shell else Blocks.AIR)
	var hidden := dims.use_effigy(ix)
	for b: Vector3i in was:
		main.world.set_block(b.x, b.y, b.z, was[b])
	if hidden != null: return "the Tyrant woke behind a wall of rock"
	if inv.slots[1] == null: return "the effigy was used up with no Tyrant to show for it"
	if not dims.use_item(ix, inv.slots[1]): return "the effigy did nothing"
	var tyrant: Mob = null
	for m in main.mobs.mobs:
		if m.type == "tyrant": tyrant = m
	if tyrant == null: return "no Tyrant after using the effigy in the Emberdeep"
	if inv.slots[1] != null: return "the effigy wasn't used up"
	inv.slots[1] = Items.mk_stack(effigy)
	if dims.use_effigy(ix) != null: return "a second Tyrant came"
	main.survival.health = 20.0
	await _frames(20)
	var shown := false
	for b in bars:
		if bool(b.get("visible", false)) and String(b.get("name", "")).begins_with("The Cinder Tyrant"):
			shown = true
	if not shown: return "no boss bar for the Tyrant (%s)" % [bars]
	# hurt it: the bar follows
	bars.clear()
	main.mobs.hit(tyrant, 100.0, p.position, false)
	await _frames(5)
	if bars.is_empty() or float(bars[-1].get("frac", 1.0)) > 0.7: return "the boss bar didn't drop (%s)" % [bars]
	# and kill it: its spoils at your feet
	main.mobs.hit(tyrant, 1000.0, p.position, false)
	if tyrant.alive(): return "the Tyrant survived"
	var heart := int(Data.item_ids.TYRANT_HEART)
	var got_heart := false
	for d in drops:
		if int(d.id) == heart:
			got_heart = true
			if _hdist(d.pos, p.position) > 1.5: return "the Tyrant's heart landed %.1f blocks away" % _hdist(d.pos, p.position)
	if not got_heart: return "no Tyrant Heart dropped (%s)" % [drops]
	if not bool(dims.bosses_beaten().get("tyrant", false)): return "the Tyrant isn't recorded as beaten"
	await _frames(10)
	if bars.is_empty() or bool(bars[-1].get("visible", true)): return "the boss bar didn't hide"
	return ""

func test_c_effigy_only_in_emberdeep_and_death_sends_home() -> String:
	if main == null or main.dims == null: return "needs the previous tests' world"
	var dims: Dimensions = main.dims
	var sv: Survival = main.survival
	# die in the Emberdeep: respawn at home
	main.player.creative = false
	var home := sv.spawn_point
	sv.damage(1000.0, "test", {"raw": true})
	if Game.state != Game.State.DEAD: return "didn't die"
	Events.emit_event("respawn_requested", {})
	if not await _until(_travel_done(Dims.OVER), 60.0): return "dying in the Emberdeep didn't send you home (dim %s)" % dims.dim
	if _hdist(main.player.position, home) > 1.5: return "respawned at %s, spawn point %s" % [main.player.position, home]
	if sv.health != Survival.MAX_HEALTH: return "respawned with %.1f health" % sv.health
	# the effigy does nothing in the overworld
	var ix: Interaction = main.interaction
	main.inventory.slots[1] = Items.mk_stack(int(Data.item_ids.EMBER_EFFIGY))
	ix.select(1)
	if dims.use_effigy(ix) != null: return "the effigy worked in the overworld"
	for m in main.mobs.mobs:
		if m.type == "tyrant" and m.alive(): return "a Tyrant in the overworld"
	if main.inventory.slots[1] == null: return "the effigy was used up in the overworld"
	Game.quit_to_menu()
	await _frames(5)
	main.queue_free()
	await _frames(2)
	Game.delete_world(String(info.id))
	return ""
