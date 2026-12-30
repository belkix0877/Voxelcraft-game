extends RefCounted
## What a new player meets in the first hour, end to end (all of it found by playing it): getting up again after a night
## death without the one who killed you beside you, a second death with empty pockets that doesn't take the mark off your
## echo, the death screen's words for both, and the pickaxe that's too soft for an ore saying so before the ore is gone.

const STONE_SWORD := 117
const WOODEN_PICKAXE := 110
const STONE_PICKAXE := 114

var tree: SceneTree
var main: Node
var toasts: Array[String] = []
var _on_toast := func(d: Dictionary) -> void: toasts.append(String(d.get("text", "")))

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

## on the ground there
func _ground(dx: float, dz: float) -> Vector3:
	var h: Vector3 = main.survival.spawn_point
	return Vector3(h.x + dx, Spawner.ground_y(main.world, floori(h.x + dx), floori(h.z + dz)) + 1.0, h.z + dz)

## a creature there, as low as there's room for it (trees)
func _put(type: String, dx: float, dz: float) -> Mob:
	for y in 12:
		var m: Mob = main.mobs.spawn(type, _ground(dx, dz) + Vector3(0, y, 0))
		if m != null: return m
	return null

func _said(part: String) -> bool:
	return toasts.any(func(t: String) -> bool: return t.contains(part))

func test_first_hour() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	Events.on("toast", _on_toast)
	Game.play_world(Game.create_world("First hour test", "777", "survival", {"difficulty": "normal", "keep_inventory": false}))
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	if Game.state != Game.State.PLAYING: return "never reached PLAYING"
	await _frames(30)
	var bad: String = await _getting_up()
	if bad == "": bad = await _the_mark()
	if bad == "": bad = await _too_soft()
	Events.off("toast", _on_toast)
	return bad

func test_zz_cleanup() -> String:
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	await _frames(2)
	return ""

func _getting_up() -> String:
	var mm: MobManager = main.mobs
	mm.spawning = false
	mm.clear()
	var near := _put("zombie", 3, 0)
	var archer := _put("skeleton", -13, 4)
	var far := _put("zombie", 40, 0)
	var sheep := _put("sheep", 5, 2)
	var guard := _put("zombie", 6, -6)
	guard.barrow = "1,1:2"
	var boss := _put("thornback", 15, 9)
	for m in [near, archer, far, sheep, guard, boss]:
		if m == null: return "one of them had no room to stand"
	main.survival.die("A zombie got you.")
	await _frames(2)
	if not is_instance_valid(near): return "it's gone before you are up"
	Events.emit_event("respawn_requested", {})
	await _frames(2)
	if is_instance_valid(near) or is_instance_valid(archer): return "you get up beside the ones that killed you"
	for keep: Array in [[far, "a zombie 40 blocks off"], [sheep, "a sheep"], [guard, "a Barrow's guard"], [boss, "a boss"]]:
		if not is_instance_valid(keep[0]): return "%s went as well" % keep[1]
	mm.clear()
	# with friends here the world goes on behind the pause menu, and so may what gets you
	Game.set_state(Game.State.PAUSED)
	await _frames(2)
	Game.together = true
	main.survival.damage(1000.0, "A zombie got you.", {"raw": true})
	Game.together = false                  # (nobody is really here)
	await _frames(2)
	var how := "%s, screen %s" % [Game.NAMES[Game.state], main.ui.current_screen()]
	Events.emit_event("respawn_requested", {})
	await _frames(2)
	if how != "GameOver, screen death": return "you die behind the pause menu: %s" % how
	if Game.state != Game.State.PLAYING or main.survival.dead: return "and don't get up from it: %s" % Game.NAMES[Game.state]
	return ""

