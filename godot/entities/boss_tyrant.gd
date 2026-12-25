extends Mob
## The Cinder Tyrant (web: 17_game.js spawnBoss / updateBoss "tyrant"): a hovering giant of basalt plates
## split by glowing magma, called up with the Ember Effigy in the Emberdeep.
##   - hovers 3.4 blocks above you, keeping 6–10 blocks away and drifting from side to side
##   - hurls fireballs (every 2.4 s), calls imps to its side (two, three when enraged, every 11 s)
##   - burns and strikes you if you get close
##   - below half health it is enraged: faster, and it rises high above you and slams down — a shockwave
##     that crushes and throws you if you're within SLAM_REACH; run as it rises and you get clear
## Bosses always act (MobManager), ignore knockback, and drop their spoils at your feet.

const FIRE_WARN := 0.6       # seconds of rumble before each fireball (less once it's enraged)
const SLAM_REACH := 4.0      # sprinting from the moment it rises gets you about 4.6 blocks away (the death tip says run)
const MAX_IMPS := 6          # summons stop while this many imps are alive
var enraged := false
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
		cast = 1.0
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
			boss_state = "slam_up"
			st = 1.4
			manager.tell("roar", body.pos, 0.7)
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
	var away := Vector2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
	if c.can_target and away.length() < SLAM_REACH and absf(c.feet.y - body.pos.y) < 3.0:
		Events.emit_event("player_damage", {"amount": float(def.get("dmg", 8)) * c.dmul, "cause": "The Cinder Tyrant crushed you.", "from": body.pos})
		var dir := away.normalized() if away.length() > 0.01 else Vector2(1, 0)
		c.player.knockback(Vector3(dir.x, 0, dir.y) * 12.0, 9.0)

func save() -> Dictionary:
	var d := super()
	d.enraged = enraged
	return d

func restore(d: Dictionary) -> void:
	super(d)
	enraged = bool(d.get("enraged", false))
