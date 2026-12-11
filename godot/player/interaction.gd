class_name Interaction
extends Node3D
## Aiming, breaking and placing blocks, and the hotbar (stage 1: a 9-slot hotbar; the full inventory
## comes in stage 2). Survival: breaking takes time and the block goes into the hotbar; placing uses it.
## Creative: an endless palette, instant breaking.

const REACH := 5.0
const CRACK_STAGES := 10

var player: Player
var world: VoxelWorld
var target := {}                   # raycast result or {}
var selected := 0
var hotbar: Array = []             # 9 × {"id": int, "count": int}
var _break_pos := Vector3i(0, -999, 0)
var _break_progress := 0.0
var _break_sound := 0.0
var _use_cooldown := 0.0
var _creative_cooldown := 0.0
var _outline: MeshInstance3D
var _crack: MeshInstance3D
var _crack_mat: StandardMaterial3D

const CREATIVE_PALETTE := ["GRASS", "DIRT", "STONE", "COBBLE", "PLANKS", "LOG", "GLASS", "TORCH", "SAND"]

func setup(p: Player, w: VoxelWorld, creative: bool) -> void:
	player = p
	world = w
	hotbar = []
	for i in 9:
		hotbar.append({"id": 0, "count": 0})
	if creative:
		for i in CREATIVE_PALETTE.size():
			hotbar[i] = {"id": int(Data.block_ids.get(CREATIVE_PALETTE[i], 0)), "count": 1}
	_build_outline()
	_build_crack()
	_announce()

func _announce() -> void:
	Events.emit_event("hud_hotbar", {"slots": hotbar, "selected": selected})

