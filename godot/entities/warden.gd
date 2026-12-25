extends Mob
## The Mire Warden (late game, docs/design/MIRE-WARDEN.md and Mike's fun pass): a drowned giant with a lantern hanging
## from its jaw, asleep in a Drowned Hollow. HollowManager wakes it, seals the hall and raises the water at 75, 50 and
## 25% of its health. The water is its own, so being in it is the danger; being dry on what you build is the answer, and
## the bait. Only one big move at a time (they share `big`), each with a tell you can read:
##   - swipe (dry floor, close in): an arm drawn back for 0.9 s, then a wide arc. Step back.
##   - Lantern Pulse (from the first tide on, every 7-9 s): light runs out from its lantern through all the water for
##     1.2 s, then flashes. Touching the water costs 5 health (armour doesn't help)
##     and 3 air. Standing dry costs nothing.
##   - lunge (you're dry, it's below you): it looks up for 1.2 s, then its arm and lantern crash down where you stood and
##     break the blocks there. Step aside: it hangs over the edge for 3 s, and blows land three times as hard.
##   - grab (in the water, within 3 blocks): the lantern swings forward, then it holds you under for up to 4 s and
##     your air runs out twice as fast. Three hits and it lets go.
##   - sweep (from the first tide on): it draws an arm back, and a wave crosses the whole hall. Jump it from a platform,
##     dive under it, or be well above it.
##   - smash (you're higher than it can reach): it hammers what you stand on, and the top of it crumbles.
## Its water takes the weight out of what you strike it with (SOFT), so it's fought from the ledge: let it lunge and miss, and
## for as long as it hangs there every blow counts three times. Without that a good sword took a quarter of its health in 7 s, less
## than one tide needs to rise, and three tides ran into each other.
## Like the other bosses it always acts (MobManager), ignores knockback and drops its spoils at your feet.

const SWIPE_START := 3.0
const SWIPE_RANGE := 3.9
const SWIPE_ARC := 1.1
const SWIPE_T := 0.9               # Mike's fighter, stepping back 0.35 s into 0.7, was hit every time
const PULSE_T := 1.2
const PULSE_DMG := 5.0
const PULSE_AIR := 3.0
const PULSE_EVERY: Array[float] = [9.0, 8.0, 7.0]
const LUNGE_T := 1.2               # (0.8 left a quarter of a second after its aim was set: too short to walk or sprint out from under it)
const LUNGE_AIM := 0.55            # for this much of the tell its aim follows you; then it's set
const LUNGE_REACH := 4.5           # how far above the water (or floor) you can stand and still be reached
const LUNGE_R := 1.5
const LUNGE_DMG := 7.0
const HANG_T := 3.0
const SOFT := 0.6
const HUNG := 3.0
const GRAB_T := 0.6
const GRAB_RANGE := 3.0
const HOLD_T := 4.0
const HOLD_HITS := 3
const SWEEP_T := 0.9
const SWEEP_DMG := 4.0
const SWEEP_SPEED := 9.0
const SWEEP_HIGH := 0.8            # the wave's crest over the water
const SMASH_T := 1.0
const SMASH_ROWS := 3
const SLAM_T := 1.5                # HollowManager.TELL: the water starts to rise as it lands
const BREAK_HARD := 3.0            # it breaks blocks up to this hardness
const SWIM := 3.2
const FLOAT := 2.2                 # its feet hang this far under the surface: shoulders, head and lantern stay out
const HANG := 2.3                  # and this far under your platform when it hangs over the edge
const LURE_T := 0.8                # its lantern goes dark, then the lights drift out
const LURES := 3
const LURE_EVERY := 16.0
const GAP := 1.6                   # between two big moves

var mode := "walk"                 # walk, slam, swipe_up, swipe, pulse_up, pulse, lunge_up, hang, grab_up, hold, sweep_up,
                                   # sweep, smash_up, smash, reel, lure_up
