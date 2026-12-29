extends RefCounted
## Terrain generator: determinism, layers, water, biomes, caves, ores, trees across borders, spawn,
## thread safety and speed.

const SEED := 20261211
var gen: WorldGen


func setup(_tree: SceneTree) -> void:
	gen = WorldGen.new(SEED)


func _chunk(g: WorldGen, cx: int, cz: int) -> Chunk:
	var c := Chunk.new(cx, cz)
	g.generate(c)
	return c


func _count(c: Chunk, ids: Array) -> int:
	var n := 0
	for v in c.blocks:
		if v in ids:
			n += 1
	return n


## a world column of the given biomes near the origin (spiral search on the column function)
func _find_biome(g: WorldGen, wanted: Array, step := 24, max_r := 2400) -> Vector2i:
	for r in range(0, max_r, step):
		var steps := maxi(1, int(TAU * r / step))
		for k in steps:
			var a := float(k) / steps * TAU
			var x := roundi(cos(a) * r)
			var z := roundi(sin(a) * r)
			if g.biome_at(x, z) in wanted:
				return Vector2i(x, z)
	return Vector2i(999999, 999999)


func test_deterministic() -> String:
	var other := WorldGen.new(SEED)
	for p in [Vector2i(0, 0), Vector2i(3, -2), Vector2i(-7, 11)]:
		var a := _chunk(gen, p.x, p.y)
		var b := _chunk(other, p.x, p.y)
		if a.blocks != b.blocks: return "blocks differ at %s" % p
		if a.meta != b.meta: return "meta differs at %s" % p
		if a.biome != b.biome: return "biomes differ at %s" % p
		if a.tints != b.tints: return "tints differ at %s" % p
	return ""


func test_seeds_differ() -> String:
	var a := _chunk(WorldGen.new(1), 2, 2)
	var b := _chunk(WorldGen.new(2), 2, 2)
	if a.blocks == b.blocks: return "seeds 1 and 2 made the same chunk"
	var same := 0
	for z in range(0, 512, 64):
		for x in range(0, 512, 64):
			if WorldGen.new(1).surface_height(x, z) == WorldGen.new(2).surface_height(x, z):
				same += 1
	return "" if same < 40 else "%d of 64 heights equal across seeds" % same


func test_bedrock_floor() -> String:
	for p in [Vector2i(0, 0), Vector2i(-5, 9), Vector2i(12, -4)]:
		var c := _chunk(gen, p.x, p.y)
		for i in Blocks.AREA:
			if c.blocks[i] != Blocks.BEDROCK: return "no bedrock at y 0 in %s" % p
			for y in range(1, 4):
				var id: int = c.blocks[i + y * Blocks.AREA]
				if id != Blocks.BEDROCK and id != Blocks.STONE: return "y %d is %d in %s" % [y, id, p]
	return ""


func test_ocean_water() -> String:
	for r in range(0, 400, 16):
		for k in 16:
			var a := k / 16.0 * TAU
			var x := roundi(cos(a) * r)
			var z := roundi(sin(a) * r)
			if gen.surface_height(x, z) < Blocks.SEA - 6:
				var c := _chunk(gen, floori(x / 16.0), floori(z / 16.0))
				var lx := posmod(x, 16)
				var lz := posmod(z, 16)
				var top := c.get_block(lx, Blocks.SEA, lz)
				if top != Blocks.WATER and top != Blocks.ICE: return "sea level block %d in ocean at %d,%d" % [top, x, z]
				if c.get_block(lx, Blocks.SEA - 2, lz) != Blocks.WATER: return "no water below the surface at %d,%d" % [x, z]
				if c.get_block(lx, Blocks.SEA + 1, lz) != Blocks.AIR: return "water above sea level"
				return ""
	return "no ocean within 400 blocks"


func test_biome_variety() -> String:
	var seen := {}
	for z in range(-256, 256, 8):
		for x in range(-256, 256, 8):
			seen[gen.biome_at(x, z)] = true
	var names := []
	for k in seen:
		names.append(WorldGen.BIOME_NAMES[k])
	if seen.size() < 4: return "only %s in 512×512" % [names]
	# and the whole set exists somewhere nearby
	for b in [WorldGen.BIOME_OCEAN, WorldGen.BIOME_PLAINS, WorldGen.BIOME_FOREST, WorldGen.BIOME_DESERT, WorldGen.BIOME_TAIGA,
			WorldGen.BIOME_SNOWY, WorldGen.BIOME_MOUNTAINS, WorldGen.BIOME_BIRCH, WorldGen.BIOME_RIVER, WorldGen.BIOME_BEACH]:
		if _find_biome(gen, [b], 32, 3000).x == 999999: return "no %s within 3000 blocks" % WorldGen.BIOME_NAMES[b]
	return ""


