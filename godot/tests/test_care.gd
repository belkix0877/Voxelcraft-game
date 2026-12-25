extends RefCounted
## A world that remembers how you treat it (world/care.gd).

var tree: SceneTree
var world: VoxelWorld
const O := Vector3i(8, 90, 8)

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame

func _placed(id: int, n := 1) -> void:
	for i in n: Events.emit_event("block_placed", {"id": id, "pos": O + Vector3i(i % 8, 0, 0)})

func _broken(id: int, n := 1) -> void:
	for i in n: Events.emit_event("block_broken", {"id": id, "pos": O + Vector3i(i % 8, 0, 0)})

func test_what_you_do_counts() -> String:
	var c := Care.new(world)
	var r := Vector2i(0, 0)
	_broken(Blocks.LOG, 20)
	var felled: float = c.land[r][0]
	_placed(Blocks.OAK_SAPLING, 4)
	var said := ""
	if not is_equal_approx(felled, -4.0): said = "twenty logs cost %.2f" % felled
	elif float(c.land[r][0]) <= 0.0: said = "replanting four trees doesn't make up for it"
	_placed(Blocks.OAK_SAPLING, 100)
	if said == "" and not is_equal_approx(c.land[r][0], -4.0 + Care.A_DAY): said = "a day of planting adds %.1f" % (float(c.land[r][0]) + 4.0)
	Events.emit_event("mob_killed", {"type": "villager", "pos": Vector3(O), "by_player": false})
	if said == "" and float(c.land[r][0]) < 0.0: said = "you're blamed for what a zombie did"
	Events.emit_event("mob_killed", {"type": "villager", "pos": Vector3(O), "by_player": true})
	if said == "" and float(c.land[r][0]) > -25.0: said = "killing a villager is forgiven"
	c.here = false
	var was: float = c.land[r][0]
	_broken(Blocks.LOG, 9)
	if said == "" and float(c.land[r][0]) != was: said = "what you do in the Emberdeep counts here"
	c.stop()
	c.here = true
	_broken(Blocks.LOG, 9)
	if said == "" and float(c.land[r][0]) != was: said = "it still listens after the world was closed"
	return said

## [logs for the house in the first three days, logs a day after, saplings, wheat, animals, monsters a day] -> where the land
## stands after 5 and after 15 dawns. It should be hard to ruin by accident and easy to mend.
func test_what_kinds_of_players_leave_behind() -> String:
	var who := {
		"an ordinary player who never replants": [[100, 8, 0, 6, 1, 4], -24.0, 40.0],
		"a builder who fells three trees a day": [[150, 15, 0, 0, 1, 0], -49.0, -20.0],
		"the same, a sapling for each tree": [[150, 15, 3, 0, 1, 0], -15.0, 60.0],
		"a woodcutter, sixty logs a day": [[180, 60, 0, 0, 1, 4], -100.0, -60.0],
		"a fighter": [[60, 5, 0, 0, 1, 25], -20.0, 24.0],
		"a gardener": [[40, 5, 5, 12, 0, 4], 0.0, 100.0]}
	for k: String in who:
		var a: Array = who[k][0]
		var c := Care.new(world)
		for d in range(1, 16):
			_broken(Blocks.LOG, a[0] / 3 if d <= 3 else a[1])
			_placed(Blocks.OAK_SAPLING, a[2])
			_placed(Blocks.WHEAT, a[3])
			for i in a[4]: Events.emit_event("mob_killed", {"type": "cow", "pos": Vector3(O), "by_player": true})
			for i in a[5]: Events.emit_event("mob_killed", {"type": "zombie", "pos": Vector3(O), "by_player": true})
			c.dawn(d + 1)
			if d == 5 and k.begins_with("a builder") and c.mood(Vector2i(0, 0)) < -30.0:
				c.stop()
				return "a new house strips the land: %.0f" % c.mood(Vector2i(0, 0))
		c.stop()
		var m := c.mood(Vector2i(0, 0))
		if m < float(who[k][1]) or m > float(who[k][2]): return "%s leaves the land at %.0f" % [k, m]
	return ""

func test_a_log_house_is_no_forest() -> String:
	var c := Care.new(world)
	_placed(Blocks.LOG, 30)
	var said := "" if c.land.is_empty() or is_zero_approx(c.land[Vector2i(0, 0)][0]) else "building with logs mends the land"
	c.stop()
	c = Care.new(world, JSON.parse_string(JSON.stringify(c.to_dict())))
	_broken(Blocks.LOG, 30)
	if said == "" and not c.land.is_empty(): said = "taking your own house down counts as felling"
	_broken(Blocks.LOG, 5)
	c.stop()
	if said == "" and not is_equal_approx(c.land.get(Vector2i(0, 0), [0.0])[0], -1.0): said = "then trees no longer count"
	return said

