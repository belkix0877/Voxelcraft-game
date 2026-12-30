class_name Interaction
extends Node3D
## What the player does with their hands: aiming (blocks and mobs), breaking blocks with tool speeds and
## wear, drops, placing blocks (facing, log axis, support rules), using blocks (workbench, furnace,
## chest), eating, attacking, shearing, picking blocks, dropping items, and the hotbar.
## Rules ported from the web version (17_game.js); the inventory and screens talk through Events.

const REACH := 5.0
const CRACK_STAGES := 10
const CREATIVE_PALETTE := ["GRASS", "DIRT", "STONE", "COBBLE", "PLANKS", "LOG", "GLASS", "TORCH", "SAND"]
## block interactions that arrive in stage 3 (told to the player instead of silently doing nothing)
const LATER := {}

var player: Player
var world: VoxelWorld
var inv: Inventory
var survival: Survival
var block_entities: BlockEntities
var mobs = null                    # MobManager (duck-typed: raycast, hit, use_item)
var sim: WorldSim = null           # growth (bone meal) and liquids
var felling: Felling = null       # a tree you cut through comes down
var lies := false                 # what breaks now isn't your doing: its drops stay where it broke
var surveyor: Surveyor = null      # the Surveyor's Quill takes both buttons while it's in your hand
var angling: Angling = null        # the hand line takes right-click, and attack while it's out
var weapons: Weapons = null        # guns take both buttons, the bow takes right-click
var dims = null                    # Dimensions: portal keys and the Ember Effigy (duck-typed: use_item)
var target := {}                   # block raycast result or {}
var mob_target = null              # mob in reach and nearer than the block, or null
var selected := 0
var _break_pos := Vector3i(0, -999, 0)
var _break_progress := 0.0
var _break_sound := 0.0
var _break_cd := 0.0
var _use_cooldown := 0.0
var _attack_cd := 0.0
var _outline: MeshInstance3D
var _hud_hidden := false           # F1: no outline either, so that a picture shows only the world
var _crack: MeshInstance3D
var _crack_mat: StandardMaterial3D
var _atlas: Texture2D
var _drop_hold := -1.0             # controller: seconds the drop button has been held (-1: not held)
var _aim_on_mob := false           # last "crosshair_on_mob" sent (aim assist)
const EAT_TIME := 1.2               # seconds of holding use to eat one item
var eating := -1.0                 # seconds into eating the held food (-1: not eating); the view animates it
var _eat_slot := -1
var open_at = null                 # Vector3i of the chest or furnace you look into
var lend := Callable()             # in a friend's world: (Vector3i) asks the host for it
var _open_chest = null             # Vector3i of the chest whose screen is open (its lid closes with a sound)
const DROP_STACK_HOLD := 0.5
const ASSIST_RANGE := 48.0         # aim assist looks this far for creatures with a gun or bow in hand

func setup(p: Player, w: VoxelWorld, inventory: Inventory, surv: Survival, entities: BlockEntities) -> void:
	player = p
	world = w
	inv = inventory
	survival = surv
	block_entities = entities
	_atlas = load(Blocks.ATLAS)
	_build_outline()
	_build_crack()
	Events.on("inventory_changed", _on_inventory_changed)
	Events.on("container_closed", _on_container_closed)
	Events.on("hud_hidden", _on_hud_hidden)
	_mill_table()
	announce()

## a brand-new creative world starts with a useful hotbar
func give_creative_palette() -> void:
	for i in CREATIVE_PALETTE.size():
		var id := int(Data.block_ids.get(CREATIVE_PALETTE[i], 0))
		if id > 0:
			inv.slots[i] = Items.mk_stack(id, Items.max_stack(id))
	inv.changed()

func _exit_tree() -> void:
	Events.off("inventory_changed", _on_inventory_changed)
	Events.off("container_closed", _on_container_closed)
	Events.off("hud_hidden", _on_hud_hidden)

func _on_hud_hidden(d: Dictionary) -> void:
	_hud_hidden = bool(d.get("hidden", false))

func _on_container_closed(d: Dictionary) -> void:
	if String(d.get("kind", "")) == "chest" and _open_chest != null:
		Events.emit_event("sfx", {"name": "chest_close", "pos": Vector3(_open_chest) + Vector3(0.5, 0.5, 0.5)})
	_open_chest = null
	open_at = null

func _on_inventory_changed(_d: Dictionary) -> void:
	announce()

func announce() -> void:
	Events.emit_event("hud_hotbar", {"slots": inv.slots.slice(0, Inventory.HOTBAR), "selected": selected})

func held():
	return inv.slots[selected]

func held_id() -> int:
	var s = held()
	return int(s.id) if s != null else 0

## how brightly an item lights the place around you while you hold it (0..15): a light-giving block one
## level below its placed light (a torch 13), a lava bucket 10 (as in the web version)
static func hand_light_of(id: int) -> int:
	if id <= 0:
		return 0
	if Data.is_block(id):
		return maxi(0, int(Blocks.emit[id]) - 1)
	if id == int(Data.item_ids.get("LAVA_BUCKET", -1)):
		return 10
	return 0

func creative() -> bool:
	return player.creative

# ── visuals: target outline and crack overlay ──
const OUTLINE_HALF := 0.006     # half the thickness of the outline round the block you look at

