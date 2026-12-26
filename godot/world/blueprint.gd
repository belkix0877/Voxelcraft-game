class_name Blueprint
extends RefCounted
## Something you built, kept so that it can be built again (docs/design/LIVING-BLUEPRINTS.md): its blocks in a box, how deep it
## stood in the ground, what it takes, in which order it goes up. Kept as files of yours, one to a blueprint, for every world.

const MOST := 16                         # blocks each way, and once there's a town
const MOST_TOWN := 32
const DIR := "user://blueprints"
const KEEP := 255                        # a cell that isn't part of it: whatever is there stays
const NAME_LEN := 28
const BIGGEST_FILE := 200000

var name := ""
var size := Vector3i.ONE
var sink := 0                            # how many of its layers lie below the ground outside
var ids := PackedByteArray()
var metas := PackedByteArray()
var file := ""                           # where it's kept, "" while it isn't

func at(x: int, y: int, z: int) -> int:
	return x + z * size.x + y * size.x * size.z

func cell(i: int) -> Vector3i:
	var a := size.x * size.z
	return Vector3i(i % size.x, i / a, (i % a) / size.x)

# ── what can be part of one ──
const SOIL := [Blocks.GRASS, Blocks.DIRT, Blocks.SAND, Blocks.GRAVEL, Blocks.SNOW_GRASS, Blocks.BURNT_GROUND, 64]      # (64: a worn path)
const ROCK := [Blocks.STONE, Blocks.SANDSTONE, Blocks.CLAY, Blocks.COAL_ORE, Blocks.IRON_ORE, Blocks.GOLD_ORE, Blocks.DIAMOND_ORE]
const TREE := [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG, Blocks.BURNT_LOG]

## where the land lay before anybody dug or built
static func _lay(w: VoxelWorld, x: int, z: int) -> int:
	return int(w.gen.surface_height(x, z)) if w.gen != null and w.gen.has_method("surface_height") else Blocks.SEA

## a log that belongs to a tree (or it burnt): there are leaves nobody placed right on top of the trunk. Leaves beside it don't
## count: that's a post of yours at the edge of a wood. A log that lies is a branch or a root when it hangs on such a trunk
static func in_tree(w: VoxelWorld, p: Vector3i, id: int) -> bool:
	if id == Blocks.BURNT_LOG: return true
	if not id in TREE: return false
	if w.get_meta_at(p.x, p.y, p.z) == 0: return _crowned(w, p)
	var hangs: Array[Vector3i] = [p]
	var i := 0
	while i < hangs.size() and hangs.size() < 14:
		for z in range(-1, 2):
			for y in range(-1, 2):
				for x in range(-1, 2):
					var q := hangs[i] + Vector3i(x, y, z)
					if not w.get_block(q.x, q.y, q.z) in TREE or hangs.has(q): continue
					if w.get_meta_at(q.x, q.y, q.z) == 0:
						if _crowned(w, q): return true
					else: hangs.append(q)
		i += 1
	return false

static func _crowned(w: VoxelWorld, p: Vector3i) -> bool:
	for up in range(1, 18):
		var here := w.get_block(p.x, p.y + up, p.z)
		if Items.is_leaves(here): return w.get_meta_at(p.x, p.y + up, p.z) & Blocks.LEAF_PLAYER == 0
		if not here in TREE: return false
	return false

## may a builder clear this away? Earth, plants and trees, never what somebody built
static func clears(w: VoxelWorld, p: Vector3i, id: int) -> bool:
	if soft(id) or id == Blocks.IVY or id == Blocks.CACTUS: return true
	if Items.is_leaves(id): return w.get_meta_at(p.x, p.y, p.z) & Blocks.LEAF_PLAYER == 0
	if id in SOIL: return true
	if id in ROCK: return p.y <= _lay(w, p.x, p.z)
	return in_tree(w, p, id)

## in nobody's way: air, plants
static func soft(id: int) -> bool:
	return id == Blocks.AIR or (Blocks.replaceable[id] == 1 and not Blocks.is_liquid(id)) or (Blocks.model[id] == Blocks.M_CROSS and Blocks.crop[id] == 0)

