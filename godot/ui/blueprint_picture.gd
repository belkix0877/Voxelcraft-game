extends Control
## A picture of a blueprint: what you'd build, on blue drawing paper. `spin` lets it turn slowly.

const PAPER := Color(0.115, 0.215, 0.335)
const LINE := Color(0.62, 0.80, 0.96, 0.13)

var spin := false
var _box: SubViewportContainer
var _vp: SubViewport
var _turn: Node3D
var _mesh: MeshInstance3D
var _cam: Camera3D

func _init(size_px := Vector2(96, 96), spins := false) -> void:
	spin = spins
	custom_minimum_size = size_px
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_box = SubViewportContainer.new()
	_box.stretch = true
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_box)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if spins else SubViewport.UPDATE_DISABLED
	_box.add_child(_vp)
	_turn = Node3D.new()
	_vp.add_child(_turn)
	_mesh = MeshInstance3D.new()
	_mesh.material_override = Ghost.wood()
	_turn.add_child(_mesh)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.1
	_cam.far = 200.0
	_vp.add_child(_cam)

func show_plan(p: Blueprint) -> void:
	_mesh.visible = p != null
	if p != null:
		_mesh.mesh = Ghost.mesh_of(p)
		var s := Vector3(p.size)
		_mesh.position = -s * 0.5
		var tilt := deg_to_rad(30.0)
		var flat := Vector2(s.x, s.z).length()
		_cam.size = maxf(s.y * cos(tilt) + flat * sin(tilt), flat * custom_minimum_size.y / maxf(1.0, custom_minimum_size.x)) * 1.12
		_cam.transform = Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(0, sin(tilt), cos(tilt)) * 60.0)
		_turn.rotation.y = deg_to_rad(-35.0)
	if not spin: _vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _process(dt: float) -> void:
	if spin and is_visible_in_tree(): _turn.rotation.y += dt * 0.35

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var step := maxf(8.0, floorf(size.x / 14.0))
	var x := step
	while x < size.x:
		draw_rect(Rect2(floorf(x), 0, 1, size.y), LINE)
		x += step
	var y := step
	while y < size.y:
		draw_rect(Rect2(0, floorf(y), size.x, 1), LINE)
		y += step
	draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), Color(LINE, 0.4), false, 1.0)
