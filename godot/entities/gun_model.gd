class_name GunModel
extends RefCounted
## The guns' 3D models: barrel toward −z, the grip at the origin, in metres at true size. Built from three
## shapes (boxes, bevelled boxes that read as rounded steel, and cylinders for barrels, tubes and scopes),
## each with real normals so the material shader can light them: steel catches a highlight, polymer stays
## matte, wood is warm and soft. What moves is a mesh of its own (PARTS; player/gun_hands.gd moves them): the magazine and the
## round on top of it, slide, hammer, trigger, handle, pump, bolt, a revolver's cylinder, its arm and rod, a flintlock's cock ("hammer"),
## the lid of its pan and its rod, and the stuck case, seen only while it's stuck. Also rounds, shells and a muzzle flash.
## Data: assets/data/gun_models.json. A part is either the old array form
##   [tag, x0, y0, z0, x1, y1, z1, colour]
## or a dictionary {t: tag, s: "box" | "bev" | "cyl", a: [x0, y0, z0], b: [x1, y1, z1], c: colour,
##   bev: edge size (bev), tilt: degrees about x around the top of the box (a raked pistol grip),
##   r: radius, at: [x, y] centre (cyl, running from a[2] to b[2] along z)}.

const CYL_SIDES := 12
const PARTS := ["body", "mag", "gate", "pump", "bolt", "slide", "hammer", "trigger", "handle", "lid", "mag_round", "case", "cyl", "crane", "rod"]

static var _data := {}
static var _cache := {}
static var _flat_shader: Shader

static func data() -> Dictionary:
	if _data.is_empty():
		_data = Data.load_json("gun_models.json")
	return _data

static func model_of(id: int) -> Dictionary:
	var kind := String(Guns.spec(id).get("kind", ""))
	return data().models.get(kind, {})

## the guns' material: vertex colour (alpha = how shiny), a soft key light and a highlight from the view,
## times the light level of where you stand (set "light_level" per frame). Unshaded, so it looks the same
## on every renderer; colours are converted for the Forward+ (Vulkan / DirectX) colour space.
static func flat_material() -> ShaderMaterial:
	if _flat_shader == null:
		_flat_shader = Shader.new()
		_flat_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