## what of a block goes into a blueprint: [id, meta], AIR for what doesn't
static func drawn(id: int, meta: int) -> Array:
	if id == Blocks.AIR or id >= Blocks.count: return [Blocks.AIR, 0]
	if id == Blocks.FURNACE_LIT: return [Blocks.FURNACE, meta & 3]
	if id == Blocks.BURNT_LOG: return [meta if meta in [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG] else Blocks.LOG, 0]
	if id in [Blocks.GRASS, Blocks.SNOW_GRASS, Blocks.FARMLAND, Blocks.BURNT_GROUND, Trails.PATH_BLOCK]: return [Blocks.DIRT, 0]
	if id == Blocks.SKYGLASS and meta != 0: return [Blocks.ICE if meta == Skyglass.ICE else Blocks.DIRT, 0]      # (the lights' own, in the ground)
	if id == Blocks.ICE and meta == Frost.MARK: return [Blocks.AIR, 0]      # (it's a lake in winter)
	if id == Blocks.DOOR: return [id, meta & ~Blocks.DOOR_OPEN]
	if Items.is_leaves(id): return [id, Blocks.LEAF_PLAYER] if meta & Blocks.LEAF_PLAYER else [Blocks.AIR, 0]
	if id >= Blocks.count or soft(id) or Blocks.is_liquid(id) or Blocks.hardness[id] < 0.0 or Blocks.crop[id] == 1 \
			or bool(Data.blocks[id].get("hidden", false)): return [Blocks.AIR, 0]
	return [id, meta]

## the item it takes to put a block there, 0 for none (the upper half of a door)
static func takes(id: int, meta: int) -> int:
	if id == Blocks.AIR or id == KEEP: return 0
	if id == Blocks.DOOR: return 0 if meta & Blocks.DOOR_TOP else int(Data.item_ids.DOOR)
	return id

## doors, lights, ladders, beds and the like go in when the walls stand
static func last(id: int) -> bool:
	return id != KEEP and id != Blocks.AIR and (Blocks.shape[id] != 0 or Blocks.solid[id] == 0 or id == Blocks.BED or Data.blocks[id].get("support") != null)

# ── from the world ──
## what stands between two corners: the box reaches up by itself to the top of it and down to its floor, and is drawn in where
## there's nothing. null when there's nothing in it. "" or what's wrong goes into why[0]
static func capture(w: VoxelWorld, a: Vector3i, b: Vector3i, why: Array = [""], most := MOST) -> Blueprint:
	var lo := Vector3i(mini(a.x, b.x), mini(a.y, b.y), mini(a.z, b.z))
	var hi := Vector3i(maxi(a.x, b.x), maxi(a.y, b.y), maxi(a.z, b.z))
	why[0] = "big"
	if hi.x - lo.x >= most or hi.z - lo.z >= most or hi.y - lo.y >= most: return null
	var around := _ground(w, lo, hi)
	var ground: int = around[0]
	var rocky: bool = around[1]
	# (somebody pointed at the foot of the walls: the floor between them belongs to it)
	if lo.y == ground + 1 and hi.y - lo.y < most - 1 and _built(w, lo, hi, ground, ground, rocky): lo.y = ground
	while hi.y - lo.y < most - 1 and hi.y < Blocks.CH - 2 and _built(w, lo, hi, hi.y + 1, ground, rocky): hi.y += 1
	why[0] = "tall" if hi.y - lo.y == most - 1 and _built(w, lo, hi, hi.y + 1, ground, rocky) else ""
	if why[0] != "": return null
	var out := Blueprint.new()
	out.size = hi - lo + Vector3i.ONE
	out.sink = clampi(ground - lo.y + 1, 0, out.size.y)
	var n := out.size.x * out.size.y * out.size.z
	out.ids.resize(n)
	out.metas.resize(n)
	for y in out.size.y:
		for z in out.size.z:
			for x in out.size.x:
				var id := w.get_block(lo.x + x, lo.y + y, lo.z + z)
				var i := out.at(x, y, z)
				if _wild(w, Vector3i(lo.x + x, lo.y + y, lo.z + z), id, ground, rocky):
					out.ids[i] = KEEP if y < out.sink else Blocks.AIR
					continue
				var d := drawn(id, w.get_meta_at(lo.x + x, lo.y + y, lo.z + z))
				out.ids[i] = d[0]
				out.metas[i] = d[1]
	out._whole_doors()
	out = out._drawn_in()
	if out == null: why[0] = "empty"
	return out

