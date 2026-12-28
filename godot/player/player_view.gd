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
var weapons: Weapons = null
var _held_id := -1
var _item_base := Transform3D()    # the held item's resting pose (the bow moves from here)
var _board: MeshInstance3D
# guns: real-size models in a first-person rig shrunk toward the eye (same image, never cut by walls)
const GUN_RIG_SCALE := 0.28
var _gun_root: Node3D
var _gun: Node3D
var _gun_parts := {}               # body, mag, pump, att_*: MeshInstance3D
var _gun_arm_r: MeshInstance3D
var _gun_arm_l: MeshInstance3D
var _gun_flash: MeshInstance3D
var _gun_round: MeshInstance3D       # the round in your fingers, on its way into a bolt gun
var _case_out := false               # this reload's spent case has flown
var _bolt_is := Vector2.ZERO         # where the bolt is drawn: lifted, back
var _bolt_what := "fresh"            # the movement the hand is in ("fresh": this gun has just been taken up)
var _bolt_f := 0.0
var _bolt_since := 0.0
var _bolt_from := Vector3.ZERO       # where the hand was as it began
var _bolt_hand := Vector3.ZERO
var _cases_seen := 0
var _run := 0.0                      # how far the gun is swung aside because you sprint
var _tilt := 0.0                     # how far the gun is turned towards you to load it
var _mag_off := 0.0                  # how far the magazine is out of it
var _dt := 0.0                       # this frame's time
var _drag := Vector2.ZERO            # how far the gun trails behind your turning (sideways, up)
var _drag_from := Vector2.ZERO       # where you looked a frame ago
var _gun_mat: ShaderMaterial
var _gun_id := -1
var _gun_att := ""
var _tp_gun: Node3D
var _bow: BowView                    # the bow, the arrow and both hands
var _tp_bow: BowModel                # ...and in the body's
var _bow_mat: ShaderMaterial
var _bow_now := BowBody.Moment.new()
# first-person casings and muzzle smoke, in the gun rig's own (camera) space so they leave the gun you see
# (world-space ones flew off from a point half a block ahead: the 1.0.9 play test's floating squares)
const FX_POOL := 12
var _fx: Array = []                # {node, vel, age, life, kind}
var _fx_next := 0
var _smoke_mats: Array = []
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
var _tp_hand: Node3D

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
	var tool := ""         # the kind of tool in hand ("pickaxe", "axe", "shovel"…; "" for anything else), for its own swing
	var aim := 0.0         # 0..1: raising a gun to aim, or drawing a bow (arms come up to the eye line)
	var aim_pitch := 0.0   # where the eyes point (radians, + up), so the arms follow it while aiming
	# what you're doing, for the model's poses: each eases 0..1 and back, so a pose blends in and out (_ease_moves)
	var crouch := 0.0
	var ride := 0.0        # on the skateboard
	var grab := 0.0        # ...holding its edge in the air
	var swim := 0.0
	var climb := 0.0       # on a ladder
	var climb_y := 0.0     # ...how far up it you've climbed (blocks), for hand over hand
	var eat := 0.0         # food at the mouth
	var sit := 0.0         # on the ground by a fire
	var fall := 0.0        # in the air (not swimming, flying or on a ladder)

## how a gun is carried when you're not aiming, in the body's space (it faces +z, its left is +x): long guns lie
## across the body at a low ready, muzzle forward, down and to the left; a pistol points ahead and down
const CARRY_AIM := 0.35       # how far the arms come up for a gun you're not aiming
const TP_CARRY_LONG := Vector2(0.75, 0.3)     # turned left, tipped down (radians)
const TP_CARRY_PISTOL := Vector2(0.1, 0.5)
const TP_GUN_BASE := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.BACK, PI), Vector3(0, -0.56, 0.02))

var hide_fp := false           # F1 (hide interface) also hides the first-person arm and item, for clean screenshots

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
	Events.on("hud_hidden", _on_hud_hidden)
	_refresh_held(true)
	_refresh_armor()

func _exit_tree() -> void:
	Events.off("player_swing", _on_swing)
	Events.off("inventory_changed", _on_inventory)
	Events.off("hud_hotbar", _on_inventory)
	Events.off("player_hurt", _on_hurt)
	Events.off("hud_hidden", _on_hud_hidden)

func _on_hud_hidden(d: Dictionary) -> void:
	hide_fp = bool(d.get("hidden", false))

func _on_swing(d: Dictionary) -> void:
	if d.get("bow", false): return      # an arrow shot: the hands know (Weapons.loosed)
	if d.get("gun", false):
		_gun_shot_fx()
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
static func item_material() -> ShaderMaterial:
	return _material(load(Blocks.ATLAS))

