class_name Mob
extends Node3D
## One creature: an explicit AI state machine (ported from legacy-web/game/js/09_physics.js updateMob and
## 17_game.js updateMobs), box physics through VoxelBody, and a MobModel for looks.
##
##   IDLE ⇄ WANDER        timers pick a new heading every few seconds (animals glance at a nearby player)
##   → CHASE              hostile and sees you within 16 blocks (remembers you for a few seconds)
##   → KITE               archers (skeletons) keep their distance, strafe, draw and shoot
##   → FLEE               struck animals bolt away from the blow for a few seconds
##   → DEAD               tips over and fades; MobManager removes it
## Slimes hop instead of walking; spiders climb walls, leap at you, and are only hostile in the dark or
## when provoked; zombies and skeletons burn under the open sky by day.
##
## Physics runs on the fixed tick (tick()); the node's position is interpolated between ticks in
## _process for smooth motion at any frame rate. Stage 3 types (imps, stalkers, villagers, bosses)
## extend this class and override think() (or tick()); MobManager.TYPE_SCRIPTS picks the script.

enum State { IDLE, WANDER, FLEE, CHASE, KITE, DEAD }
const STATE_NAMES := ["idle", "wander", "flee", "chase", "kite", "dead"]
const GRAVITY := 28.0
const LIES := {"skeleton": 4.5, "zombie": 3.0, "knight": 5.0}      # bodies that lie a while (what they drop is there at once)
const SENSE_RANGE := 16.0       # sees you within this (line of sight)
const CHASE_RANGE := 24.0       # keeps chasing within this while it remembers you
const MEMORY := 5.0             # seconds it keeps chasing after losing sight
const JUMP_V := 8.2
const CAUSES := {"zombie": "A zombie got you.", "spider": "A spider got you.", "slime": "A slime got you.",
	"skeleton": "A skeleton got you.", "imp": "An ember imp got you.", "stalker": "A stalker got you."}

## the world as one mob sees it this tick (one shared instance, refilled by MobManager every tick)
class Ctx:
	var world: VoxelWorld
	var manager: MobManager
	var player: Player
	var feet := Vector3.ZERO          # player feet
	var eye := Vector3.ZERO           # player eyes
	var can_target := false           # survival, alive, not peaceful
	var daylight := 1.0
	var dmul := 1.0                   # damage multiplier by difficulty

var type := ""
var def := {}
var hostile := false
var body: VoxelBody
var manager: MobManager
var model: MobModel

var hp := 10.0
var max_hp := 10.0
var speed := 1.0
var yaw := 0.0                  # facing (body); the model turns to it
var target_yaw := 0.0           # where the brain wants to face
var move_off := 0.0             # walk direction relative to the facing (kiting: back away, strafe)
var walking := false
var state: int = State.IDLE
var state_t := 0.0
var ai_t := 0.0
var attack_cd := 0.0
var panic := 0.0
var angry := 0.0
var hurt := 0.0
var dead := 0.0                 # seconds since death (0 = alive)
var lies := 1.0                 # and how many until its body is gone
var burn := 0.0
var burn_t := 0.0
var sheared := false
var regrow := 0.0
var fleece := 0.0               # a sheep's winter wool, 0 .. 1 (year_life.gd)
var young := 0.0                # seconds until it's grown, 0 a grown one
var small := 1.0                # and how big it is meanwhile
var bore := 0                   # the last year it had a young one
var sound_t := 0.0
var voice_t := 0.0              # seconds until it may call out again as it strikes (no growl every second)
var _feet := 0                  # feet that have come down (which of them sound: "creature_steps" in audio.json)
var _fall_v := 0.0              # how fast it was falling, for the thump when it lands
var _fall_top := -INF           # and the highest it was since it last stood, swam or hung on something
var _bank_t := 0.0              # seconds until it looks for the bank again
var size := 2                   # slimes: 2 big, 1 small
var hop_t := 0.0
var age := 0.0
var barrow := ""              # a Barrow guard: its room's key (BarrowManager parks it instead of despawning it)
var kb := Vector2.ZERO          # knockback velocity (decays)
var _reeled := 0.0              # until it can be broken off again
const REEL_AGAIN := 3.0
var struck := {}                # the last blow: {at, way, hard, moving, ms}, for the way it falls (tumble.gd)
var flee_yaw := 0.0
var hold := 0.0                 # stop and turn (at a cliff edge, a high wall)
var strafe := 1.0
var strafe_t := 0.0
var draw_t := -1.0              # skeletons: drawing the bow (seconds left, <0 not drawing)

# senses
var sees := false
var fooled := false             # it has lost you in a flintlock's smoke, and goes to...
var lost_at := Vector3.ZERO     # ...where it saw you last
var _fooled_t := 0.0
var sight := SENSE_RANGE         # how far off it notices you (a keen beast: further)
var memory := 0.0
var see_t := 0.0
var light_t := 0.0
var dark := false
var sky := 1.0                  # 0..1 sky light where the mob is (not scaled by daylight)
var blk := 0.0                  # 0..1 block light
var sky_raw := 15

