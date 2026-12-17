extends RefCounted
## Chunk.finish_generation must give exactly what the old block-by-block scan gave: the same heights,
## the same top, and the same emitter and growth lists in the same order (lighting and random ticks
## read them in that order).

var gen: WorldGen


func setup(_tree: SceneTree) -> void:
	gen = WorldGen.new(20261211)


## the old finish_generation, kept here as the reference
static func _reference(c: Chunk) -> Dictionary:
	var heights := PackedInt32Array()
	heights.resize(Blocks.AREA)
	heights.fill(-1)
	var emitters := PackedInt32Array()
	var ticks := PackedInt32Array()
	var top := 0
	for y in range(Blocks.CH - 1, -1, -1):
		var row := y * Blocks.AREA
		for col in Blocks.AREA:
			var id := c.blocks[row + col]
			if id == Blocks.AIR:
				continue
			if y > top:
				top = y
			if heights[col] < 0 and Blocks.opaque[id] == 1:
				heights[col] = y
			if Blocks.emit[id] > 0:
				emitters.append(row + col)
			if Chunk.grows(id):
				ticks.append(row + col)
	return {"heights": heights, "emitters": emitters, "ticks": ticks, "top": top}


static func _same(c: Chunk, label: String) -> String:
	var want := _reference(c)
	c.finish_generation()
	if c.top != want.top:
		return "%s: top %d, want %d" % [label, c.top, want.top]
	if c.heights != want.heights:
		for i in Blocks.AREA:
			if c.heights[i] != want.heights[i]:
				return "%s: height of column %d is %d, want %d" % [label, i, c.heights[i], want.heights[i]]
	if c.emitters != want.emitters:
		return "%s: emitters differ (%d found, want %d)" % [label, c.emitters.size(), want.emitters.size()]
	if c.ticks != want.ticks:
		return "%s: growth list differs (%d found, want %d)" % [label, c.ticks.size(), want.ticks.size()]
	return ""


func test_generated_chunks_match() -> String:
	for i in 24:
		var c := Chunk.new(i * 5 - 60, (i % 6) * 7 - 20)
		gen.generate(c)   # generate calls finish_generation; _same runs it again against the reference
		var err := _same(c, "chunk %d,%d" % [c.cx, c.cz])
		if err != "":
			return err
	return ""


func test_odd_chunks_match() -> String:
	# all air
	var c := Chunk.new()
	var err := _same(c, "all air")
	if err != "": return err
	# only the bottom row
	c = Chunk.new()
	for i in Blocks.AREA:
		c.blocks[i] = Blocks.STONE
	err = _same(c, "bottom row")
	if err != "": return err
	# random blocks with air gaps, glass and leaves over stone, torches, lava, wheat and saplings
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mix := [Blocks.AIR, Blocks.AIR, Blocks.AIR, Blocks.STONE, Blocks.TORCH, Blocks.WHEAT,
		Blocks.OAK_SAPLING, Blocks.PINE_SAPLING, Blocks.BIRCH_SAPLING]
	for id in Blocks.emit_ids:
		mix.append(id)
	for id in Blocks.count:
		if Blocks.opaque[id] == 0 and not (id in mix):
			mix.append(id)   # every see-through block, so heights must look past them
	for trial in 6:
		c = Chunk.new()
		var top := rng.randi_range(0, Blocks.CH - 1)
		for y in top + 1:
			if rng.randf() < 0.2:
				continue   # whole air rows in between
			for col in Blocks.AREA:
				c.blocks[col + y * Blocks.AREA] = mix[rng.randi() % mix.size()]
		err = _same(c, "random %d (top %d)" % [trial, top])
		if err != "": return err
	return ""


func test_emit_ids() -> String:
	for id in Blocks.count:
		if (Blocks.emit[id] > 0) != (id in Blocks.emit_ids):
			return "Blocks.emit_ids is wrong for block %d" % id
	return ""


func test_finish_speed() -> String:
	var chunks: Array[Chunk] = []
	for i in 30:
		var c := Chunk.new(i * 3, -i)
		gen.generate(c)
		chunks.append(c)
	var t0 := Time.get_ticks_usec()
	for c in chunks:
		_reference(c)
	var t1 := Time.get_ticks_usec()
	for c in chunks:
		c.finish_generation()
	var t2 := Time.get_ticks_usec()
	print("    finish_generation: %.2f ms per chunk, old scan %.2f ms" % [(t2 - t1) / 1000.0 / chunks.size(), (t1 - t0) / 1000.0 / chunks.size()])
	return ""
