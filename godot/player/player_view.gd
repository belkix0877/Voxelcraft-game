class_name PlayerView
extends Node3D
## How the player looks: in first person, their arm and the held item at the bottom right of the screen
## (swinging when they dig, hit or place, dipping when they switch items, bobbing as they walk); in the
## third-person views (F5: behind, in front), their character model from characters.json with any armor
## they wear and the held item in hand. In first person the model still casts its shadow.
##
## The first-person arm and item sit within 0.3 blocks of the eye, inside the player's own body box, so
## walls can never cut into them — no extra render pass needed (cheap on every renderer).

const HAND := Vector3(0.105, -0.08, -0.2)      # the hand, in camera space (−z forward); within 0.3 of the eye
const SHOULDER := Vector3(0.2, -0.3, -0.04)
const ARM_SCALE := 0.36
const SWING_TIME := 0.28
const EQUIP_TIME := 0.22

var player: Player
var inv: Inventory
var world: VoxelWorld
var survival: Survival
var interaction: Interaction
var _held_id := -1
var _swing := 1.0             # 0..1 progress of the current swing (1 = idle)
var _equip := 0.0             # 1 → 0 while a newly selected item rises into view
var _light_t := 0.0
var _hurt := 0.0

# first person
var _fp: Node3D               # follows the camera
var _fp_rig: Node3D           # arm + item together: swings, dips and bobs as one
var _fp_hand: Node3D          # at the hand, its +y pointing back up the arm
var _fp_arm: MeshInstance3D
var _fp_item: MeshInstance3D
var _arm_mat: ShaderMaterial
var _item_mat: ShaderMaterial
# third person
var _body_root: Node3D
var _body: MobModel
var _proxy := Proxy.new()
var _armor_mesh: MeshInstance3D
var _tp_item: MeshInstance3D
var _tp_attach: BoneAttachment3D

## what MobModel.animate reads for the player's body
class Proxy:
	var type := "player"
	var dead := 0.0
	var yaw := 0.0
	var hspeed := 0.0
	var speed := 4.3
	var size := 1
	var vel_y := 0.0
	var on_ground := true
	var looking := true
	var look_at := Vector3.ZERO
	var head_y := 1.5
	var global_position := Vector3.ZERO
	var draw := 0.0
	var attack_anim := 0.0
	var sheared := false
	var sky := 1.0
	var blk := 0.0
	var hurt := 0.0
	var burn := 0.0
	var holding := false

func setup(p: Player, inventory: Inventory, w: VoxelWorld, surv: Survival, ix: Interaction) -> void:
	player = p
	inv = inventory
	world = w
	survival = surv
	interaction = ix
	_build_first_person()
	_build_body()
	Events.on("player_swing", _on_swing)
	Events.on("inventory_changed", _on_inventory)
	Events.on("hud_hotbar", _on_inventory)
	Events.on("player_hurt", _on_hurt)
	_refresh_held(true)
	_refresh_armor()

func _exit_tree() -> void:
	Events.off("player_swing", _on_swing)
	Events.off("inventory_changed", _on_inventory)
	Events.off("hud_hotbar", _on_inventory)
	Events.off("player_hurt", _on_hurt)

func _on_swing(_d: Dictionary) -> void:
	if _swing >= 0.5:      # restart only once the last swing is mostly done (keeps a steady rhythm)
		_swing = 0.0
	_proxy.attack_anim = 1.0

func _on_hurt(_d: Dictionary) -> void:
	_hurt = 0.35

func _on_inventory(_d: Dictionary) -> void:
	_refresh_held(false)
	_refresh_armor()

func _held() -> int:
	return interaction.held_id()