## the ground outside a box: the middle one of the heights round it, and whether it's bare rock
static func _ground(w: VoxelWorld, lo: Vector3i, hi: Vector3i) -> Array:
	var all := []
	var rock := 0
	for x in range(lo.x - 1, hi.x + 2):
		for z: int in ([lo.z - 1, hi.z + 1] if x >= lo.x and x <= hi.x else range(lo.z - 1, hi.z + 2)):
			var y := mini(hi.y + 1, Blocks.CH - 1)
			var id := w.get_block(x, y, z)
			while y > 0 and y > lo.y - 6 and not id in SOIL and not id in ROCK:
				y -= 1
				id = w.get_block(x, y, z)
			all.append(y)
			rock += int(id in ROCK)
	all.sort()
	return [all[all.size() / 2], rock * 2 > all.size()]

## is this just the land, or a tree on it?
static func _wild(w: VoxelWorld, p: Vector3i, id: int, ground: int, rocky: bool) -> bool:
	if id == Blocks.SKYGLASS and w.get_meta_at(p.x, p.y, p.z) != 0: return true
	if id in SOIL: return p.y <= ground or p.y <= _lay(w, p.x, p.z)
	if id in ROCK: return p.y <= _lay(w, p.x, p.z) - (0 if rocky else 3)      # (a floor of stone in a meadow is a floor)
	return in_tree(w, p, id)

## is there something somebody built in this layer?
static func _built(w: VoxelWorld, lo: Vector3i, hi: Vector3i, y: int, ground: int, rocky: bool) -> bool:
	for z in range(lo.z, hi.z + 1):
		for x in range(lo.x, hi.x + 1):
			var id := w.get_block(x, y, z)
			if id != Blocks.AIR and drawn(id, w.get_meta_at(x, y, z))[0] != Blocks.AIR and not _wild(w, Vector3i(x, y, z), id, ground, rocky): return true
	return false

func _whole_doors() -> void:
	var a := size.x * size.z
	for i in ids.size():
		if ids[i] != Blocks.DOOR: continue
		var other := i - a if metas[i] & Blocks.DOOR_TOP else i + a
		if other < 0 or other >= ids.size() or ids[other] != Blocks.DOOR:
			ids[i] = Blocks.AIR
			metas[i] = 0

## the same without empty layers and sides
func _drawn_in() -> Blueprint:
	var lo := size
	var hi := -Vector3i.ONE
	for i in ids.size():
		if ids[i] == Blocks.AIR or ids[i] == KEEP: continue
		var c := cell(i)
		lo = Vector3i(mini(lo.x, c.x), mini(lo.y, c.y), mini(lo.z, c.z))
		hi = Vector3i(maxi(hi.x, c.x), maxi(hi.y, c.y), maxi(hi.z, c.z))
	if hi.x < 0: return null
	var out := Blueprint.new()
	out.name = name
	out.size = hi - lo + Vector3i.ONE
	out.sink = clampi(sink - lo.y, 0, out.size.y)
	for y in out.size.y:
		for z in out.size.z:
			for x in out.size.x:
				var i := at(lo.x + x, lo.y + y, lo.z + z)
				out.ids.append(ids[i])
				out.metas.append(metas[i])
	return out

# ── turning ──
## a block's meta after a quarter turn
static func turned_meta(id: int, m: int) -> int:
	if id == KEEP: return 0
	match Blocks.shape[id]:
		Blocks.S_TORCH: return m if m == 0 else (m & 3) + 1
		Blocks.S_DOOR, Blocks.S_LADDER: return (m & ~3) | ((m + 1) & 3)
	if Blocks.orient[id] == 1: return (m & ~3) | ((m + 1) & 3)
	if Blocks.orient[id] == 2: return (m & ~3) | [0, 2, 1, 3][m & 3]
	return m

func turned(quarters: int) -> Blueprint:
	var p := self
	for k in posmod(quarters, 4):
		var q := Blueprint.new()
		q.name = p.name
		q.file = p.file
		q.sink = p.sink
		q.size = Vector3i(p.size.z, p.size.y, p.size.x)
		q.ids.resize(p.ids.size())
		q.metas.resize(p.ids.size())
		for i in p.ids.size():
			var c := p.cell(i)
			var j := q.at(p.size.z - 1 - c.z, c.y, c.x)
			q.ids[j] = p.ids[i]
			q.metas[j] = turned_meta(p.ids[i], p.metas[i]) if p.ids[i] != KEEP else 0
		p = q
	return p

