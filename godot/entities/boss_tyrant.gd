extends Mob
## The Cinder Tyrant (web: 17_game.js spawnBoss / updateBoss "tyrant"): a hovering giant of basalt plates
## split by glowing magma, called up with the Ember Effigy in the Emberdeep.
##   - hovers 3.4 blocks above you, keeping 6–10 blocks away and drifting from side to side
##   - hurls fireballs (every 2.4 s), calls imps to its side (two, three when enraged, every 11 s)
##   - burns and strikes you if you get close
##   - below half health it is enraged: faster, and it rises high above you and slams down — a shockwave
##     that crushes and throws you if you're within SLAM_REACH; run as it rises and you get clear
##   - at two thirds and at one third of its health it shuts its plates: the magma goes dark, its arms fold, shots glance
##     off and it can't throw, but it calls imps and slams. So a fast gun can't skip the fight (docs/design/TYRANT.md)
## Bosses always act (MobManager), ignore knockback, and drop their spoils at your feet.

const FIRE_WARN := 0.6       # seconds of rumble before each fireball (less once it's enraged)
const SLAM_REACH := 4.0      # sprinting from the moment it rises gets you about 4.6 blocks away (the death tip says run)
const MAX_IMPS := 6          # summons stop while this many imps are alive
const SHUT := 4.0            # seconds the plates stay shut
const SHUT_IN := 0.35        # how long they take to close, and to open
const GETS_IN := 0.15        # of a shot that lands on shut plates
const OPEN_LEAST := 4.0      # it stays open this long at least before they shut again
var enraged := false
var shuts := 0                        # how often they've shut
var shut_t := 0.0                     # seconds they'll stay shut
var closed := 0.0                     # 0 open .. 1 shut, and flare: 1 as they spring open .. 0; read by MobModel
var flare := 0.0
var _open_t := OPEN_LEAST
var _spark_t := 0.0
var _felt := 0.0
var cast := 0.0                       # 0..1 arms raised (casting), read by MobModel
var boss_state := "idle"              # idle, slam_up, slam_down
var st := 0.0
var fire_cd := 3.0
var sum_cd := 8.0
var slam_cd := 9.0

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	body.step_height = 0.0
	model.mat.set_shader_parameter("self_glow", 1.0)

## shut plates turn a shot aside, with sparks where it struck; a blade gets in between them (a sword only reaches it round
## a slam, and it mustn't pay for the Repeater)
func damage_taken(from: Vector3) -> float:
	if shut_t <= 0.0:
		return 1.0
	if manager.by_hand:
		_felt = 0.35
		return 1.0
	if _spark_t <= 0.0:
		_spark_t = 0.08
		var at := struck_at(from)
		manager.sfx("metal", at, 0.55, {"pitch": 0.7 + randf() * 0.12})
		manager.fx.sparks(at, 9)
	return GETS_IN

## where a blow from there meets it: an arrow's or a round's where it is, yours where you look, else the side it came from
func struck_at(from: Vector3) -> Vector3:
	var a: Arrow = manager._arrow
	if a != null:
		return a.pos
	if manager.bullets != null and manager.bullets.landing > 0: return manager.bullets.landing_at
	var box := body.aabb()
	var p := manager.player
	if p != null and from == p.position:
		var t := MobManager._ray_box(p.eye_position(), p.look_dir(), box.position, box.end)
		if t >= 0.0:
			return p.eye_position() + p.look_dir() * t
	var mid := body.pos + Vector3(0, 1.9, 0)
	return mid + (from - mid).normalized() * 0.8

func _shut() -> void:
	shuts += 1
	shut_t = SHUT
	sum_cd = 0.0
	slam_cd = maxf(slam_cd, SHUT + 3.0)
	_rise()
	manager.tell("metal", body.pos + Vector3(0, 2, 0), 1.0, {"pitch": 0.45})

