class_name Blocks
## Block constants and flat lookup tables built from assets/data/blocks.json, so hot loops
## (meshing, lighting, collision) index a PackedByteArray instead of a dictionary.

const CS := 16          # chunk width (x, z)
const CH := 128         # chunk height
const AREA := CS * CS
const VOL := CS * CS * CH
const SEA := 46

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const COBBLE := 4
const SAND := 5
const WATER := 6
const LOG := 7
const LEAVES := 8
const PLANKS := 9
const BEDROCK := 10
const COAL_ORE := 11
const IRON_ORE := 12
const GOLD_ORE := 13
const DIAMOND_ORE := 14
const SNOW_GRASS := 15
const CACTUS := 16
const GRAVEL := 17
const TABLE := 18
const FURNACE := 19
const GLASS := 20
const SANDSTONE := 21
const BIRCH_LOG := 24
const BIRCH_LEAVES := 25
const PINE_LOG := 27
const PINE_LEAVES := 28
const TALL_GRASS := 30
const RED_FLOWER := 31
const YELLOW_FLOWER := 32
const BLUE_FLOWER := 33
const DEAD_BUSH := 34
const OAK_SAPLING := 35
const BIRCH_SAPLING := 36
const PINE_SAPLING := 37
const TORCH := 38
const CHEST := 40
const BED := 41
const CLAY := 42
const FARMLAND := 48
const WHEAT := 49
const LAVA := 51
const ICE := 52
const MOSSY_COBBLE := 53
const LADDER := 62
const DOOR := 63
const FURNACE_LIT := 23
const BLOOM_LEAVES := 76
const PRESSURE_PLATE := 81
const DART_WALL := 82
const CRACKED_BRICK := 83
const BARROW_SEAL := 84
const DROWNED_SEAL := 86          # the same, for the Drowned Hollows

## the texture atlas: 16 x 16 cells, each a tile with a gutter of half its size around it (tools/build_atlas_hd.py). It has
## mip levels. Texture coordinates are fractions of it, so only what reads it pixel by pixel needs the sizes
const ATLAS := "res://assets/textures/atlas_hd.png"
const ATLAS_CELL := 128
const ATLAS_GUTTER := 32
const ATLAS_TILE := 64
## a leaf tile -> its tuft, a ragged sprig that fills a cell of its own, gutters and all (build_atlas_hd.py TUFTS)
const TUFTS := {9: 117, 35: 118, 40: 119, 96: 120}

## model codes
const M_CUBE := 0
const M_CROSS := 1
const M_LIQUID := 2
const M_BOX := 3        # slabs, torches, chests... drawn as their box
const M_NONE := 4

static var count := 0
static var solid := PackedByteArray()
static var opaque := PackedByteArray()
static var emit := PackedByteArray()
## ids with emit > 0, in id order (built by init; Chunk.finish_generation finds them natively)
static var emit_ids := PackedByteArray()
static var atten := PackedByteArray()
static var layer := PackedByteArray()      # 0 opaque, 1 cutout (leaves, plants), 2 translucent (water)
static var model := PackedByteArray()
static var tint := PackedByteArray()       # 0 none, 1 top only, 2 all faces
static var wave := PackedByteArray()
static var airy := PackedByteArray()       # 1 for what a tree's crown borders on: neither a leaf nor opaque
static var replaceable := PackedByteArray()
static var tex := PackedInt32Array()       # 4 per block: top, side, bottom, front
static var box := PackedFloat32Array()     # 6 per block: x0 y0 z0 x1 y1 z1
static var hardness := PackedFloat32Array()
static var names := PackedStringArray()
static var sounds := PackedStringArray()
static var crop := PackedByteArray()       # 1 for crops (texture by growth stage in meta)
static var passable := PackedByteArray()   # liquids and falling blocks can move into it (air, plants, torches)
static var falls := PackedByteArray()      # sand, gravel, cinder: fall when unsupported
static var shape := PackedByteArray()      # boxes that depend on meta: 1 ladder, 2 door, 3 portal, 4 torch
static var climb := PackedByteArray()      # ladders
static var orient := PackedByteArray()     # 0 none, 1 faces the player (meta 0-3), 2 log axis (meta 0 y, 1 x, 2 z)
## liquids: meta bits 0-2 = distance from a source (0 = source), bit 3 = falling
const FALLING := 8
const LEAF_PLAYER := 1        # leaves meta bit: placed by a player, never decays
const DOOR_OPEN := 4          # door meta: bits 0-1 facing, bit 2 open, bit 3 top half
const DOOR_TOP := 8
const S_LADDER := 1
const S_DOOR := 2
const S_PORTAL := 3
const S_TORCH := 4
const S_IVY := 5
const BURNT_GROUND := 88      # where fire or lightning went over the grass (world/scars.gd)
const BURNT_LOG := 89         # a trunk whose crown burnt off (world/wildfire.gd). meta: the log it was, and is again
const SKYGLASS := 90          # what the polar lights leave (world/skyglass.gd). meta: what the ground was, 0 put there by hand
const TROPHY := 91            # a beaten beast's, one block for each kind, 91 to 94 (world/trophies.gd draws them). meta: its front
const MOUNTED := 95           # an old fish on its board, whichever it is: the trophies know (world/old_fish.gd)
const IVY := 87               # what climbs old walls (world/overgrowth.gd). meta 0-3: the way it faces, as a ladder
const IVY_TILE := 121         # all of the wall, and the next one: where it is still climbing
## the four horizontal directions in "facing" order: 0 south (+z), 1 west (-x), 2 north (-z), 3 east (+x)
static var FACING_DIR := [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0)]