static func _material(tex: Texture2D) -> ShaderMaterial:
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
	_item_mat = _material(load(Blocks.ATLAS))
	_fp_arm = MeshInstance3D.new()
	_fp_arm.mesh = arm_mesh(MobModel.characters().geo[MobModel.source_model("player")])
	_fp_arm.material_override = _arm_mat
	_fp_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fp_arm.scale = Vector3.ONE * ARM_SCALE
	_fp_hand.add_child(_fp_arm)
	_fp_item = MeshInstance3D.new()
	_fp_item.material_override = _item_mat
	_fp_item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fp_rig.add_child(_fp_item)
	_gun_mat = GunModel.flat_material()
	_gun_root = Node3D.new()
	_gun_root.scale = Vector3.ONE * GUN_RIG_SCALE
	player.camera.add_child(_gun_root)
	_gun = Node3D.new()
	_gun_root.add_child(_gun)
	_gun_arm_r = _mi(GunModel.arm_mesh(), _gun_mat)
	_gun_arm_l = _mi(GunModel.arm_mesh(), _gun_mat)
	_gun.add_child(_gun_arm_r)
	_gun.add_child(_gun_arm_l)
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.vertex_color_use_as_albedo = true
	flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flash_mat.no_depth_test = true
	_gun_flash = _mi(GunModel.flash_mesh(), flash_mat)
	_gun.add_child(_gun_flash)
	_gun_round = _mi(GunModel.round_mesh(), _gun_mat)
	_gun_round.visible = false
	_gun.add_child(_gun_round)
	_gun_root.visible = false
	_bow_mat = GunModel.flat_material(true)
	_bow = BowView.new(_bow_mat)
	_bow.scale = Vector3.ONE * GUN_RIG_SCALE
	_bow.visible = false
	player.camera.add_child(_bow)
	var casing := GunModel.casing_mesh()
	var puff := QuadMesh.new()
	puff.size = Vector2(0.06, 0.06)
	# a soft round puff, not a square: white fading to clear from the middle out
	var soft := GradientTexture2D.new()
	soft.width = 32
	soft.height = 32
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	grad.add_point(0.45, Color(1, 1, 1, 0.55))
	soft.gradient = grad
	for i in FX_POOL:
		var c := _mi(casing, _gun_mat)
		c.visible = false
		_gun_root.add_child(c)
		_fx.append({"node": c, "vel": Vector3.ZERO, "spin": Vector3.ZERO, "age": 1.0, "life": 0.0, "kind": "casing"})
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.albedo_color = Color(0.85, 0.85, 0.85, 0.0)
		sm.albedo_texture = soft
		_smoke_mats.append(sm)
		var m := _mi(puff, sm)
		m.visible = false
		_gun_root.add_child(m)
		_fx.append({"node": m, "vel": Vector3.ZERO, "spin": Vector3.ZERO, "age": 1.0, "life": 0.0, "kind": "smoke", "mat": sm})

func _mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

## (re)builds the gun's parts and fitted attachments, in first person and on the third-person hand
func _build_gun(id: int, att: Array) -> void:
	for k in _gun_parts:
		(_gun_parts[k] as Node).queue_free()
	_gun_parts = {}
	if _tp_gun != null:
		_tp_gun.queue_free()
	_tp_gun = Node3D.new()
	_tp_hand.add_child(_tp_gun)
	# web: the gun sits in the right fist, barrel forward
	_tp_gun.transform = TP_GUN_BASE
	var g := GunModel.meshes(id)
	for tag in GunModel.PARTS:
		if g[tag] != null:
			var fp := _mi(g[tag], _gun_mat)
			_gun.add_child(fp)
			_gun_parts[tag] = fp
			var tp := _mi(g[tag], _gun_mat)
			tp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_tp_gun.add_child(tp)
	for k in att:
		var am := GunModel.attachment(id, String(k))
		if am != null:
			var fp := _mi(am, _gun_mat)
			# a foregrip on a pump gun rides on the pump
			(_gun_parts["pump"] if k == "grip" and _gun_parts.has("pump") else _gun).add_child(fp)
			_gun_parts["att_" + String(k)] = fp
			_tp_gun.add_child(_mi(am, _gun_mat))
	_gun_id = id
	_gun_att = str(att)
	_tilt = 0.0
	_bolt_what = "fresh"
	_cases_seen = weapons.cases if weapons != null else 0
	_mag_off = 1.0 if Guns.step_of(interaction.held()) == 1 else 0.0

