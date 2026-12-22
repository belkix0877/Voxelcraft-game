extends RefCounted
## A Drowned Hollow in the real game (main.tscn, a gen 3 survival world): the Tide fills John's chamber without leaking
## down the open ladder shaft and drains it dry again; and the real player gets in from the foot of the stair (well,
## flooded tunnel, ladder) with air to spare, back out the same way, and up the stair to the surface.

var tree: SceneTree
var main: Node
var h: Dictionary

func setup(t: SceneTree) -> void:
	tree = t

func _ticks(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if cond.call():
			return true
		await tree.process_frame
	return cond.call()

func test_hollow_in_play() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _ticks(2)
	var info := Game.create_world("Hollow test", "4242", "survival", {"difficulty": "normal"})
	info["gen"] = 3
	Game.save_info(info)
	Game.play_world(info)
	var r := ""
	if not await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120.0):
		r = "never reached PLAYING"
	else:
		main.mobs.spawning = false
		h = main.world.gen.structures.hollows.nearest(0, 0, 4000.0)
		if h.is_empty():
			r = "no Hollow in seed 4242"
		else:
			main.player.flying = true
			main.player.spawn_at(_at(Hollows.STAIR_U - 3, 0.5, int(h.y0)))
			var near := func() -> bool:
				for u in [-18, 0, 18, 28]:
					for v in [-18, 0, 18]:
						var p := _at(u, v, 0)
						if not main.world.is_ready_at(floori(p.x), floori(p.z)): return false
				return true
			if not await _until(near, 60.0): r = "the Hollow never loaded"
			main.player.flying = false
			if r == "": r = await _tide()
			if r == "": r = await _swim()
	_release()
	if Game.state != Game.State.MENU:
		Game.quit_to_menu()
	await _ticks(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _ticks(2)
	return r

## the middle of a cell, along the way in: u out from the chamber's centre, v across
func _at(u: float, v: float, y: float) -> Vector3:
	var d: Vector2i = h.dir
	return Vector3(int(h.x) + d.x * u - d.y * v + 0.5, y, int(h.z) + d.y * u + d.x * v + 0.5)

func _block(u: int, v: int, y: int) -> int:
	var p := _at(u, v, y)
	return main.world.get_block(floori(p.x), y, floori(p.z))

## the way in as it should be: the tunnel and well full, the ladder shaft dry
func _bend_ok(when: String) -> String:
	var y0: int = h.y0
	for v in 2:
		for u in range(Hollows.R - 1, Hollows.STAIR_U - 3):
			for y in [y0 - 5, y0 - 4]:
				if _block(u, v, y) != Blocks.WATER: return "%s: no water in the tunnel at u %d v %d" % [when, u, v]
		for y in range(y0 - 3, y0):
			if _block(Hollows.R - 1, v, y) == Blocks.WATER: return "%s: water in the ladder shaft, %d below the floor" % [when, y0 - y]
		for y in [y0, y0 + 1]:
			if _block(Hollows.STAIR_U - 3, v, y) != Blocks.AIR: return "%s: the landing isn't clear" % when
	return ""

func _tide() -> String:
	var r := _bend_ok("before the tide")
	if r != "": return r
	var tide := Tide.new()
	main.add_child(tide)
	tide.setup(main.world, main.sim)
	var c := Hollows.chamber_centre(h)
	tide.hold(c, Hollows.R, Hollows.WATER_H)
	tide.rise(Hollows.WATER_H, 3.0)
	await _until(func() -> bool: return not tide.busy(), 10.0)
	await _ticks(150)                   # time for a leak to show
	var gaps := 0
	for p in tide._cols:
		for y in range(c.y, c.y + Hollows.WATER_H):
			var id: int = main.world.get_block(p.x, y, p.y)
			if id != Blocks.WATER and Blocks.solid[id] == 0: gaps += 1
	if tide.level != Hollows.WATER_H or gaps > 0: r = "the tide stopped at %d layers with %d gaps" % [tide.level, gaps]
	if r == "": r = _bend_ok("at high tide")
	tide.drain(c, 2.0)
	await _until(func() -> bool: return not tide.held, 10.0)
	await _ticks(60)
	if r == "" and tide.has_water(): r = "water left in the chamber after the drain"
	if r == "": r = _bend_ok("after the drain")
	tide.queue_free()
	return r

func _release() -> void:
	for a in ["move_forward", "jump"]:
		Input.action_release(a)

## walks (or swims) towards a spot until `done`, holding jump if asked; false if it takes too long
func _go(to: Vector3, jump: bool, done: Callable, seconds: float) -> bool:
	var pl: Node3D = main.player
	var ok := false
	for i in int(seconds * 60.0):
		if done.call():
			ok = true
			break
		var d := Vector2(to.x - pl.position.x, to.z - pl.position.z)
		if d.length() > 0.15:
			pl.yaw = atan2(-d.x, -d.y)
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		if jump: Input.action_press("jump")
		else: Input.action_release("jump")
		await tree.physics_frame
	_release()
	return ok

func _near(p: Vector3, r := 0.35) -> Callable:
	return func() -> bool: return Vector2(p.x - main.player.position.x, p.z - main.player.position.z).length() < r

func _swim() -> String:
	var pl: Node3D = main.player
	var y0: int = h.y0
	var air := [Survival.MAX_AIR]
	var watch := func() -> void: air[0] = minf(air[0], main.survival.air)
	tree.physics_frame.connect(watch)
	var r := await _in_and_out(pl, y0, air)
	tree.physics_frame.disconnect(watch)
	return r

func _in_and_out(pl: Node3D, y0: int, air: Array) -> String:
	pl.spawn_at(_at(Hollows.STAIR_U - 3, 0, y0))
	await _ticks(10)
	var well := Hollows.STAIR_U - 4
	var hole := Hollows.R - 1
	var t0 := Time.get_ticks_msec()
	if not await _go(_at(well, 0, 0), false, func() -> bool: return pl.position.y < y0 - 4.5, 8.0): return "couldn't sink into the well: %s" % _where()
	if not await _go(_at(hole, 0, 0), false, _near(_at(hole, 0, 0), 0.45), 10.0): return "couldn't swim the tunnel: %s" % _where()
	if not await _go(_at(hole - 2, 0, 0), true, func() -> bool: return pl.position.y > y0 - 0.1, 10.0): return "couldn't climb into the chamber: %s" % _where()
	if not await _go(_at(hole - 4, 0, 0), false, _near(_at(hole - 4, 0, 0)), 5.0): return "couldn't step off the ladder: %s" % _where()
	print("  hollow: in after %.1f s, least air %.1f of %.0f" % [(Time.get_ticks_msec() - t0) / 1000.0, air[0], Survival.MAX_AIR])
	if air[0] < 3.0: return "only %.1f air left on the way in" % air[0]
	air[0] = Survival.MAX_AIR
	# and out: down the open half of the shaft, back along the tunnel, up the well, up the stair
	if not await _go(_at(hole, 1, 0), false, func() -> bool: return pl.position.y < y0 - 4.5, 10.0): return "couldn't drop into the tunnel: %s" % _where()
	if not await _go(_at(well, 0, 0), false, _near(_at(well, 0, 0), 0.45), 10.0): return "couldn't swim back: %s" % _where()
	if not await _go(_at(well + 2, 0, 0), true, func() -> bool: return pl.position.y > y0 - 0.1 and pl.on_ground, 10.0): return "couldn't get out of the well: %s" % _where()
	print("  hollow: out with least air %.1f" % air[0])
	if air[0] < 3.0: return "only %.1f air left on the way out" % air[0]
	if not await _go(_at(Hollows.STAIR_U - 1, 0, 0), false, _near(_at(Hollows.STAIR_U - 1, 0, 0)), 6.0): return "couldn't reach the stair: %s" % _where()
	var s: Vector2i = h.stair
	var k := Barrows.RING.find(Vector2i(floori(pl.position.x), floori(pl.position.z)) - s)
	for step in 2 * (int(h.stair_top) - y0) + 8:
		if pl.position.y > int(h.stair_top) - 0.6:
			return ""
		k = posmod(k - 1, 8)
		var q := Vector3(s.x + Barrows.RING[k].x + 0.5, 0, s.y + Barrows.RING[k].y + 0.5)
		if not await _go(q, false, _near(q), 3.0): return "couldn't climb the stair: %s" % _where()
	return "the stair ended early: %s" % _where()

func _where() -> String:
	return "%.1f above the chamber's floor, %.1f from its middle" % [main.player.position.y - int(h.y0),
		Vector2(main.player.position.x - int(h.x) - 0.5, main.player.position.z - int(h.z) - 0.5).length()]
