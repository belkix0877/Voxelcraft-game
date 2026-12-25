extends Mob
## The Barrow Knight (Barrows floor 3): blackened plate over old bones, a carved shield and a long blade. It waits in
## its arena (BarrowManager wakes it, closes the doors and opens the vault when it falls). Three moves, each with a
## tell you can read:
##   - overhead cleave (close in): it raises the blade for 0.8 s, glowing, then brings it down on a wide arc in front.
##     Step back out of reach.
##   - shield rush (from 7-16 blocks, only when it can see you): it crouches behind the shield for 0.6 s, then
##     charges in a straight line. If it runs into a pillar it is stunned for 2 s: the window to hit it hard. It
##     pulls up short of the arena's walls, so the stun has to be set up with a pillar. Pillars break, so a fight
##     can go wrong if you mine them all.
## Walking into a pillar between you, it steers round it instead of pushing at the stone.
##   - once, at half health: it strikes the floor and two skeleton archers climb out at the arena's sides.
## Its shield takes most of a blow from the front while it guards or charges; stunned, it takes more.
## Like the other bosses it always acts (MobManager), ignores knockback and drops its spoils at your feet.

const KnightFall = preload("res://entities/knight_fall.gd")
const CLEAVE_RANGE := 3.4
const CLEAVE_ARC := 1.25          # radians either side of its facing
const CLEAVE_UP := 0.8            # the tell: the blade held high
const GUARD_T := 0.6              # the tell: crouched behind the shield
const RUSH_SPEED := 10.5
const RUSH_MAX := 1.6
const STUN_T := 2.0
const RUSH_MIN := 7.0             # closer than this a charge is too fast to read (Mike's fun pass)
const PILLAR := 22                # stone brick: the arena's pillars stun a charge; anything else, it brakes
const STUCK_T := 0.4              # pushing at a wall this long while walking: it steers along it
const SIDE_T := 1.0

var mode := "walk"                # walk, cleave_up, cleave, guard, rush, stunned, summon
var mode_t := 0.0
var rush_dir := Vector2.ZERO
var rush_cd := 3.0
var cleave_cd := 0.0
var summoned := false
var arena := {}                   # set by BarrowManager: {cx, cz, y, perp: Vector2i} for where the archers climb out
## read by MobModel: 0..1 blade raised (cleave tell), 0..1 shield forward (guard and rush), 0..1 slumped (stunned)
var raise := 0.0
var guard := 0.0
var slump := 0.0
var _stuck_t := 0.0
var _grains := 0.0
var _side_t := 0.0
var _side := Vector2.ZERO

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	body.step_height = 0.55

func drop_at() -> Vector3:
	return manager.player.position if manager != null and manager.player != null else body.pos

func death_cause() -> String:
	return "The Barrow Knight cut you down."

## the shield takes a blow from the front while it guards or charges; a stunned Knight takes more
func damage_taken(from: Vector3) -> float:
	if mode == "stunned":
		return 1.6
	if mode == "guard" or mode == "rush":
		var to := Vector2(from.x - body.pos.x, from.z - body.pos.z)
		if to.length() > 0.01 and absf(angle_difference(atan2(to.x, to.y), yaw)) < 1.2:
			manager.sfx("metal", body.pos + Vector3(0, 1.4, 0), 0.9)
			manager.fx.sparks(body.pos + Vector3(sin(yaw) * 0.6, 1.3, cos(yaw) * 0.6), 6)
			return 0.25
	return 1.0

## what crumbles off it drifts down: from the edge as that goes down through it, at the end from the blade
func _dust(dt: float) -> void:
	var end: KnightFall = model._kfall
	var late := end.late if end != null else 0.0
	var edge := KnightFall.crumbled(dead - late)
	if edge > 8.0 or manager == null or edge == KnightFall.crumbled(dead - late - 0.01): return
	_grains += dt * 70.0 * Settings.particle_density()
	var ahead := Vector3(sin(yaw), 0, cos(yaw))
	var shade := clampf(maxf(blk, sky * Game.daylight) * 0.9 + 0.1, 0.15, 1.0)
	while _grains >= 1.0:
		_grains -= 1.0
		var last := edge <= KnightFall.EDGE
		if late > 0.0:
			if not last: _dust_off(edge)
			continue
		var at := ahead * ((KnightFall.BLADE_AT.y if last else 0.0) + (randf() - 0.5) * 0.4) + ahead.cross(Vector3.UP) * (randf() - 0.5) * (0.2 if last else 0.9)
		at.y = clampf(edge + (KnightFall.LONGER if last else 0.0) + randf() * 0.3, 0.03, 2.2)
		var g := (0.5 + randf() * 0.2) * shade
		manager.fx.add(body.pos + at, Vector3((randf() - 0.5) * 0.5, randf() * 0.25, (randf() - 0.5) * 0.5), Color(g, g * 0.95, g * 0.87), 0.7 + randf() * 0.6, 0.04 + randf() * 0.05, 2.6, true)

