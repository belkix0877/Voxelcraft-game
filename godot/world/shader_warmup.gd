class_name ShaderWarmup
extends Node3D
## Stage 7g: shader pre-caching. Godot compiles a material's shader (and each pass it is drawn in: the
## colour pass, the depth pre-pass, the shadow pass, and with OpenGL a separate version for multimeshes) the
## first time something using it is drawn. That compile stalls the frame, so the first mob, drop, portal,
## rain shower or arrow of a session used to hitch. While the loading screen is still up, this draws each
## material the game uses once, on a tiny box right in front of the camera that casts a shadow, for a few
## frames, and then frees itself, so the compiles happen behind the loading screen instead of in play.
##
## Materials come from three places:
##  - every material already in the scene (meshes, multimeshes, particles, canvas items), shown or hidden;
##  - the spatial shaders that only things made later use (mobs, drops, portals), from their files;
##  - the materials arrows and bolts make when they spawn.
## Copies share the material instances (not duplicates), so a shader sees its real uniforms and textures.
## Turned off by the hidden "shader_warmup" setting (for benches that measure first-draw cost).

signal finished

const FRAMES := 6            # drawn frames: half without a lamp, half with one (see _lamp); a compile happens in the
                             # first of each, the rest cover a lagging pass
const BOX := 0.02            # size of each box (m), well inside the camera's near view
const AHEAD := 0.35          # how far in front of the camera the boxes sit (camera.near is 0.05)
enum Kind { SPATIAL, MULTIMESH, CANVAS }
## spatial shaders drawn only by things made after loading; ShaderMaterials made from them here
const SHADER_FILES := [
	"res://entities/mob.gdshader",
	"res://entities/drop_item.gdshader",
	"res://world/portal.gdshader",
	"res://world/water.gdshader",
]

var spatial: Array[Material] = []      # drawn on a MeshInstance3D
var multimesh: Array[Material] = []    # drawn on a MultiMeshInstance3D (multimeshes, CPU particles)
var canvas: Array[Material] = []       # drawn on a ColorRect under the loading screen
var _left := FRAMES
## OpenGL has two versions of every shader: for things a small light reaches, and for the rest. The gun's flash light sits
## at the camera all the time (dark until it fires), so only the first kind was ready here, and the other compiled in
## play when something was first drawn further away: a frame of 560 ms instead of 135 on the test machine. So the
## lights already in the scene are hidden for the first half, and a lamp shines in the second.
var _lamp: OmniLight3D
var _lights: Array[OmniLight3D] = []
var _layer: CanvasLayer
var _seen := {}                        # Shader or Material -> true, so each shader is drawn once per kind

## warms everything under root in front of camera; returns after its last frame
static func run(root: Node, camera: Camera3D) -> void:
	await start(root, camera).finished

## the same without waiting: the node frees itself when done. size shrinks the boxes toward the middle of the view
## (ui/graphics_change.gd hides them behind its card)
static func start(root: Node, camera: Camera3D, size := 1.0) -> ShaderWarmup:
	var w := ShaderWarmup.new()
	w.process_mode = Node.PROCESS_MODE_ALWAYS   # counts its frames even if the tree is paused
	w.gather(root.get_tree().root if root.is_inside_tree() else root)
	w.add_extras()
	root.add_child(w)
	w.place(camera)
	w.scale = Vector3.ONE * size
	return w

## collects the materials of every node under n
func gather(n: Node) -> void:
	if n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		_add_geometry(mmi, Kind.MULTIMESH)
		if mmi.multimesh != null and mmi.multimesh.mesh != null:
			_add_mesh(mmi.multimesh.mesh, Kind.MULTIMESH)
	elif n is CPUParticles3D:
		var cp := n as CPUParticles3D
		_add_geometry(cp, Kind.MULTIMESH)
		if cp.mesh != null:
			_add_mesh(cp.mesh, Kind.MULTIMESH)
	elif n is GPUParticles3D:
		var gp := n as GPUParticles3D
		_add_geometry(gp, Kind.MULTIMESH)
		for i in gp.draw_passes:
			var m := gp.get_draw_pass_mesh(i)
			if m != null:
				_add_mesh(m, Kind.MULTIMESH)
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		_add_geometry(mi, Kind.SPATIAL)
		if mi.mesh != null:
			for s in mini(mi.mesh.get_surface_count(), mi.get_surface_override_material_count()):      # (a mesh just rebuilt can have more)
				_add(mi.get_surface_override_material(s), Kind.SPATIAL)
			_add_mesh(mi.mesh, Kind.SPATIAL)
	elif n is GeometryInstance3D:
		_add_geometry(n as GeometryInstance3D, Kind.SPATIAL)
	elif n is OmniLight3D and (n as OmniLight3D).visible:
		_lights.append(n)
	elif n is CanvasItem and n != _layer:
		var ci := n as CanvasItem
		if ci.material is ShaderMaterial:
			_add(ci.material, Kind.CANVAS)
	for c in n.get_children():
		gather(c)

