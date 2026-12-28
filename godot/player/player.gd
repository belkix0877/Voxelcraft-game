class_name Player
extends Node3D
## First-person player: movement on the fixed 60 Hz tick with voxel box collision.
## Tuning comes from assets/data/player.json (speeds, gravity, jump, coyote time, jump buffer).

const ICE_GRIP := 2.6            # how fast your feet catch on ice (14 on anything else)
const HALF_W := 0.3
const HEIGHT := 1.8
const EYE := 1.62
const EYE_SNEAK := 1.47
const STEP_UP := 0.6             # highest ledge walked up without jumping (a slab), like creatures

var world: VoxelWorld
var camera: Camera3D
var _prev_pos := Vector3.ZERO   # where the current physics tick started (view_pos)
var _cross := Vector2(INF, INF)   # where the crosshair was last put (crosshair_at)
const VIEW_SNAP := 3.0          # blocks in one tick: more is a teleport, drawn at once
var vel := Vector3.ZERO
var kb := Vector3.ZERO          # knockback velocity (decays on its own, on top of walking)
var sim = null                  # WorldSim: liquid currents
var view_mode := 0              # 0 first person, 1 behind, 2 in front (F5 cycles)
var zoom := 1.0                 # field-of-view factor (aiming down sights, drawing a bow)
var turn := 1.0                 # how far the mouse turns you: less through a long scope (weapons.gd)
## riding the skateboard: {heading, speed, air: [trick names this jump], cur: {name, t, dur} or null, last_y}
var board := {}
var skate_score := 0
const TRICK_POINTS := {"Kickflip": 100, "360 Shuvit": 120, "Grab": 60}
const VIEW_DISTANCE := 4.0
const SHOULDER := 0.6            # behind you, the camera sits this far to the right, so you don't stand on your own aim
const AIM_FAR := 64.0            # how far ahead the behind-view crosshair looks for what you'd hit
var yaw := 0.0
var pitch := 0.0
var on_ground := false
var hit_wall := false           # walked into something this tick (climbing ladders)
var on_ladder := false
var in_water := false
var swim_boost := 1.0              # Mireplate (main.gd sets it when your armour changes)
var snared := 0.0                # seconds a web still holds your feet (entities/web_shot.gd)
var head_in_water := false
var flying := false
var sneaking := false
var sprinting := false
var drag := Vector3.ZERO           # what pulls at you, blocks a second (player/angling.gd)
var hands_full := 0.0            # seconds: a gun for two hands was just fired, and you don't sprint with that
var creative := false
var air_time := 0.0
var jump_buffer := 0.0
var fall_start := 0.0
var step_dist := 0.0
var bob := 0.0
var _sprint_toggle := false
var _sneak_toggle := false
var _last_jump_ms := 0
var _eye_smooth := EYE
var P := {}
var shake: CameraShake

func _ready() -> void:
	P = Data.tables.get("player", {})
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 1000.0
	camera.fov = Settings.get_value("fov")
	add_child(camera)
	camera.make_current()
	Events.on("setting_changed", _on_setting)
	shake = CameraShake.new(func() -> Vector3: return global_position)

func _exit_tree() -> void:
	Events.off("setting_changed", _on_setting)
	if shake != null:
		shake.stop()

func _on_setting(d: Dictionary) -> void:
	if d.key == "fov":
		camera.fov = float(d.value)

func pf(key: String, def: float) -> float:
	return float(P.get(key, def))

func feet() -> Vector3:
	return position

func eye_height() -> float:
	if not board.is_empty():
		return EYE + 0.16
	return EYE_SNEAK if sneaking else EYE

func eye_position() -> Vector3:
	return position + Vector3(0, _eye_smooth, 0)

func look_dir() -> Vector3:
	var cp := cos(pitch)
	return Vector3(-sin(yaw) * cp, sin(pitch), -cos(yaw) * cp)

## where to draw you this frame. Movement happens 60 times a second (physics ticks), but a 120/144/165 Hz screen
## draws more frames than that: drawn at `position`, the world would hold still on most frames and then jump (judder,
## and the held gun seems to shake against the world). So the camera and the body are drawn between where the last
## tick started and where it ended, by how far the clock is into the next one. Collision, aim and everything else stay
## on `position`; the view runs up to one tick (17 ms) behind it. A jump of more than VIEW_SNAP blocks in one tick is a
## teleport (respawn, portal, unstuck, a test moving you) and is drawn at once, not slid across.
func view_pos(frac := -1.0) -> Vector3:
	if (position - _prev_pos).length_squared() > VIEW_SNAP * VIEW_SNAP:
		return position
	if frac < 0.0:
		frac = Engine.get_physics_interpolation_fraction()
	return _prev_pos.lerp(position, clampf(frac, 0.0, 1.0))

