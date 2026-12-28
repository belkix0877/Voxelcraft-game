class_name Weapons
extends Node
## Guns and the bow, ported from the web version (17_game.js: updateGun, fireGun, hitscan, startReload).
##   Guns: click to fire (hold for the repeater), right-click to aim down the sights (zooms; a scope zooms
##   further and tightens aim), R to reload (magazines swap in one go with mag-out / mag-in sounds; the
##   scattergun loads shell by shell and a shot cuts the reload short), V to inspect. Shots are hitscan
##   within a spread cone that widens as you fire and when moving or in the air; headshots do double.
##   Attachments: scope, extended magazine (+50%), suppressor (quiet, no flash), foregrip (less recoil).
##   Bow: hold right-click to draw, release to shoot an arrow (a full draw = the web version's shot).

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
var reload_stage := 0
var inspect := 0.0
var ads := 0.0                # 0 hip .. 1 aimed
var kick := 0.0               # visual recoil, decays
var spread := 0.0
var flash := 0.0
var pump := 0.0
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
		start_reload()
	if event.is_action_pressed("inspect") and holding_gun() and reload <= 0.0:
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
	if Guns.mag_of(s) >= Guns.mag_cap(s):
		return
	if not player.creative and inv.count(Guns.ammo_id(s)) <= 0:
		# once per trigger pull, not every dry click while it's held (QA: 7 toasts in 2 s)
		var now := Time.get_ticks_msec()
		if now - _no_ammo_ms > 1500:
			Events.emit_event("toast", {"text": "No %s" % Data.name_of(Guns.ammo_id(s)).to_lower(), "kind": "warn"})
		_no_ammo_ms = now
		return
	inspect = 0.0
	reload_dur = float(spec.reload)
	reload = reload_dur
	reload_stage = 0
	if spec.get("shells", false):
		_sfx("pump", 0.2)

func _update_gun(dt: float) -> void:
	flash = maxf(0.0, flash - dt)
	_flash_light.light_energy = 2.5 if flash > 0.0 else 0.0
	kick *= exp(-dt * 11.0)
	cd -= dt
	pump = maxf(0.0, pump - dt)
	var s = held()
	if not Guns.is_gun(s):
		ads = 0.0
		reload = 0.0
		inspect = 0.0
		_last_id = 0
		_last_stack = null
		_trigger = false
		player.zoom = 1.0
		return
	var spec := Guns.spec(int(s.id))
	if _last_id != int(s.id) or not is_same(s, _last_stack):
		_last_id = int(s.id)
		_last_stack = s
		reload = 0.0
		inspect = 0.0
		cd = 0.35
		spread = float(spec.spread)
	var aiming := Input.is_action_pressed("use") and Game.is_playing() and reload <= 0.0 and not player.sprinting
	ads += ((1.0 if aiming else 0.0) - ads) * minf(1.0, dt * 12.0)
	# the sights zoom only in first person; seen from behind or in front you just see the character aim
	player.zoom = lerpf(1.0, scope_zoom(s), ads) if player.view_mode == 0 else 1.0
	spread = maxf(float(spec.spread), spread - dt * maxf(float(spec.spread), 0.02) * 5.0)
	if inspect > 0.0:
		inspect -= dt
	if reload > 0.0:
		# tube-fed guns load shell by shell (and a shot cuts it short); magazines swap in one go
		if spec.get("shells", false) and _trigger and Guns.mag_of(s) > 0:
			reload = 0.0
		else:
			reload -= dt
			var prog := 1.0 - reload / reload_dur
			if not spec.get("shells", false):
				if reload_stage == 0 and prog > 0.2: reload_stage = 1; _sfx("magout")
				if reload_stage == 1 and prog > 0.68: reload_stage = 2; _sfx("magin")
				if reload_stage == 2 and prog > 0.88: reload_stage = 3; _sfx("slide", 0.6)
			if reload <= 0.0:
				_finish_reload(s, spec)
			_trigger = false
			return
	var pull := Input.is_action_pressed("attack") if spec.get("auto", false) else _trigger
	if Game.is_playing() and pull and cd <= 0.0:
		fire(s, spec)
	_trigger = false

