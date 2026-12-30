class_name ChunkMesher
extends RefCounted
## Builds the meshes for one chunk from it and its 8 neighbours. Runs on worker threads.
##
## Three layers: 0 solid blocks, 1 cutout (leaves, plants, glass), 2 water. Faces between two opaque
## blocks are never generated. Each vertex carries:
##   COLOR.rgb  biome tint × ambient occlusion       COLOR.a  wave (0 still, 0.5 leaves, 1 plant tip); on solid blocks how
##              high in its block the side of one ends that snow can lie on (0: none lies there)
##   UV2.x      sky light 0..1                       UV2.y    block light 0..1
## Solid blocks (layer 0) use encoded UVs: tile column/row × 256 + 64 + a block coordinate that keeps running
## across merged faces; the solid shaders repeat the tile from it (terrain_common.gdshaderinc, solid_texture).
## Faces whose four corners share light, AO and tint are merged into larger quads (greedy meshing).

const CS := Blocks.CS
const CH := Blocks.CH
const AREA := Blocks.AREA
const M := VoxelLight.M
const W := VoxelLight.W
const ATLAS := 1024.0
const CELL := 64.0
const GUT := 16.0
const TILE := 32.0
static var AO_LEVELS := PackedFloat32Array([0.5, 0.68, 0.84, 1.0])

# face order: +X, -X, +Y, -Y, +Z, -Z; corners (x,y,z) of the quad in counter-clockwise order seen from outside
# Shared tables are packed arrays: several worker threads read them at once, and packed arrays can be
# read concurrently (plain Arrays can't — their reference counting races).
static var N := PackedVector3Array([Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)])
## corner k of face f is (FCF[(f*4+k)*3], +1, +2)
static var FCF := PackedInt32Array([
	1, 0, 1,  1, 0, 0,  1, 1, 0,  1, 1, 1,
	0, 0, 0,  0, 0, 1,  0, 1, 1,  0, 1, 0,
	0, 1, 1,  1, 1, 1,  1, 1, 0,  0, 1, 0,
	0, 0, 0,  1, 0, 0,  1, 0, 1,  0, 0, 1,
	0, 0, 1,  1, 0, 1,  1, 1, 1,  0, 1, 1,
	1, 0, 0,  0, 0, 0,  0, 1, 0,  1, 1, 0,
])
static var FDX := PackedInt32Array([1, -1, 0, 0, 0, 0])
static var FDY := PackedInt32Array([0, 0, 1, -1, 0, 0])
static var FDZ := PackedInt32Array([0, 0, 0, 0, 1, -1])

## corner k of face f as an Array [x, y, z] (for the slower, rarer block shapes)
static func corner(f: int, k: int) -> Array:
	var i := (f * 4 + k) * 3
	return [FCF[i], FCF[i + 1], FCF[i + 2]]

class Layer:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

var chunks: Array            # 9 chunks around the centre, index (dz+1)*3 + (dx+1)
var center: Chunk
var stands := Vector3i.ZERO  # where the middle chunk's first block is in the world: leaves are bent and grass is strewn by it
var L: VoxelLight
var smooth := true
var use_ao := true
var fancy := true
var simple := false             # round crowns with far fewer sprigs: one through a block, not two (full tree crowns off, Low)
var rims := false              # sides whose top is open to the sky are marked: snow hangs over that edge (solid_year)
var layers: Array = []
var glow := PackedByteArray()  # block light 0..15 in the cell above each column's highest opaque block (Chunk.glow)
# greedy meshing: one grid of face keys (0 = none) per face direction, back to back (_gsize cells each), and the
# cells that hold a key in the order they were found (raster order within each direction's slices)
var _grid := PackedInt64Array()
var _cells := PackedInt32Array()
var _gh := 0                   # grid rows for the side faces (top + 1)
var _gsize := 0
# per-face scratch for _cube_fast (each job has its own mesher, so worker threads never share these)
var _faov := PackedInt32Array([3, 3, 3, 3])
var _fsky := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _fblk := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
# per-corner scratch
var _ao := [3, 3, 3, 3]
var _sky := [15.0, 15.0, 15.0, 15.0]
var _blk := [0.0, 0.0, 0.0, 0.0]
# how deep each column of liquid is below the layer being meshed (18 x 18: the chunk and a cell round it; -1 = not counted
# yet), for _depth_at. The layers are walked bottom to top, so one layer's worth is enough
var _depths := PackedInt32Array()
var _depths_y := -1
const DEEP := 10               # deeper than this looks the same

static var TUFT := _tufts()     # leaf tile -> tuft tile, 0 = none

static func _tufts() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(256)
	for t in Blocks.TUFTS:
		out[t] = Blocks.TUFTS[t]
	return out

func _init(nine: Array, opts := {}) -> void:
	chunks = nine
	center = nine[4]
	stands = Vector3i(center.cx * CS, 0, center.cz * CS)
	smooth = opts.get("smooth", true)
	use_ao = opts.get("ao", true)
	fancy = opts.get("fancy", true)
	simple = opts.get("simple", false)
	rims = opts.get("rims", false)
	care = opts.get("care", PackedFloat32Array())

## snow lies on a block with this on top of it: nothing, a plant or a torch
static func _bare(id: int) -> bool:
	return id == Blocks.AIR or Blocks.model[id] == Blocks.M_CROSS or Blocks.shape[id] == Blocks.S_TORCH

## block id at chunk-local coordinates, x and z may be -1..16 (neighbour chunks)
func at(x: int, y: int, z: int) -> int:
	if y < 0: return Blocks.BEDROCK
	if y >= CH: return Blocks.AIR
	if x >= 0 and x < CS and z >= 0 and z < CS:
		return center.blocks[x + z * CS + y * AREA]
	var cx := 0 if x < 0 else (2 if x >= CS else 1)
	var cz := 0 if z < 0 else (2 if z >= CS else 1)
	var c: Chunk = chunks[cz * 3 + cx]
	if c == null: return Blocks.STONE
	return c.blocks[(x - (cx - 1) * CS) + (z - (cz - 1) * CS) * CS + y * AREA]

