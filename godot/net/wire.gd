class_name Wire
extends RefCounted
## What two games say to each other, as bytes, and back. Everything that comes in is somebody else's word: each reader looks at
## the size first, every number is brought into its range, and what doesn't fit gives null and is thrown away. No objects, no
## scripts and no file names ever come over the wire.

const PROTOCOL := 4                  # goes up whenever what is sent changes: two games of different numbers don't play together

enum {
	# a guest says
	HELLO, WANT, ASK, PRINTS, THINGS, BYE, HIT, PUT, TAKE, BORROW, RETURN, UP, BED, HERE, USE, FROM,
	# the host says
	WELCOME, SORRY, LAND, SAME, SO, HEARD, JOINED, LEFT, CLOCK, PUT_BACK,
	MOBS_NEW, MOBS_AT, MOBS_ARE, MOBS_GONE, HURT, PUSH, BEATEN, DROPS_NEW, DROPS_AT, DROPS_GONE, GOT, LENT, STRIKE, FIRE, FELL, NIGHT, TELL, SET_OFF, WENT, USED, TAKEN,
	# both say (the host passes on what a guest says about itself)
	MOVE, LOOKS, SAY, HEAR, SHOT,
	KINDS }

const MOST_FROM_GUEST := 262144      # bytes in one message
const MOST_FROM_HOST := 4194304
const FAR := 30000000.0              # nobody is further out than this

# ── small things ──
static func number(v, lo: float, hi: float, def := 0.0) -> float:
	if not (v is float or v is int): return def
	var f := float(v)
	return clampf(f, lo, hi) if is_finite(f) else def

static func whole(v, lo: int, hi: int, def := 0) -> int:
	return int(number(v, lo, hi, def))

static func vec(v, most := FAR) -> Vector3:
	return v.clamp(Vector3.ONE * -most, Vector3.ONE * most) if v is Vector3 and v.is_finite() else Vector3.ZERO

static func text(v, most: int) -> String:
	return String(v).left(most) if v is String or v is StringName else ""

## plainly yes, plainly no: a word or a list where a yes belongs is neither (and to compare it with one is an error)
static func yes(v) -> bool: return v is bool and v
static func no(v) -> bool: return v is bool and not v

static func dict(v) -> Dictionary:
	return v if v is Dictionary else {}

static func list(v) -> Array:
	return v if v is Array else []

# ── a message with names in it: joining, clocks, somebody's things ──
static func pack(d: Dictionary) -> PackedByteArray:
	return var_to_bytes(d)

## null if it isn't a dictionary (bytes_to_var makes no objects)
static func unpack(b: PackedByteArray):
	if b.size() < 8 or b.decode_u32(0) & 0xff != TYPE_DICTIONARY: return null
	var d = bytes_to_var(b)
	return d if d is Dictionary else null

# ── changed blocks: x, z (32 bits), y, id, meta, and what the asker took it for ──
const CELL := 12
const MOST_CELLS := 4096

static func cells(list_of: Array, seq := 0) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4 + list_of.size() * CELL)
	b.encode_u32(0, seq)
	var o := 4
	for c: Array in list_of:         # [Vector3i, id, meta, was]
		var p: Vector3i = c[0]
		b.encode_s32(o, p.x); b.encode_s32(o + 4, p.z)
		b[o + 8] = p.y; b[o + 9] = c[1]; b[o + 10] = c[2]; b[o + 11] = c[3] if c.size() > 3 else 0
		o += CELL
	return b

## {seq, cells: [[pos, id, meta, was]]}, or null
static func to_cells(b: PackedByteArray):
	if b.size() < 4 or (b.size() - 4) % CELL != 0 or (b.size() - 4) / CELL > MOST_CELLS: return null
	var out := []
	for o in range(4, b.size(), CELL):
		if b[o + 8] >= Blocks.CH or b[o + 9] >= Blocks.count: return null
		out.append([Vector3i(b.decode_s32(o), b[o + 8], b.decode_s32(o + 4)), int(b[o + 9]), int(b[o + 10]), int(b[o + 11])])
	return {"seq": b.decode_u32(0), "cells": out}