# read by MobModel
var hspeed := 0.0
var vel_y := 0.0
var on_ground := false
var chasing := false
var looking := false
var look_at := Vector3.ZERO
var head_y := 1.0
var attack_anim := 0.0
var draw := 0.0

var tick_every := 1             # MobManager ticks far creatures every 2nd or 3rd step
var _since := 0
var _acc := 0.0
var _rest_n := 0
var trod := Vector3i(0, -99, 0)     # the block it last stood on (world/trails.gd)
var net := 0                    # its number, for friends in this world (net/herd.gd)
var guided := -1.0              # in a friend's world: seconds between two words from the host about where it is. It doesn't think
var _word := 0.0                # and since the last one
var _prev := Vector3.ZERO       # body position at the previous tick (render interpolation)
var _anim_skip := 0
var _anim_dt := 0.0

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	type = t
	def = d
	manager = m
	hostile = bool(d.get("hostile", false))
	hp = float(d.get("hp", 10)); max_hp = hp
	speed = float(d.get("speed", 1.0))
	lies = float(LIES.get(t, 1.0))
	body = VoxelBody.new(w, float(d.get("w", 0.6)) * 0.5, float(d.get("h", 1.8)))
	body.step_height = 0.55
	head_y = body.height * 0.82
	yaw = randf() * TAU
	target_yaw = yaw
	sound_t = 4.0 + randf() * 12.0
	light_t = randf() * 0.5
	see_t = randf() * 0.25
	model = MobModel.new(model_name(), body.half_w)
	model.yaw_s = yaw
	add_child(model)

func model_name() -> String:
	return type

## slimes come in two sizes
func set_size(s: int) -> void:
	size = s
	var e := 0.9 if s >= 2 else 0.46
	body.half_w = e * 0.5
	body.height = e
	hp = 8.0 if s >= 2 else 3.0
	max_hp = hp
	head_y = e * 0.7
	model.half_w = body.half_w

## a young one, with so many seconds to grow yet
func set_young(t: float) -> void:
	young = maxf(t, 0.0)
	max_hp = float(def.get("hp", 10)) * (0.5 if young > 0.0 else 1.0)
	hp = minf(hp, max_hp)
	small = YearLife.size_of(young)
	_fit()

func _fit() -> void:
	body.half_w = float(def.get("w", 0.6)) * 0.5 * small
	body.height = float(def.get("h", 1.8)) * small
	head_y = body.height * 0.82

func _grow(dt: float) -> void:
	young = maxf(0.0, young - dt)
	var now := YearLife.size_of(young)
	if now - small < 0.03 and young > 0.0: return
	var was := small
	small = now
	_fit()
	if body.blocked_at(body.pos):          # no room beside this wall: a little later
		small = was
		_fit()
		young = maxf(young, 2.0)
	elif young <= 0.0:
		max_hp = float(def.get("hp", 10))
		hp += max_hp * 0.5

func place(p: Vector3) -> void:
	body.pos = p
	_prev = p
	_fall_top = -INF
	position = p

func alive() -> bool:
	return dead <= 0.0

func set_state(s: int) -> void:
	if state != s:
		state = s
		state_t = 0.0

func state_name() -> String:
	return STATE_NAMES[state]

func damage_amount() -> float:
	if type == "slime" and size < 2:
		return 1.0
	return float(def.get("dmg", 0))

## one of the small slimes a big one comes apart into, already in the world
func small_one(at: Vector3) -> Mob:
	var s := manager.spawn("slime", at)
	if s != null: s.set_size(1)
	return s

## what one of an archer's arrows does
func arrow_damage() -> float:
	return float(def.get("dmg", 3))

func death_cause() -> String:
	return CAUSES.get(type, "A creature got you.")

## the boxes a blow can land on (the Void Wyrm adds its body segments)
func hit_boxes() -> Array:
	return [body.aabb()]

## where its drops appear (bosses: at the player's feet)
func drop_at() -> Vector3:
	return body.pos

## how much of a blow from `from` it takes (1 = all; the Barrow Knight's shield takes some)
func damage_taken(_from: Vector3) -> float:
	return 1.0

## a blast from close by breaks off what it's about to do, and for a moment it only reels. Not a boss, and nothing twice in
## three seconds; true if it did
func break_off() -> bool:
	if not alive() or bool(def.get("boss", false)) or _reeled > 0.0:
		return false
	_reeled = REEL_AGAIN
	attack_cd = maxf(attack_cd, 1.2)
	hold = maxf(hold, 0.6)
	attack_anim = 0.0
	draw_t = -1.0
	draw = 0.0
	return true

