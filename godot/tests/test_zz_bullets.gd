extends RefCounted
## Rounds that fly (entities/bullets.gd): how far they fall and how long they take, that nothing between two ticks is jumped over, that
## up close a shot lands as it's fired, water, the edge of the land, and that nothing is left behind in the air.

const TABLE := {      # docs/design/BULLETS.md: blocks out -> [against the line you look along, seconds]
	"SIDEARM": {20: [0.0, 0.13], 40: [-0.25, 0.27], 60: [-0.81, 0.43], 90: [-2.44, 0.70]},
	"REPEATER": {20: [0.02, 0.10], 40: [-0.12, 0.21], 60: [-0.45, 0.33], 90: [-1.39, 0.54]},
	"REVOLVER": {20: [0.0, 0.11], 40: [-0.19, 0.23], 60: [-0.61, 0.37], 90: [-1.80, 0.60]},
	"SCATTERGUN": {20: [-0.04, 0.15], 40: [-0.49, 0.34], 60: [-1.61, 0.59], 90: [-5.49, 1.08]},
	"LONG_RIFLE": {20: [0.05, 0.08], 60: [-0.15, 0.26], 90: [-0.60, 0.39], 120: [-1.34, 0.54]},
}

var main: Node
var tree: SceneTree = Engine.get_main_loop()
var p: Player
var w: Weapons
var bl: Bullets
var b: Vector3i

func test_numbers() -> String:
	for k: String in TABLE:
		var g := Guns.spec(int(Data.item_ids[k]))
		for d: int in TABLE[k]:
			var want: Array = TABLE[k][d]
			var is_ := Guns.fall_at(g, d)
			if absf(is_.x - want[0]) > 0.02 + 0.02 * absf(want[0]) or absf(is_.y - want[1]) > 0.015: return "%s at %d: %.2f blocks, %.2f s, wanted %s" % [k, d, is_.x, is_.y, want]
		# close by it's never more than a finger off the line
		for d in range(1, int(g.set_for) + 1):
			var high := Guns.fall_at(g, d).x
			if high < -0.01 or high > 0.08: return "%s at %d blocks is %.2f off the line" % [k, d, high]
	var pistol := Guns.spec(int(Data.item_ids.SIDEARM))
	var rifle := Guns.spec(int(Data.item_ids.LONG_RIFLE))
	for x in [[pistol, 10.0, 1.0], [pistol, 30.0, 1.0], [pistol, 40.0, 0.85], [pistol, 50.0, 0.7], [pistol, 90.0, 0.7], [rifle, 120.0, 1.0]]:
		if absf(Guns.left_at(x[0], x[1]) - x[2]) > 0.001: return "at %.0f blocks %.2f of the damage is left, wanted %.2f" % [x[1], Guns.left_at(x[0], x[1]), x[2]]
	return ""

func _frames(n: int) -> void:
	for i in n: await tree.physics_frame