## thin plate against one side of the cell, by facing index (ported from the web version's PLATE)
static func is_flower(id: int) -> bool:
	return id == RED_FLOWER or id == YELLOW_FLOWER or id == BLUE_FLOWER

static func _plate(t: float, f: int) -> PackedFloat32Array:
	match f & 3:
		0: return PackedFloat32Array([0, 0, 0, 1, 1, t])
		1: return PackedFloat32Array([1 - t, 0, 0, 1, 1, 1])
		2: return PackedFloat32Array([0, 0, 1 - t, 1, 1, 1])
	return PackedFloat32Array([0, 0, 0, t, 1, 1])

## the box of a block (x0 y0 z0 x1 y1 z1 in block units), which for ladders, doors, portals and wall
## torches depends on its metadata
static func box_of(id: int, m: int) -> PackedFloat32Array:
	match shape[id]:
		S_LADDER, S_IVY: return _plate(2.0 / 16.0, m)
		S_DOOR: return _plate(3.0 / 16.0, ((m + 1) & 3) if (m & DOOR_OPEN) else (m & 3))
		S_PORTAL:
			return PackedFloat32Array([6.0 / 16, 0, 0, 10.0 / 16, 1, 1]) if (m & 1) else PackedFloat32Array([0, 0, 6.0 / 16, 1, 1, 10.0 / 16])
		S_TORCH:
			if m >= 1 and m <= 4:
				# a wall torch (meta 1-4: 1 + the direction toward its wall) sits against the wall, raised a little
				var d: Vector2i = FACING_DIR[m - 1]
				var o := id * 6
				return PackedFloat32Array([box[o] + d.x * 0.25, box[o + 1] + 0.2, box[o + 2] + d.y * 0.25, box[o + 3] + d.x * 0.25, box[o + 4] + 0.2, box[o + 5] + d.y * 0.25])
	var o := id * 6
	return box.slice(o, o + 6)
const WHEAT_TILE := 65        # wheat0..wheat3 in the atlas

## a solid block whose collision box is a whole cube: torches, doors and the like can stand on its top or
## hang on its side (not on a slab, chest, bedroll or lantern, which would leave them floating)
static func full_cube(id: int) -> bool:
	if id <= 0 or id >= solid.size() or solid[id] == 0 or shape[id] == S_DOOR:
		return false
	var i := id * 6
	return box[i] <= 0.0 and box[i + 1] <= 0.0 and box[i + 2] <= 0.0 and box[i + 3] >= 1.0 and box[i + 4] >= 1.0 and box[i + 5] >= 1.0

static func is_liquid(id: int) -> bool:
	return id == WATER or id == LAVA

static func fluid_max(id: int) -> int:
	return 3 if id == LAVA else 7

