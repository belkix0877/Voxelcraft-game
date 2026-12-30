class_name Weapons
extends Node
## Guns and the bow, ported from the web version (17_game.js: updateGun, fireGun, hitscan, startReload).
##   Guns: click to fire (hold for the repeater), right-click to aim down the sights (zooms; a scope zooms
##   further and tightens aim), R to reload, V to inspect. A reload goes in steps, and a step that's done stays done: a
##   shot with the round still in the chamber, or another thing in your hand, breaks it off, and it goes on from there (the
##   gun's own "step", items/guns.gd). The scattergun loads shell by shell; the long rifle holds one round, and you work
##   its bolt between shots, which starts by itself, and rounds go into it one by one. Now and then a case sticks in the
##   gun ("jam"): it only clicks until R, or a second pull, gets the case out. The rounds fly (entities/bullets.gd)
##   within a spread cone that widens as you fire and when moving or in the air; headshots do double.
##   Attachments: scope, extended magazine (+50%), suppressor (quiet, no flash), foregrip (less recoil).
##   The flintlock goes off a moment after the trigger, once, and is loaded in five movements, each done for good; now and then only the
##   powder in its pan burns ("jam").
##   A shot throws the view up and it settles again; a block under the barrel steadies it; G shoves with the gun.
##   Bow: hold right-click to draw, release to shoot an arrow (a full draw = the web version's shot), R lets the string down.

const BOW_DRAW_TIME := 0.8

var player: Player
var world: VoxelWorld
var inv: Inventory
var interaction: Interaction
var mobs = null
# gun state
var cd := 0.0
var reload := 0.0
var reload_dur := 1.0
var reload_stage := 0          # how many of the gun's "steps" this reload has been through
# a gun loaded round by round (guns.json "work"): what the hands are at, one movement after the other
var work := ""                  # "open", "load" (one round), "shut"; "": nothing
var work_t := 0.0               # seconds into it
var lit := -1.0                 # a flintlock's pan burns: so long till the shot; below 0: it doesn't
var struck := 0                 # how often its flint has fallen so far, for the hands
var _done := false              # its moment has been (the case out, the round in, the bolt home)
var _filling := false           # rounds go in, until it's full, your pack is empty or you pull the trigger
var shots := 0                  # fired so far, for the hands (player/gun_hands.gd)
var cases := 0                  # spent cases thrown out so far, for the hands (player_view.gd)
var clearing := false          # the reload running is getting a stuck case out
var _quick := false            # topping up: the new rounds are in and one is in the chamber, so it needn't be shut
var _from_empty := false       # (shell by shell) the pump is worked at the end
var _told := false             # it has clicked on a stuck case once
# the view thrown by a shot, and settling
var _push := Vector2.ZERO       # still to come: x sideways (yaw), y up (pitch)
var _owed := Vector2.ZERO       # what will settle back
var _seen := Vector2.ZERO       # yaw and pitch as this left them: anything else since is the player's own hand
var _burst := 0                 # shots so far in this burst
var _since := 10.0              # seconds since the last one
var rested := 0.0               # 0..1: the barrel lies on a block
var _on_rest := false
var _rest_look := 0
var strike_t := 0.0             # counts down while you shove with the gun
var _struck := false
var _let_down := false          # the bowstring was let down: not drawn again before the button is up
var _focus := 0                 # hits in a row on _focus_on (the "focus" gift)
var _focus_on: Mob = null
var _focus_t := 0.0
var _full_ms := -100000
var _quick_t := 0.0             # drawn in a blink (the "quick" gift): so long its first shot still goes exactly where you look
var _quick_wait := 0.0          # ...and so long till that can be done again
var _taken := 10.0              # seconds since this gun was taken in hand
var _away := 0.0                # the hand is still thrown up by a flintlock's shot: what you take next comes up so much later
var _up_in := 0.3               # ...and how many it takes to come up
const STRIKE_TIME := 0.8        # from one shove to the next
const STRIKE_PUSH := 7.0        # and how hard it is: a step's room from a zombie
const STRIKE_LANDS := 0.12      # when it lands
const STRIKE_BUSY := 0.45       # so long both hands are at it
const STRIKE_REACH := 2.4
const STRIKE_DMG := 2.0
static var dice := -1.0        # below 0: chance decides whether a case sticks. A test puts the number here (0..1) that is thrown
var inspect := 0.0
var ads := 0.0                # 0 hip .. 1 aimed
var kick := 0.0               # visual recoil, decays
var spread := 0.0
var flash := 0.0
var pan := 0.0                # the powder in a flintlock's pan flares up
var pump := 0.0
var racking := false          # ...with nothing shot in it: after loading
var _hull := false            # a shot shell is in it still
const PUMP_TIME := 0.55
const RACK_TIME := 0.75
var _last_id := 0
var _last_stack = null        # the gun stack in hand: a reload belongs to that gun, not to its kind (QA 1.0.6)
var _trigger := false
var _flash_light: OmniLight3D
# bow
var draw := 0.0
var _drawing := false
var _bow_cd := 0.0

func setup(p: Player, w: VoxelWorld, inventory: Inventory, ix: Interaction) -> void:
	player = p
	world = w
	inv = inventory
	interaction = ix
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.8, 0.45)
	_flash_light.omni_range = 6.0
	_flash_light.light_energy = 0.0
	_flash_light.position = Vector3(0.1, -0.08, -0.6)
	player.camera.add_child(_flash_light)

func held():
	return interaction.held()

func holding_gun() -> bool:
	return Guns.is_gun(held())

func holding_bow() -> bool:
	var s = held()
	return s != null and int(s.id) == int(Data.item_ids.get("BOW", -1))

## guns take both buttons; the bow takes right-click
func takes_attack() -> bool:
	return holding_gun()

func takes_use() -> bool:
	return holding_gun() or holding_bow()

func _unhandled_input(event: InputEvent) -> void:
	if not Game.is_playing():
		return
	if event.is_action_pressed("attack") and holding_gun():
		_trigger = true
	if event.is_action_pressed("reload"):
		if _drawing: let_down()
		else: start_reload()
	if event.is_action_pressed("strike"):
		strike()
	if event.is_action_pressed("inspect") and holding_gun() and reload <= 0.0 and work == "":
		inspect = 2.2
		_sfx("slide", 0.4)