func test_one_torch_set_and_taken_is_worth_nothing() -> String:
	var c := Care.new(world)
	for i in 40:
		_placed(int(Data.block_ids.TORCH))
		_broken(int(Data.block_ids.TORCH))
	c.stop()
	return "" if absf(c.land[Vector2i(0, 0)][0]) < 0.01 else "it's worth %.1f" % c.land[Vector2i(0, 0)][0]

## the far land reads the mood from a picture, and main.gd has to hand it over, and the meadow's repaint, once both are there
func test_the_far_land_is_told() -> String:
	var c := Care.new(world, {"land": WorldSave.pack([-1, -3, -80, -80, 0, 5, 70, 90, 90, 0])})
	c.stop()
	# (the picture anew each time: a lambda keeps the one it was made with)
	var dot := func(x: int, y: int) -> float: return (c.map_image().get_pixel(posmod(x, 64), posmod(y, 64)).r * 255.0 - 128.0) / 1.27
	if absf(dot.call(-1, -3) + 80.0) > 1.0: return "it's %.1f where the land is at -80" % dot.call(-1, -3)
	if absf(dot.call(0, 0)) > 0.01: return "land nobody touched isn't as it was"
	if absf(dot.call(5, 70)) > 0.01: return "land 4000 blocks away shows here"
	c.add(8, 8, 50.0, false)
	c.dawn(1)
	if absf(dot.call(0, 0) - 5.0) > 1.0: return "a dawn doesn't show: %.1f" % dot.call(0, 0)
	var src := FileAccess.get_file_as_string("res://main.gd")
	return "" if src.find("far.set_care(care.map)") > src.find("care = Care.new(") and src.find("care.repaint = meadow.repaint") > src.find("care = Care.new(") else "main.gd hands it over before there is any"

func test_it_shows_little_by_little() -> String:
	var c := Care.new(world)
	c.stop()
	c.update(0.1, 3.3)
	c.add(8, 8, 90.0, false)
	c.add(100, 8, -90.0, false)
	if c.at(32, 32) != 0.0: return "it shows at once"
	c.update(0.1, 4.2)
	if c.mood(Vector2i(0, 0)) != 0.0: return "it changes before dawn"
	c.update(0.1, 4.3)
	if c.mood(Vector2i(0, 0)) != Care.A_DAWN: return "one dawn moves it by %.1f" % c.mood(Vector2i(0, 0))
	c = Care.new(world, JSON.parse_string(JSON.stringify(c.to_dict())))        # saved, and opened after a week
	c.stop()
	c.update(0.1, 11.3)
	if c.mood(Vector2i(0, 0)) != Care.A_DAWN * 8: return "after eight dawns it's at %.1f" % c.mood(Vector2i(0, 0))
	if Care.stage(c.mood(Vector2i(0, 0))) != 1 or Care.stage(c.mood(Vector2i(1, 0))) != -1: return "it has no words for it"
	if c.report().size() != 2: return "the journal has %d lines" % c.report().size()
	# smooth between the two, and the same seen from either chunk
	var a := c.corners(3, 1)
	var b := c.corners(4, 1)
	if a[1] != b[0] or a[3] != b[2]: return "a seam between two chunks"
	if not (c.at(32, 32) > c.at(50, 32) and c.at(50, 32) > c.at(70, 32) and c.at(70, 32) > c.at(96, 32)): return "it isn't smooth"
	if not c.corners(40, 40).is_empty(): return "far away it changes too"
	return ""

func test_harm_is_forgotten_in_time() -> String:
	var c := Care.new(world)
	c.stop()
	c.add(8, 8, -8.0)
	for i in 30: c.dawn(i)
	return "" if c.land.is_empty() and c.shown.is_empty() else "after a month: %s" % c.land

func test_colours() -> String:
	var green := Color(0.57, 0.74, 0.35)
	var well := Care.coloured(green, 100.0)
	var bad := Care.coloured(green, -100.0)
	if not (well.g > well.r + 0.2 and well.r < green.r): return "thriving land isn't greener: %s" % well
	if bad.r < bad.g or bad.b > bad.g: return "worn land isn't straw: %s" % bad
	if Care.coloured(green, 0.0) != green: return "untouched land changes colour"
	# what the mesher makes of it
	var nine := []
	for z in range(-1, 2):
		for x in range(-1, 2): nine.append(world.get_chunk(x, z))
	var plain: Array = ChunkMesher.new(nine, {}).build()
	var worn: Array = ChunkMesher.new(nine, {"care": PackedFloat32Array([-100, -100, -100, -100])}).build()
	var p: PackedColorArray = plain[0][Mesh.ARRAY_COLOR]
	var w: PackedColorArray = worn[0][Mesh.ARRAY_COLOR]
	var greens := 0
	for col in p: greens += int(col.g > col.r * 1.1)
	var left := 0
	for col in w: left += int(col.g > col.r * 1.1)
	if greens < 50: return "no grass in the chunk to look at"
	return "" if left == 0 else "%d of %d corners stay green" % [left, greens]