func test_caves_exist() -> String:
	var air := 0
	var lava := 0
	for cz in range(0, 4):
		for cx in range(0, 4):
			var c := _chunk(gen, cx * 3, cz * 3)
			for i in Blocks.AREA:
				var h := gen.surface_height(c.cx * 16 + i % 16, c.cz * 16 + i / 16)
				for y in range(4, h - 6):
					var id: int = c.blocks[i + y * Blocks.AREA]
					if id == Blocks.AIR: air += 1
					elif id == Blocks.LAVA: lava += 1
	print("    caves: %d air, %d lava blocks underground in 16 chunks" % [air, lava])
	return "" if air > 500 else "only %d cave blocks in 16 chunks" % air


func test_caves_keep_water_out() -> String:
	# no air pocket may touch water from the side or below
	for p in [Vector2i(0, 0), Vector2i(-6, 3), Vector2i(4, 9), Vector2i(10, -10), Vector2i(-12, -8)]:
		var c := _chunk(gen, p.x, p.y)
		for y in range(1, Blocks.SEA + 1):
			for z in 16:
				for x in 16:
					if c.blocks[Blocks.index(x, y, z)] != Blocks.WATER: continue
					if c.get_block(x, y - 1, z) == Blocks.AIR: return "air under water at %s %d,%d,%d" % [p, x, y, z]
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var nx: int = x + d.x
						var nz: int = z + d.y
						if nx < 0 or nx > 15 or nz < 0 or nz > 15: continue
						if c.get_block(nx, y, nz) == Blocks.AIR and y < Blocks.SEA: return "air beside water at %s %d,%d,%d" % [p, x, y, z]
	return ""


func test_ores_exist() -> String:
	var counts := {Blocks.COAL_ORE: 0, Blocks.IRON_ORE: 0, Blocks.GOLD_ORE: 0, Blocks.DIAMOND_ORE: 0}
	var max_y := {Blocks.COAL_ORE: 0, Blocks.IRON_ORE: 0, Blocks.GOLD_ORE: 0, Blocks.DIAMOND_ORE: 0}
	for cz in range(0, 4):
		for cx in range(0, 4):
			var c := _chunk(gen, cx * 2 - 20, cz * 2 + 5)
			for i in c.blocks.size():
				var id: int = c.blocks[i]
				if counts.has(id):
					counts[id] += 1
					max_y[id] = maxi(max_y[id], i / Blocks.AREA)
	print("    ores in 16 chunks: coal %d, iron %d, gold %d, diamond %d" % [counts[Blocks.COAL_ORE], counts[Blocks.IRON_ORE], counts[Blocks.GOLD_ORE], counts[Blocks.DIAMOND_ORE]])
	if counts[Blocks.COAL_ORE] < 100: return "too little coal"
	if counts[Blocks.IRON_ORE] < 40: return "too little iron"
	if counts[Blocks.GOLD_ORE] + counts[Blocks.DIAMOND_ORE] == 0: return "no gold or diamonds"
	if max_y[Blocks.DIAMOND_ORE] > 34: return "diamond too high (y %d)" % max_y[Blocks.DIAMOND_ORE]
	return ""