## surface height of a liquid cell from its meta (1 when falling)
static func fluid_height(id: int, m: int) -> float:
	if m & FALLING:
		return 1.0
	var l := m & 7
	return (8.0 - l * 2.0) / 9.0 if id == LAVA else (8.0 - l) / 9.0

static func crop_tile(m: int) -> int:
	return WHEAT_TILE + (3 if m >= 7 else (2 if m >= 4 else (1 if m >= 2 else 0)))

## the side a facing block's front is on, by meta: 0 south (+z), 1 west (-x), 2 north (-z), 3 east (+x)
static var FACING_FACE := PackedInt32Array([4, 1, 5, 0])
static var defs: Array = []

## the atlas tile on face f (0 +x, 1 -x, 2 +y, 3 -y, 4 +z, 5 -z) of a block with metadata m
static func face_tile(id: int, f: int, m: int) -> int:
	var o := orient[id]
	if o == 1:
		if f == 2: return tex[id * 4]
		if f == 3: return tex[id * 4 + 2]
		return tex[id * 4 + 3] if f == FACING_FACE[m & 3] else tex[id * 4 + 1]
	if o == 2 and (m & 3) != 0:
		var ends := (f <= 1) if (m & 3) == 1 else (f >= 4)
		return tex[id * 4] if ends else tex[id * 4 + 1]
	if f == 2: return tex[id * 4]
	if f == 3: return tex[id * 4 + 2]
	return tex[id * 4 + 1]

static func init(list: Array) -> void:
	defs = list
	count = list.size()
	for arr in [solid, opaque, emit, atten, layer, model, tint, wave, airy, replaceable, orient, crop, passable, falls, shape, climb]:
		arr.resize(count)
	tex.resize(count * 4); box.resize(count * 6); hardness.resize(count)
	names.resize(count); sounds.resize(count)
	for i in count:
		var b: Dictionary = list[i]
		solid[i] = 1 if b.solid else 0
		opaque[i] = 1 if b.opaque else 0
		emit[i] = int(b.emit)
		atten[i] = int(b.atten)
		layer[i] = int(b.layer)
		var m: String = b.model
		model[i] = M_CUBE if m == "cube" else M_CROSS if m in ["cross", "crop"] else M_LIQUID if m == "liquid" else M_NONE if i == AIR or m == "trophy" else M_BOX
		tint[i] = 1 if b.tint == "top" else 2 if b.tint == "all" else 0
		wave[i] = int(b.wave)
		airy[i] = 0 if b.opaque or wave[i] == 2 else 1
		replaceable[i] = 1 if b.replace or i == AIR else 0
		orient[i] = 1 if b.get("facing", false) else (2 if b.get("axis", false) else 0)
		crop[i] = 1 if m == "crop" else 0
		shape[i] = {"ladder": S_LADDER, "door": S_DOOR, "portal": S_PORTAL, "torch": S_TORCH, "ivy": S_IVY}.get(m, 0)
		climb[i] = 1 if b.get("climb", false) else 0
		falls[i] = 1 if b.get("falls", false) else 0
		var washable := m == "cross" or m == "crop" or m == "torch"
		passable[i] = 1 if i == AIR or (b.replace and not (m == "liquid")) or washable else 0
		for k in 4:
			tex[i * 4 + k] = int(b.tex[k])
		var bx: Array = b.box if b.box != null else [0, 0, 0, 1, 1, 1]
		for k in 6:
			box[i * 6 + k] = float(bx[k])
		hardness[i] = float(b.hard) if b.hard != null else -1.0
		names[i] = b.name
		sounds[i] = b.sound
	emit_ids = PackedByteArray()
	for i in count:
		if emit[i] > 0:
			emit_ids.append(i)
	# air is never solid or opaque
	solid[AIR] = 0; opaque[AIR] = 0; airy[AIR] = 1

## how much light a block gives: its own, and a pane of Skyglass still in the ground only a little
static func light_of(id: int, meta: int) -> int:
	return Skyglass.FAINT if id == SKYGLASS and meta != 0 else emit[id]

static func index(x: int, y: int, z: int) -> int:
	return x + z * CS + y * AREA
