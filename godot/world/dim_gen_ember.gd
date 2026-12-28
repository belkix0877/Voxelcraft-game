class_name EmberGen
extends WorldGen
## The Emberdeep (ported from legacy-web/game/js/03_dims.js EmberGen): a scorched wasteland under a smoky sky —
## ashstone hills and ridges around a sea of lava, basalt-cored spires, cinder shores, lava-floored caves,
## glowing ember ore, rare aetherite deep down, glowcaps on dry ground and charred dead trees.
## Heights are the web version's × Dims.VS (the world is twice as tall here).
##
## The web's own noise and hashes (WebNoise) are used, so the same seed gives the web version's land.
##
## Thread safety: like WorldGen, generate() runs on worker threads and only reads the noise tables and
## constants set up in _init; everything else lives in locals.

const VS := Dims.VS
const LAVA_Y := Dims.LAVA_Y
const LAVA_W := 22.0                  # the web version's lava level (heights below are in web units)
const CH_W := 64.0                    # the web version's world height

var _es := 0                          # the web generator's 32-bit seed
var _e_base: WebNoise
var _e_ridge: WebNoise
var _e_det: WebNoise
var _e_cave_a: WebNoise
var _e_cave_b: WebNoise
var _e_spire: WebNoise
var _e_glow: WebNoise

## no rivers here
func river_way(_wx: float, _wz: float) -> Vector2: return Vector2.ZERO

func _init(p_seed: int) -> void:
	super(p_seed)
	_es = p_seed & 0xFFFFFFFF
	_e_base = _wn(1)
	_e_ridge = _wn(2)
	_e_det = _wn(3)
	_e_cave_a = _wn(4)
	_e_cave_b = _wn(5)
	_e_spire = _wn(6)
	_e_glow = _wn(7)

## the web's noise k for this seed: new Noise((seed * 37 + k * 6151 + 7) | 0)
func _wn(k: int) -> WebNoise:
	return WebNoise.new((_es * 37 + k * 6151 + 7) & 0xFFFFFFFF)

func _h3(x: int, y: int, z: int, salt: int) -> float:
	return WebNoise.hash3(x, y, z, (_es + salt) & 0xFFFFFFFF)

## one column: terrain height | 256 if it is a spire column
func _ecol(x: int, z: int) -> int:
	var fx := float(x)
	var fz := float(z)
	var base := _e_base.fbm2(fx / 260.0, fz / 260.0, 4)
	var ridge := clampf(1.0 - absf(_e_ridge.fbm2(fx / 120.0, fz / 120.0, 3)) * 1.8, 0.0, 1.0)
	var hw := LAVA_W - 3.0 + base * 22.0 + ridge * ridge * 16.0 * smoothstep(-0.2, 0.3, base) + _e_det.fbm2(fx / 30.0, fz / 30.0, 2) * 3.0
	# spires of basalt-cored ashstone poke up here and there
	# (their extra height is in blocks, not scaled with the terrain: × 1.6 made a forest of 40-block pillars)
	var sp := _e_spire.n2(fx / 9.0, fz / 9.0)
	var extra := 0.0
	if sp > 0.72 and base > -0.35:
		extra = (sp - 0.72) * 90.0
	var h := clampi(roundi(clampf(hw, 3.0, CH_W - 4.0) * VS + extra), 3, CH - 4)
	return h | (256 if sp > 0.72 else 0)

func surface_height(wx: int, wz: int) -> int:
	return _ecol(wx, wz) & 255

func biome_at(_wx: int, _wz: int) -> int:
	return Dims.BIOME_EMBER

