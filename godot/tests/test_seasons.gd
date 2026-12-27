extends RefCounted
## The year, the climate and the sky's paths (world/seasons.gd)

func _s(day := 1, gen := 4, sd := 4242) -> Seasons:
	var w := VoxelWorld.new(sd, gen)
	var s := Seasons.new(w, {"day": day, "time": 0.5})
	return s

func _end(s: Seasons) -> void:
	s.world.free()
	s.world = null
	s.stop()

func test_the_calendar() -> String:
	var s := _s()
	var err := ""
	if s.date() != "Spring, the 8th of Thaw": err = "a world begins on: " + s.date()
	var want := {4: "Spring, the 1st of Bloom", 9: "Summer, the 6th of Bloom", 24: "Autumn, the 1st of Harvest", 39: "Winter, the 6th of Leaffall", 54: "Spring, the 1st of Thaw"}
	for d in want:
		s.today = d + 0.5
		if s.date() != want[d] and err == "": err = "day %d is %s, want %s" % [d, s.date(), want[d]]
	s.today = 9.5; s.lat = -30.0
	if s.date() != "Winter, the 6th of Bloom" and err == "": err = "south of the equator: " + s.date()
	s.lat = 2.0
	if s.date() != "The 6th of Bloom" and err == "": err = "on the equator: " + s.date()
	if s.year() != 1 and err == "": err = "year %d" % s.year()
	_end(s)
	return err

## a world from before 1.3 opens in spring, whatever its day, and what is saved comes back the same
func test_old_worlds_open_in_spring_and_the_year_is_saved() -> String:
	for d in [1, 47, 200]:
		var s := _s(d, 3)
		if s.date() != "Spring, the 8th of Thaw":
			var was := s.date(); _end(s)
			return "day %d opens on %s" % [d, was]
		s.today = d + 31.5
		s.lies = [-0.4, 0.3]
		var w := s.world
		var again := Seasons.new(w, {"day": d + 31, "time": 0.5, "seasons": JSON.parse_string(JSON.stringify(s.to_dict()))})
		var same := again.date() == s.date() and absf(again.lies[0] + 0.4) < 0.002
		_end(s); again.stop()
		if not same: return "not the same after a save"
	return ""

func test_the_sun_and_the_moon() -> String:
	var s := _s()
	s.lat = 35.0
	var day_len := {}
	for yd in [0.0, 15.0, 45.0]:
		s.today = 1.0 + yd - s.from + Seasons.YEAR
		day_len[yd] = 24.0 - s.sunrise() * 48.0
		var up := s.sun_dir(s.sunrise()).y
		if absf(up) > 0.02: _end(s); return "the sun stands at %.2f when it rises" % up
		if s.sun_dir(0.5).z < 0.0: _end(s); return "at noon the sun isn't in the south"
		if s.sun_dir(0.3).x < 0.0: _end(s); return "the sun doesn't rise in the east"
	if absf(day_len[0.0] - 12.0) > 0.1 or day_len[15.0] < 14.0 or day_len[45.0] > 10.0:
		_end(s); return "days are %s hours long" % str(day_len)
	# full on the first: opposite the sun, up all night; new on the sixth: beside it
	s.today = 1.0 + 10.0 - s.from + 0.9
	var full := s.moon_lit()
	var apart := s.moon_dir(0.9).dot(s.sun_dir(0.9))
	s.today += 5.0
	var dark := s.moon_lit()
	var together := s.moon_dir(0.5).dot(s.sun_dir(0.5))
	# the far north: no sun at all in winter, no night in summer
	s.lat = 88.0
	s.today = 1.0 + 45.0 - s.from
	var noon := s.sun_dir(0.5).y
	s.today = 1.0 + 15.0 - s.from
	var midnight := s.sun_dir(0.0).y
	_end(s)
	if full < 0.97 or apart > -0.95: return "no full moon on the first (%.2f, %.2f)" % [full, apart]
	if dark > 0.03 or together < 0.95: return "no new moon on the sixth (%.2f, %.2f)" % [dark, together]
	if noon > 0.0: return "the sun rises in a polar winter"
	if midnight < 0.0: return "it gets dark in a polar summer"
	return ""

