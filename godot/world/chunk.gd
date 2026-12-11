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
var node: Node3D = null      # the MeshInstance3D holder in the scene

func _init(x := 0, z := 0) -> void:
	cx = x; cz = z
	blocks.resize(Blocks.VOL)
	meta.resize(Blocks.VOL)
	biome.resize(Blocks.AREA)
	tints.resize(Blocks.AREA * 3)

func get_block(x: int, y: int, z: int) -> int:
	if y < 0 or y >= Blocks.CH:
		return Blocks.AIR
	return blocks[x + z * Blocks.CS + y * Blocks.AREA]

func set_block(x: int, y: int, z: int, id: int) -> void:
	if y < 0 or y >= Blocks.CH:
		return
	blocks[x + z * Blocks.CS + y * Blocks.AREA] = id

## highest non-air block in a column (or -1)
func surface_y(x: int, z: int) -> int:
	for y in range(Blocks.CH - 1, -1, -1):
		if blocks[x + z * Blocks.CS + y * Blocks.AREA] != Blocks.AIR:
			return y
	return -1
