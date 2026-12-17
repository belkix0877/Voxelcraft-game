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
var mesh_seq := 0
var shown_seq := 0
var modified := false        # changed by the player since generation (save it)
var save_dirty := false      # changed since it was last written to disk
var node: Node3D = null      # the MeshInstance3D holder in the scene
## cave culling (7c), set from each mesh job: the whole mesh, and the upper part alone (sections from `split`
## up; null when there is no lower part); which sides of each lower 16-block section connect through open cells
## (ChunkMesher.connectivity), and which sections have faces. Empty conn: not meshed yet.
var whole_mesh: ArrayMesh = null
var upper_mesh: ArrayMesh = null
var split := 0
var conn := PackedByteArray()
var faces := 255               # a bit per section that has any face
## derived data, kept up to date by finish_generation() and set_block()
var heights := PackedInt32Array()   # highest opaque block per column (-1 if none)
var emitters := PackedInt32Array()  # block indexes of light sources
var ticks := PackedInt32Array()     # block indexes of things that grow (crops, saplings): random ticks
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

## builds the height map, emitter list and top after the generator has filled the blocks
func finish_generation() -> void:
	heights.resize(Blocks.AREA)
	heights.fill(-1)
	emitters = PackedInt32Array()
	ticks = PackedInt32Array()
	top = 0
	for y in range(Blocks.CH - 1, -1, -1):
		var row := y * Blocks.AREA
		for c in Blocks.AREA:
			var id := blocks[row + c]
			if id == Blocks.AIR:
				continue
			if y > top:
				top = y
			if heights[c] < 0 and Blocks.opaque[id] == 1:
				heights[c] = y
			if Blocks.emit[id] > 0:
				emitters.append(row + c)
			if grows(id):
				ticks.append(row + c)

## highest non-air block in a column (or -1)
func surface_y(x: int, z: int) -> int:
	for y in range(Blocks.CH - 1, -1, -1):
		if blocks[x + z * Blocks.CS + y * Blocks.AREA] != Blocks.AIR:
			return y
	return -1
