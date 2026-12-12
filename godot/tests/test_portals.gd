extends RefCounted
## Portals: lighting basalt / ember brick frames (both planes, 2×3 up to big openings, corners optional),
## refusing wrong frames and openings, collapsing when the frame breaks, finding the nearest portal,
## building an arrival portal, arrival ground, and the mesher putting portal sheets in their own layer.
## Uses a real VoxelWorld with frames built in the open air.

var tree: SceneTree
var world: VoxelWorld
var base := Vector3i(8, 100, 8)

func setup(t: SceneTree) -> void:
	tree = t
	world = VoxelWorld.new(31337)
	world.render_distance = 2
	tree.root.add_child(world)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(Vector3(8, 70, 8), 50.0)
		var ready := 0
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if world.is_ready_at(dx * 16 + 8, dz * 16 + 8): ready += 1
		if ready == 25: break
		await tree.process_frame

func _clear() -> void:
	for z in range(base.z - 12, base.z + 13):
		for x in range(base.x - 12, base.x + 13):
			for y in range(base.y - 2, base.y + 20):
				world.set_block(x, y, z, Blocks.AIR)

## a frame of `frame` around a w × h opening whose bottom-left inner cell is o, in the x plane (axis 0)
## or the z plane (axis 1); corners left out if not `corners`
func _frame(o: Vector3i, w: int, h: int, frame: int, axis: int, corners := true) -> void:
	for i in range(-1, w + 1):
		for j in range(-1, h + 1):
			var edge := i == -1 or i == w or j == -1 or j == h
			var corner := (i == -1 or i == w) and (j == -1 or j == h)
			if not edge or (corner and not corners):
				continue
			var p := o + (Vector3i(0, j, i) if axis else Vector3i(i, j, 0))
			world.set_block(p.x, p.y, p.z, frame)

func _count(id: int) -> int:
	var n := 0
	for z in range(base.z - 12, base.z + 13):
		for x in range(base.x - 12, base.x + 13):
			for y in range(base.y - 2, base.y + 20):
				if world.get_block(x, y, z) == id:
					n += 1
	return n

func test_light_basalt_frame() -> String:
	_clear()
	_frame(base, 2, 3, Dims.BASALT, 0)
	# click the inside face of the bottom frame block (from above)
	if not Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL):
		return "a 2×3 basalt frame didn't light"
	if _count(Dims.EMBER_PORTAL) != 6: return "%d portal blocks, expected 6" % _count(Dims.EMBER_PORTAL)
	if world.get_meta_at(base.x, base.y, base.z) & 1 != 0: return "x-plane portal has axis meta 1"
	# a lit portal can't be lit again (the opening isn't open)
	if Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL): return "lit twice"
	return ""

func test_light_rift_z_plane_big_no_corners() -> String:
	_clear()
	_frame(base, 4, 5, Dims.EMBER_BRICKS, 1, false)
	# click the inside of a side pillar
	if not Portals.light(world, base + Vector3i(0, 2, -1), Vector3i(0, 0, 1), Dims.EMBER_BRICKS, Dims.SKY_PORTAL):
		return "a 4×5 ember brick frame (no corners) didn't light"
	if _count(Dims.SKY_PORTAL) != 20: return "%d rift blocks, expected 20" % _count(Dims.SKY_PORTAL)
	if world.get_meta_at(base.x, base.y + 1, base.z + 2) & 1 != 1: return "z-plane rift without axis meta"
	return ""

func test_refuses_wrong_frames() -> String:
	_clear()
	# too small (2 × 2)
	_frame(base, 2, 2, Dims.BASALT, 0)
	if Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL): return "lit a 2×2 opening"
	_clear()
	# 1 wide
	_frame(base, 1, 3, Dims.BASALT, 0)
	if Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL): return "lit a 1×3 opening"
	_clear()
	# a gap in the frame
	_frame(base, 2, 3, Dims.BASALT, 0)
	world.set_block(base.x + 2, base.y + 1, base.z, Blocks.AIR)
	if Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL): return "lit a broken frame"
	_clear()
	# the wrong material for the key
	_frame(base, 2, 3, Dims.EMBER_BRICKS, 0)
	if Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL): return "the striker lit ember bricks"
	_clear()
	# something in the opening
	_frame(base, 2, 3, Dims.BASALT, 0)
	world.set_block(base.x + 1, base.y + 2, base.z, Blocks.STONE)
	if Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL): return "lit a blocked opening"
	if _count(Dims.EMBER_PORTAL) != 0: return "portal blocks left behind"
	return ""

