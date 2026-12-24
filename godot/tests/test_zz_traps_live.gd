extends RefCounted
## Traps in the real game (main.tscn, a survival world): standing on a pressure plate clicks, and the dart wall
## facing it hurts you a moment later; walking on across the plate gets you past unhurt; cracked bricks give
## way under you and drop you a level.

var tree: SceneTree
var main: Node

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

## the traps run on physics ticks (60 a second), which headless frames can outpace
func _ticks(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if cond.call():
			return true
		await _frames(1)
	return cond.call()

func test_traps_in_play() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Trap test", "31", "survival", {"difficulty": "normal"})
	Game.play_world(info)
	var r := ""
	if not await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120.0):
		r = "never reached PLAYING"
	else:
		main.mobs.spawning = false
		r = await _darts()
		if r == "":
			r = await _floor()
	if Game.state != Game.State.MENU:
		Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return r

## a test bench high in the air over the player: a stone deck, a plate, and a dart wall 5 north at chest height
func _bench(w: VoxelWorld, o: Vector3i) -> void:
	for x in range(-2, 3):
		for z in range(-7, 8):
			w.set_block(o.x + x, o.y - 1, o.z + z, Blocks.STONE)
			for y in range(0, 4):
				w.set_block(o.x + x, o.y + y, o.z + z, Blocks.AIR)
	w.set_block(o.x, o.y, o.z, Blocks.PRESSURE_PLATE)
	w.set_block(o.x, o.y + 1, o.z - 5, Blocks.DART_WALL, 0)

func _darts() -> String:
	var w: VoxelWorld = main.world
	var p: Vector3 = main.player.global_position
	var o := Vector3i(floori(p.x), 100, floori(p.z))
	_bench(w, o)
	main.player.flying = false
	main.player.spawn_at(Vector3(o.x + 0.5, o.y, o.z + 0.5))
	main.survival.health = Survival.MAX_HEALTH
	var hurt := [""]
	var cb := func(d: Dictionary) -> void: hurt[0] = String(d.get("cause", ""))
	Events.on("player_damage", cb)
	await _until(func() -> bool: return main.survival.health < Survival.MAX_HEALTH, 3.0)
	Events.off("player_damage", cb)
	var lost: float = Survival.MAX_HEALTH - main.survival.health
	if lost < Traps.DART_DAMAGE - 0.01: return "standing on the plate cost %.1f health" % lost
	if hurt[0] != "A dart trap got you.": return "hurt by \"%s\"" % hurt[0]
	# again, but walk off the plate straight away (east, out of the dart line): no harm. First let the whole
	# first volley land (darts 2 and 3 are still in the air after the first hit)
	main.player.spawn_at(Vector3(o.x + 0.5, o.y, o.z + 1.5))
	await _until(func() -> bool: return main.traps._volleys.is_empty(), 3.0)
	await _ticks(int(Traps.REARM * 60) + 10)
	main.survival.health = Survival.MAX_HEALTH
	main.player.spawn_at(Vector3(o.x + 0.5, o.y, o.z + 1.5))   # off the plate (rearms it)
	await _ticks(3)
	main.player.spawn_at(Vector3(o.x + 0.5, o.y, o.z + 0.5))
	await _ticks(3)
	if main.traps._volleys.is_empty(): return "stepping back onto the plate didn't fire it"
	main.player.spawn_at(Vector3(o.x + 2.5, o.y, o.z + 0.5))
	await _ticks(90)
	if main.survival.health < Survival.MAX_HEALTH: return "the darts hit after stepping out of their line"
	return ""

func _floor() -> String:
	var w: VoxelWorld = main.world
	var p: Vector3 = main.player.global_position
	var o := Vector3i(floori(p.x) + 20, 100, floori(p.z))
	for x in range(-2, 3):
		for z in range(-2, 3):
			w.set_block(o.x + x, o.y - 4, o.z + z, Blocks.STONE)
			for y in range(-3, 4):
				w.set_block(o.x + x, o.y + y, o.z + z, Blocks.AIR)
			w.set_block(o.x + x, o.y - 1, o.z + z, Blocks.CRACKED_BRICK if absi(x) <= 1 and absi(z) <= 1 else Blocks.STONE)
	main.player.spawn_at(Vector3(o.x + 0.5, o.y, o.z + 0.5))
	await _ticks(int(Traps.HOLD * 30))
	if w.get_block(o.x, o.y - 1, o.z) != Blocks.CRACKED_BRICK: return "the brick gave way at once"
	if not await _until(func() -> bool: return w.get_block(o.x + 1, o.y - 1, o.z + 1) == Blocks.AIR, 3.0): return "the cracked patch didn't cave in"
	if not await _until(func() -> bool: return main.player.global_position.y < o.y - 2.5, 3.0): return "the player didn't fall (y %.1f)" % main.player.global_position.y
	if w.get_block(o.x + 2, o.y - 1, o.z) != Blocks.STONE: return "the stone round the patch fell too"
	return ""
