extends RefCounted
## A Noonwell in the real game (main.tscn): its door keeps shut on other days, at other hours, in the rain and under a covered
## eye, and opens for good when the real sun lies on the middle stone; the Noonglass fills under the open sky only, says how
## full it is, and lets out a noon that burns what the sun burns and nothing else.

var tree: SceneTree
var main: Node
var w: Dictionary

func setup(t: SceneTree) -> void:
	tree = t

func _ticks(n: int) -> void:
	for i in n: await tree.physics_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if cond.call(): return true
		await tree.process_frame
	return cond.call()

func _when(yd: float) -> void:
	main.seasons.from = 0
	main.day = floori(yd) + 1
	main.time_of_day = fposmod(yd, 1.0)
	Game.time_of_day = main.time_of_day
	main.seasons.move(main.day + main.time_of_day, main.player.position, true)

func _lit() -> bool:
	return NoonwellManager.shines(main.world, w, main.noonwells.sun())

func test_noonwell_in_play() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _ticks(2)
	var info := Game.create_world("Noonwell test", "4242", "survival", {"difficulty": "normal"})
	Game.play_world(info)
	var r := ""
	if not await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120.0): r = "never reached PLAYING"
	else:
		main.mobs.spawning = false
		w = main.world.gen.structures.noonwells.nearest(0, 3000, 900.0)
		if w.is_empty(): r = "no well in seed 4242"
		else:
			main.player.flying = true
			main.player.spawn_at(Vector3(int(w.x) + 0.5, int(w.y0) + 0.2, int(w.z) + 2.5))
			var near := func() -> bool:
				for d: Vector2i in [Vector2i(-14, -14), Vector2i(-14, 14), Vector2i(14, -14), Vector2i(14, 14), Vector2i(0, 0)]:
					if not main.world.is_ready_at(int(w.x) + d.x, int(w.z) + d.y): return false
				return true
			if not await _until(near, 60.0): r = "the well never loaded"
			main.player.flying = false
			if r == "": r = _moon()
			if r == "": r = await _door()
			if r == "": r = await _glass()
	Game.rain = 0.0
	if Game.state != Game.State.MENU: Game.quit_to_menu()
	await _ticks(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _ticks(2)
	return r

## the first moon over the well from this day on, as a day of the year and an hour, or -1
func _next_moon(from: float, days: int) -> float:
	for i in days * 400:
		_when(fposmod(from + i / 400.0, 60.0))
		if NoonwellManager.shines(main.world, w, main.noonwells.moon(), NoonwellManager.ON_ROW): return from + i / 400.0
	return -1.0

func _moon() -> String:
	var worst := 0.0
	var count := 0
	var at := 7.0                                   # a world begins on the 8th of Thaw
	while at < 60.0:
		var next := _next_moon(at, 25)
		if next < 0.0: return "no moon over the well for 25 nights from day %.1f" % at
		if main.noonwells.sun() != Vector3.ZERO or main.seasons.moon_lit() < 0.5: return "that's no night with half a moon, day %.2f" % next
		worst = maxf(worst, next - at)
		count += 1
		at = next + 0.5
	if count < 5: return "the moon stands over the well only %d times in a year" % count
	_when(fposmod(_next_moon(7.0, 25), 60.0))
	Game.rain = 1.0
	var wet := NoonwellManager.shines(main.world, w, main.noonwells.moon(), NoonwellManager.ON_ROW)
	Game.rain = 0.0
	if wet: return "the moon shines through rain"
	print("the moon over the well: %d times from day 7 to 60, the longest wait %.1f days" % [count, worst])
	return ""

func _door() -> String:
	var noon := Noonwells.noon_of(w.lat)
	for wrong: Array in [[noon - 5.0, "five days before"], [noon + 5.0, "five days after"], [noon - 0.1, "in the morning"], [noon + 0.1, "in the afternoon"], [noon + 0.5, "at midnight"], [noon + 28.0, "half a year later"]]:
		_when(wrong[0])
		if _lit(): return "the stone is lit %s" % wrong[1]
	_when(noon)
	if not _lit(): return "the stone is dark on its own noon"
	_when(30.0 - noon)                                            # (the sun comes back over it once more a year)
	if not _lit(): return "the stone is dark on the year's other noon"
	_when(noon)
	Game.rain = 1.0
	if _lit(): return "the sun shines through rain"
	Game.rain = 0.0
	for z in range(-1, 2):
		for x in range(-1, 2): main.world.set_block(int(w.x) + x, int(w.roof) + 1, int(w.z) + z, Blocks.STONE)
	if _lit(): return "the sun shines through a covered eye"
	for z in range(-1, 2):
		for x in range(-1, 2): main.world.set_block(int(w.x) + x, int(w.roof) + 1, int(w.z) + z, Blocks.AIR)
	if not NoonwellManager.is_shut(main.world, w): return "the door is open already"
	_when(noon - 0.002)
	if not await _until(func() -> bool: return not NoonwellManager.is_shut(main.world, w), 25.0): return "the door never opened (wake %.2f)" % main.noonwells.wake
	_when(noon + 9.4)
	await _until(func() -> bool: return main.noonwells.wake <= 0.0, 10.0)
	if NoonwellManager.is_shut(main.world, w) or main.noonwells.wake > 0.0: return "the door didn't stay open"
	return ""

func _burst() -> void:
	Events.emit_event("noonglass_used", {"stack": main.inventory.slots[0]})

func _glass() -> String:
	var g: Noonglass = main.noonwells.glass
	var slots: Array = main.inventory.slots
	for i in slots.size(): slots[i] = null
	slots[0] = {"id": Noonglass.id(), "count": 1, "dur": 40}
	_when(Noonwells.noon_of(w.lat) + 0.1)
	# (three seconds' sun at a time, so the test doesn't take a day)
	for i in 4: g._fill(3.0)
	if int(slots[0].dur) != 40: return "the glass fills down in the well: %d" % slots[0].dur
	main.player.flying = true
	main.player.spawn_at(Vector3(int(w.x) + 9.5, int(w.roof) + 20.0, int(w.z) + 9.5))
	await _ticks(3)
	for i in 4: g._fill(3.0)
	var got := int(slots[0].dur)
	if got < 42 or got > 45: return "twelve seconds of a high sun gave it %d parts" % (got - 40)
	_burst()
	if g.left > 0.0: return "a glass that isn't full works"
	for i in 80: g._fill(4.0)
	if int(slots[0].dur) != 100: return "a day in the sun fills it to %d" % slots[0].dur
	_burst()
	if g.left > 0.0: return "it wastes itself on a bright day"
	_when(Noonwells.noon_of(w.lat) + 0.5)
	for i in 5: g._fill(4.0)
	main.player.spawn_at(Vector3(int(w.x) + 0.5, int(w.y0) + 0.2, int(w.z) + 2.5))
	main.player.flying = false
	await _ticks(20)
	var at := Vector3(int(w.x) + 0.5, int(w.y0), int(w.z) - 1.5)
	var z: Mob = main.mobs.spawn("zombie", at)
	var pig: Mob = main.mobs.spawn("pig", at + Vector3(2, 0, 0))
	var hid: Mob = main.mobs.spawn("zombie", Vector3(int(w.x) - 9.5, int(w.y0), int(w.z) + 2.5))     # (round the corner, in the room)
	await _ticks(2)
	var pig_hp: float = pig.hp
	var hid_hp: float = hid.hp
	_burst()
	if g.left <= 0.0 or int(slots[0].dur) != 0: return "a full glass does nothing at night"
	_burst()
	var there := Vector3(int(w.x) - 9.5, int(w.y0), int(w.z) + 2.5)
	for i in 60:
		hid.body.pos = there                 # (it would come out to you)
		await _ticks(1)
	if g.level() != 15: return "the noon lights the land with %d" % g.level()
	if z.burn <= 0.0: return "the zombie doesn't burn at noon"
	var off: Vector3 = (z.body.pos - main.player.position) * Vector3(1, 0, 1)
	if off.length() < 4.0: return "the zombie doesn't give way to the noon, it's %.1f blocks off" % off.length()
	# (a dead creature is freed a second later: look at them only through is_instance_valid)
	var walled := func() -> bool: return is_instance_valid(hid) and g._walled(main.player.eye_position(), hid.body.pos + Vector3(0, 1.2, 0) - main.player.eye_position())
	if not walled.call(): return "the test's own hiding place isn't one"
	if hid.hp < hid_hp: return "it burns through a wall"
	if not await _until(func() -> bool: return g.left <= 0.0, 20.0): return "the noon never ends"
	if is_instance_valid(z) and z.alive(): return "the zombie outlived ten seconds of noon with %.0f health" % z.hp
	if not is_instance_valid(pig) or pig.hp < pig_hp: return "it burned the pig"
	if g.level() != 0 or g._light.visible: return "the light stayed on"
	return ""