func test_in_a_world() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var view_was = Settings.get_value("render_distance")
	Settings.set_value("render_distance", 6)
	var info := Game.create_world("Bullets test", "2024", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000: await _frames(1)
	var bad := "never reached PLAYING"
	if Game.state == Game.State.PLAYING:
		w = main.weapons
		p = main.player
		bl = main.mobs.bullets
		main.mobs.spawning = false
		main.mobs.clear()
		b = Vector3i(floori(p.position.x), 118, floori(p.position.z))
		for i in 600:
			if range(64).all(func(z): return main.world.is_ready_at(b.x, b.z - z)): break
			await _frames(1)
		main.sim.clear()
		bad = await _run()
	Settings.set_value("render_distance", view_was)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return bad

## a round from there, southwards along a lane cleared for it
func _loose(k: String, from: Vector3, way := Vector3(0, 0, -1)) -> Bullets.Shot:
	var s := Bullets.Shot.new(w, Guns.spec(int(Data.item_ids[k])), p.position)
	bl.loose(from, way, s)
	return s

func _run() -> String:
	# a lane high over the land
	var world: VoxelWorld = main.world
	p.set_physics_process(false)
	main.mobs.set_physics_process(false)      # (ticked by hand)
	var eye := Vector3(b) + Vector3(0.5, 0.5, 0.5)
	for z in 60: if not world.is_ready_at(b.x, b.z - z): return "the lane isn't there, %d blocks out" % z
	# 1 a wall one block thick, wherever it stands: hit, never jumped, at any length of tick
	for k: String in TABLE:
		for far: int in [5, 23, 37, 50]:
			var g := Guns.spec(int(Data.item_ids[k]))
			for x in 3: for y in 7: world.set_block(b.x - 1 + x, b.y - 5 + y, b.z - far, Blocks.GLASS)
			for dt: float in [1.0 / 20.0, 1.0 / 60.0, 1.0 / 144.0]:
				world.set_block(b.x, b.y, b.z - far, Blocks.GLASS)
				var low := 0
				_loose(k, eye)
				var t := Bullets.AT_ONCE * Bullets.TICK
				if far == 5 and bl.count() > 0: return "%s: five blocks off it hasn't landed at once" % k
				while bl.count() > 0 and t < 3.0:
					bl.tick(dt)
					t += dt
				for y in 7: if world.get_block(b.x, b.y - 5 + y, b.z - far) == Blocks.AIR: low = y - 5; world.set_block(b.x, b.y - 5 + y, b.z - far, Blocks.GLASS)
				var want := Guns.fall_at(g, far - 0.5)
				if low != floori(0.5 + want.x): return "%s, glass at %d blocks, %.3f s a tick: broken %d high, wanted %d" % [k, far, dt, low, floori(0.5 + want.x)]
				if far > 20 and absf(t - want.y) > dt + 0.02: return "%s: %.2f s to %d blocks, wanted %.2f" % [k, t, far, want.y]
			for x in 3: for y in 7: world.set_block(b.x - 1 + x, b.y - 5 + y, b.z - far, Blocks.AIR)
	# (the lines in the rifle's scope lie where its round is, whatever the player's view)
	var rifle := Items.mk_stack(int(Data.item_ids.LONG_RIFLE))
	rifle.att = ["scope"]
	var fov_was = Settings.get_value("fov")
	for fov: float in [60.0, 90.0]:
		Settings.set_value("fov", fov)
		var lines := w.scope_marks(rifle)
		for n in 3:
			var d := float([80, 100, 120][n])
			var seen := atan(float(lines[n]) * tan(deg_to_rad(fov * Weapons.scope_zoom(rifle) * 0.5)))
			if absf(d * tan(seen) + Guns.fall_at(Guns.spec(int(rifle.id)), d).x) > 0.02: return "the scope's line for %.0f blocks is off, view %.0f" % [d, fov]
	Settings.set_value("fov", fov_was)
	# 2 a creature that crosses in the meantime is hit where it is when the round gets there, with what's left at that distance
	for z in range(38, 43): for x in range(-3, 4): world.set_block(b.x + x, b.y - 2, b.z - z, Blocks.STONE)
	var m: Mob = main.mobs.spawn("zombie", Vector3(b.x + 0.5, b.y - 1, b.z - 39.5))
	if m == null: return "no zombie on its platform"
	m.max_hp = 9999.0
	m.hp = 9999.0
	var s := _loose("SIDEARM", eye)
	if m.hp < 9999.0: return "forty blocks off it's hit at once"
	m.body.pos.x += 2.0      # it has stepped aside
	while bl.count() > 0: bl.tick(Bullets.TICK)
	if m.hp < 9999.0: return "hit where it stood when the shot went off"
	m.body.pos.x -= 2.0
	s = _loose("SIDEARM", eye)
	while bl.count() > 0: bl.tick(Bullets.TICK)
	var took := 9999.0 - m.hp
	var half: float = float(s.spec.dmg) * 0.85
	if absf(took - half) > 0.05: return "at forty blocks a Sidearm takes %.2f, wanted %.2f" % [took, half]
	# (and it's thrown the way the round flew, not where you look now)
	p.yaw = PI
	m.struck = {}
	_loose("SIDEARM", eye)
	while bl.count() > 0: bl.tick(Bullets.TICK)
	if m.struck.is_empty() or (m.struck.way as Vector3).z > -0.9 or (m.struck.at as Vector3).distance_to(Vector3(b.x + 0.5, b.y + 0.3, b.z - 39.2)) > 0.6: return "thrown the wrong way: %s" % m.struck
	# 3 a creature that dies, or is gone, before the round lands
	s = _loose("LONG_RIFLE", eye)
	main.mobs.clear()
	if bl.count() > 0: return "a round outlives the creatures' clearing (a journey, another world)"
	m = main.mobs.spawn("zombie", Vector3(b.x + 0.5, b.y - 1, b.z - 39.5))
	s = _loose("REPEATER", eye)
	s.struck[m] = 1
	s.fresh = true
	main.mobs.mobs.erase(m)
	m.free()
	while bl.count() > 0: bl.tick(Bullets.TICK)
	w.give(s)
	if not s.struck.is_empty(): return "a creature that's gone still counts"
	# 4 the pellets of one shot count as one blow, landing one tick after another
	m = main.mobs.spawn("zombie", Vector3(b.x + 0.5, b.y - 1, b.z - 39.5))
	m.max_hp = 9999.0
	m.hp = 9999.0
	s = _loose("SCATTERGUN", eye, Vector3(0, 0.012, -1).normalized())
	for i in 3: bl.tick(Bullets.TICK)
	bl.loose(eye, Vector3(0, 0.012, -1).normalized(), s)
	while bl.count() > 0: bl.tick(Bullets.TICK)
	if int(s.struck.get(m, 0)) != 2: return "two pellets: %s landed" % s.struck.get(m, 0)
	if absf(float(m.struck.all) - (9999.0 - m.hp)) > 0.01: return "two pellets of a shot make a blow of %.2f, they took %.2f" % [m.struck.all, 9999.0 - m.hp]
	_loose("SCATTERGUN", eye, Vector3(0, 0.012, -1).normalized())
	while bl.count() > 0: bl.tick(Bullets.TICK)
	if absf(float(m.struck.all) - float(s.spec.dmg) * 0.85) > 0.05: return "another shot's pellet is counted along: %.2f" % m.struck.all
	main.mobs.clear()
	for z in range(38, 43): for x in range(-3, 4): world.set_block(b.x + x, b.y - 2, b.z - z, Blocks.AIR)
	# 5 water: through three blocks and into the glass behind, but not through six
	for deep: int in [3, 6]:
		for x in 3: for y in 3: for z in deep: world.set_block(b.x - 1 + x, b.y - 1 + y, b.z - 10 - z, Blocks.WATER)
		world.set_block(b.x, b.y, b.z - 10 - deep, Blocks.GLASS)
		_loose("LONG_RIFLE", eye)
		while bl.count() > 0: bl.tick(Bullets.TICK)
		if (world.get_block(b.x, b.y, b.z - 10 - deep) == Blocks.AIR) != (deep == 3): return "%d blocks of water: the glass behind is %s" % [deep, "whole" if deep == 3 else "broken"]
		for x in 3: for y in 3: for z in deep + 1: world.set_block(b.x - 1 + x, b.y - 1 + y, b.z - 10 - z, Blocks.AIR)
	# 6 no further than it reaches, and gone where there's no land yet
	for k in ["SIDEARM", "LONG_RIFLE"]:
		s = _loose(k, eye, Vector3(0, 1, 0))
		var most := 0.0
		var n := 0
		while bl.count() > 0 and n < 400:
			most = maxf(most, bl._flown[0])
			bl.tick(Bullets.TICK)
			n += 1
		if n >= 400 or most > float(s.spec.get("range", 90.0)) or most < float(s.spec.get("range", 90.0)) - 7.0: return "%s flies %.0f blocks (%d ticks)" % [k, most, n]
	bl.loose(Vector3(b.x + 6000, 100, b.z), Vector3(0, 0, -1), s)
	if bl.count() > 0: return "it flies on where there's no land"
	# 7 never more than so many, and the oldest is seen to its end
	world.set_block(b.x, b.y, b.z - 50, Blocks.GLASS)
	world.set_block(b.x, b.y - 1, b.z - 50, Blocks.GLASS)
	_loose("REPEATER", eye)
	for i in Bullets.MOST: _loose("REPEATER", eye, Vector3(0, 1, 0))
	if bl.count() != Bullets.MOST: return "%d in the air" % bl.count()
	if world.get_block(b.x, b.y, b.z - 50) != Blocks.AIR and world.get_block(b.x, b.y - 1, b.z - 50) != Blocks.AIR: return "the oldest never landed"
	bl.clear()
	# 8 it hangs still while the game does
	main.mobs.set_physics_process(true)
	_loose("REPEATER", eye, Vector3(0, 1, 0))
	Game.set_state(Game.State.PAUSED)
	var hung: Vector3 = bl._at[0]
	await _frames(5)
	if bl.count() != 1 or bl._at[0] != hung: return "it flies on while the game is paused"
	Game.set_state(Game.State.PLAYING)
	for i in 120: if bl.count() > 0: await _frames(1)
	return "" if bl.count() == 0 else "it never comes down"