func _sfx(name: String, vol := 1.0, extra := {}) -> void:
	var d := {"name": name, "vol": vol}
	d.merge(extra)
	Events.emit_event("sfx", d)

func _physics_process(dt: float) -> void:
	if player == null or not Game.simulating():
		return
	_update_gun(dt)
	_update_bow(dt)
	_announce()

# ── guns ──
var _no_ammo_ms := -100000

func start_reload() -> void:
	var s = held()
	if not Guns.is_gun(s) or reload > 0.0:
		return
	var spec := Guns.spec(int(s.id))
	if Guns.jammed(s):
		inspect = 0.0
		clearing = true
		_heard = 0
		reload_dur = float(spec.clear)
		reload = reload_dur
		reload_stage = 0
		return
	var step := Guns.step_of(s)
	if (step == 0 or spec.has("work")) and Guns.mag_of(s) >= Guns.mag_cap(s):
		return
	if step < (3 if spec.has("lock") else 2) and not player.creative and inv.count(Guns.ammo_id(s)) <= 0:
		# once per trigger pull, not every dry click while it's held (QA: 7 toasts in 2 s)
		var now := Time.get_ticks_msec()
		if now - _no_ammo_ms > 1500:
			Events.emit_event("toast", {"text": "No %s" % Data.name_of(Guns.ammo_id(s)).to_lower(), "kind": "warn"})
		_no_ammo_ms = now
		return
	inspect = 0.0
	if spec.has("work"):
		_filling = true
		return
	clearing = false
	_quick = false
	_from_empty = Guns.mag_of(s) <= 0
	reload_dur = float(spec.reload)
	reload = reload_dur
	reload_stage = 0
	if step > 0:      # on from where it was left
		var done := "out" if step == 1 else "in"
		reload = reload_dur * (1.0 - float(spec.steps[done]))
		reload_stage = (spec.steps as Dictionary).keys().find(done) + 1
	if spec.get("shells", false):
		_sfx("cloth", 0.5)

func _break_off() -> void:
	reload = 0.0
	clearing = false
	_quick = false
	work = ""
	_filling = false

## are both hands at a shove?
func striking() -> bool:
	return strike_t > STRIKE_TIME - STRIKE_BUSY

## how far the reload has got, 0..1 as the hands show it (and the bar); -1: none is running
func progress() -> float:
	if reload <= 0.0:
		return -1.0
	if _quick:      # what's left of the movement, in the shorter time that topping up takes
		var from := float(Guns.spec(_last_id).steps["in"])
		return lerpf(from, 1.0, 1.0 - reload / _quick_time(Guns.spec(_last_id)))
	return 1.0 - reload / reload_dur

## what the hands are at (GunHands' acts) and how far they are, 0..1
func hands_at() -> Array:
	var spec := Guns.spec(_last_id)
	if spec.is_empty(): return ["", 0.0]
	if clearing and reload > 0.0: return ["clear", progress()]
	if work != "": return [work, work_t / float(spec.work[work])]
	if reload > 0.0: return ["load" if spec.get("shells", false) else ("reload" if _from_empty or Guns.step_of(held()) == 2 else "topup"), progress()]
	if pump > 0.0 and spec.get("pump", false): return ["rack" if racking else "pump", pump_at()]
	return ["", 0.0]

static func _quick_time(spec: Dictionary) -> float:
	return float(spec.topUp) - float(spec.reload) * float(spec.steps["in"])

## the view after a shot: thrown up within a few hundredths of a second, and most of the way back once you stop shooting. What you
## pull down yourself counts towards that, so it never ends lower than where you put it
func _process(dt: float) -> void:
	if player == null or not Game.simulating():
		return
	var before := _since
	_since += dt
	var spec := Guns.spec(_last_id)
	# the thumb draws the hammer back on the way up, and for the next one
	var cocked := _up_in * GunHands.COCK_UP.y
	var drawn := _taken
	_taken += dt
	if String(spec.get("kind", "")) == "revolver" and drawn < cocked and _taken >= cocked and Guns.step_of(held()) == 0 and work == "" and not Guns.jammed(held()): _sfx("rev_cock", 0.7)
	if String(spec.get("kind", "")) == "revolver" and before < GunHands.COCK.y and _since >= GunHands.COCK.y and work == "" and not Guns.jammed(held()): _sfx("rev_cock", 0.7)
	if _since > 0.35 + float(spec.get("rate", 0.0)):
		_burst = 0
	var hand := Vector2(player.yaw, player.pitch) - _seen
	for i in 2:      # their own hand against it
		if hand[i] * _owed[i] < 0.0: _owed[i] = signf(_owed[i]) * maxf(0.0, absf(_owed[i]) - absf(hand[i]))
	var k: Dictionary = spec.get("kick", {})
	var now := _push * (1.0 - exp(-dt * 45.0))
	_push -= now
	if _push.length_squared() < 1e-10: _push = Vector2.ZERO
	var was := player.pitch
	player.yaw += now.x
	player.pitch = clampf(player.pitch + now.y, -1.55, 1.55)
	_owed += Vector2(now.x, player.pitch - was) * float(k.get("back", 0.0))
	if _since > 0.1 and _owed != Vector2.ZERO:
		var back := _owed * (1.0 - exp(-dt * float(k.get("speed", 8.0))))
		_owed -= back
		if _owed.length_squared() < 1e-10: _owed = Vector2.ZERO
		player.yaw -= back.x
		player.pitch = clampf(player.pitch - back.y, -1.55, 1.55)
	_seen = Vector2(player.yaw, player.pitch)

