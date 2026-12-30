extends RefCounted
## The long rifle in the real game: made at the gunsmith bench with a scope of its own, one round and then the bolt, true at a
## hundred blocks when you stand and aim, hopeless from the hip, and as hard far off as close by.

var tree: SceneTree
var main: Node
var w: Weapons
var p: Player
var inv: Inventory
var b: Vector3i             # the near end of a long lane in the air, along -z
var heard: Array = []

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _id(k: String) -> int:
	return int(Data.item_ids[k])

func _on_sfx(d: Dictionary) -> void: heard.append(String(d.get("name", "")))

func _bench(cells: Dictionary) -> Dictionary:
	var g := []
	g.resize(9)
	for k in cells: g[k] = cells[k]
	return Crafting.match_recipe(g, 3, "bench")

func _one(k: String) -> Dictionary: return Items.mk_stack(_id(k))

func test_made_at_the_bench() -> String:
	var iron := _id("IRON")
	var made := _bench({0: Items.mk_stack(iron), 1: Items.mk_stack(iron), 2: Items.mk_stack(iron), 3: Items.mk_stack(Blocks.PLANKS), 4: Items.mk_stack(Blocks.PLANKS), 5: Items.mk_stack(iron)})
	if int(made.get("id", 0)) != _id("LONG_RIFLE"): return "no long rifle: %s" % made
	if int(_bench({0: Items.mk_stack(Blocks.GLASS), 1: _one("GOLD"), 2: Items.mk_stack(Blocks.GLASS)}).get("id", 0)) != _id("BRASS_SCOPE"): return "no brass scope"
	# its own fittings, and its own only; and they fit nothing else
	for fitting in ["SCOPE", "EXT_MAG", "SUPPRESSOR", "FOREGRIP", "BRASS_SCOPE"]:
		var fits := not _bench({0: _one("LONG_RIFLE"), 1: _one(fitting)}).is_empty()
		if fits != (fitting == "BRASS_SCOPE"): return "%s on the long rifle: %s" % [fitting, fits]
	for gun in ["SIDEARM", "REPEATER", "SCATTERGUN"]:
		if not _bench({0: _one(gun), 1: _one("BRASS_SCOPE")}).is_empty(): return "a brass scope on the %s" % gun
		if _bench({0: _one(gun), 1: _one("FOREGRIP")}).is_empty(): return "no foregrip on the %s" % gun
	var scoped: Dictionary = Crafting.result_stack(_bench({0: _one("LONG_RIFLE"), 1: _one("BRASS_SCOPE")}))
	if scoped.att != ["scope"] or not _bench({0: scoped, 1: _one("BRASS_SCOPE")}).is_empty(): return "fitted: %s" % scoped
	var tip := ""
	for l in load("res://ui/container_screen.gd").tooltip_lines(scoped): tip += String(l[0]) + "|"
	if not tip.contains("Fitted: Brass Scope") or not tip.contains("Loaded 5 / 5") or tip.contains("Magazine"): return "its words: " + tip
	tip = ""
	for l in load("res://ui/container_screen.gd").tooltip_lines(_one("BRASS_SCOPE")): tip += String(l[0]) + "|"
	if not tip.contains("Fit it to the Long Rifle"): return "the scope's words: " + tip
	# the bolt is home before and after, and all the way back in between
	if Weapons.bolt_at("open", 0.0) != Vector2.ZERO or Weapons.bolt_at("open", 1.0) != Vector2.ONE or Weapons.bolt_at("shut", 0.0) != Vector2.ONE or Weapons.bolt_at("shut", 1.0) != Vector2.ZERO: return "the bolt"
	# the 3D you in the inventory holds the whole gun, every moving part of it
	for gun in ["SIDEARM", "REPEATER", "SCATTERGUN", "LONG_RIFLE", "REVOLVER", "FLINTLOCK"]:
		var parts := GunModel.meshes(_id(gun)); var n := PlayerView.gun_in_hand(_id(gun), [], null)
		var shown := n.get_children().map(func(c): return c.mesh); n.free()
		if parts.case != null and shown.has(parts.case): return "a case is stuck in the %s in the inventory" % gun
		for tag in GunModel.PARTS:
			if tag != "case" and parts[tag] != null and not shown.has(parts[tag]): return "the %s in the inventory has no %s" % [gun, tag]
	return ""

