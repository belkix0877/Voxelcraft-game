class_name Overgrowth
extends RefCounted
## What you build grows old. After about twenty days in the game a little ivy shows at the foot of walls of stone, after
## about forty on any other, and from there it slowly creeps up the house. Any shovel takes it off (right click), and then
## that corner stays clean for a while. The blocks themselves never change. Ivy keeps out of rooms, windows and doorways.
## It goes by the calendar, not by where you are: come back from a long journey and it has grown.
##
## Which walls are old: every 8 x 8 x 8 blocks you have built in remember about when. Only materials that nature never makes
## carry ivy (so it won't climb the cliff beside your house).

const STONE_DAYS := 20.0                 # the player's own numbers
const OTHER_DAYS := 40.0
const A_DAY := 0.6                       # shoots a day in one corner of 8 x 8 x 8
const BARE := 0.24                       # of a wall that ivy never takes, so it climbs in tongues and patches
const CLEAN := 10.0                      # days a scraped corner stays clean
const CATCH_UP := 60                     # shoots at most after a long absence
const MOST := 3000                       # corners remembered

static var STONY := [Blocks.COBBLE, 22, 43, 53, 83, 71]      # cobblestone, stone bricks, bricks, mossy and cracked ones, ember bricks
static var OTHER := [Blocks.PLANKS, 26, 29, 44, 45, 46, 47, 65]      # planks, wool, shelves

var world: VoxelWorld
var corners := {}                        # Vector3i (block / 8) -> [day it was built, blocks put there, day it last grew]
var _t := 0.0
var _seen := 0
var _keys: Array = []

func _init(w: VoxelWorld, saved = []) -> void:
	world = w
	if saved is Array:
		for i in range(0, saved.size() - 5, 6):
			corners[Vector3i(int(saved[i]), int(saved[i + 1]), int(saved[i + 2]))] = [float(saved[i + 3]), int(saved[i + 4]), float(saved[i + 5])]
	Events.on("block_placed", _on_placed)
	Events.on("block_changed", _on_changed)
	Events.on("ivy_scraped", _on_scraped)

## before the world closes
func stop() -> void:
	Events.off("block_placed", _on_placed)
	Events.off("block_changed", _on_changed)
	Events.off("ivy_scraped", _on_scraped)

func to_list() -> Array:
	var out := []
	for c: Vector3i in corners:
		var s: Array = corners[c]
		out.append_array([c.x, c.y, c.z, snappedf(s[0], 0.1), s[1], snappedf(s[2], 0.01)])
	return out

var here := true                         # you are in the Overworld: what you build elsewhere doesn't count
var today := 0.0                         # the day and its hours as one number

static func corner_of(p: Vector3i) -> Vector3i:
	return Vector3i(p.x >> 3, p.y >> 3, p.z >> 3)

func _on_placed(d: Dictionary) -> void:
	var id := int(d.id)
	if not here or not (id in STONY or id in OTHER): return
	var c := corner_of(d.pos)
	var s = corners.get(c)
	if s == null:
		if corners.size() >= MOST: return
		corners[c] = [today, 1, today]
	else:                                                # adding to it makes it younger, but only by as much as you add
		s[0] = (float(s[0]) * int(s[1]) + today) / (int(s[1]) + 1)
		s[1] = mini(int(s[1]) + 1, 200)

## ivy goes with the wall it hangs on
func _on_changed(d: Dictionary) -> void:
	if int(d.id) == Blocks.IVY or Blocks.opaque[int(d.id)] == 1: return
	var p: Vector3i = d.pos
	for f in 4:
		var w: Vector2i = Blocks.FACING_DIR[f]
		var q := Vector3i(p.x + w.x, p.y, p.z + w.y)
		if world.get_block(q.x, q.y, q.z) == Blocks.IVY and (world.get_meta_at(q.x, q.y, q.z) & 3) == f:
			world.set_block(q.x, q.y, q.z, Blocks.AIR)

func _on_scraped(d: Dictionary) -> void:
	var p: Vector3i = d.pos
	for dy in range(-1, 2):
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var q := p + Vector3i(dx, dy, dz)
				if world.get_block(q.x, q.y, q.z) != Blocks.IVY: continue
				# (it's the wall behind that stays clean: the ivy may hang in the next corner over)
				var f: Vector2i = Blocks.FACING_DIR[world.get_meta_at(q.x, q.y, q.z) & 3]
				var s = corners.get(corner_of(q - Vector3i(f.x, 0, f.y)))
				if s != null: s[2] = today + CLEAN
				world.set_block(q.x, q.y, q.z, Blocks.AIR)

