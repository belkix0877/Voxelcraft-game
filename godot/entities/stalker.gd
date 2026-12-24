class_name Stalker
extends Mob
## The stalker of the Skyreach: a gaunt storm heron in a ragged mantle of feathers, behind a mask of bone (its shape is
## HERON in 12_models.js, its moves are in stalker_moves.gd). It hunts like any monster, but it travels by gust: it comes
## apart into feathers that stream across to a new place, and unfolds there. It does so to reach your side when you're far
## (beyond 8 blocks, now and then) and to get away when struck. The feathers show you where it's going; nothing can touch
## it while it's only feathers, and it can't strike until it has unfolded.

const FAR := 8.0
const FLY := 0.3            # seconds as feathers
const UNFOLD := 0.35        # seconds to unfold, in plain sight, before it does anything
const READY := 0.4          # and at least this long after that before it can strike

const FEATHERS := [Color(0.27, 0.37, 0.46), Color(0.16, 0.22, 0.31), Color(0.42, 0.5, 0.56), Color(0.73, 0.67, 0.54)]

const CLATTER_GAP := 9.0    # it doesn't clatter at you again sooner than this

var gust := 0.0             # seconds left of FLY + UNFOLD (0: it's standing there like anyone)
var _was_chasing := false
var _clatter_cd := 0.0

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	model.mat.set_shader_parameter("green_glow", 0.45)       # its eyes

func tick(dt: float, c: Ctx) -> void:
	gust = maxf(0.0, gust - dt)
	super(dt, c)
	if dead > 0.0:
		gust = 0.0
		return
	# it has seen you: the mantle goes up (stalker_moves.gd) and the beak clatters, before it comes
	_clatter_cd = maxf(0.0, _clatter_cd - dt)
	if chasing and not _was_chasing and _clatter_cd <= 0.0:
		_clatter_cd = CLATTER_GAP
		manager.tell("stalker_clatter", body.pos + Vector3(0, head_y, 0))
	_was_chasing = chasing
	if gust > 0.0 or not c.can_target:
		return
	var dist := Vector2(c.feet.x - body.pos.x, c.feet.z - body.pos.z).length()
	if (dist > FAR and randf() < dt * 0.5) or (hurt > 0.3 and randf() < 0.5):
		blink(c)

func flying() -> bool:
	return gust > UNFOLD

## 0 while it's only feathers, then 0 .. 1 as it unfolds
func unfolded() -> float:
	return clampf(1.0 - gust / UNFOLD, 0.0, 1.0)

func hit_boxes() -> Array:
	return [] if flying() else super.hit_boxes()

func _speed() -> float:
	return 0.0 if gust > 0.0 else super._speed()

## rides the wind to a spot near the player (3 blocks) or, just struck, away (9 blocks); true if it found one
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
			var from := body.pos
			place(Vector3(tx + 0.5, y, tz + 0.5))
			body.vel = Vector3.ZERO
			kb = Vector2.ZERO
			hurt = minf(hurt, 0.3)
			yaw = atan2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
			target_yaw = yaw
			model.yaw_s = yaw
			gust = FLY + UNFOLD
			attack_cd = maxf(attack_cd, gust + READY)
			_feathers(from, body.pos)
			manager.sfx("stalker_gust", from + Vector3(0, 1.4, 0), 0.9)
			manager.sfx("stalker", body.pos + Vector3(0, 2, 0), 0.5)
			return true
	return false

func _one_feather(p: Vector3, v: Vector3, life: float, grav: float) -> void:
	manager.fx.add(p, v, FEATHERS[randi() % FEATHERS.size()], life, 0.1 + randf() * 0.1, grav)

## the flight: a stream from where it stood to where it will stand, and a few feathers left to drift down behind it
func _feathers(from: Vector3, to: Vector3) -> void:
	var v := (to - from) / FLY
	var side := Vector3(-v.z, 0, v.x).normalized()
	for i in 42:
		var up := randf() * body.height
		var bow := (randf() - 0.5) * 1.2
		_one_feather(from + Vector3((randf() - 0.5) * 0.5, up, (randf() - 0.5) * 0.5), v * (0.82 + randf() * 0.3) + side * bow * 3.0 + Vector3(0, (1.2 - up) * 1.2, 0), FLY * (0.9 + randf() * 0.25), 0.0)
	for i in 12:
		_one_feather(from + Vector3((randf() - 0.5) * 0.7, 0.5 + randf() * 1.7, (randf() - 0.5) * 0.7),
			Vector3((randf() - 0.5) * 1.8, 0.3 + randf() * 0.9, (randf() - 0.5) * 1.8), 0.8 + randf() * 0.7, 1.6)