# ── building ──
func _material(tex: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://entities/drop_item.gdshader")
	m.set_shader_parameter("atlas", tex)
	return m

func _build_first_person() -> void:
	_fp = Node3D.new()
	player.camera.add_child(_fp)
	_fp_rig = Node3D.new()
	_fp.add_child(_fp_rig)
	_fp_hand = Node3D.new()
	_fp_rig.add_child(_fp_hand)
	_arm_mat = _material(load(MobModel.SKIN_PATH))
	_item_mat = _material(load("res://assets/textures/atlas.png"))
	_fp_arm = MeshInstance3D.new()
	_fp_arm.mesh = _arm_mesh()
	_fp_arm.material_override = _arm_mat
	_fp_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fp_arm.scale = Vector3.ONE * ARM_SCALE
	_fp_hand.add_child(_fp_arm)
	_fp_item = MeshInstance3D.new()
	_fp_item.material_override = _item_mat
	_fp_item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fp_rig.add_child(_fp_item)

## the player's right arm (from characters.json), with its shoulder pivot at the origin; faces shaded
func _arm_mesh() -> Mesh:
	var list: Array = MobModel.characters().geo.player
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in list:
		if String(p.get("tag", "")) != "armR":
			continue
		var g: Dictionary = p.geo
		var pos: Array = g.pos
		var uv: Array = g.uv
		var nv := pos.size() / 3
		var verts := []
		for i in nv:
			verts.append(Vector3(float(pos[i * 3]), float(pos[i * 3 + 1]), float(pos[i * 3 + 2])))
		var centre := Vector3.ZERO
		for v in verts: centre += v
		centre /= float(nv)
		for f in nv / 4:
			var v0 := f * 4
			var fc: Vector3 = (verts[v0] + verts[v0 + 1] + verts[v0 + 2] + verts[v0 + 3]) * 0.25
			var d := fc - centre
			var n := Vector3(signf(d.x), 0, 0) if absf(d.x) >= absf(d.y) and absf(d.x) >= absf(d.z) else (Vector3(0, signf(d.y), 0) if absf(d.y) >= absf(d.z) else Vector3(0, 0, signf(d.z)))
			var shade := 1.0 if n.y > 0.5 else (0.55 if n.y < -0.5 else (0.8 if absf(n.x) > 0.5 else 0.7))
			var cr: Vector3 = (verts[v0 + 1] - verts[v0]).cross(verts[v0 + 2] - verts[v0])
			var order := [0, 2, 1, 0, 3, 2] if cr.dot(n) > 0.0 else [0, 1, 2, 0, 2, 3]
			for k in order:
				st.set_color(Color(shade, shade, shade))
				st.set_uv(Vector2(float(uv[(v0 + k) * 2]), 1.0 - float(uv[(v0 + k) * 2 + 1])))
				st.add_vertex(verts[v0 + k])
	return st.commit()

func _build_body() -> void:
	_body_root = Node3D.new()
	add_child(_body_root)
	_body = MobModel.new("player", 0.3)
	_body_root.add_child(_body)
	_armor_mesh = MeshInstance3D.new()
	_armor_mesh.material_override = _body.mat
	_body.skel.add_child(_armor_mesh)
	_armor_mesh.skeleton = NodePath("..")
	_armor_mesh.skin = MobModel._model("player").skin
	# the held item rides on the right hand
	var arm_bone := -1
	for i in _body.parts.size():
		if String(_body.parts[i].tag) == "armR":
			arm_bone = i
	_tp_attach = BoneAttachment3D.new()
	_body.skel.add_child(_tp_attach)
	_tp_attach.bone_idx = maxi(arm_bone, 0)
	_tp_item = MeshInstance3D.new()
	_tp_item.material_override = _item_mat
	_tp_attach.add_child(_tp_item)

## armor pieces from characters.json fitted over the body parts they cover, on the body's skeleton
func _refresh_armor() -> void:
	var chars := MobModel.characters()
	var bone_of := {}
	for i in _body.parts.size():
		bone_of[String(_body.parts[i].tag)] = i
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	for slot in 4:
		var s = inv.armor[slot]
		if s == null:
			continue
		var mat := int(Items.info(int(s.id)).get("armor", {}).get("mat", 0))
		for piece in chars.armor[mat][slot]:
			var tag := String(piece.tag)
			if not bone_of.has(tag):
				continue
			var bi: int = bone_of[tag]
			var pivot: Vector3 = _body.parts[bi].pivot
			var g: Dictionary = piece.geo
			var pos: Array = g.pos
			var uv: Array = g.uv
			var nv := pos.size() / 3
			var base := verts.size()
			for i in nv:
				verts.append(pivot + Vector3(float(pos[i * 3]), float(pos[i * 3 + 1]), float(pos[i * 3 + 2])))
				uvs.append(Vector2(float(uv[i * 2]), 1.0 - float(uv[i * 2 + 1])))
				bones.append_array([bi, 0, 0, 0])
				weights.append_array([1.0, 0.0, 0.0, 0.0])
				normals.append(Vector3.UP)
			var centre := Vector3.ZERO
			for i in nv: centre += verts[base + i]
			centre /= float(nv)
			for f in nv / 4:
				var v := base + f * 4
				var d := (verts[v] + verts[v + 1] + verts[v + 2] + verts[v + 3]) * 0.25 - centre
				var n := Vector3(signf(d.x), 0, 0) if absf(d.x) >= absf(d.y) and absf(d.x) >= absf(d.z) else (Vector3(0, signf(d.y), 0) if absf(d.y) >= absf(d.z) else Vector3(0, 0, signf(d.z)))
				for k in 4: normals[v + k] = n
				var cr := (verts[v + 1] - verts[v]).cross(verts[v + 2] - verts[v])
				if cr.dot(n) > 0.0:
					idx.append_array([v, v + 2, v + 1, v, v + 3, v + 2])
				else:
					idx.append_array([v, v + 1, v + 2, v, v + 2, v + 3])
	if verts.is_empty():
		_armor_mesh.mesh = null
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_armor_mesh.mesh = mesh

func _refresh_held(force: bool) -> void:
	var id := _held()
	if id == _held_id and not force:
		return
	if not force:
		_equip = 1.0
	_held_id = id
	_proxy.holding = id > 0
	if id <= 0:
		_fp_item.mesh = null
		_tp_item.mesh = null
		return
	var m := ItemMesh.for_item(id)
	_fp_item.mesh = m
	_tp_item.mesh = m
	# first person: posed in camera space just beyond the fist (−z is away from the eye)
	if ItemMesh.is_flat(id):
		# a tool gripped in the fist: handle at the hand, head up and to the left, flat side half turned to you
		var b := Basis(Vector3.BACK, PI * 0.16) * Basis(Vector3.RIGHT, -PI * 0.2) * Basis(Vector3.UP, -PI * 0.22)
		_fp_item.transform = Transform3D(b * Basis.from_scale(Vector3.ONE * 0.13), HAND + Vector3(0.006, -0.04, -0.03))
		_tp_item.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, -PI * 0.25) * Basis.from_scale(Vector3.ONE * 0.5), Vector3(0, -0.6, 0.12))
	else:
		var b := Basis(Vector3.UP, PI * 0.25) * Basis(Vector3.RIGHT, PI * 0.08)
		_fp_item.transform = Transform3D(b * Basis.from_scale(Vector3.ONE * 0.075), HAND + Vector3(-0.008, -0.032, -0.035))
		_tp_item.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.25), Vector3(0, -0.72, 0.1))

