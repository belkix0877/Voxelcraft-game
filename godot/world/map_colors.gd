class_name MapColors
## Map colours (stage 4b). Each block's colour is the average of its top face in the texture atlas, worked
## out once at startup (build()), so the map always matches the art. A map tile is a chunk seen from above:
## 16 × 16 pixels (RGBA8), one per column, made by tile() — a pure function of a chunk's data, safe on a
## worker thread:
##   - the first block from the top that isn't air or a small see-through thing (plants, torches, ladders);
##     tinted blocks (grass tops, oak leaves) take the column's biome tint
##   - water shows the bottom through it when shallow and darkens with depth; lava glows, darker in its depths
##   - height shading: a column higher than its north and west neighbours is lit, a lower one shaded, so hills,
##     cliffs and tree crowns read; high ground is a touch lighter overall
##   - columns with nothing in them (the Skyreach's void) are fully transparent

const ATLAS_PATH := Blocks.ATLAS
const COLS := 16          # atlas tiles per row
const CELL := Blocks.ATLAS_CELL
const GUT := Blocks.ATLAS_GUTTER
const ART := Blocks.ATLAS_TILE

const K_SKIP := 0
const K_SOLID := 1
const K_WATER := 2
const K_LAVA := 3

const WATER_DEEP := Color(0.11, 0.24, 0.5)
const WATER_TOP := Color(0.22, 0.45, 0.82)
const LAVA_HOT := Color(1.0, 0.62, 0.16)
const LAVA_DEEP := Color(0.78, 0.26, 0.06)

static var colors := PackedColorArray()     # block id -> map colour (top face)
static var kind := PackedByteArray()        # block id -> K_*
static var tinted := PackedByteArray()      # block id -> 1 when the column tint applies
static var ready := false

## works out every block's colour from the atlas (call once on the main thread before any tile())
static func build() -> void:
	if ready:
		return
	var n := Blocks.count
	colors.resize(n)
	kind.resize(n)
	tinted.resize(n)
	var img: Image = null
	var tex := load(ATLAS_PATH) as Texture2D
	if tex != null:
		img = tex.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
	for id in n:
		kind[id] = classify(id)
		tinted[id] = 1 if Blocks.tint[id] != 0 else 0
		colors[id] = average_tile(img, Blocks.tex[id * 4]) if img != null else Color(0.5, 0.5, 0.5)
	ready = true

## what a block looks like from above on the map
static func classify(id: int) -> int:
	if id == Blocks.AIR or Blocks.model[id] == Blocks.M_CROSS or Blocks.model[id] == Blocks.M_NONE:
		return K_SKIP
	if Blocks.shape[id] == Blocks.S_TORCH or Blocks.shape[id] == Blocks.S_LADDER or Blocks.shape[id] == Blocks.S_IVY:
		return K_SKIP
	if id == Blocks.WATER:
		return K_WATER
	if id == Blocks.LAVA:
		return K_LAVA
	return K_SOLID

## the average colour of an atlas tile's opaque pixels (one in sixteen is plenty), a little livelier
static func average_tile(img: Image, tile: int) -> Color:
	var data := img.get_data()
	var w := img.get_width()
	var x0 := (tile % COLS) * CELL + GUT
	var y0 := (tile / COLS) * CELL + GUT
	var r := 0.0
	var g := 0.0
	var b := 0.0
	var cnt := 0
	for y in range(0, ART, 4):
		var row := ((y0 + y) * w + x0) * 4
		for x in range(0, ART, 4):
			var i := row + x * 4
			if data[i + 3] > 128:
				r += data[i]; g += data[i + 1]; b += data[i + 2]
				cnt += 1
	if cnt == 0:
		return Color(0.5, 0.5, 0.5)
	var c := Color(r / cnt / 255.0, g / cnt / 255.0, b / cnt / 255.0)
	# a map reads better a little more saturated than the textures' averages
	var gray := c.get_luminance()
	return Color(gray + (c.r - gray) * 1.18, gray + (c.g - gray) * 1.18, gray + (c.b - gray) * 1.18).clamp()

## the surface of one column: [height, id, depth of liquid (0 if none), id under the liquid]; height -1 = empty
static func surface(blocks: PackedByteArray, c: int, top: int) -> PackedInt32Array:
	var y := mini(top, Blocks.CH - 1)
	while y >= 0:
		var id := blocks[c + y * Blocks.AREA]
		var k := kind[id]
		if k == K_SKIP:
			y -= 1
			continue
		if k == K_WATER or k == K_LAVA:
			var h := y
			var d := 0
			while y >= 0 and blocks[c + y * Blocks.AREA] == id and d < 24:
				d += 1
				y -= 1
			var under := blocks[c + y * Blocks.AREA] if y >= 0 else Blocks.AIR
			return PackedInt32Array([h, id, d, under])
		return PackedInt32Array([y, id, 0, 0])
	return PackedInt32Array([-1, 0, 0, 0])

