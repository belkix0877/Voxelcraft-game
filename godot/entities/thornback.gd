extends Mob
## The Thornback (mid game, docs/design/NEXT-UPDATE.md, act 2): a huge boar armoured in bark plates and bramble,
## called up on open ground with a Bramble Horn (Progression.use_horn). One arena, gentler than the Knight's room,
## every move with a tell you can read:
##   - gore (close in): it drops its head for 0.7 s, then tosses its tusks across a short arc in front. Step back out
##     of reach. After two gores it backs off to make room, then paws for a charge.
##   - gore charge (6-22 blocks, when it can see you): it paws the ground twice (the tell, 1 s), then charges in a
##     straight line. Hit, you're thrown. Dodge sideways and it overshoots: it skids to a stop, winded, flank open
##     for 2 s (blows land harder). A charge into a tree or rock winds it at once.
##   - ram (you stand on something tall near it, out of its reach, for a few seconds): it paws, rams the base of
##     whatever you stand on and breaks it out from under you (soft blocks only; never bedrock or seals).
##   - bramble ring (3-7 blocks): it rears up (0.8 s), then stamps; thorns burst from the ground in a ring RING_R
##     around where it stood and stay for 10 s (thorn spikes and a dark trampled band on the ground). Stand inside the
##     ring or outside it, never on it.
##   - rest (you float in deep water, or stand up high, where it can't get at you for REST_AFTER): it stops wading in and
##     bumping about, goes back to dry ground and gets its breath, healing a little, until you face it again. So hiding
##     and shooting doesn't pay.
##   - shed, once at half health: it rears, and its bark plates fall away. From then on it's faster and its tells
##     shorter, but every blow staggers it for a moment (it can't be staggered again straight away).
## Like the other bosses it always acts (MobManager), ignores knockback and drops its spoils at your feet.

const GORE_RANGE := 3.4           # it strikes from here; it starts the gore inside GORE_START and stops at STOP_AT
const GORE_START := 3.1
const STOP_AT := 2.8              # far enough that its head (the tell) stays in view
const GORE_ARC := 0.7             # radians either side of its facing
const GORE_T := 0.7               # the tell: head down (Mike's QA: stepping back works at a 0.3 s reaction)
const GORE_TRACK := 1.2           # how fast it turns to follow you with its head down
const BACK_OFF := 9.0             # after two gores it backs off this far (or BACK_OFF_T), then paws for a charge
const BACK_OFF_T := 2.5
const BACK_OFF_SPEED := 9.0       # faster than you can run after it, or it never gets room to charge
const PERCH_T := 2.5              # you above it and out of reach this long: it rams what you stand on
const RAM_BREAK := 4              # at most this many blocks from under you
const RAM_HARD := 3.0             # it breaks blocks up to this hardness
const PAW_T := 1.0                # the tell: two paws at the ground (0.65 once shed)
const CHARGE_SPEED := 11.0        # 13 once shed
const CHARGE_MAX := 1.8
const CHARGE_MIN := 6.0           # closer than this a charge is too fast to read
const SKID_T := 0.55
const WINDED_T := 2.0
const STAMP_T := 0.8              # the tell: reared up
const RING_R := 4.5
const RING_BAND := 0.85           # half the width of the thorny band
const RING_LIFE := 10.0
const RING_DMG := 2.5             # each RING_TICK on the band
const RING_TICK := 0.5
const STAGGER_T := 0.4
const STAGGER_CD := 1.2
const SHED_SPEED := 1.3
const STUCK_T := 0.4
const REST_AFTER := 6.0          # seconds without a way to reach you
const REST_HEAL := 0.02          # of its full health a second
const REST_FAR := 12.0           # it goes this far from you

var mode := "walk"                # walk, gore_down, gore, back_off, paw, charge, skid, winded, stamp_up, stamp, shed,
                                  # stagger, ram_paw, ram, rest