var mode_t := 0.0
var arena := {}                    # set by HollowManager: the Hollow
var tide: Tide = null              # and its water
var big := 2.0                     # seconds until the next big move may start
var pulse_cd := 5.0
var grab_cd := 3.0
var sweep_cd := 6.0
var lure_cd := 0.0                 # its first after the second tide comes as soon as it can
var aim := Vector3.ZERO            # where the lunge comes down
var held_hits := 0
var wave := {}                     # the sweep's wave: {o: Vector2, d: Vector2, s, hit}
## read by MobModel: 0..1 the lantern's glow, 0..1 swimming, 0..1 an arm drawn back or raised, 0..1 hanging over an edge
var cast := 0.0
var swim := 0.0
var raise := 0.0
var stun := 0.0
var _slam := false
var _stuck_t := 0.0
var _side_t := 0.0
var _side := 1.0
var _side_keep := 0.0             # it sticks to the side it chose for this long
var _wall_t := 0.0
var _inside_t := 0.0               # how long a block has been inside it
var _pillar := -1                  # the pillar it is going round
var _glow := 0.0
var _lamp: OmniLight3D
var _halo: MeshInstance3D          # the lantern seen through the murk: its light is the warning

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super(t, d, w, m)
	body.step_height = 1.05        # it wades over rubble
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(0.72, 1.0, 0.55)
	_lamp.omni_range = 9.0
	_lamp.shadow_enabled = false
	add_child(_lamp)
	_halo = Lure.halo(3.0)
	add_child(_halo)

func model_name() -> String:
	return "warden" if MobModel.has_model("warden") else "knight"

func drop_at() -> Vector3:
	return manager.player.position if manager != null and manager.player != null else body.pos

func death_cause() -> String:
	return "The Mire Warden dragged you under."

## hanging over your platform it's open; holding you, every blow counts towards getting free; else the water softens them
func damage_taken(_from: Vector3) -> float:
	if mode == "hold":
		held_hits += 1
	if mode == "hang":
		return HUNG
	if depth() <= 0.5 or mode == "reel":
		return 1.0
	manager.sfx("splash", body.pos + Vector3(0, 2, 0), 0.4, {"pitch": 1.3})
	return SOFT

## HollowManager: a tide is coming, slam the floor (its warning)
func slam() -> void:
	_slam = true

func _mode(m: String) -> void:
	mode = m
	mode_t = 0.0

## how deep the water is over the hall's floor
func depth() -> float:
	return maxf(0.0, tide.surface() - tide.centre.y) if tide != null and tide.held and tide._line > 0.05 else 0.0

func _surface() -> float:
	return tide.surface() if depth() > 0.0 else _floor()

func _floor() -> float:
	return float(arena.get("y0", floori(body.pos.y)))

## where its lantern hangs (the model's: 1.5 in front, 3.2 up, brought forward and down as it leans)
func lantern() -> Vector3:
	var at := Vector2(1.5, 3.2).rotated(-(swim * 0.12 + clampf(stun, 0.0, 1.0) * 0.18))
	return body.pos + Vector3(sin(yaw) * at.x, at.y, cos(yaw) * at.x)

func _stage() -> int:
	return clampi(ceili(depth() / 3.0), 0, 3)