## is there a block's edge under the barrel to lay it on? Looked for a few times a second, only while you stand and aim
func _look_for_rest(spec: Dictionary) -> void:
	_rest_look -= 1
	if _rest_look > 0: return
	_rest_look = 6
	var was := _on_rest
	_on_rest = false
	if not spec.get("rest", false) or ads < 0.5 or not player.on_ground or absf(player.pitch) > 0.6 or Vector2(player.vel.x, player.vel.z).length() > 0.5:
		return
	var eye := player.eye_position()
	var ahead := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	for far: float in [0.45, 0.7, 0.95]:
		var at := eye + ahead * far
		var top := _top_under(at)
		if top.is_empty() or eye.y - float(top.y) < 0.05 or eye.y - float(top.y) > 0.75: continue
		_on_rest = true
		if not was: _sfx("step", 0.5, {"mat": Blocks.sounds[int(top.id)], "pos": at})
		return

## the top of the first solid thing under this point: {y, id}, or {} (none near, or the point is inside one)
func _top_under(at: Vector3) -> Dictionary:
	for down in 2:
		var c := Vector3i(floori(at.x), floori(at.y) - down, floori(at.z))
		var id := world.get_block(c.x, c.y, c.z)
		if Blocks.solid[id] == 0: continue
		var b := Blocks.box_of(id, world.get_meta_at(c.x, c.y, c.z))
		var in_x := at.x - c.x
		var in_z := at.z - c.z
		if in_x < b[0] or in_x > b[3] or in_z < b[2] or in_z > b[5]: continue
		return {"y": c.y + b[4], "id": id} if c.y + b[4] < at.y else {}
	return {}

## a shove with the gun, at arm's length: a little damage and a step's room. It breaks off a reload, which goes on from its last step
func strike() -> void:
	if not holding_gun() or strike_t > 0.0 or player.riding() or not Game.is_playing():
		return
	_break_off()
	inspect = 0.0
	strike_t = STRIKE_TIME
	lit = -1.0
	_struck = false
	cd = maxf(cd, STRIKE_BUSY)
	_sfx("cloth", 0.8)

func _strike_lands() -> void:
	_struck = true
	Events.emit_event("player_swing", {"shove": true})
	if interaction.survival != null and not player.creative: interaction.survival.exhaustion += 0.1
	var eye := player.eye_position()
	var d := player.look_dir()
	var wall := world.raycast(eye, d, STRIKE_REACH, false, true)
	var hit: Dictionary = mobs.raycast(eye, d, float(wall.dist) if not wall.is_empty() else STRIKE_REACH) if mobs != null else {}
	if not hit.is_empty():
		mobs.hit(hit.mob, STRIKE_DMG, player.position, false, STRIKE_PUSH)
		_sfx("hitmark")
	elif not wall.is_empty():
		_sfx("dig", 0.5, {"mat": Blocks.sounds[int(wall.id)], "pos": eye + d * float(wall.dist)})

## the pump, worked after a shot, and after loading an empty one ("racking": the hand comes back to it first). At the back of its way the
## shot shell flies out
func _work_pump(dt: float) -> void:
	if pump <= 0.0: return
	var was := pump_at()
	pump = maxf(0.0, pump - dt)
	if racking and was < GunHands.RACK.x and pump_at() >= GunHands.RACK.x: _sfx("pump", 0.5)
	if _hull and pump_at() >= 0.5:
		_hull = false
		_spent_case(player.eye_position())
		cases += 1
	if pump <= 0.0: racking = false

## how far that has got, 0..1
func pump_at() -> float:
	return 1.0 - pump / (RACK_TIME if racking else PUMP_TIME)

func _update_gun(dt: float) -> void:
	flash = maxf(0.0, flash - dt)
	pan = maxf(0.0, pan - dt)
	_flash_light.light_energy = 2.5 if flash > 0.0 else 1.0 if pan > 0.0 else 0.0
	kick *= exp(-dt * 11.0)
	cd -= dt
	_work_pump(dt)
	strike_t = maxf(0.0, strike_t - dt)
	_away = maxf(0.0, _away - dt)
	_quick_t = maxf(0.0, _quick_t - dt)
	_quick_wait = maxf(0.0, _quick_wait - dt)
	_focus_t -= dt
	if _focus > 0 and (_focus_t <= 0.0 or not is_instance_valid(_focus_on) or not _focus_on.alive()): _lose_focus()
	var s = held()
	if not Guns.is_gun(s):
		ads = 0.0
		_break_off()
		lit = -1.0
		inspect = 0.0
		_last_id = 0
		_last_stack = null
		_lose_focus()
		_trigger = false
		_on_rest = false
		rested = 0.0
		strike_t = 0.0
		_quick_t = 0.0
		player.zoom = 1.0
		player.turn = 1.0
		return
	var spec := Guns.spec(int(s.id))
	if _last_id != int(s.id) or not is_same(s, _last_stack):
		_last_id = int(s.id)
		_last_stack = s
		_lose_focus()
		_break_off()
		lit = -1.0
		_told = false
		inspect = 0.0
		pump = 0.0
		racking = false
		_hull = false
		_up_in = up_of(s)
		_quick_t = _up_in + Guns.QUICK_HOLDS if quick_hand(s) else 0.0
		cd = _up_in
		_taken = 0.0
		_burst = 0
		strike_t = 0.0
		spread = float(spec.spread)
	var aiming := Input.is_action_pressed("use") and Game.is_playing() and reload <= 0.0 and not player.sprinting and not striking()
	ads += ((1.0 if aiming else 0.0) - ads) * minf(1.0, dt * float(spec.aim))
	# the sights zoom only in first person; seen from behind or in front you just see the character aim
	player.zoom = lerpf(1.0, scope_zoom(s), ads) if player.view_mode == 0 else 1.0
	# through the long rifle's scope a step of the mouse moves the view as far as it does without one
	player.turn = player.zoom if spec.has("scope") and Guns.has_att(s, "scope") else 1.0
	spread = maxf(float(spec.spread), spread - dt * maxf(float(spec.spread), 0.02) * 5.0)
	_look_for_rest(spec)
	rested = move_toward(rested, 1.0 if _on_rest else 0.0, dt * 8.0)
	if inspect > 0.0:
		inspect -= dt
	if striking():
		if not _struck and strike_t <= STRIKE_TIME - STRIKE_LANDS: _strike_lands()
		_trigger = false
		return
	if lit >= 0.0:
		lit -= dt
		if lit <= 0.0:
			lit = -1.0
			_go_off(s, spec)
		_trigger = false
		return
	if spec.has("work") and not clearing and not Guns.jammed(s) and _by_hand(dt, s, spec):
		_trigger = false
		return
	if reload > 0.0:
		# a shot breaks it off, while there's one in the chamber to shoot
		# (not once it's all but done: whoever clicks away would skip the end of it)
		if _trigger and cd <= 0.0 and not clearing and Guns.mag_of(s) > 0 and Guns.step_of(s) < 2 \
				and not _quick and reload_stage < (spec.get("steps", {"shell": 0}) as Dictionary).size():
			_break_off()
		else:
			reload -= dt
			if clearing:
				_clear_case(s, spec)
			else:
				if spec.has("steps"):
					_work_steps(s, spec)
				if reload <= 0.0:
					if spec.get("shells", false): _load_shell(s)
					_quick = _quick and reload > 0.0
			_trigger = false
			return
	if Guns.jammed(s):
		# it clicks, once for a trigger that's held; the next pull gets the case out
		if Game.is_playing() and cd <= 0.0:
			if _trigger and _told:
				start_reload()
			elif _trigger or (not _told and Input.is_action_pressed("attack")):
				_sfx("dryfire")
				_told = true
		_trigger = false
		return
	var pull := Input.is_action_pressed("attack") if spec.get("auto", false) else _trigger
	if Game.is_playing() and pull and cd <= 0.0:
		fire(s, spec)
	# (a pull while it's on its way up in a blink, or the first shell into the barrel, counts: it goes off the moment it's there)
	_trigger = _trigger and (_quick_t > 0.0 or racking) and cd > 0.0

