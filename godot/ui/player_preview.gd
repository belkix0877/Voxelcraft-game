extends SubViewportContainer
## A live 3D you on the inventory screen: the third-person model in its own little world, wearing your armor and
## holding what's in your hand. It breathes, its head follows the pointer, and you drag it to turn it round.
## ContainerScreen owns one: dress(armor, held) whenever the inventory changes.

const TURN := 0.012            # radians for each pixel dragged
const REST_YAW := 0.35         # it stands a little turned, so you see its side too

var body: MobModel
var _vp: SubViewport
var _armor: MeshInstance3D
var _hand: Node3D
var _held: Node3D = null
var _held_key := ""
var _armor_key := "?"
var _me := PlayerView.Proxy.new()
var _yaw := REST_YAW
var _dragging := false
var _item_mat: ShaderMaterial
var _gun_mat: ShaderMaterial
var _bow_mat: ShaderMaterial
var _bow_now := BowBody.Moment.new()     # carried, an arrow on the string
var _gun_now := GunBody.Moment.new()

func _init() -> void:
	name = "You"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	tooltip_text = ""
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.handle_input_locally = false
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	var cam := Camera3D.new()
	cam.fov = 24.0
	cam.position = Vector3(0, 1.0, 5.1)
	_vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.6, 0)
	sun.light_energy = 0.8
	_vp.add_child(sun)
	body = MobModel.new("player", 0.3)
	_vp.add_child(body)
	_armor = MeshInstance3D.new()
	_armor.material_override = body.mat
	body.skel.add_child(_armor)
	_armor.skeleton = NodePath("..")
	_armor.skin = body.mesh_instance.skin
	_hand = body.add_hand()
	_item_mat = PlayerView.item_material()
	_gun_mat = GunModel.flat_material()
	_bow_mat = GunModel.flat_material()
	for m: ShaderMaterial in [_item_mat, _gun_mat, _bow_mat]:
		m.set_shader_parameter("light_level", 1.0)
	_me.looking = true

## wears `armor` (four stacks or null) and holds `held` (a stack or null)
func dress(armor: Array, held) -> void:
	var ids := []
	for s in armor:
		ids.append(0 if s == null else int(s.id))
	if str(ids) != _armor_key:
		_armor_key = str(ids)
		_armor.mesh = MobModel.armor_mesh(body, ids)
	var key := "" if held == null else "%d %s" % [int(held.id), held.get("att", [])]
	if key == _held_key:
		return
	_held_key = key
	if _held != null:
		_held.queue_free()
		_held = null
	_me.holding = held != null
	_me.aim = 0.0
	if held == null:
		return
	body.reach = {}
	if PlayerView.is_bow(int(held.id)):
		_held = BowModel.new(_bow_mat)
		_me.holding = false
		body.skel.add_child(_held)
		return
	if Guns.is_gun(held):
		_held = PlayerView.gun_in_hand(int(held.id), held.get("att", []), _gun_mat)
		_me.aim = PlayerView.CARRY_AIM
		_gun_now = GunBody.Moment.new()
		_gun_now.kind = String(Guns.spec(int(held.id)).get("kind", ""))
		GunBody.at_rest(_gun_now, GunModel.meshes(int(held.id)).fore)
		body.skel.add_child(_held)
		return
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = ItemMesh.for_item(int(held.id))
		mi.material_override = _item_mat
		mi.transform = PlayerView.item_in_hand(int(held.id))
		_held = mi
	_hand.add_child(_held)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_dragging = e.pressed
		if e.double_click:
			_yaw = REST_YAW
		accept_event()
	elif e is InputEventMouseMotion and _dragging:
		_yaw += e.relative.x * TURN
		accept_event()

func _process(dt: float) -> void:
	if not is_visible_in_tree():
		_dragging = false
		return
	if _dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dragging = false
	# the head follows the pointer (the model faces +z, toward the camera)
	var off := (get_global_mouse_position() - (global_position + size * Vector2(0.5, 0.25))) / maxf(size.y, 1.0)
	_me.yaw = _yaw
	_me.look_at = Vector3(off.x * 3.0, _me.head_y - off.y * 3.0, 4.0)
	body.rotation.y = _yaw
	var gun := _held != null and Guns.is_gun({"id": _held_key.to_int()})
	if _held is BowModel: BowBody.reach(body, _bow_now)
	elif gun: GunBody.reach(body, _gun_now)
	body.animate(_me, dt)
	if _held is BowModel: BowBody.hold(body, _held, _bow_now)
	elif gun: GunBody.hold(body, _held, _gun_now)