## metadata at chunk-local coordinates, x and z may be -1..16
func meta_at(x: int, y: int, z: int) -> int:
	if y < 0 or y >= CH: return 0
	if x >= 0 and x < CS and z >= 0 and z < CS:
		return center.meta[x + z * CS + y * AREA]
	var cx := 0 if x < 0 else (2 if x >= CS else 1)
	var cz := 0 if z < 0 else (2 if z >= CS else 1)
	var c: Chunk = chunks[cz * 3 + cx]
	if c == null: return 0
	return c.meta[(x - (cx - 1) * CS) + (z - (cz - 1) * CS) * CS + y * AREA]

func opq(x: int, y: int, z: int) -> int:
	return Blocks.opaque[at(x, y, z)]

# padded copies of the area around the chunk: x and z -1..16, y -1..top+1. Index pad(x, y, z).
const PW := CS + 2
const PA := PW * PW
var pb := PackedByteArray()    # block ids
var po := PackedByteArray()    # opaque flags
var ps := PackedByteArray()    # sky light
var pl := PackedByteArray()    # block light
var ph := 0                    # padded height (levels)
# per face and corner: padded index offsets of the two side cells and the diagonal cell (for AO and light)
var _offs := PackedInt32Array()   # corner neighbour offsets, flat: face f, corner k, neighbour j at (f * 4 + k) * 3 + j

func _pad_index(x: int, y: int, z: int) -> int:
	return (x + 1) + (z + 1) * PW + (y + 1) * PA

func _build_padded(top: int) -> void:
	ph = min(top + 3, CH + 1) + 1
	var n := PA * ph
	pb.resize(n); po.resize(n); ps.resize(n); pl.resize(n)
	# which neighbour chunk and local coordinate each padded column comes from
	var pc := PackedInt32Array(); pc.resize(PW)
	var plc := PackedInt32Array(); plc.resize(PW)
	for p in PW:
		var v := p - 1
		pc[p] = 0 if v < 0 else (2 if v >= CS else 1)
		plc[p] = v - (pc[p] - 1) * CS
	var light := L.light
	var heights := L.heights
	var wa := VoxelLight.WA
	var w := VoxelLight.W
	var opaque := Blocks.opaque    # shared tables: read once here, not per cell
	var empty := PackedByteArray()
	for pz in PW:
		for px in PW:
			var c: Chunk = chunks[pc[pz] * 3 + pc[px]]
			var cbl: PackedByteArray = c.blocks if c != null else empty   # once per column, not per cell
			var col := plc[px] + plc[pz] * CS
			var rx := px - 1 + M
			var rz := pz - 1 + M
			var lcol := rx + rz * w
			var h := heights[lcol]
			for py in ph:
				var y := py - 1
				var i := px + pz * PW + py * PA
				var id := 0
				if y < 0:
					id = Blocks.BEDROCK
				elif y >= CH:
					id = Blocks.AIR
				elif c == null:
					id = Blocks.STONE
				else:
					id = cbl[col + y * AREA]
				pb[i] = id
				po[i] = opaque[id]
				if y >= CH or (y >= 0 and y > h):
					ps[i] = 15
					pl[i] = light[lcol + y * wa] & 15 if y < CH else 0
				elif y < 0:
					ps[i] = 0; pl[i] = 0
				else:
					var lv := light[lcol + y * wa]
					ps[i] = lv >> 4
					pl[i] = lv & 15

func _build_offsets() -> void:
	_offs = PackedInt32Array()
	for f in 6:
		var n: Vector3 = N[f]
		for k in 4:
			var c: Array = corner(f, k)
			var s1 := Vector3i.ZERO
			var s2 := Vector3i.ZERO
			if n.x != 0:
				s1.y = 1 if c[1] else -1; s2.z = 1 if c[2] else -1
			elif n.y != 0:
				s1.x = 1 if c[0] else -1; s2.z = 1 if c[2] else -1
			else:
				s1.x = 1 if c[0] else -1; s2.y = 1 if c[1] else -1
			var d1 := s1.x + s1.z * PW + s1.y * PA
			var d2 := s2.x + s2.z * PW + s2.y * PA
			_offs.append(d1); _offs.append(d2); _offs.append(d1 + d2)

# This build's references to shared tables (Blocks.*, this class's statics, the centre chunk's arrays),
# taken once in build(). Reading a static or another object's array copies it (a reference count bump
# that every worker thread fights over); reading the mesher's own member doesn't.
var _t_tex := PackedInt32Array()
var _t_tint := PackedByteArray()
var _t_layer := PackedByteArray()
var _t_wave := PackedByteArray()
var _t_airy := PackedByteArray()
var _bend := PackedVector3Array()
var _look := PackedVector3Array()
var _t_orient := PackedByteArray()
var _n := PackedVector3Array()
var _fcf := PackedInt32Array()
var _ao_l := PackedFloat32Array()
var _cmeta := PackedByteArray()
## birch leaves take no colour from the climate, but they wither with the land all the same (pines are evergreen)
func _birch(x: int, z: int) -> Color:
	var u := (x + 0.5) / CS
	return Care.coloured(Color.WHITE, lerpf(lerpf(care[0], care[1], u), lerpf(care[2], care[3], u), (z + 0.5) / CS)).clamp()

var _ctints := PackedByteArray()
var _dry := false
const DRY := Color(1.0, 0.5, 0.5)
var care := PackedFloat32Array()       # the land's mood at the chunk's four corners (world/care.gd)

## profiling for tests/measure_mesher.gd (off in the game): microseconds per phase, added up
var prof := false
var prof_us := {}

