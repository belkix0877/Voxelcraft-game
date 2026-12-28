class_name SkyGen
extends WorldGen
## The Skyreach (ported from legacy-web/game/js/03_dims.js SkyGen): floating islands of pale voidstone drifting in a
## starlit void — skymoss tops, a big home island around the origin, aetherite deep inside the islands,
## skybloom trees with round violet crowns, glowcaps, sky crystals on top and hanging underneath.
## Heights are the web version's × Dims.VS.
##
## The web's own noise and hashes (WebNoise) are used, so the same seed gives the web version's islands.
##
## Thread safety: as WorldGen — generate() only reads the noise tables set up in _init.

const VS := Dims.VS
const GX := 5                         # density grid (web units): every 4 blocks across the chunk
const GY := 17                        # and every 4 web blocks up to web y 64
const Y_TOP := 93                     # web 58
const Y_BOTTOM := 13                  # web 8

var _ss := 0                          # the web generator's 32-bit seed
var _i_isle: WebNoise
var _i_isle2: WebNoise

## no rivers here
func river_way(_wx: float, _wz: float) -> Vector2: return Vector2.ZERO

func _init(p_seed: int) -> void:
	super(p_seed)
	_ss = p_seed & 0xFFFFFFFF
	_i_isle = WebNoise.new((_ss * 41 + 1 * 4999 + 11) & 0xFFFFFFFF)
	_i_isle2 = WebNoise.new((_ss * 41 + 2 * 4999 + 11) & 0xFFFFFFFF)

func _h3(x: int, y: int, z: int, salt: int) -> float:
	return WebNoise.hash3(x, y, z, (_ss + salt) & 0xFFFFFFFF)

## density > 0 is solid: blobby noise in a band, plus a big home island around the origin (web units)
func density_w(x: float, yw: float, z: float) -> float:
	var band := 1.0 - pow((yw - 34.0) / 20.0, 2.0)
	if band <= 0.0:
		return -1.0
	var d := _i_isle.n3(x / 46.0, yw / 22.0, z / 46.0) * 0.8 + _i_isle2.n3(x / 18.0, yw / 12.0, z / 18.0) * 0.25 - 0.38 + band * 0.32
	# flat tops, tapering undersides
	d -= maxf(0.0, yw - 40.0) * 0.06
	var home := 1.0 - sqrt(x * x + z * z) / 44.0
	if home > 0.0 and yw <= 40.0 and yw > 40.0 - home * 22.0:
		d = maxf(d, home * 0.9 - (40.0 - yw) * 0.02)
	return d

## highest solid y of a column by the density function (-1 over the void)
func _column_top(x: int, z: int) -> int:
	for y in range(Y_TOP, Y_BOTTOM, -1):
		if density_w(float(x), y / VS, float(z)) > 0.0:
			return y
	return -1

func surface_height(wx: int, wz: int) -> int:
	return _column_top(wx, wz)

func biome_at(_wx: int, _wz: int) -> int:
	return Dims.BIOME_SKY