## a grain off whichever part is going just now, where that part lies
func _dust_off(edge: float) -> void:
	var p: Dictionary = model.parts.pick_random()
	var b: AABB = p.box
	var y: float = edge - p.pivot.y
	if y < b.position.y - 0.2 or y > b.end.y + 0.1: return
	var i := model.parts.find(p)
	var at := model.skel.global_transform * model.skel.get_bone_pose(i) * Vector3(b.position.x + randf() * b.size.x, clampf(y, b.position.y, b.end.y), b.position.z + randf() * b.size.z)
	var g := (0.5 + randf() * 0.2) * clampf(maxf(blk, sky * Game.daylight) * 0.9 + 0.1, 0.15, 1.0)
	manager.fx.add(at, Vector3((randf() - 0.5) * 0.5, randf() * 0.4, (randf() - 0.5) * 0.5), Color(g, g * 0.95, g * 0.87), 0.7 + randf() * 0.6, 0.04 + randf() * 0.05, 2.6, true)

func _mode(m: String) -> void:
	mode = m
	mode_t = 0.0

func tick(dt: float, c: Ctx) -> void:
	_prev = body.pos
	age += dt
	state_t += dt
	mode_t += dt
	hurt = maxf(0.0, hurt - dt)
	kb = Vector2.ZERO
	walking = false
	attack_anim = maxf(0.0, attack_anim - dt * 2.5)
	raise = move_toward(raise, 1.0 if mode == "cleave_up" or mode == "summon" else 0.0, dt * (2.0 if mode == "cleave_up" or mode == "summon" else 6.0))
	guard = move_toward(guard, 1.0 if mode == "guard" or mode == "rush" else 0.0, dt * 5.0)
	slump = move_toward(slump, 1.0 if mode == "stunned" else 0.0, dt * 4.0)
	if dead > 0.0:
		set_state(State.DEAD)
		dead += dt
		model.mat.set_shader_parameter("self_glow", 0.35 * KnightFall.light(dead))
		_dust(dt)
		return
	light_t -= dt
	if light_t <= 0.0:
		light_t = 0.4
		refresh_light(c.world, c.daylight)
	model.mat.set_shader_parameter("self_glow", 0.35 + raise * 0.65)
	rush_cd -= dt
	cleave_cd -= dt
	var to := Vector2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
	var dist := to.length()
	var face := atan2(to.x, to.y)
	looking = c.can_target
	look_at = c.eye
	var move := Vector2.ZERO
	match mode:
		"walk":
			set_state(State.CHASE if c.can_target else State.IDLE)
			if not c.can_target:
				pass
			elif not summoned and hp < max_hp * 0.5:
				summoned = true
				_mode("summon")
				manager.tell("roar", body.pos, 0.8)
			elif dist < CLEAVE_RANGE - 0.4 and cleave_cd <= 0.0 and absf(c.feet.y - body.pos.y) < 2.5:
				_mode("cleave_up")
				manager.tell("metal", body.pos + Vector3(0, 2.2, 0), 0.6)
			elif dist > RUSH_MIN and dist < 16.0 and rush_cd <= 0.0 and absf(c.feet.y - body.pos.y) < 1.5 and clear_line(c):
				_mode("guard")
				manager.tell("metal", body.pos + Vector3(0, 1.2, 0), 0.7)
			elif dist > 1.6:
				move = _walk_dir(c, to, dt) * speed
				walking = true
			_turn(face, dt, 6.0)
		"cleave_up":
			_turn(face, dt, 3.0)    # it tracks you slowly while the blade is up: sidestepping works too
			if mode_t >= CLEAVE_UP:
				_mode("cleave")
				attack_anim = 1.0
				_cleave(c, to, dist)
		"cleave":
			if mode_t >= 0.45:
				cleave_cd = 1.4
				_mode("walk")
		"guard":
			_turn(face, dt, 8.0)
			if mode_t >= GUARD_T:
				rush_dir = Vector2(sin(yaw), cos(yaw))
				_mode("rush")
				manager.tell("roar", body.pos, 0.5)
		"rush":
			move = rush_dir * RUSH_SPEED
			walking = true
			if c.can_target and dist < 1.4 and absf(c.feet.y - body.pos.y) < 2.0:
				Events.emit_event("player_damage", {"amount": float(def.get("dmg", 7)) * 0.85 * c.dmul, "cause": "The Barrow Knight ran you down.", "from": body.pos, "mob": self})
				c.player.knockback(Vector3(rush_dir.x, 0, rush_dir.y) * 13.0, 7.0)
				rush_cd = 6.0
				_mode("walk")
			elif mode_t > 0.05 and wall_ahead(c.world) > 0 and wall_ahead(c.world) != PILLAR:
				_brake()
			elif mode_t > 0.1 and body.hit_wall:
				if _block_hit(c.world) == PILLAR:
					_stun()
				else:
					_brake()
			elif mode_t >= RUSH_MAX:
				rush_cd = 4.0
				_mode("walk")
		"stunned":
			set_state(State.IDLE)
			if mode_t >= STUN_T:
				rush_cd = 5.0
				_mode("walk")
		"summon":
			_turn(face, dt, 4.0)
			if mode_t >= 1.0:
				_summon(c)
				_mode("walk")
	# move: the brain's speed, eased; no knockback for a Knight in plate
	var k := minf(1.0, dt * (12.0 if mode == "rush" else 8.0))
	body.vel.x += (move.x - body.vel.x) * k
	body.vel.z += (move.y - body.vel.z) * k
	var before := body.pos
	body.step(dt)
	hspeed = Vector2(body.pos.x - before.x, body.pos.z - before.z).length() / maxf(dt, 0.0001)
	vel_y = body.vel.y
	on_ground = body.on_ground