## a model's right arm (its parts from characters.json) held straight, with the shoulder at the origin and faces shaded;
## an arm with an elbow has its forearm and hand in a part of their own
static func arm_mesh(list: Array) -> Mesh:
	var shoulder := Vector3.ZERO
	for p in list:
		if String(p.get("tag", "")) == "armR":
			shoulder = Vector3(float(p.pivot[0]), float(p.pivot[1]), float(p.pivot[2]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in list:
		if not (String(p.get("tag", "")) in ["armR", "foreR"]):
			continue
		var at := Vector3(float(p.pivot[0]), float(p.pivot[1]), float(p.pivot[2])) - shoulder
		var g: Dictionary = p.geo
		var pos: Array = g.pos
		var uv: Array = g.uv
		var nv := pos.size() / 3
		var verts := []
		for i in nv:
			verts.append(at + Vector3(float(pos[i * 3]), float(pos[i * 3 + 1]), float(pos[i * 3 + 2])))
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
	_armor_mesh.skin = _body.mesh_instance.skin
	# the held item rides on the right hand
	_tp_hand = _body.add_hand()
	_tp_item = MeshInstance3D.new()
	_tp_item.material_override = _item_mat
	_tp_hand.add_child(_tp_item)
	_tp_bow = BowModel.new(_bow_mat)
	_tp_bow.visible = false
	_body.skel.add_child(_tp_bow)

## armor pieces from characters.json fitted over the body parts they cover, on the body's skeleton
func _refresh_armor() -> void:
	var ids := []
	for s in inv.armor:
		ids.append(0 if s == null else int(s.id))
	_armor_mesh.mesh = MobModel.armor_mesh(_body, ids)

## how an item sits in the body's right fist (on the arm's bone): a tool by its handle, a block in the palm
static func item_in_hand(id: int) -> Transform3D:
	if ItemMesh.is_flat(id):
		return Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, -PI * 0.25) * Basis.from_scale(Vector3.ONE * 0.5), Vector3(0, -0.6, 0.12))
	return Transform3D(Basis.from_scale(Vector3.ONE * 0.25), Vector3(0, -0.72, 0.1))

func _refresh_held(force: bool) -> void:
	var id := _held()
	var hs = interaction.held()
	var att_changed := Guns.is_gun(hs) and str(hs.get("att", [])) != _gun_att
	if id == _held_id and not force and not att_changed:
		return
	if not force:
		_equip = 1.0
	_held_id = id
	_proxy.holding = id > 0 and not is_bow(id)
	_proxy.tool = String(Data.items.get(id, {}).get("tool", {}).get("type", "")) if id > 0 else ""
	if _tp_gun != null and not Guns.is_gun(interaction.held()):
		_tp_gun.queue_free()
		_tp_gun = null
		_gun_id = -1
	if id <= 0:
		_fp_item.mesh = null
		_tp_item.mesh = null
		return
	if is_bow(id):
		_bow.take_up()
		_fp_item.mesh = null
		_tp_item.mesh = null
		return
	var m := ItemMesh.for_item(id)
	_fp_item.mesh = m
	_tp_item.mesh = m
	_tp_item.transform = item_in_hand(id)
	# first person: posed in camera space just beyond the fist (−z is away from the eye)
	if Guns.is_gun(hs):
		_build_gun(id, hs.get("att", []))
		_fp_item.mesh = null
		_tp_item.mesh = null
	elif ItemMesh.is_flat(id):
		# a tool gripped in the fist: handle at the hand, head up and to the left, flat side half turned to you
		var b := Basis(Vector3.BACK, PI * 0.16) * Basis(Vector3.RIGHT, -PI * 0.2) * Basis(Vector3.UP, -PI * 0.22)
		_fp_item.transform = Transform3D(b * Basis.from_scale(Vector3.ONE * 0.13), HAND + Vector3(0.006, -0.04, -0.03))
	else:
		var b := Basis(Vector3.UP, PI * 0.25) * Basis(Vector3.RIGHT, PI * 0.08)
		_fp_item.transform = Transform3D(b * Basis.from_scale(Vector3.ONE * 0.075), HAND + Vector3(-0.008, -0.032, -0.035))
	if id == Angling.rod_id(): _fp_item.mesh = null      # (drawn in your hand by player/angling.gd: it bends)
	_item_base = _fp_item.transform

static func is_bow(id: int) -> bool:
	return id == int(Data.item_ids.get("BOW", -1))

# ── every frame ──
func _process(dt: float) -> void:
	if player == null:
		return
	_dt = dt
	_pose_board()
	var third: bool = player.view_mode != 0
	_fp.visible = not third and not hide_fp and Game.state != Game.State.DEAD
	_body.mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if third else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_armor_mesh.cast_shadow = _body.mesh_instance.cast_shadow
	_tp_item.cast_shadow = _body.mesh_instance.cast_shadow
	if _tp_bow.shadow != _body.mesh_instance.cast_shadow: _tp_bow.cast(_body.mesh_instance.cast_shadow)
	# the gun in the body's hand too: in first person it only casts its shadow. Drawn, it rose into view beside the
	# first-person gun when aiming (the play test's "ghost gun" and the model inside the scope)
	if _tp_gun != null:
		for c in _tp_gun.get_children():
			if c is GeometryInstance3D and (c as GeometryInstance3D).cast_shadow != _body.mesh_instance.cast_shadow:
				(c as GeometryInstance3D).cast_shadow = _body.mesh_instance.cast_shadow
	_body_root.visible = Game.state != Game.State.DEAD
	_swing = minf(1.0, _swing + dt / SWING_TIME)
	_equip = maxf(0.0, _equip - dt / EQUIP_TIME)
	_hurt = maxf(0.0, _hurt - dt)
	_light_t -= dt
	if _light_t <= 0.0:
		_light_t = 0.2
		var l := world.light_for_things(player.eye_position())
		# a torch or lava bucket in the hand lights the arm and itself (and the body in third person)
		var hand := float(Interaction.hand_light_of(interaction.held_id())) / 15.0 if interaction != null else 0.0
		var level: float = maxf(maxf(maxf(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0), hand), 0.06)
		_arm_mat.set_shader_parameter("light_level", level)
		_item_mat.set_shader_parameter("light_level", level)
		_gun_mat.set_shader_parameter("light_level", level)
		_bow_mat.set_shader_parameter("light_level", level)
		_proxy.sky = l.x / 15.0
		_proxy.blk = maxf(l.y / 15.0, hand)
	_pose_first_person()
	_pose_body(dt if Game.state != Game.State.PAUSED else 0.0)   # no jogging on the spot behind the pause menu
	_update_fx(dt)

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
	# eating: the food comes up to the mouth and bobs with each bite
	if interaction != null and interaction.eating >= 0.0:
		var e := _ease(interaction.eating * 4.0)
		t.origin += Vector3(-0.09, 0.06 + sin(interaction.eating * 21.0) * 0.012, 0.03) * e
		t.basis = Basis(Vector3.UP, 0.5 * e) * t.basis
	_fp_rig.transform = t
	_pose_weapon()