## where the crosshair belongs on screen, as a share of it (0.5, 0.5 is the middle). You aim from your eyes: in first
## person that's the middle, but the camera behind you stands to one side, so there it's drawn over what your aim
## line meets. In the front view you're looking at yourself and there's nothing to aim at: (-1, -1), no crosshair.
func crosshair_at() -> Vector2:
	if view_mode == 0 or world == null:
		return Vector2(0.5, 0.5)
	if view_mode == 2:
		return Vector2(-1, -1)
	var eye := global_position + (view_pos() - position) + Vector3(0, _eye_smooth, 0)
	var dir := look_dir()
	var hit := world.raycast(eye, dir, AIM_FAR)
	var at := eye + dir * (AIM_FAR if hit.is_empty() else float(hit.dist))
	if camera.is_position_behind(at):
		return Vector2(0.5, 0.5)
	return camera.unproject_position(at) / camera.get_viewport().get_visible_rect().size

func spawn_at(p: Vector3) -> void:
	position = p
	_prev_pos = p
	vel = Vector3.ZERO
	kb = Vector3.ZERO
	fall_start = p.y

func _unhandled_input(event: InputEvent) -> void:
	if not Game.is_playing():
		return
	if event.is_action_pressed("perspective"):
		view_mode = (view_mode + 1) % 3
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s: float = float(Settings.get_value("sensitivity")) * 0.01 * turn
		var inv := -1.0 if Settings.get_value("invert_y") else 1.0
		yaw -= event.relative.x * s
		pitch = clamp(pitch - event.relative.y * s * inv, -1.55, 1.55)
	elif event.is_action_pressed("jump") and not event.is_echo():
		jump_buffer = pf("jumpBuffer", 0.12)
		if creative:
			var now := Time.get_ticks_msec()
			if now - _last_jump_ms < 280:
				toggle_fly()
			_last_jump_ms = now
	elif event.is_action_pressed("fly") and creative:
		toggle_fly()
	elif event.is_action_pressed("sprint") and (Settings.get_value("toggle_sprint") or event is InputEventJoypadButton):
		# on a controller the stick click always toggles sprint (until you stop moving forward)
		_sprint_toggle = not _sprint_toggle
	elif event.is_action_pressed("sneak") and Settings.get_value("toggle_sneak"):
		_sneak_toggle = not _sneak_toggle

## a push (from a hit): horizontal velocity that fades, plus an upward hop
func knockback(horizontal: Vector3, up: float) -> void:
	if flying:
		return
	kb = Vector3(horizontal.x, 0, horizontal.z)
	vel.y = max(vel.y, up)

func toggle_fly() -> void:
	flying = not flying
	vel.y = 0.0
	Events.emit_event("toast", {"text": "Flying" if flying else "Walking"})

func _physics_process(dt: float) -> void:
	_prev_pos = position   # this tick starts here: the view is drawn between here and where it ends (view_pos)
	var __t := Perf.start()
	_perf__physics_process(dt)
	Perf.add("player", __t)

