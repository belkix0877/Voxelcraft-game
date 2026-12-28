class_name Frost
extends RefCounted
## Still water under the open sky freezes over in winter and thaws again (world/seasons.gd says when). It closes from the
## shore: the shallows first, the middle of a lake days later, and the sea only in the far north. Real ice you can walk on
## and break, marked MARK so that it is known from the ice that is always there. The saved chunks have the water
## (WorldSave.save_chunk), so a world can be opened in any season. Only ice with something over it is saved as it is, the floor
## of a hut say: water under a roof wouldn't freeze again. It melts like any other, as the world opens if it's warm by then.
## A light close by keeps water open, and so does somebody who swims in it; so does a roof, and running water never freezes.

const MARK := 1                     # the meta of winter's ice
const DEEP := 0.012                 # each block of depth, up to 6, needs this much more cold
const SEA := 0.15                   # and the sea so much
const WARMS := 4                    # blocks from a light
const STEP := 0.01                  # a chunk is looked at again once the cold has moved this far
const EVERY := 0.1
const HOLE := 1.0                   # days until one you cut closes
const BUDGET := 700                 # µs

var world: VoxelWorld
var seasons: Seasons
var _t := 0.0
var holes := {}                    # what you cut: Vector3i -> when (Seasons.today). It stays open for a day

func _init(w: VoxelWorld, s: Seasons) -> void:
	world = w
	seasons = s

## land that is colder than this of itself has ice on its shallows today
func line() -> float:
	return Seasons.FREEZES - 0.06 - seasons.felt(maxf(seasons.today - 1.5, 0.0)) * Seasons.swing(seasons.lat) * Seasons.SWING

## opening: the world is still being opened, and main.gd has said who swims where (nobody has moved yet to find out)
func update(dt: float, who: Player = null, opening := false) -> void:
	if world == null or not seasons.over: return
	if not opening: world.swimmer = swims(world, who) if who != null else Vector3i(0, -99, 0)
	world.frost_line = line()
	_t -= dt
	if _t > 0.0: return
	_t = EVERY
	for p: Vector3i in holes.keys():
		var open := world.is_ready_at(p.x, p.z) and world.get_block(p.x, p.y, p.z) == Blocks.WATER
		if open and absf(seasons.today - float(holes[p])) < HOLE: continue
		holes.erase(p)
		var c: Chunk = world.chunks.get(Vector2i(p.x >> 4, p.z >> 4))
		if open and c != null: c.frost = 99.0              # (look at it again)
	# the nearest first, as many as fit in BUDGET; one that changes is drawn anew, so only one of those at a time
	var me := Vector2i(world._want_key.x, world._want_key.y)
	var stale: Array = []
	for p: Vector2i in world.chunks:
		var c: Chunk = world.chunks[p]
		if c.stage == Chunk.Stage.READY and not c.meshing and absf(c.frost - world.frost_line) >= STEP: stale.append([(p - me).length_squared(), c])
	if stale.is_empty(): return
	stale.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var t := Time.get_ticks_usec()
	for e: Array in stale:
		if freshen(e[1]) > 0 or Time.get_ticks_usec() - t > BUDGET: return

static func swims(w: VoxelWorld, p: Player) -> Vector3i:
	return Vector3i(p.position.floor()) if p.in_water or p.head_in_water else Vector3i(0, -99, 0)

## a chunk that is there: freezes or thaws what has changed, and has it drawn anew
func freshen(c: Chunk) -> int:
	var lamps: Array[Vector3i] = []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var n: Chunk = world.chunks.get(Vector2i(c.cx + dx, c.cz + dz))
			if n == null or n.stage != Chunk.Stage.READY or n.emitters.size() > 200: continue
			for e in n.emitters: lamps.append(Vector3i((e & 15) + dx * 16, e >> 8, ((e >> 4) & 15) + dz * 16))
	lamps.append(world.swimmer - Vector3i(c.cx * 16, 0, c.cz * 16))
	var hit := [false, false, false, false]
	var opened: Array[Vector3i] = []
	var n := apply(c, world.gen, world.frost_line, lamps, hit, opened, holes)
	if n == 0: return 0
	if not opened.is_empty(): Events.emit_event("water_opened", {"cells": opened})      # (a brook may run out of it again)
	c.dirty = true
	for i in 4:
		if not hit[i]: continue
		var o: Chunk = world.chunks.get(Vector2i(c.cx, c.cz) + [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)][i])
		if o != null: o.dirty = true
	return n