## guns: from the hip toward the centre when aiming, kick back on each shot, dip and roll to reload, turn
## over to inspect; the bow has hands of its own (bow_view.gd)
func _pose_weapon() -> void:
	var bow_held := weapons != null and is_bow(_held_id)
	_bow.visible = bow_held and _fp.visible
	if bow_held:
		_gun_root.visible = false
		_fp_item.visible = false
		_fp_arm.visible = false
		_pose_bow()
		return
	if weapons == null or _held_id <= 0:
		if _gun_root != null:
			_gun_root.visible = false
		_fp_arm.visible = true
		return
	var tf := _item_base
	var gun_held := Guns.is_gun(interaction.held())
	_gun_root.visible = gun_held and player.view_mode == 0 and _fp.visible
	if gun_held:
		_fp_item.visible = false
		_fp_arm.visible = false
		_pose_gun()
		return
	else:
		_fp_arm.visible = true
		_fp_item.visible = not player.riding()   # the board is under your feet, not in your hand
	_tp_item.visible = not player.riding()
	_fp_item.transform = tf

static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

## the gun in first person (port of the web drawGun): hip or sights, kick, sprint carry, reload tilt with the
## magazine dropping out and back (or the pump working shell by shell), the inspect turn, two hands, flash
func _pose_gun() -> void:
	var g := GunModel.meshes(_gun_id)
	var sight: float = g.sight
	var a := _ease(weapons.ads)
	var k := weapons.kick
	var bob := player.bob
	# with a reflex sight the eye looks through its window, above the iron sights
	var held = interaction.held()
	var ads_y := float(g.ads_sight)
	if Guns.has_att(held, "scope") and Weapons.scope_style(held) == "reflex":
		ads_y = GunModel.reflex_eye(_gun_id)
	var hx := 0.24
	var hy := -0.22 - sight * 0.4
	var hz := -0.42
	var walk := 1.0 if (player.on_ground and Vector2(player.vel.x, player.vel.z).length() > 0.5) else 0.0
	var pos := Vector3(lerpf(hx, 0.0, a) + sin(bob) * 0.012 * (1.0 - a) * walk,
		lerpf(hy, -ads_y, a) - absf(cos(bob)) * 0.014 * (1.0 - a) * walk - _equip * 0.4,
		lerpf(hz, float(g.ads_z), a) + k * 0.05)
	var m := Transform3D(Basis.IDENTITY, pos) * Transform3D(Basis(Vector3.UP, 0.05 * (1.0 - a)) * Basis(Vector3.RIGHT, k * 0.09 + float(g.ads_pitch) * a), Vector3.ZERO)
	m = _trailing(float(Guns.spec(_gun_id).get("drag", 1.0)), lerpf(1.0, 0.12, _ease(weapons.ads))) * m
	# laid on a block it sinks onto it, a hair
	m.origin.y -= 0.007 * weapons.rested * a
	m = m * _shove()
	# swung aside while you sprint; a gun that shoots on the run comes round for that, and stays up a moment
	_run = move_toward(_run, 1.0 if player.sprinting and weapons.ads < 0.3 and not weapons.shooting_on_the_run() else 0.0, _dt * (14.0 if weapons.shooting_on_the_run() else 6.0))
	var r := _ease(_run)
	m = m * Transform3D(Basis(Vector3.UP, 0.6 * r) * Basis(Vector3.RIGHT, -0.35 * r), Vector3(0.04, -0.08, 0.02) * r)
	var mag_off := 0.0
	var pump_off := 0.0
	var reload_roll := Basis.IDENTITY
	var shells: bool = Guns.spec(_gun_id).get("shells", false)
	var hand := HAND_R
	_gun_round.visible = false
	var arm_up := 1.15
	if _gun_parts.has("bolt"):
		hand = _pose_bolt(g)
		if weapons.work == "" and Guns.step_of(held) in [0, 3]:
			# up to the eye the forearm hangs straight down, or it would fill the lower half of the view
			hand += Vector3(0.0, -0.05, -0.02) * a
			arm_up += 0.55 * a
	# the turn towards you while you load. It never jumps: broken off, or taken up again halfway, it comes from where it is
	var p := weapons.progress()
	var bolt_gun := _gun_parts.has("bolt")
	var want := 0.0
	if bolt_gun:
		# all the way over to put rounds in, a little to work the bolt, hardly at all with it at the eye
		if weapons._filling or weapons.work == "load" or weapons.clearing: want = 1.0
		elif weapons.work != "" and not (weapons.work == "shut" and weapons._done): want = 0.30 * (1.0 - 0.8 * a)
	elif p >= 0.0:
		want = _ease(minf(1.0, p * 4.0)) * _ease(minf(1.0, (1.0 - p) * 5.0))
	_tilt = move_toward(_tilt, want, _dt * (3.6 if bolt_gun else 7.0))
	if bolt_gun:
		# down off the shoulder and in towards the middle, its right side and the open breech turned up to you
		reload_roll = Basis(Vector3.UP, 0.10 * _tilt) * Basis(Vector3.BACK, 0.42 * _tilt) * Basis(Vector3.RIGHT, 0.10 * _tilt)
		m = m * Transform3D(reload_roll, Vector3(-0.07 * _tilt, 0.035 * _tilt, -0.06 * _tilt))
	else:
		# in toward the middle and a little up, rolled so the magazine well turns to face you, muzzle slightly up
		# (it used to dip and roll the other way, out to the corner behind the hotbar)
		reload_roll = Basis(Vector3.BACK, -0.6 * _tilt) * Basis(Vector3.RIGHT, 0.12 * _tilt)
		m = m * Transform3D(reload_roll, Vector3(-0.09 * _tilt, 0.06 * _tilt, 0.03 * _tilt))
		if not shells:
			# the magazine: out and back in, and left out while the reload waits halfway
			var off := 1.0 if Guns.step_of(held) == 1 else 0.0
			if p >= 0.0 and not weapons.clearing:
				off = 0.0 if p < 0.15 else (_ease((p - 0.15) / 0.25) if p < 0.4 else (1.0 if p < 0.55 else (1.0 - _ease((p - 0.55) / 0.25) if p < 0.8 else 0.0)))
			_mag_off = move_toward(_mag_off, off, _dt * 7.0)
			mag_off = _mag_off
			# a stuck case flies when it comes free
			if weapons.clearing and weapons.reload_stage > 0 and not _case_out:
				_emit_case(g)
			_case_out = weapons.clearing and weapons.reload_stage > 0
		elif p >= 0.0:
			pump_off = sin(p * PI) * 0.02
	if weapons.inspect > 0.0:
		var t := 1.0 - weapons.inspect / 2.2
		var side := _ease(minf(1.0, t * 3.0)) * _ease(minf(1.0, (1.0 - t) * 3.0))
		var flip := sin((t - 0.35) / 0.4 * PI) * 1.6 if (t > 0.35 and t < 0.75) else 0.0
		m = m * Transform3D(Basis(Vector3.UP, 1.25 * side) * Basis(Vector3.BACK, flip), Vector3(-0.12 * side, 0.04 * side, 0.04 * side))
	if weapons.pump > 0.0:
		pump_off = sin((1.0 - weapons.pump / 0.55) * PI) * 0.09
	_gun.transform = m
	var mag_t := Transform3D(Basis.IDENTITY, Vector3(0, -0.22 * mag_off, 0.05 * mag_off))
	for part in ["mag", "att_mag"]:
		if _gun_parts.has(part):
			(_gun_parts[part] as Node3D).transform = mag_t
			(_gun_parts[part] as Node3D).visible = p >= 0.0 or mag_off < 0.98      # left out, there's none to see
	if _gun_parts.has("pump"): (_gun_parts.pump as Node3D).transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, pump_off))
	# hands: the right on the grip, the left on the fore-end (or reaching for a fresh magazine)
	_gun_arm_r.transform = Transform3D(Basis(Vector3.RIGHT, arm_up) * Basis(Vector3.UP, 0.28) * Basis.from_scale(Vector3.ONE * 0.8), hand) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.24))
	var fore = g.fore
	if fore == null and p >= 0.0 and mag_off > 0.1:
		fore = Vector3(0, -0.12 - 0.2 * mag_off, -0.08)
	_gun_arm_l.visible = fore != null
	if fore != null:
		var f: Vector3 = fore
		# the left forearm keeps pointing back to the shoulder while the gun rolls for a reload (rolled with the gun,
		# it swung out across the screen)
		_gun_arm_l.transform = Transform3D(reload_roll.inverse() * Basis(Vector3.RIGHT, 0.75) * Basis(Vector3.UP, -0.75) * Basis.from_scale(Vector3.ONE * 0.8), Vector3(f.x - 0.01, f.y - 0.02, f.z + pump_off)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.26))
	_gun_flash.visible = weapons.flash > 0.0
	if _gun_flash.visible:
		_gun_flash.transform = Transform3D(Basis(Vector3.BACK, randf() * TAU).scaled(Vector3.ONE * randf_range(0.8, 1.15)), g.muzzle)
	# through a scope you see the scope's view, not the gun (a reflex sight keeps the gun in view under the dot)
	if weapons.through_scope():
		_gun_root.visible = false