var mode_t := 0.0
var charge_dir := Vector2.ZERO
var charge_cd := 3.0
var gore_cd := 0.0
var stamp_cd := 5.0
var shed := false
var gores := 0                    # gores since the last charge
var perch := 0.0                  # seconds you've stood above it out of reach
var away := 0.0                   # seconds you've been where it can't get at you
var _back_t := 0.0                # and, while it rests, seconds since you came back
var _rest_told := -99.0
var _ram_at := Vector3i.ZERO      # the column it rams (under your feet when it started)
var ring_node: Node3D = null      # the thorns you see (ThornRing)
var _hit_player := false
var _stagger_cd := 0.0
var _stagger_req := false
var _stuck_t := 0.0
## the bramble ring on the ground: {x, y, z, t (seconds left), tick}; empty when there is none
var ring := {}
## read by MobModel: 0..1 head lowered (gore, charge), 0..1 reared up (stamp, shed), 0..1 pawing
var lower := 0.0
var raise := 0.0
var paw := 0.0

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	body.step_height = 0.6

func drop_at() -> Vector3:
	return manager.player.position if manager != null and manager.player != null else body.pos

func death_cause() -> String:
	return "The Thornback gored you."

## winded, its flank is open; shed of its plates, every blow staggers it (once in a while)
func damage_taken(_from: Vector3) -> float:
	if mode == "winded":
		return 1.6
	if shed and mode != "charge" and mode != "skid" and mode != "shed":
		_stagger_req = true
	return 1.0 if shed else 0.85

func _mode(m: String) -> void:
	mode = m
	mode_t = 0.0

func _paw_t() -> float:
	return PAW_T * (0.65 if shed else 1.0)

