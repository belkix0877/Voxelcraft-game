class_name Farming
extends RefCounted
## What the year does to a field (docs/design/SEASONS.md). In the open, crops and saplings grow as Seasons.growth() says:
## fastest in a warm summer, not at all while it freezes. Nothing dies: it waits. Under a roof it's never colder than
## SHELTERED, so with light a glasshouse feeds you all winter. The autumn harvest is the richest.

const SHELTERED := 0.6
const ROOF := 24                 # how far up it looks for a roof
const RICH := 0.5                # in autumn, this many of the ripe plants give two sheaves

static var _told_ms := -100000

## how well something grows at p: 0 not at all, 1 as ever, up to 1.25
static func pace(w: VoxelWorld, p: Vector3i) -> float:
	var s := Seasons.current
	if s == null or s.world != w: return 1.0
	var g := s.growth(p.x, p.y, p.z)
	return maxf(g, SHELTERED) if g < SHELTERED and roofed(w, p) else g

## something solid stands over it: glass does, leaves don't
static func roofed(w: VoxelWorld, p: Vector3i) -> bool:
	for y in range(p.y + 1, mini(p.y + ROOF, Blocks.CH - 1) + 1):
		var id := w.get_block(p.x, y, p.z)
		if Blocks.solid[id] == 1 and not Items.is_leaves(id): return true
	return false

## the drops of a block somebody harvests: a ripe field gives more in autumn, where there is one
static func harvest(id: int, meta: int, drops: Array) -> Array:
	var s := Seasons.current
	if id != Blocks.WHEAT or meta < 7 or s == null or not s.over or s.season() != 2 or Seasons.swing(s.lat) < 0.3 or randf() >= RICH: return drops
	var out := drops.duplicate(true)
	out[0][1] = int(out[0][1]) + 1
	return out

## somebody brought in what grew at p: the Journal keeps count of an autumn's wheat, and of a winter's under glass
static func reaped(w: VoxelWorld, p: Vector3i, id: int, meta: int) -> void:
	var s := Seasons.current
	if id != Blocks.WHEAT or meta < 7 or s == null or s.world != w or not s.over: return
	var turns := Seasons.swing(s.lat) >= Almanac.SEASONLESS
	if turns and s.season() == 2: Events.emit_event("year", {"what": "harvest"})
	if ((turns and s.season() == 3) or s.freezing(p.x, p.y, p.z)) and under_glass(w, p): Events.emit_event("year", {"what": "glasshouse"})

static func under_glass(w: VoxelWorld, p: Vector3i) -> bool:
	for y in range(p.y + 1, mini(p.y + ROOF, Blocks.CH - 1) + 1):
		var id := w.get_block(p.x, y, p.z)
		if id == Blocks.GLASS or id == Blocks.SKYGLASS: return true
		if Blocks.solid[id] == 1 and not Items.is_leaves(id): return false
	return false

## says why nothing grows here, now and then
static func tell_cold() -> void:
	var now := Time.get_ticks_msec()
	if now - _told_ms < 20000: return
	_told_ms = now
	Events.emit_event("toast", {"text": "It's too cold to grow in the open now. Under a roof with light it would.", "kind": "warn"})