## a heavy gun follows your turning late and comes to rest softly; at the eye it hardly may, or you couldn't aim
func _trailing(heavy: float, loose: float) -> Transform3D:
	var look := Vector2(player.yaw, player.pitch)
	var turned := look - _drag_from
	_drag_from = look
	if absf(turned.x) > 1.0 or absf(turned.y) > 1.0: turned = Vector2.ZERO      # put somewhere else, not turned
	_drag = (_drag + turned * 0.35 * heavy).limit_length(0.10 * heavy) * exp(-_dt * lerpf(14.0, 7.0, minf(1.0, heavy / 1.5)))
	return Transform3D(Basis(Vector3.UP, -_drag.x * loose) * Basis(Vector3.RIGHT, -_drag.y * loose), Vector3(_drag.x, -_drag.y, 0.0) * 0.12 * loose)

## the bow: what you do, told to the hands
func _pose_bow() -> void:
	_bow.draw = weapons.draw
	_bow.drawing = weapons._drawing
	_bow.loosed = weapons.loosed
	_bow.arrows = player.creative or inv.count(int(Data.item_ids.ARROW)) > 0
	_bow.bob = player.bob
	_bow.walking = 1.0 if (player.on_ground and Vector2(player.vel.x, player.vel.z).length() > 0.5) else 0.0
	_bow.running = player.sprinting
	_bow.equip = _equip
	_bow.swing = _swing
	_bow.trail = _trailing(0.5, lerpf(1.0, 0.25, _bow.raised()))
	var was := _bow.nock
	_bow.step(_dt if Game.state != Game.State.PAUSED else 0.0)
	if was < BowView.AT_BELT and _bow.nock >= BowView.AT_BELT and _bow.arrows: Events.emit_event("sfx", {"name": "arrow_fetch"})
	elif was < 1.0 and _bow.ready(): Events.emit_event("sfx", {"name": "arrow_nock"})