func _perf__physics_process(dt: float) -> void:
	if world == null or not Game.simulating():
		return
	# wait for the ground to exist before falling into it
	if not world.is_ready_at(floori(position.x), floori(position.z)):
		return
	var playing := Game.is_playing()
	var fwd := 0.0
	var strafe := 0.0
	var jump := false
	if playing:
		# keys and the left stick together; a stick tilted part way walks slower
		var mv := Pad.move_vector()
		fwd = mv.y
		strafe = mv.x
		jump = Input.is_action_pressed("jump")
	var want_sneak := playing and (_sneak_toggle if Settings.get_value("toggle_sneak") else Input.is_action_pressed("sneak"))
	sneaking = want_sneak and not flying and board.is_empty()
	var want_sprint: bool = playing and (_sprint_toggle or (not Settings.get_value("toggle_sprint") and Input.is_action_pressed("sprint")))
	hands_full = maxf(0.0, hands_full - dt)
	sprinting = want_sprint and fwd > 0 and not sneaking and not in_water and hands_full <= 0.0
	if fwd <= 0: _sprint_toggle = false
	in_water = _liquid_at(position + Vector3(0, 0.4, 0))
	head_in_water = _liquid_at(eye_position())

	var speed := pf("walkSpeed", 4.3)
	if flying:
		speed = pf("flySprintSpeed", 18.0) if want_sprint else pf("flySpeed", 10.5)
	elif in_water:
		speed = pf("lavaSpeed", 1.4) if world.get_block(floori(position.x), floori(position.y + 0.4), floori(position.z)) == Blocks.LAVA else pf("swimSpeed", 2.4) * swim_boost
	elif sneaking:
		speed = pf("sneakSpeed", 1.3)
	elif sprinting:
		speed = pf("sprintSpeed", 5.7)
	if snared > 0.0:
		snared -= dt
		if not flying: speed *= 0.35
	var wish := Vector3(-sin(yaw) * fwd + cos(yaw) * strafe, 0, -cos(yaw) * fwd - sin(yaw) * strafe)
	if wish.length() > 1.0: wish = wish.normalized()
	# on ice you gather way slowly and glide on when you stop; sneaking, you mind your feet
	var ice := on_ground and not sneaking and world.get_block(floori(position.x), floori(position.y - 0.2), floori(position.z)) == Blocks.ICE
	var accel := 1.0 - exp(-(ICE_GRIP if ice else (14.0 if (on_ground or flying or in_water) else 4.0)) * dt)
	# flowing water (and, slowly, lava) carries you along
	var cur := Vector3.ZERO
	if in_water and not flying and sim != null:
		var lava := world.get_block(floori(position.x), floori(position.y + 0.3), floori(position.z)) == Blocks.LAVA
		cur = sim.flow_at(position + Vector3(0, 0.3, 0)) * (0.6 if lava else 1.8)
		cur.y = 0.0
	vel.x += (wish.x * speed + cur.x - vel.x) * accel
	vel.z += (wish.z * speed + cur.z - vel.z) * accel
	if drag != Vector3.ZERO and on_ground: vel += drag * accel      # a big fish on the line
	if not board.is_empty():
		if in_water or flying:
			dismount_board()
		else:
			_ride(dt, fwd, want_sneak)

	var g := pf("gravity", 28.0)
	on_ladder = not flying and _on_climbable()
	if on_ladder:
		# climb with jump (or by walking into the ladder), hold sneak to stay put, otherwise slide down slowly
		if jump or (fwd > 0.0 and hit_wall):
			vel.y = 3.0
		elif sneaking:
			vel.y = 0.0
		else:
			vel.y = max(vel.y - g * dt, -2.2)
		fall_start = position.y
	elif flying:
		var target := (8.0 if jump else 0.0) - (8.0 if (playing and Input.is_action_pressed("sneak")) else 0.0)
		vel.y += (target - vel.y) * (1.0 - exp(-10.0 * dt))
	elif in_water:
		vel.y -= g * 0.22 * dt
		if jump: vel.y = min(vel.y + 26.0 * dt, 3.4)
		vel.y = max(vel.y, -3.0)
		# swimming into a wall at the surface while holding jump hops you out: floating only lifts the feet
		# about 0.6 below the water's top, so a bank level with the water could never be climbed onto
		if jump and hit_wall and not _liquid_at(position + Vector3(0, 1.0, 0)):
			vel.y = maxf(vel.y, pf("waterExitVelocity", 6.0))
	else:
		vel.y = max(vel.y - g * dt, -pf("terminalVelocity", 40.0))
		# coyote time: a moment after walking off a ledge still counts as standing
		air_time = 0.0 if on_ground else air_time + dt
		var grounded := on_ground or (air_time < pf("coyoteTime", 0.1) and vel.y <= 0.0)
		if (jump or jump_buffer > 0.0) and grounded:
			vel.y = pf("boardJumpVelocity", 9.2) if not board.is_empty() else pf("jumpVelocity", 8.6)
			if not board.is_empty():
				board.air = []
				board.cur = null
				Events.emit_event("sfx", {"name": "ollie"})
			air_time = 1.0
			jump_buffer = 0.0
	jump_buffer = max(0.0, jump_buffer - dt)

	# level flight doesn't move up or down, so _move never notices that the ground you touched is behind you: you
	# "stood" in mid-air, with footsteps
	if flying and on_ground and not _supported_at(position): on_ground = false
	var was_ground := on_ground
	var old := position
	hit_wall = false
	kb *= exp(-8.0 * dt)
	_move(Vector3(0, vel.y * dt, 0))
	var before := position
	var want := Vector2(vel.x + kb.x, vel.z + kb.z) * dt
	var want_vel := Vector2(vel.x, vel.z)
	_move(Vector3(want.x, 0, 0))
	_move(Vector3(0, 0, want.y))
	# step up low ledges while walking (a slab, or a path or farmland's lip onto the next block), as
	# creatures do: try the move again from STEP_UP higher and keep it if that gets further
	if hit_wall and was_ground and not flying and not in_water and board.is_empty():
		var blocked := position
		var up := before + Vector3(0, STEP_UP, 0)
		if _box_hits(up).is_empty():
			position = up
			hit_wall = false
			_move(Vector3(want.x, 0, 0))
			_move(Vector3(0, 0, want.y))
			var gain := Vector2(position.x - before.x, position.z - before.z).length()
			var had := Vector2(blocked.x - before.x, blocked.z - before.z).length()
			if gain > had + 0.001:
				vel.x = want_vel.x
				vel.z = want_vel.y
				_move(Vector3(0, -STEP_UP - 0.01, 0))   # settle onto the step
				on_ground = true
				vel.y = maxf(vel.y, 0.0)
				_eye_smooth -= position.y - before.y   # the view eases up the step
			else:
				position = blocked
				hit_wall = true
	# sneaking keeps you from walking off edges: undo the horizontal move on any axis that would drop you
	if sneaking and was_ground and not on_ground and vel.y <= 0.0:
		var nx := position.x
		var nz := position.z
		position = old
		if _supported_at(Vector3(nx, old.y, old.z)): position.x = nx
		if _supported_at(Vector3(position.x, old.y, nz)): position.z = nz
		vel.y = 0.0
		on_ground = true
	if flying and on_ground and playing and Input.is_action_pressed("sneak"):
		flying = false
	if not board.is_empty():
		if hit_wall and float(board.speed) > 3.0:
			Events.emit_event("sfx", {"name": "step", "mat": "wood", "vol": 0.6})
			board.speed = float(board.speed) * 0.2
		if not was_ground and on_ground:
			_board_land()

	# landing, fall distance, footsteps
	if on_ground or in_water or flying:
		var fall := fall_start - position.y
		if not was_ground and on_ground and fall > 0.6:
			var under := world.get_block(floori(position.x), floori(position.y - 0.2), floori(position.z))
			if under != Blocks.AIR:
				Events.emit_event("sfx", {"name": "step", "mat": YearSigns.ground(world, position, under), "vol": min(1.0, 0.45 + fall * 0.08)})
			Events.emit_event("player_landed", {"fall": fall})
		fall_start = position.y
	else:
		fall_start = max(fall_start, position.y)
	var ground_speed := Vector2(vel.x, vel.z).length()
	if on_ground and ground_speed > 0.5 and not (ice and wish == Vector3.ZERO):      # (gliding is quiet)
		bob += dt * (13.0 if sprinting else (6.0 if sneaking else 10.0))
		step_dist += ground_speed * dt
		if step_dist > (2.6 if sprinting else 2.0):
			step_dist = 0.0
			var under := world.get_block(floori(position.x), floori(position.y - 0.2), floori(position.z))
			if under != Blocks.AIR:
				Events.emit_event("sfx", {"name": "step", "mat": YearSigns.ground(world, position, under), "vol": 0.25 if sneaking else 0.55})
	if position.y < -20.0:
		spawn_at(Vector3(position.x, Blocks.CH + 2, position.z))