## a gun loaded round by round. The bolt gun's bolt is worked by itself after a shot: open, the case out, shut. Loading: open, one round
## after the other, shut; what's in stays in. True while the hands are at it
func _by_hand(dt: float, s: Dictionary, spec: Dictionary) -> bool:
	if work == "":
		if cd > 0.0 or not Game.is_playing(): return false
		if not _next(s):
			reload = 0.0
			return false
	if _trigger and _filling and Guns.mag_of(s) > 0:      # enough: the round in your fingers goes in, then it's shut
		_filling = false
	work_t += dt
	var long := float(spec.work[work])
	_hear(String(spec.kind), work_t / long)
	if not _done and work_t >= long * float(WORK_MOMENT[String(spec.kind)][work]):
		_done = true
		match work:
			"open":
				if Guns.step_of(s) == 3:
					_spent_case(player.eye_position())
					cases += 1
				s.step = 1
			"load":
				if _rounds(s) > 0 and Guns.mag_of(s) < Guns.mag_cap(s):
					if not player.creative: inv.take(Guns.ammo_id(s), 1)
					s.mag = Guns.mag_of(s) + 1
					_sfx("rev_round" if String(spec.kind) == "revolver" else "magin")
			"shut": s.erase("step")
			# the flintlock's
			"half": s.step = 1
			"powder": s.step = 2
			"ram":
				if _rounds(s) <= 0:      # the last ball left your pack meanwhile
					_break_off()
					return false
				if not player.creative: inv.take(Guns.ammo_id(s), 1)
				s.step = 3
			"prime": s.step = 4
			"cock":
				s.erase("step")
				s.mag = 1
		inv.changed()
	if work_t >= long:
		var over := work_t - long
		work = ""
		if _next(s): work_t = over
	_loading_left(s, spec)
	return true

func _rounds(s: Dictionary) -> int:
	return 99 if player.creative else inv.count(Guns.ammo_id(s))

## the next thing to do at the bolt; false: shut and loaded, or nothing to load it with
func _next(s: Dictionary) -> bool:
	var step := Guns.step_of(s)
	if Guns.spec(int(s.id)).has("lock"):
		if Guns.mag_of(s) > 0 or (step < 3 and _rounds(s) <= 0): _filling = false
		if _filling: _begin((Guns.spec(int(s.id)).work as Dictionary).keys()[step])
		return _filling
	if Guns.mag_of(s) <= 0 and Guns.spec(int(s.id)).get("bolt", false): _filling = true      # an empty one goes straight on into loading
	if _rounds(s) <= 0 or Guns.mag_of(s) >= Guns.mag_cap(s): _filling = false
	if step == 3 or (step == 0 and _filling): _begin("open")
	elif step > 0 and _filling: _begin("load")
	elif step > 0 and Guns.mag_of(s) > 0: _begin("shut")
	else: return false
	return true

## how far through each movement its moment is: the case or the empties out, the round in, the bolt or cylinder home
const WORK_MOMENT := {"longrifle": {"open": 0.80, "load": 0.72, "shut": 0.78}, "revolver": {"open": 0.60, "load": 0.70, "shut": 0.55},
	"flintlock": {"half": 0.45, "powder": 0.72, "ram": 0.76, "prime": 0.78, "cock": 0.55}}
## ...and what is heard when (player/gun_hands.gd shows it there)
const WORK_SOUNDS := {"longrifle": {"open": [[0.0, "bolt_open"]], "shut": [[0.0, "bolt_close"]]},
	"revolver": {"open": [[0.27, "rev_open"], [0.56, "rev_eject"]], "shut": [[0.50, "rev_shut"], [0.90, "rev_cock"]]},
	"flintlock": {"half": [[0.45, "flint_half"]], "powder": [[0.36, "flint_powder"]], "ram": [[0.32, "flint_rod"], [0.585, "flint_ram"], [0.745, "flint_ram"], [0.865, "flint_rod_in"]],
		"prime": [[0.58, "flint_prime"], [0.78, "flint_lid"]], "cock": [[0.55, "flint_cock"]]}}
var _heard := 0

func _begin(what: String) -> void:
	work = what
	work_t = 0.0
	_done = false
	_heard = 0

func _hear(kind: String, f: float) -> void:
	var row: Array = (WORK_SOUNDS[kind] as Dictionary).get(work, [])
	while _heard < row.size() and f >= float(row[_heard][0]):
		_sfx(String(row[_heard][1]))
		_heard += 1