## how far the sights zoom: iron sights a little, the rifle scope a lot; a scope on the sidearm is a small reflex sight
## (low zoom, see-through, no dark ring)
static func scope_zoom(s) -> float:
	if not Guns.has_att(s, "scope"):
		return 0.78
	return 0.62 if scope_style(s) == "reflex" else 0.45

## "scope" (the long guns: a magnified view in a dark ring) or "reflex" (the sidearm: a dot in a thin ring)
static func scope_style(s) -> String:
	return "reflex" if String(Guns.spec(int(s.id)).get("kind", "")) == "sidearm" else "scope"

func _finish_reload(s: Dictionary, spec: Dictionary) -> void:
	var ammo := Guns.ammo_id(s)
	var need := Guns.mag_cap(s) - Guns.mag_of(s)
	var have := need if player.creative else inv.count(ammo)
	if spec.get("shells", false):
		if have > 0:
			if not player.creative: inv.take(ammo, 1)
			s.mag = Guns.mag_of(s) + 1
			_sfx("shell", 0.7)
		if Guns.mag_of(s) < Guns.mag_cap(s) and (player.creative or inv.count(ammo) > 0):
			reload = reload_dur
		else:
			_sfx("pump", 0.4)
			pump = 0.5
	else:
		var n := mini(need, have)
		if not player.creative: inv.take(ammo, n)
		s.mag = Guns.mag_of(s) + n
	inv.changed()

func fire(s: Dictionary, spec: Dictionary) -> void:
	if Guns.mag_of(s) <= 0:
		_sfx("dryfire")
		cd = 0.3
		start_reload()
		return
	s.mag = Guns.mag_of(s) - 1
	cd = float(spec.rate)
	inspect = 0.0
	if spec.get("pump", false):
		pump = 0.55
	var d := player.look_dir()
	var eye := player.eye_position()
	var moving := Vector2(player.vel.x, player.vel.z).length() > 1.0
	var cone := spread * (1.0 - ads * (0.85 if Guns.has_att(s, "scope") else 0.65)) * (1.0 if player.on_ground else 2.2) * (1.35 if moving else 1.0) * (0.8 if Guns.has_att(s, "grip") else 1.0)
	for k in int(spec.get("pellets", 1)):
		# a random direction inside the spread cone
		var a := randf() * TAU
		var r := sqrt(randf()) * cone
		var u := Vector3(-d.z, 0, d.x).normalized()
		var v := u.cross(d)
		var dir := (d + u * cos(a) * r + v * sin(a) * r).normalized()
		hitscan(eye, dir, spec)
	var steady := 0.55 if Guns.has_att(s, "grip") else 1.0
	var quiet := Guns.has_att(s, "muzzle")
	spread += float(spec.get("spreadAdd", 0.0)) * steady
	player.pitch = clampf(player.pitch + float(spec.recoil) * steady * (1.0 - ads * 0.4), -1.55, 1.55)
	player.yaw += (randf() - 0.5) * float(spec.recoil) * steady * 0.6
	kick = steady
	flash = 0.0 if quiet else 0.06
	_sfx("gun_" + String(spec.kind), 0.4 if quiet else 1.0)
	_shell_fx(spec, eye, d)
	Events.emit_event("player_swing", {"gun": true})
	inv.changed()