func _lap(phase: String, t: int) -> int:
	var now := Time.get_ticks_usec()
	prof_us[phase] = int(prof_us.get(phase, 0)) + now - t
	return now

func build() -> Array:
	var t := Time.get_ticks_usec() if prof else 0
	_t_tex = Blocks.tex
	_t_tint = Blocks.tint
	_t_layer = Blocks.layer
	_t_wave = Blocks.wave
	_t_airy = Blocks.airy
	_bend = BEND
	_look = LOOK
	_t_orient = Blocks.orient
	_n = N
	_fcf = FCF
	_ao_l = AO_LEVELS
	_cmeta = center.meta
	_ctints = Care.tints(center.tints, care)
	for k in care: _dry = _dry or k < -50.0
	L = VoxelLight.new()
	L.compute(chunks)
	if prof: t = _lap("light", t)
	layers = [Layer.new(), Layer.new(), Layer.new(), Layer.new()]   # opaque, cutout, water, portals
	var top: int = min(center.top, CH - 1)
	_build_padded(top)
	_build_offsets()
	glow.resize(AREA)
	for i in AREA:
		var y := center.heights[i] + 1
		glow[i] = pl[_pad_index(i & 15, y, i >> 4)] if y < CH and y + 1 < ph else 0
	if prof: t = _lap("padding", t)
	var fdi := PackedInt32Array([1, -1, PA, -PA, PW, -PW])   # padded index step per face
	_gh = top + 1
	_gsize = CS * CS * _gh
	_grid = PackedInt64Array()
	_grid.resize(_gsize * 6)
	_cells = PackedInt32Array()
	var cblocks := center.blocks
	var model := Blocks.model
	var full := po
	for y in range(0, top + 1):
		for z in CS:
			var row := z * CS + y * AREA
			var prow := 1 + (z + 1) * PW + (y + 1) * PA
			for x in CS:
				var id := cblocks[x + row]
				if id == Blocks.AIR:
					continue
				var i := x + prow
				# buried on all six sides, as most of the ground is: nothing to draw
				if full[i + 1] + full[i - 1] + full[i + PA] + full[i - PA] + full[i + PW] + full[i - PW] == 6 and model[id] == Blocks.M_CUBE:
					continue
				match model[id]:
					Blocks.M_CUBE: _cube_fast(id, x, y, z, fdi)
					Blocks.M_CROSS: _cross(id, x, y, z)
					Blocks.M_LIQUID: _liquid(id, x, y, z)
					Blocks.M_BOX: _box(id, x, y, z)
	if prof: t = _lap("faces", t)
	_greedy()
	if prof: t = _lap("greedy", t)
	_grid = PackedInt64Array()
	_cells = PackedInt32Array()
	var out := []
	for ly in layers:
		var l: Layer = ly
		if l.idx.is_empty():
			out.append(null)
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = l.verts
		arr[Mesh.ARRAY_NORMAL] = l.norms
		arr[Mesh.ARRAY_TEX_UV] = l.uvs
		arr[Mesh.ARRAY_TEX_UV2] = l.uv2
		arr[Mesh.ARRAY_COLOR] = l.cols
		arr[Mesh.ARRAY_INDEX] = l.idx
		out.append(arr)
	if prof: t = _lap("output arrays", t)
	return out

func _tint(id: int, face: int, x: int, z: int) -> Color:
	var t := Blocks.tint[id]
	if t == 0 or (t == 1 and face != 2):
		return Color.WHITE
	var i := (x + z * CS) * 3
	return Color8(_ctints[i], _ctints[i + 1], _ctints[i + 2])

func _tile_uv(tile: int) -> Rect2:
	var u0 := (float(tile % 16) * CELL + GUT) / ATLAS
	var v0 := (float(tile / 16) * CELL + GUT) / ATLAS
	return Rect2(u0, v0, TILE / ATLAS, TILE / ATLAS)

func _face_tile(id: int, f: int, x := 0, y := 0, z := 0) -> int:
	if Blocks.orient[id] != 0:
		return Blocks.face_tile(id, f, center.meta[x + z * CS + y * Blocks.AREA])
	if f == 2: return Blocks.tex[id * 4]
	if f == 3: return Blocks.tex[id * 4 + 2]
	return Blocks.tex[id * 4 + 1]

## AO and light for the 4 corners of face f whose outward cell is (ax, ay, az) in chunk coordinates
func _corners(f: int, ax: int, ay: int, az: int, do_ao: bool) -> void:
	var rx := ax + M
	var rz := az + M
	var s0 := float(L.sky_at(rx, ay, rz))
	var b0 := float(L.blk_at(rx, ay, rz))
	var n: Vector3 = N[f]
	for k in 4:
		var c: Array = corner(f, k)
		var s1x := 0; var s1y := 0; var s1z := 0; var s2x := 0; var s2y := 0; var s2z := 0
		if n.x != 0:
			s1y = 1 if c[1] else -1; s2z = 1 if c[2] else -1
		elif n.y != 0:
			s1x = 1 if c[0] else -1; s2z = 1 if c[2] else -1
		else:
			s1x = 1 if c[0] else -1; s2y = 1 if c[1] else -1
		var o1 := opq(ax + s1x, ay + s1y, az + s1z)
		var o2 := opq(ax + s2x, ay + s2y, az + s2z)
		var o3 := opq(ax + s1x + s2x, ay + s1y + s2y, az + s1z + s2z)
		_ao[k] = (0 if (o1 and o2) else 3 - (o1 + o2 + o3)) if do_ao else 3
		if smooth:
			var ss := s0; var bs := b0; var cnt := 1.0
			if o1 == 0:
				ss += L.sky_at(rx + s1x, ay + s1y, rz + s1z); bs += L.blk_at(rx + s1x, ay + s1y, rz + s1z); cnt += 1.0
			if o2 == 0:
				ss += L.sky_at(rx + s2x, ay + s2y, rz + s2z); bs += L.blk_at(rx + s2x, ay + s2y, rz + s2z); cnt += 1.0
			if o3 == 0 and not (o1 and o2):
				ss += L.sky_at(rx + s1x + s2x, ay + s1y + s2y, rz + s1z + s2z); bs += L.blk_at(rx + s1x + s2x, ay + s1y + s2y, rz + s1z + s2z); cnt += 1.0
			_sky[k] = ss / cnt; _blk[k] = bs / cnt
		else:
			_sky[k] = s0; _blk[k] = b0