## what's left of loading, for the bar and for whoever asks whether the gun is being loaded
func _loading_left(s: Dictionary, spec: Dictionary) -> void:
	if work == "" or (not _filling and work != "load" and reload <= 0.0):      # (only the bolt being worked)
		reload = 0.0
		return
	var of: Dictionary = spec.work
	if spec.has("lock"):
		reload_dur = _all_of(spec)
		reload = maxf(reload_dur * (1.0 - _loaded_so_far(spec, of.keys().find(work))) - work_t, 0.001)
		return
	var more := mini(Guns.mag_cap(s) - Guns.mag_of(s), _rounds(s)) if _filling else 0
	if work == "load" and not _done: more = maxi(0, more - 1)
	var left := maxf(float(of[work]) - work_t, 0.0) + more * float(of.load) + (float(of.shut) if work != "shut" else 0.0)
	reload_dur = maxf(left, reload_dur if reload > 0.0 else 0.01)
	reload = maxf(left, 0.001)

## a flintlock's five movements together, in seconds; and what share of that the first so many are
static func _all_of(spec: Dictionary) -> float:
	return (spec.work as Dictionary).values().reduce(func(a, b): return a + b, 0.0)

static func _loaded_so_far(spec: Dictionary, movements: int) -> float:
	return (spec.work as Dictionary).values().slice(0, movements).reduce(func(a, b): return a + b, 0.0) / _all_of(spec)

## the steps the reload has come to since the last tick (guns.json "steps"; player_view.gd moves the parts and hands to match)
func _work_steps(s: Dictionary, spec: Dictionary) -> void:
	var names: Array = (spec.steps as Dictionary).keys()
	while reload_stage < names.size() and not _quick and 1.0 - reload / reload_dur >= float(spec.steps[names[reload_stage]]):
		reload_stage += 1
		if not _step(s, spec, String(names[reload_stage - 1])):
			return

## one step done. What is written on the gun here stays, whatever comes next; false: it can't go on
func _step(s: Dictionary, spec: Dictionary, what: String) -> bool:
	var bolt: bool = spec.get("bolt", false)
	match what:
		"open":
			_sfx("bolt_open")
			return true
		"out":
			if bolt: _spent_case(player.eye_position())
			else: _sfx("magout")
			# the rounds in the old magazine go back in your pack, all but the one in the chamber (what doesn't fit stays in)
			var spare := maxi(0, Guns.mag_of(s) - 1)
			if spare > 0 and not player.creative: spare -= inv.add(Guns.ammo_id(s), spare)
			s.mag = Guns.mag_of(s) - spare
			s.step = 1
		"in":
			var need := Guns.mag_cap(s) - Guns.mag_of(s)
			var n := need if player.creative else mini(need, inv.count(Guns.ammo_id(s)))
			if n <= 0:      # the last rounds left your pack meanwhile
				_break_off()
				return false
			if not player.creative: inv.take(Guns.ammo_id(s), n)
			_sfx("magin")
			if Guns.mag_of(s) > 0:
				s.erase("step")
				_quick = true
				reload = _quick_time(spec)
			else:
				s.step = 2
			s.mag = Guns.mag_of(s) + n
		"shut":
			_sfx("bolt_close" if bolt else "slide", 1.0 if bolt else 0.6)
			s.erase("step")
	inv.changed()
	return true

## when a stuck case comes free, as a share of the time it takes: the long rifle's bolt needs a second, harder tug, and so does the pump
const CLEARED := {"longrifle": 0.62, "scatter": 0.60}
## ...and what is heard on the way: [when, what, how loud]
const CLEAR_SOUNDS := {"longrifle": [[0.22, "bolt_close", 0.4], [0.43, "bolt_open", 1.0]], "scatter": [[0.24, "slide", 0.35], [0.47, "pump", 1.0]],
	"revolver": [[0.5, "rev_turn", 1.0]], "flintlock": [[0.14, "flint_half", 1.0], [0.50, "flint_prime", 1.0], [0.72, "flint_lid", 1.0], [0.88, "flint_cock", 1.0]]}

## getting a stuck case out: halfway through it's free, at the end the gun shoots again
func _clear_case(s: Dictionary, spec: Dictionary) -> void:
	var kind := String(spec.kind)
	var row: Array = CLEAR_SOUNDS.get(kind, [[0.5, "slide", 1.0]])
	while _heard < row.size() and progress() >= float(row[_heard][0]):
		_sfx(String(row[_heard][1]), float(row[_heard][2]))
		_heard += 1
	if reload_stage == 0 and progress() >= float(CLEARED.get(kind, 0.5)):
		reload_stage = 1
		if not (kind in ["revolver", "flintlock"]): _spent_case(player.eye_position())      # (its case stays in the cylinder, which only turns again)
		cases += 1
	if reload <= 0.0:
		clearing = false
		_told = false
		s.erase("jam")
		if spec.get("bolt", false): s.step = 1      # the bolt is open and the case is out: now the next round
		inv.changed()
		# an empty one goes straight on into its reload, as one movement (with nothing to load it just stays empty)
		if Guns.mag_of(s) <= 0 and (player.creative or inv.count(Guns.ammo_id(s)) > 0): start_reload()

## where the bolt is, `f` (0..1) into one of its movements: x lifted, y drawn back, both 0..1
static func bolt_at(what: String, f: float) -> Vector2:
	match what:
		"open": return Vector2(smoothstep(0.16, 0.42, f), smoothstep(0.40, 0.82, f))
		"load": return Vector2.ONE
		"clear": return Vector2(smoothstep(0.10, 0.20, f), 0.14 * smoothstep(0.22, 0.27, f) * (1.0 - smoothstep(0.29, 0.38, f)) + smoothstep(0.48, 0.64, f))
		"shut": return Vector2(1.0 - smoothstep(0.55, 0.80, f), 1.0 - smoothstep(0.21, 0.58, f))
	return Vector2.ZERO

## how far the sights zoom: iron sights a little, the rifle scope a lot; a scope on the sidearm is a small reflex sight
## (low zoom, see-through, no dark ring)
static func scope_zoom(s) -> float:
	var own: Array = Guns.spec(int(s.id)).get("zoom", [])
	if own.size() == 2:
		return float(own[1 if Guns.has_att(s, "scope") else 0])
	if not Guns.has_att(s, "scope"):
		return 0.78
	return 0.62 if scope_style(s) == "reflex" else 0.45