func generate(chunk: Chunk) -> void:
	var x0 := chunk.cx * CS
	var z0 := chunk.cz * CS
	var b := PackedByteArray()
	b.resize(CS * CS * CH)
	var meta := PackedByteArray()
	meta.resize(CS * CS * CH)
	var biomes := PackedByteArray()
	biomes.resize(AREA)
	biomes.fill(Dims.BIOME_SKY)
	var tints := PackedByteArray()
	tints.resize(AREA * 3)
	for i in AREA:
		tints[i * 3] = 204; tints[i * 3 + 1] = 178; tints[i * 3 + 2] = 255   # 0.8, 0.7, 1
	# density on a coarse grid (in web heights), interpolated: islands are big and smooth
	var D := PackedFloat32Array()
	D.resize(GX * GX * GY)
	for gy in GY:
		for gz in GX:
			for gx in GX:
				D[gx + gz * GX + gy * GX * GX] = density_w(float(x0 + gx * 4), float(gy * 4), float(z0 + gz * 4))
	for lz in CS:
		for lx in CS:
			var ix := mini(3, lx >> 2)
			var iz := mini(3, lz >> 2)
			var tx := (lx - ix * 4) / 4.0
			var tz := (lz - iz * 4) / 4.0
			var above := false
			var depth := 0
			for y in range(Y_TOP, Y_BOTTOM - 1, -1):
				var fy := y / VS / 4.0
				var iy := mini(GY - 2, floori(fy))
				var ty := fy - iy
				var o := ix + iz * GX + iy * GX * GX
				var l0 := lerpf(lerpf(D[o], D[o + 1], tx), lerpf(D[o + GX], D[o + GX + 1], tx), tz)
				var o1 := o + GX * GX
				var l1 := lerpf(lerpf(D[o1], D[o1 + 1], tx), lerpf(D[o1 + GX], D[o1 + GX + 1], tx), tz)
				if lerpf(l0, l1, ty) <= 0.0:
					above = true
					depth = 0
					continue
				var i := lx + lz * CS + y * AREA
				b[i] = Dims.SKYMOSS if above else Dims.VOIDSTONE
				# aetherite hides deep inside the islands
				if depth >= 4 and _h3((x0 + lx) >> 1, y >> 1, (z0 + lz) >> 1, 31) < 0.005 and _h3(x0 + lx, y, z0 + lz, 32) < 0.5:
					b[i] = Dims.AETHER_ORE
				above = false
				depth += 1
	# crystals, skybloom trees and glowcaps
	for lz in CS:
		for lx in CS:
			var x := x0 + lx
			var z := z0 + lz
			for y in range(Y_BOTTOM + 1, Y_TOP):
				var i := lx + lz * CS + y * AREA
				var id := b[i]
				if id == Dims.SKYMOSS and b[i + AREA] == AIR:
					var r := _h3(x, y, z, 21)
					if r < 0.012 and lx > 1 and lx < 14 and lz > 1 and lz < 14:
						_bloom_tree(b, lx, y, lz)
					elif r < 0.03:
						b[i + AREA] = Dims.GLOWCAP
					elif r > 0.993:
						b[i + AREA] = Dims.CRYSTAL
						if _h3(x, y, z, 22) < 0.5 and y + 2 < CH:
							b[i + 2 * AREA] = Dims.CRYSTAL
				elif id == Dims.VOIDSTONE and y > Y_BOTTOM + 1 and b[i - AREA] == AIR and _h3(x, y, z, 23) < 0.02:
					# crystals hanging underneath
					for k in range(1, 2 + int(_h3(x, y, z, 24) * 3.0)):
						if y - k > 0 and b[i - k * AREA] == AIR:
							b[i - k * AREA] = Dims.CRYSTAL
	chunk.blocks = b
	chunk.meta = meta
	chunk.biome = biomes
	chunk.tints = tints

## a pale tree with a round violet crown (kept inside its chunk)
func _bloom_tree(b: PackedByteArray, lx: int, y: int, lz: int) -> void:
	var th := 4 + int(_h3(lx, y, lz, 25) * 3.0)
	var top := y + th
	if top + 3 >= CH:
		return
	for dy in range(-2, 3):
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if dx * dx + dy * dy * 1.4 + dz * dz > 5.2:
					continue
				var i := lx + dx + (lz + dz) * CS + (top + dy) * AREA
				if b[i] == AIR:
					b[i] = Dims.BLOOM_LEAVES
	for k in range(1, th + 1):
		b[lx + lz * CS + (y + k) * AREA] = BIRCH_LOG

## the middle of the home island: the top of the nearest column whose ground is skymoss or voidstone with
## room above (checked against the real generated blocks, so it never lands on a tree or over the void)
func find_spawn() -> Vector3:
	var ch := Chunk.new(0, 0)
	generate(ch)
	for r in 8:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r or dx < 0 or dz < 0:
					continue
				for y in range(Y_TOP, Y_BOTTOM - 1, -1):
					var id := ch.get_block(dx, y, dz)
					if id == AIR:
						continue
					if (id == Dims.SKYMOSS or id == Dims.VOIDSTONE) and ch.get_block(dx, y + 1, dz) == AIR and ch.get_block(dx, y + 2, dz) == AIR:
						return Vector3(dx + 0.5, y + 1, dz + 0.5)
					break
	return Vector3(0.5, roundi(40.0 * VS), 0.5)