func _quad(l: Layer, p: Array, uv: Array, n: Vector3, tint: Color, wave: PackedFloat32Array, flip: bool) -> void:
	var base := l.verts.size()
	var solid: bool = l == layers[0]
	for k in 4:
		l.verts.append(p[k])
		l.norms.append(n)
		l.uvs.append(encode_uv(uv[k]) if solid else uv[k])
		l.uv2.append(Vector2(_sky[k] / 15.0, _blk[k] / 15.0))
		var a: float = AO_LEVELS[_ao[k]]
		l.cols.append(Color(tint.r * a, tint.g * a, tint.b * a, wave[k]))
	# Godot front faces wind clockwise: emit (0,2,1),(0,3,2); flip the diagonal to smooth AO
	if flip:
		l.idx.append_array([base + 1, base + 3, base + 2, base + 1, base, base + 3])
	else:
		l.idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

static var STILL := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
static var LEAF := PackedFloat32Array([0.5, 0.5, 0.5, 0.5])

func _face_visible(id: int, nb: int) -> bool:
	if Blocks.opaque[nb] == 1:
		return false
	if nb == id and (id == Blocks.GLASS or id == Blocks.SKYGLASS or Blocks.layer[id] == 2):
		return false     # no faces between two glass or two water blocks
	if nb == id and not fancy and Blocks.layer[id] == 1:
		return false     # fast leaves: no inner faces
	return true

func _cube(id: int, x: int, y: int, z: int) -> void:
	var l: Layer = layers[Blocks.layer[id]]
	var wave: PackedFloat32Array = LEAF if Blocks.wave[id] == 2 else STILL
	for f in 6:
		var nx: int = x + FDX[f]
		var ny: int = y + FDY[f]
		var nz: int = z + FDZ[f]
		if not _face_visible(id, at(nx, ny, nz)):
			continue
		_corners(f, nx, ny, nz, use_ao)
		var r := _tile_uv(_face_tile(id, f, x, y, z))
		var p := []
		var uv := []
		for k in 4:
			var c: Array = corner(f, k)
			p.append(Vector3(x + c[0], y + c[1], z + c[2]))
			uv.append(_face_uv(f, c, r))
		_quad(l, p, uv, N[f], _tint(id, f, x, z), wave, _ao[0] + _ao[2] < _ao[1] + _ao[3])