static func _add_bar(st: SurfaceTool, at: Vector3, half: Vector3) -> void:
	for f in 6:
		for k in [0, 2, 1, 0, 3, 2]:     # Godot draws the clockwise side
			var c: Array = ChunkMesher.corner(f, k)
			st.add_vertex(at + (Vector3(c[0], c[1], c[2]) * 2.0 - Vector3.ONE) * half)

func _build_outline() -> void:
	# twelve thin bars, not lines: an OpenGL driver drew a line that ran behind the camera right across the screen
	# (standing on the block you dig, the player's 1.0.10 notes)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := OUTLINE_HALF
	for axis in 3:
		for a in 2:
			for b in 2:
				var at := Vector3.ZERO
				var half := Vector3(h, h, h)
				at[axis] = 0.5
				at[(axis + 1) % 3] = a
				at[(axis + 2) % 3] = b
				half[axis] = 0.5 + (h if axis == 0 else -h)     # the x bars have the corners: no overlap, no dark dots
				_add_bar(st, at, half)
	var im := st.commit()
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
		var n: Vector3 = ChunkMesher.N[f]
		var pts := []
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k in 4:
			var c: Array = ChunkMesher.corner(f, k)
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

## points a material at one atlas tile (or a piece of it). AtlasTexture regions don't work on 3D
## materials, so the whole atlas is used with a UV scale and offset.
func _show_tile(mat: StandardMaterial3D, tile: int, inset_px := 0.0, size_px := 32.0) -> void:
	mat.albedo_texture = _atlas
	mat.uv1_scale = Vector3(size_px / 1024.0, size_px / 1024.0, 1.0)
	mat.uv1_offset = Vector3(((tile % 16) * 64 + 16 + inset_px) / 1024.0, ((tile / 16) * 64 + 16 + inset_px) / 1024.0, 0.0)

# ── input ──
func _unhandled_input(event: InputEvent) -> void:
	if not Game.is_playing():
		return
	for i in 9:
		if event.is_action_pressed("hotbar_%d" % (i + 1)):
			select(i)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: select((selected + 1) % 9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP: select((selected + 8) % 9)
	if event.is_action_pressed("hotbar_next"): select((selected + 1) % 9)
	elif event.is_action_pressed("hotbar_prev"): select((selected + 8) % 9)
	if event.is_action_pressed("pick") and not target.is_empty():
		pick(int(target.id))
	if event.is_action_pressed("use"):
		_use_cooldown = 0.0
	# skateboard tricks in the air: click for a kickflip, right-click for a 360 shuvit
	if player.riding() and not player.on_ground:
		if event.is_action_pressed("attack"):
			player.board_trick("Kickflip", 0.42)
		elif event.is_action_pressed("use"):
			player.board_trick("360 Shuvit", 0.5)
			_use_cooldown = 0.5
	if event.is_action_pressed("reload") and surveyor != null and held_id() == Surveyor.quill():
		surveyor.turn()
	if event.is_action_pressed("drop"):
		drop_held(Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META))
		# on a controller, keep holding to throw the rest of the stack
		_drop_hold = 0.0 if event is InputEventJoypadButton else -1.0
	if event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		open_container("inventory")

func select(i: int) -> void:
	selected = i
	announce()

func open_container(kind: String, data = null) -> void:
	_reset_break()
	Events.emit_event("open_container", {"kind": kind, "inv": inv, "creative": creative(), "data": data})

## pick block: select it if it's in the hotbar, else swap it in from the inventory (creative: a full stack)
func pick(id: int) -> void:
	var item := id
	if id == Blocks.FURNACE_LIT:
		item = Blocks.FURNACE
	elif Data.blocks[id].get("hidden", false):
		return
	for i in Inventory.HOTBAR:
		var s = inv.slots[i]
		if s != null and int(s.id) == item:
			select(i)
			return
	if creative():
		inv.slots[selected] = Items.mk_stack(item, Items.max_stack(item))
		inv.changed()
		return
	for i in range(Inventory.HOTBAR, Inventory.SIZE):
		var s = inv.slots[i]
		if s != null and int(s.id) == item:
			inv.slots[i] = inv.slots[selected]
			inv.slots[selected] = s
			inv.changed()
			return

## Q drops one of the held item; with Ctrl, the whole stack
func drop_held(whole: bool) -> void:
	var s = held()
	if s == null:
		return
	var n := int(s.count) if whole else 1
	var out: Dictionary = s.duplicate()
	out.count = n
	s.count = int(s.count) - n
	if int(s.count) <= 0:
		inv.slots[selected] = null
	Events.emit_event("drop_stack", {"stack": out})
	inv.changed()

# ── every tick ──
func _physics_process(dt: float) -> void:
	var __t := Perf.start()
	_perf__physics_process(dt)
	Perf.add("aim", __t)