## the shove: drawn back a moment, the butt round and forward, and home. It lands where Weapons.STRIKE_LANDS says
func _shove() -> Transform3D:
	var t := Weapons.STRIKE_TIME - weapons.strike_t
	if weapons.strike_t <= 0.0 or t >= Weapons.STRIKE_BUSY:
		return Transform3D.IDENTITY
	var lands := Weapons.STRIKE_LANDS
	var out := _ease(t / lands) if t < lands else 1.0 - _ease((t - lands) / (Weapons.STRIKE_BUSY - lands))
	var back := sin(minf(1.0, t / (lands * 0.6)) * PI) * 0.35
	return Transform3D(Basis(Vector3.UP, 0.95 * out) * Basis(Vector3.BACK, 0.35 * out) * Basis(Vector3.RIGHT, 0.25 * out), Vector3(-0.10 * out, 0.05 * out, -0.16 * out + 0.05 * back))

const HAND_R := Vector3(0, -0.05, 0.02)      # where the right hand holds a gun

## the bolt and the hand that works it (Weapons.work, bolt_at): up and back; down to the belt for a round and the round pressed in,
## as often as one goes in; forward and down. Every movement starts from where the hand is. Returns where the right hand is
func _pose_bolt(g: Dictionary) -> Vector3:
	var what := weapons.work
	var f := 0.0
	if weapons.clearing:      # a stuck case: the bolt up and tugged back, and it stays open
		what = "open"
		f = weapons.progress()
	elif what != "": f = clampf(weapons.work_t / float(Guns.spec(_gun_id).work[what]), 0.0, 1.0)
	var open := Guns.step_of(interaction.held()) == 1
	var to := Weapons.bolt_at(what, f) if what != "" else (Vector2.ONE if open else Vector2.ZERO)
	if _bolt_what == "fresh": _bolt_is = to
	_bolt_is = Vector2(move_toward(_bolt_is.x, to.x, _dt * 16.0), move_toward(_bolt_is.y, to.y, _dt * 14.0))
	if what != _bolt_what or f < _bolt_f:
		_bolt_from = _bolt_hand if _bolt_what != "fresh" else HAND_R
		_bolt_what = what
		_bolt_since = 0.0
	_bolt_f = f
	_bolt_since += _dt
	var axis: Vector3 = g.bolt_axis
	var bolt := Transform3D(Basis.IDENTITY, axis + Vector3(0, 0, 0.078 * _bolt_is.y)) * Transform3D(Basis(Vector3.BACK, 1.15 * _bolt_is.x), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -axis)
	(_gun_parts.bolt as Node3D).transform = bolt
	if weapons.cases != _cases_seen:
		_cases_seen = weapons.cases
		if player.view_mode == 0: _emit_fx("casing", _gun.transform * Vector3(0.02, 0.055, -0.05), Vector3(randf_range(1.5, 1.9), randf_range(2.3, 2.8), randf_range(0.3, 0.7)), 0.6)
	var knob: Vector3 = bolt * (g.bolt_knob as Vector3) + Vector3(0.048, -0.052, 0.03)
	const BELT := Vector3(0.13, -0.34, 0.16)
	const PORT := Vector3(0.052, 0.022, -0.05)
	_gun_round.visible = false
	var at := HAND_R
	match what:
		"open": at = _bolt_from.lerp(knob, _ease(f / 0.16))
		"shut": at = _bolt_from.lerp(knob, _ease(f / 0.12)) if f < 0.80 else knob.lerp(HAND_R, _ease((f - 0.80) / 0.20))
		"load":
			if f < 0.30: at = _bolt_from.lerp(BELT, _ease(f / 0.30))
			else:
				var near := BELT.lerp(PORT, _ease((f - 0.32) / 0.30))
				# the round goes in under the thumb: forward and down into the breech, and the hand comes off it again
				var press := _ease((f - 0.60) / 0.13)
				at = near + Vector3(0, -0.008, -0.012) * press + Vector3(0.010, 0.012, 0.014) * _ease((f - 0.78) / 0.22)
				_gun_round.visible = f < 0.76
				_gun_round.position = near + Vector3(-0.034, 0.05, -0.03) + Vector3(-0.012, -0.03, -0.02) * press
		_: at = _bolt_from.lerp(HAND_R, _ease(_bolt_since / 0.2))
	_bolt_hand = at
	return at

