class_name Ghost
extends Node3D
## What a blueprint looks like in the world (world/works.gd, player/surveyor.gd): its ghost, drawn in ink, where something is still
## to come; four stakes and a string where it's pegged out; the scaffold round it as it grows; the blocks a builder hands up, and
## the bubble over their head while they wait for something. It only draws: nothing here can be bumped into.

const FAR := 56.0                        # a ghost is seen from this near
const RAIL := 0.95
const HAND := 0.38                       # how big a block is in the builder's hand

static var _atlas: Texture2D

var world: VoxelWorld
var player: Player
var with_quill := false                  # you hold the quill: the ghosts show
var _sites := {}                         # site id -> {"stakes", "scaffold", "ghost": Drawn, "high", "wood"}
var _aim: Drawn
var _bad: MeshInstance3D
var _bad_key := []
var _frame: MeshInstance3D
var _frame_key := []
var _flying: Array = []                  # [node, from, to, 0..1]
var _bubble: Node3D
var _bubble_icon: MeshInstance3D
var _bubble_id := 0
var _wood_t := 0.0

static func atlas() -> Texture2D:
	if _atlas == null: _atlas = load(Blocks.ATLAS)
	return _atlas

static func ink(strength := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/ghost.gdshader")
	m.set_shader_parameter("atlas", atlas())
	m.set_shader_parameter("strength", strength)
	m.render_priority = 1
	return m

static func wood(light := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://entities/drop_item.gdshader")
	m.set_shader_parameter("atlas", atlas())
	m.set_shader_parameter("light_level", light)
	return m

# ── meshes ──
class Sketch:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	const SHADE := [0.8, 0.8, 1.0, 0.5, 0.65, 0.65]
	const GRASS := Color(0.55, 0.78, 0.36)

	## a box with a tile on every side (tiles: one for each face). Each side shows as much of the tile as it is long.
	## faces: which of the six to draw
	func box(lo: Vector3, hi: Vector3, tiles: PackedInt32Array, tone := Color.WHITE, faces := 63, tint := 0) -> void:
		for f in 6:
			if faces & (1 << f) == 0: continue
			var r := DropManager._tile_rect(tiles[f])
			var c: Color = tone * SHADE[f]
			if tint == 2 or (tint == 1 and f == 2): c *= GRASS
			c.a = 1.0
			var pts := []
			var uvs := []
			for k in 4:
				var e: Array = ChunkMesher.corner(f, k)
				var q := lo + (hi - lo) * Vector3(e[0], e[1], e[2])
				pts.append(q)
				var l := Vector3(fposmod(lo.x, 1.0), fposmod(lo.y, 1.0), fposmod(lo.z, 1.0)) + (hi - lo) * Vector3(e[0], e[1], e[2])
				l = l.clamp(Vector3.ZERO, Vector3.ONE)
				var u := Vector2.ZERO
				match f:
					0: u = Vector2(1.0 - l.z, 1.0 - l.y)
					1: u = Vector2(l.z, 1.0 - l.y)
					2, 3: u = Vector2(l.x, l.z)
					4: u = Vector2(l.x, 1.0 - l.y)
					5: u = Vector2(1.0 - l.x, 1.0 - l.y)
				uvs.append(r.position + u * r.size)
			for k in [0, 2, 1, 0, 3, 2]:
				v.append(pts[k])
				uv.append(uvs[k])
				uv2.append([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)][k])
				col.append(c)

	## a thin beam from one place to another
	func beam(a: Vector3, b: Vector3, thick: float, tile: int, tone := Color.WHITE) -> void:
		var r := DropManager._tile_rect(tile)
		var along := (b - a).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized() * thick * 0.5
		var up := along.cross(side).normalized() * thick * 0.5
		var ring := [side + up, side - up, -side - up, -side + up]
		var len := minf(1.0, a.distance_to(b))
		for i in 4:
			var p: Vector3 = ring[i]
			var q: Vector3 = ring[(i + 1) % 4]
			var c := tone * clampf(0.72 + (p + q).normalized().y * 0.28, 0.5, 1.0)
			c.a = 1.0
			var pts := [a + p, b + p, b + q, a + q]
			var uvs := [Vector2(0.1, 0), Vector2(0.1, len), Vector2(0.35, len), Vector2(0.35, 0)]
			for k in [0, 1, 2, 0, 2, 3]:
				v.append(pts[k])
				uv.append(r.position + uvs[k] * r.size)
				uv2.append(Vector2(0.5, 0.5))
				col.append(c)

	func done() -> ArrayMesh:
		var m := ArrayMesh.new()
		if v.is_empty(): return m
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = col
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m

static func _all(tile: int) -> PackedInt32Array:
	return PackedInt32Array([tile, tile, tile, tile, tile, tile])

static var _cube := PackedVector3Array()                # 6 faces, 6 corners each
static var _cube_uv := PackedVector2Array()
static var _cube_uv2 := PackedVector2Array()

static func _cut_cube() -> void:
	var s := Sketch.new()
	s.box(Vector3.ZERO, Vector3.ONE, _all(0))
	var r := DropManager._tile_rect(0)
	_cube = s.v
	_cube_uv2 = s.uv2
	for u in s.uv: _cube_uv.append((u - r.position) / r.size)

## a blueprint's blocks from layer y0 up to y1; only: 1 for each cell to draw (empty: all of them)
static func mesh_of(p: Blueprint, only := PackedByteArray(), y0 := 0, y1 := 999) -> ArrayMesh:
	if _cube.is_empty(): _cut_cube()
	var s := Sketch.new()
	var a := p.size.x * p.size.z
	var step := PackedInt32Array([1, -1, a, -a, p.size.x, -p.size.x])
	var size := p.size
	var ids := p.ids
	var part := not only.is_empty()
	var looks := {}                                        # id, meta -> [where its six tiles are, their shades]
	var tile_size := DropManager._tile_rect(0).size
	for i in range(y0 * a, mini(y1 * a, ids.size())):
		var id := ids[i]
		if id == Blocks.AIR or id == Blueprint.KEEP or (part and only[i] == 0): continue
		var c := p.cell(i)
		var m := p.metas[i]
		if Blocks.model[id] != Blocks.M_CUBE:
			var b := Blocks.box_of(id, m)
			var tiles := PackedInt32Array()
			for f in 6: tiles.append(_door_tile(m) if id == Blocks.DOOR else Blocks.face_tile(id, f, m))
			s.box(Vector3(c) + Vector3(b[0], b[1], b[2]), Vector3(c) + Vector3(b[3], b[4], b[5]), tiles, Color.WHITE, 63, Blocks.tint[id])
			continue
		var key := id | (m << 8)
		if not looks.has(key):
			var at := PackedVector2Array()
			var shades := PackedColorArray()
			for f in 6:
				at.append(DropManager._tile_rect(Blocks.face_tile(id, f, m)).position)
				var tone := Color(Sketch.SHADE[f], Sketch.SHADE[f], Sketch.SHADE[f])
				if Blocks.tint[id] == 2 or (Blocks.tint[id] == 1 and f == 2): tone *= Sketch.GRASS
				shades.append(tone)
			looks[key] = [at, shades]
		var tile_at: PackedVector2Array = looks[key][0]
		var shade: PackedColorArray = looks[key][1]
		var corner := Vector3(c)
		for f in 6:
			var edge := c.x == size.x - 1 if f == 0 else (c.x == 0 if f == 1 else (c.y == size.y - 1 if f == 2 else (c.y == 0 if f == 3 else (c.z == size.z - 1 if f == 4 else c.z == 0))))
			if not edge:
				var j := i + step[f]
				var o := ids[j]
				if o != Blueprint.KEEP and o != Blocks.AIR and (not part or only[j] == 1) and Blocks.opaque[o] == 1 and Blocks.model[o] == Blocks.M_CUBE: continue
			var tone := shade[f]
			var from := tile_at[f]
			for k in range(f * 6, f * 6 + 6):
				s.v.append(corner + _cube[k])
				s.uv.append(from + _cube_uv[k] * tile_size)
				s.uv2.append(_cube_uv2[k])
				s.col.append(tone)
	return s.done()

## the ghost of one blueprint, a mesh for each of its layers: a big one is drawn over a few frames, and only what changed anew
class Drawn extends Node3D:
	var plan: Blueprint = null
	var layers: Array[MeshInstance3D] = []
	var mat: ShaderMaterial = _first(Ghost.ink())
	var _seen: Array = []                       # layer -> which of its cells are drawn (null: not yet)
	var _only := PackedByteArray()
	var _y := 0

	## the pass before the ink: what's in front hides what's behind
	static func _first(after: ShaderMaterial) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = load("res://world/ghost_depth.gdshader")
		m.set_shader_parameter("atlas", Ghost.atlas())
		m.next_pass = after
		return m

	func draw(p: Blueprint) -> void:
		if p == plan: return
		plan = p
		_y = 0
		_seen.clear()
		_only.resize(p.ids.size())
		_only.fill(1)
		for n in layers: n.queue_free()
		layers.clear()
		for y in p.size.y:
			var n := MeshInstance3D.new()
			n.material_override = mat
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(n)
			layers.append(n)
			_seen.append(null)

	## looks at the next layers and draws those that changed. there: which cells are still to come (none given: all of them)
	func go_on(there := Callable(), looks := 3) -> void:
		var a := plan.size.x * plan.size.z
		for n in looks:
			var now := PackedByteArray()
			if there.is_valid():
				now.resize(a)
				for i in a: now[i] = int(there.call(_y * a + i))
			else: now = _only.slice(_y * a, (_y + 1) * a)
			if _seen[_y] == null or _seen[_y] != now:
				for i in a: _only[_y * a + i] = now[i]
				for y in [_y - 1, _y + 1]:                 # (the sides they turn to each other)
					if y >= 0 and y < plan.size.y and _seen[y] != null and _seen[_y] != null: _seen[y] = PackedByteArray()
				_seen[_y] = now
				layers[_y].mesh = Ghost.mesh_of(plan, _only, _y, _y + 1)
				_y = (_y + 1) % plan.size.y
				return
			_y = (_y + 1) % plan.size.y

static func _door_tile(m: int) -> int:
	return 81 if m & Blocks.DOOR_TOP else 80      # (as chunk_mesher.gd)

## twelve thin bars round a box
static func frame_mesh(size: Vector3, thick := 0.035) -> ArrayMesh:
	var s := Sketch.new()
	var t := _all(Blocks.tex[Blocks.PLANKS * 4])
	for axis in 3:
		for a in 2:
			for b in 2:
				var lo := Vector3.ZERO
				lo[(axis + 1) % 3] = size[(axis + 1) % 3] * a
				lo[(axis + 2) % 3] = size[(axis + 2) % 3] * b
				var hi := lo
				hi[axis] = size[axis]
				s.box(lo - Vector3.ONE * thick, hi + Vector3.ONE * thick, t)
	return s.done()

## four stakes and a string between them
static func stakes_mesh(size: Vector3i, grounds: Array) -> ArrayMesh:
	var s := Sketch.new()
	var log := Blocks.tex[Blocks.LOG * 4 + 1]
	var tops := []
	for k in 4:
		var x := -0.12 if k in [0, 3] else size.x + 0.12
		var z := -0.12 if k < 2 else size.z + 0.12
		var y: float = grounds[k]
		s.box(Vector3(x - 0.06, y - 0.3, z - 0.06), Vector3(x + 0.06, y + 0.62, z + 0.06), PackedInt32Array([log, log, Blocks.tex[Blocks.LOG * 4], log, log, log]))
		tops.append(Vector3(x, y + 0.5, z))
	for k in 4: s.beam(tops[k], tops[(k + 1) % 4], 0.03, Blocks.tex[Blocks.SAND * 4], Color(1.0, 0.96, 0.84))
	return s.done()

## the scaffold up to its highest floor. ground(x, z): how high the ground is, in the site's own measure
static func scaffold_mesh(site: Works.Site, ground: Callable) -> ArrayMesh:
	var s := Sketch.new()
	var log := Blocks.tex[Blocks.LOG * 4 + 1]
	var plank := Blocks.tex[Blocks.PLANKS * 4]
	var o := Works.Site.OFF + 0.42                    # its outer edge, from the walls
	var sx := float(site.plan.size.x)
	var sz := float(site.plan.size.z)
	var top := site.plan.sink + 2.0 * site.high
	var posts: Array[Vector2] = []
	for e: Array in [[Vector2(-o, -o), Vector2(sx + o, -o)], [Vector2(sx + o, -o), Vector2(sx + o, sz + o)], [Vector2(sx + o, sz + o), Vector2(-o, sz + o)], [Vector2(-o, sz + o), Vector2(-o, -o)]]:
		var n := maxi(1, roundi((e[1] - e[0]).length() / 3.6))
		for i in n: posts.append((e[0] as Vector2).lerp(e[1], float(i) / n))
	for i in posts.size():
		var p := posts[i]
		var y: float = ground.call(p.x, p.y)
		s.box(Vector3(p.x - 0.07, y - 0.2, p.y - 0.07), Vector3(p.x + 0.07, top + RAIL + 0.08, p.y + 0.07), PackedInt32Array([log, log, Blocks.tex[Blocks.LOG * 4], log, log, log]))
		var q := posts[(i + 1) % posts.size()]
		var a := Vector3(p.x, 0, p.y)
		var b := Vector3(q.x, 0, q.y)
		for k in range(1, site.high + 1):
			var h := site.plan.sink + 2.0 * k
			if k == site.high: s.beam(a + Vector3(0, h + RAIL, 0), b + Vector3(0, h + RAIL, 0), 0.07, plank)
			if (i + k) % 2 == 0: s.beam(a + Vector3(0, h - 1.95, 0), b + Vector3(0, h - 0.1, 0), 0.06, plank, Color(0.86, 0.82, 0.76))
	var i0 := Works.Site.OFF - 0.46                  # its inner edge
	for k in range(1, site.high + 1):
		var h := site.plan.sink + 2.0 * k
		var t := _all(plank)
		# (one board after the other, so that the grain runs on)
		var x := -o
		while x < sx + o - 0.01:
			var to := minf(sx + o, floorf(x + 1.0001))
			if x < -o + 0.7:                              # the hole the ladder comes up through
				s.box(Vector3(x + 0.62, h - 0.09, -o), Vector3(maxf(to, x + 0.62), h, -i0), t)
			else: s.box(Vector3(x, h - 0.09, -o), Vector3(to, h, -i0), t)
			s.box(Vector3(x, h - 0.09, sz + i0), Vector3(to, h, sz + o), t)
			x = to
		var z := -i0
		while z < sz + i0 - 0.01:
			var to := minf(sz + i0, floorf(z + 1.0001))
			s.box(Vector3(-o, h - 0.09, z), Vector3(-i0, h, to), t)
			s.box(Vector3(sx + i0, h - 0.09, z), Vector3(sx + o, h, to), t)
			z = to
	# the ladder, at the corner everything starts from
	var ly: float = ground.call(-Works.Site.OFF, -Works.Site.OFF)
	for sidex in [-0.24, 0.24]:
		s.beam(Vector3(-Works.Site.OFF + sidex, ly, -o + 0.04), Vector3(-Works.Site.OFF + sidex, top + 0.5, -o + 0.04), 0.06, plank)
	var r := ly + 0.3
	while r < top + 0.4:
		s.beam(Vector3(-Works.Site.OFF - 0.24, r, -o + 0.04), Vector3(-Works.Site.OFF + 0.24, r, -o + 0.04), 0.05, plank)
		r += 0.36
	return s.done()

func _init(w: VoxelWorld = null, p: Player = null) -> void:
	name = "Ghost"
	world = w
	player = p

func _node(mesh: Mesh, mat: Material, shadow := false) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

# ── the sites ──
func _ground_in(s: Works.Site, x: float, z: float) -> float:
	var y := Spawner.ground_y(world, s.at.x + floori(x), s.at.z + floori(z)) + 1.0 - s.at.y
	return clampf(y, s.plan.sink - 4.0, s.plan.sink + 6.0)

func show_sites(works: Works, dt: float) -> void:
	_wood_t -= dt
	var seen := {}
	var waiting: Villager = null
	var want := 0
	for s: Works.Site in works.sites if works.here else [] as Array[Works.Site]:      # (they stand in the Overworld)
		var d := Vector2(s.at.x + s.plan.size.x * 0.5 - player.position.x, s.at.z + s.plan.size.z * 0.5 - player.position.z).length() if player != null else 0.0
		if d > 140.0: continue
		seen[s.id] = true
		if not _sites.has(s.id): _sites[s.id] = {"stakes": null, "scaffold": null, "ghost": null, "high": -1, "wood": wood()}
		var n: Dictionary = _sites[s.id]
		if n.stakes == null and works._ready_at(s.plan, s.at):
			var g := []
			for c: Array in [[-0.5, -0.5], [s.plan.size.x + 0.5, -0.5], [s.plan.size.x + 0.5, s.plan.size.z + 0.5], [-0.5, s.plan.size.z + 0.5]]: g.append(_ground_in(s, c[0], c[1]))
			n.stakes = _node(stakes_mesh(s.plan.size, g), n.wood)
			n.stakes.position = Vector3(s.at)
		if s.high > 0 and n.high != s.high and works._ready_at(s.plan, s.at):
			n.high = s.high
			if n.scaffold != null: n.scaffold.queue_free()
			n.scaffold = _node(scaffold_mesh(s, func(x: float, z: float) -> float: return _ground_in(s, x, z)), n.wood, true)
			n.scaffold.position = Vector3(s.at)
			Events.emit_event("sfx", {"name": "place", "mat": "wood", "pos": Vector3(s.at) + Vector3(0, 2.0 * s.high, 0), "pitch": 0.8})
		if _wood_t <= 0.0:
			var l := world.approx_light(Vector3(s.at) + Vector3(-0.5, s.plan.sink + 2.0 * s.high + 0.6, -0.5))
			n.wood.set_shader_parameter("light_level", 0.8 * maxf(0.06, maxf(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0)))
		var ghost_on := with_quill and d < FAR
		if ghost_on:
			if n.ghost == null:
				n.ghost = Drawn.new()
				add_child(n.ghost)
				n.ghost.position = Vector3(s.at)
			n.ghost.draw(s.plan)
			n.ghost.go_on(func(i: int) -> bool: return s.plan.ids[i] != Blocks.AIR and works.state(s, i) != 0, 1)
		if n.ghost != null: n.ghost.visible = ghost_on
		var m = s.man.get_ref() if s.man != null else null
		if m != null and is_instance_valid(m) and m.job != null and m.job.up and m.job.waits() and d < 40.0 and Works.working_hours(works.today):
			waiting = m
			want = int(s.lacks.keys()[0])
	if _wood_t <= 0.0: _wood_t = 0.6
	for id: int in _sites.keys():
		if not seen.has(id): _drop(id, false)
	_say(waiting, want)
	_fly(dt)

func gone(s: Works.Site, done: bool) -> void:
	if _sites.has(s.id): _drop(s.id, done)

func _drop(id: int, slowly: bool) -> void:
	var n: Dictionary = _sites[id]
	_sites.erase(id)
	for k in ["stakes", "scaffold", "ghost"]:
		if n[k] == null: continue
		var node: Node3D = n[k]
		if slowly and k == "scaffold" and is_inside_tree():
			var tw := create_tween()                  # taken down from the top
			tw.tween_property(node, "scale:y", 0.02, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(node.queue_free)
		else: node.queue_free()

# ── what you aim at with the quill ──
## the ghost of a blueprint at a place, with the blocks that are in its way in red; null puts it away
func aim(p: Blueprint, at: Vector3i, bad: Array[Vector3i], ok: bool) -> void:
	if p == null:
		if _aim != null: _aim.visible = false
		if _bad != null: _bad.visible = false
		return
	if _aim == null:
		_aim = Drawn.new()
		add_child(_aim)
	_aim.draw(p)
	_aim.go_on()
	var mat: ShaderMaterial = _aim.mat.next_pass
	_aim.visible = true
	_aim.position = Vector3(at)
	mat.set_shader_parameter("ink", Color(0.72, 0.90, 1.0) if ok else Color(1.0, 0.52, 0.40))
	mat.set_shader_parameter("wash", Color(0.30, 0.52, 0.72) if ok else Color(0.62, 0.30, 0.24))
	if _bad == null:
		_bad = _node(null, ink())
		(_bad.material_override as ShaderMaterial).set_shader_parameter("ink", Color(1.0, 0.25, 0.15))
		(_bad.material_override as ShaderMaterial).set_shader_parameter("wash", Color(0.85, 0.12, 0.08))
	_bad.visible = not bad.is_empty()
	if bad != _bad_key:
		_bad_key = bad.duplicate()
		var s := Sketch.new()
		for q in bad.slice(0, 400): s.box(Vector3(q) - Vector3.ONE * 0.02, Vector3(q) + Vector3.ONE * 1.02, _all(Blocks.tex[Blocks.SAND * 4]))
		_bad.mesh = s.done()

## the box between two corners; size 0 puts it away
func frame(lo: Vector3i, size: Vector3i, ok := true) -> void:
	if size == Vector3i.ZERO:
		if _frame != null: _frame.visible = false
		return
	if _frame == null: _frame = _node(null, ink())
	_frame.visible = true
	_frame.position = Vector3(lo)
	(_frame.material_override as ShaderMaterial).set_shader_parameter("wash", Color(0.72, 0.90, 1.0) if ok else Color(1.0, 0.35, 0.25))
	if [size] != _frame_key:
		_frame_key = [size]
		_frame.mesh = frame_mesh(Vector3(size))

# ── the builder ──
## a block on its way from the builder's hand to its place
func toss(s: Works.Site, i: int, from: Vector3) -> void:
	if s.step == Works.CLEAR or player == null or from.distance_to(player.position) > 40.0: return
	var id := Blueprint.takes(s.plan.ids[i], s.plan.metas[i])
	if id <= 0: return
	var n := _node(ItemMesh.for_item(id), wood((_sites[s.id].wood as ShaderMaterial).get_shader_parameter("light_level") if _sites.has(s.id) else 1.0))
	n.scale = Vector3.ONE * HAND
	n.position = from
	_flying.append([n, from, Vector3(s.at + s.plan.cell(i)) + Vector3(0.5, 0.3, 0.5), 0.0])

func _fly(dt: float) -> void:
	for f: Array in _flying.duplicate():
		f[3] += dt / 0.24
		if f[3] >= 1.0:
			f[0].queue_free()
			_flying.erase(f)
			continue
		f[0].position = (f[1] as Vector3).lerp(f[2], f[3]) + Vector3(0, sin(f[3] * PI) * 0.45, 0)
		f[0].scale = Vector3.ONE * lerpf(HAND, 0.9, f[3] * f[3])
		f[0].rotation.y = f[3] * 2.0

## the bubble over somebody's head, with what they are out of
func _say(v: Villager, id: int) -> void:
	if v == null:
		if _bubble != null: _bubble.visible = false
		return
	if _bubble == null:
		_bubble = Node3D.new()
		add_child(_bubble)
		_bubble.add_child(_card(_paper(), 0.76, 0))
		_bubble_icon = _card(null, 0.44, 1)
		_bubble_icon.position.y = 0.07
		_bubble.add_child(_bubble_icon)
	_bubble.visible = true
	_bubble.position = v.body.pos + Vector3(0, v.body.height + 0.55 + sin(Time.get_ticks_msec() * 0.003) * 0.03, 0)
	if id != _bubble_id:
		_bubble_id = id
		var r := DropManager._tile_rect(Data.icon_tile(id) if ItemMesh.is_flat(id) else Blocks.tex[id * 4 + 1])
		var mat: StandardMaterial3D = _bubble_icon.material_override
		mat.albedo_texture = atlas()
		mat.uv1_offset = Vector3(r.position.x, r.position.y, 0)
		mat.uv1_scale = Vector3(r.size.x, r.size.y, 1)

static func _card(tex: Texture2D, size: float, order: int) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.albedo_texture = tex
	m.render_priority = order
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

## a dark tag with a pale edge and a tail, 24 x 24 (glass has to show on it too)
static func _paper() -> Texture2D:
	var im := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var inside := x >= 1 and x <= 22 and y >= 1 and y <= 18 and not ((x < 3 or x > 20) and (y < 3 or y > 16))
			var tail := y > 18 and y < 23 and absi(x - 11) <= 22 - y
			if not inside and not tail: continue
			var edge := inside and (x == 1 or x == 22 or y == 1 or (y == 18 and absi(x - 11) > 3) or ((x == 2 or x == 3 or x == 20 or x == 21) and (y == 2 or y == 17)) and (x < 3 or x > 20)) or (tail and absi(x - 11) >= 22 - y)
			im.set_pixel(x, y, Color(0.72, 0.67, 0.55) if edge else Color(0.17, 0.155, 0.135))
	return ImageTexture.create_from_image(im)