## the hot path: a full cube, everything read from the padded arrays by index
func _cube_fast(id: int, x: int, y: int, z: int, fdi: PackedInt32Array) -> void:
	var l: Layer = layers[_t_layer[id]]
	var wv := 0.5 if _t_wave[id] == 2 else 0.0
	var pi := (x + 1) + (z + 1) * PW + (y + 1) * PA
	var lay := _t_layer[id]
	var orient := _t_orient[id]
	var mt := _cmeta[x + z * CS + y * Blocks.AREA] if orient != 0 else 0
	# fancy leaves: no faces between leaves (what shows through the holes is the tufts), corners lit as if rounded
	var bushy := fancy and wv > 0.0 and lay == 1
	var rim := rims and lay == 0 and ps[pi + PA] >= 13 and _bare(pb[pi + PA])
	var x0w := stands.x + x
	var z0w := stands.z + z
	var out_dir := Vector3.ZERO
	var out_sky := -1
	var out_blk := 0
	for f in 6:
		var ai := pi + fdi[f]
		var nb := pb[ai]
		if po[ai] == 1:
			continue
		if nb == id and (id == Blocks.GLASS or id == Blocks.SKYGLASS or lay == 2 or (not fancy and lay == 1)):
			continue
		if bushy and _t_wave[nb] == 2 and _t_layer[nb] == 1:
			continue
		var s0 := ps[ai]
		var b0 := pl[ai]
		# per-face scratch kept on the mesher and written in place: allocating three packed arrays for every
		# visible face added up (packed arrays copy on write, so no local alias)
		for k in 4:
			_faov[k] = 3; _fsky[k] = s0; _fblk[k] = b0
		for k in 4:
			var oi := (f * 4 + k) * 3
			var i1 := ai + _offs[oi]
			var i2 := ai + _offs[oi + 1]
			var i3 := ai + _offs[oi + 2]
			var o1 := po[i1]
			var o2 := po[i2]
			var o3 := po[i3]
			if use_ao:
				_faov[k] = 0 if (o1 == 1 and o2 == 1) else 3 - (o1 + o2 + o3)
			if smooth:
				var ss := float(s0)
				var bs := float(b0)
				var cnt := 1.0
				if o1 == 0:
					ss += ps[i1]; bs += pl[i1]; cnt += 1.0
				if o2 == 0:
					ss += ps[i2]; bs += pl[i2]; cnt += 1.0
				if o3 == 0 and not (o1 == 1 and o2 == 1):
					ss += ps[i3]; bs += pl[i3]; cnt += 1.0
				_fsky[k] = ss / cnt
				_fblk[k] = bs / cnt
		var tile := (_t_tex[id * 4] if f == 2 else (_t_tex[id * 4 + 2] if f == 3 else _t_tex[id * 4 + 1])) if orient == 0 else Blocks.face_tile(id, f, mt)
		var u0 := (float(tile % 16) * CELL + GUT) / ATLAS
		var v0 := (float(tile / 16) * CELL + GUT) / ATLAS
		var us := TILE / ATLAS
		var tint := Color.WHITE
		var t := _t_tint[id]
		if t == 2 or (t == 1 and f == 2):
			var ti := (x + z * CS) * 3
			tint = Color8(_ctints[ti], _ctints[ti + 1], _ctints[ti + 2])
		elif t == 1 and _dry:                                    # the fringe of dead grass down the sides
			var ti := (x + z * CS) * 3
			if _ctints[ti] > _ctints[ti + 1] * 1.5: tint = DRY
		elif id == Blocks.BIRCH_LEAVES and care.size() == 4: tint = _birch(x, z)
		if lay == 1 and id == Blocks.SKYGLASS:                       # it glows itself, however little it gives
			for k in 4:
				_faov[k] = 3; _fblk[k] = 12.5
		if lay == 0 and wv == 0.0 and _faov[0] == _faov[1] and _faov[0] == _faov[2] and _faov[0] == _faov[3] \
				and _fsky[0] == _fsky[1] and _fsky[0] == _fsky[2] and _fsky[0] == _fsky[3] \
				and _fblk[0] == _fblk[1] and _fblk[0] == _fblk[2] and _fblk[0] == _fblk[3]:
			# a uniform face: left for the greedy pass to merge with its like neighbours
			var key: int = (1 << 50) | tile | (_faov[0] << 8) | (roundi(_fsky[0] * 12.0) << 10) | (roundi(_fblk[0] * 12.0) << 18) \
				| (tint.r8 << 26) | (tint.g8 << 34) | (tint.b8 << 42) | (int(rim and f != 2 and f != 3) << 51)
			var gi := (y * AREA + z * CS + x) if f == 2 or f == 3 else ((x * CS * _gh + y * CS + z) if f < 2 else (z * CS * _gh + y * CS + x))
			_grid[f * _gsize + gi] = key
			_cells.append(f * _gsize + gi)
			continue
		var n: Vector3 = _n[f]
		var base := l.verts.size()
		var tc := float(tile % 16) * 256.0 + 64.0
		var tr := float(tile / 16) * 256.0 + 64.0
		for k in 4:
			var fi := (f * 4 + k) * 3
			var cx := _fcf[fi]
			var cy := _fcf[fi + 1]
			var cz := _fcf[fi + 2]
			if bushy:
				var o := pi + (cx - 1) + (cz - 1) * PW + (cy - 1) * PA      # the lowest of the eight cells round the corner
				var m := _t_airy[pb[o]] | (_t_airy[pb[o + 1]] << 1) | (_t_airy[pb[o + PW]] << 2) | (_t_airy[pb[o + PW + 1]] << 3) \
					| (_t_airy[pb[o + PA]] << 4) | (_t_airy[pb[o + PA + 1]] << 5) | (_t_airy[pb[o + PA + PW]] << 6) | (_t_airy[pb[o + PA + PW + 1]] << 7)
				var h := ((x0w + cx) * 73856093) ^ ((stands.y + y + cy) * 19349663) ^ ((z0w + cz) * 83492791)
				h = (h ^ (h >> 13)) * 1274126177
				l.norms.append(_look[m * 6 + f])
				l.verts.append(_bend[m] + Vector3(x + cx + ((h >> 8) & 255) * 0.0009 - 0.115, y + cy + ((h >> 16) & 255) * 0.0009 - 0.115, z + cz + ((h >> 24) & 255) * 0.0009 - 0.115))
			else:
				l.verts.append(Vector3(x + cx, y + cy, z + cz))
				l.norms.append(n)
			var u := 0.0
			var v := 0.0
			match f:
				0: u = 1.0 - cz; v = 1.0 - cy
				1: u = cz; v = 1.0 - cy
				2, 3: u = cx; v = cz
				4: u = cx; v = 1.0 - cy
				5: u = 1.0 - cx; v = 1.0 - cy
			l.uvs.append(Vector2(tc + u, tr + v) if lay == 0 else Vector2(u0 + u * us, v0 + v * us))
			l.uv2.append(Vector2(_fsky[k] / 15.0, _fblk[k] / 15.0))
			var a: float = _ao_l[_faov[k]]
			l.cols.append(Color(tint.r * a, tint.g * a, tint.b * a, 1.0 if rim and f != 2 and f != 3 else wv))
		# six appends, not append_array([...]): that literal allocated an Array and a packed copy per face
		if _faov[0] + _faov[2] < _faov[1] + _faov[3]:
			l.idx.append(base + 1); l.idx.append(base + 3); l.idx.append(base + 2)
			l.idx.append(base + 1); l.idx.append(base); l.idx.append(base + 3)
		else:
			l.idx.append(base); l.idx.append(base + 2); l.idx.append(base + 1)
			l.idx.append(base); l.idx.append(base + 3); l.idx.append(base + 2)
		if bushy:
			out_dir += n
			if s0 > out_sky:
				out_sky = s0
			if b0 > out_blk:
				out_blk = b0
	if out_sky >= 0:
		_tuft(l, id, x, y, z, out_dir, out_sky / 15.0, out_blk / 15.0)

## Leaf blocks at the edge of a crown are drawn as one round, lumpy thing: each corner moves in where the crown has a corner
## or an edge, a little to any side elsewhere (chance), and is lit as if it looked away from the leaves round it. Both follow
## from the eight cells round the corner and its place in the world, so blocks still meet exactly, across chunks as well.
## Eight cells, open or not: 256 cases, worked out once. Which way it looks also takes half of the face's own direction
static var BEND := _bends(false)      # case -> movement
static var LOOK := _bends(true)       # case * 6 + face -> normal

