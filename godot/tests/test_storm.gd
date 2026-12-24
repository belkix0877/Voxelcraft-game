extends RefCounted
## Weather you can read (world/storm.gd): its stages, the player's own numbers for storms, the signs before and after, saves
## from before it, and creatures making for cover.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_you_can_see_it_coming() -> String:
	seed(11)
	var s := Storm.new({"timer": 5.0})
	var stormy := 0
	var seen := 0
	var last := s.stage
	var gloomy_first := true
	var most_wind := 0.0
	var last_rain := 0.0
	var last_sky := 0.0
	var last_wind := s.wind
	var leads := {}
	var lasts := {}
	for i in 400000:       # about 55 hours
		s.step(0.5)
		if absf(s.rain - last_rain) > 0.07 or absf(s.overcast() - last_sky) > 0.07: return "the sky jumps in stage %d" % s.stage
		if absf(s.wind - last_wind) > 0.05: return "the wind jumps"
		last_rain = s.rain; last_sky = s.overcast(); last_wind = s.wind
		if s.stage == last: continue
		if s.stage != (last + 1) % 5: return "stage %d came after %d" % [s.stage, last]
		last = s.stage
		match s.stage:
			Storm.LIGHT:
				seen += 1
				if s.gloom < 0.9: gloomy_first = false
				if s.rain > 0.05: return "it rains before the clouds have closed"
				if s.thunder:
					stormy += 1
					most_wind = maxf(most_wind, s.wind)
					leads[0 if s.timer < 11.0 else (1 if s.timer < 76.0 else 2)] = true
					if s.timer > 180.0: return "%.0f s of light rain before a storm" % s.timer
			Storm.FULL:
				if s.thunder: lasts[s.timer] = true
			Storm.BREAK:
				if s.gloom < 0.9: return "the sky opens while it pours"
	if not gloomy_first: return "rain from a sky that hasn't closed"
	if seen < 60 or stormy < seen * 0.2 or stormy > seen * 0.5: return "%d of %d were thunderstorms" % [stormy, seen]
	if most_wind < 0.75: return "no gale before a storm"
	if leads.size() < 3: return "storms don't build up in 10 s, a minute and three"
	if lasts.size() != 3 or not lasts.has(1200.0): return "storms last %s" % [lasts.keys()]
	return ""

func test_an_old_world_wakes_in_its_own_weather() -> String:
	var s := Storm.new({"rain": 1.0, "target": 1.0, "timer": 90.0})
	if s.stage != Storm.FULL or not s.thunder or s.timer != 90.0: return "a storm from before is stage %d" % s.stage
	s = Storm.new({"rain": 0.0, "target": 0.0, "timer": 200.0})
	if s.stage != Storm.CLEAR or s.overcast() > 0.0: return "a fair day from before isn't fair"
	s.enter(Storm.GATHER)
	for i in 100: s.step(0.25)
	var b := Storm.new(JSON.parse_string(JSON.stringify(s.to_dict())))
	if b.stage != s.stage or b.thunder != s.thunder or absf(b.gloom - s.gloom) > 0.02 or absf(b.through() - s.through()) > 0.02: return "a gathering storm isn't saved"
	return ""

func test_the_sky_never_lies() -> String:
	seed(5)
	var red := 0
	for n in 60:
		var s := Storm.new({"timer": randf_range(60.0, 1100.0), "brews": n % 2 == 0})
		if s.red_dusk(0.02, false) > 0.0: return "a red dawn"
		if s.red_dusk(0.6, true) > 0.0: return "a red afternoon"
		var said := s.red_dusk(0.02, true) > 0.6
		if said: red += 1
		var ring := s.moon_ring(-0.6, true) > 0.0
		if s.moon_ring(-0.6, false) > 0.0: return "a ring round the moon where it never snows"
		var came := 0.0
		while s.stage != Storm.FULL and came < 2400.0:
			s.step(1.0)
			came += 1.0
		if said != s.thunder: return "a %s dusk, and then %s" % ["red" if said else "plain", "thunder" if s.thunder else "a shower"]
		if said and came > 1500.0: return "the storm came %.0f s after the red dusk" % came
		if ring and came > 800.0: return "the snow came %.0f s after the ring" % came
	return "" if red == 30 else "%d red dusks in 60, 30 storms" % red