func _perf__physics_process(dt: float) -> void:
	if player == null or not Game.is_playing():
		_outline.visible = false
		_crack.visible = false
		return
	var eye := player.eye_position()
	var dir := player.look_dir()
	target = world.raycast(eye, dir, REACH)
	mob_target = null
	if mobs != null:
		# a creature behind grass or a flower is hit, not the plant
		var solid := world.raycast(eye, dir, REACH, false, true)
		var block_dist: float = eye.distance_to(Vector3(solid.pos as Vector3i) + Vector3(0.5, 0.5, 0.5)) if not solid.is_empty() else REACH
		var m: Dictionary = mobs.raycast(eye, dir, min(REACH, block_dist))
		if not m.is_empty():
			mob_target = m.mob
	_outline.visible = not _hud_hidden and not target.is_empty() and mob_target == null and not (weapons != null and weapons.through_scope())
	if _outline.visible:
		_outline.global_position = Vector3(target.pos as Vector3i)
	_update_aim_assist(eye, dir)
	if surveyor != null: surveyor.step(held_id() == Surveyor.quill(), dt)
	if _drop_hold >= 0.0:
		if Input.is_action_pressed("drop"):
			_drop_hold += dt
			if _drop_hold >= DROP_STACK_HOLD:
				_drop_hold = -1.0
				drop_held(true)
		else:
			_drop_hold = -1.0
	_use_cooldown -= dt
	_attack_cd -= dt
	_break_cd -= dt
	var skate := int(Data.item_ids.get("SKATEBOARD", -1))
	if player.riding() and held_id() != skate:
		player.dismount_board()
	var gun_hands := weapons != null and weapons.takes_attack()
	var bow_hands := (weapons != null and weapons.takes_use()) or (angling != null and angling.takes_use())
	if player.riding() and not player.on_ground:
		_reset_break()      # in the air on the board, clicks are tricks (see _unhandled_input)
	elif gun_hands or (angling != null and angling.takes_attack()):
		_reset_break()
	elif surveyor != null and held_id() == Surveyor.quill() and mob_target == null:      # (something at your throat comes first)
		_reset_break()
		if Input.is_action_just_pressed("attack"): surveyor.cancel()
	elif Input.is_action_pressed("attack"):
		if mob_target != null:
			_reset_break()
			if _attack_cd <= 0.0:
				_attack(mob_target)
		elif not target.is_empty():
			_break(dt)
		else:
			_reset_break()
	else:
		_reset_break()
	if eating >= 0.0:
		_eat_step(dt)
	elif Input.is_action_pressed("use") and _use_cooldown <= 0.0 and (not bow_hands or (_usable_target() and not (angling != null and angling.takes_attack()))):
		_use_cooldown = 0.25
		_use()

## aim assist (controller): tell Pad whether the crosshair is on a creature, out to gun range with a gun or
## bow in hand, and not through blocks
func _update_aim_assist(eye: Vector3, dir: Vector3) -> void:
	var on := false
	if Pad.active and Settings.get_value("pad_aim_assist") and mobs != null:
		if mob_target != null:
			on = true
		elif weapons != null and (weapons.holding_gun() or weapons.holding_bow()):
			var wall := world.raycast(eye, dir, ASSIST_RANGE)
			var reach: float = float(wall.dist) if not wall.is_empty() and wall.has("dist") else ASSIST_RANGE
			on = not mobs.raycast(eye, dir, reach).is_empty()
	if on != _aim_on_mob:
		_aim_on_mob = on
		Events.emit_event("crosshair_on_mob", {"on": on})

func _reset_break() -> void:
	_break_progress = 0.0
	_break_pos = Vector3i(0, -999, 0)
	if _crack:
		_crack.visible = false

