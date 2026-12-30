class_name WebNoise
extends RefCounted
## The web version's noise and hashing (legacy-web/game/js/01_util.js), ported bit for bit so the Emberdeep and the
## Skyreach keep the web shapes for the same seed: simplex noise (n2, n3, fbm2) with a permutation shuffled
## by mulberry32, the integer hash hash3, and mulberry32 itself. JavaScript's 32-bit integer maths
## (Math.imul, >>>, | 0) is done on unsigned 32-bit values held in GDScript ints.
## Not ours, and named in CREDITS.txt: n2 and n3 follow Stefan Gustavson's simplex noise, which he gave to the public
## domain; mulberry32 goes round as Tommy Ettinger's, public domain too (not confirmed). They stay as they are, because
## every Emberdeep and Skyreach is shaped by them. Nothing new is to be built on them.
##
## Thread safety: after _init the tables are only read, so many worker threads may sample one instance.

const M32 := 0xFFFFFFFF
const F2 := 0.36602540378443864676      # 0.5 * (sqrt(3) - 1)
const G2 := 0.21132486540518711775      # (3 - sqrt(3)) / 6
const F3 := 1.0 / 3.0
const G3 := 1.0 / 6.0
## GRAD3 as x, y, z triples
const GRAD := [1, 1, 0, -1, 1, 0, 1, -1, 0, -1, -1, 0, 1, 0, 1, -1, 0, 1, 1, 0, -1, -1, 0, -1, 0, 1, 1, 0, -1, 1, 0, 1, -1, 0, -1, -1]

var perm := PackedInt32Array()
var p12 := PackedInt32Array()
var gx := PackedFloat32Array()
var gy := PackedFloat32Array()
var gz := PackedFloat32Array()

func _init(seed_value: int) -> void:
	var r := Mulberry.new(seed_value)
	var p := PackedInt32Array()
	p.resize(256)
	for i in 256:
		p[i] = i
	for i in range(255, 0, -1):
		var j := floori(r.next() * (i + 1))
		var t := p[i]
		p[i] = p[j]
		p[j] = t
	perm.resize(512)
	p12.resize(512)
	for i in 512:
		perm[i] = p[i & 255]
		p12[i] = perm[i] % 12
	gx.resize(12); gy.resize(12); gz.resize(12)
	for g in 12:
		gx[g] = GRAD[g * 3]; gy[g] = GRAD[g * 3 + 1]; gz[g] = GRAD[g * 3 + 2]

## low 32 bits of a × b (JavaScript's Math.imul, unsigned)
static func imul(a: int, b: int) -> int:
	a &= M32
	b &= M32
	var lo := (a & 0xFFFF) * b
	var hi := (((a >> 16) * b) & 0xFFFF) << 16
	return (lo + hi) & M32

## deterministic 0..1 hash of integer coordinates (01_util.js hash3)
## (imul written out: this runs for most blocks of a chunk)
static func hash3(x: int, y: int, z: int, s: int) -> float:
	x &= M32
	y &= M32
	z &= M32
	var h := s + (x & 0xFFFF) * 0x27d4eb2d + ((((x >> 16) * 0x27d4eb2d) & 0xFFFF) << 16) \
		+ (y & 0xFFFF) * 0x165667b1 + ((((y >> 16) * 0x165667b1) & 0xFFFF) << 16) \
		+ (z & 0xFFFF) * 0x1b873593 + ((((z >> 16) * 0x1b873593) & 0xFFFF) << 16)
	h &= M32
	h ^= h >> 15
	h = ((h & 0xFFFF) * 0x85ebca6b + ((((h >> 16) * 0x85ebca6b) & 0xFFFF) << 16)) & M32
	h ^= h >> 13
	h = ((h & 0xFFFF) * 0xc2b2ae35 + ((((h >> 16) * 0xc2b2ae35) & 0xFFFF) << 16)) & M32
	h ^= h >> 16
	return float(h) / 4294967296.0