func _process(dt: float) -> void:
	# the right stick looks around (every frame, like the mouse)
	if Game.is_playing():
		var look := Pad.look_delta(dt, zoom)
		if look != Vector2.ZERO:
			yaw -= look.x
			pitch = clamp(pitch - look.y, -1.55, 1.55)
	# camera follows smoothly between physics ticks
	_eye_smooth = lerp(_eye_smooth, eye_height(), 1.0 - exp(-14.0 * dt))
	var bob_y := 0.0
	if Settings.get_value("view_bobbing") and on_ground:
		bob_y = sin(bob * 2.0) * 0.035
	var drawn := view_pos() - position   # between physics ticks (see view_pos)
	camera.position = Vector3(0, _eye_smooth + bob_y, 0) + drawn
	camera.rotation = Vector3(pitch, yaw, 0)
	if view_mode != 0:
		# third person: the camera backs away from the eye (or stands in front, looking back), stopping short of blocks
		var eye := global_position + drawn + Vector3(0, _eye_smooth, 0)
		var dir := look_dir()
		var away := -dir if view_mode == 1 else dir
		var to_cam := away * VIEW_DISTANCE
		if view_mode == 1:
			to_cam += Vector3(cos(yaw), 0.0, -sin(yaw)) * SHOULDER   # over the right shoulder
		var full := to_cam.length()
		to_cam /= full
		var hit := world.raycast(eye, to_cam, full + 0.3)
		var dist := full if hit.is_empty() else maxf(0.3, float(hit.dist) - 0.3)
		camera.global_position = eye + to_cam * dist
		if view_mode == 2:
			camera.rotation = Vector3(-pitch, yaw + PI, 0)
	# hits, gunfire, explosions, roars and thunder shake the view a little (not with view bobbing off)
	var sk := shake.step(dt)
	if sk != Vector4.ZERO:
		camera.rotation += Vector3(sk.y, sk.x, 0.0)
		camera.global_position += camera.global_basis * Vector3(sk.z, sk.w, 0.0)
	var target_fov: float = float(Settings.get_value("fov")) * (1.12 if (sprinting or (not board.is_empty() and float(board.speed) > 7.0)) else 1.0) * zoom
	camera.fov = lerp(camera.fov, target_fov, 1.0 - exp(-10.0 * dt))
	var cross := crosshair_at()
	if cross != _cross:
		_cross = cross
		Events.emit_event("crosshair", {"at": cross})