func _build_outline() -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var e := 0.002
	var c := [Vector3(-e, -e, -e), Vector3(1 + e, -e, -e), Vector3(1 + e, -e, 1 + e), Vector3(-e, -e, 1 + e),
		Vector3(-e, 1 + e, -e), Vector3(1 + e, 1 + e, -e), Vector3(1 + e, 1 + e, 1 + e), Vector3(-e, 1 + e, 1 + e)]
	for pair in [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
		im.surface_add_vertex(c[pair[0]]); im.surface_add_vertex(c[pair[1]])
	im.surface_end()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0, 0, 0, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_outline = MeshInstance3D.new()
	_outline.mesh = im
	_outline.material_override = mat
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.visible = false
	add_child(_outline)

## a cube a hair bigger than a block, every face showing the whole crack tile
func _build_crack() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := 0.004
	for f in 6:
		var corners: Array = ChunkMesher.FC[f]
		var n: Vector3 = ChunkMesher.N[f]
		var pts := []
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k in 4:
			var c: Array = corners[k]
			pts.append(Vector3(c[0], c[1], c[2]) * (1.0 + 2.0 * e) - Vector3(e, e, e))
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(n); st.set_uv(uvs[k]); st.add_vertex(pts[k])
	_crack_mat = StandardMaterial3D.new()
	_crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_crack_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crack_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_crack_mat.albedo_color = Color(1, 1, 1, 0.85)
	_crack = MeshInstance3D.new()
	_crack.mesh = st.commit()
	_crack.material_override = _crack_mat
	_crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crack.visible = false
	add_child(_crack)

func _crack_texture(stage: int) -> Texture2D:
	var t := AtlasTexture.new()
	t.atlas = load("res://assets/textures/atlas.png")
	var tile := int(Data.tiles.get("crackBase", 128)) + stage
	t.region = Rect2((tile % 16) * 64 + 16, (tile / 16) * 64 + 16, 32, 32)
	return t

func held_id() -> int:
	return int(hotbar[selected].id)

func _unhandled_input(event: InputEvent) -> void:
	if not Game.is_playing():
		return
	for i in 9:
		if event.is_action_pressed("hotbar_%d" % (i + 1)):
			select(i)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: select((selected + 1) % 9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP: select((selected + 8) % 9)
	if event.is_action_pressed("pick") and not target.is_empty():
		pick(int(target.id))
	if event.is_action_pressed("use"):
		_use_cooldown = 0.0
	if event.is_action_pressed("drop") and hotbar[selected].count > 0 and not player.creative:
		hotbar[selected].count -= 1
		if hotbar[selected].count <= 0: hotbar[selected] = {"id": 0, "count": 0}
		_announce()

func select(i: int) -> void:
	selected = i
	_announce()

## pick block: select it in the hotbar if present, or (creative) put it in the current slot
func pick(id: int) -> void:
	for i in 9:
		if int(hotbar[i].id) == id:
			select(i)
			return
	if player.creative:
		hotbar[selected] = {"id": id, "count": 1}
		_announce()

func _physics_process(dt: float) -> void:
	if player == null or not Game.is_playing():
		_outline.visible = false
		_crack.visible = false
		return
	target = world.raycast(player.eye_position(), player.look_dir(), REACH)
	_outline.visible = not target.is_empty()
	if _outline.visible:
		var p: Vector3i = target.pos
		_outline.global_position = Vector3(p)
	_use_cooldown -= dt
	_creative_cooldown -= dt
	if Input.is_action_pressed("attack") and not target.is_empty():
		_break(dt)
	else:
		_break_progress = 0.0
		_crack.visible = false
	if Input.is_action_pressed("use") and not target.is_empty() and _use_cooldown <= 0.0:
		_use_cooldown = 0.25
		_place()

func _break(dt: float) -> void:
	var p: Vector3i = target.pos
	var id := int(target.id)
	var hard := Blocks.hardness[id]
	if hard < 0.0:
		return  # unbreakable
	if player.creative:
		if _creative_cooldown <= 0.0:
			_creative_cooldown = 0.18
			_remove(p, id)
		return
	if p != _break_pos:
		_break_pos = p
		_break_progress = 0.0
	var time: float = max(0.05, hard * 1.5)   # by hand; tools come in stage 2
	_break_progress += dt / time
	_break_sound -= dt
	if _break_sound <= 0.0:
		_break_sound = 0.24
		Events.emit_event("sfx", {"name": "dig", "mat": Blocks.sounds[id], "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5), "vol": 0.6})
	var stage: int = clamp(int(_break_progress * CRACK_STAGES), 0, CRACK_STAGES - 1)
	_crack.visible = true
	_crack.global_position = Vector3(p)
	if _crack.get_meta("stage", -1) != stage:
		_crack.set_meta("stage", stage)
		_crack_mat.albedo_texture = _crack_texture(stage)
	if _break_progress >= 1.0:
		_break_progress = 0.0
		_crack.visible = false
		_remove(p, id)
		_add_to_hotbar(id)

func _remove(p: Vector3i, id: int) -> void:
	if world.set_block(p.x, p.y, p.z, Blocks.AIR):
		Events.emit_event("sfx", {"name": "break", "mat": Blocks.sounds[id], "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
		Events.emit_event("block_broken", {"pos": p, "id": id})
		# plants on top of a broken block go with it
		var above := world.get_block(p.x, p.y + 1, p.z)
		if Blocks.model[above] == Blocks.M_CROSS:
			world.set_block(p.x, p.y + 1, p.z, Blocks.AIR)

func _drop_id(id: int) -> int:
	var d = Data.blocks[id].get("drop", id)
	if d is float or d is int:
		return int(d)
	return id if String(d).begins_with("rule:") and Blocks.model[id] != Blocks.M_CROSS and Blocks.layer[id] != 1 else 0

func _add_to_hotbar(id: int) -> void:
	var drop := _drop_id(id)
	if drop <= 0 or not Data.is_block(drop):
		return
	for s in hotbar:
		if int(s.id) == drop and int(s.count) < 64:
			s.count += 1
			_announce()
			return
	for i in 9:
		if int(hotbar[i].count) == 0:
			hotbar[i] = {"id": drop, "count": 1}
			_announce()
			return

func _place() -> void:
	var slot: Dictionary = hotbar[selected]
	var id := int(slot.id)
	if id <= 0 or not Data.is_block(id) or (not player.creative and int(slot.count) <= 0):
		return
	var tp: Vector3i = target.pos
	var p: Vector3i = tp + Vector3i(target.normal)
	# replaceable blocks (tall grass, water) are placed into directly
	if Blocks.replaceable[int(target.id)] == 1:
		p = tp
	if Blocks.replaceable[world.get_block(p.x, p.y, p.z)] == 0:
		return
	# plants need ground under them
	if Blocks.model[id] == Blocks.M_CROSS and Blocks.solid[world.get_block(p.x, p.y - 1, p.z)] == 0:
		return
	# never inside yourself
	if Blocks.solid[id] == 1:
		var me := AABB(player.position - Vector3(Player.HALF_W, 0, Player.HALF_W), Vector3(Player.HALF_W * 2, Player.HEIGHT, Player.HALF_W * 2))
		if me.intersects(AABB(Vector3(p), Vector3.ONE)):
			return
	if world.set_block(p.x, p.y, p.z, id):
		Events.emit_event("sfx", {"name": "place", "mat": Blocks.sounds[id], "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
		if not player.creative:
			slot.count -= 1
			if int(slot.count) <= 0:
				hotbar[selected] = {"id": 0, "count": 0}
			_announce()