# ── the fixed tick ──
func tick(dt: float, c: Ctx) -> void:
	_prev = body.pos
	age += dt
	state_t += dt
	hurt = maxf(0.0, hurt - dt)
	attack_anim = maxf(0.0, attack_anim - dt * 3.0)
	if dead > 0.0:
		set_state(State.DEAD)
		dead += dt
		walking = false
		looking = false
		draw = 0.0
		burn = 0.0
		body.vel.x *= 0.9
		body.vel.z *= 0.9
		_physics(dt, c, 0.0)
		return
	voice_t -= dt
	_reeled -= dt
	ai_t -= dt; attack_cd -= dt; panic -= dt; angry -= dt; hold -= dt; memory -= dt
	if sheared:
		regrow -= dt
		if regrow <= 0.0:
			sheared = false
	if young > 0.0: _grow(dt)
	var to := c.feet - body.pos
	var dist := Vector2(to.x, to.z).length()
	var t0 := Time.get_ticks_usec() if tick_prof else 0
	if tick_prof: tick_prof_n += 1
	_sense(dt, c, to, dist)
	if fooled:
		to = lost_at - body.pos
		dist = Vector2(to.x, to.z).length()
		_fooled_t += dt
		if dist < 1.0 or _fooled_t > MEMORY or not c.can_target: _forget()
	if tick_prof: t0 = _lap("sense", t0)
	think(dt, c, to, dist)
	if fooled and looking: look_at = lost_at + Vector3(0, 1.4, 0)
	if body.in_liquid: _to_the_bank(dt)
	if tick_prof: t0 = _lap("think", t0)
	_steer(dt)
	var sp := _speed()
	if tick_prof: t0 = _lap("steer", t0)
	if sp > 0.0 and on_ground and not chasing:
		sp = _avoid_hazards(c, sp)
	if tick_prof: t0 = _lap("avoid hazards", t0)
	_physics(dt, c, sp)
	_landing()
	if tick_prof: t0 = _lap("physics", t0)
	_hazards(dt, c)
	if tick_prof: t0 = _lap("hazards", t0)
	_sounds(dt, dist)
	if tick_prof: t0 = _lap("sounds", t0)

## 7e profiling (tests/measure_mobs.gd): off in the game; when on, tick() adds each phase's time in µs
static var tick_prof := false
static var tick_prof_us := {}
static var tick_prof_n := 0

