extends Mob
## Your death echo (docs/design/NEXT-UPDATE.md, section 3): when a fight kills you, a ghost of you rises where you
## fell, wearing your armour and holding your best weapon, and carrying everything you had. EchoManager owns the
## record (world.json "echo") and brings this body back whenever you come near; this file is how it looks and fights.
##
##   waiting   it drifts within a few blocks of where you fell and turns to watch you. It hums.
##   engaged   once you come within 16 blocks it fights, in the style your own fighting suggested:
##             (near a living boss it bides until you hit it, so you never have to fight both at once; and so it does near
##             the place you get up at, or it would strike you down there again and again with nothing in your hands)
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
var _bow: BowModel = null       # someone who fought from afar has it in both hands, as you do
var _bow_now := BowBody.Moment.new()
var _glow: OmniLight3D
var _hum := 0.0
var _boss_t := 0.0
var _biding := false
var your_door := false         # it rose near where you wake (EchoManager says so)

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
		_armor_mesh.skin = model.mesh_instance.skin
	_armor_mesh.mesh = MobModel.armor_mesh(model, armor_ids)
	if _held == null:
		_held = MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(Blocks.ATLAS)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.albedo_color = Color(0.75, 0.95, 1.0, 1.0)
		m.emission_enabled = true
		m.emission = Color(0.25, 0.55, 0.65)
		_held.material_override = m
		model.add_hand().add_child(_held)
	var bow := PlayerView.is_bow(weapon)
	_held.mesh = ItemMesh.for_item(weapon) if weapon > 0 and not bow else null
	if bow and _bow == null:
		var bm := StandardMaterial3D.new()
		bm.vertex_color_use_as_albedo = true
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.albedo_color = Color(0.75, 0.95, 1.0, 1.0)
		bm.emission_enabled = true
		bm.emission = Color(0.25, 0.55, 0.65)
		_bow = BowModel.new(bm)
		model.skel.add_child(_bow)
	elif not bow and _bow != null:
		_bow.queue_free()
		_bow = null
		model.reach = {}
	_held.transform = PlayerView.item_in_hand(weapon)
	if _glow == null:
		_glow = OmniLight3D.new()
		_glow.light_color = Color(0.55, 0.9, 1.0)
		_glow.light_energy = 0.6
		_glow.omni_range = 4.0
		_glow.shadow_enabled = false
		_glow.position = Vector3(0, 1.2, 0)
		add_child(_glow)

func _move(dt: float) -> void:
	if _bow == null or dead > 0.0:
		model.reach = {}
		super._perf__process(dt)
		return
	var to := look_at - body.pos - Vector3(0, head_y, 0)
	_bow_now.pitch = lerp_angle(_bow_now.pitch, atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.1)) if looking else 0.0, minf(1.0, dt * 6.0))
	_bow_now.raised = move_toward(_bow_now.raised, 1.0 if draw > 0.0 else 0.0, dt * 4.0)
	_bow_now.pull = BowView.pulled(clampf(draw, 0.0, 1.0))
	BowBody.reach(model, _bow_now)
	super._perf__process(dt)
	BowBody.hold(model, _bow, _bow_now)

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
func smoke_fools() -> bool: return false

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
		_biding = your_door or boss_near()
	if can and dist < ENGAGE and (sees or dist < 6.0) and (not _biding or angry > 0.0):
		engaged = true
		_lost = 0.0
	if engaged:
		_lost = _lost + dt if not sees else 0.0
		# "you ran" is judged by where YOU are, so its own circling can't carry it past the leash and heal it mid-fight;
		# a hard cap still stops it being dragged across the world
		if not can or you_home > LEASH or from_home > LEASH + 12.0 or dist > LEASH + 8.0 or _lost > 12.0:
			calm()       # you ran: it goes back to its spot and heals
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

## the fight is over: back to its spot, healed
func calm() -> void:
	engaged = false
	angry = 0.0
	hp = max_hp
	guarding = false
	_wind = -1.0

## a living boss close by (it would be two fights at once)
func boss_near() -> bool:
	for m: Mob in manager.mobs:
		if m != self and bool(m.def.get("boss", false)) and m.alive() and m.body.pos.distance_to(body.pos) < BOSS_NEAR:
			return true
	return false

func _reach(c: Ctx, dist: float) -> bool:
	return dist < REACH + body.half_w and absf(c.feet.y - body.pos.y) < 1.8

func break_off() -> bool:
	if not super.break_off(): return false
	_wind = -1.0
	return true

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
	_move(dt)
	# a ghost: dithered see-through, a soft glow (set after the model's own update, which would make it solid)
	if model != null and dead <= 0.0:
		model.mat.set_shader_parameter("fade", FADE)
		model.mat.set_shader_parameter("self_glow", 0.55)
	if _glow != null:
		_glow.light_energy = 0.0 if dead > 0.0 else 0.5 + 0.15 * sin(age * 2.6)
