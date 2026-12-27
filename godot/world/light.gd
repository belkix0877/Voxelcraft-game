class_name VoxelLight
## Sky and block light for one chunk, computed over the chunk plus a 15-block margin (light travels at
## most 15 blocks) from the 3×3 chunks around it.
##
## Sparse: a cell above its column's height map (highest opaque block) is open sky, light 15, and isn't
## stored. Only cells under overhangs, in caves and around light sources are flood-filled, so a chunk of
## open terrain costs almost nothing.
##
## Result: a PackedByteArray over the region, (sky << 4) | block per cell; read it with sky_at / blk_at.

const M := 15                          # margin
const W := Blocks.CS + 2 * M           # region width (46)
const WA := W * W
static var DX := PackedInt32Array([1, -1, 0, 0, 0, 0])
static var DY := PackedInt32Array([0, 0, 1, -1, 0, 0])
static var DZ := PackedInt32Array([0, 0, 0, 0, 1, -1])

var light := PackedByteArray()
var heights := PackedInt32Array()      # region height map: highest opaque y per column (-1 none)
var _chunks: Array = []                # 9 chunks, index (dz+1)*3 + (dx+1); null = not loaded
## The 9 chunks' blocks end to end (a missing chunk reads as stone), and where each region column
## starts in it. The floods read blocks from here: reading another object's property or a class's
## static table copies it, and copies made by every worker at once fight over one counter.
var _all := PackedByteArray()
var _colbase := PackedInt32Array()
static var _cx := PackedInt32Array()   # region x -> chunk offset index (0..2)
static var _lx := PackedInt32Array()   # region x -> local x in that chunk

static func _tables() -> void:
	if _cx.size() == W:
		return
	_cx.resize(W); _lx.resize(W)
	for r in W:
		var x := r - M
		var c := 0 if x < 0 else (2 if x >= Blocks.CS else 1)
		_cx[r] = c
		_lx[r] = x - (c - 1) * Blocks.CS

## block id at region coordinates (rx, y, rz); outside loaded chunks counts as stone (dark, not leaking light)
func block_at(rx: int, y: int, rz: int) -> int:
	if y < 0: return Blocks.BEDROCK
	if y >= Blocks.CH: return Blocks.AIR
	var c: Chunk = _chunks[_cx[rz] * 3 + _cx[rx]]
	if c == null: return Blocks.STONE
	return c.blocks[_lx[rx] + _lx[rz] * Blocks.CS + y * Blocks.AREA]

func sky_at(rx: int, y: int, rz: int) -> int:
	if y >= Blocks.CH: return 15
	if y < 0: return 0
	if y > heights[rx + rz * W]: return 15
	return light[rx + rz * W + y * WA] >> 4

func blk_at(rx: int, y: int, rz: int) -> int:
	if y < 0 or y >= Blocks.CH: return 0
	return light[rx + rz * W + y * WA] & 15

## chunks: 9 Chunk (or null); each loaded chunk must have height_map() data via chunk.heights
func compute(chunks: Array) -> void:
	_tables()
	_chunks = chunks
	light.resize(WA * Blocks.CH)
	light.fill(0)
	heights.resize(WA)
	var cx := _cx
	var lx_ := _lx
	_all = PackedByteArray()
	var stone := PackedByteArray()
	for ci in 9:
		var c: Chunk = chunks[ci]
		if c != null:
			_all.append_array(c.blocks)
		else:
			if stone.is_empty():
				stone.resize(Blocks.VOL)
				stone.fill(Blocks.STONE)
			_all.append_array(stone)
	_colbase.resize(WA)
	for rz in W:
		for rx in W:
			var ci := cx[rz] * 3 + cx[rx]
			var lc := lx_[rx] + lx_[rz] * Blocks.CS
			var c: Chunk = chunks[ci]
			heights[rx + rz * W] = c.heights[lc] if c != null else Blocks.CH
			_colbase[rx + rz * W] = ci * Blocks.VOL + lc
	var all := _all
	var colbase := _colbase
	var opaque := Blocks.opaque
	var dx := DX
	var dz := DZ
	var q := PackedInt32Array()
	# sky: cells below their own height but beside a taller-open neighbour column see the sky sideways
	for rz in range(1, W - 1):
		for rx in range(1, W - 1):
			var h := heights[rx + rz * W]
			var lo := h
			for k in 4:
				var nh := heights[(rx + dx[k if k < 2 else k + 2]) + (rz + dz[k if k < 2 else k + 2]) * W]
				if nh < lo: lo = nh
			var base := colbase[rx + rz * W]
			for y in range(lo + 1, h + 1):
				# same as block_at: y >= CH is air (y never goes below 0 here: lo >= -1)
				var id: int = Blocks.AIR if y >= Blocks.CH else all[base + y * Blocks.AREA]
				if opaque[id] == 0:
					var i := rx + rz * W + y * WA
					light[i] = (14 << 4) | (light[i] & 15)
					q.append(i)
	_flood(q, true)
	# block light from emitters in the region
	q = PackedInt32Array()
	var emit := Blocks.emit
	for ci in 9:
		var c: Chunk = chunks[ci]
		if c == null: continue
		var ox := (ci % 3) * Blocks.CS - Blocks.CS + M
		var oz := (ci / 3) * Blocks.CS - Blocks.CS + M
		for e in c.emitters:
			var lx := e & 15
			var lz := (e >> 4) & 15
			var y := e >> 8
			var rx := ox + lx
			var rz := oz + lz
			if rx < 0 or rz < 0 or rx >= W or rz >= W: continue
			var id := all[ci * Blocks.VOL + e]
			var lv := Blocks.light_of(id, c.meta[e]) if id == Blocks.SKYGLASS else emit[id]
			var i := rx + rz * W + y * WA
			if lv > (light[i] & 15):
				light[i] = (light[i] & 0xF0) | lv
				q.append(i)
	_flood(q, false)

func _flood(q: PackedInt32Array, sky: bool) -> void:
	# shared tables and the region's blocks in locals: read per neighbour, so no copies in the loop
	var dx := DX
	var dy := DY
	var dz := DZ
	var opaque := Blocks.opaque
	var atten := Blocks.atten
	var all := _all
	var colbase := _colbase
	var head := 0
	while head < q.size():
		var i := q[head]; head += 1
		var y := i / WA
		var rem := i - y * WA
		var rz := rem / W
		var rx := rem - rz * W
		var lv := (light[i] >> 4) if sky else (light[i] & 15)
		if lv <= 1: continue
		for d in 6:
			var nx: int = rx + dx[d]
			var ny: int = y + dy[d]
			var nz: int = rz + dz[d]
			if nx < 0 or nz < 0 or nx >= W or nz >= W or ny < 0 or ny >= Blocks.CH: continue
			if sky and ny > heights[nx + nz * W]: continue   # already open sky
			var id := all[colbase[nx + nz * W] + ny * Blocks.AREA]   # = block_at(nx, ny, nz); ny is in 0..CH-1
			if opaque[id] == 1: continue
			var nl := lv - 1 - atten[id]
			var ni := nx + nz * W + ny * WA
			var cur := (light[ni] >> 4) if sky else (light[ni] & 15)
			if nl > cur:
				light[ni] = ((nl << 4) | (light[ni] & 15)) if sky else ((light[ni] & 0xF0) | nl)
				q.append(ni)