## a casing flicked out to the right (not for the pump scattergun) and a puff of smoke at the muzzle
func _shell_fx(spec: Dictionary, eye: Vector3, d: Vector3) -> void:
	if mobs == null or mobs.fx == null:
		return
	# in first person the casing and smoke come out of the gun you see (player_view.gd); these world-space ones
	# are for the views from behind and in front
	if player.view_mode == 0:
		return
	var right := Vector3(cos(player.yaw), 0, -sin(player.yaw))
	var l := world.approx_light(eye)
	var shade: float = clampf(maxf(l.x / 15.0 * (0.15 + 0.85 * Game.daylight), l.y / 15.0), 0.15, 1.0)
	if not spec.get("pump", false):
		mobs.fx.casing(eye + Vector3(d.x, 0, d.z) * 0.5 + right * 0.25 + Vector3(0, -0.2, 0), right, shade)
	# at the gun's muzzle (lower right of the view), not on the crosshair
	mobs.fx.muzzle_smoke(eye + d * 0.95 + right * 0.28 + Vector3(0, -0.28, 0), d, shade)

func hitscan(eye: Vector3, d: Vector3, spec: Dictionary) -> void:
	var rng := 90.0
	var hit := world.raycast(eye, d, rng, false, true)   # bullets pass grass and flowers
	var bd: float = float(hit.dist) if not hit.is_empty() else rng
	var mh: Dictionary = mobs.raycast(eye, d, bd) if mobs != null else {}
	if not mh.is_empty():
		var m = mh.mob
		var t := float(mh.dist)
		var hp := eye + d * t
		var boss: bool = bool(m.def.get("boss", false))
		var head: bool = not boss and hp.y > m.body.pos.y + m.body.height * 0.78
		var dmg := float(spec.dmg) * (2.0 if head else 1.0) * (0.7 if t > 40.0 else 1.0)
		mobs.hit(m, dmg, player.position, false, float(spec.get("push", 2.0)))
		Events.emit_event("vfx_burst", {"pos": hp, "tile": Blocks.tex[45 * 4], "n": 8 if head else 4})
		_sfx("headshot" if head else "hitmark", 0.5)
	elif not hit.is_empty():
		var p: Vector3i = hit.pos
		var hp := eye + d * bd - d * 0.05
		Events.emit_event("vfx_burst", {"pos": hp, "tile": Blocks.tex[int(hit.id) * 4 + 1], "n": 5})
		if int(hit.id) == Blocks.GLASS or int(hit.id) == Blocks.SKYGLASS or int(hit.id) == Blocks.ICE:
			interaction.remove_block_at(p, false)
			Events.emit_event("sfx", {"name": "break", "mat": "glass", "pos": hp})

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
	if pressing and _bow_cd <= 0.0:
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

func shoot_bow(power: float) -> void:
	if not player.creative:
		inv.take(int(Data.item_ids.ARROW), 1)
		interaction.wear_tool(1)
	var d := player.look_dir()
	var speed := 34.0 * (0.35 + 0.65 * power)
	if mobs != null:
		mobs.launch_arrow(player.eye_position() - Vector3(0, 0.1, 0) + d * 0.4, d * speed, "player", 6.0 * power)
	_bow_cd = 0.25
	Events.emit_event("player_swing", {})
	inv.changed()

# ── HUD ──
var _sent := ""
func _announce() -> void:
	var s = held()
	var d := {"visible": false}
	if Guns.is_gun(s):
		d = {"visible": true, "mag": Guns.mag_of(s), "cap": Guns.mag_cap(s), "reserve": inv.count(Guns.ammo_id(s)) if not player.creative else -1,
			"reloading": (1.0 - reload / reload_dur) if reload > 0.0 else -1.0, "name": Data.name_of(Guns.ammo_id(s))}
	elif holding_bow():
		d = {"visible": true, "bow": true, "reserve": inv.count(int(Data.item_ids.ARROW)) if not player.creative else -1, "draw": draw}
	d.scope = ads if (Guns.is_gun(s) and Guns.has_att(s, "scope") and player.view_mode == 0) else 0.0
	if d.scope > 0.0:
		d.scope_style = scope_style(s)
	var key := str(d)
	if key != _sent:
		_sent = key
		Events.emit_event("hud_ammo", d)
