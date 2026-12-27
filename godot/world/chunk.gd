class_name Chunk
extends RefCounted
## One 16 × 128 × 16 column of blocks. Index = x + z*16 + y*256 (see Blocks.index).

enum Stage { EMPTY, GENERATING, READY }

var cx := 0
var cz := 0
var blocks := PackedByteArray()
var meta := PackedByteArray()
## biome per column (x + z*16) and grass/leaf tint colour per column (r,g,b bytes)
var biome := PackedByteArray()
var tints := PackedByteArray()
var stage := Stage.EMPTY
var dirty := true            # needs (re)meshing
var urgent := false          # an edit: remesh before streaming work
var meshing := false
var wide := false           # its job in flight has high priority (VoxelWorld.wide_for)
var mesh_seq := 0
var shown_seq := 0
var modified := false        # changed by the player since generation (save it)
var frost := 99.0            # how cold it was when its water was last looked at (world/frost.gd)
var save_dirty := false      # changed since it was last written to disk
var node: Node3D = null      # the MeshInstance3D holder in the scene
## derived data, kept up to date by finish_generation() and set_block()
var heights := PackedInt32Array()   # highest opaque block per column (-1 if none)
var emitters := PackedInt32Array()  # block indexes of light sources
var ticks := PackedInt32Array()     # block indexes of things that grow (crops, saplings): random ticks
var glow := PackedByteArray()        # block light 0..15 just above each column's ground, as last meshed (for the meadow; empty before)
var glow_seq := 0                   # goes up whenever that changes
var top := 0                        # highest non-air y in the chunk (meshing stops above it)

func _init(x := 0, z := 0) -> void:
	cx = x; cz = z
	blocks.resize(Blocks.VOL)
	meta.resize(Blocks.VOL)
	biome.resize(Blocks.AREA)
	tints.resize(Blocks.AREA * 3)
	heights.resize(Blocks.AREA)
	heights.fill(-1)

func get_block(x: int, y: int, z: int) -> int:
	if y < 0 or y >= Blocks.CH:
		return Blocks.AIR
	return blocks[x + z * Blocks.CS + y * Blocks.AREA]

func set_block(x: int, y: int, z: int, id: int) -> void:
	if y < 0 or y >= Blocks.CH:
		return
	var i := x + z * Blocks.CS + y * Blocks.AREA
	var old := blocks[i]
	blocks[i] = id
	if Blocks.emit[old] > 0 and Blocks.emit[id] == 0:
		var at := emitters.find(i)
		if at >= 0: emitters.remove_at(at)
	if Blocks.emit[id] > 0 and Blocks.emit[old] == 0:
		emitters.append(i)
	var grew_old := grows(old)
	var grows_new := grows(id)
	if grew_old and not grows_new:
		var at := ticks.find(i)
		if at >= 0: ticks.remove_at(at)
	elif grows_new and not grew_old:
		ticks.append(i)
	if id != Blocks.AIR and y > top:
		top = y
	var c := x + z * Blocks.CS
	if Blocks.opaque[id] == 1 and y > heights[c]:
		heights[c] = y
	elif Blocks.opaque[id] == 0 and y == heights[c]:
		var h := y - 1
		while h >= 0 and Blocks.opaque[blocks[c + h * Blocks.AREA]] == 0:
			h -= 1
		heights[c] = h

static func grows(id: int) -> bool:
	return id == Blocks.WHEAT or id == Blocks.OAK_SAPLING or id == Blocks.BIRCH_SAPLING or id == Blocks.PINE_SAPLING

## builds the height map, emitter list and top after the generator has filled the blocks.
## Same result (and the same list order) as a scan of every block from the top row down, but the
## work is native where it can be: all-air rows are skipped with one count() each, each column stops
## at its first opaque block, and emitters and growing blocks come from find() per block id.
func finish_generation() -> void:
	var b := blocks
	heights.resize(Blocks.AREA)
	heights.fill(-1)
	top = 0
	var y_top := -1
	for y in range(Blocks.CH - 1, -1, -1):
		var row := y * Blocks.AREA
		if b.slice(row, row + Blocks.AREA).count(Blocks.AIR) != Blocks.AREA:
			y_top = y
			break
	if y_top < 0:
		emitters = PackedInt32Array()
		ticks = PackedInt32Array()
		return
	top = y_top
	var op := Blocks.opaque
	for c in Blocks.AREA:
		var i := c + y_top * Blocks.AREA
		while i >= 0:
			if op[b[i]] == 1:
				heights[c] = i >> 8   # i / AREA (AREA is 256)
				break
			i -= Blocks.AREA
	emitters = _find_ids(b, Blocks.emit_ids)
	ticks = _find_ids(b, PackedByteArray([Blocks.WHEAT, Blocks.OAK_SAPLING, Blocks.BIRCH_SAPLING, Blocks.PINE_SAPLING]))

## every index holding one of ids, ordered by y descending, then by x + z*16 ascending
static func _find_ids(b: PackedByteArray, ids: PackedByteArray) -> PackedInt32Array:
	var keys := PackedInt32Array()
	for id in ids:
		var i := b.find(id)
		while i >= 0:
			# key sorts the top row first; within a row, by column
			keys.append(((Blocks.CH - 1 - (i >> 8)) << 8) | (i & 255))   # AREA is 256
			i = b.find(id, i + 1)
	if keys.size() > 1:
		keys.sort()
	for k in keys.size():
		var key := keys[k]
		keys[k] = ((Blocks.CH - 1 - (key >> 8)) << 8) | (key & 255)
	return keys

## highest non-air block in a column (or -1)
func surface_y(x: int, z: int) -> int:
	for y in range(Blocks.CH - 1, -1, -1):
		if blocks[x + z * Blocks.CS + y * Blocks.AREA] != Blocks.AIR:
			return y
	return -1