## a shot in first person: a casing flicked up and out of the right side (not for the pump gun, which ejects as it
## pumps, nor a bolt gun: _pose_bolt), and a soft puff or two of smoke drifting off the muzzle
func _gun_shot_fx() -> void:
	if player.view_mode != 0 or not _gun_root.visible or _gun_id <= 0:
		return
	var g := GunModel.meshes(_gun_id)
	var spec := Guns.spec(_gun_id)
	if not spec.get("pump", false) and not spec.get("bolt", false) and not Guns.jammed(interaction.held()):
		_emit_case(g)
	for i in Settings.scaled_count(5 if spec.get("bolt", false) else 2, Settings.particle_density()):
		var mz := _gun.transform * (g.muzzle as Vector3)
		_emit_fx("smoke", mz + Vector3(randf_range(-0.01, 0.01), randf_range(-0.01, 0.01), 0), Vector3(randf_range(-0.05, 0.05), randf_range(0.12, 0.2), -0.1), randf_range(0.35, 0.5))

func _emit_case(g: Dictionary) -> void:
	if player.view_mode != 0: return
	var port := _gun.transform * Vector3(0.03, float(g.sight) * 0.7, float((g.muzzle as Vector3).z) * 0.25)
	_emit_fx("casing", port, Vector3(randf_range(2.2, 2.8), randf_range(1.8, 2.4), randf_range(0.2, 0.6)), 0.55)

func _emit_fx(kind: String, at: Vector3, vel: Vector3, life: float) -> void:
	for n in _fx.size():
		var i := (_fx_next + n) % _fx.size()
		var f: Dictionary = _fx[i]
		if f.kind == kind and f.age >= f.life:
			_fx_next = (i + 1) % _fx.size()
			f.age = 0.0
			f.life = life
			f.vel = vel
			f.spin = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
			var node: Node3D = f.node
			node.position = at
			node.rotation = Vector3(0, randf() * TAU, 0) if kind == "casing" else Vector3(0, 0, randf() * TAU)
			node.scale = Vector3.ONE
			node.visible = true
			return

func _update_fx(dt: float) -> void:
	for f in _fx:
		if f.age >= f.life:
			continue
		var node: Node3D = f.node
		f.age += dt
		if f.age >= f.life or player.view_mode != 0:
			f.age = f.life
			node.visible = false
			continue
		var t: float = f.age / f.life
		if f.kind == "casing":
			f.vel.y -= 14.0 * dt   # rig units: the rig is drawn at GUN_RIG_SCALE, so this falls like real brass
			node.position += f.vel * dt
			node.rotation += f.spin * dt
		else:
			node.position += f.vel * dt
			node.scale = Vector3.ONE * (1.0 + t * 1.6)
			(f.mat as StandardMaterial3D).albedo_color.a = 0.45 * (1.0 - t) * minf(1.0, t * 8.0)

## the skateboard under your feet while riding, spinning through tricks
func _pose_board() -> void:
	var riding := player.riding()
	if not riding:
		if _board != null:
			_board.visible = false
		return
	if _board == null:
		_board = MeshInstance3D.new()
		_board.mesh = MobModel._model("skateboard").mesh
		_board.material_override = _body.mat
		add_child(_board)
	_board.visible = true
	var b: Dictionary = player.board
	var basis := Basis(Vector3.UP, float(b.heading) + PI)
	var cur = b.cur
	if cur != null:
		var k := clampf(float(cur.t) / float(cur.dur), 0.0, 1.0)
		if String(cur.name) == "Kickflip":
			basis = basis * Basis(Vector3.BACK, k * TAU)
		else:
			basis = basis * Basis(Vector3.UP, k * TAU)
	elif not player.on_ground and Input.is_action_pressed("sneak"):
		basis = basis * Basis(Vector3.RIGHT, 0.3)   # grab
	_board.global_transform = Transform3D(basis, player.view_pos() + Vector3(0, 0.02, 0))