global uniform bool opengl_srgb;
uniform float light_level = 1.0;
void fragment() {
	// (the faces are wound the other way round, so the engine turns their normals over: turned back)
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	vec3 l = normalize(vec3(0.35, 0.85, 0.4));
	float diff = 0.5 + 0.5 * max(dot(n, l), 0.0);
	float shine = COLOR.a;
	vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
	float spec = pow(max(dot(n, h), 0.0), mix(6.0, 40.0, shine)) * shine * 0.45;
	// a rim of light along the edges facing away, so dark steel still shows its shape
	float rim = pow(1.0 - max(n.z, 0.0), 3.0) * 0.12;
	vec3 v = (COLOR.rgb * diff + vec3(spec + rim * COLOR.rgb.g)) * light_level;
	ALBEDO = opengl_srgb ? v : pow(max(v, vec3(0.0)), vec3(2.2));
}
"""
	var m := ShaderMaterial.new()
	m.shader = _flat_shader
	return m

## a colour by name, with its shininess in alpha
static func _col(name: String) -> Color:
	var c := Color(String(data().colors.get(name, "#808080")))
	c.a = float(data().get("shine", {}).get(name, 0.3))
	return c

## a quad given with its outward normal = (p1 − p0) × (p2 − p0)
static func _quad(st: SurfaceTool, p: Array, c: Color) -> void:
	var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_color(c)
		st.set_normal(n)
		st.add_vertex(p[k])

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, d: Vector3, c: Color, n: Vector3) -> void:
	for v in [a, b, d]:
		st.set_color(c)
		st.set_normal(n)
		st.add_vertex(v)

## a box (optionally tilted about x around its top-centre, for raked grips)
static func _box(st: SurfaceTool, a: Vector3, b: Vector3, c: Color, tilt := 0.0) -> void:
	var p := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z),
		Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
	if tilt != 0.0:
		var pivot := Vector3((a.x + b.x) * 0.5, b.y, (a.z + b.z) * 0.5)
		var r := Basis(Vector3.RIGHT, deg_to_rad(tilt))
		for i in p.size():
			p[i] = pivot + r * (p[i] - pivot)
	for f in [[4, 5, 6, 7], [1, 0, 3, 2], [0, 4, 7, 3], [5, 1, 2, 6], [3, 7, 6, 2], [0, 1, 5, 4]]:
		_quad(st, [p[f[0]], p[f[1]], p[f[2]], p[f[3]]], c)

## a box with its four long (z) edges cut at 45°: an octagonal prism, which reads as machined steel
static func _bev(st: SurfaceTool, a: Vector3, b: Vector3, c: Color, e: float) -> void:
	e = minf(e, minf(b.x - a.x, b.y - a.y) * 0.45)
	var ring := [Vector2(a.x + e, a.y), Vector2(b.x - e, a.y), Vector2(b.x, a.y + e), Vector2(b.x, b.y - e),
		Vector2(b.x - e, b.y), Vector2(a.x + e, b.y), Vector2(a.x, b.y - e), Vector2(a.x, a.y + e)]
	_prism(st, ring, a.z, b.z, c)

## a cylinder along z: centre (x, y), radius r, from z0 to z1
static func _cyl(st: SurfaceTool, at: Vector2, r: float, z0: float, z1: float, c: Color) -> void:
	var ring := []
	for i in CYL_SIDES:
		var t := TAU * float(i) / CYL_SIDES
		ring.append(at + Vector2(sin(t), -cos(t)) * r)
	_prism(st, ring, z0, z1, c)

## a convex outline (counter-clockwise seen from +z) extruded from z0 to z1, with both ends capped
static func _prism(st: SurfaceTool, ring: Array, z0: float, z1: float, c: Color) -> void:
	var n := ring.size()
	for i in n:
		var p: Vector2 = ring[i]
		var q: Vector2 = ring[(i + 1) % n]
		_quad(st, [Vector3(q.x, q.y, z1), Vector3(p.x, p.y, z1), Vector3(p.x, p.y, z0), Vector3(q.x, q.y, z0)], c)
	var mid := Vector2.ZERO
	for p in ring: mid += p
	mid /= float(n)
	for i in n:
		var p: Vector2 = ring[i]
		var q: Vector2 = ring[(i + 1) % n]
		_tri(st, Vector3(mid.x, mid.y, z1), Vector3(q.x, q.y, z1), Vector3(p.x, p.y, z1), c, Vector3.BACK)
		_tri(st, Vector3(mid.x, mid.y, z0), Vector3(p.x, p.y, z0), Vector3(q.x, q.y, z0), c, Vector3.FORWARD)

## one part of a model into the surface
static func _part(st: SurfaceTool, p) -> void:
	if p is Array:
		_box(st, Vector3(p[1], p[2], p[3]), Vector3(p[4], p[5], p[6]), _col(String(p[7])))
		return
	var a := _v3(p.get("a"))
	var b := _v3(p.get("b"))
	var c := _col(String(p.get("c", "metal")))
	match String(p.get("s", "box")):
		"bev": _bev(st, a, b, c, float(p.get("bev", 0.006)))
		"cyl":
			var at: Array = p.get("at", [0, 0])
			_cyl(st, Vector2(float(at[0]), float(at[1])), float(p.get("r", 0.01)), a.z, b.z, c)
		_: _box(st, a, b, c, float(p.get("tilt", 0.0)))

static func _tag(p) -> String:
	return String(p[0]) if p is Array else String(p.get("t", "body"))

## {body, mag, pump, bolt: Mesh or null, muzzle, sight, fore} for a gun item
static func meshes(id: int) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var m := model_of(id)
	var out := {"muzzle": _v3(m.get("muzzle", [0, 0, -0.3])), "sight": float(m.get("sight", 0.08)),
		"fore": _v3(m.fore) if m.get("fore") != null else null,
		# aiming down the sights: how far ahead of the eye the gun's origin sits, the height of the line you look
		# along, and a small muzzle-up tilt (a bead-sighted gun: the eye sits at the stock's comb, a little above
		# the receiver, and the bead at the muzzle lines up with the crosshair)
		"ads_z": float(m.get("ads_z", -0.3)), "ads_sight": float(m.get("ads_sight", m.get("sight", 0.08))),
		"ads_pitch": float(m.get("ads_pitch", 0.0)),
		# what the bolt turns about, and its knob, where the hand takes it
		"bolt_axis": _v3(m.get("bolt_axis")), "bolt_knob": _v3(m.get("bolt_knob"))}
	for tag in PARTS:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		for p in m.get("parts", []):
			if _tag(p) != tag:
				continue
			any = true
			_part(st, p)
		out[tag] = st.commit() if any else null
	_cache[id] = out
	return out

## the magazine's box (its first "mag" part), for the extended magazine
static func _mag_box(m: Dictionary) -> AABB:
	for p in m.get("parts", []):
		if _tag(p) == "mag":
			var a := Vector3(p[1], p[2], p[3]) if p is Array else _v3(p.get("a"))
			var b := Vector3(p[4], p[5], p[6]) if p is Array else _v3(p.get("b"))
			return AABB(a, b - a)
	return AABB()

## the lowest point of the pump, or a large number when the gun has none
static func _pump_bottom(m: Dictionary) -> float:
	var lo := 1.0
	for p in m.get("parts", []):
		if _tag(p) == "pump":
			lo = minf(lo, float(p[2]) if p is Array else _v3(p.get("a")).y)
	return lo

## a tube magazine under the barrel (a "dark" cylinder below the muzzle): [x, y, radius, front z] or []
static func _mag_tube(m: Dictionary) -> Array:
	var mz: Array = m.get("muzzle", [0, 0, 0])
	for p in m.get("parts", []):
		if p is Dictionary and String(p.get("s", "")) == "cyl" and String(p.get("c", "")) == "dark" and _tag(p) == "body":
			var at: Array = p.get("at", [0, 0])
			if float(at[1]) < float(mz[1]) - 0.02:
				return [float(at[0]), float(at[1]), float(p.get("r", 0.01)), _v3(p.get("a")).z]
	return []

## with a reflex sight on: the eye height (gun space) that looks through the middle of its window
static func reflex_eye(id: int) -> float:
	return float(meshes(id).sight) + 0.01

## where the gun is while you aim, as the eye sees it. Most look along their sights. One held out in one hand ("ads_turn": up, aside
## and canted, in degrees) is seen from a little above and beside, and its front sight stands at the crosshair
static func at_eye(id: int) -> Transform3D:
	var g := meshes(id)
	var turn = model_of(id).get("ads_turn")
	if turn == null: return Transform3D(Basis(Vector3.RIGHT, float(g.ads_pitch)), Vector3(0.0, -float(g.ads_sight), float(g.ads_z)))
	var t := _v3(turn) * (PI / 180.0)
	var b := Basis(Vector3.UP, t.y) * Basis(Vector3.RIGHT, t.x) * Basis(Vector3.BACK, t.z)
	return Transform3D(b, Vector3(0.0, -0.003, float(g.ads_z) + (g.muzzle as Vector3).z) - b * Vector3(0.0, float(g.sight), (g.muzzle as Vector3).z))

## an attachment's mesh on this gun (scope, mag, muzzle, grip), or null
static func attachment(id: int, k: String) -> Mesh:
	var key := "%d:%s" % [id, k]
	if _cache.has(key):
		return _cache[key]
	var m := model_of(id)
	var g := meshes(id)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mz: Vector3 = g.muzzle
	var sight: float = g.sight
	var made := true
	match k:
		"scope" when m.has("scope_parts"):      # drawn for this gun
			for p in m.scope_parts: _part(st, p)
		"scope" when String(Guns.spec(id).get("kind", "")) == "sidearm":
			# a reflex sight (Weapons.scope_style): a low base on the slide and an open window frame, its glass edge
			# tinted, the emitter at the base. The eye looks through the window (reflex_eye), the slide stays in view.
			var y0 := sight - 0.011
			var w0 := sight - 0.005
			var w1 := sight + 0.025
			_box(st, Vector3(-0.016, y0, -0.1), Vector3(0.016, w0, -0.045), _col("dark"))
			_box(st, Vector3(-0.004, w0, -0.09), Vector3(0.004, w0 + 0.006, -0.08), _col("poly"))
			for sx in [-1.0, 1.0]:
				_box(st, Vector3(minf(sx * 0.016, sx * 0.0125), w0, -0.062), Vector3(maxf(sx * 0.016, sx * 0.0125), w1, -0.05), _col("poly"))
				_box(st, Vector3(minf(sx * 0.0125, sx * 0.011), w0, -0.06), Vector3(maxf(sx * 0.0125, sx * 0.011), w1 - 0.0035, -0.058), _col("glow"))
			_box(st, Vector3(-0.016, w1 - 0.0035, -0.062), Vector3(0.016, w1, -0.05), _col("poly"))
			_box(st, Vector3(-0.011, w1 - 0.005, -0.06), Vector3(0.011, w1 - 0.0035, -0.058), _col("glow"))
		"scope":
			# two rings on the rail, a tube with a wider objective bell, glass at both ends
			var y := sight + 0.03
			for z in [-0.115, -0.03]:
				_box(st, Vector3(-0.012, sight - 0.004, z - 0.008), Vector3(0.012, y - 0.014, z + 0.008), _col("dark"))
			_cyl(st, Vector2(0, y), 0.016, -0.17, 0.03, _col("poly"))
			_cyl(st, Vector2(0, y), 0.022, -0.2, -0.15, _col("poly"))
			_cyl(st, Vector2(0, y), 0.019, 0.03, 0.06, _col("poly"))
			_cyl(st, Vector2(0, y), 0.018, -0.203, -0.2, _col("glow"))
			_cyl(st, Vector2(0, y), 0.015, 0.06, 0.063, _col("glow"))
			_box(st, Vector3(-0.006, y + 0.016, -0.08), Vector3(0.006, y + 0.028, -0.06), _col("dark"))
		"muzzle":
			# a suppressor: a long tube with ribs near the end
			_cyl(st, Vector2(mz.x, mz.y), 0.021, mz.z - 0.17, mz.z + 0.01, _col("poly"))
			for i in 3:
				var z := mz.z - 0.15 + i * 0.012
				_cyl(st, Vector2(mz.x, mz.y), 0.023, z, z + 0.005, _col("dark"))
		"mag":
			var mb := _mag_box(m)
			made = mb.size != Vector3.ZERO
			var tube := _mag_tube(m)
			if not made and tube.size() == 4:
				# a tube-fed gun: a longer magazine tube past the old cap, a clamp to the barrel and a new cap
				var at := Vector2(tube[0], tube[1])
				var r: float = tube[2]
				var z0: float = tube[3]
				_cyl(st, at, r + 0.0005, z0 - 0.04, z0 + 0.004, _col("dark"))
				_cyl(st, at, r + 0.0015, z0 - 0.05, z0 - 0.04, _col("metal"))
				_box(st, Vector3(-r * 0.9, at.y, z0 - 0.032), Vector3(r * 0.9, mz.y, z0 - 0.024), _col("dark"))
				made = true
			elif made:
				_box(st, mb.position - Vector3(0.002, 0.07, 0), Vector3(mb.end.x + 0.002, mb.position.y + 0.005, mb.end.z), _col("dark"))
				_box(st, mb.position - Vector3(0.004, 0.078, 0.004), Vector3(mb.end.x + 0.004, mb.position.y - 0.068, mb.end.z + 0.004), _col("poly"))
		"grip":
			# hangs under the handguard; on a pump gun under the pump, which carries it (player_view)
			var f: Vector3 = g.fore if g.fore != null else Vector3(0, 0, -0.12)
			var top := minf(f.y - 0.004, _pump_bottom(m))
			_box(st, Vector3(f.x - 0.012, top - 0.006, f.z - 0.024), Vector3(f.x + 0.012, top + 0.002, f.z + 0.024), _col("dark"))
			_box(st, Vector3(f.x - 0.015, top - 0.092, f.z - 0.02), Vector3(f.x + 0.015, top - 0.006, f.z + 0.02), _col("poly"))
			_box(st, Vector3(f.x - 0.017, top - 0.096, f.z - 0.022), Vector3(f.x + 0.017, top - 0.086, f.z + 0.022), _col("dark"))
		_:
			made = false
	var mesh: Mesh = st.commit() if made else null
	_cache[key] = mesh
	return mesh

## a round as long as a finger, between them on its way into a bolt gun: the case and the bullet, along -z
static func round_mesh() -> Mesh:
	return _brass("round", [[0.0062, -0.022, 0.030, "brass"], [0.0042, -0.042, -0.022, "metal"]])

## ...shot
static func spent_mesh() -> Mesh:
	return _brass("spent", [[0.0062, -0.022, 0.030, "brass"], [0.0042, -0.030, -0.022, "brass"], [0.0031, -0.0303, -0.030, "dark"]])

## a revolver's, short, with a rim; and what's left of it
static func cartridge_mesh() -> Mesh:
	return _brass("cartridge", [[0.0051, -0.014, 0.0185, "brass"], [0.0062, 0.0185, 0.0204, "brass"], [0.0044, -0.022, -0.014, "metal"], [0.0022, 0.0204, 0.0207, "metal"]])

static func case_mesh() -> Mesh:
	return _brass("empty", [[0.0051, -0.014, 0.0185, "brass"], [0.0062, 0.0185, 0.0204, "brass"], [0.0040, -0.0143, -0.014, "dark"], [0.0022, 0.0204, 0.0207, "dark"]])

## a flintlock's ball, the horn its powder comes out of (tools/flintlock_model.py) and the powder on its way: one metre of it, along -z
static func ball_mesh() -> Mesh:
	return _brass("ball", [[0.0038, -0.0064, 0.0064, "metal"], [0.0057, -0.0046, 0.0046, "metal"], [0.0067, -0.0024, 0.0024, "metal"]])

static func powder_mesh() -> Mesh:
	return _brass("powder", [[0.0016, -1.0, 0.0, "grip"]])

static func horn_mesh() -> Mesh:
	if not _cache.has("horn"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in data().horn: _part(st, p)
		_cache.horn = st.commit()
	return _cache.horn

static func shell_mesh() -> Mesh:
	return _brass("shell", [[0.0092, -0.026, 0.016, "red"], [0.0096, 0.012, 0.024, "brass"], [0.0102, 0.024, 0.026, "brass"]])

static func _brass(key: String, rings: Array) -> Mesh:
	if not _cache.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for r: Array in rings: _cyl(st, Vector2.ZERO, r[0], r[1], r[2], _col(r[3]))
		_cache[key] = st.commit()
	return _cache[key]

## a spent brass casing, flicked out of the first-person gun (player_view.gd)
static func casing_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(-0.0035, -0.0035, -0.009), Vector3(0.0035, 0.0035, 0.009), _col("brass"))
	return st.commit()

## the muzzle flash: three crossed glowing petals (drawn additively)
static func flash_mesh() -> Mesh:
	if _cache.has("flash"):
		return _cache.flash
	# drawn additively (player_view): black adds nothing, so every flame fades out to its tips by colour alone,
	# the same on both renderers. A hot core and an uneven 8-point star facing the eye, then two crossed tongues
	# of flame thrown forward.
	var hot := Color(1.0, 0.93, 0.62)
	var mid := Color(0.95, 0.5, 0.12)
	var none := Color(0, 0, 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color) -> void:
		st.set_color(ca); st.add_vertex(a)
		st.set_color(cb); st.add_vertex(b)
		st.set_color(cc); st.add_vertex(c)
	var pts := []
	var cols := []
	for i in 16:
		var ang := TAU * i / 16.0
		var r: float = [0.078, 0.022, 0.05, 0.022][i % 4]   # long and short spikes, valleys between
		pts.append(Vector3(cos(ang) * r, sin(ang) * r, 0.0))
		cols.append(none if i % 2 == 0 else mid * 0.7)
	for i in 16:
		tri.call(Vector3.ZERO, hot, pts[i], cols[i], pts[(i + 1) % 16], cols[(i + 1) % 16])
	for side in [Vector3(1, 0, 0), Vector3(0, 1, 0)]:
		var w: Vector3 = side * 0.026
		var base := Vector3(0, 0, 0.01)
		var tip := Vector3(0, 0, -0.17)
		var waist := Vector3(0, 0, -0.035)
		tri.call(base, hot, waist + w, mid, tip, none)
		tri.call(base, hot, tip, none, waist - w, mid)
	_cache.flash = st.commit()
	return _cache.flash

static func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array else Vector3.ZERO