## a clear line from its eyes to yours (no charging at a pillar you hide behind)
func clear_line(c: Ctx) -> bool:
	return Mob._line_of_sight(c.world, body.pos + Vector3(0, 1.8, 0), c.eye)

## straight at you, or, after pushing at stone for a moment, along it toward the freer side for a second
func _walk_dir(c: Ctx, to: Vector2, dt: float) -> Vector2:
	var fwd := to.normalized()
	if _side_t > 0.0:
		_side_t -= dt
		return (_side * 0.85 + fwd * 0.3).normalized()
	if body.hit_wall and hspeed < speed * 0.35:
		_stuck_t += dt
	else:
		_stuck_t = maxf(0.0, _stuck_t - dt)
	if _stuck_t >= STUCK_T:
		_stuck_t = 0.0
		_side_t = SIDE_T
		var perp := Vector2(-fwd.y, fwd.x)
		var a := Vector3(perp.x, 0, perp.y)
		var free_a := not c.world.is_solid(floori(body.pos.x + a.x * 1.2), floori(body.pos.y + 0.5), floori(body.pos.z + a.z * 1.2))
		var free_b := not c.world.is_solid(floori(body.pos.x - a.x * 1.2), floori(body.pos.y + 0.5), floori(body.pos.z - a.z * 1.2))
		_side = perp if free_a and (not free_b or randf() < 0.5) else -perp
		return _side
	return fwd

## the block a little ahead of a charge (waist or chest high), or 0 if both are clear
func wall_ahead(w: VoxelWorld) -> int:
	var reach := body.half_w + 1.1
	var x := floori(body.pos.x + rush_dir.x * reach)
	var z := floori(body.pos.z + rush_dir.y * reach)
	for dy in [0.5, 1.5]:
		var y := floori(body.pos.y + dy)
		if w.is_solid(x, y, z):
			return w.get_block(x, y, z)
	return 0

