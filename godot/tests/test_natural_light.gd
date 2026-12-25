extends RefCounted
## The natural light (Settings "lighting"): its colours through the day, the film grade, and the depth the water's mesh carries.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

static func _lum(c: Color) -> float:
	var l := c.srgb_to_linear()
	return l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722

func test_day_and_night() -> String:
	if Settings.DEFAULTS.lighting != "natural": return "natural light isn't the default"
	for p in Settings.PRESETS:
		if Settings.PRESETS[p].has("lighting"): return "preset %s sets the light: it costs nothing, so none should" % p
	var noon := NaturalLight.at(1.0, 0.0, 1.0, 0.0)
	var dusk := NaturalLight.at(0.03, 0.0, 1.0, 0.0)
	var night := NaturalLight.at(-1.0, 0.0, 1.0, 0.0)
	var new_moon := NaturalLight.at(-1.0, 0.0, 0.45, 0.0)
	var storm := NaturalLight.at(1.0, 1.0, 1.0, 0.0)
	if not (noon.sun.r > noon.sun.b and noon.shade.b > noon.shade.r): return "noon isn't warm in the sun and cool in the shade"
	if dusk.sun.b / dusk.sun.r > 0.6 * noon.sun.b / noon.sun.r: return "a low sun is no redder than a high one"
	if night.night != 1.0 or noon.night != 0.0: return "the night eye is %s at midnight, %s at noon" % [night.night, noon.night]
	if new_moon.energy >= night.energy: return "a new moon is as bright as a full one"
	if storm.energy > noon.energy * 0.3 or _lum(storm.top) > _lum(noon.top): return "a storm hardly darkens the day"
	# a moonlit night must stay playable: at least as much light as the classic one's sky gave
	if _lum(night.shade) < _lum(Color(0.03, 0.04, 0.075)): return "nights are darker than before"
	return ""

## no jumps: a day's light changes a little at a time (the sun gives way to the moon at the horizon, where both are out)
func test_the_day_runs_smoothly() -> String:
	var last := NaturalLight.at(-1.0, 0.0, 1.0, 0.0)
	for i in range(1, 401):
		var h := -1.0 + i * 0.005
		var now := NaturalLight.at(h, 0.0, 1.0, 0.0)
		for k in ["shade", "top", "horizon"]:
			var a: Color = last[k]
			var b: Color = now[k]
			if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > 0.03: return "%s jumps at h %.3f" % [k, h]
		if absf(float(now.energy) - float(last.energy)) > 0.12: return "the light jumps at h %.3f" % h
		last = now
	return ""

func test_film_grade() -> String:
	var strip := (load(NaturalLight.GRADE) as Texture2D).get_image()
	if strip.get_size() != Vector2i(1024, 32): return "the grade is %s" % strip.get_size()
	var g := func(r: int, gr: int, b: int) -> Color: return strip.get_pixel(b * 32 + r, gr)
	if _lum(g.call(0, 0, 0)) > 0.002: return "black isn't black"
	var white: Color = g.call(31, 31, 31)
	if white.r < 0.97 or white.b < 0.97: return "white isn't white: %s" % white
	var last := -1.0
	for i in 32:
		var c: Color = g.call(i, i, i)
		if _lum(c) < last: return "greys go backwards at %d" % i
		if maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) > 0.075: return "grey %d is tinted: %s" % [i, c]
		last = _lum(c)
	var e := Environment.new()
	var was: String = Settings.get_value("lighting")
	Settings.values.lighting = "natural"
	NaturalLight.finish(e)
	var on := e.adjustment_enabled and e.adjustment_color_correction is Texture3D
	Settings.values.lighting = "classic"
	NaturalLight.finish(e)
	var off := not e.adjustment_enabled and e.adjustment_color_correction == null
	Settings.values.lighting = was
	return "" if on and off else "the grade doesn't follow the setting"

## a pool three deep with a dry bank: the mesh says how deep each corner is and where the shore runs; ice keeps its white
func test_water_knows_its_depth() -> String:
	var chunks := []
	for i in 9:
		var c := Chunk.new(i % 3 - 1, i / 3 - 1)
		for y in 13:
			for zx in Blocks.AREA:
				c.blocks[zx + y * Blocks.AREA] = Blocks.STONE
		for k in Blocks.AREA * 3:
			c.tints[k] = 120
		chunks.append(c)
	var mid: Chunk = chunks[4]
	for y in range(10, 13):
		for z in 16:
			for x in 8:
				mid.set_block(x, y, z, Blocks.WATER)
	mid.set_block(2, 12, 2, Blocks.ICE)
	for c in chunks:
		c.finish_generation()
	var out := ChunkMesher.new(chunks).build()
	if out[2] == null: return "no water was meshed"
	var v: PackedVector3Array = out[2][Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = out[2][Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = out[2][Mesh.ARRAY_COLOR]
	var open := 0
	var shore := 0
	var ice := 0
	for i in v.size():
		if n[i].y < 0.5: continue
		if c[i].b > 0.5:
			ice += 1
		elif v[i].x == 5.0 and v[i].z == 8.0:
			open += 1
			if absf(c[i].r - 0.3) > 0.01 or c[i].g > 0.01: return "open water three deep says %s" % c[i]
		elif v[i].x == 8.0 and v[i].z == 8.0:
			shore += 1
			if absf(c[i].g - 0.5) > 0.01 or absf(c[i].r - 0.15) > 0.01: return "the shore says %s" % c[i]
	if open == 0 or shore == 0: return "found %d open and %d shore corners" % [open, shore]
	return "" if ice == 4 else "%d ice corners" % ice