# ── collision ──
func _box_hits(p: Vector3) -> Array:
	var hits := []
	var x0 := floori(p.x - HALF_W)
	var x1 := floori(p.x + HALF_W)
	var y0 := floori(p.y)
	var y1 := floori(p.y + HEIGHT)
	var z0 := floori(p.z - HALF_W)
	var z1 := floori(p.z + HALF_W)
	var me := AABB(Vector3(p.x - HALF_W, p.y, p.z - HALF_W), Vector3(HALF_W * 2, HEIGHT, HALF_W * 2))
	for y in range(y0, y1 + 1):
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				var id := world.get_block(x, y, z)
				# chunks that haven't loaded yet are walls, so you can't walk or fly into the void
				if y >= 0 and y < Blocks.CH and not world.is_ready_at(x, z): id = Blocks.STONE
				if Blocks.solid[id] == 0: continue
				var bx := Blocks.box_of(id, world.get_meta_at(x, y, z)) if Blocks.shape[id] == Blocks.S_DOOR else Blocks.box.slice(id * 6, id * 6 + 6)
				var b := AABB(Vector3(x + bx[0], y + bx[1], z + bx[2]), Vector3(bx[3] - bx[0], bx[4] - bx[1], bx[5] - bx[2]))
				if me.intersects(b): hits.append(b)
	return hits

func _move(d: Vector3) -> void:
	if d == Vector3.ZERO: return
	position += d
	var hits := _box_hits(position)
	if hits.is_empty():
		if d.y != 0: on_ground = false
		return
	const EPS := 0.001
	if d.x != 0:
		for b in hits: position.x = (min(position.x, b.position.x - HALF_W - EPS) if d.x > 0 else max(position.x, b.end.x + HALF_W + EPS))
		vel.x = 0
		hit_wall = true
	elif d.z != 0:
		for b in hits: position.z = (min(position.z, b.position.z - HALF_W - EPS) if d.z > 0 else max(position.z, b.end.z + HALF_W + EPS))
		vel.z = 0
		hit_wall = true
	else:
		if d.y < 0:
			for b in hits: position.y = max(position.y, b.end.y)
			on_ground = true
		else:
			for b in hits: position.y = min(position.y, b.position.y - HEIGHT - EPS)
		vel.y = 0

# ── skateboard (ported from the web version) ──
func riding() -> bool:
	return not board.is_empty()