# ── what it takes ──
## how many blocks it has
func blocks() -> int:
	var n := 0
	for i in ids.size(): n += int(takes(ids[i], metas[i]) > 0)
	return n

## [[item, how many], ...], the most first
func needs() -> Array:
	var n := {}
	for i in ids.size():
		var it := takes(ids[i], metas[i])
		if it > 0: n[it] = int(n.get(it, 0)) + 1
	var out := []
	for it: int in n: out.append([it, n[it]])
	out.sort_custom(func(p: Array, q: Array) -> bool: return p[1] > q[1] or (p[1] == q[1] and p[0] < q[0]))
	return out

## a name for it until you give it one
func guess() -> String:
	if ids.has(Blocks.BED) and ids.has(Blocks.DOOR): return "House"
	if size.y >= 9 and size.y > maxi(size.x, size.z): return "Tower"
	if size.y <= 3: return "Yard"
	return "Hall" if ids.has(Blocks.DOOR) else "Build"

# ── keeping it ──
func to_dict() -> Dictionary:
	return {"highloam": "blueprint", "v": 1, "name": name, "size": [size.x, size.y, size.z], "sink": sink,
		"ids": Marshalls.raw_to_base64(ids.compress(FileAccess.COMPRESSION_DEFLATE)), "metas": Marshalls.raw_to_base64(metas.compress(FileAccess.COMPRESSION_DEFLATE))}

## from a save or a file, which may be somebody else's: null unless all of it makes sense
static func from_dict(d) -> Blueprint:
	if not d is Dictionary or String(d.get("highloam", d.get("voxelcraft", ""))) != "blueprint" or not d.get("size") is Array or d.size.size() != 3: return null
	var p := Blueprint.new()
	for k in 3:
		if not (d.size[k] is float or d.size[k] is int) or int(d.size[k]) < 1 or int(d.size[k]) > MOST_TOWN: return null
		p.size[k] = int(d.size[k])
	var n := p.size.x * p.size.y * p.size.z
	if not d.get("ids") is String or not d.get("metas") is String or not (d.get("sink", 0) is float or d.get("sink", 0) is int): return null
	var a := Marshalls.base64_to_raw(d.ids)
	var b := Marshalls.base64_to_raw(d.metas)
	if a.is_empty() or b.is_empty(): return null
	p.ids = a.decompress(n, FileAccess.COMPRESSION_DEFLATE)
	p.metas = b.decompress(n, FileAccess.COMPRESSION_DEFLATE)
	if p.ids.size() != n or p.metas.size() != n: return null
	p.sink = clampi(int(d.get("sink", 0)), 0, p.size.y)
	p.name = clean(str(d.get("name", "")))
	for i in n:
		if p.ids[i] == KEEP: continue
		var is_as := drawn(p.ids[i], p.metas[i])
		p.ids[i] = is_as[0]
		p.metas[i] = is_as[1]
	p._whole_doors()
	return p if p.blocks() > 0 else null

static func clean(t: String) -> String:
	var out := ""
	for ch in t:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127: out += ch
	return out.strip_edges().left(NAME_LEN)

## all of yours, by name
static func library(dir := DIR) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		if not f.ends_with(".json"): continue
		var h := FileAccess.open(dir.path_join(f), FileAccess.READ)
		if h == null or h.get_length() > BIGGEST_FILE: continue
		var p := from_dict(JSON.parse_string(h.get_as_text()))
		if p == null: continue
		p.file = dir.path_join(f)
		if p.name == "": p.name = clean(f.get_basename())
		out.append(p)
	out.sort_custom(func(a: Blueprint, b: Blueprint) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return out

## false when it couldn't be written
func keep(dir := DIR) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	if file == "":
		var base := ""
		for ch in name.to_lower(): base += ch if ch.is_valid_identifier() or ch.is_valid_int() else "_"
		if base.strip_edges().replace("_", "") == "": base = "blueprint"
		var n := 1
		file = dir.path_join(base + ".json")
		while FileAccess.file_exists(file):
			n += 1
			file = dir.path_join("%s_%d.json" % [base, n])
	var h := FileAccess.open(file, FileAccess.WRITE)
	if h == null:
		file = ""
		return false
	h.store_string(JSON.stringify(to_dict()))
	return true

func forget() -> void:
	if file.begins_with("user://") and FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	file = ""