## is the view a scope's now, with a dark ring round it? (a reflex sight leaves the view as it is)
func through_scope() -> bool:
	return ads > 0.85 and player.view_mode == 0 and Guns.is_gun(held()) and Guns.has_att(held(), "scope") and scope_style(held()) != "reflex"

## "scope" (the long guns: a magnified view in a dark ring), "reflex" (the sidearm: a dot in a thin ring) or what the gun
## itself says ("brass": the long rifle's, an old spyglass)
static func scope_style(s) -> String:
	if Guns.spec(int(s.id)).has("scope"):
		return String(Guns.spec(int(s.id)).scope)
	return "reflex" if String(Guns.spec(int(s.id)).get("kind", "")) == "sidearm" else "scope"

## one shell into the tube, and on to the next
func _load_shell(s: Dictionary) -> void:
	var ammo := Guns.ammo_id(s)
	if player.creative or inv.count(ammo) > 0:
		if not player.creative: inv.take(ammo, 1)
		s.mag = Guns.mag_of(s) + 1
		_sfx("shell", 0.7)
	if Guns.mag_of(s) < Guns.mag_cap(s) and (player.creative or inv.count(ammo) > 0):
		reload = reload_dur
	elif _from_empty:
		pump = RACK_TIME
		racking = true
		cd = maxf(cd, RACK_TIME * 0.84)      # (till it's home there's nothing in the barrel)
	inv.changed()

func _lose_focus() -> void:
	_focus = 0
	_focus_on = null

## how long this gun takes to come up now
func up_of(s) -> float: return (Guns.QUICK_UP if quick_hand(s) else float(Guns.spec(int(s.id)).up)) + _away

## would this gun, taken in hand now, come up in a blink?
func quick_hand(s) -> bool:
	return Guns.is_gun(s) and String(Guns.spec(int(s.id)).get("gift", "")) == "quick" and _quick_wait <= 0.0 \
			and Guns.mag_of(s) > 0 and Guns.step_of(s) == 0 and not Guns.jammed(s)

## has the gun that can just been fired at a sprint, or this one just been drawn in a blink? (player_view.gd keeps it up)
func shooting_on_the_run() -> bool:
	if _quick_t > 0.0: return true
	return _since < 0.7 and holding_gun() and String(Guns.spec(int(held().id)).get("gift", "")) == "run"

## has it just been fired, so that it still points where that shot went? (the body, seen from outside)
func levelled() -> bool:
	return _since < 0.6 and reload <= 0.0

## hanging on a ladder with a gun for two hands?
func hands_taken(spec: Dictionary) -> bool:
	return player.on_ladder and not player.on_ground and String(spec.get("gift", "")) != "run"

func fire(s: Dictionary, spec: Dictionary) -> void:
	if hands_taken(spec):
		var now := Time.get_ticks_msec()
		if now - _full_ms > 1500:
			Events.emit_event("toast", {"text": "Both hands are on the ladder · a Sidearm would do", "kind": "warn"})
		_full_ms = now
		cd = 0.3
		return
	if Guns.mag_of(s) <= 0 or Guns.step_of(s) == 2:
		_sfx("dryfire")
		cd = 0.3
		start_reload()
		if _filling: cd = 0.0      # (loaded by hand: they start at once)
		return
	if spec.has("lock"):
		if player.head_in_water:
			var now := Time.get_ticks_msec()
			if now - _full_ms > 1500: Events.emit_event("toast", {"text": "It doesn't fire under water", "kind": "warn"})
			_full_ms = now
			_sfx("dryfire")
			cd = 0.3
			return
		# the flint falls and the pan flashes; the shot is a moment behind
		lit = float(spec.lock)
		struck += 1
		pan = 0.09
		cd = lit
		inspect = 0.0
		_sfx("flint_strike")
		if player.view_mode != 0 and mobs != null and mobs.fx != null:
			var right := Vector3(cos(player.yaw), 0, -sin(player.yaw))
			mobs.fx.muzzle_smoke(player.eye_position() + player.look_dir() * 0.55 + right * 0.30 + Vector3(0, -0.2, 0), Vector3.UP, _shade(player.eye_position()))
		return
	_go_off(s, spec)