func tick(dt: float, c: Ctx) -> void:
	_prev = body.pos
	age += dt
	state_t += dt
	mode_t += dt
	hurt = maxf(0.0, hurt - dt)
	kb = Vector2.ZERO
	walking = false
	attack_anim = maxf(0.0, attack_anim - dt * 2.5)
	raise = move_toward(raise, 1.0 if mode in ["swipe_up", "sweep_up", "smash_up", "slam", "lunge_up"] else 0.0, dt * 3.0)
	cast = move_toward(cast, 1.0 if mode in ["pulse_up", "grab_up", "hold", "lunge_up"] else (0.0 if mode == "lure_up" else 0.25), dt * 2.0)
	stun = move_toward(stun, 1.0 if mode in ["hang", "reel"] else 0.0, dt * 5.0)
	var deep := depth() > 2.0
	swim = move_toward(swim, 1.0 if deep else 0.0, dt * 1.5)
	_tick_wave(dt, c)
	_tick_glow(dt, c)
	if dead > 0.0:
		set_state(State.DEAD)
		dead += dt
		return
	light_t -= dt
	if light_t <= 0.0:
		light_t = 0.4
		refresh_light(c.world, c.daylight)
	# a block built into it: it bursts out of it
	_inside_t = _inside_t + dt if body.blocked_at(body.pos) else 0.0
	if _inside_t > 0.25:
		_inside_t = 0.0
		_break_out(c)
	big -= dt
	pulse_cd -= dt
	grab_cd -= dt
	sweep_cd -= dt
	lure_cd -= dt
	var to := Vector2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
	var dist := to.length()
	var face := atan2(to.x, to.y)
	looking = c.can_target
	look_at = c.eye
	var wet: bool = tide != null and tide.wet(c.feet)
	var above := c.feet.y - _surface()          # how high you stand over the water, or the floor
	var move := Vector2.ZERO
	var want_y := c.feet.y - 1.0 if wet else INF
	match mode:
		"walk":
			set_state(State.CHASE if c.can_target else State.IDLE)
			_turn(face, dt, 4.0)
			if _slam:
				_slam = false
				_mode("slam")
			elif c.can_target and not _choose(c, dist, wet, above):
				var stop := 2.1 if wet else 2.2      # any nearer and you would look out from inside its head
				if dist > stop:
					move = _way(c, to, dt) * (SWIM if deep else speed)
					walking = true
		"slam":
			if mode_t >= SLAM_T:
				manager.sfx("boom", body.pos, 1.0)
				attack_anim = 1.0
				for i in 24:
					var a := i / 24.0 * TAU
					manager.fx.add(body.pos + Vector3(cos(a), 0.2, sin(a)), Vector3(cos(a) * 5.0, 3.5, sin(a) * 5.0), Color(0.3, 0.34, 0.2), 0.7, 0.16, 10.0)
				_done(1.0)
		"swipe_up":
			_turn(face, dt, 1.4)
			if mode_t >= SWIPE_T:
				_mode("swipe")
				attack_anim = 1.0
				manager.sfx("cloth", body.pos + Vector3(0, 2, 0), 1.0, {"pitch": 0.6})
				if c.can_target and dist < SWIPE_RANGE and above < 2.5 and (dist < 0.8 or absf(angle_difference(face, yaw)) < SWIPE_ARC):
					_hurt(c, float(def.get("dmg", 6)), "The Mire Warden struck you down.")
		"swipe":
			if mode_t >= 0.5:
				_done(0.9)
		"pulse_up":
			_turn(face, dt, 1.5)
			if mode_t >= PULSE_T:
				_mode("pulse")
				_glow = 1.6
				pulse_cd = PULSE_EVERY[clampi(_stage() - 1, 0, 2)]
				manager.sfx("fireball", lantern(), 1.0, {"pitch": 0.7})
				if c.can_target and wet:
					_hurt(c, PULSE_DMG, "The Warden's light burned through the water.", false, PULSE_AIR)
		"pulse":
			if mode_t >= 0.5:
				_done()
		"lunge_up":
			_turn(face, dt, 6.0)
			if mode_t < LUNGE_AIM:
				aim = c.feet
			var side := Vector2(aim.x - body.pos.x, aim.z - body.pos.z)
			if side.length() > 2.0:
				move = side.normalized() * SWIM * 1.6
			want_y = aim.y - HANG
			if mode_t >= LUNGE_T:
				_lunge(c)
		"hang":
			set_state(State.IDLE)
			want_y = aim.y - HANG
			var in_reach := Vector2(aim.x - body.pos.x, aim.z - body.pos.z)
			if in_reach.length() > 2.0:
				move = in_reach.normalized() * 2.0
			if mode_t >= HANG_T:
				_done()
		"grab_up":
			_turn(face, dt, 3.0)
			if mode_t >= GRAB_T:
				if c.can_target and wet and _reach(c) < GRAB_RANGE + 0.4 and absf(angle_difference(face, yaw)) < 1.2:
					held_hits = 0
					_mode("hold")
					manager.sfx("roar", body.pos, 0.6, {"pitch": 0.7})
				else:
					grab_cd = 6.0
					_mode("reel")
		"hold":
			want_y = _floor()
			if held_hits >= HOLD_HITS or mode_t >= HOLD_T or not c.can_target or not wet:
				grab_cd = 12.0
				big = GAP
				_mode("reel")
			else:
				# it drags you down in front of it; your air goes twice as fast (once from being under, once here)
				var at := body.pos + Vector3(sin(yaw) * 2.4, 0.3, cos(yaw) * 2.4)
				c.player.vel = ((at - c.feet) * 6.0).limit_length(7.0)
				Events.emit_event("player_damage", {"amount": 0.0, "air": dt})
		"reel":
			set_state(State.IDLE)
			if mode_t >= 1.0:
				_done()
		"sweep_up":
			_turn(face, dt, 1.0)
			if mode_t >= SWEEP_T:
				_mode("sweep")
				attack_anim = 1.0
				var d := Vector2(sin(yaw), cos(yaw))
				wave = {"o": Vector2(body.pos.x, body.pos.z), "d": d, "s": 0.0, "hit": false}
				manager.sfx("splash", body.pos + Vector3(0, 2, 0), 1.0, {"pitch": 0.6})
		"sweep":
			if mode_t >= 0.8:
				sweep_cd = 9.0
				_done()
		"lure_up":
			_turn(face, dt, 1.0)
			if mode_t >= LURE_T:
				lure_cd = LURE_EVERY
				_let_out()
				_done()
		"smash_up":
			_turn(face, dt, 4.0)
			if dist > 2.4:
				move = to.normalized() * (SWIM if deep else speed) * 1.3
			if mode_t >= SMASH_T:
				_mode("smash")
				attack_anim = 1.0
				_smash(c)
		"smash":
			if mode_t >= 0.6:
				_done(2.2)
	_go(dt, move, want_y, deep)

