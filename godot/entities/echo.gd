extends Mob
## Your death echo (docs/design/NEXT-UPDATE.md, section 3): when a fight kills you, a ghost of you rises where you
## fell, wearing your armour and holding your best weapon, and carrying everything you had. EchoManager owns the
## record (world.json "echo") and brings this body back whenever you come near; this file is how it looks and fights.
##
##   waiting   it drifts within a few blocks of where you fell and turns to watch you. It hums.
##   engaged   once you come within 16 blocks it fights, in the style your own fighting suggested:
##             (near a living boss it bides until you hit it, so you never have to fight both at once)
##     brawler     closes in and swings, with a short wind-up (the arm goes back) you can step out of
##     marksman    keeps 8-14 blocks away, circles, draws (a visible pull) and shoots arrows
##     skirmisher  darts in fast, strikes, then backs off and circles before the next dart
##     bulwark     advances behind a raised guard that turns most blows from the front; it drops the guard
##                 to bash, so hit it from the side or right after a bash
##   reset     if you run (more than 28 blocks from its spot, or out of sight for long), it walks home and heals.
##
## It is a ghost: lava, fire and water don't hurt it, and it never despawns. It is never saved with the other
## creatures (save() is empty); EchoManager makes it again from the record.

const ENGAGE := 16.0
const LEASH := 28.0            # from its home spot: further, it gives up, goes back and heals
const HOME_PULL := 22.0        # past this from its spot, its own backing off and circling steers back toward home
const BOSS_NEAR := 40.0        # a living boss this close: it waits for you to strike first
const DRIFT := 4.0             # how far it drifts while waiting
const WIND := 0.35             # brawler / skirmisher: the arm goes back this long before a blow lands
const BASH_WIND := 0.5         # bulwark: the guard drops this long before the bash
const REACH := 2.6             # a ghost of you: it strikes from about as far as a long swing (plus its half width)
const KB_KEEP := 1.8           # it shrugs off most knockback, so it can close in and the wind-up becomes the thing you dodge
const GUARD_TAKES := 0.3       # bulwark guarding: the share of a blow from the front that gets through
const FADE := 0.62             # how solid it looks (the shader's dithered fade)

var style := "brawler"
var home := Vector3.ZERO
var engaged := false
var _from_home := 0.0
var dmg := 4.0
var weapon := 0
var armor_ids: Array = []
var guarding := false
var _wind := -1.0
var _retreat := 0.0
var _lost := 0.0
var _armor_mesh: MeshInstance3D
var _held: MeshInstance3D
var _glow: OmniLight3D
var _hum := 0.0
var _boss_t := 0.0
var _biding := false

func model_name() -> String:
	return "player"

func persistent() -> bool:
	return true

func death_cause() -> String:
	return "Your echo got you."

func damage_amount() -> float:
	return dmg

func save() -> Dictionary:
	return {}   # EchoManager keeps the record in world.json and brings the echo back from it

## from EchoManager's record: {style, hp, dmg, weapon, armor: [ids], x, y, z}
func configure(rec: Dictionary) -> void:
	style = String(rec.get("style", "brawler"))
	max_hp = float(rec.get("hp", 20.0))
	hp = max_hp
	dmg = float(rec.get("dmg", 4.0))
	def = def.duplicate()
	def.dmg = dmg   # the archer brain's arrows read it
	weapon = int(rec.get("weapon", 0))
	home = Vector3(float(rec.get("x", body.pos.x)), float(rec.get("y", body.pos.y)), float(rec.get("z", body.pos.z)))
	armor_ids = []
	for a in rec.get("armor", []):
		armor_ids.append(int(a))
	speed = float(def.get("speed", 2.5)) * (1.3 if style == "skirmisher" else (0.8 if style == "bulwark" else 1.0))
	_dress()