func test_in_the_field() -> String:
	Events.on("sfx", _on_sfx)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var view_was = Settings.get_value("render_distance")
	Settings.set_value("render_distance", 8)
	var info := Game.create_world("Rifle test", "2024", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000: await _frames(1)
	var bad := "never reached PLAYING"
	if Game.state == Game.State.PLAYING:
		w = main.weapons
		p = main.player
		inv = main.inventory
		main.mobs.spawning = false
		main.mobs.clear()
		b = Vector3i(floori(p.position.x), 118, floori(p.position.z))
		for z in range(-3, 4):
			for x in range(-3, 4): main.world.set_block(b.x + x, b.y - 1, b.z + z, Blocks.STONE)
		main.sim.clear()
		p.spawn_at(Vector3(b.x + 0.5, b.y, b.z + 0.5))
		await _frames(10)
		bad = await _field()
	Settings.set_value("render_distance", view_was)
	Input.action_release("use")
	Events.off("sfx", _on_sfx)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return bad

## a creature held still so far off, and the rifle's sights on it, so far up its height
func _target(type: String, dist: float, up: float) -> Mob:
	main.mobs.clear()
	var m: Mob = null
	for i in 240:      # (nothing can stand over land that isn't there yet)
		m = main.mobs.spawn(type, Vector3(b.x + 0.5, b.y, b.z + 0.5 - dist))
		if m != null: break
		await _frames(5)
	var to: Vector3 = m.body.pos + Vector3(0, m.body.height * up, 0) - p.eye_position()
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.yaw = atan2(-to.x, -to.z)
	return m

## (and the round flown to its end)
func _shoot(gun: Dictionary) -> void:
	gun.mag = 1
	w.cd = 0.0
	w.reload = 0.0
	w.fire(gun, Guns.spec(int(gun.id)))
	while main.mobs.bullets.count() > 0: main.mobs.bullets.tick(1.0 / 60.0)

func _field() -> String:
	var gun := _one("LONG_RIFLE")
	var spec := Guns.spec(int(gun.id))
	var dmg := float(spec.dmg)
	inv.slots[0] = gun
	main.interaction.select(0)
	inv.changed()
	await _frames(5)
	# aimed and standing still: every shot lands, at a hundred blocks as hard as at ten
	Input.action_press("use")
	await _frames(60)
	if w.ads < 0.99: return "not aiming: %.2f" % w.ads
	for dist in [10.0, 100.0]:
		for i in 6:
			var m: Mob = await _target("zombie", dist, 0.5)
			var was := m.hp
			_shoot(gun)
			if absf(was - m.hp - dmg) > 0.01: return "aimed at %.0f blocks: took %.1f, wanted %.1f" % [dist, was - m.hp, dmg]
	# a head shot drops it, a body shot doesn't
	var head: Mob = await _target("zombie", 60.0, 0.95)      # (0.15 lower by there, and the aim is good to 0.09)
	_shoot(gun)
	if head.alive(): return "a head shot left it %.1f" % head.hp
	if dmg >= float(head.max_hp): return "one shot anywhere drops a zombie"
	# past its reach nothing happens
	var far: Mob = await _target("zombie", float(spec.range) + 4.0, 0.5)
	_shoot(gun)
	if far.hp < far.max_hp: return "it hit past its reach"
	# from the hip it's luck
	Input.action_release("use")
	await _frames(60)
	var hits := 0
	for i in 40:
		var m: Mob = await _target("zombie", 50.0, 0.5)
		_shoot(gun)
		if m.hp < m.max_hp: hits += 1
	if hits > 8: return "from the hip %d of 40 hit at 50 blocks" % hits
	# a named beast isn't shot down from beyond its ground
	main.mobs.clear()
	var rec: Dictionary = {}
	for r in main.beasts.around(p.position.x, p.position.z, 3000.0): if r.type == "zombie": rec = r; break
	if rec.is_empty(): return "no zombie among the named beasts near here"
	var beast: Beast = main.beasts.bring(rec, Vector3(b.x + 0.5, b.y, b.z + 0.5 - Beast.KEEN_LEASH - 6.0))
	beast.home = beast.body.pos
	var had := beast.hp
	main.mobs.hit(beast, dmg, p.position, false)
	if absf(had - beast.hp - beast.damage_taken(p.position) * dmg) > 0.01 or had - beast.hp > dmg * 0.5: return "a beast far off took %.1f of %.1f" % [had - beast.hp, dmg]
	main.beasts.out.clear()
	main.mobs.clear()

	# the bolt: it starts by itself after the shot, takes one round and as long as it says
	inv.add(_id("ROUNDS"), 3)
	gun.mag = 1
	w.cd = 0.0
	w.reload = 0.0
	w._break_off()
	gun.erase("step")
	heard.clear()
	w._trigger = true
	await _frames(2)
	if int(gun.mag) != 0: return "it didn't fire"
	if not heard.has("gun_longrifle") or not heard.has("rifle_roll"): return "the shot in the open: %s" % [heard]
	var ticks := 2
	var back := false
	while (gun.has("step") or w.work != "") and ticks < 600:
		await _frames(1)
		ticks += 1
		var bolt: Node3D = main.view._gun_parts.bolt
		back = back or bolt.transform.origin.z > 0.07
	var want := (float(spec.rate) + float(spec.work.open) + float(spec.work.load) * 3.0 + float(spec.work.shut)) * 60.0
	if absf(ticks - want) > 6.0: return "loaded after %d ticks, wanted %.0f" % [ticks, want]
	if not back: return "the bolt was never drawn back"
	if inv.count(_id("ROUNDS")) != 0 or int(gun.mag) != 3: return "it took %d rounds" % (3 - inv.count(_id("ROUNDS")))
	var steps := heard.filter(func(n): return n in ["bolt_open", "magin", "bolt_close", "magout", "slide"])
	if steps != ["bolt_open", "magin", "magin", "magin", "bolt_close"]: return "heard %s" % [steps]
	await _frames(3)
	if (main.view._gun_parts.bolt as Node3D).transform.origin.length() > 0.001: return "the bolt stayed open"
	# put away halfway: still empty, and it goes on when it's back in your hands
	gun.mag = 0
	inv.add(_id("ROUNDS"), 2)
	await _frames(30)
	if w.reload <= 0.0: return "an empty one doesn't load itself"
	main.interaction.select(1)
	await _frames(3)
	if int(gun.mag) != 0 or w.reload > 0.0: return "it went on loading in your pocket"
	main.interaction.select(0)
	await _frames(40)
	if w.reload <= 0.0: return "back in hand it doesn't load"
	# no rounds: it stays empty and says so only when you pull the trigger
	inv.take(_id("ROUNDS"), 2)
	w.reload = 0.0
	gun.mag = 0
	await _frames(60)
	if w.reload > 0.0: return "loading with nothing"
	# what's in it and on it is kept
	gun.att = ["scope"]
	var kept := Inventory.new()
	kept.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
	if int(kept.slots[0].mag) != 0 or kept.slots[0].att != ["scope"]: return "lost on saving: %s" % kept.slots[0]
	# the scope: the gun is out of sight, the view is the spyglass's, and it brings things closer than the irons
	gun.mag = 1
	inv.changed()
	var irons := Weapons.scope_zoom(_one("LONG_RIFLE"))
	if Weapons.scope_zoom(gun) > irons * 0.6: return "the scope hardly zooms: %.2f, irons %.2f" % [Weapons.scope_zoom(gun), irons]
	Input.action_press("use")
	await _frames(60)
	var hud = main.ui.hud
	# and the mouse turns you as much less as the view is closer; put it away and it's as it was
	if absf(p.turn - Weapons.scope_zoom(gun)) > 0.02: return "the mouse turns %.2f through the scope" % p.turn
	Input.action_release("use")
	await _frames(60)
	if absf(p.turn - 1.0) > 0.02: return "the mouse stays slow: %.2f" % p.turn
	if hud.compass.modulate.a < 1.0 or hud.bottom_box.modulate.a < 1.0: return "the compass or the hotbar didn't come back"
	Input.action_press("use")
	await _frames(60)
	if main.view._gun_root.visible: return "the gun hides the scope's view"
	# nothing between you and what you look at: no outline round a block close by, no compass across the glass
	var near := Vector3i((p.eye_position() + p.look_dir() * 2.5).floor())
	main.world.set_block(near.x, near.y, near.z, Blocks.STONE)
	await _frames(5)
	if main.interaction.target.is_empty(): return "the block close by isn't looked at"
	if main.interaction._outline.visible: return "a block's outline in the scope"
	if hud.compass.modulate.a > 0.05 or hud.bottom_box.modulate.a > 0.05: return "the compass or the hotbar in the scope"
	if (hud._scope == null or not hud._scope.visible or not hud._scope_brass): return "no spyglass"
	Input.action_release("use")
	await _frames(60)
	if not main.interaction._outline.visible: return "the outline didn't come back"
	return ""