func n2(xin: float, yin: float) -> float:
	var s := (xin + yin) * F2
	var i := floori(xin + s)
	var j := floori(yin + s)
	var t := (i + j) * G2
	var x0 := xin - (i - t)
	var y0 := yin - (j - t)
	var i1 := 1 if x0 > y0 else 0
	var j1 := 1 - i1
	var x1 := x0 - i1 + G2
	var y1 := y0 - j1 + G2
	var x2 := x0 - 1.0 + 2.0 * G2
	var y2 := y0 - 1.0 + 2.0 * G2
	var ii := i & 255
	var jj := j & 255
	var n := 0.0
	var tt := 0.5 - x0 * x0 - y0 * y0
	if tt > 0.0:
		var g := p12[ii + perm[jj]]
		tt *= tt
		n += tt * tt * (gx[g] * x0 + gy[g] * y0)
	tt = 0.5 - x1 * x1 - y1 * y1
	if tt > 0.0:
		var g := p12[ii + i1 + perm[jj + j1]]
		tt *= tt
		n += tt * tt * (gx[g] * x1 + gy[g] * y1)
	tt = 0.5 - x2 * x2 - y2 * y2
	if tt > 0.0:
		var g := p12[ii + 1 + perm[jj + 1]]
		tt *= tt
		n += tt * tt * (gx[g] * x2 + gy[g] * y2)
	return 70.0 * n

func n3(xin: float, yin: float, zin: float) -> float:
	var s := (xin + yin + zin) * F3
	var i := floori(xin + s)
	var j := floori(yin + s)
	var k := floori(zin + s)
	var t := (i + j + k) * G3
	var x0 := xin - (i - t)
	var y0 := yin - (j - t)
	var z0 := zin - (k - t)
	var i1 := 0; var j1 := 0; var k1 := 0; var i2 := 0; var j2 := 0; var k2 := 0
	if x0 >= y0:
		if y0 >= z0:
			i1 = 1; i2 = 1; j2 = 1
		elif x0 >= z0:
			i1 = 1; i2 = 1; k2 = 1
		else:
			k1 = 1; i2 = 1; k2 = 1
	else:
		if y0 < z0:
			k1 = 1; j2 = 1; k2 = 1
		elif x0 < z0:
			j1 = 1; j2 = 1; k2 = 1
		else:
			j1 = 1; i2 = 1; j2 = 1
	var x1 := x0 - i1 + G3
	var y1 := y0 - j1 + G3
	var z1 := z0 - k1 + G3
	var x2 := x0 - i2 + 2.0 * G3
	var y2 := y0 - j2 + 2.0 * G3
	var z2 := z0 - k2 + 2.0 * G3
	var x3 := x0 - 1.0 + 3.0 * G3
	var y3 := y0 - 1.0 + 3.0 * G3
	var z3 := z0 - 1.0 + 3.0 * G3
	var ii := i & 255
	var jj := j & 255
	var kk := k & 255
	var n := 0.0
	var tt := 0.6 - x0 * x0 - y0 * y0 - z0 * z0
	if tt > 0.0:
		var g := p12[ii + perm[jj + perm[kk]]]
		tt *= tt
		n += tt * tt * (gx[g] * x0 + gy[g] * y0 + gz[g] * z0)
	tt = 0.6 - x1 * x1 - y1 * y1 - z1 * z1
	if tt > 0.0:
		var g := p12[ii + i1 + perm[jj + j1 + perm[kk + k1]]]
		tt *= tt
		n += tt * tt * (gx[g] * x1 + gy[g] * y1 + gz[g] * z1)
	tt = 0.6 - x2 * x2 - y2 * y2 - z2 * z2
	if tt > 0.0:
		var g := p12[ii + i2 + perm[jj + j2 + perm[kk + k2]]]
		tt *= tt
		n += tt * tt * (gx[g] * x2 + gy[g] * y2 + gz[g] * z2)
	tt = 0.6 - x3 * x3 - y3 * y3 - z3 * z3
	if tt > 0.0:
		var g := p12[ii + 1 + perm[jj + 1 + perm[kk + 1]]]
		tt *= tt
		n += tt * tt * (gx[g] * x3 + gy[g] * y3 + gz[g] * z3)
	return 32.0 * n

func fbm2(x: float, y: float, octaves: int) -> float:
	var a := 1.0
	var f := 1.0
	var s := 0.0
	var n := 0.0
	for o in octaves:
		s += a * n2(x * f, y * f)
		n += a
		a *= 0.5
		f *= 2.0
	return s / n

## mulberry32: a tiny seeded generator (01_util.js), next() in [0, 1)
class Mulberry:
	var a := 0
	func _init(seed_value: int) -> void:
		a = seed_value & 0xFFFFFFFF
	func next() -> float:
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var t := WebNoise.imul(a ^ (a >> 15), 1 | a)
		t = ((t + WebNoise.imul(t ^ (t >> 7), 61 | t)) & 0xFFFFFFFF) ^ t
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0