# ── breaking ──
func _break(dt: float) -> void:
	var p: Vector3i = target.pos
	var id := int(target.id)
	if creative():
		if _break_cd <= 0.0 and Blocks.hardness[id] >= 0.0:
			_break_cd = 0.2
			_break_block(p, id)
		return
	if _break_cd > 0.0:
		return
	var bt := Items.break_time(id, held())
	if bt == INF:
		_reset_break()
		return
	if p != _break_pos:
		_break_pos = p
		_break_progress = 0.0
		_break_held = 0.0
	_break_progress += dt / bt
	_break_held += dt
	if _break_held >= SOFT_AFTER: _too_soft(id)
	_break_sound -= dt
	if _break_sound <= 0.0:
		_break_sound = 0.24
		Events.emit_event("sfx", {"name": "dig", "mat": Blocks.sounds[id], "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5), "vol": 0.6})
		Events.emit_event("player_swing", {})
		if randf() < 0.5:
			var n: Vector3 = target.normal
			_burst(Vector3(p) + Vector3(0.5, 0.5, 0.5) + n * 0.52, Blocks.tex[id * 4 + 1], 2)
	var stage: int = clamp(int(_break_progress * CRACK_STAGES), 0, CRACK_STAGES - 1)
	_crack.visible = true
	_crack.global_position = Vector3(p)
	if _crack.get_meta("stage", -1) != stage:
		_crack.set_meta("stage", stage)
		_show_tile(_crack_mat, int(Data.tiles.get("crackBase", 128)) + stage)
	if _break_progress >= 1.0:
		_reset_break()
		_break_cd = 0.15
		_break_block(p, id)

## hacking away at something that will leave nothing, for want of a better pickaxe: it's said while the block still stands,
## and not again for that kind for a while
const SOFT_AFTER := 0.4
const SOFT_AGAIN := 120000         # ms
const PICKAXES := ["", "a wooden pickaxe", "a stone pickaxe", "an iron pickaxe", "a diamond pickaxe"]
var _break_held := 0.0
var _told_soft := {}               # block id -> when it was last said
func _too_soft(id: int) -> void:
	if Items.can_harvest(id, held()): return
	var now := Time.get_ticks_msec()
	if now - int(_told_soft.get(id, -SOFT_AGAIN)) < SOFT_AGAIN: return
	_told_soft[id] = now
	var tier := clampi(int(Data.blocks[id].get("tier", 1)), 1, PICKAXES.size() - 1)
	Events.emit_event("toast", {"text": "%s takes %s, or it's lost." % [Data.name_of(id), PICKAXES[tier]], "kind": "warn"})

## the player broke a block: tool wear, hunger, then the block comes out
func _break_block(p: Vector3i, id: int) -> void:
	Events.emit_event("player_swing", {})
	Events.emit_event("sfx", {"name": "break", "mat": Blocks.sounds[id], "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
	var t := Items.tool_of(held())
	var wear := 0
	if not creative():
		if not t.is_empty() and Blocks.hardness[id] > 0.0:
			wear = 2 if t.type == "sword" else 1
		survival.exhaustion += 0.005
	var meta := world.get_meta_at(p.x, p.y, p.z)
	remove_block_at(p, true)
	if felling != null and WildTrees.is_log(id) and world.get_block(p.x, p.y, p.z) == Blocks.AIR: felling.cut(p, id, meta, player.position)
	if wear > 0:
		wear_tool(wear)   # after the drops: the tool that broke the block still counts for them

## removes a block with its drops; things resting on it (plants, torches, cacti) come off too
func remove_block_at(p: Vector3i, by_player: bool) -> void:
	var id := world.get_block(p.x, p.y, p.z)
	if id == Blocks.AIR:
		return
	# a structure chest that was never opened still holds its loot: roll it now so it spills
	if id == Blocks.CHEST and block_entities != null and not Game.visiting():      # (in a friend's world it spills there)
		block_entities.chest_at(p)
	var meta := world.get_meta_at(p.x, p.y, p.z)
	var h = held() if by_player else null
	if not world.set_block(p.x, p.y, p.z, Blocks.AIR):
		return
	if not creative() and (not by_player or Items.can_harvest(id, h)):
		for pair in Farming.harvest(id, meta, Items.block_drops(id, meta, randf(), h)):
			give(int(pair[0]), int(pair[1]), -1, Vector3(p) + Vector3(0.5, 0.5, 0.5))
	if by_player: Farming.reaped(world, p, id, meta)
	if by_player and not creative() and (id == Blocks.GRASS or id == Blocks.DIRT) and randf() < Angling.WORM_LUCK and Angling.in_pack(inv):
		give(int(Data.item_ids.WORM), 1, -1, Vector3(p) + Vector3(0.5, 0.5, 0.5))
	_burst(Vector3(p) + Vector3(0.5, 0.5, 0.5), (80 if Blocks.shape[id] == Blocks.S_DOOR else Blocks.tex[id * 4 + 1]), 14)
	Events.emit_event("block_broken", {"pos": p, "id": id, "meta": meta})
	# a door is two blocks: the other half goes with it (one door item is enough)
	if Blocks.shape[id] == Blocks.S_DOOR:
		var oy := p.y - 1 if (meta & Blocks.DOOR_TOP) else p.y + 1
		if world.get_block(p.x, oy, p.z) == id:
			world.set_block(p.x, oy, p.z, Blocks.AIR)
	# torches and ladders hanging on this block fall off
	for f in 4:
		var d: Vector2i = Blocks.FACING_DIR[f]
		var t := Vector3i(p.x - d.x, p.y, p.z - d.y)
		if Blocks.shape[world.get_block(t.x, t.y, t.z)] == Blocks.S_TORCH and world.get_meta_at(t.x, t.y, t.z) == f + 1:
			remove_block_at(t, false)
		var lad := Vector3i(p.x + d.x, p.y, p.z + d.y)
		if Blocks.shape[world.get_block(lad.x, lad.y, lad.z)] == Blocks.S_LADDER and (world.get_meta_at(lad.x, lad.y, lad.z) & 3) == f:
			remove_block_at(lad, false)
	var above := world.get_block(p.x, p.y + 1, p.z)
	var sup = Data.blocks[above].get("support") if above != Blocks.AIR else null
	if sup != null and not (sup is String and sup == "wall"):
		if not (sup is String and sup == "attach" and world.get_meta_at(p.x, p.y + 1, p.z) != 0):
			remove_block_at(p + Vector3i(0, 1, 0), false)

## ore the mill grinds: ore block -> dust item (2 dust smelt into 2 ingots, twice what the ore gives)
static var MILL := {}
const MILL_DUST := 2

static func _mill_table() -> void:
	if MILL.is_empty():
		MILL[int(Data.block_ids.IRON_ORE)] = int(Data.item_ids.IRON_DUST)
		MILL[int(Data.block_ids.GOLD_ORE)] = int(Data.item_ids.GOLD_DUST)

## one turn of the mill's crank: the held ore becomes dust
func _grind(p: Vector3i) -> void:
	var s = held()
	if s == null or not MILL.has(int(s.id)):
		return
	_use_cooldown = 0.55
	var ore := int(s.id)
	var dust: int = MILL[ore]
	if not creative():
		s.count = int(s.count) - 1
		if int(s.count) <= 0:
			inv.slots[selected] = null
	var at := Vector3(p) + Vector3(0.5, 1.1, 0.5)
	Events.emit_event("sfx", {"name": "dig", "mat": "stone", "pos": at, "vol": 0.8, "pitch": randf_range(0.7, 0.85)})
	Events.emit_event("vfx_burst", {"pos": at, "tile": Blocks.face_tile(ore, 2, 0), "n": 6})
	give(dust, MILL_DUST)

## opens a satchel in hand: its slots live in the stack itself, so they travel and save with it
func open_satchel(s: Dictionary) -> void:
	var info := Items.info(int(s.id))
	var what := {"slots": Inventory.bag_of(s), "satchel": true, "title": String(info.get("name", "Satchel"))}
	if info.has("only"): what.only = String(info.only)
	Events.emit_event("sfx", {"name": "cloth", "vol": 0.8})
	open_container("chest", what)

## what you landed: into a creel you carry if one has room, else to you like anything else. True: it's in the creel
func give_catch(id: int) -> bool:
	if not inv.stow(id):
		give(id, 1)
		return false
	inv.changed()
	Events.emit_event("item_picked_up", {"id": id, "count": 1})
	Events.emit_event("sfx", {"name": "pop", "vol": 0.5, "pitch": randf_range(0.7, 0.85)})
	return true

## gives items to the player: straight into the inventory (auto-collect), or as a drop at `at`
func give(id: int, n: int, dur := -1, at = null) -> void:
	if id <= 0 or n <= 0:
		return
	if at != null and (lies or not Settings.get_value("auto_collect")):
		Events.emit_event("spawn_drop", {"id": id, "count": n, "pos": at, "dur": dur, "vel": Vector3(randf_range(-1, 1), 2.5, randf_range(-1, 1))})
		return
	var left := inv.add(id, n, dur)
	if left < n:
		Events.emit_event("item_picked_up", {"id": id, "count": n - left})
		Events.emit_event("sfx", {"name": "pop", "vol": 0.5, "pitch": randf_range(0.9, 1.2)})
	if left > 0:
		Events.emit_event("drop_stack", {"stack": Items.mk_stack(id, left, dur)})
		Events.emit_event("toast", {"text": "Inventory full", "kind": "warn"})
	inv.changed()

## wears the held tool; it breaks at 0
func wear_tool(amount: int) -> void:
	var s = held()
	if s == null or not s.has("dur") or creative():
		return
	var full := int(Items.info(int(s.id)).get("dur", 1))
	var before := int(s.dur)
	s.dur = before - amount
	if before >= full * 0.1 and int(s.dur) < full * 0.1 and int(s.dur) > 0:
		Events.emit_event("toast", {"text": "%s is about to break" % Data.name_of(int(s.id)), "kind": "warn"})
	if int(s.dur) <= 0:
		Events.emit_event("toast", {"text": "%s broke" % Data.name_of(int(s.id)), "kind": "warn"})
		Events.emit_event("sfx", {"name": "break", "mat": "wood"})
		inv.slots[selected] = null
	inv.changed()

# ── attacking ──
func _attack(m) -> void:
	var s = held()
	var info := Items.info(int(s.id)) if s != null else {}
	var dmg := float(info.get("dmg", 1.0))
	var crit := not player.on_ground and player.vel.y < -1.0 and not player.in_water
	if crit:
		dmg *= 1.5
	_attack_cd = 0.42
	Events.emit_event("player_swing", {})
	mobs.hit(m, dmg, player.position, crit)
	if info.has("tool"):
		wear_tool(1 if info.tool.type == "sword" else 2)
	if not creative():
		survival.exhaustion += 0.1

# ── using ──
func _use() -> void:
	var s = held()
	var info := Items.info(int(s.id)) if s != null else {}
	# talk to a villager to trade; shears on a sheep
	if mob_target != null:
		# your Mossling, sneaking with an empty hand: its card (name, bond, and its pouch from bond 2)
		if s == null and player.sneaking and mob_target.has_method("use_by_player") and mob_target.get("owned") == true:
			Input.action_release("use")
			Events.emit_event("pet_rename", {"mob": mob_target, "inv": inv, "creative": creative()})
			return
		# a Mossling: food feeds or befriends it, an empty hand tells it to follow or stay
		var cu: Dictionary = mobs.companion_use(mob_target, s, player.position) if mobs.has_method("companion_use") else {}
		if bool(cu.get("handled", false)):
			Input.action_release("use")
			if cu.has("open"):
				Events.emit_event("sfx", {"name": "cloth", "vol": 0.8})
				open_container(String(cu.open), cu.get("data"))
				return
			if bool(cu.get("eat", false)) and s != null and not creative():
				s.count = int(s.count) - 1
				if int(s.count) <= 0:
					inv.slots[selected] = null
				inv.changed()
			return
		var talk: Dictionary = mobs.interact(mob_target, player.position) if mobs.has_method("interact") else {}
		if not talk.is_empty():
			Input.action_release("use")
			open_container(String(talk.kind), talk.get("data"))
			return
		if s != null and mobs.use_item(mob_target, s):
			wear_tool(1)
		return
	if surveyor != null and held_id() == Surveyor.quill():
		Input.action_release("use")
		surveyor.use(player.sneaking)
		return
	# blocks you can use (sneak to place against them instead)
	if not target.is_empty():
		var kind = Data.blocks[int(target.id)].get("interact")
		if kind != null and not (player.sneaking and s != null):
			if kind == "mill" and s != null and MILL.has(int(s.id)):
				_grind(target.pos)        # hold the button to keep cranking
				return
			Input.action_release("use")
			_interact(String(kind), target.pos)
			return
	if s != null and int(info.get("bag", 0)) > 0:
		Input.action_release("use")
		open_satchel(s)
		return
	if s != null and _use_item(s, info):
		return
	if s != null and info.has("food") and not creative():
		# eating takes a moment of holding the button (crunching as you go); letting go stops it
		if survival.hunger < Survival.MAX_HUNGER and Items.food_of(int(s.id)) > 0:
			eating = 0.0
			_eat_slot = selected
		return
	if s != null and not target.is_empty():
		_place(s, info)

## with a bow or gun in hand right-click still talks to villagers and opens chests, doors and the like
func _usable_target() -> bool:
	if mob_target != null and mob_target.has_method("talk"):
		return true
	return not target.is_empty() and Data.blocks[int(target.id)].get("interact") != null

func _eat_step(dt: float) -> void:
	var s = held()
	if not Input.is_action_pressed("use") or selected != _eat_slot or s == null or Items.food_of(int(s.id)) <= 0 or Game.state != Game.State.PLAYING:
		eating = -1.0
		return
	var before := eating
	eating += dt
	# a crunch every 0.3 s; the last bite is survival.eat's own sound
	if floori(before / 0.3) != floori(eating / 0.3) and eating < EAT_TIME - 0.15:
		Events.emit_event("sfx", {"name": "eat", "vol": 0.6})
	if eating >= EAT_TIME:
		eating = -1.0
		_use_cooldown = 0.25
		if survival.eat(s):
			s.count = int(s.count) - 1
			if int(s.count) <= 0:
				inv.slots[selected] = null
			inv.changed()

## items that do something to the world: buckets, hoes, bone meal. Returns true if the click was used.
func _use_item(s: Dictionary, info: Dictionary) -> bool:
	var id := int(s.id)
	# the skateboard: hop on or off (tricks in the air are handled in _unhandled_input)
	if id == int(Data.item_ids.get("SKATEBOARD", -1)):
		Input.action_release("use")
		if player.riding():
			if player.on_ground:
				player.dismount_board()
		else:
			player.mount_board()
		return true
	if id == Noonglass.id():
		Input.action_release("use")
		Events.emit_event("noonglass_used", {"stack": s})
		return true
	if dims != null and dims.use_item(self, s):
		return true
	var bucket := int(Data.item_ids.get("BUCKET", 0))
	# an empty bucket scoops up a liquid source
	if id == bucket:
		var lh := world.raycast(player.eye_position(), player.look_dir(), REACH, true)
		if not lh.is_empty() and Blocks.is_liquid(int(lh.id)) and int(lh.meta) == 0:
			var p: Vector3i = lh.pos
			world.set_block(p.x, p.y, p.z, Blocks.AIR)
			var full := int(Data.item_ids.get("WATER_BUCKET" if int(lh.id) == Blocks.WATER else "LAVA_BUCKET", 0))
			Events.emit_event("sfx", {"name": "splash" if int(lh.id) == Blocks.WATER else "fizz", "vol": 0.6, "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
			if not creative():
				s.count = int(s.count) - 1
				if int(s.count) <= 0:
					inv.slots[selected] = Items.mk_stack(full)
				else:
					give(full, 1)
				inv.changed()
		return true
	# a full bucket pours its liquid out as a new source
	if info.has("empties") and info.has("places"):
		if target.is_empty():
			return true
		var liquid := int(info.places)
		var tp: Vector3i = target.pos
		var p: Vector3i = tp if Blocks.replaceable[int(target.id)] == 1 and not Blocks.is_liquid(int(target.id)) else tp + Vector3i(target.normal)
		var cur := world.get_block(p.x, p.y, p.z)
		if Blocks.passable[cur] == 0 and not Blocks.is_liquid(cur):
			return true
		if cur != Blocks.AIR and not Blocks.is_liquid(cur):
			remove_block_at(p, false)
		world.set_block(p.x, p.y, p.z, liquid, 0)
		Events.emit_event("sfx", {"name": "splash" if liquid == Blocks.WATER else "fizz", "vol": 0.6, "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
		if not creative():
			inv.slots[selected] = Items.mk_stack(int(info.empties))
			inv.changed()
		return true
	if target.is_empty():
		return false
	var t: Vector3i = target.pos
	var tid := int(target.id)
	# any shovel scrapes ivy off a wall, and what grows right beside it
	if tid == Blocks.IVY:
		if info.get("tool", {}).get("type", "") == "shovel":
			Events.emit_event("ivy_scraped", {"pos": t})
			_burst(Vector3(t) + Vector3(0.5, 0.5, 0.5), Blocks.IVY_TILE, 10)
			Events.emit_event("sfx", {"name": "step", "mat": "grass", "pos": Vector3(t) + Vector3(0.5, 0.5, 0.5)})
			wear_tool(1)
			return true
		return false
	# a hoe tills grass and dirt into farmland (clearing tall grass on top)
	if info.get("tool", {}).get("type", "") == "hoe":
		var above := world.get_block(t.x, t.y + 1, t.z)
		if (tid == Blocks.GRASS or tid == Blocks.DIRT or tid == Blocks.BURNT_GROUND) and Vector3i(target.normal).y == 1 and (above == Blocks.AIR or Blocks.passable[above] == 1):
			if above != Blocks.AIR:
				remove_block_at(t + Vector3i(0, 1, 0), false)
			world.set_block(t.x, t.y, t.z, Blocks.FARMLAND)
		elif tid == Blocks.TALL_GRASS and world.get_block(t.x, t.y - 1, t.z) == Blocks.GRASS:
			remove_block_at(t, true)
			world.set_block(t.x, t.y - 1, t.z, Blocks.FARMLAND)
		else:
			return true
		Events.emit_event("sfx", {"name": "step", "mat": "gravel", "pos": Vector3(t) + Vector3(0.5, 1.0, 0.5)})
		wear_tool(1)
		return true
	# bone meal ripens crops, grows saplings and sprouts flowers on grass
	if id == int(Data.item_ids.get("BONE_MEAL", 0)) and sim != null:
		if not (tid in [Blocks.WHEAT, Blocks.BURNT_GROUND, Blocks.GRASS] or Chunk.grows(tid)): return false
		if ask.is_valid():               # (in a friend's world it grows in their game)
			ask.call("meal", {"at": t})
			return true
		return fed(t, feed(t))
	return false

var ask := Callable()                    # a guest's: asks the host for what only its game can do

## bone meal on what grows there: "" or why nothing came of it
func feed(t: Vector3i) -> String:
	var tid := world.get_block(t.x, t.y, t.z)
	if tid == Blocks.WHEAT or Chunk.grows(tid):
		if sim.grow(t, tid, world.get_meta_at(t.x, t.y, t.z), true): return ""
		return "cold" if Farming.pace(world, t) <= 0.0 else "no"
	if tid == Blocks.BURNT_GROUND: return "" if world.set_block(t.x, t.y, t.z, Blocks.GRASS) else "no"
	if tid != Blocks.GRASS: return "no"
	for i in 10:
		var x := t.x + randi_range(-2, 2)
		var z := t.z + randi_range(-2, 2)
		if world.get_block(x, t.y, z) == Blocks.GRASS and world.get_block(x, t.y + 1, z) == Blocks.AIR:
			var plant: int = Blocks.TALL_GRASS if randf() < 0.7 else [Blocks.RED_FLOWER, Blocks.YELLOW_FLOWER, Blocks.BLUE_FLOWER][randi() % 3]
			world.set_block(x, t.y + 1, z, plant)
	return ""

## what came of it, here or in the host's game
func fed(t: Vector3i, why: String) -> bool:
	if why == "cold": Farming.tell_cold()
	if why != "": return false
	_burst(Vector3(t) + Vector3(0.5, 1.0, 0.5), Blocks.tex[Blocks.GRASS * 4], 8)
	if not creative():
		var s = held()
		if s == null or int(s.id) != int(Data.item_ids.BONE_MEAL): inv.take(int(Data.item_ids.BONE_MEAL), 1)      # (another in hand meanwhile)
		else:
			s.count = int(s.count) - 1
			if int(s.count) <= 0: inv.slots[selected] = null
		inv.changed()
	return true

func _interact(kind: String, p: Vector3i) -> void:
	match kind:
		"table":
			open_container("table")
		"furnace":
			if lend.is_valid(): lend.call(p)
			elif not _taken(p): opened("furnace", p, block_entities.furnace_at(p))
		"chest":
			if lend.is_valid(): lend.call(p)
			elif not _taken(p): opened("chest", p, block_entities.chest_at(p))
		"gunsmith":
			open_container("gunsmith")
		"mill":
			Events.emit_event("toast", {"text": "Hold iron or gold ore and use the mill to grind it into dust"})
		"door":
			toggle_door(p)
		"bed":
			Events.emit_event("sleep_requested", {"pos": p})
		_:
			Events.emit_event("toast", {"text": "Not built yet: %s" % LATER.get(kind, kind)})

func opened(kind: String, p: Vector3i, data: Dictionary) -> void:
	Events.emit_event("sfx", {"name": "chest_open" if kind == "chest" else kind, "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
	open_at = p
	if kind == "chest": _open_chest = p
	open_container(kind, data)

## a friend has it open
func _taken(p: Vector3i) -> bool:
	if not block_entities.lent.has(p): return false
	Events.emit_event("toast", {"text": "Somebody has that open."})
	return true

## facing meta pointing back at the player: 0 south (+z), 1 west (-x), 2 north (-z), 3 east (+x)
static func facing_from_yaw(yaw: float) -> int:
	var fx := sin(yaw)
	var fz := cos(yaw)
	if absf(fx) > absf(fz):
		return 3 if fx > 0.0 else 1
	return 0 if fz > 0.0 else 2

func _place(s: Dictionary, info: Dictionary) -> void:
	var id := int(s.id)
	if not Data.is_block(id):
		id = int(info.get("places", 0))
		if id <= 0 or info.has("empties"):
			return
	var def: Dictionary = Data.blocks[id]
	var sup = def.get("support")
	var tp: Vector3i = target.pos
	var normal := Vector3i(target.normal)
	var p: Vector3i = tp + normal
	# a slab on top of the same slab makes the full block
	var slab_of := int(def.get("slabOf", 0))
	if slab_of > 0 and int(target.id) == id and normal.y == 1:
		_put(s, tp, slab_of, 0)
		return
	if Blocks.shape[id] == Blocks.S_LADDER or Blocks.shape[id] == Blocks.S_DOOR:
		_place_special(s, id, tp, normal)
		return
	# replaceable blocks (tall grass, water) are placed into directly
	if Blocks.replaceable[int(target.id)] == 1:
		p = tp
	if Blocks.replaceable[world.get_block(p.x, p.y, p.z)] == 0:
		return
	var below := world.get_block(p.x, p.y - 1, p.z)
	# plants and crops only grow on what they grow on; torches need something to stand on
	if sup is Array:
		var ok := false
		for b in sup:
			if int(b) == below: ok = true
		if not ok:
			return
	var meta := 0
	if sup is String and sup == "attach":
		# torches stand on top of a block or hang on the side of one (meta 1-4: 1 + direction to the wall)
		if normal.y == 1 and Blocks.full_cube(below):
			meta = 0
		elif normal.y == 0 and Blocks.full_cube(int(target.id)):
			meta = 1 + Blocks.FACING_DIR.find(Vector2i(-normal.x, -normal.z))
		else:
			return
	elif Blocks.model[id] == Blocks.M_CROSS and Blocks.solid[below] == 0:
		return
	# never inside yourself
	if Blocks.solid[id] == 1:
		var me := AABB(player.position - Vector3(Player.HALF_W, 0, Player.HALF_W), Vector3(Player.HALF_W * 2, Player.HEIGHT, Player.HALF_W * 2))
		if me.intersects(AABB(Vector3(p), Vector3.ONE)):
			return
	if Blocks.orient[id] == 1:
		meta = facing_from_yaw(player.yaw)
	elif Blocks.orient[id] == 2:
		meta = 1 if normal.x != 0 else (2 if normal.z != 0 else 0)
	if Items.is_leaves(id):
		meta = Blocks.LEAF_PLAYER   # leaves you place never decay
	_put(s, p, id, meta)

## sets the block, plays its sound and uses one item from the held stack
func _put(s: Dictionary, p: Vector3i, id: int, meta: int) -> bool:
	if not world.set_block(p.x, p.y, p.z, id, meta):
		return false
	Events.emit_event("player_swing", {})
	Events.emit_event("sfx", {"name": "place", "mat": Blocks.sounds[id], "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5)})
	Events.emit_event("block_placed", {"id": id, "pos": p})
	if (id == Blocks.WHEAT or Chunk.grows(id)) and Farming.pace(world, p) <= 0.0: Farming.tell_cold()
	if not creative():
		s.count = int(s.count) - 1
		if int(s.count) <= 0:
			inv.slots[selected] = null
		inv.changed()
	return true

func _free(p: Vector3i) -> bool:
	var c := world.get_block(p.x, p.y, p.z)
	return p.y >= 0 and p.y < Blocks.CH and (c == Blocks.AIR or (Blocks.replaceable[c] == 1 and not Blocks.is_liquid(c)))

func _overlaps_player(p: Vector3i) -> bool:
	var me := AABB(player.position - Vector3(Player.HALF_W, 0, Player.HALF_W), Vector3(Player.HALF_W * 2, Player.HEIGHT, Player.HALF_W * 2))
	return me.intersects(AABB(Vector3(p), Vector3.ONE))

## ladders hang on the side of an opaque block; doors are two blocks tall on solid ground
func _place_special(s: Dictionary, id: int, tp: Vector3i, normal: Vector3i) -> void:
	var p := tp + normal
	if Blocks.replaceable[int(target.id)] == 1 and not Blocks.is_liquid(int(target.id)):
		p = tp
	if not _free(p):
		return
	if Blocks.shape[id] == Blocks.S_LADDER:
		if normal.y != 0 or Blocks.opaque[int(target.id)] == 0:
			return
		var f := Blocks.FACING_DIR.find(Vector2i(normal.x, normal.z))
		if f < 0:
			return
		if world.get_block(p.x, p.y, p.z) != Blocks.AIR:
			remove_block_at(p, false)
		_put(s, p, id, f)
		return
	var up := p + Vector3i(0, 1, 0)
	if not _free(up) or not Blocks.full_cube(world.get_block(p.x, p.y - 1, p.z)):
		return
	if _overlaps_player(p) or _overlaps_player(up):
		return
	var f := facing_from_yaw(player.yaw)
	for q in [p, up]:
		if world.get_block(q.x, q.y, q.z) != Blocks.AIR:
			remove_block_at(q, false)
	world.set_block(up.x, up.y, up.z, id, f | Blocks.DOOR_TOP)
	_put(s, p, id, f)

## opens or closes both halves of a door
func toggle_door(p: Vector3i) -> void:
	var m := world.get_meta_at(p.x, p.y, p.z)
	var by := p.y - 1 if (m & Blocks.DOOR_TOP) else p.y
	var open := not (world.get_meta_at(p.x, by, p.z) & Blocks.DOOR_OPEN)
	for yy in [by, by + 1]:
		if world.get_block(p.x, yy, p.z) == Blocks.DOOR:
			var mm := world.get_meta_at(p.x, yy, p.z)
			world.set_meta_at(p.x, yy, p.z, (mm & ~Blocks.DOOR_OPEN) | (Blocks.DOOR_OPEN if open else 0))
	Events.emit_event("sfx", {"name": "door", "open": open, "pos": Vector3(p.x + 0.5, by + 1, p.z + 0.5)})

# ── particles ──
## a puff of little block chips (digging, breaking): drawn by ChipEffects
func _burst(at: Vector3, tile: int, n: int) -> void:
	Events.emit_event("vfx_burst", {"pos": at, "tile": tile, "n": n})