## starts a big move if one fits; false: keep coming
func _choose(c: Ctx, dist: float, wet: bool, above: float) -> bool:
	if big > 0.0:
		return false
	var watery := depth() > 0.5
	var level := above < 1.6
	if watery and pulse_cd <= 0.0:
		_mode("pulse_up")
		manager.tell("chime", lantern(), 0.9, {"pitch": 0.5})
	elif depth() > 5.5 and lure_cd <= 0.0 and _lures() == 0:
		_mode("lure_up")
		manager.tell("chime", lantern(), 0.8, {"pitch": 1.3})
	elif wet and grab_cd <= 0.0 and depth() > 2.0 and _reach(c) < GRAB_RANGE:
		_mode("grab_up")
		manager.tell("roar", body.pos, 0.4, {"pitch": 1.2})
	elif watery and not wet and above >= -0.3 and above <= LUNGE_REACH and dist < 5.0:
		aim = c.feet
		_mode("lunge_up")
		manager.tell("roar", body.pos, 0.6)
	elif not wet and above > (LUNGE_REACH if watery else 1.6) and dist < 6.0:
		_mode("smash_up")
		manager.tell("roar", body.pos, 0.7)
	elif watery and sweep_cd <= 0.0 and dist > 3.0 and above < 2.0:
		_mode("sweep_up")
		manager.tell("splash", body.pos, 0.8, {"pitch": 0.8})
	elif not watery and level and dist < SWIPE_START:
		_mode("swipe_up")
		manager.tell("slime", body.pos + Vector3(0, 2.5, 0), 1.0, {"pitch": 0.5})   # a wet heave as the arm goes back
	else:
		return false
	return true

func _lures() -> int:
	var n := 0
	for m in manager.mobs:
		if m.type == "lure" and m.alive():
			n += 1
	return n

## from the second tide on: lights drift out of its lantern and come for you, wet or dry
func _let_out() -> void:
	for i in LURES:
		var side := yaw + (float(i) - (LURES - 1) * 0.5) * 1.1
		var out := Vector3(sin(side), 0.35, cos(side))
		var l := manager.spawn("lure", lantern() + out * 0.5 - Vector3(0, 0.2, 0))
		if l != null:
			(l as Lure).out = out

func _done(gap := GAP) -> void:
	big = maxf(big, gap)
	_mode("walk")

func _hurt(c: Ctx, amount: float, cause: String, push := true, air := 0.0) -> void:
	var d := {"amount": amount * c.dmul, "cause": cause, "mob": self}
	if push:
		d["from"] = body.pos
	if air > 0.0:
		d["air"] = air
		d["raw"] = true          # the light goes through armour: iron made it 2, and swimming as good as building
	Events.emit_event("player_damage", d)

## from its chest to yours
func _reach(c: Ctx) -> float:
	var dy := clampf(c.feet.y + 0.9, body.pos.y, body.pos.y + body.height) - (c.feet.y + 0.9)
	return Vector3(c.feet.x - body.pos.x, dy, c.feet.z - body.pos.z).length()

# ── the moves' landings ──

## the arm and lantern come down where you stood: whoever's still there is hit, and the blocks under it break
func _lunge(c: Ctx) -> void:
	_mode("hang")
	attack_anim = 1.0
	manager.sfx("boom", aim, 0.9)
	var fx := floori(aim.x)
	var fz := floori(aim.z)
	var y := floori(aim.y - 0.05)
	var cells: Array[Vector3i] = []
	for o: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		cells.append(Vector3i(fx + o.x, y, fz + o.y))
	_break(c.world, cells)
	if c.can_target and Vector2(c.feet.x - aim.x, c.feet.z - aim.z).length() < LUNGE_R and absf(c.feet.y - aim.y) < 2.0:
		_hurt(c, LUNGE_DMG, "The Mire Warden dragged you off your ledge.")

