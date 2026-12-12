extends Mob
## Void stalker (web: 17_game.js updateMobs with T.teleports): a tall, thin shadow of the Skyreach,
## speckled with starlight. It hunts like any monster, but blinks to your side when you're far
## (beyond 8 blocks, now and then) and blinks away when struck — a puff of violet sparks each time.

const FAR := 8.0

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	model.mat.set_shader_parameter("self_glow", 0.6)

func tick(dt: float, c: Ctx) -> void:
	super(dt, c)
	if dead > 0.0 or not c.can_target:
		return
	var dist := Vector2(c.feet.x - body.pos.x, c.feet.z - body.pos.z).length()
	if (dist > FAR and randf() < dt * 0.5) or (hurt > 0.3 and randf() < 0.5):
		blink(c)

## teleports next to the player (3 blocks) or, just struck, away (9 blocks); true if it found a spot
func blink(c: Ctx) -> bool:
	var a := randf() * TAU
	var d := 9.0 if hurt > 0.3 else 3.0
	var tx := floori(c.feet.x + cos(a) * d)
	var tz := floori(c.feet.z + sin(a) * d)
	var w := c.world
	var fy := floori(c.feet.y)
	for y in range(fy + 3, fy - 6, -1):
		if w.is_solid(tx, y - 1, tz) and w.get_block(tx, y, tz) == Blocks.AIR and w.get_block(tx, y + 1, tz) == Blocks.AIR \
				and w.get_block(tx, y + 2, tz) == Blocks.AIR:
			_sparks(body.pos)
			place(Vector3(tx + 0.5, y, tz + 0.5))
			body.vel = Vector3.ZERO
			kb = Vector2.ZERO
			hurt = minf(hurt, 0.3)
			yaw = atan2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
			target_yaw = yaw
			model.yaw_s = yaw
			_sparks(body.pos)
			manager.sfx("stalker", body.pos + Vector3(0, 2, 0), 0.6)
			return true
	return false

func _sparks(at: Vector3) -> void:
	for i in 12:
		manager.fx.add(at + Vector3((randf() - 0.5) * 0.6, randf() * body.height, (randf() - 0.5) * 0.6),
			Vector3((randf() - 0.5) * 1.6, 0.4 + randf() * 1.2, (randf() - 0.5) * 1.6),
			Color(0.6, 0.4, 1.0).lerp(Color(0.85, 0.8, 1.0), randf() * 0.5), 0.5 + randf() * 0.3, 0.08 + randf() * 0.06, -1.0)