## armour pieces over the body (the same pieces the player's own third-person model wears) and the weapon in hand
func _dress() -> void:
	if _armor_mesh == null:
		_armor_mesh = MeshInstance3D.new()
		_armor_mesh.material_override = model.mat
		model.skel.add_child(_armor_mesh)
		_armor_mesh.skeleton = NodePath("..")
		_armor_mesh.skin = MobModel._model("player").skin
	_armor_mesh.mesh = armor_mesh(model, armor_ids)
	if _held == null:
		var arm := 0
		for i in model.parts.size():
			if String(model.parts[i].tag) == "armR":
				arm = i
		var at := BoneAttachment3D.new()
		model.skel.add_child(at)
		at.bone_idx = arm
		_held = MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/atlas.png")
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.albedo_color = Color(0.75, 0.95, 1.0, 1.0)
		m.emission_enabled = true
		m.emission = Color(0.25, 0.55, 0.65)
		_held.material_override = m
		at.add_child(_held)
	_held.mesh = ItemMesh.for_item(weapon) if weapon > 0 else null
	if weapon > 0 and ItemMesh.is_flat(weapon):
		_held.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, -PI * 0.25) * Basis.from_scale(Vector3.ONE * 0.5), Vector3(0, -0.6, 0.12))
	else:
		_held.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.25), Vector3(0, -0.72, 0.1))
	if _glow == null:
		_glow = OmniLight3D.new()
		_glow.light_color = Color(0.55, 0.9, 1.0)
		_glow.light_energy = 0.6
		_glow.omni_range = 4.0
		_glow.shadow_enabled = false
		_glow.position = Vector3(0, 1.2, 0)
		add_child(_glow)

## a mesh of the armour pieces in `ids` (one per slot, 0 = none) fitted to `mm`'s skeleton, from characters.json
static func armor_mesh(mm: MobModel, ids: Array) -> ArrayMesh:
	var chars := MobModel.characters()
	var bone_of := {}
	for i in mm.parts.size():
		bone_of[String(mm.parts[i].tag)] = i
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	for slot in mini(ids.size(), 4):
		var id := int(ids[slot])
		if id <= 0:
			continue
		var mat := int(Items.info(id).get("armor", {}).get("mat", 0))
		for piece in chars.armor[mat][slot]:
			var tag := String(piece.tag)
			if not bone_of.has(tag):
				continue
			var bi: int = bone_of[tag]
			var pivot: Vector3 = mm.parts[bi].pivot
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
		return null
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
	return mesh

## a bulwark's raised guard turns most of a blow that comes from in front of it
func damage_taken(from: Vector3) -> float:
	if style != "bulwark" or not guarding:
		return 1.0
	var to := Vector2(from.x - body.pos.x, from.z - body.pos.z)
	if to.length_squared() < 1e-4:
		return 1.0
	var facing := Vector2(sin(yaw), cos(yaw))
	if facing.dot(to.normalized()) > 0.35:
		manager.sfx("metal", body.pos + Vector3(0, 1.2, 0), 0.7)
		return GUARD_TAKES
	return 1.0

