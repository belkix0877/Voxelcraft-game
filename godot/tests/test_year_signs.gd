extends RefCounted
## how the year sounds and moves (world/year_signs.gd)

var _s: Seasons

func _world(day: int) -> VoxelWorld:
	var w := VoxelWorld.new(4242, 4)
	(Engine.get_main_loop() as SceneTree).root.add_child(w)
	var c := Chunk.new(0, 0)
	for i in Blocks.AREA * 64: c.blocks[i] = Blocks.STONE if i < Blocks.AREA * 63 else Blocks.GRASS
	c.finish_generation()
	c.stage = Chunk.Stage.READY
	w.chunks[Vector2i(0, 0)] = c
	_s = Seasons.new(w, {})
	_s.today = float(day) + 0.5
	_s.settle()
	return w

func _done(w: VoxelWorld, err: String) -> String:
	w.free()
	_s.world = null
	_s.stop()
	return err

## snow lies on whatever is in the open, and only there, and only in winter
func test_steps_crunch_where_snow_lies() -> String:
	var w := _world(46)
	var at := Vector3(8.5, 64.0, 8.5)
	if YearSigns.ground(w, at, Blocks.GRASS) != "snow": return _done(w, "in Deepfrost grass sounds like " + YearSigns.ground(w, at, Blocks.GRASS))
	if YearSigns.ground(w, at, Blocks.STONE) != "snow": return _done(w, "a snowed-up stone path doesn't crunch")
	if YearSigns.ground(w, at, Blocks.ICE) == "snow": return _done(w, "bare ice crunches")
	w.chunks[Vector2i(0, 0)].heights.fill(70)        # a wide roof overhead
	if YearSigns.ground(w, at, Blocks.PLANKS) == "snow": return _done(w, "a floor indoors crunches")
	w.chunks[Vector2i(0, 0)].heights.fill(63)
	_s.today = 16.5; _s.settle()
	if YearSigns.ground(w, at, Blocks.GRASS) != "grass": return _done(w, "it crunches in summer")
	_s.today = 46.5; _s.settle(); _s.over = false
	if YearSigns.ground(w, at, Blocks.GRASS) != "grass": return _done(w, "it crunches in another world")
	return _done(w, "")

## you see your breath in the frost, not in summer, not beside a fire
func test_breath_shows_in_the_cold() -> String:
	var day := Game.daylight
	Game.daylight = 1.0
	var w := _world(46)
	var at := Vector3(8.5, 65.6, 8.5)
	var err := ""
	if not YearSigns.frosty(w, at): err = "no breath in Deepfrost"
	var c: Chunk = w.chunks[Vector2i(0, 0)]
	c.blocks[9 + 8 * 16 + 64 * Blocks.AREA] = Blocks.TORCH
	c.finish_generation()
	if err == "" and YearSigns.frosty(w, at): err = "breath shows beside a torch"
	c.blocks[9 + 8 * 16 + 64 * Blocks.AREA] = Blocks.AIR
	c.finish_generation()
	c.stage = Chunk.Stage.READY
	_s.today = 16.5
	if err == "" and YearSigns.frosty(w, at): err = "breath shows in summer"
	Game.daylight = day
	return _done(w, err)

## nothing sings as in spring; snow brings quiet, and no cricket sings in it
func test_who_sings_when() -> String:
	var w := _world(5)
	var at := Vector3(8.5, 65.6, 8.5)
	var spring := YearSigns.voices(at)
	_s.today = 16.5; _s.settle()
	var summer := YearSigns.voices(at)
	_s.today = 46.5; _s.settle()
	var winter := YearSigns.voices(at)
	if not spring.birds > summer.birds: return _done(w, "birds: spring %.2f, summer %.2f" % [spring.birds, summer.birds])
	if winter.birds > 0.3 or winter.birds <= 0.0: return _done(w, "birds in winter: %.2f" % winter.birds)
	if summer.crickets < 0.99 or winter.crickets > 0.01: return _done(w, "crickets: summer %.2f, winter %.2f" % [summer.crickets, winter.crickets])
	if summer.still > 0.0 or winter.still < 0.9: return _done(w, "still: summer %.2f, winter %.2f" % [summer.still, winter.still])
	return _done(w, "")