## the shaders only later things use, and the materials arrows and bolts make on spawn
func add_extras() -> void:
	var files := SHADER_FILES.duplicate()
	if Settings.get_value("surfaces") == "real" and not Settings.opengl_srgb:
		files.append(VoxelWorld.PUDDLE_SHADER)      # only drawn once it rains
	for path in files:
		if not ResourceLoader.exists(path):
			continue
		var sh: Shader = load(path)
		var m := ShaderMaterial.new()
		m.shader = sh
		_add(m, Kind.SPATIAL)
	_add_mesh(Arrow.mesh(), Kind.SPATIAL)
	_add(Bolt._mat(String(Bolt.COLORS.keys()[0]), 1.0), Kind.SPATIAL)

func _add_geometry(g: GeometryInstance3D, kind: Kind) -> void:
	_add(g.material_override, kind)
	_add(g.material_overlay, kind)

func _add_mesh(mesh: Mesh, kind: Kind) -> void:
	if mesh == null:
		return
	for s in mesh.get_surface_count():
		_add(mesh.surface_get_material(s), kind)

## one entry per shader for ShaderMaterials (their compile depends only on the shader), one per material
## otherwise (a StandardMaterial3D's shader is built from its flags); kept apart per kind of node
func _add(m: Material, kind: Kind) -> void:
	if m == null:
		return
	var key: Object = m
	if m is ShaderMaterial:
		key = (m as ShaderMaterial).shader
		if key == null:
			return
	var kinds: Dictionary = _seen.get(key, {})
	if kinds.has(kind):
		return
	kinds[kind] = true
	_seen[key] = kinds
	match kind:
		Kind.SPATIAL: spatial.append(m)
		Kind.MULTIMESH: multimesh.append(m)
		_: canvas.append(m)

## puts one box per material in a small grid in front of camera (or at the origin without one)
func place(camera: Camera3D) -> void:
	if camera != null and camera.is_inside_tree():
		global_transform = camera.global_transform.translated_local(Vector3(0, 0, -AHEAD))
	var box := BoxMesh.new()
	box.size = Vector3(BOX, BOX, BOX)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color.WHITE)
	for l in _lights:
		l.visible = false
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, 0, 0.1)
	_lamp.omni_range = 2.0
	_lamp.light_energy = 0.05
	_lamp.visible = false
	var i := 0
	for m in spatial:
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = m
		mi.position = _slot(i)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		i += 1
	for m in multimesh:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.position = _slot(i)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mmi)
		i += 1
	add_child(_lamp)
	if not canvas.is_empty():
		_layer = CanvasLayer.new()
		_layer.layer = -128           # under every screen, so the loading screen hides it
		add_child(_layer)
		for k in canvas.size():
			var r := ColorRect.new()
			r.material = canvas[k]
			r.position = Vector2(k * 2, 0)
			r.size = Vector2(2, 2)
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_layer.add_child(r)

## a square grid of slots, BOX apart, centred on the camera's line of sight
func _slot(i: int) -> Vector3:
	var side := maxi(1, ceili(sqrt(float(spatial.size() + multimesh.size()))))
	var x := float(i % side) - (side - 1) * 0.5
	var y := float(floori(float(i) / side)) - (side - 1) * 0.5
	return Vector3(x, y, 0) * BOX * 1.5

func _process(_dt: float) -> void:
	_left -= 1
	if _lamp != null and _left <= FRAMES / 2 and not _lamp.visible:
		_lamp.visible = true
		_show_lights()
	if _left > 0:
		return
	set_process(false)
	_show_lights()
	finished.emit()
	queue_free()

func _show_lights() -> void:
	for l in _lights:
		if is_instance_valid(l):
			l.visible = true
	_lights.clear()

func _exit_tree() -> void:
	_show_lights()

func count() -> int:
	return spatial.size() + multimesh.size() + canvas.size()