# ── where creatures are ──
const MOB := 24
static func mobs_at(ms: Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(ms.size() * MOB)
	var o := 0
	for m: Mob in ms:
		b.encode_u32(o, m.net)
		b.encode_float(o + 4, m.body.pos.x); b.encode_float(o + 8, m.body.pos.y); b.encode_float(o + 12, m.body.pos.z)
		b.encode_u16(o + 16, int(fposmod(m.yaw, TAU) / TAU * 65536.0) & 0xffff)
		b[o + 18] = clampi(roundi(m.hspeed * 16.0), 0, 255)
		b.encode_s8(o + 19, clampi(roundi(m.vel_y * 4.0), -127, 127))
		b[o + 20] = int(m.on_ground) | int(m.walking) << 1 | int(m.body.in_liquid) << 2
		o += MOB
	return b

static func to_mobs_at(b: PackedByteArray):
	if b.size() % MOB != 0: return null
	var out := []
	for o in range(0, b.size(), MOB):
		var p := Vector3(b.decode_float(o + 4), b.decode_float(o + 8), b.decode_float(o + 12))
		if not p.is_finite(): continue
		out.append({"n": b.decode_u32(o), "pos": p, "yaw": b.decode_u16(o + 16) / 65536.0 * TAU, "speed": b[o + 18] / 16.0, "vel_y": b.decode_s8(o + 19) / 4.0, "how": b[o + 20]})
	return out

# ── which chunks ──
const MOST_CHUNKS := 65536
static func places(ps: Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(ps.size() * 8)
	for i in ps.size():
		b.encode_s32(i * 8, ps[i].x); b.encode_s32(i * 8 + 4, ps[i].y)
	return b

static func to_places(b: PackedByteArray, most := MOST_CHUNKS):
	if b.size() % 8 != 0 or b.size() / 8 > most: return null
	var out: Array[Vector2i] = []
	for o in range(0, b.size(), 8): out.append(Vector2i(b.decode_s32(o), b.decode_s32(o + 4)))
	return out

## the land made from the seed, as a number: the same on every computer, or the host sends its own
static func prints(ps: Dictionary) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(ps.size() * 12)
	var o := 0
	for p: Vector2i in ps:
		b.encode_s32(o, p.x); b.encode_s32(o + 4, p.y); b.encode_u32(o + 8, ps[p])
		o += 12
	return b

static func to_prints(b: PackedByteArray):
	if b.size() % 12 != 0 or b.size() / 12 > 4096: return null
	var out := {}
	for o in range(0, b.size(), 12): out[Vector2i(b.decode_s32(o), b.decode_s32(o + 4))] = b.decode_u32(o + 8)
	return out

## winter's ice isn't part of it: each game freezes its own water
static func print_of(c: Chunk) -> int:
	var w := Frost.thawed(c)
	return hash(w[0]) ^ (hash(w[1]) * 31 & 0xffffffff)

# ── a chunk as it is: where, and its blocks and meta as a save has them (WorldSave.pack_chunk) ──
static func land(p: Vector2i, packed: PackedByteArray) -> PackedByteArray:
	var b := places([p])
	b.append_array(packed)
	return b

static func to_land(b: PackedByteArray):
	if b.size() < 8 or b.size() > Blocks.VOL * 4: return null
	return {"at": Vector2i(b.decode_s32(0), b.decode_s32(4)), "packed": b.slice(8)}

# ── how somebody stands: twenty times a second ──
## flags
enum { SNEAK = 1, SPRINT = 2, GROUND = 4, WATER = 8, LADDER = 16, FLY = 32, DOWN = 64, RIDE = 128, EAT = 256, AIM = 512, DRAW = 1024, BUSY = 2048 }
const STEP := 32
const ACTS := ["", "reload", "topup", "clear", "pump", "rack", "open", "load", "shut", "half", "powder", "ram", "prime", "cock"]      # (16 at most)

class Step:
	var who := 0                 # (whose it is; the host fills it in)
	var ms := 0                  # its own clock
	var pos := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var flags := 0
	var held := 0
	var swings := 0              # counts up, each time the arm goes
	# the gun in their hands (player/gun_hands.gd): what they do on it, how far they are, and how it is
	var act := ""
	var far := 0.0               # 0..1
	var step := 0                # Guns.step_of
	var jam := false
	var rounds := 0
	func has(f: int) -> bool: return flags & f != 0

static func step(s: Step) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(STEP)
	b.encode_u32(0, s.who); b.encode_u32(4, s.ms)
	b.encode_float(8, s.pos.x); b.encode_float(12, s.pos.y); b.encode_float(16, s.pos.z)
	b.encode_u16(20, int(fposmod(s.yaw, TAU) / TAU * 65536.0) & 0xffff)
	b.encode_s16(22, clampi(roundi(s.pitch / PI * 32767.0), -32767, 32767))
	b.encode_u16(24, s.flags); b.encode_u16(26, s.held); b[28] = s.swings & 255
	b[29] = maxi(ACTS.find(s.act), 0) | clampi(s.step, 0, 7) << 4 | int(s.jam) << 7
	b[30] = clampi(roundi(s.far * 255.0), 0, 255); b[31] = clampi(s.rounds, 0, 255)
	return b

static func to_step(b: PackedByteArray) -> Step:
	if b.size() != STEP: return null
	var s := Step.new()
	s.who = b.decode_u32(0); s.ms = b.decode_u32(4)
	s.pos = Vector3(b.decode_float(8), b.decode_float(12), b.decode_float(16))
	if not s.pos.is_finite() or absf(s.pos.x) > FAR or absf(s.pos.z) > FAR or absf(s.pos.y) > 4096.0: return null
	s.yaw = b.decode_u16(20) / 65536.0 * TAU
	s.pitch = clampf(b.decode_s16(22) / 32767.0 * PI, -PI * 0.5, PI * 0.5)
	s.flags = b.decode_u16(24); s.held = b.decode_u16(26); s.swings = b[28]
	if s.held != 0 and not Data.is_block(s.held) and not Data.items.has(s.held): s.held = 0
	# (only what that gun can do, and no more in it than goes in)
	var g := Guns.spec(s.held)
	if g.is_empty(): return s
	var i := b[29] & 15
	if i < ACTS.size() and Guns.moves(g).has(ACTS[i]): s.act = ACTS[i]
	s.far = b[30] / 255.0
	s.step = mini(b[29] >> 4 & 7, Guns.last_step(g))
	s.jam = b[29] > 127
	s.rounds = mini(b[31], roundi(float(g.get("mag", 1)) * 1.5))
	return s