func test_grass_and_flowers() -> String:
	var c := Care.new(world)
	c.stop()
	for z in range(-6, 7):
		for x in range(-6, 7):
			world.set_block(O.x + x, O.y, O.z + z, Blocks.GRASS)
			for y in range(1, 6): world.set_block(O.x + x, O.y + y, O.z + z, Blocks.AIR)
	world.set_block(O.x, O.y + 1, O.z, Blocks.BLUE_FLOWER)
	await tree.process_frame
	seed(4242)              # (one run in 25 the flower died before it spread)
	for i in 6000: c.grow_at(O + Vector3i(randi_range(-6, 6), 0, randi_range(-6, 6)), true)
	randomize()
	var blue := 0
	var tall := 0
	for z in range(-6, 7):
		for x in range(-6, 7):
			var id := world.get_block(O.x + x, O.y + 1, O.z + z)
			blue += int(id == Blocks.BLUE_FLOWER)
			tall += int(id == Blocks.TALL_GRASS)
	if blue < 3: return "the flower didn't spread (%d)" % blue
	if blue + tall > 60: return "it's overgrown: %d flowers and %d tall grass on 169 blocks" % [blue, tall]
	for i in 6000: c.grow_at(O + Vector3i(randi_range(-6, 6), 0, randi_range(-6, 6)), false)
	var still := 0
	for z in range(-6, 7):
		for x in range(-6, 7):
			var id := world.get_block(O.x + x, O.y + 1, O.z + z)
			still += int(id == Blocks.BLUE_FLOWER)
			if id == Blocks.TALL_GRASS: return "tall grass stands on worn land"
	return "" if still == blue else "it took your flowers"

func test_villagers_leave_and_come_home() -> String:
	var c := Care.new(world)
	c.stop()
	var vs: Array = world.gen.structures.villages_near(-1500, -1500, 1500, 1500)
	if vs.is_empty(): return "no village to look at"
	var v: Dictionary = vs[0]
	var id := String(v.id)
	var all: int = world.gen.structures.residents(v).size()
	c.add(float(v.x), float(v.z), -100.0)
	for i in 8: c.dawn(i)
	if not c.gone.is_empty(): return "they leave too soon"
	for i in range(8, 60):
		c.add(float(v.x), float(v.z), -100.0)
		c.dawn(i)
	var went: int = c.gone[id].size() - 1 if c.gone.has(id) else 0
	if went != maxi(0, all - Care.STAY): return "%d of %d left" % [went, all]
	c = Care.new(world, JSON.parse_string(JSON.stringify(c.to_dict())))
	c.stop()
	var n := 0
	for res: Dictionary in world.gen.structures.residents(v): n += int(c.left(id, int(res.vi)))
	if n != went: return "after loading %d are gone, not %d" % [n, went]
	c.add(float(v.x), float(v.z), 200.0, false)
	for i in range(60, 120): c.dawn(i)
	return "" if c.gone.is_empty() else "they don't come home: %s" % c.gone

## who has had enough walks away from the well
func test_who_leaves_walks_out() -> String:
	var c := Mob.Ctx.new()
	c.world = world
	var said := ""
	for i in 20:                # (one of them might stroll that way by chance)
		var side := Vector2.from_angle(TAU * i / 20.0)
		var v := Villager.new()
		tree.root.add_child(v)
		v.setup("villager", MobManager.defs()["villager"], world, null)
		v.set_villager("farmer", Vector2(8, 8), "a", 0, [])
		v.body.pos = Vector3(8 + side.x * 4.0, 70, 8 + side.y * 4.0)
		v.moving_out = true
		v.ai_t = 0.0
		v.think(0.05, c, Vector3(30, 0, 0), 30.0)
		var out := Vector2(sin(v.target_yaw), cos(v.target_yaw)).dot(side)
		if not v.walking or out < 0.5: said = "number %d: walking %s, %.2f of the way out" % [i, v.walking, out]
		v.queue_free()
	return said

func test_zz_cleanup() -> String:
	world.queue_free()
	await tree.process_frame
	return ""