# ── the brain ──
func think(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	if kb.length_squared() > KB_KEEP * KB_KEEP:
		kb = kb.normalized() * KB_KEEP
	var from_home := Vector2(body.pos.x - home.x, body.pos.z - home.z).length()
	_from_home = from_home
	var you_home := Vector2(c.feet.x - home.x, c.feet.z - home.z).length()
	var can := c.can_target and absf(to.y) < 10.0
	_boss_t -= dt
	if _boss_t <= 0.0:
		_boss_t = 0.5
		_biding = boss_near()
	if can and dist < ENGAGE and (sees or dist < 6.0) and (not _biding or angry > 0.0):
		engaged = true
		_lost = 0.0
	if engaged:
		_lost = _lost + dt if not sees else 0.0
		# "you ran" is judged by where YOU are, so its own circling can't carry it past the leash and heal it mid-fight;
		# a hard cap still stops it being dragged across the world
		if not can or you_home > LEASH or from_home > LEASH + 12.0 or dist > LEASH + 8.0 or _lost > 12.0:
			# you ran: it goes back to its spot and heals
			engaged = false
			hp = max_hp
			guarding = false
			_wind = -1.0
	chasing = engaged
	move_off = 0.0
	if not engaged:
		_wait(dt, c, dist, from_home)
		return
	set_state(State.KITE if style == "marksman" else State.CHASE)
	target_yaw = atan2(to.x, to.z)
	looking = true
	look_at = c.eye
	match style:
		"marksman":
			guarding = false
			_kite(dt, c, to, dist)   # Mob's archer brain: keep away, strafe, draw, loose (shoot_at_player)
			if dist > 14.0:
				walking = true
				move_off = 0.0
			elif dist < 8.0:
				walking = true
				move_off = PI
		"skirmisher":
			guarding = false
			_skirmish(dt, c, to, dist)
		"bulwark":
			_bulwark(dt, c, to, dist)
		_:
			guarding = false
			_brawl(dt, c, to, dist)

## a living boss close by (it would be two fights at once)
func boss_near() -> bool:
	for m: Mob in manager.mobs:
		if m != self and bool(m.def.get("boss", false)) and m.alive() and m.body.pos.distance_to(body.pos) < BOSS_NEAR:
			return true
	return false

func _reach(c: Ctx, dist: float) -> bool:
	return dist < REACH + body.half_w and absf(c.feet.y - body.pos.y) < 1.8

## a blow with a wind-up: start it in reach, land it WIND later only if you're still in reach
func _swing(dt: float, c: Ctx, dist: float, wind: float) -> bool:
	if _wind >= 0.0:
		_wind -= dt
		attack_anim = maxf(attack_anim, 0.35)   # the arm held back: the tell
		if _wind < 0.0:
			attack_anim = 1.0
			if _reach(c, dist + 0.3):
				manager.melee(self)
				return true
			manager.sfx("throw", body.pos + Vector3(0, 1.2, 0), 0.5)   # a whiff
		return false
	if attack_cd <= 0.0 and _reach(c, dist):
		_wind = wind
		attack_cd = 1.1
	return false

func _brawl(dt: float, c: Ctx, _to: Vector3, dist: float) -> void:
	walking = dist > 1.1 and _wind < 0.0
	_swing(dt, c, dist, WIND)

func _skirmish(dt: float, c: Ctx, _to: Vector3, dist: float) -> void:
	if _retreat > 0.0:
		_retreat -= dt
		walking = true
		move_off = PI if dist < 6.0 else PI * 0.5 * strafe   # back off, then circle
		if _from_home > HOME_PULL:
			# too far from its spot: back off and circle toward home instead
			move_off = angle_difference(target_yaw, atan2(home.x - body.pos.x, home.z - body.pos.z))
		strafe_t -= dt
		if strafe_t <= 0.0:
			strafe_t = 1.2 + randf()
			strafe = -strafe
		return
	walking = dist > 1.1 and _wind < 0.0
	if _swing(dt, c, dist, WIND * 0.8) or (_wind < 0.0 and attack_cd > 0.6 and attack_cd < 1.0):
		_retreat = 1.4 + randf() * 0.6
		attack_cd = maxf(attack_cd, 1.6)

func _bulwark(dt: float, c: Ctx, _to: Vector3, dist: float) -> void:
	guarding = _wind < 0.0          # the guard drops only for the bash
	walking = dist > 1.3 and _wind < 0.0
	if _swing(dt, c, dist, BASH_WIND) and c.player != null:
		# a shield bash: pushes you well back
		var away := Vector3(c.feet.x - body.pos.x, 0, c.feet.z - body.pos.z)
		if away.length() > 0.01:
			c.player.knockback(away.normalized() * 10.0, 6.0)

## waiting where you fell: drifts a little, turns to watch you, walks back if pushed away
func _wait(dt: float, c: Ctx, dist: float, from_home: float) -> void:
	set_state(State.WANDER if walking else State.IDLE)
	guarding = false
	if from_home > DRIFT:
		target_yaw = atan2(home.x - body.pos.x, home.z - body.pos.z)
		walking = true
		return
	if ai_t <= 0.0:
		ai_t = 2.5 + randf() * 3.0
		walking = randf() < 0.35
		if walking:
			target_yaw = randf() * TAU
	looking = dist < 24.0 and c.can_target
	if looking:
		look_at = c.eye
		if not walking:
			target_yaw = atan2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)

# ── a ghost: no lava, fire or water harm, its own hum ──
func _hazards(_dt: float, _c: Ctx) -> void:
	burn = 0.0

func _sounds(dt: float, dist: float) -> void:
	_hum -= dt
	if _hum <= 0.0:
		_hum = 3.5 + randf() * 2.0
		if dist < 28.0:
			manager.sfx("chime", body.pos + Vector3(0, 1.2, 0), 0.25, {"pitch": 0.55})

func _perf__process(dt: float) -> void:
	super._perf__process(dt)
	# a ghost: dithered see-through, a soft glow (set after the model's own update, which would make it solid)
	if model != null and dead <= 0.0:
		model.mat.set_shader_parameter("fade", FADE)
		model.mat.set_shader_parameter("self_glow", 0.55)
	if _glow != null:
		_glow.light_energy = 0.0 if dead > 0.0 else 0.5 + 0.15 * sin(age * 2.6)