func test_trees_cross_borders() -> String:
	var logs := [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG]
	var leaves := [Blocks.LEAVES, Blocks.BIRCH_LEAVES, Blocks.PINE_LEAVES]
	var f := _find_biome(gen, [WorldGen.BIOME_FOREST, WorldGen.BIOME_BIRCH, WorldGen.BIOME_TAIGA])
	if f.x == 999999: return "no forest found"
	var fcx := floori(f.x / 16.0)
	var fcz := floori(f.y / 16.0)
	var trees := 0
	var checked := 0
	for dz in range(-2, 3):
		for dx in range(-2, 2):
			var a := _chunk(gen, fcx + dx, fcz + dz)
			var b := _chunk(gen, fcx + dx + 1, fcz + dz)
			trees += _count(a, logs)
			# trunks standing in the last column of A must have leaves spilling into B's first column
			for z in 16:
				for y in range(Blocks.SEA, Blocks.CH - 3):
					var i := Blocks.index(15, y, z)
					if a.blocks[i] in logs and a.meta[i] == 0 and a.blocks[i + Blocks.AREA] in logs and a.blocks[i + 2 * Blocks.AREA] in logs and a.blocks[i - Blocks.AREA] in [Blocks.DIRT]:
						checked += 1
						var found := 0
						for yy in range(y, mini(y + 16, Blocks.CH)):
							for zz in range(maxi(z - 3, 0), mini(z + 4, 16)):
								if b.blocks[Blocks.index(0, yy, zz)] in leaves:
									found += 1
						if found == 0: return "tree at chunk %d,%d x15 z%d y%d has no leaves in the next chunk" % [a.cx, a.cz, z, y]
			# and the reverse: trunks in B's first column reach back into A
			for z in 16:
				for y in range(Blocks.SEA, Blocks.CH - 3):
					var i := Blocks.index(0, y, z)
					if b.blocks[i] in logs and b.meta[i] == 0 and b.blocks[i + Blocks.AREA] in logs and b.blocks[i + 2 * Blocks.AREA] in logs and b.blocks[i - Blocks.AREA] in [Blocks.DIRT]:
						checked += 1
						var found := 0
						for yy in range(y, mini(y + 16, Blocks.CH)):
							for zz in range(maxi(z - 3, 0), mini(z + 4, 16)):
								if a.blocks[Blocks.index(15, yy, zz)] in leaves:
									found += 1
						if found == 0: return "tree at chunk %d,%d x0 z%d y%d has no leaves in the previous chunk" % [b.cx, b.cz, z, y]
	if trees < 50: return "only %d log blocks in a forest" % trees
	if checked == 0: return "no border tree found to check"
	print("    trees: %d log blocks near %s, %d border trunks checked" % [trees, f, checked])
	return ""


func test_leaves_spare_terrain() -> String:
	# leaves never replace ground: every leaf block in a forest chunk is above the column's terrain
	var f := _find_biome(gen, [WorldGen.BIOME_FOREST, WorldGen.BIOME_TAIGA])
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
		var c := _chunk(gen, floori(f.x / 16.0) + d.x, floori(f.y / 16.0) + d.y)
		for i in Blocks.AREA:
			var h := gen.surface_height(c.cx * 16 + i % 16, c.cz * 16 + i / 16)
			for y in range(1, h + 1):
				var id: int = c.blocks[i + y * Blocks.AREA]
				if id == Blocks.LEAVES or id == Blocks.BIRCH_LEAVES or id == Blocks.PINE_LEAVES:
					return "leaf inside terrain at column %d y %d (h %d)" % [i, y, h]
	return ""


func test_spawn_on_grass() -> String:
	var s := gen.find_spawn()
	var x := floori(s.x)
	var z := floori(s.z)
	var y := int(s.y)
	if absf(s.x - x - 0.5) > 0.01 or absf(s.z - z - 0.5) > 0.01: return "spawn not centred on a block: %s" % s
	var c := _chunk(gen, floori(x / 16.0), floori(z / 16.0))
	var lx := posmod(x, 16)
	var lz := posmod(z, 16)
	if c.get_block(lx, y - 1, lz) != Blocks.GRASS: return "spawn stands on %d" % c.get_block(lx, y - 1, lz)
	if y - 1 <= Blocks.SEA: return "spawn at sea level"
	if Blocks.solid[c.get_block(lx, y, lz)] or Blocks.solid[c.get_block(lx, y + 1, lz)]: return "spawn inside a block"
	if Vector2(s.x, s.z).length() > 1500: return "spawn far from the origin: %s" % s
	return ""


func test_thread_safe() -> String:
	var coords: Array[Vector2i] = []
	for i in 12:
		coords.append(Vector2i(i * 5 - 30, 17 - i * 3))
	var out: Array[Chunk] = []
	for p in coords:
		out.append(Chunk.new(p.x, p.y))
	var task := func(i: int) -> void: gen.generate(out[i])
	var id := WorkerThreadPool.add_group_task(task, coords.size())
	WorkerThreadPool.wait_for_group_task_completion(id)
	for i in coords.size():
		var ref := _chunk(gen, coords[i].x, coords[i].y)
		if ref.blocks != out[i].blocks or ref.tints != out[i].tints: return "threaded chunk %s differs" % coords[i]
	return ""