func _open() -> void:
	shut_t = 0.0
	_open_t = 0.0
	flare = 1.0
	fire_cd = maxf(fire_cd, 1.0)
	manager.tell("fireball", body.pos + Vector3(0, 2, 0), 0.8, {"pitch": 0.6})
	for i in 20:
		var a := randf() * TAU
		var out := Vector3(cos(a), randf_range(-0.3, 0.8), sin(a))
		manager.fx.add(body.pos + Vector3(0, 1.9, 0) + out * 0.8, out * randf_range(2.0, 4.0), Color(1.0, 0.55, 0.15), 0.5 + randf() * 0.3, 0.12, 3.0)

## up over you, and then down
func _rise() -> void:
	boss_state = "slam_up"
	st = 1.4
	manager.tell("roar", body.pos, 0.7)

func drop_at() -> Vector3:
	return manager.player.position if manager != null and manager.player != null else body.pos

func tick(dt: float, c: Ctx) -> void:
	_prev = body.pos
	age += dt
	state_t += dt
	hurt = maxf(0.0, hurt - dt)
	kb = Vector2.ZERO
	walking = false
	if dead > 0.0:
		set_state(State.DEAD)
		dead += dt
		body.pos.y -= dt * 2.0
		return
	attack_cd -= dt
	cast = maxf(0.0, cast - dt * 2.0)
	light_t -= dt
	if light_t <= 0.0:
		light_t = 0.4
		refresh_light(c.world, c.daylight)
	if not enraged and hp < max_hp * 0.5:
		enraged = true
		Events.emit_event("toast", {"text": "%s is enraged!" % String(def.get("name", "The Cinder Tyrant"))})
		manager.tell("roar", body.pos, 1.0)
	_spark_t -= dt
	flare = maxf(0.0, flare - dt / 0.8)
	if shut_t > 0.0:
		_felt -= dt
		if _felt <= 0.0:
			hurt = 0.0                # (no red flash: it hardly felt that)
		shut_t -= dt
		if shut_t <= 0.0:
			_open()
	else:
		_open_t += dt
		if shuts < 2 and hp <= max_hp * (2 - shuts) / 3.0 and _open_t >= OPEN_LEAST and boss_state == "idle" and c.can_target:
			_shut()
	closed = move_toward(closed, 1.0 if shut_t > 0.0 else 0.0, dt / SHUT_IN)
	var rage := 1.6 if enraged else 1.0
	var tx := c.feet.x
	var tz := c.feet.z
	var ty := c.eye.y
	var dist := Vector2(tx - body.pos.x, tz - body.pos.z).length()
	var gx := body.pos.x
	var gz := body.pos.z
	var gy := c.feet.y + 3.4
	if boss_state == "slam_up":
		gy = c.feet.y + 8.0
		gx = tx
		gz = tz
		st -= dt
		if st <= 0.0:
			boss_state = "slam_down"
	if boss_state == "slam_down":
		body.vel.y = -22.0
		body.vel.x *= 0.9
		body.vel.z *= 0.9
		body.step(dt, 0.0)
		if body.on_ground or body.pos.y < c.feet.y - 2.0:
			_land(c)
		return
	if boss_state != "slam_up":
		var want := 1.0 if dist > 10.0 else (-1.0 if dist < 6.0 else 0.0)
		var a := atan2(tx - body.pos.x, tz - body.pos.z)
		var side := sin(age * 0.4) * 0.7
		gx = body.pos.x + sin(a) * want * 3.0 + cos(a) * side
		gz = body.pos.z + cos(a) * want * 3.0 - sin(a) * side
	var sp := speed * rage
	var k := minf(1.0, dt * 3.0)
	body.vel.x += (clampf((gx - body.pos.x) * 1.5, -sp, sp) - body.vel.x) * k
	body.vel.z += (clampf((gz - body.pos.z) * 1.5, -sp, sp) - body.vel.z) * k
	body.vel.y += (clampf((gy - body.pos.y) * 2.0, -5.0, 5.0) - body.vel.y) * k
	var before := body.pos
	body.step(dt, 0.0)
	hspeed = Vector2(body.pos.x - before.x, body.pos.z - before.z).length() / maxf(dt, 0.0001)
	yaw = atan2(tx - body.pos.x, tz - body.pos.z)
	target_yaw = yaw
	looking = true
	look_at = c.eye
	if not c.can_target:
		return
	if shut_t > 0.0:
		fire_cd = maxf(fire_cd, FIRE_WARN + 0.1)      # its arms are folded
	if fire_cd > FIRE_WARN and fire_cd - dt * rage <= FIRE_WARN:
		manager.tell("fireball", body.pos + Vector3(0, 2.3, 0), 0.7, {"pitch": 0.45})   # a low rumble, then the fireball
	fire_cd -= dt * rage
	if fire_cd <= 0.0:
		fire_cd = 2.4
		cast = 1.0
		Bolt.shoot(manager, "fire", body.pos + Vector3(0, 2.3, 0), Vector3(tx, ty - 0.4, tz), 12.0, 4.5)
	sum_cd -= dt
	if sum_cd <= 0.0:
		sum_cd = 11.0
		cast = 1.0 if shut_t <= 0.0 else 0.0
		manager.tell("imp", body.pos + Vector3(0, 2, 0), 1.0)
		var live := 0
		for m in manager.mobs:
			if m.type == "imp" and m.alive():
				live += 1
		for i in mini(3 if enraged else 2, MAX_IMPS - live):
			var at := body.pos + Vector3((randf() - 0.5) * 4.0, 1.0, (randf() - 0.5) * 4.0)
			var imp := manager.spawn("imp", at)
			if imp != null:
				imp.angry = 30.0
	if enraged and boss_state == "idle":
		slam_cd -= dt
		if slam_cd <= 0.0:
			slam_cd = 7.0 + randf() * 3.0
			_rise()
	if dist < 2.2 and absf(c.feet.y - body.pos.y - 1.0) < 2.5 and attack_cd <= 0.0:
		attack_cd = 1.2
		attack_anim = 1.0
		strike_sound()
		manager.sfx("boom", body.pos + Vector3(0, 1.5, 0), 0.4, {"pitch": 1.3})
		Events.emit_event("player_damage", {"amount": float(def.get("dmg", 8)) * 0.6 * c.dmul, "cause": "The Cinder Tyrant got you.", "from": body.pos, "fire": 3.0, "mob": self})

