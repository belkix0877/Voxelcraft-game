extends Mob
## Ember imp (web: 09_physics.js updateMob with T.flies, 17_game.js updateMobs with T.ignites): a small
## red-hide devil of the Emberdeep. It flies — hovering at your head height while it hunts you, drifting
## at its own height otherwise — never minds cliffs or lava below, rises over walls, and its blow sets you
## alight. Its glowing belly lights it in the dark.

const HUNT_RANGE := 24.0
const FIRE_SECONDS := 3.0

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	body.step_height = 0.0
	model.mat.set_shader_parameter("self_glow", 0.9)

## fliers don't fear drops
func _avoid_hazards(_c: Ctx, sp: float) -> float:
	return sp

func _chase(_dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	target_yaw = atan2(to.x, to.z)
	walking = dist > 0.8
	looking = true
	look_at = c.eye
	if dist < 1.4 + body.half_w - 0.3 and absf(c.feet.y - body.pos.y) < 1.9 and attack_cd <= 0.0 and not fooled:
		attack_cd = 1.0
		attack_anim = 1.0
		strike_sound()
		if c.can_target:
			Events.emit_event("player_damage", {"amount": damage_amount() * c.dmul, "cause": death_cause(), "from": body.pos, "fire": FIRE_SECONDS, "mob": self})

func _physics(dt: float, c: Ctx, sp: float) -> void:
	if dead > 0.0:
		super(dt, c, 0.0)              # a dead imp drops like anything else
		return
	var my := yaw + move_off
	body.vel.x = sin(my) * sp + kb.x
	body.vel.z = cos(my) * sp + kb.y
	kb *= pow(0.02, dt)
	if kb.length_squared() < 0.0004:
		kb = Vector2.ZERO
	# hover at head height when hunting, drift gently otherwise
	var hunting := c.can_target and Vector2(c.feet.x - body.pos.x, c.feet.z - body.pos.z).length() < HUNT_RANGE
	var ty := c.feet.y + 1.1 if hunting else body.pos.y + sin(age * 2.7) * 0.3
	body.vel.y += ((ty - body.pos.y) * 3.0 - body.vel.y) * minf(1.0, dt * 4.0)
	var before := body.pos
	body.step(dt, 0.0)
	if walking and body.hit_wall:
		body.vel.y = maxf(body.vel.y, 4.0)      # up and over
	hspeed = Vector2(body.pos.x - before.x, body.pos.z - before.z).length() / maxf(dt, 0.0001)
	vel_y = body.vel.y
	on_ground = body.on_ground