## 1.0.1 crashed on the player's Mac: generation workers indexed a read-only const Array (FLORA). Godot 4.3
## copies each element of a read-only Array into one scratch slot shared by every reader, so parallel reads
## freed inner arrays still in use (Array::_ref errors, then heap corruption). Many forest chunks at once
## hit those lookups thousands of times; before the fix this crashed or produced chunks that differ.
func test_thread_safe_forest() -> String:
	var at := _find_biome(gen, [WorldGen.BIOME_FOREST, WorldGen.BIOME_BIRCH, WorldGen.BIOME_TAIGA])
	var cx0 := floori(at.x / 16.0)
	var cz0 := floori(at.y / 16.0)
	var out: Array[Chunk] = []
	for dz in range(-4, 4):
		for dx in range(-4, 4):
			out.append(Chunk.new(cx0 + dx, cz0 + dz))
	for round_i in 3:
		var task := func(i: int) -> void: gen.generate(out[i])
		var id := WorkerThreadPool.add_group_task(task, out.size())
		WorkerThreadPool.wait_for_group_task_completion(id)
		for c in out:
			var ref := _chunk(gen, c.cx, c.cz)
			if ref.blocks != c.blocks or ref.meta != c.meta: return "threaded chunk (%d, %d) differs" % [c.cx, c.cz]
	return ""


## scripts that run on worker threads must not hold const Arrays, not even inside a const Dictionary: a constant list is
## read-only, and Godot 4.3 hands every value read from one ([i] or for) out through one shared place. Two threads reading at once
## get each other's values, and where the values are texts or lists it breaks the list for good, or crashes (it did, 2026-12-27:
## the beasts' names). Packed arrays, a static var, has() and in, and lists written inside a function are safe. The allowed ones
## are only ever read on the main thread.
const WORKER_SCRIPTS := ["res://world/world_gen.gd", "res://world/structures.gd", "res://world/chunk_mesher.gd",
	"res://world/light.gd", "res://world/dim_gen_ember.gd", "res://world/dim_gen_sky.gd", "res://world/web_noise.gd",
	"res://world/chunk.gd", "res://world/blocks.gd", "res://world/map_colors.gd", "res://world/save.gd",
	"res://world/far_terrain.gd", "res://world/world_map.gd", "res://world/barrows.gd", "res://world/hollows.gd",
	"res://world/noonwells.gd", "res://world/pole_rings.gd", "res://world/beasts.gd", "res://world/charts.gd",
	"res://world/burrows.gd", "res://world/burrow_rooms.gd", "res://world/town_wall.gd", "res://world/save_room.gd",
	"res://world/towns.gd", "res://world/felling.gd"]
const MAIN_THREAD_ONLY := {"Structures.PROFESSIONS": "read only by tests", "WebNoise.GRAD": "copied in _init",
	"WorldGen.BIOME_NAMES": "main.gd biome_name, for the HUD", "Burrows.ODDS": "what a Mossling brings", "Burrows.FINDS": "the same",
	"Burrows.EARTH": "where it digs"}

func test_worker_tables_not_read_only() -> String:
	if not (gen.get("_flora") is PackedFloat32Array): return "WorldGen._flora should be a PackedFloat32Array"
	for path in WORKER_SCRIPTS:
		var s: Script = load(path)
		var consts := s.get_script_constant_map()
		for k in consts:
			if _holds_a_list(consts[k]) and not MAIN_THREAD_ONLY.has("%s.%s" % [s.get_global_name(), k]):
				return "%s has a const Array in %s that worker threads may index" % [path, k]
	for list: Array in [Barrows.RING, Hollows.DIRS, Towns.FIRST, BurrowRooms.WOOD, BeastManager.KINDS, BeastManager.NAMES.slime, BeastManager.NAMES.slime[0], BeastManager.TRAITS.slime]:
		if list.is_read_only(): return "a static var is read-only too: %s" % str(list).left(60)
	return ""

func _holds_a_list(v: Variant) -> bool:
	return v is Array or (v is Dictionary and (v.keys().any(_holds_a_list) or v.values().any(_holds_a_list)))

## and no script that starts a job of its own is missing from that list
func test_every_script_with_jobs_is_looked_at() -> String:
	const MAIN_LISTS := {"res://world/world.gd": "its jobs only call the scripts above"}
	for dir in ["world", "entities", "player", "items"]:
		for f in DirAccess.get_files_at("res://" + dir):
			var path := "res://%s/%s" % [dir, f]
			if f.ends_with(".gd") and "WorkerThreadPool.add_" in FileAccess.get_file_as_string(path) and not path in WORKER_SCRIPTS and not MAIN_LISTS.has(path):
				return "%s starts jobs: does it hold const Arrays? Add it to WORKER_SCRIPTS" % path
	return ""


func test_timing() -> String:
	_chunk(gen, 100, 100)   # warm up
	var t0 := Time.get_ticks_usec()
	var n := 0
	for i in 20:
		_chunk(gen, i * 3 - 30, (i % 5) * 4 - 9)
		n += 1
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	print("    worldgen: %.2f ms per chunk (avg of %d)" % [ms, n])
	return "" if ms < 200.0 else "%.1f ms per chunk" % ms