## the shot itself
func _go_off(s: Dictionary, spec: Dictionary) -> void:
	# (only the powder in the pan has burnt: the ball is still in it)
	if spec.has("lock") and (dice if dice >= 0.0 else randf()) < float(spec.jam):
		s.jam = true
		_told = false
		cd = 0.35
		_sfx("flint_fizz")
		inv.changed()
		return
	s.mag = Guns.mag_of(s) - 1
	cd = float(spec.rate)
	_away = float(spec.get("away", 0.0))
	inspect = 0.0
	if spec.get("pump", false):
		pump = PUMP_TIME
		racking = false
		_hull = true
	var d := player.look_dir()
	var eye := player.eye_position()
	var gift := String(spec.get("gift", ""))
	var steady_run := gift == "run" and (player.sprinting or player.on_ladder)
	if gift != "run": player.hands_full = maxf(0.45, cd)
	var moving := Vector2(player.vel.x, player.vel.z).length() > 1.0 and not steady_run
	var cone := spread * (1.0 - ads * (0.85 if Guns.has_att(s, "scope") else 0.65)) * (1.0 if player.on_ground or steady_run and player.on_ladder else 2.2) * (1.35 if moving else 1.0) * (0.8 if Guns.has_att(s, "grip") else 1.0)
	if spec.has("aimSpread"):
		# hopeless from the hip, and dead on once it's up and you stand still
		cone = lerpf(spread, float(spec.aimSpread), ads)
		if moving or not player.on_ground:
			cone += float(spec.get("sway", 0.0)) * (1.0 if player.on_ground else 2.2)
	cone *= lerpf(1.0, 0.5, rested)
	if gift == "focus": cone *= lerpf(1.0, Guns.FOCUS_BEST, float(_focus) / Guns.FOCUS_HITS)
	if gift == "quick":
		if _quick_t > 0.0: cone = 0.0
		_quick_t = 0.0
		_quick_wait = Guns.QUICK_AGAIN
	var shot := Bullets.Shot.new(self, spec, player.position)
	var side := _muzzle(d)
	# (told before the ball flies: up close it lands at once, and a friend's game has to hear of the shot before the hit)
	if gift == "smoke" and mobs != null and mobs.smoke != null:
		var at := eye + side + d * 0.5
		mobs.smoke.put(at, d)
		Events.emit_event("gun_smoke", {"at": at, "smoke": d})
	for k in int(spec.get("pellets", 1)):
		# a random direction inside the spread cone
		var a := randf() * TAU
		var r := sqrt(randf()) * cone
		var u := Vector3(-d.z, 0, d.x).normalized()
		var v := u.cross(d)
		var dir := (d + u * cos(a) * r + v * sin(a) * r).normalized()
		if mobs != null: mobs.bullets.loose(eye, dir, shot, side)
	if mobs != null: mobs.bullets.off(shot)
	var steady := 0.55 if Guns.has_att(s, "grip") else 1.0
	var quiet := Guns.has_att(s, "muzzle")
	spread += float(spec.get("spreadAdd", 0.0)) * steady
	# the view is thrown up, the first shot of a burst hardest, and sideways by the gun's own fixed row
	var soft := steady * (1.0 - ads * 0.4) * lerpf(1.0, 0.35, rested)
	var row: Array = spec.drift
	_push += Vector2(float(row[_burst % row.size()]), float(spec.recoil) * (float(spec.kick.first) if _burst == 0 else 1.0)) * soft
	_burst += 1
	_since = 0.0
	kick = steady * lerpf(1.0, 0.5, rested)
	shots += 1
	flash = 0.0 if quiet else 0.06
	_sfx("gun_" + String(spec.kind), 0.4 if quiet else 1.0)
	if spec.get("bolt", false):
		s.step = 3
		# out in the open the shot comes back off the land; under a roof or in a cave there's only the room's own echo
		var open := world.approx_light(eye).x / 15.0
		if open > 0.3: _sfx("rifle_roll", open * (0.4 if quiet else 1.0))
	# now and then the case sticks, on any shot, the last one too; the long rifle's sticks at the bolt
	if not spec.has("lock") and (dice if dice >= 0.0 else randf()) < float(spec.get("jam", 0.0)):
		s.jam = true
		pump = 0.0      # (it sticks a little way back)
		_hull = false
		_told = false
		_sfx("slide", 0.5)
	_shell_fx(spec, eye, d)
	Events.emit_event("player_swing", {"gun": true})
	inv.changed()

## a casing flicked out to the right (not for the pump scattergun, nor a bolt gun, which keeps it) and a puff of smoke at the muzzle
func _shell_fx(spec: Dictionary, eye: Vector3, d: Vector3) -> void:
	if mobs == null or mobs.fx == null:
		return
	# in first person the casing and smoke come out of the gun you see (player_view.gd); these world-space ones
	# are for the views from behind and in front
	if player.view_mode == 0:
		return
	var right := Vector3(cos(player.yaw), 0, -sin(player.yaw))
	var shade := _shade(eye)
	if not spec.get("pump", false) and not spec.has("work") and not Guns.jammed(held()):
		_spent_case(eye)
	# at the gun's muzzle (lower right of the view), not on the crosshair
	mobs.fx.muzzle_smoke(eye + d * 0.95 + right * 0.28 + Vector3(0, -0.28, 0), d, shade)

## from your eye to the muzzle you see, where a round's streak seems to come from
func _muzzle(d: Vector3) -> Vector3:
	var right := Vector3(cos(player.yaw), 0, -sin(player.yaw))
	var up := right.cross(d)
	return (right * 0.16 - up * 0.13) * (1.0 - ads) if player.view_mode == 0 else right * 0.28 - up * 0.28

func _spent_case(eye: Vector3) -> void:
	if mobs == null or mobs.fx == null or player.view_mode == 0:
		return
	var right := Vector3(cos(player.yaw), 0, -sin(player.yaw))
	var d := player.look_dir()
	mobs.fx.casing(eye + Vector3(d.x, 0, d.z) * 0.5 + right * 0.25 + Vector3(0, -0.2, 0), right, _shade(eye))

func _shade(eye: Vector3) -> float:
	var l := world.approx_light(eye)
	return clampf(maxf(l.x / 15.0 * (0.15 + 0.85 * Game.daylight), l.y / 15.0), 0.15, 1.0)

# what a round does as it lands (bullets.gd says when)
func hits_mob(m: Mob, hp: Vector3, flown: float, shot: Bullets.Shot) -> void:
	var spec := shot.spec
	var boss: bool = bool(m.def.get("boss", false))
	var head: bool = not boss and hp.y > m.body.pos.y + m.body.height * 0.78
	var dmg := float(spec.dmg) * (2.0 if head else 1.0) * Guns.left_at(spec, flown)
	mobs.hit(m, dmg, shot.from, false, float(spec.get("push", 2.0)))
	Events.emit_event("vfx_burst", {"pos": hp, "tile": Blocks.tex[45 * 4], "n": 8 if head else 4})
	_sfx("headshot" if head else "hitmark", 0.5)

func hits_block(hit: Dictionary, at: Vector3) -> void:
	Events.emit_event("vfx_burst", {"pos": at, "tile": Blocks.tex[int(hit.id) * 4 + 1], "n": 5})
	if int(hit.id) == Blocks.GLASS or int(hit.id) == Blocks.SKYGLASS or int(hit.id) == Blocks.ICE:
		interaction.remove_block_at(hit.pos, false)
		Events.emit_event("sfx", {"name": "break", "mat": "glass", "pos": at})