# ── every frame ──
func _process(dt: float) -> void:
	if player == null:
		return
	var third: bool = player.view_mode != 0
	_fp.visible = not third and Game.state != Game.State.DEAD
	_body.mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if third else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_armor_mesh.cast_shadow = _body.mesh_instance.cast_shadow
	_tp_item.cast_shadow = _body.mesh_instance.cast_shadow
	_body_root.visible = Game.state != Game.State.DEAD
	_swing = minf(1.0, _swing + dt / SWING_TIME)
	_equip = maxf(0.0, _equip - dt / EQUIP_TIME)
	_hurt = maxf(0.0, _hurt - dt)
	_light_t -= dt
	if _light_t <= 0.0:
		_light_t = 0.2
		var l := world.approx_light(player.eye_position())
		var level: float = maxf(maxf(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0), 0.06)
		_arm_mat.set_shader_parameter("light_level", level)
		_item_mat.set_shader_parameter("light_level", level)
		_proxy.sky = l.x / 15.0
		_proxy.blk = l.y / 15.0
	_pose_first_person()
	_pose_body(dt)

func _pose_first_person() -> void:
	# the arm: from the shoulder (below the screen) to the hand, its +y pointing back up toward the shoulder
	var up := (SHOULDER - HAND).normalized()
	var right := up.cross(Vector3.BACK).normalized()
	var back := right.cross(up).normalized()
	_fp_hand.transform = Transform3D(Basis(right, up, back), HAND)
	_fp_arm.position = Vector3(0, 0.62 * ARM_SCALE, 0)
	# the whole rig: a swing arcs down and in around the shoulder, a new item rises into view, walking bobs
	var sw := sin(_swing * PI)
	var bob := player.bob
	var walking := 1.0 if (player.on_ground and Vector2(player.vel.x, player.vel.z).length() > 0.5) else 0.0
	var rot := Basis(Vector3.RIGHT, -sw * 0.42) * Basis(Vector3.UP, sw * 0.28)
	var t := Transform3D(Basis.IDENTITY, SHOULDER) * Transform3D(rot, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -SHOULDER)
	t.origin += Vector3(sin(bob) * 0.006, -absf(cos(bob)) * 0.006, 0.0) * walking
	t.origin.y -= _equip * 0.12
	_fp_rig.transform = t

func _pose_body(dt: float) -> void:
	_body_root.global_position = player.position
	_proxy.global_position = player.position
	_proxy.yaw = player.yaw + PI
	_proxy.hspeed = Vector2(player.vel.x, player.vel.z).length()
	_proxy.vel_y = player.vel.y
	_proxy.on_ground = player.on_ground
	_proxy.look_at = player.eye_position() + player.look_dir() * 10.0
	_proxy.attack_anim = maxf(0.0, _proxy.attack_anim - dt * 3.0)
	_proxy.hurt = _hurt
	_proxy.burn = 1.0 if (survival != null and survival.on_fire()) else 0.0
	_body.animate(_proxy, dt)