static func _bends(normals: bool) -> PackedVector3Array:
	var tuck := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.10, 0.20, 0.34, 0.34])     # how far in, by how many of the eight cells are open
	var out := PackedVector3Array()
	for m in 256:
		var d := Vector3.ZERO
		var open := 0
		for j in 8:
			if m & (1 << j):
				open += 1
				d += Vector3((j & 1) * 2 - 1, (j >> 2) * 2 - 1, ((j >> 1) & 1) * 2 - 1)
		if normals:
			for f in 6:
				out.append((N[f] + d * 0.35).normalized())
		else:
			out.append(-d.normalized() * tuck[open])
	return out

## two ragged sprigs crossed through a leaf block at the edge of the crown, larger than the block and tilted, each one
## differently: they break up the cube's outline and fill what shows through its holes
func _tuft(l: Layer, id: int, x: int, y: int, z: int, out_dir: Vector3, sky: float, blk: float) -> void:
	var tile := TUFT[_t_tex[id * 4]]
	if tile == 0:
		return
	var h := hash(stands + Vector3i(x, y, z))
	var tint := Color.WHITE
	if _t_tint[id] == 2:
		var ti := (x + z * CS) * 3
		tint = Color8(_ctints[ti], _ctints[ti + 1], _ctints[ti + 2])
	elif id == Blocks.BIRCH_LEAVES and care.size() == 4: tint = _birch(x, z)
	tint.a = 0.5
	var u0 := float(tile % 16) / 16.0
	var v0 := float(tile / 16) / 16.0
	var away := out_dir.normalized() if out_dir != Vector3.ZERO else Vector3.UP
	var c := Vector3(x + 0.5, y + 0.5, z + 0.5) + away * 0.22
	var turn := float(h & 255) / 255.0 * TAU
	var light := Vector2(sky, blk)
	for d in (1 if simple else 2):
		var a := turn + d * (PI * 0.5) + float((h >> (8 + d * 4)) & 15) * 0.03
		var side := Vector3(cos(a), 0.0, sin(a))
		var up := Vector3(-side.z * 0.55, 0.835, side.x * 0.55)      # leaning back by a third of a right angle
		var r := 0.92 + float((h >> (16 + d * 4)) & 15) * 0.016
		var e := side * r
		var g := up * r
		var base := l.verts.size()
		l.verts.append(c - e - g); l.verts.append(c + e - g); l.verts.append(c + e + g); l.verts.append(c - e + g)
		l.uvs.append(Vector2(u0, v0 + 0.0625)); l.uvs.append(Vector2(u0 + 0.0625, v0 + 0.0625)); l.uvs.append(Vector2(u0 + 0.0625, v0)); l.uvs.append(Vector2(u0, v0))
		for k in 4:
			var out := (away + (e if k == 1 or k == 2 else -e) * 0.5 + (g if k > 1 else -g) * 0.5).normalized()
			l.norms.append(out)
			l.uv2.append(light)
			l.cols.append(tint)
		l.idx.append(base); l.idx.append(base + 2); l.idx.append(base + 1)
		l.idx.append(base); l.idx.append(base + 3); l.idx.append(base + 2)

## an atlas UV (inside one tile) as a solid-layer UV: tile column/row × 256 + 64 + the position in the tile 0..1
static func encode_uv(a: Vector2) -> Vector2:
	var px := a * ATLAS
	var col := floorf(px.x / CELL)
	var row := floorf(px.y / CELL)
	return Vector2(col * 256.0 + 64.0 + (px.x - col * CELL - GUT) / TILE, row * 256.0 + 64.0 + (px.y - row * CELL - GUT) / TILE)

## merges the uniform faces recorded by _cube_fast into rectangles (each grows along a, then along b) and
## emits one quad per rectangle. Cells within a direction f (offset f * _gsize): ±Y faces y*256 + z*16 + x
## (a = x, b = z, 16 rows); ±X faces x*16*H + y*16 + z (a = z, b = y); ±Z faces z*16*H + y*16 + x (a = x,
## b = y), H = top + 1.
func _greedy() -> void:
	var l: Layer = layers[0]
	for ci in _cells:
		var key := _grid[ci]
		if key == 0:
			continue   # already part of a rectangle
		var f := ci / _gsize
		var gi := ci - f * _gsize
		var rows := CS if f == 2 or f == 3 else _gh
		var plane := CS * rows
		var r := gi % plane
		var a := r % CS
		var b := r / CS
		var w := 1
		while a + w < CS and _grid[ci + w] == key:
			w += 1
		var h := 1
		while b + h < rows:
			var row := ci + h * CS
			var ok := true
			for i in w:
				if _grid[row + i] != key:
					ok = false
					break
			if not ok:
				break
			h += 1
		for jj in h:
			for i in w:
				_grid[ci + jj * CS + i] = 0
		# the rectangle's first block and its size along x, y, z
		var s := gi / plane
		var x0 := 0
		var y0 := 0
		var z0 := 0
		var wx := 1
		var wy := 1
		var wz := 1
		if f == 2 or f == 3:
			x0 = a; z0 = b; y0 = s; wx = w; wz = h
		elif f < 2:
			z0 = a; y0 = b; x0 = s; wz = w; wy = h
		else:
			x0 = a; y0 = b; z0 = s; wx = w; wy = h
		var n: Vector3 = _n[f]
		var tile := key & 255
		var ao: float = _ao_l[(key >> 8) & 3]
		var lv := Vector2(float((key >> 10) & 255) / 180.0, float((key >> 18) & 255) / 180.0)   # (×12) / 15
		var col := Color(float((key >> 26) & 255) / 255.0 * ao, float((key >> 34) & 255) / 255.0 * ao, float((key >> 42) & 255) / 255.0 * ao, float((key >> 51) & 1))
		var tc := float(tile % 16) * 256.0 + 64.0
		var tr := float(tile / 16) * 256.0 + 64.0
		var base := l.verts.size()
		for k in 4:
			var fi := (f * 4 + k) * 3
			var cx := _fcf[fi]
			var cy := _fcf[fi + 1]
			var cz := _fcf[fi + 2]
			l.verts.append(Vector3(x0 + cx * wx, y0 + cy * wy, z0 + cz * wz))
			l.norms.append(n)
			var u := 0.0
			var v := 0.0
			match f:
				0: u = wz * (1 - cz); v = wy * (1 - cy)
				1: u = wz * cz; v = wy * (1 - cy)
				2, 3: u = wx * cx; v = wz * cz
				4: u = wx * cx; v = wy * (1 - cy)
				5: u = wx * (1 - cx); v = wy * (1 - cy)
			l.uvs.append(Vector2(tc + u, tr + v))
			l.uv2.append(lv)
			l.cols.append(col)
		l.idx.append(base); l.idx.append(base + 2); l.idx.append(base + 1)
		l.idx.append(base); l.idx.append(base + 3); l.idx.append(base + 2)

