class_name Tide
extends Node3D
## Water that rises and drains on command in one round chamber: the Mire Warden's flooded hall
## (docs/design/MIRE-WARDEN.md). The normal water simulation can't do this: two sources make a new one, so a drain would
## refill itself, and each layer would wake hundreds of blocks. So while a Tide holds a chamber the simulation leaves
## the water in it alone (WorldSim.still).
##
## What you see is one smooth sheet of water, the shape of the chamber, that glides up and down (with a dip at the crack
## while it drains). The real blocks follow a whole layer at a time, hidden under it: changing a few each tick kept nine
## chunks redrawing without a break, each up to 0.8 s behind the others.
##
##   var tide := Tide.new(); add_child(tide); tide.setup(world, sim)
##   tide.hold(centre, radius, height)   # centre: the middle cell of the lowest layer of air. The chamber must be sealed
##   tide.rise(3, 6.0)                   # 3 more layers over 6 s; done -> "risen"
##   tide.drain(crack, 8.0)              # down to nothing; done -> "drained", and it lets go of the chamber
##   tide.wet(feet)                      # is a body with its feet here in the water you see?
##
## Blocks you place stay, and keep the water out; one you break under the water line fills up again. Torches and plants
## wash off, lava turns to basalt. A chamber saved mid-fight still has its water when it loads: call hold(), then
## drain(centre, 1.0) (has_water() tells you whether it's needed).

signal risen
signal drained

const REFILL := 0.25          # seconds until a block broken under the water line is water again
const LEAD := 0.6             # draining, a layer's blocks go this long before the sheet gets there: time to redraw them
const LIFT := 0.02            # the sheet sits this far over the blocks' own surface
const DIP := 0.9              # how deep the dip at the crack is
const DIP_R := 3.2            # and how wide

var world: VoxelWorld
var sim: WorldSim
var centre := Vector3i.ZERO
var radius := 0
var height := 0
var level := 0                # full layers of water blocks now (0 dry .. height)
var target := 0               # where it's going
var held := false
var draining := false

var _line := 0.0              # the water line you see, in layers (moves smoothly)
var _speed := 0.0             # layers a second
var _moving := false
var _cols: Array[Vector2i] = []
var _refills: Array = []      # [seconds left, cell]
var _late: Array[Vector3i] = []          # water you emptied in here: it goes with the rest
var _own := false             # the change being announced is this Tide's own
var _sheet: MeshInstance3D
var _full := 1.0              # how high still water stands in its block

func setup(w: VoxelWorld, s: WorldSim) -> void:
	world = w
	sim = s
	_full = Blocks.fluid_height(Blocks.WATER, 0)
	_sheet = MeshInstance3D.new()
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.visible = false
	add_child(_sheet)
	Events.on("block_changed", _on_block_changed)

func _exit_tree() -> void:
	Events.off("block_changed", _on_block_changed)
	let_go()

func hold(c: Vector3i, r: int, h: int) -> void:
	let_go()
	centre = c
	radius = r
	height = h
	level = 0
	target = 0
	_line = 0.0
	_cols.clear()
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dz * dz <= r * r:
				_cols.append(Vector2i(c.x + dx, c.z + dz))
	held = true
	if sim != null:
		sim.still.append(self)

## gives the chamber back to the normal water simulation (drain first, or what's left starts to flow)
func let_go() -> void:
	if sim != null:
		sim.still.erase(self)
	held = false
	draining = false
	_moving = false
	_refills.clear()
	_late.clear()
	if _sheet != null:
		_sheet.visible = false

## is this cell in the chamber?
func has(p: Vector3i) -> bool:
	if not held or p.y < centre.y or p.y >= centre.y + height:
		return false
	var dx := p.x - centre.x
	var dz := p.z - centre.z
	return dx * dx + dz * dz <= radius * radius

func busy() -> bool:
	return _moving

## the height of the water you see
func surface() -> float:
	return centre.y + maxf(0.0, _line - (1.0 - _full))

## is a body with its feet here in the water you see? (in a hole one deep in the floor the rest of you is still in it)
func wet(feet: Vector3) -> bool:
	return has(Vector3i(floori(feet.x), centre.y, floori(feet.z))) and feet.y > centre.y - 1.1 and feet.y < surface() - 0.05

func has_water() -> bool:
	for p in _cols:
		for y in height:
			if world.get_block(p.x, centre.y + y, p.y) == Blocks.WATER:
				return true
	return false

func rise(layers: int, seconds: float) -> void:
	if not held or draining:
		return
	var to := mini(target + layers, height)
	if to <= target:
		return
	target = to
	_speed = layers / maxf(seconds, 0.05)
	_moving = true
	_draw_sheet(Vector3i.ZERO, 0.0)

## empties the chamber; the sheet dips at the crack (a cell on the floor)
func drain(crack: Vector3i, seconds: float) -> void:
	if not held:
		return
	# as deep as it can be: what we raised, or all of it when we didn't raise it (a saved flood)
	if level == 0 and _line <= 0.0:
		level = height
		_line = height
	level = maxi(level, ceili(_line))
	draining = true
	target = 0
	_refills.clear()
	_speed = maxf(_line, 0.1) / maxf(seconds, 0.05)
	_moving = true
	_draw_sheet(crack, DIP)

# ── every tick ──
func _physics_process(dt: float) -> void:
	if held and Game.simulating():
		tick(dt)