func tick(dt: float, c: Ctx) -> void:
	_prev = body.pos
	age += dt
	state_t += dt
	mode_t += dt
	hurt = maxf(0.0, hurt - dt)
	kb = Vector2.ZERO
	walking = false
	attack_anim = maxf(0.0, attack_anim - dt * 2.5)
	lower = move_toward(lower, 1.0 if mode in ["gore_down", "charge", "paw"] else 0.0, dt * 5.0)
	raise = move_toward(raise, 1.0 if mode in ["stamp_up", "shed"] else 0.0, dt * (2.5 if mode in ["stamp_up", "shed"] else 7.0))
	paw = move_toward(paw, 1.0 if mode == "paw" else 0.0, dt * 6.0)
	if dead > 0.0:
		set_state(State.DEAD)
		dead += dt
		ring = {}
		_drop_ring_node()
		return
	light_t -= dt
	if light_t <= 0.0:
		light_t = 0.4
		refresh_light(c.world, c.daylight)
	charge_cd -= dt
	gore_cd -= dt
	stamp_cd -= dt
	_stagger_cd -= dt
	_tick_ring(dt, c)
	var to := Vector2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
	var dist := to.length()
	var face := atan2(to.x, to.y)
	var level := absf(c.feet.y - body.pos.y) < 2.5
	looking = c.can_target
	look_at = c.eye
	# you on a pillar or ledge above it, close by and out of its reach: after a while it rams what you stand on
	if c.can_target and c.feet.y - body.pos.y > 1.5 and c.feet.y - body.pos.y < 7.0 and dist < 5.0:
		perch += dt
	else:
		perch = maxf(0.0, perch - dt * 2.0)
	var hidden := c.can_target and dist < 40.0 and (c.feet.y - body.pos.y > 3.0 or _deep(c.world, c.feet))
	if not hidden:
		away = maxf(0.0, away - dt * 3.0)
	elif hspeed < 1.0 or _deep(c.world, c.feet):       # (still on its way up a hill to you: that's not out of reach)
		away += dt
	if _stagger_req:
		_stagger_req = false
		if _stagger_cd <= 0.0 and mode != "rest" and mode != "winded" and mode != "back_off":
			_stagger_cd = STAGGER_CD
			# an interrupted move still counts: without this its cooldown was never set, so staggering it made it attack more
			if mode == "gore":
				gores += 1
			if mode in ["gore_down", "gore"]:
				gore_cd = 1.6
			elif mode in ["stamp_up", "stamp"]:
				stamp_cd = 7.0
			_mode("stagger")
			manager.sfx("pig", body.pos + Vector3(0, 1.4, 0), 0.9, {"pitch": 0.45})
	var sp := speed * (SHED_SPEED if shed else 1.0)
	var move := Vector2.ZERO
	match mode:
		"walk":
			set_state(State.CHASE if c.can_target else State.IDLE)
			if not c.can_target:
				pass
			elif not shed and hp < max_hp * 0.5:
				_mode("shed")
				manager.sfx("roar", body.pos, 0.9)
			elif perch >= PERCH_T:
				perch = 0.0
				_ram_at = Vector3i(floori(c.feet.x), floori(c.feet.y), floori(c.feet.z))
				_mode("ram_paw")
				manager.tell("roar", body.pos, 0.7)
			elif away >= REST_AFTER:
				_back_t = 0.0
				_mode("rest")
				if age - _rest_told > 20.0:
					_rest_told = age
					Events.emit_event("toast", {"text": "The Thornback can't reach you, and goes to get its breath back", "kind": "warn"})
			elif gores >= 2 and charge_cd <= 1.0:
				gores = 0
				_mode("back_off")
			elif dist < GORE_START and gore_cd <= 0.0 and level:
				_mode("gore_down")
				manager.tell("pig", body.pos + Vector3(0, 1.4, 0), 0.8, {"pitch": 0.5})
			elif not hidden and dist > CHARGE_MIN and dist < 22.0 and charge_cd <= 0.0 and absf(c.feet.y - body.pos.y) < 1.5 and clear_line(c):
				_mode("paw")
			elif dist > GORE_START and dist < 7.0 and stamp_cd <= 0.0 and level:
				_mode("stamp_up")
				manager.tell("roar", body.pos, 0.55)
			elif hidden and _water_ahead(c.world, to):
				pass                       # it waits on the bank
			elif dist > STOP_AT:
				move = _walk_dir(c, to, dt) * sp
				walking = true
			_turn(face, dt, 5.0)
		"rest":
			# to dry ground, some way off, then it stands and breathes, watching you
			var off := dist < REST_FAR or c.world.get_block(floori(body.pos.x), floori(body.pos.y), floori(body.pos.z)) == Blocks.WATER
			if off and mode_t < 6.0 and dist > 0.01:
				_turn(face + PI, dt, 5.0)
				move = _walk_dir(c, -to, dt) * sp
				walking = true
			else:
				set_state(State.IDLE)
				_turn(face, dt, 4.0)
			hp = minf(max_hp, hp + max_hp * REST_HEAL * dt)
			_back_t = 0.0 if hidden else _back_t + dt
			if _back_t > 0.3 or not c.can_target:
				away = 0.0
				_mode("walk")
		"gore_down":
			_turn(face, dt, GORE_TRACK)    # it tracks you slowly with its head down
			if mode_t >= GORE_T * (0.75 if shed else 1.0):
				_mode("gore")
				attack_anim = 1.0
				_gore(c, to, dist)
		"gore":
			if mode_t >= 0.4:
				gore_cd = 1.6
				gores += 1
				_mode("walk")
		"back_off":
			# it backs away from you, still facing you, to make room for a charge
			_turn(face, dt, 6.0)
			move = -to.normalized() * BACK_OFF_SPEED if dist > 0.01 else Vector2.ZERO
			walking = true
			if dist >= BACK_OFF or mode_t >= BACK_OFF_T or (mode_t > 0.3 and body.hit_wall):
				charge_cd = 0.0
				_mode("walk")
		"paw":
			_turn(face, dt, 8.0)
			# two scrapes at the ground (sound and dust at each) are the tell
			var p := _paw_t()
			for k in [0.15, 0.55]:
				if mode_t - dt < p * k and mode_t >= p * k:
					manager.tell("dig", body.pos + Vector3(0, 0.2, 0), 0.9, {"mat": "grass"})
					manager.fx.poof(body.pos + Vector3(sin(yaw) * 0.9, 0.1, cos(yaw) * 0.9), Vector3(0.4, 0.1, 0.4), Color(0.45, 0.36, 0.26), 0.6, 8)
			if mode_t >= p:
				charge_dir = Vector2(sin(yaw), cos(yaw))
				_hit_player = false
				gores = 0
				_mode("charge")
				manager.tell("roar", body.pos, 0.7)
		"ram_paw":
			var rto := Vector2(_ram_at.x + 0.5 - body.pos.x, _ram_at.z + 0.5 - body.pos.z)
			_turn(atan2(rto.x, rto.y), dt, 8.0)
			if mode_t - dt < 0.3 and mode_t >= 0.3:
				manager.tell("dig", body.pos + Vector3(0, 0.2, 0), 0.9, {"mat": "grass"})
			if mode_t >= 0.7:
				_mode("ram")
		"ram":
			var rto2 := Vector2(_ram_at.x + 0.5 - body.pos.x, _ram_at.z + 0.5 - body.pos.z)
			move = rto2.normalized() * CHARGE_SPEED * 0.8 if rto2.length() > 0.01 else Vector2.ZERO
			walking = true
			if rto2.length() < body.half_w + 1.0 or (mode_t > 0.15 and body.hit_wall):
				_ram(c)
				_mode("winded")
			elif mode_t >= 2.0:
				_mode("walk")
		"charge":
			move = charge_dir * CHARGE_SPEED * (13.0 / 11.0 if shed else 1.0)
			walking = true
			if not _hit_player and c.can_target and dist < 1.6 and absf(c.feet.y - body.pos.y) < 2.0:
				_hit_player = true
				Events.emit_event("player_damage", {"amount": float(def.get("dmg", 6)) * 1.1 * c.dmul, "cause": "The Thornback ran you down.", "from": body.pos, "mob": self})
				c.player.knockback(Vector3(charge_dir.x, 0, charge_dir.y) * 12.0, 7.0)
				charge_cd = 6.0
				_mode("walk")
			elif mode_t > 0.1 and body.hit_wall:
				_wind_at_wall()
			elif mode_t > 0.25 and (to.dot(charge_dir) < 0.0 and dist > 2.0 or mode_t >= CHARGE_MAX):
				# you stepped aside (it's past you) or it ran out of breath: it digs in and skids
				_mode("skid")
				manager.sfx("dig", body.pos, 1.0, {"mat": "grass"})
		"skid":
			var k := 1.0 - mode_t / SKID_T
			move = charge_dir * CHARGE_SPEED * 0.6 * maxf(0.0, k)
			if int(mode_t * 20.0) % 2 == 0:
				manager.fx.poof(body.pos + Vector3(0, 0.1, 0), Vector3(0.6, 0.1, 0.6), Color(0.45, 0.36, 0.26), 0.5, 3)
			if body.hit_wall and mode_t > 0.05:
				_wind_at_wall()
			elif mode_t >= SKID_T:
				_winded()
		"winded":
			set_state(State.IDLE)
			if mode_t >= WINDED_T:
				charge_cd = 4.5 if shed else 5.5
				_mode("walk")
		"stamp_up":
			_turn(face, dt, 4.0)
			if mode_t >= STAMP_T * (0.75 if shed else 1.0):
				_mode("stamp")
				_stamp(c)
		"stamp":
			if mode_t >= 0.5:
				stamp_cd = 7.0
				_mode("walk")
		"shed":
			set_state(State.IDLE)
			if mode_t >= 1.0:
				_shed()
				_mode("walk")
		"stagger":
			set_state(State.IDLE)
			if mode_t >= STAGGER_T:
				_mode("walk")
	# move: the brain's speed, eased; no knockback for a boar this size
	var k_ease := minf(1.0, dt * (10.0 if mode == "charge" else 7.0))
	body.vel.x += (move.x - body.vel.x) * k_ease
	body.vel.z += (move.y - body.vel.z) * k_ease
	if body.in_liquid:
		# it swims: up to the surface, and out over the bank (like any other creature; body.step takes gravity off again)
		body.vel.y = minf(body.vel.y + (GRAVITY + 18.0) * dt, 2.2 + GRAVITY * dt)
		if body.hit_wall and walking:
			body.vel.y = maxf(body.vel.y, 5.5)
	var before := body.pos
	body.step(dt)
	hspeed = Vector2(body.pos.x - before.x, body.pos.z - before.z).length() / maxf(dt, 0.0001)
	vel_y = body.vel.y
	on_ground = body.on_ground

