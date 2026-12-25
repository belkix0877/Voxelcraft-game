class_name Scars
extends RefCounted
## Land that was burnt, and how it comes back. Lightning and fire leave the grass black and grey with ash. After a day or two
## the first flowers stand in it, after a few more it's green again, and where you felled the trunk of a burnt tree a
## sapling comes up in its place. Bone meal does it at once. (world/lightning.gd and world/wildfire.gd do the burning.)

const BURNT := Blocks.BURNT_GROUND
const FLOWERS := Vector2(1.2, 2.8)       # days until the first flowers
const GREEN := Vector2(3.0, 6.5)         # days until it's grass again
const SAPLING := 7.0                     # days until a felled tree has a young one in its place
const FORGET := 30.0
const MOST := 3000
const DEEP := 14                         # how far below a burning block the ground is looked for

var world: VoxelWorld
var care: Care = null                    # land that's looked after heals faster
var today := 0.0                         # the day and its hours as one number
var spots := {}                          # Vector3i of burnt ground -> [the day it burnt, what it was, 1 = it has had its flowers]
var trees := {}                          # Vector3i where a burnt tree's trunk stands on the ground -> [the day, the sapling]
var _keys: Array = []
var _late := FastNoiseLite.new()          # where the grass comes late, and where soon
var _seen := 0
var _t := 0.0

func _init(w: VoxelWorld, saved = null) -> void:
	world = w
	_late.frequency = 0.11
	if saved is Dictionary:
		var s := WorldSave.unpack(saved.get("ground", []))
		for i in range(0, s.size() - 5, 6):
			spots[Vector3i(int(s[i]), int(s[i + 1]), int(s[i + 2]))] = [float(s[i + 3]), int(s[i + 4]), int(s[i + 5])]
		var t := WorldSave.unpack(saved.get("trees", []))
		for i in range(0, t.size() - 4, 5):
			trees[Vector3i(int(t[i]), int(t[i + 1]), int(t[i + 2]))] = [float(t[i + 3]), int(t[i + 4])]

func to_dict() -> Dictionary:
	var g := []
	for p: Vector3i in spots:
		var s: Array = spots[p]
		g.append_array([p.x, p.y, p.z, snappedf(s[0], 0.01), s[1], s[2]])
	var t := []
	for p: Vector3i in trees:
		t.append_array([p.x, p.y, p.z, snappedf(trees[p][0], 0.01), trees[p][1]])
	return {"ground": WorldSave.pack(g), "trees": WorldSave.pack(t)}

static func _plant(id: int) -> bool:
	return id == Blocks.TALL_GRASS or Blocks.is_flower(id)

## this block of grass burns, and what small plant stands on it. (A sapling or a crop stays, and so does the ground under it.)
func burn(p: Vector3i) -> bool:
	var id := world.get_block(p.x, p.y, p.z)
	if (id != Blocks.GRASS and id != Blocks.SNOW_GRASS) or spots.size() >= MOST: return false
	var on := world.get_block(p.x, p.y + 1, p.z)
	if _plant(on): world.set_block(p.x, p.y + 1, p.z, Blocks.AIR)
	elif on != Blocks.AIR and not Wildfire.burns(on) == "wood": return false
	if not world.set_block(p.x, p.y, p.z, BURNT): return false
	spots[p] = [today, id, 0]
	return true

## what burnt above this ground: embers fall, and the ground under it may catch
func embers(p: Vector3i, chance: float) -> void:
	if randf() > chance: return
	for y in range(p.y - 1, maxi(p.y - DEEP, 0), -1):
		var id := world.get_block(p.x, y, p.z)
		if id == Blocks.AIR or Items.is_leaves(id) or _plant(id): continue
		burn(Vector3i(p.x, y, p.z))
		return

## lightning came down here: a ragged black star round it
func struck(p: Vector3i) -> void:
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var far := sqrt(dx * dx + dz * dz)
			if randf() > 1.15 - far * 0.42: continue
			for dy in [1, 0, -1]:
				if burn(p + Vector3i(dx, dy, dz)): break