## texture coordinates for corner c of face f: side textures stand upright, tops follow x/z
func _face_uv(f: int, c: Array, r: Rect2) -> Vector2:
	var u := 0.0
	var v := 0.0
	match f:
		0: u = 1.0 - c[2]; v = 1.0 - c[1]
		1: u = c[2]; v = 1.0 - c[1]
		2, 3: u = c[0]; v = c[2]
		4: u = c[0]; v = 1.0 - c[1]
		5: u = 1.0 - c[0]; v = 1.0 - c[1]
	return Vector2(r.position.x + u * r.size.x, r.position.y + v * r.size.y)

func _cross(id: int, x: int, y: int, z: int) -> void:
	var l: Layer = layers[1]
	var s := float(L.sky_at(x + M, y, z + M))
	var b := float(L.blk_at(x + M, y, z + M))
	for k in 4:
		_ao[k] = 3; _sky[k] = s; _blk[k] = b
	var r := _tile_uv(Blocks.crop_tile(center.meta[x + z * CS + y * AREA]) if Blocks.crop[id] == 1 else Blocks.tex[id * 4])
	var tint := _tint(id, 2, x, z) if Blocks.tint[id] != 0 else Color.WHITE
	var wave: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 1.0, 1.0]) if Blocks.wave[id] > 0 else STILL
	# a little random offset so fields of grass don't look like a grid
	var h := hash(stands + Vector3i(x, y, z))
	var ox := (float(h & 255) / 255.0 - 0.5) * 0.25
	var oz := (float((h >> 8) & 255) / 255.0 - 0.5) * 0.25
	var uv := [Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.position.y)]
	var a := 0.15
	var bb := 0.85
	for d in 2:
		var p0 := Vector3(x + a + ox, y, z + (a if d == 0 else bb) + oz)
		var p1 := Vector3(x + bb + ox, y, z + (bb if d == 0 else a) + oz)
		var p := [p0, p1, p1 + Vector3.UP, p0 + Vector3.UP]
		var n := (p1 - p0).cross(Vector3.UP).normalized()
		_quad(l, p, uv, n, tint, wave, false)

## a liquid cell: its surface sits at the level its meta gives, and each top corner is the highest level of
## the (up to) four liquid cells meeting there, so neighbouring cells join into one smooth sloped surface.
## A translucent solid cube next to the liquid (ice) owns the face between them: the liquid draws none there,
## and ice above the liquid is a lid (the liquid fills its cell up to it). Both drawing the face put two
## blended quads in the same plane, and under an ice sheet a second surface 1/9 below the ice; both showed as
## thin bright lines along the edges where water meets ice.
func _liquid(id: int, x: int, y: int, z: int) -> void:
	var l: Layer = layers[2 if Blocks.layer[id] == 2 else 0]
	var r := _tile_uv(Blocks.tex[id * 4])
	var flow := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var covered := _caps(id, at(x, y + 1, z))
	# corner heights for corners (x0z0, x1z0, x1z1, x0z1)
	var ch := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	if not covered:
		for k in 4:
			var ox := 0 if (k == 0 or k == 3) else 1
			var oz := 0 if (k == 0 or k == 1) else 1
			var best := 0.0
			var full := false
			for dz in range(oz - 1, oz + 1):
				for dx in range(ox - 1, ox + 1):
					if at(x + dx, y, z + dz) != id:
						continue
					if _caps(id, at(x + dx, y + 1, z + dz)):
						full = true
					best = maxf(best, Blocks.fluid_height(id, meta_at(x + dx, y, z + dz)))
			ch[k] = 1.0 if full else maxf(best, 0.05)
	for f in 6:
		var nx: int = x + FDX[f]
		var ny: int = y + FDY[f]
		var nz: int = z + FDZ[f]
		var nb := at(nx, ny, nz)
		if nb == id or Blocks.opaque[nb] == 1 or (f == 3 and Blocks.solid[nb] == 1) or _ice_like(nb):
			continue
		_corners(f, nx, ny, nz, false)
		var p := []
		var uv := []
		for k in 4:
			var c: Array = corner(f, k)
			var top := 0.0
			if c[1]:
				var ck := (0 if c[2] == 0 else 3) if c[0] == 0 else (1 if c[2] == 0 else 2)
				top = ch[ck]
			p.append(Vector3(x + c[0], y + top, z + c[2]))
			uv.append(_face_uv(f, c, r))
		var at_v := l.cols.size()
		_quad(l, p, uv, N[f], Color.WHITE, flow, false)
		if l == layers[2]:
			_water_depths(l, at_v, id, x, y, z, f)

## the water's own vertex colours: red how deep it is there (1 = DEEP blocks or more), green how much of the shore the
## corner touches (0 in open water), so the shader can clear the shallows, darken the deep and foam at the edge.
## Blue 0 says water: ice shares the layer and keeps its white
func _water_depths(l: Layer, from: int, id: int, x: int, y: int, z: int, f: int) -> void:
	for k in 4:
		var i := (f * 4 + k) * 3
		var ox := FCF[i]
		var oz := FCF[i + 2]
		var deep := 0
		var dry := 0
		for dz in 2:
			for dx in 2:
				var d := _depth_at(id, x + ox - dx, y, z + oz - dz)
				deep += d
				if d == 0: dry += 1
		l.cols[from + k] = Color(float(deep) / (4.0 * DEEP), dry / 4.0, 0.0, 0.0)