## a clear line from its eyes to yours (no charging at a tree you hide behind)
func clear_line(c: Ctx) -> bool:
	return Mob._line_of_sight(c.world, body.pos + Vector3(0, 1.5, 0), c.eye)

## is this deep water (over your head, or you float in it)?
static func _deep(w: VoxelWorld, feet: Vector3) -> bool:
	var x := floori(feet.x)
	var y := floori(feet.y + 0.1)
	var z := floori(feet.z)
	return w.get_block(x, y, z) == Blocks.WATER and (w.get_block(x, y - 1, z) == Blocks.WATER or w.get_block(x, y + 1, z) == Blocks.WATER)

## water just in front of it, at its feet or a step below?
func _water_ahead(w: VoxelWorld, to: Vector2) -> bool:
	var d := to.normalized() * (body.half_w + 0.7)
	for dy in [0, -1]:
		if w.get_block(floori(body.pos.x + d.x), floori(body.pos.y + 0.1) + dy, floori(body.pos.z + d.y)) == Blocks.WATER:
			return true
	return false

## straight at you; after pushing at something solid for a moment it hops (step) or slides along it
func _walk_dir(_c: Ctx, to: Vector2, dt: float) -> Vector2:
	var fwd := to.normalized()
	if body.hit_wall and hspeed < speed * 0.35:
		_stuck_t += dt
		if body.on_ground and _stuck_t > STUCK_T:
			body.vel.y = JUMP_V   # a heavy hop over a one-block step (7.0 only reached 0.87 of a block; found by Mike)
			_stuck_t = 0.0
	else:
		_stuck_t = maxf(0.0, _stuck_t - dt)
	return fwd