const MOVE_EASE := 10.0        # per second: a pose is nearly there in a quarter of a second
func _ease_moves(dt: float) -> void:
	var k := minf(1.0, dt * MOVE_EASE)
	var riding := player.riding()
	var wet := player.in_water and not player.on_ground and not riding
	var climbing := player.on_ladder and not player.on_ground
	var want := {
		"crouch": player.sneaking and not riding and not climbing and not wet,
		"ride": riding,
		"grab": riding and not player.on_ground and player.board.get("cur") == null and Input.is_action_pressed("sneak"),
		"swim": wet and not climbing,
		"climb": climbing,
		"eat": interaction != null and interaction.eating >= 0.0,
		"fall": not player.on_ground and not wet and not climbing and not player.flying and not riding,
	}
	for f in want:
		var now: float = _proxy.get(f)
		var to := 1.0 if want[f] else 0.0
		now += (to - now) * k
		_proxy.set(f, to if absf(to - now) < 0.004 else now)
	if climbing:
		_proxy.climb_y += player.vel.y * dt

func _pose_body(dt: float) -> void:
	_ease_moves(dt)
	var riding := player.riding()
	var at := player.view_pos()   # drawn between physics ticks, with the camera (Player.view_pos)
	_body_root.global_position = at + Vector3(0, 0.16 if riding else 0.0, 0)
	_proxy.global_position = at
	_proxy.yaw = (float(player.board.heading) + PI * 1.5) if riding else player.yaw + PI
	_proxy.hspeed = 0.0 if riding else Vector2(player.vel.x, player.vel.z).length()
	_proxy.vel_y = player.vel.y
	_proxy.on_ground = player.on_ground
	_proxy.look_at = player.eye_position() + player.look_dir() * 10.0
	_proxy.attack_anim = maxf(0.0, _proxy.attack_anim - dt * 3.0)
	_proxy.hurt = _hurt
	_proxy.burn = 1.0 if (survival != null and survival.on_fire()) else 0.0
	# third person: raise the gun to the eye when aiming
	var want_aim := 0.0
	if weapons != null and not riding:
		if Guns.is_gun(interaction.held()):
			want_aim = maxf(weapons.ads, CARRY_AIM)   # a gun is carried half raised, all the way up when aiming
	_proxy.aim += (want_aim - _proxy.aim) * minf(1.0, dt * 12.0)
	_proxy.aim_pitch = player.pitch
	# (the gun lies along the arm in the fist, so raising the arm points the barrel where you aim)
	var bow_held := is_bow(_held_id) and not riding
	_tp_bow.visible = bow_held
	if bow_held:
		_bow_now.raised = _bow.raised()
		_bow_now.pull = _bow.string_back()
		_bow_now.pitch = player.pitch
		_bow_now.nock = _bow.nock
		_bow_now.arrows = _bow.arrows
		BowBody.reach(_body, _bow_now)
	else: _body.reach = {}
	_body.animate(_proxy, dt)
	if bow_held: BowBody.hold(_body, _tp_bow, _bow_now)
	_pose_carried_gun()

## the gun in the body's hand: carried (TP_CARRY_*) until you aim, then along the arm, which points where you look
func _pose_carried_gun() -> void:
	if _tp_gun == null or not is_instance_valid(_tp_gun):
		return
	_tp_gun.transform = gun_carried(_gun_id, _body.hand_turn(), clampf((_proxy.aim - CARRY_AIM) / (1.0 - CARRY_AIM), 0.0, 1.0))

## where a gun sits on an arm turned by `arm`: aimed 0 carried across the body, 1 along the arm
static func gun_carried(id: int, arm: Quaternion, aimed: float) -> Transform3D:
	var c := TP_CARRY_PISTOL if id == int(Data.item_ids.get("SIDEARM", 0)) else TP_CARRY_LONG
	var along := TP_GUN_BASE.basis.get_rotation_quaternion()
	# the barrel along +z, upright (what TP_GUN_BASE gives on an arm held straight out), then turned and tipped
	var ahead := Quaternion(Vector3.RIGHT, -PI * 0.5) * along
	var carried := arm.inverse() * (Quaternion(Vector3.UP, c.x) * Quaternion(Vector3.RIGHT, c.y) * ahead)
	return Transform3D(Basis(carried.slerp(along, aimed)), TP_GUN_BASE.origin)

## a gun and its fitted attachments for a body's hand (the inventory's 3D you)
static func gun_in_hand(id: int, att: Array, gun_mat: Material) -> Node3D:
	var n := Node3D.new()
	var g := GunModel.meshes(id)
	var list := GunModel.PARTS.map(func(tag): return g[tag])
	for k in att:
		list.append(GunModel.attachment(id, String(k)))
	for m in list:
		if m != null:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = gun_mat
			n.add_child(mi)
	return n