## it hammers the foot of whatever you stand on: the top rows under you crumble
func _smash(c: Ctx) -> void:
	manager.sfx("boom", body.pos, 1.0)
	var cells: Array[Vector3i] = []
	var y := floori(c.feet.y - 0.05)
	for dx in [-0.3, 0.3]:
		for dz in [-0.3, 0.3]:
			for k in SMASH_ROWS:
				var p := Vector3i(floori(c.feet.x + dx), y - k, floori(c.feet.z + dz))
				if not cells.has(p):
					cells.append(p)
	_break(c.world, cells)

## breaks what's soft enough and inside the hall; never its floor
func _break(w: VoxelWorld, cells: Array[Vector3i]) -> int:
	var n := 0
	for p in cells:
		var id := w.get_block(p.x, p.y, p.z)
		if p.y < int(_floor()) or Blocks.solid[id] == 0 or Blocks.hardness[id] < 0.0 or Blocks.hardness[id] > BREAK_HARD:
			continue
		if w.set_block(p.x, p.y, p.z, Blocks.AIR):
			n += 1
			Events.emit_event("vfx_burst", {"pos": Vector3(p) + Vector3(0.5, 0.5, 0.5), "tile": Blocks.tex[id * 4], "n": 6})
	return n

func _tick_wave(dt: float, c: Ctx) -> void:
	if wave.is_empty():
		return
	wave.s = float(wave.s) + SWEEP_SPEED * dt
	var s: float = wave.s
	if s > 30.0 or depth() <= 0.0:
		wave = {}
		c.world.set_swell(Vector4.ZERO)
		return
	var o: Vector2 = wave.o
	var d: Vector2 = wave.d
	# grows as it leaves the arm, sinks at the far wall
	var high := SWEEP_HIGH * minf(1.0, s / 1.5) * clampf((30.0 - s) / 6.0, 0.0, 1.0)
	c.world.set_swell(Vector4(d.x, d.y, o.dot(d) + s, high))
	if not wave.hit and c.can_target:
		var at := (Vector2(c.feet.x, c.feet.z) - o).dot(d) - s
		var surf := _surface()
		if absf(at) < 0.7 and c.feet.y < surf + SWEEP_HIGH and c.feet.y + 1.8 > surf - 0.9:
			wave.hit = true
			_hurt(c, SWEEP_DMG, "The Mire Warden's wave broke over you.", false)
			c.player.knockback(Vector3(d.x, 0, d.y) * 13.0, 5.0)

## the lantern's light, and in the pulse the light running out through the water from it
func _tick_glow(dt: float, c: Ctx) -> void:
	var l := lantern()
	_lamp.position = l - body.pos
	_halo.position = _lamp.position
	# small up close, where you see the lantern itself; wide from afar, where only its light gets through the murk
	var far := clampf((c.feet - body.pos).length() / 9.0, 0.25, 0.6)
	_halo.scale = Vector3.ONE * (0.12 if mode == "lure_up" else far + cast * 0.9 + _glow) * (1.0 if dead <= 0.0 else maxf(0.01, 1.0 - dead))
	_lamp.light_energy = (0.5 + cast * 1.6 + _glow) * (1.0 if dead <= 0.0 else maxf(0.0, 1.0 - dead))
	if mode == "pulse_up":
		var k := minf(1.0, mode_t / PULSE_T)
		c.world.set_water_glow(Vector4(l.x, l.z, k * 30.0, 0.25 + 0.45 * k))
	elif _glow > 0.0:
		_glow = maxf(0.0, _glow - dt * 4.0)
		c.world.set_water_glow(Vector4(l.x, l.z, 40.0, _glow))

func _exit_tree() -> void:
	if manager != null and manager.world != null and is_instance_valid(manager.world):
		manager.world.set_water_glow(Vector4.ZERO)
		manager.world.set_swell(Vector4.ZERO)

# ── getting about ──

func _go(dt: float, move: Vector2, want_y: float, deep: bool) -> void:
	var ease := minf(1.0, dt * 6.0)
	body.vel.x += (move.x - body.vel.x) * ease
	body.vel.z += (move.y - body.vel.z) * ease
	var before := body.pos
	if deep:
		# afloat with its head out; it follows you down, and hauls itself up an edge to reach you
		var y := _surface() - FLOAT
		if mode in ["lunge_up", "hang"]:
			y = minf(want_y, _surface() + LUNGE_REACH - HANG)
		elif want_y != INF:
			y = minf(want_y, y)
		y = maxf(y, _floor())
		body.vel.y += (clampf((y - body.pos.y) * 3.0, -4.0, 6.0) - body.vel.y) * minf(1.0, dt * 8.0)
		body.step(dt, 0.0)
	else:
		body.vel.y = minf(body.vel.y, 0.0)        # a blow doesn't make it hop
		body.step(dt)
	hspeed = Vector2(body.pos.x - before.x, body.pos.z - before.z).length() / maxf(dt, 0.0001)
	vel_y = body.vel.y
	on_ground = body.on_ground

