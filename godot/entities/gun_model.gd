class_name GunModel
extends RefCounted
## The guns' 3D models, ported from the web version (13_render.js GUN_MODELS / attachMesh): built from
## coloured boxes, barrel toward −z, the grip at the origin, in metres at true size. The magazine and the
## pump are separate meshes so they can move while reloading and pumping. Also the first-person arm
## (sleeve and hand) and a muzzle flash. Data: assets/data/gun_models.json.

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

## a material that shows vertex colours lit by a light level (OpenGL-safe; set "light_level" per frame)
static func flat_material() -> ShaderMaterial:
	if _flat_shader == null:
		_flat_shader = Shader.new()
		_flat_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float light_level = 1.0;
void fragment() { ALBEDO = COLOR.rgb * light_level; }
"""
	var m := ShaderMaterial.new()
	m.shader = _flat_shader
	return m

static func _col(name: String) -> Color:
	return Color(String(data().colors.get(name, "#808080")))

## a box with per-face shading baked into its vertex colours
static func _box(st: SurfaceTool, a: Vector3, b: Vector3, c: Color) -> void:
	var p := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z),
		Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
	var faces := [[4, 5, 6, 7, 0.85], [1, 0, 3, 2, 0.7], [0, 4, 7, 3, 0.75], [5, 1, 2, 6, 0.8], [3, 7, 6, 2, 1.0], [0, 1, 5, 4, 0.55]]
	for f in faces:
		var col := Color(c.r * f[4], c.g * f[4], c.b * f[4])
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(p[f[k]])

## {body, mag, pump: Mesh or null, muzzle, sight, fore} for a gun item
static func meshes(id: int) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var m := model_of(id)
	var out := {"muzzle": _v3(m.get("muzzle", [0, 0, -0.3])), "sight": float(m.get("sight", 0.08)),
		"fore": _v3(m.fore) if m.get("fore") != null else null}
	for tag in ["body", "mag", "pump"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		for p in m.get("parts", []):
			if String(p[0]) != tag:
				continue
			any = true
			_box(st, Vector3(p[1], p[2], p[3]), Vector3(p[4], p[5], p[6]), _col(String(p[7])))
		out[tag] = st.commit() if any else null
	_cache[id] = out
	return out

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
		"scope":
			_box(st, Vector3(-0.022, sight, -0.16), Vector3(0.022, sight + 0.045, 0.02), _col("poly"))
			_box(st, Vector3(-0.017, sight + 0.005, -0.162), Vector3(0.017, sight + 0.04, -0.158), _col("glow"))
		"muzzle":
			_box(st, Vector3(mz.x - 0.021, mz.y - 0.021, mz.z - 0.16), Vector3(mz.x + 0.021, mz.y + 0.021, mz.z + 0.005), _col("poly"))
		"mag":
			made = false
			for p in m.get("parts", []):
				if String(p[0]) == "mag":
					_box(st, Vector3(float(p[1]) - 0.002, float(p[2]) - 0.07, float(p[3])), Vector3(float(p[4]) + 0.002, float(p[2]) + 0.005, float(p[6])), _col("dark"))
					made = true
		"grip":
			var f: Vector3 = g.fore if g.fore != null else Vector3(0, 0, -0.12)
			_box(st, Vector3(f.x - 0.014, f.y - 0.085, f.z - 0.02), Vector3(f.x + 0.014, f.y, f.z + 0.02), _col("poly"))
		_:
			made = false
	var mesh: Mesh = st.commit() if made else null
	_cache[key] = mesh
	return mesh

## the first-person arm: a sleeve and a hand pointing forward along −z (web armMesh), player colours
static func arm_mesh() -> Mesh:
	if _cache.has("arm"):
		return _cache.arm
	var look: Dictionary = MobModel.characters().get("look", {})
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(-0.075, -0.075, -0.06), Vector3(0.075, 0.075, 0.34), Color(String(look.get("shirt", "#2f7f74"))))
	_box(st, Vector3(-0.08, -0.08, 0.08), Vector3(0.08, 0.08, 0.2), Color(String(look.get("shirtDark", "#25665d"))))
	_box(st, Vector3(-0.068, -0.068, -0.3), Vector3(0.068, 0.068, -0.06), Color(String(look.get("skin", "#d9a47c"))))
	_cache.arm = st.commit()
	return _cache.arm

## the muzzle flash: three crossed glowing petals (drawn additively)
static func flash_mesh() -> Mesh:
	if _cache.has("flash"):
		return _cache.flash
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in [[Vector3(-0.07, -0.07, 0), Vector3(0.07, -0.07, 0), Vector3(0.07, 0.07, 0), Vector3(-0.07, 0.07, 0)],
			[Vector3(0, -0.06, 0.02), Vector3(0, -0.06, -0.14), Vector3(0, 0.06, -0.14), Vector3(0, 0.06, 0.02)],
			[Vector3(-0.06, 0, 0.02), Vector3(0.06, 0, 0.02), Vector3(0.06, 0, -0.14), Vector3(-0.06, 0, -0.14)]]:
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1, 0.78, 0.35))
			st.add_vertex(q[k])
	_cache.flash = st.commit()
	return _cache.flash

static func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array else Vector3.ZERO