func _turn(want: float, dt: float, rate: float) -> void:
	yaw = lerp_angle(yaw, want, minf(1.0, dt * rate))
	target_yaw = yaw

## the tusks toss across a short arc in front
func _gore(c: Ctx, to: Vector2, dist: float) -> void:
	manager.sfx("pig_hurt", body.pos + Vector3(0, 1.2, 0), 0.9)
	for i in 6:
		var a := yaw + (float(i) / 5.0 - 0.5) * GORE_ARC * 2.0
		manager.fx.add(body.pos + Vector3(sin(a) * 2.0, 0.9, cos(a) * 2.0), Vector3(sin(a) * 1.5, 3.0, cos(a) * 1.5),
			Color(0.9, 0.85, 0.7), 0.35, 0.1, 9.0)
	if not c.can_target or dist > GORE_RANGE or absf(c.feet.y - body.pos.y) > 2.5:
		return
	if dist > 0.6 and absf(angle_difference(atan2(to.x, to.y), yaw)) > GORE_ARC:
		return
	Events.emit_event("player_damage", {"amount": float(def.get("dmg", 6)) * c.dmul, "cause": death_cause(), "from": body.pos, "mob": self})
	var push := to.normalized() if dist > 0.01 else Vector2(sin(yaw), cos(yaw))
	c.player.knockback(Vector3(push.x, 0, push.y) * 7.0, 8.0)
	away = 0.0

## a charge into a tree or rock: it reels, winded
func _wind_at_wall() -> void:
	manager.sfx("boom", body.pos, 0.7)
	manager.fx.poof(body.pos + Vector3(charge_dir.x * 1.0, 1.0, charge_dir.y * 1.0), Vector3(0.6, 0.8, 0.6), Color(0.42, 0.33, 0.22), 0.8, 16)
	body.vel.x = -charge_dir.x * 3.0
	body.vel.z = -charge_dir.y * 3.0
	_winded()

func _winded() -> void:
	_mode("winded")
	manager.sfx("pig", body.pos + Vector3(0, 1.2, 0), 0.8, {"pitch": 0.4})

## the ram lands: the soft blocks under where you stood (from its feet up to yours) break out
func _ram(c: Ctx) -> void:
	manager.sfx("boom", body.pos, 0.9)
	var broken := 0
	var y0 := floori(body.pos.y)
	for y in range(y0, _ram_at.y):
		if broken >= RAM_BREAK:
			break
		var b := c.world.get_block(_ram_at.x, y, _ram_at.z)
		if b == Blocks.AIR:
			continue
		var h := Blocks.hardness[b]
		if h < 0.0 or h > RAM_HARD:
			continue
		if c.world.set_block(_ram_at.x, y, _ram_at.z, Blocks.AIR):
			broken += 1
			away = 0.0             # that's one way to reach you
			manager.fx.poof(Vector3(_ram_at.x + 0.5, y + 0.5, _ram_at.z + 0.5), Vector3(0.5, 0.5, 0.5), Color(0.5, 0.42, 0.32), 0.7, 10)