## leaves come loose from an oak in autumn, reach the ground, lie there and go; a pine keeps its own
func test_leaves_fall_in_autumn() -> String:
	var w := _world(31)
	var c: Chunk = w.chunks[Vector2i(0, 0)]
	var p := Player.new()
	p.world = w
	p.position = Vector3(8.5, 64.0, 8.5)
	var s := YearSigns.new()
	s.setup(w, p)
	s.rnd.seed = 3
	var counts := {}
	for id in [Blocks.LEAVES, Blocks.PINE_LEAVES]:
		for i in 256: c.blocks[i + 69 * 256] = id
		var fell := 0; var lay := 0
		for i in 60 * 14:
			s.update(1.0 / 60, 0.3)
			fell = maxi(fell, s._leaves.size())
			for l in s._leaves:
				if l[5] >= 0.0:
					lay += 1
					if absf(l[0].y - 64.03) > 0.05: s.free(); p.free(); return _done(w, "a leaf lies at %.2f, the ground is at 64" % l[0].y)
		counts[id] = [fell, lay]
		s.clear()
	s.free(); p.free()
	if counts[Blocks.LEAVES][0] < 5 or counts[Blocks.LEAVES][1] == 0: return _done(w, "under oaks: %s" % str(counts))
	if counts[Blocks.PINE_LEAVES][0] > 0: return _done(w, "a pine sheds")
	return _done(w, "")

## breath comes from the front of each creature's head, whatever it looks like
func test_every_mouth_is_found() -> String:
	for type in YearSigns.BREATHES:
		var model := MobModel.new("villager_smith" if type == "villager" else type)
		var how := YearSigns.mouth_of(model)
		model.free()
		if int(how[0]) < 0: return "%s: its model has no head" % type
		if (how[1] as Vector3).z < 0.1: return "%s: its mouth is at %s" % [type, how[1]]
	return ""

## on ice you glide on after you stop walking, on stone you don't
func test_you_glide_on_ice() -> String:
	var went := {}
	for id in [Blocks.STONE, Blocks.ICE]:
		var w := _world(46)
		var c: Chunk = w.chunks[Vector2i(0, 0)]
		for i in Blocks.AREA: c.blocks[i + 63 * Blocks.AREA] = id
		c.finish_generation()
		c.stage = Chunk.Stage.READY
		var p := Player.new()
		w.add_child(p)
		p.set_physics_process(false); p.set_process(false)
		p.world = w
		p.position = Vector3(3.5, 64.0, 8.5)
		for i in 5: p._physics_process(1.0 / 60)
		p.vel = Vector3(4.3, 0, 0)
		var was := Game.state
		Game.state = Game.State.PLAYING
		for i in 60: p._physics_process(1.0 / 60)
		Game.state = was
		went[id] = p.position.x - 3.5
		_done(w, "")
	if went[Blocks.STONE] > 0.6: return "on stone it went on for %.2f blocks" % went[Blocks.STONE]
	if went[Blocks.ICE] < 1.0 or went[Blocks.ICE] > 2.5: return "on ice it went on for %.2f blocks" % went[Blocks.ICE]
	return ""

## a long night isn't a harder one: what roams is spread through it
func test_long_nights_are_thinner() -> String:
	var w := _world(5)
	var k := {}
	for d in [["spring", 54.0, 35.0], ["summer", 9.0, 35.0], ["winter", 39.0, 35.0], ["pole", 39.0, 85.0]]:
		_s.today = d[1]; _s.lat = d[2]
		k[d[0]] = Spawner.long_night()
	if absf(k.spring - 1.0) > 0.02 or k.summer != 1.0: return _done(w, "spring %.2f, summer %.2f" % [k.spring, k.summer])
	if k.winter < 0.75 or k.winter > 0.9: return _done(w, "winter at home: %.2f" % k.winter)
	if k.pole != 0.5: return _done(w, "polar winter: %.2f" % k.pole)
	return _done(w, "")