func test_climate_by_place() -> String:
	if absf(Seasons.latitude(0.0, 4) - 35.0) > 0.01 or absf(Seasons.latitude(3500.0, 4)) > 0.01 or absf(Seasons.latitude(-5500.0, 4) - 90.0) > 0.1: return "the latitudes are off"
	if Seasons.latitude(-9000.0, 3) != 35.0: return "an old world got a pole"
	var g := WorldGen.new(4242); g.gen_version = 4
	var old := WorldGen.new(4242); old.gen_version = 3
	var warm := {}
	for z in [-5500, 0, 3500]:
		var t := 0.0
		for i in 60: t += g.warmth_at(i * 330.0 - 9000.0, z)
		warm[z] = t / 60.0
	if warm[-5500] > -0.9 or warm[3500] < 0.3 or absf(warm[0]) > 0.2: return "warmth by latitude: %s" % str(warm)
	var desert := 0; var ice := 0
	for i in 200:
		var x := i * 97 - 9000
		if g.biome_at(x, 3500) == WorldGen.BIOME_DESERT: desert += 1
		if g.biome_at(x, -5000) == WorldGen.BIOME_SNOWY: ice += 1
		if g.surface_height(x, -5000) != old.surface_height(x, -5000): return "the land itself moved"
		# (the picture of the climate and the land agree)
		var c := g._column(x, 700.0)
		var h := maxf(0.0, c[WorldGen.C_H] - WorldGen.SEA - 24.0) * 0.011
		if absf(c[WorldGen.C_T] - (g.warmth_at(x, 700.0) - h)) > 0.0001: return "warmth_at and _column disagree"
	if desert < 20 or ice < 40: return "%d of 200 desert at the equator, %d snow in the far north" % [desert, ice]
	return ""

## snow comes when it falls in the cold, not before, and goes when it's warm
func test_snow_comes_and_goes() -> String:
	var s := _s()
	s.lat = 35.0
	var at := Vector3.INF
	for i in 400:
		var w := s.world.gen.warmth_at(i * 40.0, 0.0)
		if absf(w) < 0.04: at = Vector3(i * 40.0, 60.0, 0.0); break
	if at == Vector3.INF: _end(s); return "no mild place found"
	var err := ""
	var p := func(yd: float) -> void: s.today = 1.0 + yd - s.from
	p.call(22.0)
	if s.snow_at(at.x, at.y, at.z) > 0.0 or s.freezing(at.x, at.y, at.z): err = "snow in summer"
	if s.leaves(at.x, at.y, at.z) != Vector2.ZERO and err == "": err = "the leaves turn in summer"
	p.call(38.0)
	if s.leaves(at.x, at.y, at.z).x < 0.5 and err == "": err = "still green in autumn"
	p.call(51.0)
	if not s.freezing(at.x, at.y, at.z) and err == "": err = "it doesn't freeze in midwinter"
	if s.snow_at(at.x, at.y, at.z) > 0.0 and err == "": err = "snow lies before any fell"
	for i in 300: s.step(1.0, 0.7)
	if s.snow_at(at.x, at.y, at.z) < 0.99 and err == "": err = "five minutes of snow and it isn't white"
	if s.growth(at.x, at.y, at.z) > 0.0 and err == "": err = "crops grow in the frost"
	if s.leaves(at.x, at.y, at.z).y < 0.8 and err == "": err = "the leaves are still on"
	p.call(68.0)
	for i in 2400: s.step(1.0, 0.0)
	if s.snow_at(at.x, at.y, at.z) > 0.0 and err == "": err = "it doesn't melt in spring"
	# at the equator there is no winter
	s.lat = 0.0
	p.call(51.0)
	if (s.leaf_signal() < 0.99 or s.freezing(at.x, at.y, at.z)) and err == "": err = "winter at the equator"
	_end(s)
	return err

func test_the_time_by_the_sun() -> String:
	var s := _s()
	s.lat = 35.0
	s.today = 1.0 + 45.0 - s.from + Seasons.YEAR
	var r := s.sunrise()
	var got := [s.sun_time(r), s.sun_time(0.5), s.sun_time(1.0 - r), s.sun_time(0.0)]
	_end(s)
	for i in 4:
		if absf(got[i] - [0.25, 0.5, 0.75, 0.0][i]) > 0.001: return str(got)
	return ""