func generate(chunk: Chunk) -> void:
	var x0 := chunk.cx * CS
	var z0 := chunk.cz * CS
	var b := PackedByteArray()
	b.resize(CS * CS * CH)
	var meta := PackedByteArray()
	meta.resize(CS * CS * CH)
	var biomes := PackedByteArray()
	biomes.resize(AREA)
	biomes.fill(Dims.BIOME_EMBER)
	var tints := PackedByteArray()
	tints.resize(AREA * 3)
	for i in AREA:
		tints[i * 3] = 219; tints[i * 3 + 1] = 184; tints[i * 3 + 2] = 128   # 0.86, 0.72, 0.5
	var cols := PackedInt32Array()
	cols.resize(AREA)
	for lz in CS:
		for lx in CS:
			cols[lx + lz * CS] = _ecol(x0 + lx, z0 + lz)
	var cave_lava_y := roundi(10.0 * VS)
	var aether_y := roundi(18.0 * VS)
	var cave_y := 14.0 * VS
	for lz in CS:
		for lx in CS:
			var ci := lx + lz * CS
			var x := x0 + lx
			var z := z0 + lz
			var col := cols[ci]
			var h := col & 255
			var spire := col >= 256
			var top := maxi(h, LAVA_Y)
			var shore := h <= LAVA_Y + 1
			var cinder_top := h > LAVA_Y + 1 and _h3(x, 5, z, 2) < 0.12
			for y in top + 1:
				var id := LAVA                # below the lava sea level
				if y == 0 or (y <= 2 and _h3(x, y, z, 1) < 0.5):
					id = BEDROCK
				elif y <= h:
					var depth := h - y
					if spire and depth > 1:
						id = Dims.BASALT
					elif depth < 3 and shore:
						id = Dims.CINDER
					else:
						id = Dims.ASHSTONE
					if depth == 0 and cinder_top:
						id = Dims.CINDER
					# caves don't cut spires above the lava, so no spire top is left floating
					if y > 3 and depth > 2 and not (spire and y > LAVA_Y):
						# a² + c² < 0.014 needs |a| < 0.1184: the second noise is only sampled when it can matter
						var a := _e_cave_a.n3(x / 26.0, y / cave_y, z / 26.0)
						var cave := false
						if absf(a) < 0.1184:
							var c := _e_cave_b.n3(x / 26.0, y / cave_y, z / 26.0)
							cave = a * a + c * c < 0.014
						if cave:
							id = LAVA if y <= cave_lava_y else AIR
						elif id == Dims.ASHSTONE and _h3(x >> 1, y >> 1, z >> 1, 3) < 0.03 and _h3(x, y, z, 4) < 0.6:
							id = Dims.EMBER_ORE
						elif id == Dims.ASHSTONE and y < aether_y and _h3(x >> 1, y >> 1, z >> 1, 8) < 0.0035 and _h3(x, y, z, 9) < 0.5:
							id = Dims.AETHER_ORE     # deep and rare
				b[ci + y * AREA] = id
			# glowcaps on dry ground
			if h > LAVA_Y and h + 1 < CH:
				var under := b[ci + h * AREA]
				if (under == Dims.ASHSTONE or under == Dims.CINDER) and _h3(x, 9, z, 5) < 0.035 * (1.0 + _e_glow.n2(x / 20.0, z / 20.0)):
					b[ci + (h + 1) * AREA] = Dims.GLOWCAP
	# charred trees now and then (also those rooted just outside, so branches cross chunk borders)
	for lz in range(-2, CS + 2):
		for lx in range(-2, CS + 2):
			var x := x0 + lx
			var z := z0 + lz
			if _h3(x, 9, z, 5) <= 0.994:
				continue
			var h := (cols[lx + lz * CS] if lx >= 0 and lx < CS and lz >= 0 and lz < CS else _ecol(x, z)) & 255
			if h > LAVA_Y and h < CH - 10:
				_char_tree(b, meta, x0, z0, x, h, z)
	chunk.blocks = b
	chunk.meta = meta
	chunk.biome = biomes
	chunk.tints = tints

## a dead, blackened tree with crooked branches (only the part inside this chunk is written)
func _char_tree(b: PackedByteArray, meta: PackedByteArray, x0: int, z0: int, x: int, h: int, z: int) -> void:
	var rng := WebNoise.Mulberry.new(int(_h3(x, 3, z, 6) * 4294967296.0))
	var th := 4 + floori(rng.next() * 4.0)
	for y in range(h + 1, h + th + 1):
		_put(b, meta, x0, z0, x, y, z, Dims.CHARWOOD, 0)
	for i in 2:
		var dx := 1 if rng.next() < 0.5 else -1
		var dz := 1 if rng.next() < 0.5 else 0
		var y := h + 2 + floori(rng.next() * (th - 2))
		var axis := 1 if dz == 0 else 0
		_put(b, meta, x0, z0, x + dx, y, z + dz, Dims.CHARWOOD, axis)
		_put(b, meta, x0, z0, x + dx * 2, y + 1, z + dz * 2, Dims.CHARWOOD, axis)

func _put(b: PackedByteArray, meta: PackedByteArray, x0: int, z0: int, wx: int, wy: int, wz: int, id: int, m: int) -> void:
	var lx := wx - x0
	var lz := wz - z0
	if lx < 0 or lx >= CS or lz < 0 or lz >= CS or wy < 0 or wy >= CH:
		return
	var i := lx + lz * CS + wy * AREA
	b[i] = id
	meta[i] = m

## nearest dry, flat ground to the origin that isn't a spire
func find_spawn() -> Vector3:
	var r := 0
	while r < 600:
		var a := 0.0
		while a < 6.28:
			var x := roundi(cos(a) * r)
			var z := roundi(sin(a) * r)
			var c := _ecol(x, z)
			var h := c & 255
			if h > LAVA_Y + 1 and c < 256:
				return Vector3(x + 0.5, h + 1, z + 0.5)
			a += 0.5
		r += 4
	return Vector3(0.5, LAVA_Y + 2, 0.5)
