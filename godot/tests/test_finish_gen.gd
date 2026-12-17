extends RefCounted
## Chunk.finish_generation must give exactly what the old block-by-block scan gave: the same heights,
## the same top, and the same emitter and growth lists in the same order (lighting and random ticks
## read them in that order). The ore veins' early stop must leave every block as the full walk did.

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
		gen.generate(c)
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


## the ore veins as they were before the early stop (a copy of WorldGen._ore_veins), the reference
static func _ref_ore_veins(g: WorldGen, b: PackedByteArray, cx: int, cz: int) -> void:
	var CS := Blocks.CS
	var CH := Blocks.CH
	var AREA := Blocks.AREA
	var STONE := Blocks.STONE
	var x0 := cx * CS
	var z0 := cz * CS
	var rng := RandomNumberGenerator.new()
	var walk := RandomNumberGenerator.new()
	for oz in range(-1, 2):
		for ox in range(-1, 2):
			rng.seed = g._hash(cx + ox, 77, cz + oz, 61)
			for o in g._ore_id.size():
				var per := g._ore_per[o]
				var cnt := int(per) + (1 if rng.randf() < per - floorf(per) else 0)
				var ore := g._ore_id[o]
				for v in cnt:
					var px := float((cx + ox) * CS) + rng.randf() * CS
					var pz := float((cz + oz) * CS) + rng.randf() * CS
					var py := float(g._ore_y0[o]) + rng.randf() * float(g._ore_y1[o] - g._ore_y0[o])
					var size := rng.randi_range(g._ore_s0[o], g._ore_s1[o])
					var vseed := rng.randi()
					var reach := float(size) * 0.7 + 2.0
					if px + reach < x0 or px - reach >= x0 + CS or pz + reach < z0 or pz - reach >= z0 + CS:
						continue
					walk.seed = vseed
					var big := size >= 10
					var ang := walk.randf() * TAU
					var dy := (walk.randf() - 0.5) * 0.8
					var dx := cos(ang)
					var dz := sin(ang)
					for k in size:
						var bx := int(floorf(px)) - x0
						var by := int(floorf(py))
						var bz := int(floorf(pz)) - z0
						if bx >= -1 and bx < CS and bz >= -1 and bz < CS and by >= 0 and by < CH - 1:
							if big:
								for yy in range(maxi(by, 1), by + 2):
									for zz in range(maxi(bz, 0), mini(bz + 2, CS)):
										var row := zz * CS + yy * AREA
										for xx in range(maxi(bx, 0), mini(bx + 2, CS)):
											if b[row + xx] == STONE:
												b[row + xx] = ore
							elif bx >= 0 and bz >= 0 and by >= 1:
								var i := bx + bz * CS + by * AREA
								if b[i] == STONE:
									b[i] = ore
						px += dx * 0.8 + (walk.randf() - 0.5) * 0.9
						py += dy * 0.8 + (walk.randf() - 0.5) * 0.7
						pz += dz * 0.8 + (walk.randf() - 0.5) * 0.9
						if walk.randf() < 0.3:
							ang += (walk.randf() - 0.5) * 1.6
							dx = cos(ang)
							dz = sin(ang)


func test_ore_veins_match() -> String:
	var t_new := 0
	var t_old := 0
	for i in 40:
		var cx := i * 7 - 140
		var cz := (i % 8) * 9 - 36
		var a := PackedByteArray()
		a.resize(Blocks.VOL)
		a.fill(Blocks.STONE)
		var b := a.duplicate()
		var t0 := Time.get_ticks_usec()
		gen._ore_veins(a, cx, cz)
		var t1 := Time.get_ticks_usec()
		_ref_ore_veins(gen, b, cx, cz)
		t_new += t1 - t0
		t_old += Time.get_ticks_usec() - t1
		if a != b:
			return "ore veins differ from the full walk in chunk %d,%d" % [cx, cz]
	print("    ore veins: %.2f ms per chunk, full walk %.2f ms" % [t_new / 40000.0, t_old / 40000.0])
	return ""


## Every 7h change must leave generation byte-identical, or saved worlds get seams at chunk borders.
## GOLDEN is gen_hash.gd's hash from the generator before 7h (c52ae0b); 0 means not filled in yet:
## the test then prints the hash and passes.
const GOLDEN := 2023427491
const GenHash := preload("res://tests/gen_hash.gd")


func test_generation_unchanged() -> String:
	var h: int = GenHash.world_hash(WorldGen.new(4242))
	print("    50-chunk generation hash (seed 4242): %d" % h)
	if GOLDEN != 0 and h != GOLDEN:
		return "generation changed: hash %d, before 7h it was %d" % [h, GOLDEN]
	return ""


## the height-only path must give the same height as the full column, everywhere
func test_height_at_matches() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for g: WorldGen in [gen, WorldGen.new(4242)]:
		for i in 6000:
			var span := 500.0 if i < 2000 else (20000.0 if i < 4000 else 3.0e6)
			var x := floorf(rng.randf_range(-span, span))
			var z := floorf(rng.randf_range(-span, span))
			var want := g._height_of(g._column(x, z))
			var got := g._height_at(x, z)
			if got != want:
				return "_height_at(%d, %d) is %d, the full column says %d" % [x, z, got, want]
	return ""