## advances the water; returns how many blocks it set
func tick(dt: float) -> int:
	if not held:
		return 0
	var n := 0
	_own = true
	for i in range(_refills.size() - 1, -1, -1):
		_refills[i][0] -= dt
		if _refills[i][0] <= 0.0:
			var c: Vector3i = _refills[i][1]
			_refills.remove_at(i)
			if _washes(c) and world.set_block(c.x, c.y, c.z, Blocks.WATER):
				n += 1
	if _moving:
		_line = move_toward(_line, target, _speed * dt)
		if draining:
			# one layer a tick at most
			if level > 0 and _line - LEAD * _speed <= level - 1 + 0.001:
				level -= 1
				n += _layer(level, false)
		elif level < target and _line >= level + 1 - 0.001:
			n += _layer(level, true)
			level += 1
		_place_sheet()
		if level == target and is_equal_approx(_line, target):
			_moving = false
			_own = false
			_arrive()
	_own = false
	return n

func _arrive() -> void:
	if not draining:
		risen.emit()
		return
	_own = true
	for p in _late:
		if world.get_block(p.x, p.y, p.z) == Blocks.WATER:
			world.set_block(p.x, p.y, p.z, Blocks.AIR)
	_own = false
	let_go()
	drained.emit()

## fills or empties one layer's blocks, all at once
func _layer(i: int, fill: bool) -> int:
	var cells: Array[Vector3i] = []
	for c in _cols:
		var p := Vector3i(c.x, centre.y + i, c.y)
		if fill:
			if _washes(p):
				cells.append(p)
		elif world.get_block(p.x, p.y, p.z) == Blocks.WATER:
			cells.append(p)
	return world.fill(cells, Blocks.WATER if fill else Blocks.AIR)

## can this cell fill with water? (what stands there washes off; lava turns to stone)
func _washes(p: Vector3i) -> bool:
	var id := world.get_block(p.x, p.y, p.z)
	if id == Blocks.AIR or id == Blocks.WATER:
		return true
	if id == Blocks.LAVA:
		world.set_block(p.x, p.y, p.z, 61)      # basalt
		return false
	if Blocks.passable[id] == 0:
		return false
	if sim != null:
		sim._drop_block(p, id, world.get_meta_at(p.x, p.y, p.z))
	return true

func _on_block_changed(d: Dictionary) -> void:
	if _own or not held:
		return
	var p: Vector3i = d.pos
	if int(d.id) == Blocks.WATER:
		if has(p):
			_late.append(p)
	elif not draining and Blocks.passable[int(d.id)] == 1 and has(p) and p.y < centre.y + level:
		_refills.append([REFILL, p])

# ── the sheet ──
## the chamber's floor plan as water, with a dip at the crack. It wears the world's own water material, lit by the
## block light around it (what the chunks bake in, read at a few points)
func _draw_sheet(crack: Vector3i, dip: float) -> void:
	if world._materials.size() < 3:
		return
	var tile: int = Blocks.tex[Blocks.WATER * 4]
	var u0 := ((tile % 16) * 64 + 16.5) / 1024.0
	var v0 := ((tile / 16) * 64 + 16.5) / 1024.0
	var y := clampi(centre.y + ceili(_line), centre.y, centre.y + height - 1)
	var lx := PackedFloat32Array()
	var lz := PackedFloat32Array()
	var ll := PackedFloat32Array()
	for k in 5:
		var a := k * TAU / 4.0 + 0.4
		var r := 0.0 if k == 4 else radius * 0.75
		var q := Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
		lx.append(q.x)
		lz.append(q.y)
		ll.append(MobLight.block(world, centre.x + q.x, y, centre.z + q.y) / 15.0)
	# light and dip at every corner of the floor plan, once
	var w := radius * 2 + 2
	var light := PackedFloat32Array()
	var sink := PackedFloat32Array()
	light.resize(w * w)
	sink.resize(w * w)
	var kx := crack.x - centre.x + 0.5
	var kz := crack.z - centre.z + 0.5
	for gz in w:
		for gx in w:
			var x := float(gx - radius)
			var z := float(gz - radius)
			var sum := 0.0
			var weight := 0.0
			for k in 5:
				var f := 1.0 / (4.0 + (x - lx[k]) * (x - lx[k]) + (z - lz[k]) * (z - lz[k]))
				sum += f * ll[k]
				weight += f
			light[gz * w + gx] = sum / weight
			if dip > 0.0:
				sink[gz * w + gx] = -dip * exp(-((x - kx) * (x - kx) + (z - kz) * (z - kz)) / (DIP_R * DIP_R))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	var u1 := u0 + 31.0 / 1024.0
	var v1 := v0 + 31.0 / 1024.0
	var tile_uv := PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)])
	for c in _cols:
		var x := c.x - centre.x
		var z := c.y - centre.z
		var g := (z + radius) * w + x + radius
		var b := verts.size()
		verts.append_array([Vector3(x, sink[g], z), Vector3(x + 1, sink[g + 1], z), Vector3(x + 1, sink[g + w + 1], z + 1), Vector3(x, sink[g + w], z + 1)])
		uv2s.append_array([Vector2(0, light[g]), Vector2(0, light[g + 1]), Vector2(0, light[g + w + 1]), Vector2(0, light[g + w])])
		uvs.append_array(tile_uv)
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	colors.resize(verts.size())
	colors.fill(Color.WHITE)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_sheet.mesh = mesh
	_sheet.material_override = world._materials[2]
	_place_sheet()

func _place_sheet() -> void:
	_sheet.visible = _line > 0.02
	_sheet.position = Vector3(centre.x, surface() + LIFT, centre.z)
