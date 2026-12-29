class_name Arrow
extends Node3D
## An arrow in flight (ported from legacy-web/game/js/17_game.js shootArrow / updateArrows): falls in an arc,
## points along its velocity, sticks into the first solid block it meets (with a little quiver) and
## disappears after a while. owner "mob" arrows hurt the player (player_damage); owner "player" arrows
## (the bow, stage 3) hurt mobs through MobManager.hit.
## MobManager owns and ticks arrows: MobManager.shoot_arrow / launch_arrow create them.

const GRAVITY := 20.0
const LIFE := 30.0
const STUCK_LIFE := 20.0
const SUBSTEPS := 3
const WIND_ON_IT := 2.2        # a gale carries it two blocks aside in a long shot, an ordinary day's wind hardly at all

static var _made := {}
const OFF_BOW := 9.0             # blocks until it's seen where it is

var owner_kind := "mob"
var dmg := 3.0
var vel := Vector3.ZERO
var _open := -1
var pos := Vector3.ZERO
var life := LIFE
var stuck := false
var gone := false
var _prev := Vector3.ZERO
var _quiver := 0.0
var _mi: MeshInstance3D
var _aside := Vector3.ZERO
var _start := Vector3.ZERO

func _init(p: Vector3, v: Vector3, owner: String, damage: float) -> void:
	pos = p; _prev = p; vel = v
	owner_kind = owner
	dmg = damage
	_mi = MeshInstance3D.new()
	_mi.mesh = mesh(owner == "mob")
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_mi)
	position = p
	_orient(v)

func _ready() -> void:
	_seen()

## the arrow that lies on the bow (BowModel), its end behind the middle; drawn stouter than life, to be seen from afar
const GIRTH := 3.8
const END := -0.38
## one that comes at you has a broader head and feathers, and paler, or it is hardly seen from in front (Mike's measuring)
static func mesh(at_you := false) -> ArrayMesh:
	var what := "arrow_foe" if at_you else "arrow"
	if not _made.has(what):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 1.0
		# (the bow's faces are wound the other way round: turned, so that the sun falls on the side it falls on)
		var a: Array = BowModel.mesh(what).surface_get_arrays(0)
		var at: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
		for k in range(0, at.size(), 3):
			var second := at[k + 1]
			at[k + 1] = at[k + 2]
			at[k + 2] = second
		a[Mesh.ARRAY_INDEX] = at
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		made.surface_set_material(0, m)
		_made[what] = made
	return _made[what]

func _is_arrow() -> bool:
	return _made.values().has(_mi.mesh)

## (the spiders' threads are made of these: web_shot.gd)
static func _box(st: SurfaceTool, a: Vector3, b: Vector3, c: Color) -> void:
	var p := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z),
		Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
	var faces := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]
	st.set_color(c)
	for f in faces:
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(p[f[k]])

## it left the player's bow, not their eye: seen from there for the first blocks, slender as it lay on the string. Only seen: it
## flies and strikes where you aimed
func from_bow(aside: Vector3) -> void:
	_aside = aside
	_start = pos
	_seen()

func _seen() -> void:
	if not _is_arrow(): return      # (a web, a bolt of fire)
	var near := clampf(1.0 - pos.distance_to(_start) / OFF_BOW, 0.0, 1.0) if _aside != Vector3.ZERO and not stuck else 0.0
	near *= near
	var stout := lerpf(GIRTH, 1.0, near)
	_mi.transform = Transform3D(Basis(Vector3(-stout, 0, 0), Vector3(0, stout, 0), Vector3(0, 0, -1)), Vector3(0, 0, END) + basis.inverse() * _aside * near)

func _orient(v: Vector3) -> void:
	if v.length_squared() < 0.0001:
		return
	var f := v.normalized()
	var up := Vector3.UP if absf(f.y) < 0.99 else Vector3.RIGHT
	basis = Basis.looking_at(-f, up)     # looking_at points -z; the mesh points +z

## advances the arrow one tick; returns false once it should be removed
func tick(dt: float, mm: MobManager) -> bool:
	_prev = pos
	life -= dt
	if life <= 0.0 or pos.y < -10.0:
		return false
	if stuck:
		_quiver = maxf(0.0, _quiver - dt)
		return true
	vel.y -= GRAVITY * dt
	if _open < 0: _open = 1 if mm.world.light_for_things(pos).x >= 14.0 else 0      # (loosed under the sky, and in this world)
	if _open == 1 and mm.windy: vel += Breeze.push() * WIND_ON_IT * dt
	var w := mm.world
	for s in SUBSTEPS:
		pos += vel * (dt / SUBSTEPS)
		var id := w.get_block(floori(pos.x), floori(pos.y), floori(pos.z))
		if Blocks.solid[id] == 1:
			# back out to the block's face so the head sits in it
			pos -= vel.normalized() * 0.08
			stuck = true
			_quiver = 0.3
			life = minf(life, STUCK_LIFE)
			mm.sfx("arrow_hit", pos, 0.75)
			return true
		if owner_kind == "seen": continue          # (a friend's: whom it hits, their game says)
		if owner_kind != "player" and mm.arrow_hits_player(self):
			return false
		if owner_kind != "mob" and mm.arrow_hits_mob(self):
			return false
	_orient(vel)
	return true

func _process(_dt: float) -> void:
	var f := Engine.get_physics_interpolation_fraction() if Game.simulating() and not stuck else 1.0
	position = _prev.lerp(pos, f)
	_seen()
	if stuck and _quiver > 0.0 and _is_arrow():
		_mi.transform = Transform3D(Basis(Vector3.RIGHT, sin(_quiver * 60.0) * _quiver * 0.25), Vector3.ZERO) * _mi.transform