func test_blizzards_and_dust() -> String:
	var s := Storm.new({"timer": 10.0, "brews": true})
	if s.rage(false) > 0.0: return "a blizzard on a fair day"
	s.enter(Storm.GATHER)
	s.enter(Storm.FULL)
	s.timer = 1200.0; s.length = 1200.0
	if s.rage(false) < 1.0 or s.rage(true) < 1.0: return "no storm in the storm"
	for i in 600: s.step(1.0)
	if s.rage(true) > 0.2: return "the dust still blows after ten minutes"
	if s.rage(false) < 1.0: return "the blizzard gave up"
	s.thunder = false
	if s.rage(false) > 0.0: return "a shower is a blizzard"
	if Weather.sight(400.0, 0.0) != 400.0 or absf(Weather.sight(400.0, 1.0) - 30.0) > 0.5: return "you see %.0f blocks in the thick of it" % Weather.sight(400.0, 1.0)
	return ""

func test_it_goes_on_while_you_sleep() -> String:
	var s := Storm.new({"timer": 90.0})
	s.enter(Storm.FULL)
	s.timer = 299.0
	s.skip(612.0)                       # from dusk to morning
	if s.stage == Storm.FULL: return "the storm waited for you to wake up"
	s = Storm.new({"timer": 1000.0})
	s.skip(600.0)
	return "" if absf(s.timer - 400.0) < 2.0 else "600 s asleep are %.0f to the weather" % (1000.0 - s.timer)

func test_the_signs() -> String:
	var s := Storm.new({"timer": 100.0})
	if s.front() != 0.0 or s.rainbow(0.3) > 0.0: return "signs on a fair day"
	s.enter(Storm.GATHER)
	s.gloom = 0.5
	if s.front() < 0.5: return "the clouds don't come in from windward"
	s.enter(Storm.BREAK)
	s.timer = s.length * 0.5
	if s.front() > -0.5: return "it doesn't clear from windward"
	if s.rainbow(0.3) < 0.9: return "no rainbow with a low sun"
	if s.rainbow(0.9) > 0.0 or s.rainbow(-0.2) > 0.0: return "a rainbow at noon or at night"
	var still := Weather.slant(0.1, false)
	var gale := Weather.slant(1.0, false)
	if still.y > -0.99 or gale.x < 0.3 or gale.y > -0.5: return "rain falls %s in a gale" % gale
	return ""

func test_they_make_for_cover() -> String:
	var world := VoxelWorld.new(99)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and world.meshed_around(Vector3(8, 70, 8), 1).x < 9:
		world.update(Vector3(8, 70, 8), 50.0)
		await tree.process_frame
	for z in range(-6, 22):
		for x in range(-6, 22):
			world.set_block(x, 90, z, Blocks.STONE)
			for y in range(91, 96): world.set_block(x, y, z, Blocks.AIR)
	var err := ""
	var feet := Vector3(8.5, 91, 8.5)
	if Cover.covered(world, feet): err = "the open sky is cover"
	if err == "" and Cover.find(world, feet, 10.0) != feet: err = "it found cover where there is none"
	for z in range(6, 11):
		for x in range(12, 17): world.set_block(x, 94, z, Blocks.LEAVES)
	var found := 0
	for i in 60:
		var at := Cover.find(world, feet, 10.0)
		if at == feet: continue
		found += 1
		if not Cover.covered(world, at): err = "it went to %s, in the open" % at
	if err == "" and found < 6: err = "found the tree %d times in 60" % found
	if err == "" and not Cover.covered(world, Vector3(14.5, 91, 8.5)): err = "a tree is no cover"
	world.queue_free()
	await tree.process_frame
	return err