## what the gun's own gift makes of a shot that struck these (creature -> how many times)
func give(shot: Bullets.Shot) -> void:
	var gift := String(shot.spec.get("gift", ""))
	var struck := shot.struck
	for m in struck.keys(): if not is_instance_valid(m): struck.erase(m)
	if struck.is_empty(): return
	if gift == "focus":
		var m: Mob = struck.keys()[0]
		if m != _focus_on: _focus = 0
		_focus_on = m
		_focus = mini(_focus + 1, Guns.FOCUS_HITS)
		_focus_t = Guns.FOCUS_HOLDS
	elif gift == "throw":
		for m: Mob in struck:
			if struck[m] < Guns.THROW_PELLETS or shot.thrown.has(m) or not m.alive() or m.body.pos.distance_to(player.position) > Guns.THROW_REACH + m.body.half_w: continue
			shot.thrown.append(m)
			if not m.break_off(): continue
			var away := Vector2(m.body.pos.x - player.position.x, m.body.pos.z - player.position.z).normalized()
			if away == Vector2.ZERO: away = Vector2(-sin(player.yaw), -cos(player.yaw))
			m.kb = away * Guns.THROW_HARD * m.gives()
			mobs.fx.poof(m.body.pos, Vector3(m.body.half_w, 0.1, m.body.half_w), Color(0.55, 0.5, 0.42), clampf(m.sky, 0.2, 1.0))

# ── bow ──
func _update_bow(dt: float) -> void:
	_bow_cd -= dt
	if not holding_bow():
		draw = 0.0
		_drawing = false
		return
	if not Game.is_playing():
		# a screen opened or the player died mid-draw: let the string down without shooting
		if _drawing:
			_drawing = false
			player.zoom = 1.0
		draw = 0.0
		return
	var pressing := Input.is_action_pressed("use")
	if not pressing: _let_down = false
	if pressing and not _let_down and _bow_cd <= 0.0:
		if not _drawing:
			if not player.creative and inv.count(int(Data.item_ids.ARROW)) <= 0:
				Events.emit_event("toast", {"text": "You need arrows", "kind": "warn"})
				_bow_cd = 0.6
				return
			_drawing = true
			Events.emit_event("sfx", {"name": "bow_draw"})
		draw = minf(1.0, draw + dt / BOW_DRAW_TIME)
		player.zoom = lerpf(1.0, 0.9, draw) if player.view_mode == 0 else 1.0
	elif _drawing:
		_drawing = false
		player.zoom = 1.0
		if draw >= 0.15:
			shoot_bow(draw)
		draw = 0.0

var loosed := 0                 # arrows shot from the bow so far, for the hands (BowView)

## the string eased back without a shot
func let_down() -> void:
	_drawing = false
	_let_down = true
	draw = 0.0
	player.zoom = 1.0
	_sfx("cloth", 0.5)

func shoot_bow(power: float) -> void:
	if not player.creative:
		inv.take(int(Data.item_ids.ARROW), 1)
		interaction.wear_tool(1)
	var d := player.look_dir()
	var speed := 34.0 * (0.35 + 0.65 * power)
	if mobs != null:
		var a: Arrow = mobs.launch_arrow(player.eye_position() - Vector3(0, 0.1, 0) + d * 0.4, d * speed, "player", 6.0 * power)
		# seen off the string: in your own hands, or in the body's
		if a != null: a.from_bow(player.camera.global_basis * (Vector3(BowView.ANCHOR.x, BowView.ANCHOR.y + 0.1, 0.0) if player.view_mode == 0 else Vector3(-0.115, -0.27, 0.0)))
	_bow_cd = 0.25
	loosed += 1
	Events.emit_event("player_swing", {"bow": true})
	inv.changed()

# ── HUD ──
var _sent := ""
var _held_for := 0.0
var _hinted = null
## where a round is at the distances the scope is marked for ("marks"): below the middle, as parts of half the view's height
func scope_marks(s) -> Array:
	var wide := float(Settings.get_value("fov")) * scope_zoom(s)
	if _marks_for != [int(s.id), wide]:
		var spec := Guns.spec(int(s.id))
		var half := tan(deg_to_rad(wide * 0.5))
		_marks = spec.marks.map(func(d): return snappedf(-Guns.fall_at(spec, float(d)).x / float(d) / half, 0.0001))
		_marks_for = [int(s.id), wide]
	return _marks
var _marks: Array = []
var _marks_for: Array = []

func _announce() -> void:
	var s = held()
	if not is_same(s, _hinted):
		_hinted = s
		_held_for = 0.0
	_held_for += get_physics_process_delta_time()
	var d := {"visible": false}
	if Guns.is_gun(s):
		d = {"visible": true, "mag": Guns.mag_of(s), "cap": Guns.mag_cap(s), "reserve": inv.count(Guns.ammo_id(s)) if not player.creative else -1,
			"reloading": progress(), "name": Data.name_of(Guns.ammo_id(s)), "jammed": Guns.jammed(s), "lock": Guns.spec(int(s.id)).has("lock"), "focus": Guns.FOCUS_HITS if _quick_t > 0.0 else _focus}
		if reload <= 0.0 and Guns.step_of(s) > 0 and Guns.spec(int(s.id)).has("lock"):
			d.reloading = _loaded_so_far(Guns.spec(int(s.id)), Guns.step_of(s))
			d.waiting = true
		elif reload <= 0.0 and Guns.step_of(s) > 0 and not Guns.spec(int(s.id)).has("work"):      # left halfway: the bar waits where it stopped
			d.reloading = float(Guns.spec(int(s.id)).steps["out" if Guns.step_of(s) == 1 else "in"])
			d.waiting = true
	elif holding_bow():
		d = {"visible": true, "bow": true, "reserve": inv.count(int(Data.item_ids.ARROW)) if not player.creative else -1, "draw": draw}
	elif interaction.angling != null and interaction.angling.holding():
		d = interaction.angling.hud()
	d.scope = ads if (Guns.is_gun(s) and Guns.has_att(s, "scope") and player.view_mode == 0) else 0.0
	if d.scope > 0.0:
		d.scope_style = scope_style(s)
		if Guns.spec(int(s.id)).has("marks"): d.scope_marks = scope_marks(s)
	# what the gun's other button does, for a few seconds after you take it up
	d.hint = bool(d.visible) and Game.is_playing() and _held_for < 5.0
	var key := str(d)
	if key != _sent:
		_sent = key
		Events.emit_event("hud_ammo", d)