static func _lap(phase: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	tick_prof_us[phase] = int(tick_prof_us.get(phase, 0)) + now - since
	return now

## light and line of sight, on timers (they cost a few lookups each)
func _sense(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	var far := dist > 40.0
	light_t -= dt
	if light_t <= 0.0:
		light_t = 1.5 if far else 0.4
		refresh_light(c.world, c.daylight)
		if Seasons.current != null: _out_of_ice(c.world)
		if type == "sheep": fleece = YearLife.fleece(body.pos)
	if not hostile or not c.can_target or dist > maxf(CHASE_RANGE, sight) + 2.0 or absf(to.y) > 10.0:
		sees = false
		return
	see_t -= dt
	if see_t <= 0.0:
		see_t = 0.25
		sees = _line_of_sight(c.world, eye_position(), c.eye)
		if sees and manager != null and manager.smoke != null and smoke_fools() and manager.smoke.hides(eye_position(), c.eye):
			sees = false
			if not fooled and (memory > 0.0 or angry > 0.0):
				fooled = true
				_fooled_t = 0.0
				lost_at = c.feet
		elif sees: fooled = false

## does smoke hide you from it? (not from a boss, nor from the beasts with a name)
func smoke_fools() -> bool: return not bool(def.get("boss", false))

## you weren't where it saw you last: it stands and looks about, and goes its way
func _forget() -> void:
	fooled = false
	memory = 0.0
	angry = 0.0
	hold = maxf(hold, 0.8)
	ai_t = 0.8

## the lake has frozen over with it in the water: up onto the ice it goes
func _out_of_ice(w: VoxelWorld) -> void:
	if dead > 0.0 or bool(def.get("boss", false)): return
	var x := floori(body.pos.x)
	var z := floori(body.pos.z)
	var y := floori(body.pos.y)
	for up in range(0, ceili(body.height) + 2):
		if w.get_block(x, y + up, z) != Blocks.ICE or w.get_meta_at(x, y + up, z) != Frost.MARK: continue
		var on := Vector3(body.pos.x, y + up + 1, body.pos.z)
		if body.blocked_at(on): on = Vector3(x + 0.5, on.y, z + 0.5)
		if body.blocked_at(on): return
		body.pos = on
		body.vel = Vector3.ZERO
		if manager != null: manager.sfx("splash", on, 0.4, {"pitch": 1.2})
		return

func on_ice(w: VoxelWorld) -> bool:
	return w.get_block(floori(body.pos.x), floori(body.pos.y - 0.2), floori(body.pos.z)) == Blocks.ICE

## out on a frozen lake: to the nearest bank, if one is in sight
func _ashore(w: VoxelWorld) -> void:
	if not on_ice(w): return
	var y := floori(body.pos.y - 0.2)
	for far in [2, 4, 7, 11, 16]:
		for i in 8:
			var a := i * TAU / 8.0
			var x := floori(body.pos.x + sin(a) * far)
			var z := floori(body.pos.z + cos(a) * far)
			var id := w.get_block(x, y, z)
			if id == Blocks.ICE or Blocks.solid[id] == 0: continue
			walking = true
			target_yaw = a
			ai_t = clampf(far / maxf(speed, 0.4), 1.0, 6.0)
			return

## samples the (approximate) light where the mob is; snap = no fade (just spawned)
func refresh_light(world: VoxelWorld, daylight: float, snap := false) -> void:
	var lx := floori(body.pos.x)
	var ly := floori(body.pos.y + body.height * 0.6)
	var lz := floori(body.pos.z)
	sky_raw = MobLight.sky(world, lx, ly, lz)
	var b := MobLight.block(world, lx, ly, lz)
	sky = sky_raw / 15.0
	blk = b / 15.0
	dark = maxi(b, roundi(sky_raw * daylight)) <= 7
	if snap:
		model.sky_s = sky
		model.blk_s = blk

func eye_position() -> Vector3:
	return body.pos + Vector3(0, head_y, 0)

## true if nothing solid lies between a and b (plants and other non-solid blocks don't block)
static func _line_of_sight(world: VoxelWorld, a: Vector3, b: Vector3) -> bool:
	var d := b - a
	var len := d.length()
	if len < 0.01:
		return true
	var dir := d / len
	var o := a
	var left := len
	for i in 4:
		var hit := world.raycast(o, dir, left)
		if hit.is_empty():
			return true
		var hd: float = hit.dist
		if hd >= left - 0.3:
			return true
		if Blocks.solid[int(hit.id)] == 1:
			return false
		o += dir * (hd + 0.05)
		left -= hd + 0.05
	return true

## the brain: state transitions and what to do in each state. Sets walking, target_yaw, move_off,
## looking/look_at; attacks through manager. Override for new kinds of creature.
func think(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	var hostile_now := hostile and (type != "spider" or dark or angry > 0.0)
	var in_range := c.can_target and hostile_now and absf(to.y) < 8.0
	if in_range and ((sees and dist < sight) or (angry > 0.0 and dist < CHASE_RANGE)):
		memory = MEMORY
	var sensed := in_range and memory > 0.0 and dist < maxf(CHASE_RANGE, sight)
	if sensed:
		set_state(State.KITE if bool(def.get("ranged", false)) else State.CHASE)
	elif panic > 0.0:
		set_state(State.FLEE)
	elif state != State.IDLE and state != State.WANDER:
		set_state(State.WANDER if walking else State.IDLE)
	chasing = state == State.CHASE or state == State.KITE
	move_off = 0.0
	if state != State.KITE:
		draw_t = -1.0
		draw = maxf(0.0, draw - dt * 3.0)
	match state:
		State.KITE:
			_kite(dt, c, to, dist)
		State.CHASE:
			_chase(dt, c, to, dist)
		State.FLEE:
			looking = false
			if ai_t <= 0.0:
				ai_t = 0.4 + randf() * 0.4
				target_yaw = flee_yaw + (randf() - 0.5) * 1.6
			walking = true
		_:
			if ai_t <= 0.0:
				ai_t = 2.0 + randf() * 4.0
				walking = randf() < 0.55
				if walking:
					target_yaw = randf() * TAU
				if young > 0.0: _keep_close()
				if not hostile: _ashore(c.world)
				if not hostile:
					seek_cover(c.world, 12.0)
				# animals take an interest in a player standing close by
				looking = not hostile and dist < 7.0 and not walking and randf() < 0.7
				set_state(State.WANDER if walking else State.IDLE)
			if looking:
				look_at = c.eye
				if dist > 9.0:
					looking = false

## a young one stays by its mother, runs to catch up, and hops about for no reason at all
func _keep_close() -> void:
	ai_t *= 0.5
	if on_ground and randf() < 0.3: body.vel.y = 5.0
	var by := YearLife.mother(self)
	if by == null: return
	var way := by.body.pos - body.pos
	if Vector2(way.x, way.z).length() > 2.5:
		walking = true
		target_yaw = atan2(way.x, way.z) + (randf() - 0.5) * 0.5

## as the sky closes they make for a tree or a roof, and stay there until it opens again
func seek_cover(w: VoxelWorld, reach: float) -> void:
	if Game.gloom < 0.45:
		return
	if Cover.covered(w, body.pos):
		walking = false
		ai_t = 3.0 + randf() * 5.0
		return
	var at := Cover.find(w, body.pos, reach)
	if at != body.pos:
		var way := at - body.pos
		walking = true
		target_yaw = atan2(way.x, way.z)
		ai_t = clampf(Vector2(way.x, way.z).length() / maxf(speed, 0.4) + 0.4, 1.0, 9.0)      # (and a moment to turn)

func _chase(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	target_yaw = atan2(to.x, to.z)
	walking = dist > 0.8
	looking = true
	look_at = c.eye
	if type == "spider" and on_ground and dist < 4.0 and dist > 1.5 and attack_cd <= 0.3 and randf() < dt * 2.0:
		body.vel.y = 6.5
		kb = Vector2(to.x, to.z) / dist * 5.0
		manager.tell("spider_leap", body.pos)
	var reach := 1.6 if type == "spider" else 1.4
	if dist < reach + body.half_w - 0.3 and absf(c.feet.y - body.pos.y) < 1.7 and attack_cd <= 0.0 and not fooled:
		attack_cd = 1.0
		attack_anim = 1.0
		strike_sound()
		manager.melee(self)

func _kite(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	target_yaw = atan2(to.x, to.z)
	looking = true
	look_at = c.eye
	strafe_t -= dt
	if strafe_t <= 0.0:
		strafe_t = 1.5 + randf() * 2.5
		strafe = -strafe if randf() < 0.6 else strafe
	if dist > 11.0:
		walking = true
	elif dist < 5.0:
		walking = true
		move_off = PI                    # back away, still facing you
	else:
		walking = draw_t < 0.0           # circle while not drawing
		move_off = strafe * PI * 0.5
	# draw, then loose an arrow (a readable wind-up instead of instant shots)
	if draw_t >= 0.0:
		draw_t -= dt
		draw = minf(1.0, draw + dt * 2.2)
		if not sees and draw_t > 0.15:
			draw_t = -1.0
		elif draw_t < 0.0:
			attack_cd = 1.8 + randf() * 0.8
			manager.shoot_at_player(self)
	else:
		draw = maxf(0.0, draw - dt * 3.0)
		if dist < 17.0 and attack_cd <= 0.0 and sees:
			draw_t = 0.55
			manager.tell("bow_draw", body.pos + Vector3(0, head_y, 0))   # you hear the string before the arrow

## how much a step of theirs wears the ground, beside one of yours (world/trails.gd)
func wears() -> float:
	return Trails.LIGHT_FEET

func _steer(dt: float) -> void:
	var rate := 9.0 if chasing else (7.0 if state == State.FLEE else 4.5)
	var d := wrapf(target_yaw - yaw, -PI, PI)
	yaw = wrapf(yaw + clampf(d, -rate * dt, rate * dt), -PI, PI)

func _speed() -> float:
	if not walking or hold > 0.0:
		return 0.0
	var sp := speed * (1.9 if panic > 0.0 else 1.0) * (0.6 if body.in_liquid else 1.0)
	if hostile and in_hedge():
		sp *= HEDGE_SLOW
	if state == State.KITE and move_off != 0.0:
		sp *= 0.65 if move_off == PI else 0.45
	# turn mostly in place: don't march sideways while facing the wrong way
	var off := absf(wrapf(target_yaw - yaw, -PI, PI))
	if off > 1.2 and not chasing:
		sp *= 0.25
	return sp

## wandering and fleeing creatures don't walk off high drops or into lava or water
func _avoid_hazards(c: Ctx, sp: float) -> float:
	var my := yaw + move_off
	var ahead := body.half_w + 0.6
	var fx := floori(body.pos.x + sin(my) * ahead)
	var fz := floori(body.pos.z + cos(my) * ahead)
	var fy := floori(body.pos.y + 0.01)
	var w := c.world
	var cliff := not w.is_solid(fx, fy, fz) and not w.is_solid(fx, fy - 1, fz) and not w.is_solid(fx, fy - 2, fz) and not w.is_solid(fx, fy - 3, fz)
	var below := w.get_block(fx, fy - 1, fz)
	var here := w.get_block(fx, fy, fz)
	var wet := Blocks.model[below] == Blocks.M_LIQUID or Blocks.model[here] == Blocks.M_LIQUID
	var unloaded := not w.is_ready_at(fx, fz)
	# the calm ones don't set out over a frozen lake
	# (nor over a corner of it, which a look that far ahead goes past)
	var ice: bool = not hostile and panic <= 0.0 and get("owned") != true \
			and (below == Blocks.ICE or w.get_block(floori(body.pos.x + sin(my) * 0.12), fy - 1, floori(body.pos.z + cos(my) * 0.12)) == Blocks.ICE) and not on_ice(w)
	if (cliff or wet or unloaded or ice) and not body.in_liquid:
		target_yaw = yaw + PI * (0.6 + randf() * 0.8)
		flee_yaw = target_yaw
		hold = 0.35
		return 0.0
	return sp

func _physics(dt: float, c: Ctx, sp: float) -> void:
	var hops := bool(def.get("hops", false))
	if hops and dead <= 0.0:
		# slimes move in hops: still on the ground, gliding in the air
		if body.on_ground:
			sp = 0.0
			hop_t -= dt
			if walking and hop_t <= 0.0:
				body.vel.y = 6.0 + size * 0.6
				hop_t = (0.35 if chasing else 0.6) + randf() * 0.8
		else:
			sp = speed * 1.3 if walking else 0.0
	var my := yaw + move_off
	body.vel.x = sin(my) * sp + kb.x
	body.vel.z = cos(my) * sp + kb.y
	kb *= pow(0.02, dt)
	if kb.length_squared() < 0.0004:
		kb = Vector2.ZERO
	# liquids: creatures paddle up to the surface
	var lid := c.world.get_block(floori(body.pos.x), floori(body.pos.y + minf(0.6, body.height * 0.5)), floori(body.pos.z))
	var swimming := Blocks.model[lid] == Blocks.M_LIQUID
	if swimming:
		var cur := current()
		body.vel.x += cur.x
		body.vel.z += cur.z
	if swimming and dead <= 0.0:
		body.vel.y = minf(body.vel.y + 18.0 * dt, 2.2)
	elif swimming and floats():
		body.vel.y = minf(body.vel.y + 6.0 * dt, 0.7)
	else:
		body.vel.y = maxf(body.vel.y - GRAVITY * dt, -40.0)
	var before := body.pos
	# a creature standing still on solid ground only re-checks its footing now and then
	var resting := sp == 0.0 and kb == Vector2.ZERO and body.on_ground and not swimming and dead <= 0.0 \
		and absf(body.vel.x) < 0.001 and absf(body.vel.z) < 0.001 and body.vel.y <= 0.0   # (not a slime taking off)
	_rest_n = _rest_n + 1 if resting else 0
	if resting and _rest_n % 8 != 1:
		body.vel.y = 0.0
		hspeed = 0.0
		vel_y = 0.0
		return
	if dt > 0.021:
		# a far creature's big step: move in halves so nothing tunnels through a floor
		body.step(dt * 0.5, 0.0)
		var hw := body.hit_wall
		body.step(dt * 0.5, 0.0)
		body.hit_wall = body.hit_wall or hw
	else:
		body.step(dt, 0.0)
	if dead <= 0.0 and walking:
		if body.hit_wall and body.on_ground and not hops:
			if climbs(true) and (chasing or _jumpable()):
				body.vel.y = JUMP_V + GRAVITY * dt * 0.5      # (as high whatever the step of time)
			else:
				target_yaw = yaw + PI * (0.5 + randf() * 0.5)
				hold = 0.3
		elif type == "spider" and body.hit_wall and climbs():
			body.vel.y = maxf(body.vel.y, 3.2)      # spiders climb walls
			_fall_top = -INF
		elif body.in_liquid and body.hit_wall:
			body.vel.y = maxf(body.vel.y, 4.5)      # climb out onto the bank (till its feet are out, or it never gets there)
	hspeed = Vector2(body.pos.x - before.x, body.pos.z - before.z).length() / maxf(dt, 0.0001)
	vel_y = body.vel.y
	on_ground = body.on_ground

## goes up what stands before it: a spider climbs it, the others hop on it if it's one block high (`hop`)
func climbs(_hop := false) -> bool: return true

## the wall in front is one block high (a jump clears it)
func _jumpable() -> bool:
	var my := yaw + move_off
	var ahead := body.half_w + 0.5
	var fx := floori(body.pos.x + sin(my) * ahead)
	var fz := floori(body.pos.z + cos(my) * ahead)
	var fy := floori(body.pos.y + 0.1)      # (a path lies a little lower)
	for k in range(1, ceili(body.height) + 1):
		if body.world.is_solid(fx, fy + k, fz):
			return false
	return true

## a Bramble Hedge (the Thornback's drop): hostile creatures in it slow to HEDGE_SLOW and take HEDGE_DPS
const HEDGE_SLOW := 0.15       # with HEDGE_DPS from Mike's runs: one row buys 1-2.5 s, three rows stop a zombie
const HEDGE_DPS := 2.5
static var _hedge_id := -1

func in_hedge() -> bool:
	if _hedge_id < 0:
		_hedge_id = int(Data.block_ids.get("BRAMBLE_HEDGE", 0))
	if _hedge_id == 0 or body == null or body.world == null:
		return false
	var x := floori(body.pos.x)
	var z := floori(body.pos.z)
	return body.world.get_block(x, floori(body.pos.y + 0.1), z) == _hedge_id \
		or body.world.get_block(x, floori(body.pos.y + minf(0.9, body.height * 0.6)), z) == _hedge_id

## sunlight burns the undead; lava hurts everyone; brambles prick hostile creatures
func _hazards(dt: float, c: Ctx) -> void:
	burn = 0.0
	if hostile and dead <= 0.0 and in_hedge():
		hp -= dt * HEDGE_DPS
		hurt = maxf(hurt, 0.08)
		if hp <= 0.0:
			manager.kill(self, false)
			return
	if (type == "zombie" or bool(def.get("burns", false))) and c.daylight > 0.75 and sky_raw >= 14 and not (Game.rain > 0.85 and bool(Settings.get_value("storm_monsters"))) and not body.in_liquid:
		burn = 1.0
		burn_t += dt
		if burn_t > 0.6:
			burn_t = 0.0
			hp -= 2.0
			hurt = maxf(hurt, 0.2)
			if hp <= 0.0:
				manager.kill(self, false)
				return
		if randf() < dt * 12.0:
			manager.fx.fire(body.pos + Vector3((randf() - 0.5) * body.half_w * 2.0, randf() * body.height, (randf() - 0.5) * body.half_w * 2.0))
	if body.liquid_id == Blocks.LAVA:
		hp -= dt * 8.0
		hurt = maxf(hurt, 0.1)
		burn = 1.0
		if hp <= 0.0:
			manager.kill(self, false)

func _sounds(dt: float, dist: float) -> void:
	sound_t -= dt
	if sound_t <= 0.0:
		sound_t = 6.0 + randf() * 14.0
		if dist < 32.0 and manager.may_call(type):
			manager.sfx(type, body.pos + Vector3(0, head_y, 0), 0.7, {"call": true, "pitch": 1.0 + (1.0 - small)})

# ── the sounds of moving and fighting ──
## a foot comes down (MobModel calls this from its walk cycle, so the sound matches the picture)
func footfall() -> void:
	if dead <= 0.0 and manager != null and body.on_ground and hspeed > 0.3:
		_feet += 1
		manager.step_sound(self, 1.0, _feet)

## something to eat under its hooves (the model asks before it puts its head down): grass, and for a pig any soil to root in
const ROOT_IN := [Blocks.GRASS, Blocks.DIRT, Blocks.SNOW_GRASS, Blocks.SAND]
func can_graze() -> bool:
	if manager == null or manager.world == null or not body.on_ground or body.in_liquid:
		return false
	var under: int = manager.world.get_block(floori(body.pos.x), floori(body.pos.y - 0.2), floori(body.pos.z))
	var s := Seasons.current
	if s != null and type != "pig" and MobLight.open_sky(manager.world, floori(body.pos.x), floori(body.pos.y), floori(body.pos.z)) \
			and s.snow_at(body.pos.x, body.pos.y, body.pos.z) > 0.5: return false      # (a pig roots under the snow)
	return under == Blocks.GRASS or (type == "pig" and under in ROOT_IN)

## it tears off a mouthful of grass (the model calls this as its head jerks), and shakes the water off
func graze_bite() -> void:
	if dead <= 0.0 and manager != null and manager.is_near(self, GRAZE_RANGE):
		call_out("graze", 0.9 + randf() * 0.2, 0.94 + randf() * 0.12)

func chew() -> void:
	if dead <= 0.0 and manager != null and manager.is_near(self, GRAZE_RANGE * 0.7):
		call_out("chew", 0.8 + randf() * 0.4, 0.9 + randf() * 0.2)

func shake_water() -> void:
	if manager != null and manager.is_near(self, GRAZE_RANGE * 2.0):
		manager.sfx("splash", body.pos + Vector3(0, head_y * 0.6, 0), 0.3, {"pitch": 1.5})
const GRAZE_RANGE := 7.0

## how fast the water it's in takes it along, blocks a second (what holds a boss, holds in a river)
const CARRIED := 1.8                      # for the hardest flow, as with you (player.gd)
func current() -> Vector3:
	if manager == null or manager.sim == null or bool(def.get("boss", false)): return Vector3.ZERO
	var f := manager.sim.flow_at(body.pos + Vector3(0, minf(0.3, body.height * 0.4), 0))
	return Vector3(f.x, 0.0, f.z) * (0.6 if body.liquid_id == Blocks.LAVA else CARRIED)

## does its body stay on top of the water? (bones and iron go down)
func floats() -> bool: return not type in ["skeleton", "knight"]

## in the water with nothing better to do: to the nearest bank it can climb, and out. Across the current, where there is one
const SHORE_WAYS: Array[Vector3] = [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0.7, 0, 0.7), Vector3(0.7, 0, -0.7)]
func _to_the_bank(dt: float) -> void:
	_bank_t -= dt
	if _bank_t > 0.0 or chasing or panic > 0.0 or bool(def.get("boss", false)) or get("owned") == true or (type == "villager" and walking): return
	_bank_t = 0.6
	var w := body.world
	var y := floori(body.pos.y + 0.5)
	if not Blocks.is_liquid(w.get_block(floori(body.pos.x), y, floori(body.pos.z))): y -= 1
	var cur := current()
	var ways: Array[Vector3] = SHORE_WAYS
	if cur.length() > 0.2: ways = [Vector3(-cur.z, 0, cur.x).normalized()]
	for far in range(1, 16):
		for over in ways:
			for side: float in [1.0, -1.0]:
				var at: Vector3 = body.pos + over * side * far
				var x := floori(at.x)
				var z := floori(at.z)
				if not w.is_solid(x, y, z) or w.is_solid(x, y + 1, z): continue
				walking = true
				ai_t = 1.5
				target_yaw = atan2(over.x * side, over.z * side)
				return

## how far a blow moves it, a zombie's step being 1: the heavier, the less ("weight" in mobs.json, in kilos)
func gives() -> float:
	if bool(def.get("boss", false)): return 0.0
	var by := float(size) * 0.5 if type == "slime" else pow(small, 3.0)
	return clampf(sqrt(70.0 / maxf(float(def.get("weight", 70.0)) * by, 1.0)), 0.3, 1.5)

## as far as you may fall unhurt, and what it does to it then by the block (0: nothing; "fall" in mobs.json)
const SAFE_FALL := 3.5
func _hit_the_ground(far: float) -> void:
	var n := floorf(far - 3.0) * float(def.get("fall", 1.0))
	if far <= SAFE_FALL or n <= 0.0 or bool(def.get("boss", false)): return
	hp -= n
	hurt = 0.35
	if hp <= 0.0: manager.kill(self, angry > 0.0)      # (yours, if you've just had to do with it)
	else: manager.sfx(manager.voice(type, "hurt"), body.pos + Vector3(0, head_y, 0), 0.8)

## coming down from a hop, a leap or a ledge
const LAND_V := 5.0
func _landing() -> void:
	if body.in_liquid or not body.on_ground:
		_fall_top = body.pos.y if body.in_liquid else maxf(_fall_top, body.pos.y)
	elif _fall_top > -INF:
		var far := _fall_top - body.pos.y
		_fall_top = -INF
		if far > SAFE_FALL: _hit_the_ground(far)
	if body.on_ground:
		if _fall_v < -LAND_V:
			if not Audio.has_sound(type + "_land"):
				manager.step_sound(self, 1.6)
			elif manager.is_stepper(self, 2, true):   # only the nearest two slimes slap
				call_out("land", 1.0 if size >= 2 else 0.6, 1.0 if size >= 2 else 1.35)
		_fall_v = 0.0
	else:
		_fall_v = body.vel.y

## plays "<type>_<move>" if there is such a sound (assets/data/audio.json); true if it did
func call_out(move: String, vol := 1.0, pitch := 1.0) -> bool:
	var n := type + "_" + move
	if manager == null or not Audio.has_sound(n):
		return false
	manager.sfx(n, body.pos + Vector3(0, head_y * 0.6, 0), vol, {"pitch": pitch})
	return true

## a blow: always the swing, and now and then its voice
const VOICE_EVERY := 2.5
func strike_sound() -> void:
	manager.sfx("throw", body.pos + Vector3(0, head_y, 0), 0.8, {"pitch": clampf(1.6 / maxf(body.height, 0.8), 0.6, 1.4)})
	if voice_t <= 0.0 and call_out("attack"):
		voice_t = VOICE_EVERY + randf() * 2.0

# ── rendering ──
func _process(dt: float) -> void:
	var __t := Perf.start()
	_perf__process(dt)
	Perf.add("mobs anim", __t)

func _perf__process(dt: float) -> void:
	var f := 1.0
	if Game.simulating():
		f = (float(_since) + Engine.get_physics_interpolation_fraction()) / float(tick_every)
	if guided >= 0.0:
		_word += dt
		f = _word / maxf(guided, 0.01)
	position = _prev.lerp(body.pos, minf(f, 1.0))
	# far away creatures animate at a lower rate
	_anim_dt += dt
	if Game.halted():
		_anim_dt = 0.0           # behind the pause menu they hold still, like the rest of the world
		return
	_anim_skip -= 1
	if _anim_skip > 0:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var d2 := cam.global_position.distance_squared_to(position) if cam != null else 0.0
	_anim_skip = 1 if d2 < 32.0 * 32.0 else (2 if d2 < 64.0 * 64.0 else 4)
	# past the shadow distance the shadow map doesn't reach, but a caster would still be drawn into it (7e)
	var sr: float = manager.shadow_range if manager != null else 48.0
	var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sr > 0.0 and d2 < sr * sr else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if model.mesh_instance.cast_shadow != cast:
		model.mesh_instance.cast_shadow = cast
	model.animate(self, _anim_dt)
	_anim_dt = 0.0

# ── saving ──
func save() -> Dictionary:
	var d := {"type": type, "x": body.pos.x, "y": body.pos.y, "z": body.pos.z, "yaw": yaw, "hp": hp, "age": age}
	if sheared:
		d.sheared = true
		d.regrow = regrow
	if young > 0.0: d.young = young
	if bore > 0: d.bore = bore
	if type == "slime":
		d.size = size
	if angry > 0.0:
		d.angry = angry
	if barrow != "":
		d.barrow = barrow
	return d

func restore(d: Dictionary) -> void:
	if d.has("size"):
		set_size(int(d.size))
	yaw = float(d.get("yaw", yaw)); target_yaw = yaw
	model.yaw_s = yaw
	bore = int(d.get("bore", 0))
	if float(d.get("young", 0.0)) > 0.0: set_young(float(d.young))
	hp = float(d.get("hp", hp))
	age = float(d.get("age", 0.0))
	sheared = bool(d.get("sheared", false))
	regrow = float(d.get("regrow", 0.0))
	angry = float(d.get("angry", 0.0))
	barrow = String(d.get("barrow", ""))