## the stamp: thorns burst from the ground in a ring around where it stood
func _stamp(c: Ctx) -> void:
	manager.sfx("boom", body.pos, 0.8)
	ring = {"x": body.pos.x, "y": body.pos.y, "z": body.pos.z, "t": RING_LIFE, "tick": 0.0, "fx": 0.0}
	_drop_ring_node()
	ring_node = ThornRing.new()
	ring_node.build(c.world, Vector3(body.pos.x, body.pos.y, body.pos.z), RING_R, RING_BAND, RING_LIFE)
	manager.add_child(ring_node)
	for i in 36:
		var a := float(i) / 36.0 * TAU
		manager.fx.add(Vector3(ring.x + cos(a) * RING_R, ring.y + 0.1, ring.z + sin(a) * RING_R), Vector3(cos(a) * 0.6, 4.0, sin(a) * 0.6),
			Color(0.36, 0.5, 0.22), 0.7, 0.14, 9.0)
	if c.can_target:
		_ring_hurts(c)

## true when you stand on the thorny band (not inside it, not outside it)
func on_ring(feet: Vector3) -> bool:
	if ring.is_empty():
		return false
	var d := Vector2(feet.x - float(ring.x), feet.z - float(ring.z)).length()
	return absf(d - RING_R) <= RING_BAND and absf(feet.y - float(ring.y)) < 2.5

func _ring_hurts(c: Ctx) -> void:
	if on_ring(c.feet):
		Events.emit_event("player_damage", {"amount": RING_DMG * c.dmul, "cause": "The Thornback's brambles tore you apart.", "from": Vector3(float(ring.x), float(ring.y), float(ring.z))})

func _tick_ring(dt: float, c: Ctx) -> void:
	if ring.is_empty():
		return
	ring.t = float(ring.t) - dt
	if ring_node != null and is_instance_valid(ring_node):
		ring_node.age(dt)
		ring_node.light(model.sky_s, model.blk_s)
	if float(ring.t) <= 0.0:
		ring = {}
		_drop_ring_node()
		return
	ring.tick = float(ring.tick) + dt
	if float(ring.tick) >= RING_TICK:
		ring.tick = 0.0
		if c.can_target:
			_ring_hurts(c)
	# the thorns: a ring of dark green and red-brown spikes, thinning as it withers
	ring.fx = float(ring.fx) + dt
	if float(ring.fx) >= 0.08:
		ring.fx = 0.0
		var n := 3 if float(ring.t) > 2.0 else 1
		for i in n:
			var a := randf() * TAU
			var r := RING_R + (randf() - 0.5) * RING_BAND * 1.6
			var col := Color(0.3, 0.46, 0.2) if randf() < 0.7 else Color(0.55, 0.24, 0.18)
			manager.fx.add(Vector3(float(ring.x) + cos(a) * r, float(ring.y) + 0.05, float(ring.z) + sin(a) * r), Vector3(0, 1.6 + randf(), 0),
				col, 0.45, 0.1, 2.0)

func _drop_ring_node() -> void:
	if ring_node != null and is_instance_valid(ring_node):
		ring_node.queue_free()
	ring_node = null

func _exit_tree() -> void:
	_drop_ring_node()

## at half health the bark plates fall away (MobModel hides them like shorn wool)
func _shed() -> void:
	shed = true
	sheared = true
	manager.sfx("boom", body.pos, 0.9)
	manager.fx.poof(body.pos + Vector3(0, 1.8, 0), Vector3(0.9, 0.5, 1.3), Color(0.4, 0.3, 0.2), 0.8, 30)
	manager.fx.poof(body.pos + Vector3(0, 1.8, 0), Vector3(0.9, 0.5, 1.3), Color(0.32, 0.44, 0.2), 0.7, 12)
	Events.emit_event("toast", {"text": "The Thornback sheds its bark: faster now, but every blow staggers it", "kind": "warn"})

func save() -> Dictionary:
	var d := super()
	d.shed = shed
	return d

func restore(d: Dictionary) -> void:
	super(d)
	shed = bool(d.get("shed", false))
	sheared = shed
