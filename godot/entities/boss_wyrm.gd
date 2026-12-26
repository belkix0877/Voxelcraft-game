extends Mob
## The Void Wyrm (web: 17_game.js updateBoss "wyrm", 13_render.js poseWyrm): a great serpent of the
## Skyreach. A head and thirteen body segments (the last one a finned tail) that follow the head's path.
##   - circles the home island (34 blocks out, high above it), weaving up and down
##   - spits void orbs that curve toward you (every 3.6 s) while you're within 70 blocks of the island
##   - dives at you (every 9–13 s), then climbs back to its circle; a hit throws you. From SET_AT blocks away it holds the
##     line it has: run aside as it comes and it goes past (once it's enraged, sprint). Standing still or running straight
##     away from it, you're bitten.
##   - below half health it is enraged: faster circles, spits and dives
## Its body segments can be struck as well as its head. It flies through anything; it dies over the void,
## so its spoils land at your feet.

const N_SEGS := 13
const GAP := 1.3
const SEG_SIZE := 1.3
const TAIL_SIZE := 0.8
const RADIUS := 34.0
const SET_AT := 12.0                   # it used to follow you right up to the bite: no step or sprint got you out of its reach (24 bites in 22 dives, played)

var enraged := false
var boss_state := "circle"            # circle, dive, climb
var st := 0.0
var ang := 0.0
var v := Vector3.ZERO
var pitch := 0.0
var spit := 0.0
var spit_cd := 4.0
var dive_cd := 8.0
var aim := Vector3.INF                # where this dive comes down, once it's near enough to be set
var trail := PackedVector3Array()     # head centres, newest first
var segs := PackedVector3Array()      # body segment centres, head to tail
var seg_models: Array[MobModel] = []
var _jaw := -1
var _t := 0.0
var _stood := Vector3.INF             # where you last had ground under you

func model_name() -> String:
	return "wyrm_head"

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	body.step_height = 0.0
	head_y = 0.8
	model.mat.set_shader_parameter("self_glow", 0.8)
	for i in model.parts.size():
		if String(model.parts[i].tag) == "jaw":
			_jaw = i
	for i in N_SEGS:
		var sm := MobModel.new("wyrm_tail" if i == N_SEGS - 1 else "wyrm_seg", 0.65)
		sm.top_level = true
		sm.mat.set_shader_parameter("self_glow", 0.8)
		add_child(sm)
		seg_models.append(sm)

func place(p: Vector3) -> void:
	super(p)
	ang = atan2(p.z, p.x)
	# lay the body out behind the head along its circle, so it never starts as a heap
	trail = PackedVector3Array()
	segs = PackedVector3Array()
	var head := p + Vector3(0, 0.8, 0)
	for k in int(N_SEGS * GAP / 0.3) + 4:
		var a := ang - float(k) * 0.3 / RADIUS
		trail.append(Vector3(cos(a) * RADIUS, head.y, sin(a) * RADIUS) if Vector2(p.x, p.z).length() > RADIUS * 0.5 else head - Vector3(0, 0, k * 0.3))
	_follow()

## at your feet; if you're over the void as it dies, where you last stood (it is only ever fought once a world)
func drop_at() -> Vector3:
	if manager == null or manager.player == null:
		return body.pos
	var p := manager.player.position
	if _stood == Vector3.INF:
		return p
	for dy in 8:
		if Blocks.solid[manager.world.get_block(floori(p.x), floori(p.y) - dy, floori(p.z))] == 1:
			return p
	return _stood

## the head and every body segment can be struck
func hit_boxes() -> Array:
	var out := [body.aabb()]
	for i in segs.size():
		var s := TAIL_SIZE if i == segs.size() - 1 else SEG_SIZE
		out.append(AABB(segs[i] - Vector3(s, s, s) * 0.5, Vector3(s, s, s)))
	return out