func _the_mark() -> String:
	var nav: Navigation = main.nav
	var sv: Survival = main.survival
	var inv: Inventory = main.inventory
	var ui: Node = main.ui
	var p: Player = main.player
	# the first death, with something on you: the echo rises
	inv.slots[0] = Items.mk_stack(STONE_SWORD, 1)
	p.spawn_at(_ground(14, 0))
	await _frames(20)
	sv.die("A zombie got you.")
	await _frames(2)
	if not EchoManager.has_echo(): return "no echo rose"
	var first := Vector3i(nav.waypoints.death.pos)
	if ui.death.tip_label.visible != (Game.daylight < 0.5): return "a tip about the night by day, or none by night"
	Events.emit_event("respawn_requested", {})
	await _frames(2)
	# the second one, with empty pockets, somewhere else: the mark stays with your things
	p.spawn_at(_ground(-14, 0))
	await _frames(5)
	toasts.clear()
	sv.die("A zombie got you.")
	await _frames(2)
	if not nav.waypoints.death_in("over") or Vector3i(nav.waypoints.death.pos) != first: return "the mark left your echo for a place where nothing lies"
	var says: String = ui.death.where_label.text
	if says.contains("Your things lie"): return "with empty pockets the screen says: %s" % says
	if not says.contains("echo"): return "nobody says that the echo still has your things: %s" % says
	Events.emit_event("respawn_requested", {})
	await _frames(2)
	if not _said("still leads to your echo"): return "getting up says %s" % [toasts]
	# a third one with something on you: that comes first, and then the mark goes back to the echo
	inv.slots[0] = Items.mk_stack(Blocks.DIRT, 5)
	p.spawn_at(_ground(-14, 0))
	await _frames(5)
	sv.die("A zombie got you.")
	await _frames(2)
	if Vector3i(nav.waypoints.death.pos) == first: return "the mark doesn't lead to what you just dropped"
	var third := Vector3(nav.waypoints.death.pos)
	Events.emit_event("respawn_requested", {})
	await _frames(2)
	p.spawn_at(third + Vector3(0.5, 0, 0.5))
	await _frames(30)
	if not nav.waypoints.death_in("over"): return "after picking up the rest nothing leads to your echo"
	var at := Vector3(nav.waypoints.death.pos)
	var rec := EchoManager.record()
	if Vector2(at.x - float(rec.x), at.z - float(rec.z)).length() > 2.0: return "the mark leads to %s, your echo is at %s, %s" % [at, rec.x, rec.z]
	# cleared by hand, it stays cleared
	nav.waypoints.clear_death()
	await _frames(30)
	if nav.waypoints.death_in("over"): return "a mark cleared by hand came back"
	Game.world_info.erase("echo")
	main.mobs.clear()
	# the night's own tip: only by night, and only while there's no bedroll
	ui.death.set_tip("An arrow got you.", true)
	if not ui.death.tip_label.text.contains("bedroll"): return "no tip after a first-night death"
	ui.death.set_tip("An arrow got you.", false)
	if ui.death.tip_label.visible: return "the night's tip where it doesn't belong"
	ui.death.set_tip("That was too far to fall.", true)
	if ui.death.tip_label.visible: return "the night's tip after a fall"
	return ""

func _too_soft() -> String:
	var ix: Interaction = main.interaction
	var p: Player = main.player
	var inv: Inventory = main.inventory
	p.spawn_at(main.survival.spawn_point)
	await _frames(20)
	p.yaw = 0.0
	p.pitch = 0.0
	var eye := p.eye_position()
	var at := Vector3i(eye.floor()) + Vector3i(0, 0, -2)
	main.world.set_block(at.x, at.y, at.z + 1, Blocks.AIR)
	var cases := [[Blocks.GOLD_ORE, STONE_PICKAXE, "iron pickaxe"], [Blocks.IRON_ORE, WOODEN_PICKAXE, "stone pickaxe"],
		[Blocks.IRON_ORE, STONE_PICKAXE, ""], [Blocks.STONE, 0, "wooden pickaxe"], [Blocks.DIRT, 0, ""]]
	for c: Array in cases:
		main.world.set_block(at.x, at.y, at.z, int(c[0]))
		inv.slots[0] = null if c[1] == 0 else Items.mk_stack(int(c[1]), 1)
		inv.changed()
		ix.select(0)
		ix._told_soft.clear()
		toasts.clear()
		await _frames(2)
		if ix.target.is_empty() or Vector3i(ix.target.pos) != at: return "not looking at it: %s" % [ix.target]
		ix._break(0.01)
		if _said("pickaxe"): return "a mere touch of %s is told off" % Data.name_of(int(c[0]))
		for i in 30: ix._break(1.0 / 60.0)
		var name := Data.name_of(int(c[0]))
		if c[2] == "":
			if _said("pickaxe"): return "%s with %s: %s" % [name, c[1], toasts]
		elif not _said(String(c[2])): return "%s with %s: nothing says it takes the %s (%s)" % [name, c[1], c[2], toasts]
		elif main.world.get_block(at.x, at.y, at.z) != int(c[0]): return "%s was gone before it was said" % name
		var n := toasts.size()
		for i in 30: ix._break(1.0 / 600.0)
		if toasts.size() != n: return "it's said again and again"
		ix._reset_break()
	return ""