## freezes and thaws a chunk's own blocks; returns how many changed. Worker threads call it too, before a chunk is first drawn.
## hit: which edges changed (west, east, north, south). opened: what has thawed goes in there, unless it's null.
## cut: cells that are kept open
static func apply(c: Chunk, gen: WorldGen, freezes: float, lamps: Array[Vector3i], hit := [], opened = null, cut := {}) -> int:
	c.frost = freezes
	if gen == null: return 0
	var b := c.blocks
	if b.find(Blocks.WATER) < 0 and b.find(Blocks.ICE) < 0: return 0
	var x0 := c.cx * 16
	var z0 := c.cz * 16
	var t := [gen.warmth_at(x0, z0), gen.warmth_at(x0 + 16, z0), gen.warmth_at(x0, z0 + 16), gen.warmth_at(x0 + 16, z0 + 16)]
	var coldest: float = t.min()
	var any_ice := b.find(Blocks.ICE) >= 0
	if coldest > freezes + 0.02 and not any_ice: return 0
	var low := Blocks.CH
	for h in c.heights: low = mini(low, h)
	if any_ice: low = mini(low, (b.find(Blocks.ICE) >> 8) - 1)      # (all of it may be under roofs)
	var n := 0
	for y in range(c.top, maxi(low, 0), -1):
		var row := b.slice(y * Blocks.AREA, (y + 1) * Blocks.AREA)
		var icy := row.find(Blocks.ICE) >= 0
		if row.find(Blocks.WATER) < 0 and not icy: continue
		if not icy and y + 1 < Blocks.CH and c.blocks.slice((y + 1) * Blocks.AREA, (y + 2) * Blocks.AREA).find(Blocks.AIR) < 0: continue      # (deep water)
		for i in Blocks.AREA:
			var id := row[i]
			if id != Blocks.WATER and id != Blocks.ICE: continue
			var at := i + y * Blocks.AREA
			var m := c.meta[at]
			if (id == Blocks.WATER and m != 0) or (id == Blocks.ICE and m != MARK): continue
			if id == Blocks.WATER and y + 1 < Blocks.CH and c.blocks[at + Blocks.AREA] != Blocks.AIR: continue
			var x := i & 15
			var z := i >> 4
			var own := lerpf(lerpf(t[0], t[1], x / 16.0), lerpf(t[2], t[3], x / 16.0), z / 16.0) - maxf(0.0, y - Seasons.HIGH) * Seasons.LAPSE
			var deep := 1
			while deep < 6 and y - deep >= 0 and c.blocks[at - deep * Blocks.AREA] == Blocks.WATER: deep += 1
			own += deep * DEEP + (SEA if c.biome[i] == WorldGen.BIOME_OCEAN else 0.0) + ((hash(Vector2i(x0 + x, z0 + z)) & 255) / 255.0 - 0.5) * 0.03
			# (a little cold to spare before it closes, a little warmth before it opens: nothing flickers on the line)
			var cold := own < freezes + (0.006 if id == Blocks.ICE else -0.006)
			if cold and id == Blocks.WATER: cold = _open_sky(c, i, y) and not cut.has(Vector3i(x0 + x, y, z0 + z))
			if cold:
				for l in lamps:
					if absi(l.x - x) <= WARMS and absi(l.z - z) <= WARMS and absi(l.y - y) <= WARMS:
						cold = false
						break
			if cold == (id == Blocks.ICE): continue
			c.blocks[at] = Blocks.ICE if cold else Blocks.WATER
			c.meta[at] = MARK if cold else 0
			if not cold and opened != null: opened.append(Vector3i(x0 + x, y, z0 + z))
			n += 1
			if not hit.is_empty():
				hit[0] = hit[0] or x == 0; hit[1] = hit[1] or x == 15; hit[2] = hit[2] or z == 0; hit[3] = hit[3] or z == 15
	return n

static func _open_sky(c: Chunk, i: int, y: int) -> bool:
	for up in range(y + 1, c.top + 1):
		if c.blocks[i + up * Blocks.AREA] != Blocks.AIR: return false
	return true

## which columns have nothing at all over height y (a 1 each; the same as _open_sky, for a whole layer at once)
static func _in_the_open(c: Chunk, y: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(Blocks.AREA)
	out.fill(1)
	for up in range(y + 1, c.top + 1):
		var row := c.blocks.slice(up * Blocks.AREA, (up + 1) * Blocks.AREA)
		if row.count(Blocks.AIR) == Blocks.AREA: continue
		for i in Blocks.AREA:
			if row[i] != Blocks.AIR: out[i] = 0
	return out

## a chunk's blocks and meta as they are saved: with the water in place of winter's ice, where that lies in the open
static func thawed(c: Chunk) -> Array:
	var at := c.blocks.find(Blocks.ICE)
	if at < 0: return [c.blocks, c.meta]
	var b := c.blocks.duplicate()
	var m := c.meta.duplicate()
	var y := -1
	var open := PackedByteArray()
	while at >= 0:
		if at >> 8 != y:
			y = at >> 8
			open = _in_the_open(c, y)
		if m[at] == MARK and open[at & 255] == 1:
			b[at] = Blocks.WATER
			m[at] = 0
		at = b.find(Blocks.ICE, at + 1)
	return [b, m]