func _depth_at(id: int, x: int, y: int, z: int) -> int:
	if _depths_y != y:
		_depths_y = y
		_depths.resize(18 * 18)
		_depths.fill(-1)
	var c := (x + 1) + (z + 1) * 18
	if _depths[c] < 0:
		var d := 0
		while d < DEEP and at(x, y - d, z) == id:
			d += 1
		_depths[c] = d
	return _depths[c]

## a translucent solid cube (ice): it draws the face it shares with a liquid
static func _ice_like(nb: int) -> bool:
	return Blocks.layer[nb] == 2 and Blocks.model[nb] == Blocks.M_CUBE and Blocks.solid[nb] == 1

## the cell above a liquid cell fills it to the top: more of the same liquid, or ice over it
static func _caps(id: int, above: int) -> bool:
	return above == id or _ice_like(above)

static var IVY_STIR := PackedFloat32Array([0.12, 0.12, 0.12, 0.12])

## ivy on a wall: one sheet of leaves close to it and a second, shifted, a little in front, so it has some depth
func _ivy(id: int, x: int, y: int, z: int) -> void:
	var m := center.meta[x + z * CS + y * AREA] & 3
	var f := Blocks.FACING_FACE[m]
	var up := at(x, y + 1, z) == id
	_corners(f, x, y, z, false)
	for sheet in 2:
		if sheet == 1 and not up: continue                  # (where it is still climbing it lies flat)
		var r := _tile_uv(Blocks.IVY_TILE + (0 if up else 1))
		var out := 0.03 if sheet == 0 else 0.13
		var p := []
		var uv := []
		for k in 4:
			var c: Array = corner(f, k)
			var at_x: float = c[0]
			var at_z: float = c[2]
			match f:
				0: at_x = out
				1: at_x = 1.0 - out
				4: at_z = out
				5: at_z = 1.0 - out
			p.append(Vector3(x + at_x, y + c[1], z + at_z))
			var u := _face_uv(f, c, r)
			if sheet == 1: u.x = 2.0 * r.position.x + r.size.x - u.x      # the second one is the first in a mirror
			uv.append(u)
		_quad(layers[Blocks.layer[id]], p, uv, N[f], _tint(id, f, x, z), IVY_STIR if sheet == 1 else STILL, false)

func _box(id: int, x: int, y: int, z: int) -> void:
	if Blocks.shape[id] == Blocks.S_IVY:
		_ivy(id, x, y, z)
		return
	var portal := Blocks.shape[id] == Blocks.S_PORTAL
	var l: Layer = layers[3 if portal else Blocks.layer[id]]
	var m := center.meta[x + z * CS + y * AREA]
	var torch := Blocks.shape[id] == Blocks.S_TORCH
	# torches are built upright and centred, then tilted below
	var bx := Blocks.box.slice(id * 6, id * 6 + 6) if torch else Blocks.box_of(id, m)
	var x0 := bx[0]; var y0 := bx[1]; var z0 := bx[2]
	var x1 := bx[3]; var y1 := bx[4]; var z1 := bx[5]
	var start := l.verts.size()
	var edge := STILL
	# (what is nearly a whole block, a path, a field or a chest, has no room for snow under the block on top of it)
	if rims and l == layers[0] and L.sky_at(x + M, y if y1 < 1.0 else y + 1, z + M) >= 13 and (y1 < 0.75 or _bare(at(x, y + 1, z))):
		edge = PackedFloat32Array([y1, y1, y1, y1])
	for f in 6:
		var on_edge := (f == 0 and x1 >= 1.0) or (f == 1 and x0 <= 0.0) or (f == 2 and y1 >= 1.0) or (f == 3 and y0 <= 0.0) or (f == 4 and z1 >= 1.0) or (f == 5 and z0 <= 0.0)
		var nx: int = x + FDX[f]
		var ny: int = y + FDY[f]
		var nz: int = z + FDZ[f]
		if on_edge and (Blocks.opaque[at(nx, ny, nz)] == 1 or (portal and at(nx, ny, nz) == id)):
			continue
		if on_edge:
			_corners(f, nx, ny, nz, use_ao)
		else:
			_corners(f, x, y, z, false)
		if torch and f == 3:
			continue   # nobody sees under a torch
		var tile := _face_tile(id, f, x, y, z)
		if Blocks.shape[id] == Blocks.S_DOOR:
			tile = 81 if (m & Blocks.DOOR_TOP) else 80
		var r := _tile_uv(tile)
		var p := []
		var uv := []
		for k in 4:
			var c: Array = corner(f, k)
			var px: float = x1 if c[0] else x0
			var py: float = y1 if c[1] else y0
			var pz: float = z1 if c[2] else z0
			p.append(Vector3(x + px, y + py, z + pz))
			# sample the texture where the box face sits, so small boxes show the matching part of the tile
			uv.append(_face_uv(f, [px, py, pz], r))
		_quad(l, p, uv, N[f], _tint(id, f, x, z), STILL if f == 2 or f == 3 else edge, false)
	# a wall torch (meta 1-4 = 1 + direction toward its wall): the foot rests against the wall and the
	# head leans out from it (as in the web version)
	if torch and m >= 1 and m <= 4:
		var d: Vector2i = Blocks.FACING_DIR[m - 1]
		for i in range(start, l.verts.size()):
			var v := l.verts[i]
			var k := 0.36 - 0.24 * ((v.y - y) / 0.625)
			l.verts[i] = Vector3(v.x + d.x * k, v.y + 0.2, v.z + d.y * k)