## the slam lands: a ring of fire and a shockwave
func _land(c: Ctx) -> void:
	boss_state = "idle"
	attack_cd = 1.2          # a slam is one hit: his own blow used to land in the same instant (Mike measured 14 to 17 of 20 health)
	manager.sfx("boom", body.pos, 1.0)
	for i in 24:
		var a := float(i) / 24.0 * TAU
		manager.fx.add(body.pos + Vector3(cos(a) * 2.0, 0.3, sin(a) * 2.0), Vector3(cos(a) * 4.4, 1.0, sin(a) * 4.4),   # the ring dies out just past SLAM_REACH
			Color(1.0, 0.5, 0.15), 0.6, 0.2, 2.0)
	manager.each(_crush.bind(c))

func _crush(c: Ctx) -> void:
	var away := Vector2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
	if c.can_target and away.length() < SLAM_REACH and absf(c.feet.y - body.pos.y) < 3.0:
		Events.emit_event("player_damage", {"amount": float(def.get("dmg", 8)) * c.dmul, "cause": "The Cinder Tyrant crushed you.", "from": body.pos})
		var dir := away.normalized() if away.length() > 0.01 else Vector2(1, 0)
		c.player.knockback(Vector3(dir.x, 0, dir.y) * 12.0, 9.0)

func save() -> Dictionary:
	var d := super()
	d.enraged = enraged
	d.shuts = shuts
	return d

func restore(d: Dictionary) -> void:
	super(d)
	enraged = bool(d.get("enraged", false))
	# saved with the plates shut it opens with them open; one from before they could shut keeps those still ahead of it
	shuts = clampi(int(d.get("shuts", 2 - ceili(hp / maxf(1.0, max_hp) * 3.0) + 1)), 0, 2)
	shut_t = 0.0
	closed = 0.0