func test_collapse_when_frame_breaks() -> String:
	_clear()
	_frame(base, 3, 4, Dims.BASALT, 0)
	if not Portals.light(world, base + Vector3i(1, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL): return "didn't light"
	if _count(Dims.EMBER_PORTAL) != 12: return "expected 12 portal blocks"
	var f := base + Vector3i(-1, 2, 0)
	world.set_block(f.x, f.y, f.z, Blocks.AIR)
	var n := Portals.collapse_near(world, f)
	if n != 12: return "collapse removed %d blocks" % n
	if _count(Dims.EMBER_PORTAL) != 0: return "portal blocks remain"
	return ""

func test_find_and_build() -> String:
	_clear()
	_frame(base, 2, 3, Dims.EMBER_BRICKS, 1)
	Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.EMBER_BRICKS, Dims.SKY_PORTAL)
	var f := Portals.find_near(world, base.x + 5, base.z - 3, Dims.SKY_PORTAL, 24)
	if f.is_empty(): return "didn't find the rift"
	var fp: Vector3i = f.pos
	if fp.y != base.y or fp.x != base.x: return "found %s, expected the bottom of the rift at %s" % [fp, base]
	if int(f.axis) != 1: return "axis %d" % f.axis
	if not Portals.find_near(world, base.x + 40, base.z, Dims.SKY_PORTAL, 24).is_empty(): return "found a rift 40 blocks away"
	if not Portals.find_near(world, base.x, base.z, Dims.EMBER_PORTAL, 24).is_empty(): return "found an ember portal"
	_clear()
	var g := base + Vector3i(0, 2, 0)
	var b := Portals.build(world, g, Dims.BASALT, Dims.EMBER_PORTAL, Dims.OVER)
	if b.pos != g or int(b.axis) != 0: return "build returned %s" % b
	if _count(Dims.EMBER_PORTAL) != 6: return "built portal has %d blocks" % _count(Dims.EMBER_PORTAL)
	if _count(Dims.BASALT) != 14: return "built frame has %d blocks" % _count(Dims.BASALT)
	if Blocks.solid[world.get_block(g.x, g.y - 1, g.z + 2)] == 0: return "no landing in front"
	if world.get_block(g.x, g.y, g.z + 1) != Blocks.AIR or world.get_block(g.x, g.y + 1, g.z + 1) != Blocks.AIR: return "no room to step out"
	return ""

func test_arrival_ground() -> String:
	_clear()
	var p := Portals.arrival_ground(world, base.x, base.z, Dims.OVER)
	var below := world.get_block(p.x, p.y - 1, p.z)
	if Blocks.solid[below] == 0 or below == Blocks.LAVA or Items.is_leaves(below): return "arrival on %s" % Data.blocks[below].name
	for k in 3:
		if world.get_block(p.x, p.y + k, p.z) != Blocks.AIR: return "no headroom at %s" % p
	return ""

func test_mesher_portal_layer() -> String:
	_clear()
	_frame(base, 2, 3, Dims.BASALT, 0)
	Portals.light(world, base + Vector3i(0, -1, 0), Vector3i(0, 1, 0), Dims.BASALT, Dims.EMBER_PORTAL)
	var nine := []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			nine.append(world.get_chunk((base.x >> 4) + dx, (base.z >> 4) + dz))
	var out := ChunkMesher.new(nine).build()
	if out.size() != 4: return "mesher returned %d layers" % out.size()
	if out[3] == null: return "no portal layer"
	var quads: int = (out[3][Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 4
	# a 2×3 sheet: front and back faces of 6 cells, no faces between neighbouring portal cells
	if quads != 12: return "portal layer has %d quads, expected 12" % quads
	return ""