## just the height of a column's surface (for the neighbours' edge rows)
static func surface_height(blocks: PackedByteArray, c: int, top: int) -> int:
	var y := mini(top, Blocks.CH - 1)
	while y >= 0:
		if kind[blocks[c + y * Blocks.AREA]] != K_SKIP:
			return y
		y -= 1
	return -1

## A chunk's map tile. `d` holds snapshots of the chunk's data: blocks, tints, top, and for shading the
## north (z-1) and west (x-1) neighbours' blocks/top (null when not loaded). Returns RGBA8 bytes (16×16×4).
static func tile(d: Dictionary) -> PackedByteArray:
	var blocks: PackedByteArray = d.blocks
	var tints: PackedByteArray = d.tints
	var top: int = d.top
	var out := PackedByteArray()
	out.resize(Blocks.AREA * 4)
	var hs := PackedInt32Array()
	hs.resize(Blocks.AREA)
	var surf: Array[PackedInt32Array] = []
	for c in Blocks.AREA:
		var s := surface(blocks, c, top)
		surf.append(s)
		hs[c] = s[0]
	# the neighbours' edge rows, for shading along the chunk's north and west edges
	var north := PackedInt32Array()
	north.resize(16)
	var west := PackedInt32Array()
	west.resize(16)
	for i in 16:
		north[i] = surface_height(d.n_blocks, i + 15 * 16, int(d.n_top)) if d.get("n_blocks") != null else -2
		west[i] = surface_height(d.w_blocks, 15 + i * 16, int(d.w_top)) if d.get("w_blocks") != null else -2
	for z in 16:
		for x in 16:
			var c := x + z * 16
			var s := surf[c]
			var h := s[0]
			var o := c * 4
			if h < 0:
				out[o] = 0; out[o + 1] = 0; out[o + 2] = 0; out[o + 3] = 0
				continue
			var id := s[1]
			var col: Color = colors[id]
			if tinted[id] == 1:
				var ti := c * 3
				col = Color(col.r * tints[ti] / 255.0, col.g * tints[ti + 1] / 255.0, col.b * tints[ti + 2] / 255.0)
			var k := kind[id]
			if k == K_WATER:
				var dep := s[2]
				var under: Color = colors[s[3]] if s[3] != Blocks.AIR and kind[s[3]] != K_SKIP else WATER_DEEP
				var water := WATER_TOP.lerp(WATER_DEEP, clampf((dep - 1) / 10.0, 0.0, 1.0))
				col = under.lerp(water, clampf(0.55 + dep * 0.09, 0.55, 1.0))
			elif k == K_LAVA:
				col = LAVA_HOT.lerp(LAVA_DEEP, clampf((s[2] - 1) / 8.0, 0.0, 0.6))
				# a faint ripple so a lava sea isn't flat paint
				col = col.lightened(0.06 * float((x * 7 + z * 13) % 3 == 0))
			else:
				var hn := hs[c - 16] if z > 0 else north[x]
				var hw := hs[c - 1] if x > 0 else west[z]
				var dh := 0.0
				if hn >= 0: dh += h - hn
				if hw >= 0: dh += h - hw
				var shade := clampf(dh * 0.075, -0.3, 0.22)
				col = col.lightened(shade) if shade > 0.0 else col.darkened(-shade)
				# high ground a touch lighter, low ground a touch deeper
				var alt := clampf((h - Blocks.SEA) / 70.0, -0.4, 1.0)
				col = col.lightened(alt * 0.08) if alt > 0.0 else col.darkened(-alt * 0.12)
			out[o] = int(clampf(col.r, 0.0, 1.0) * 255.0)
			out[o + 1] = int(clampf(col.g, 0.0, 1.0) * 255.0)
			out[o + 2] = int(clampf(col.b, 0.0, 1.0) * 255.0)
			out[o + 3] = 255
	return out

## the snapshot tile() needs, taken on the main thread (packed arrays are copy-on-write, so the worker reads
## a stable copy even if the chunk changes meanwhile)
static func snapshot(c: Chunk, north: Chunk, west: Chunk) -> Dictionary:
	# (a chart, not a photograph: it keeps its summer colours, and lakes are lakes)
	var d := {"blocks": Frost.thawed(c)[0], "tints": c.tints, "top": c.top, "n_blocks": null, "n_top": 0, "w_blocks": null, "w_top": 0}
	if north != null and north.stage == Chunk.Stage.READY:
		d.n_blocks = north.blocks
		d.n_top = north.top
	if west != null and west.stage == Chunk.Stage.READY:
		d.w_blocks = west.blocks
		d.w_top = west.top
	return d