## the block it ran into (just past its shield)
func _block_hit(w: VoxelWorld) -> int:
	var reach := body.half_w + 0.3
	for dy in [0.5, 1.5]:
		var x := floori(body.pos.x + rush_dir.x * reach)
		var y := floori(body.pos.y + dy)
		var z := floori(body.pos.z + rush_dir.y * reach)
		if w.is_solid(x, y, z):
			return w.get_block(x, y, z)
	return 0

## a charge at the arena wall: it digs its heels in and stops short, no stun
func _brake() -> void:
	rush_cd = 3.5
	_mode("walk")
	body.vel.x = rush_dir.x * 1.5
	body.vel.z = rush_dir.y * 1.5
	manager.sfx("metal", body.pos + Vector3(0, 0.3, 0), 0.5)
	manager.fx.poof(body.pos + Vector3(rush_dir.x * 0.5, 0.2, rush_dir.y * 0.5), Vector3(0.6, 0.2, 0.6), Color(0.5, 0.47, 0.44), 0.5, 10)

func _turn(want: float, dt: float, rate: float) -> void:
	yaw = lerp_angle(yaw, want, minf(1.0, dt * rate))
	target_yaw = yaw

## the blade comes down: a wide arc in front, sparks along it
func _cleave(c: Ctx, to: Vector2, dist: float) -> void:
	manager.sfx("boom", body.pos, 0.45)
	for i in 9:
		var a := yaw + (float(i) / 8.0 - 0.5) * CLEAVE_ARC * 2.0
		manager.fx.add(body.pos + Vector3(sin(a) * 2.4, 0.3, cos(a) * 2.4), Vector3(sin(a) * 2.0, 2.5, cos(a) * 2.0),
			Color(0.8, 0.7, 1.0), 0.45, 0.12, 6.0)
	if not c.can_target or dist > CLEAVE_RANGE or absf(c.feet.y - body.pos.y) > 2.5:
		return
	if dist > 0.6 and absf(angle_difference(atan2(to.x, to.y), yaw)) > CLEAVE_ARC:
		return
	Events.emit_event("player_damage", {"amount": float(def.get("dmg", 7)) * c.dmul, "cause": death_cause(), "from": body.pos, "mob": self})
	var away := to.normalized() if dist > 0.01 else Vector2(sin(yaw), cos(yaw))
	c.player.knockback(Vector3(away.x, 0, away.y) * 9.0, 5.0)

## a rush into stone: it reels, open to blows
func _stun() -> void:
	_mode("stunned")
	body.vel.x = -rush_dir.x * 3.0
	body.vel.z = -rush_dir.y * 3.0
	manager.sfx("boom", body.pos, 0.9)
	manager.fx.poof(body.pos + Vector3(rush_dir.x * 0.7, 1.0, rush_dir.y * 0.7), Vector3(0.5, 0.8, 0.5), Color(0.55, 0.52, 0.5), 0.8, 16)

## at half health: the blade strikes the floor and two archers climb out at the arena's sides
func _summon(c: Ctx) -> void:
	manager.sfx("boom", body.pos, 1.0)
	for i in 20:
		var a := float(i) / 20.0 * TAU
		manager.fx.add(body.pos + Vector3(cos(a), 0.2, sin(a)), Vector3(cos(a) * 7.0, 1.5, sin(a) * 7.0), Color(0.75, 0.6, 1.0), 0.6, 0.18, 3.0)
	var spots: Array[Vector3] = []
	if not arena.is_empty():
		var perp: Vector2i = arena.perp
		for s in [-1, 1]:
			spots.append(Vector3(float(arena.cx) + 0.5 + perp.x * 6 * s, float(arena.y), float(arena.cz) + 0.5 + perp.y * 6 * s))
	else:
		for s in [-1, 1]:
			spots.append(body.pos + Vector3(4.0 * s, 0.0, 0.0))
	for p in spots:
		var m := manager.spawn("skeleton", p)
		if m != null:
			m.angry = 30.0
			manager.fx.poof(p + Vector3(0, 0.5, 0), Vector3(0.4, 0.5, 0.4), Color(0.4, 0.36, 0.3), 0.7, 10)

func save() -> Dictionary:
	var d := super()
	d.summoned = summoned
	return d

func restore(d: Dictionary) -> void:
	super(d)
	summoned = bool(d.get("summoned", false))