## a tree went up in flames: the ground its trunk stands on
func tree(trunk: Vector3i) -> void:
	var p := trunk
	var log := world.get_block(p.x, p.y, p.z)
	while world.get_block(p.x, p.y - 1, p.z) == log: p.y -= 1
	if log == Blocks.BURNT_LOG: log = world.get_meta_at(p.x, p.y, p.z)
	var sapling := Blocks.OAK_SAPLING
	if log == Blocks.BIRCH_LOG: sapling = Blocks.BIRCH_SAPLING
	elif log == Blocks.PINE_LOG: sapling = Blocks.PINE_SAPLING
	if soil(world.get_block(p.x, p.y - 1, p.z)): trees[p] = [today, sapling]

static func soil(id: int) -> bool:
	return id in [Blocks.GRASS, Blocks.DIRT, Blocks.SNOW_GRASS, BURNT]

func update(dt: float, day: float) -> void:
	today = day
	_t -= dt
	if _t > 0.0: return
	_t = 0.4
	heal(16)

## looks at the next n places
func heal(n: int) -> void:
	for i in n:
		if _seen >= _keys.size():
			_keys = spots.keys() + trees.keys()
			_seen = 0
			if _keys.is_empty(): return
		var p: Vector3i = _keys[_seen]
		_seen += 1
		if not world.is_ready_at(p.x, p.z): continue
		if spots.has(p): _ground(p)
		if trees.has(p): _tree(p)

func _ground(p: Vector3i) -> void:
	if world.get_block(p.x, p.y, p.z) != BURNT:        # somebody dug it up
		spots.erase(p)
		return
	var s: Array = spots[p]
	var age := (today - float(s[0])) * (care.pace(p.x, p.z) if care != null else 1.0)
	var own := fposmod(hash(p) * 0.000731, 1.0)
	var luck := fposmod(hash(p) * 0.00317, 1.0)
	var on := world.get_block(p.x, p.y + 1, p.z)
	if int(s[2]) == 0 and age >= lerpf(FLOWERS.x, FLOWERS.y, own):
		s[2] = 1
		if on == Blocks.AIR and luck < 0.34 and int(s[1]) == Blocks.GRASS:
			# those of one patch are mostly of one kind
			var kinds := [Blocks.RED_FLOWER, Blocks.YELLOW_FLOWER, Blocks.BLUE_FLOWER]
			var kind: int = kinds[posmod(hash(Vector2i(floori(p.x / 9.0), floori(p.z / 9.0))), 3)] if luck < 0.26 else kinds[posmod(hash(p), 3)]
			world.set_block(p.x, p.y + 1, p.z, kind)
	# the grass comes in from one side and creeps over the scar; a square left on its own goes with the rest
	var late := clampf(0.5 + _late.get_noise_2d(p.x, p.z) * 0.9 + (own - 0.5) * 0.16, 0.0, 1.0)
	if age >= lerpf(GREEN.x, GREEN.y, late) or (age >= GREEN.x and _alone(p)):
		if Blocks.opaque[on] == 0:
			world.set_block(p.x, p.y, p.z, int(s[1]))
			if on == Blocks.AIR and luck > 0.55 and int(s[1]) == Blocks.GRASS: world.set_block(p.x, p.y + 1, p.z, Blocks.TALL_GRASS)
			spots.erase(p)
		elif age > FORGET:                              # built over: it stays as it is
			spots.erase(p)

func _alone(p: Vector3i) -> bool:
	for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		if spots.has(p + d) or spots.has(p + d + Vector3i.UP) or spots.has(p + d + Vector3i.DOWN): return false
	return true

func _tree(p: Vector3i) -> void:
	var age := today - float(trees[p][0])
	if age < SAPLING: return
	var here := world.get_block(p.x, p.y, p.z)
	if Wildfire.burns(here) == "wood":
		if age > FORGET: trees.erase(p)                 # it stands, and has its leaves again
		return
	if (here == Blocks.AIR or _plant(here)) and soil(world.get_block(p.x, p.y - 1, p.z)) and not Cover.over(world, p.x, p.y, p.z):
		world.set_block(p.x, p.y, p.z, int(trees[p][1]))
	trees.erase(p)