func mount_board() -> bool:
	if not on_ground or in_water or flying:
		return false
	board = {"heading": yaw, "speed": Vector2(vel.x, vel.z).length(), "air": [], "cur": null, "last_y": position.y}
	Events.emit_event("sfx", {"name": "step", "mat": "wood", "vol": 0.5})
	if Pad.active:
		Events.emit_event("toast", {"text": "Push with {move_forward} · {jump} ollie · in the air: {attack} kickflip, {use} spin, {sneak} grab"})
	else:
		Events.emit_event("toast", {"text": "Push with W · jump to ollie · in the air: click to kickflip, right-click to spin, crouch to grab"})
	return true

func dismount_board() -> void:
	if board.is_empty():
		return
	board = {}
	Events.emit_event("sfx", {"name": "step", "mat": "wood", "vol": 0.4})

func board_trick(name: String, dur: float) -> void:
	if board.is_empty() or board.cur != null:
		return
	board.cur = {"name": name, "t": 0.0, "dur": dur}
	Events.emit_event("sfx", {"name": "ollie", "vol": 0.4})

func _ride(dt: float, fwd: float, grab: bool) -> void:
	var b := board
	if on_ground:
		# the board carves toward where you look, builds speed as you push and coasts to a stop
		b.heading = float(b.heading) + clampf(wrapf(yaw - float(b.heading), -PI, PI), -2.8 * dt, 2.8 * dt)
		if fwd > 0.0: b.speed = float(b.speed) + 6.5 * dt
		elif fwd < 0.0: b.speed = float(b.speed) - 11.0 * dt
		b.speed = float(b.speed) - (0.45 + float(b.speed) * 0.035) * dt
		if float(b.last_y) - position.y > 0.3:
			b.speed = float(b.speed) + 1.2    # rolling down a step
	b.last_y = position.y
	b.speed = clampf(float(b.speed), 0.0, 12.0)
	vel.x = -sin(float(b.heading)) * float(b.speed)
	vel.z = -cos(float(b.heading)) * float(b.speed)
	if b.cur != null:
		b.cur.t = float(b.cur.t) + dt
		if float(b.cur.t) >= float(b.cur.dur):
			(b.air as Array).append(b.cur.name)
			b.cur = null
	if not on_ground and grab and not (b.air as Array).has("Grab"):
		(b.air as Array).append("Grab")

## landing: finish clean and score the combo, or land mid-trick and bail
func _board_land() -> void:
	var b := board
	if b.cur != null and float(b.cur.t) < float(b.cur.dur) * 0.75:
		Events.emit_event("toast", {"text": "Bailed!", "kind": "warn"})
		Events.emit_event("trick_landed", {"points": 0, "bailed": true})
		Events.emit_event("sfx", {"name": "hurt", "vol": 0.5})
		knockback(Vector3(-sin(float(b.heading)), 0, -cos(float(b.heading))) * 3.0, 0.0)   # thrown forward off the board
		dismount_board()
		return
	if b.cur != null:
		(b.air as Array).append(b.cur.name)
		b.cur = null
	var air: Array = b.air
	if not air.is_empty():
		var pts := 0
		for n in air:
			pts += int(TRICK_POINTS.get(n, 50))
		pts = roundi(pts * (1.0 + 0.5 * (air.size() - 1)))
		skate_score += pts
		Events.emit_event("toast", {"text": "%s · +%d  (total %d)" % [" + ".join(air), pts, skate_score]})
		Events.emit_event("trick_landed", {"points": pts, "bailed": false})
		b.air = []

## touching a ladder anywhere along the body (corners and middle)
func _on_climbable() -> bool:
	var hw := HALF_W + 0.02
	for y in range(floori(position.y), floori(position.y + HEIGHT * 0.9) + 1):
		for o in [Vector2(-hw, -hw), Vector2(hw, -hw), Vector2(-hw, hw), Vector2(hw, hw), Vector2.ZERO]:
			if Blocks.climb[world.get_block(floori(position.x + o.x), y, floori(position.z + o.y))] == 1:
				return true
	return false

func _supported() -> bool:
	return _supported_at(position)

func _supported_at(p: Vector3) -> bool:
	return not _box_hits(p + Vector3(0, -0.05, 0)).is_empty()

func _liquid_at(p: Vector3) -> bool:
	var id := world.get_block(floori(p.x), floori(p.y), floori(p.z))
	return Blocks.model[id] == Blocks.M_LIQUID