func _turn(want: float, dt: float, rate: float) -> void:
	yaw = lerp_angle(yaw, want, minf(1.0, dt * rate))
	target_yaw = yaw

const ROUND := 3.3                 # how wide it goes round a pillar's middle

## the way round the nearest of the hall's pillars between it and you, or straight at you
func _round(to: Vector2) -> Vector2:
	var fwd := to.normalized()
	if not arena.has("x"):
		return fwd
	var best := INF
	var out := fwd
	for k in 8:
		var pl := Hollows.pillar(arena, k)
		var d := Vector2(pl.x + 0.5 - body.pos.x, pl.y + 0.5 - body.pos.z)
		var along := d.dot(fwd)
		var off := fwd.x * d.y - fwd.y * d.x         # > 0: the pillar stands to the side _side = 1 leads to
		if along <= 0.0 or along >= to.length() or absf(off) >= ROUND - 0.4 or along >= best:
			continue
		best = along
		if _pillar != k or _side_keep <= 0.0:
			_pillar = k
			_side = -1.0 if off > 0.0 else 1.0
		_side_keep = 1.5
		out = d.normalized().rotated(_side * asin(minf(1.0, ROUND / maxf(d.length(), 0.1))))
	return out

## straight at you, round the pillars; held up by something you built it breaks through
func _way(c: Ctx, to: Vector2, dt: float) -> Vector2:
	_side_keep -= dt
	var fwd := _round(to)
	_wall_t = maxf(0.0, _wall_t - dt)
	if _side_t > 0.0:
		_side_t -= dt
		return (fwd * 0.35 + Vector2(-fwd.y, fwd.x) * _side).normalized()
	if body.hit_wall and hspeed < 1.0:
		_stuck_t += dt
		if _stuck_t > 0.35:
			if _wall_t <= 0.0 and _shove(c, fwd) > 0:
				_stuck_t = 0.0
				_wall_t = 0.8               # it needs a moment between two walls
				return fwd
			if _wall_t > 0.0:
				return fwd
			_stuck_t = 0.0
			_side_t = 0.9
			if _side_keep > 0.0:
				_side_keep = 4.0
				return fwd
			_side_keep = 4.0
			# round by the open middle of the hall
			var mid := Vector2(float(arena.get("x", 0)) + 0.5, float(arena.get("z", 0)) + 0.5) - Vector2(body.pos.x, body.pos.z)
			_side = 1.0 if Vector2(-fwd.y, fwd.x).dot(mid) > 0.0 else -1.0
	else:
		_stuck_t = 0.0
	return fwd

func _break_out(c: Ctx) -> void:
	var cells: Array[Vector3i] = []
	var b := body.aabb()
	for y in range(floori(b.position.y + 0.01), floori(b.end.y - 0.01) + 1):
		for z in range(floori(b.position.z), floori(b.end.z) + 1):
			for x in range(floori(b.position.x), floori(b.end.x) + 1):
				if not (arena.has("x") and Hollows.in_pillar(arena, x, z)):
					cells.append(Vector3i(x, y, z))
	if _break(c.world, cells) > 0:
		manager.sfx("boom", body.pos, 0.5)

## breaks what you built in its way, as wide and tall as itself (never the hall's pillars); returns how many blocks
func _shove(c: Ctx, fwd: Vector2) -> int:
	var cells: Array[Vector3i] = []
	var at := Vector2(body.pos.x, body.pos.z) + fwd * (body.half_w + 0.6)
	for dy in ceili(body.height):
		for k in [-0.95, -0.45, 0.0, 0.45, 0.95]:
			var q := at + Vector2(-fwd.y, fwd.x) * float(k)
			var p := Vector3i(floori(q.x), floori(body.pos.y + 0.1) + dy, floori(q.y))
			if not cells.has(p) and not (arena.has("x") and Hollows.in_pillar(arena, p.x, p.z)):
				cells.append(p)
	var n := _break(c.world, cells)
	if n > 0:
		attack_anim = 1.0
		manager.sfx("boom", body.pos, 0.6)
	return n