## how old a wall of this must be before anything grows on it; 0 for what never carries ivy
static func ripens(id: int) -> float:
	return STONE_DAYS if id in STONY else (OTHER_DAYS if id in OTHER else 0.0)

func update(dt: float, day: float) -> void:
	today = day
	_t -= dt
	if _t > 0.0 or corners.is_empty(): return
	_t = 0.25
	if _seen >= _keys.size():
		_keys = corners.keys()
		_seen = 0
	var c: Vector3i = _keys[_seen]
	_seen += 1
	grow(c)

## lets one corner grow by as much as it is due. Returns how many shoots there were
func grow(c: Vector3i) -> int:
	var s = corners.get(c)
	if s == null or today - float(s[0]) < STONE_DAYS or not world.is_ready_at(c.x * 8, c.z * 8) or not world.is_ready_at(c.x * 8 + 7, c.z * 8 + 7):
		return 0
	var since := maxf(float(s[2]), float(s[0]) + STONE_DAYS)
	var due := floori((today - since) * A_DAY)
	if due <= 0: return 0
	s[2] = since + due / A_DAY
	var n := 0
	due = mini(due, CATCH_UP)
	while n < due:                                       # (after a long absence in eight goes: each has to look again)
		var spots := _spots(c, today - float(s[0]))
		if spots.is_empty(): break
		spots.shuffle()
		for i in mini(spots.size(), mini(due - n, maxi(1, due / 8))):
			var pick: Array = spots[i]
			if world.get_block(pick[0].x, pick[0].y, pick[0].z) == Blocks.IVY: continue
			world.set_block(pick[0].x, pick[0].y, pick[0].z, Blocks.IVY, pick[1])
			n += 1
	return n

## where a shoot could come next in this corner: [cell, the way it would face]
func _spots(c: Vector3i, age: float) -> Array:
	var out := []
	var o := c * 8
	for y in range(o.y, o.y + 8):
		for z in range(o.z, o.z + 8):
			for x in range(o.x, o.x + 8):
				if not ripens(world.get_block(x, y, z)) > 0.0: continue
				if age < ripens(world.get_block(x, y, z)): continue
				for f in 4:
					var d: Vector2i = Blocks.FACING_DIR[f]
					var q := Vector3i(x + d.x, y, z + d.y)
					var there := world.get_block(q.x, q.y, q.z)
					if there != Blocks.AIR and there != Blocks.TALL_GRASS: continue
					if fposmod(hash(q) * 0.000917, 1.0) < BARE: continue
					if not _outside(q) or not _reaches(q, f): continue
					out.append([q, f])
	return out

## under the open sky, or right beside it (below an eave), and not on a doorstep
func _outside(q: Vector3i) -> bool:
	if MobLight.sky(world, q.x, q.y, q.z) < 14: return false
	for d: Vector2i in Blocks.FACING_DIR:
		if Blocks.shape[world.get_block(q.x + d.x, q.y, q.z + d.y)] == Blocks.S_DOOR: return false
	return true

## it comes up out of the ground, or climbs on from ivy below or beside it
func _reaches(q: Vector3i, f: int) -> bool:
	var below := world.get_block(q.x, q.y - 1, q.z)
	if below in [Blocks.GRASS, Blocks.DIRT, Blocks.SNOW_GRASS, Trails.PATH_BLOCK]: return true
	if below == Blocks.IVY and (world.get_meta_at(q.x, q.y - 1, q.z) & 3) == f: return true
	# (sideways only where the ivy beside it has already climbed on)
	var way: Vector2i = Blocks.FACING_DIR[f]
	for side in [Vector2i(way.y, way.x), Vector2i(-way.y, -way.x)]:
		if world.get_block(q.x + side.x, q.y, q.z + side.y) == Blocks.IVY and (world.get_meta_at(q.x + side.x, q.y, q.z + side.y) & 3) == f \
				and world.get_block(q.x + side.x, q.y + 1, q.z + side.y) == Blocks.IVY: return true
	return false