func tick(dt: float, c: Ctx) -> void:
	_prev = body.pos
	age += dt
	hurt = maxf(0.0, hurt - dt)
	kb = Vector2.ZERO
	if dead > 0.0:
		set_state(State.DEAD)
		dead += dt
		body.pos.y -= dt * 2.0
		return
	if c.player != null and c.player.on_ground:
		_stood = c.feet
	attack_cd -= dt
	light_t -= dt
	if light_t <= 0.0:
		light_t = 0.4
		refresh_light(c.world, c.daylight)
	if not enraged and hp < max_hp * 0.5:
		enraged = true
		Events.emit_event("toast", {"text": "%s is enraged!" % String(def.get("name", "The Void Wyrm"))})
		manager.tell("roar", body.pos, 1.0)
	var rage := 1.6 if enraged else 1.0
	var target := Vector3(c.feet.x, c.eye.y, c.feet.z)
	var head := body.pos + Vector3(0, 0.8, 0)
	var goal: Vector3
	var sp := 12.0
	if boss_state == "dive":
		if aim == Vector3.INF and target.distance_to(head) < SET_AT:
			aim = target
		goal = target if aim == Vector3.INF else aim
		sp = 19.0 * (1.15 if enraged else 1.0)
		st -= dt
		if st <= 0.0 or goal.distance_to(head) < 2.0:
			boss_state = "climb"
			st = 2.5
	else:
		ang += dt * 0.42 * (1.3 if enraged else 1.0)
		goal = Vector3(cos(ang) * RADIUS, (52.0 + sin(ang * 2.0) * 4.0) * Dims.VS, sin(ang) * RADIUS)
		if boss_state == "climb":
			st -= dt
			if st <= 0.0:
				boss_state = "circle"
		if c.can_target and boss_state != "climb" and Vector2(c.feet.x, c.feet.z).length() < 70.0:
			spit_cd -= dt * rage
			if spit_cd <= 0.0:
				spit_cd = 3.6
				spit = 0.6
				Bolt.shoot(manager, "orb", head + Vector3(sin(yaw), 0, cos(yaw)) * 1.2, target, 11.0, 5.0)
			dive_cd -= dt * rage
			if dive_cd <= 0.0:
				dive_cd = 9.0 + randf() * 4.0
				boss_state = "dive"
				aim = Vector3.INF
				st = 3.5
				manager.tell("roar", body.pos, 0.8)
	spit = maxf(0.0, spit - dt)
	var to := goal - head
	var l := maxf(to.length(), 0.001)
	v += (to / l * sp - v) * minf(1.0, dt * (3.0 if boss_state == "dive" else 1.6))
	body.pos += v * dt
	body.vel = v
	yaw = atan2(v.x, v.z)
	target_yaw = yaw
	pitch = atan2(v.y, Vector2(v.x, v.z).length())
	hspeed = Vector2(v.x, v.z).length()
	# the body follows the head's path
	head = body.pos + Vector3(0, 0.8, 0)
	if trail.is_empty() or trail[0].distance_to(head) > 0.3:
		trail.insert(0, head)
		if trail.size() > 240:
			trail.resize(240)
	_follow()
	if c.can_target and attack_cd <= 0.0 and Vector3(target.x, target.y - 0.6, target.z).distance_to(head) < 2.4:
		attack_cd = 1.3
		Events.emit_event("player_damage", {"amount": float(def.get("dmg", 9)) * c.dmul, "cause": "The Void Wyrm got you.", "from": body.pos, "mob": self})
		var hv := Vector2(v.x, v.z)
		hv = hv.normalized() if hv.length() > 0.01 else Vector2(1, 0)
		c.player.knockback(Vector3(hv.x, 0, hv.y) * 12.0, 7.0)

## segment centres at GAP spacing along the trail
func _follow() -> void:
	segs.resize(N_SEGS)
	var acc := 0.0
	var idx := 0
	var head := body.pos + Vector3(0, 0.8, 0)
	for i in range(1, N_SEGS + 1):
		var want := i * GAP
		while idx < trail.size() - 1 and acc + trail[idx + 1].distance_to(trail[idx]) < want:
			acc += trail[idx + 1].distance_to(trail[idx])
			idx += 1
		segs[i - 1] = trail[mini(idx, trail.size() - 1)] if not trail.is_empty() else head

func _perf__process(dt: float) -> void:
	super(dt)
	_t += dt
	# the head looks along its flight, the jaw opens to spit or bite
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
	if dead > 0.0:
		b = b * Basis(Vector3.BACK, dead * 2.0)
	model.transform = Transform3D(b, Vector3(0, 0.8, 0))
	if _jaw >= 0:
		model.skel.set_bone_pose_rotation(_jaw, Quaternion(Vector3.RIGHT, 0.15 + (0.55 if spit > 0.0 or boss_state == "dive" else 0.0)))
	# body segments, each turned toward the one in front, with a slow sway
	var prev := global_position + Vector3(0, 0.8, 0)
	for i in seg_models.size():
		var sm := seg_models[i]
		sm.animate(self, dt)
		var cpos := segs[i] if i < segs.size() else prev
		var d := prev - cpos
		var sb := Basis(Vector3.UP, atan2(d.x, d.z)) * Basis(Vector3.RIGHT, -atan2(d.y, Vector2(d.x, d.z).length())) \
			* Basis(Vector3.BACK, sin(_t * 2.0 + (i + 1) * 0.6) * 0.12)
		if dead > 0.0:
			sb = sb * Basis(Vector3.BACK, dead * 2.0)
		sm.global_transform = Transform3D(sb, cpos)
		prev = cpos

func save() -> Dictionary:
	var d := super()
	d.enraged = enraged
	return d

func restore(d: Dictionary) -> void:
	super(d)
	enraged = bool(d.get("enraged", false))
