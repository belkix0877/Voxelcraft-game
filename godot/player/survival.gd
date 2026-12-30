class_name Survival
extends Node
## The player's body: health, hunger, exhaustion, regeneration, starvation, breath, fall damage, fire and
## lava, armor, eating, death and respawn. Rules ported from the web version (17_game.js) so it plays the same.
## Talks to the HUD only through Events (hud_vitals, player_hurt, player_died, toast, sfx).

const MAX_HEALTH := 20.0
const MAX_HUNGER := 20.0
const MAX_AIR := 10.0

var player: Player
var inv: Inventory
var health := MAX_HEALTH
var hunger := MAX_HUNGER
var exhaustion := 0.0
var air := MAX_AIR
var spawn_point := Vector3.ZERO     # feet position to respawn at (a bedroll moves it)
var bed_spawn := false              # spawn_point is a bedroll's (checked on respawn: it may be gone)
var world_spawn := Vector3.ZERO     # the world's own spawn, to fall back on
var last_death := {}                # {x, y, z} or {}
var dead := false
## set by Dimensions: returns true when it takes care of respawning (dying in another dimension sends you home)
var home_hook := Callable()
var away_hook := Callable()          # set by Dimensions: true in another dimension
var landing_hook := Callable()       # set by Dimensions: where you came in, if you get up there (friends are here), else INF
## set by EchoManager: echo_hook(cause, slots, armor) -> true when your death echo takes your belongings instead
## of them dropping; spare_hook(cause) -> true when a Second Wind charm turns a killing blow aside
var echo_hook := Callable()
var spare_hook := Callable()
## set by main: food_hook() -> true when a finished quest's reward with food in it waits in the journal
var food_hook := Callable()
var food_told := {}                 # what this world's player has been told about food: "heal", "half" -> true
var _low_told := false              # the warning before you starve: once each time you get that far
var _regen_t := 0.0
var _drown_t := 0.0
var _fire_t := 0.0
var _fire_dmg_t := 0.0
var _lava_t := 0.0
var _sent := ""                     # last vitals sent, so the HUD only hears about changes

func setup(p: Player, inventory: Inventory) -> void:
	player = p
	inv = inventory
	Events.on("player_landed", _on_landed)
	Events.on("player_damage", _on_damage_event)
	Events.on("respawn_requested", _on_respawn)
	send_vitals(true)

func _exit_tree() -> void:
	Events.off("player_landed", _on_landed)
	Events.off("player_damage", _on_damage_event)
	Events.off("respawn_requested", _on_respawn)

func creative() -> bool:
	return player != null and player.creative

func on_fire() -> bool:
	return _fire_t > 0.0

func _physics_process(dt: float) -> void:
	if player == null or dead or not Game.simulating() or Game.state == Game.State.DEAD:
		return
	var feet_id := player.world.get_block(floori(player.position.x), floori(player.position.y + 0.1), floori(player.position.z))
	var in_lava := feet_id == Blocks.LAVA
	var in_water := player.in_water and not in_lava
	# fire and lava
	if in_lava:
		_fire_t = 4.0
		_lava_t -= dt
		if _lava_t <= 0.0:
			_lava_t = 0.5
			damage(4, "The lava closed over you.")
			Events.emit_event("sfx", {"name": "fizz"})
	if in_water:
		_fire_t = 0.0
	if _fire_t > 0.0:
		_fire_t -= dt
		_fire_dmg_t -= dt
		if _fire_dmg_t <= 0.0 and not in_lava:
			_fire_dmg_t = 1.0
			damage(1, "The fire got the better of you.", {"wear": false})   # through your armour, as lava is; it used to cost the same in rags and in diamond
	if creative():
		air = max_air()
		send_vitals()
		return
	# hunger and regeneration
	var diff := Game.difficulty()
	var moving := Vector2(player.vel.x, player.vel.z).length() > 0.5 and (player.on_ground or player.in_water)
	if diff != "peaceful":
		var scale := 1.3 if diff == "hard" else (0.7 if diff == "easy" else 1.0)
		exhaustion += dt * (1.0 / 90.0 + (1.0 / 120.0 if moving else 0.0) + (1.0 / 14.0 if player.sprinting else 0.0)) * scale
	if exhaustion >= 1.0:
		exhaustion -= 1.0
		hunger = max(0.0, hunger - 1.0)
	_regen_t += dt
	if _regen_t >= (1.0 if diff == "peaceful" else 3.0):
		_regen_t = 0.0
		if (hunger >= HEALS_AT or diff == "peaceful") and health < MAX_HEALTH:
			health = min(MAX_HEALTH, health + 1.0)
			exhaustion += 0.6
		elif hunger <= 0.0:
			var floor_hp := 0.0 if diff == "hard" else (1.0 if diff == "normal" else 10.0)
			if health > floor_hp:
				damage(1, "You went hungry for too long.", {"raw": true})
	if diff != "peaceful":
		_tell_about_food()
	# breath
	air = minf(air, max_air())      # a piece of Mireplate taken off
	if player.head_in_water and player.world.get_block(floori(player.position.x), floori(player.eye_position().y), floori(player.position.z)) == Blocks.WATER:
		air -= dt
		if air <= 0.0:
			air = 0.0
			_drown_t += dt
			if _drown_t >= 1.0:
				_drown_t = 0.0
				damage(2, "You ran out of air.", {"raw": true})
	else:
		air = minf(max_air(), air + dt * 4.0)
		_drown_t = 0.0
	send_vitals()

const HEALS_AT := 18.0               # below this you don't heal
const STARVING_AT := 4.0

## A newcomer learns about food when it matters: hurt and no longer healing (once in a world), half empty (once), and
## before they starve (each time). It says what they can do about it now: eat what they carry, claim it, or hunt.
func _tell_about_food() -> void:
	if hunger >= 10.0: _low_told = false
	if hunger <= STARVING_AT:
		if not _low_told:
			_low_told = true
			food_told["heal"] = true
			food_told["half"] = true
			_say_food("You're about to starve")
	elif hunger <= 10.0 and not food_told.has("half"):
		food_told["heal"] = true
		food_told["half"] = true
		_say_food("You're getting hungry")
	elif hunger < HEALS_AT and health < MAX_HEALTH and not food_told.has("heal"):
		food_told["heal"] = true
		_say_food("You're too hungry to heal")

func _say_food(what: String) -> void:
	var id := 0
	if inv != null:
		for s in inv.slots:
			if s != null and Items.food_of(int(s.id)) > Items.food_of(id): id = int(s.id)
	var how := "Pigs, cows and sheep are food"
	if id > 0: how = "Hold {use} with %s in your hand to eat" % Data.name_of(id)
	elif food_hook.is_valid() and bool(food_hook.call()): how = "There's food waiting in your {journal} Journal"
	var d := {"text": "%s · %s" % [what, how], "kind": "warn"}
	if id > 0: d.icon = id
	Events.emit_event("toast", d)

func _on_landed(d: Dictionary) -> void:
	var fall := float(d.get("fall", 0.0))
	if fall > player.pf("safeFall", 3.5) and not player.in_water and not player.flying:
		damage(floorf(fall - 3.0), "That was too far to fall.", {"raw": true})

func _on_damage_event(d: Dictionary) -> void:
	var opts := {"raw": bool(d.get("raw", false))}
	if d.has("from"):
		opts.from = d.from
	# imps, the Tyrant and fireballs set you alight (seconds)
	if d.has("fire") and not creative() and not dead:
		_fire_t = maxf(_fire_t, float(d.fire))
	# the Mire Warden's light and grip take your breath (seconds of it)
	if d.has("air") and not creative() and not dead:
		air = maxf(0.0, air - float(d.air))
	damage(float(d.get("amount", 0.0)), String(d.get("cause", "You died.")), opts)
	_thorns(d.get("mob"))

## Thornhide (armour material 4): a creature that strikes you in melee takes THORNS_PER_PIECE back for each piece
const THORNS_MAT := 4
const THORNS_PER_PIECE := 0.5

func _thorns(mob) -> void:
	if mob == null or not is_instance_valid(mob) or not (mob is Mob) or not mob.alive() or creative() or inv == null:
		return
	var n := inv.armor_pieces(THORNS_MAT)
	if n > 0 and mob.manager != null:
		mob.manager.thorns_blow(mob, THORNS_PER_PIECE * n)

## the share of a hit that gets through armor: 4% less per point up to a full diamond set (20 points, 80%),
## then 2% per point above that, so a full aetherite set (24) absorbs 88%
static func armor_factor(pts: int) -> float:
	return 1.0 - (mini(pts, 20) * 0.04 + clampi(pts - 20, 0, 4) * 0.02)

## takes damage; armor (unless raw) absorbs it (armor_factor) and wears by 1. opts: raw, from (knockback source)
func damage(amount: float, cause: String, opts := {}) -> void:
	if creative() or dead or amount <= 0.0 or Game.state == Game.State.DEAD:
		return
	if not opts.get("raw", false):
		var pts := inv.armor_points()
		amount *= armor_factor(pts)
		if pts > 0 and opts.get("wear", true):
			for i in 4:
				var s = inv.armor[i]
				if s == null or not s.has("dur"): continue
				s.dur = int(s.dur) - 1
				if int(s.dur) <= 0:
					Events.emit_event("toast", {"text": "%s broke" % Data.name_of(int(s.id)), "kind": "warn"})
					inv.armor[i] = null
			inv.changed()
	if opts.has("from"):
		var away: Vector3 = player.position - (opts.from as Vector3)
		away.y = 0.0
		if away.length() > 0.01:
			player.knockback(away.normalized() * 7.0, 5.5)
	health = max(0.0, health - amount)
	exhaustion += 0.1
	if health <= 0.0 and spare_hook.is_valid() and bool(spare_hook.call(cause)):
		health = 2.0
	Events.emit_event("player_hurt", {"amount": amount, "cause": cause})
	Events.emit_event("sfx", {"name": "hurt"})
	send_vitals(true)
	if health <= 0.0:
		die(cause)

func eat(stack: Dictionary) -> bool:
	var food := Items.food_of(int(stack.id))
	if food <= 0 or hunger >= MAX_HUNGER or creative():
		return false
	hunger = min(MAX_HUNGER, hunger + food)
	Events.emit_event("sfx", {"name": "eat"})
	send_vitals(true)
	return true

func die(cause: String) -> void:
	dead = true
	var at := Vector3i(floori(player.position.x), floori(player.position.y), floori(player.position.z))
	last_death = {"x": at.x, "y": at.y, "z": at.z}
	var keep := Game.keep_inventory() or creative()
	if not keep and Game.state == Game.State.INVENTORY:
		# close the open screen first: the cursor and crafting grid go back into the inventory, then drop with it
		Game.set_state(Game.State.PLAYING)
	elif Game.state == Game.State.PAUSED: Game.set_state(Game.State.PLAYING)      # (with friends here the world goes on behind the pause menu)
	var echoed := not keep and echo_hook.is_valid() and bool(echo_hook.call(cause, inv.slots.duplicate(true), inv.armor.duplicate(true)))
	if echoed:
		inv.clear()   # your death echo carries them now
		inv.changed()
	var empty := not keep and not echoed and (inv.slots + inv.armor).all(func(s) -> bool: return s == null)
	if not keep and not echoed:
		_scatter()
	_fire_t = 0.0
	Events.emit_event("sfx", {"name": "death"})
	Game.set_state(Game.State.DEAD)
	# (lost: you fell past the bottom of the Skyreach, where nothing lands: Drops lets it go)
	# (empty: there was nothing on you; first_nights: killed by night without a bedroll to your name)
	Events.emit_event("player_died", {"cause": cause, "at": at, "kept": keep, "echo": echoed, "empty": empty, "lost": not keep and not echoed and not EchoManager.has_ground(player.world, player.position),
		"wake": wake_text(), "first_nights": not bed_spawn and Game.daylight < 0.5})

## everything you carried falls where you do
func _scatter() -> void:
	for s in inv.slots + inv.armor:
		if s == null: continue
		var d := {"id": int(s.id), "count": int(s.count), "pos": player.position + Vector3(0, 0.5, 0),
			"vel": Vector3(randf_range(-3, 3), randf_range(2, 5), randf_range(-3, 3))}
		if s.has("dur"): d.dur = int(s.dur)
		d.stack = s.duplicate(true)   # keeps a gun's magazine and attachments
		Events.emit_event("spawn_drop", d)
	inv.clear()
	inv.changed()

## where getting up again takes you, for the death screen
func wake_text() -> String:
	var bed := bed_spawn and bed_ok()
	var place := "At your bedroll" if bed else "Where you first arrived"
	var gate: Vector3 = landing_hook.call() if landing_hook.is_valid() else Vector3.INF
	if gate.is_finite(): return "Where you all came in, %d blocks away" % roundi(gate.distance_to(player.position))
	if away_hook.is_valid() and away_hook.call():
		return place + ", back in the Overworld"
	var to := spawn_point if bed or not bed_spawn or world_spawn == Vector3.ZERO else world_spawn
	var far := roundi(Vector2(to.x - player.position.x, to.z - player.position.z).length())
	return place + (", %d blocks away" % far if far > 1 else "")

func _on_respawn(_d: Dictionary) -> void:
	if not dead:
		return
	respawn()

func respawn() -> void:
	dead = false
	health = MAX_HEALTH
	hunger = MAX_HUNGER
	air = max_air()
	exhaustion = 0.0
	_fire_t = 0.0
	var gate: Vector3 = landing_hook.call() if landing_hook.is_valid() else Vector3.INF
	if gate.is_finite():
		player.spawn_at(gate)
		send_vitals(true)
		Events.emit_event("got_up", {"pos": gate})
		Game.set_state(Game.State.PLAYING)
		return
	if home_hook.is_valid() and home_hook.call():
		send_vitals(true)
		return
	if not bed_ok():
		Events.emit_event("toast", {"text": "Your bedroll is gone or built over, so you're back where you first arrived.", "kind": "warn"})
		bed_spawn = false
		if world_spawn != Vector3.ZERO:
			spawn_point = world_spawn
	player.spawn_at(spawn_point)
	send_vitals(true)
	Events.emit_event("got_up", {"pos": spawn_point})
	Game.set_state(Game.State.PLAYING)

## false when the spawn point is a bedroll that has been broken or built over (true while its chunk isn't
## loaded: it can't be checked, and the world loads around you as you respawn)
func bed_ok() -> bool:
	if not bed_spawn or player == null or player.world == null:
		return true
	var w := player.world
	var x := floori(spawn_point.x)
	var y := floori(spawn_point.y)
	var z := floori(spawn_point.z)
	if not w.is_ready_at(x, z):
		return true
	return w.get_block(x, y - 1, z) == Blocks.BED and Blocks.solid[w.get_block(x, y, z)] == 0 and Blocks.solid[w.get_block(x, y + 1, z)] == 0

func send_vitals(force := false) -> void:
	var d := {"health": health, "hunger": hunger, "air": air, "max_air": max_air(), "armor": inv.armor_points() if inv else 0,
		"creative": creative(), "fire": _fire_t > 0.0}
	var key := "%d|%d|%d|%d|%s|%s" % [int(health * 2), int(hunger), int(ceil(air * 2)), d.armor, d.creative, d.fire]
	if force or key != _sent:
		_sent = key
		Events.emit_event("hud_vitals", d)

## seconds of breath: Mireplate holds more
func max_air() -> float:
	return MAX_AIR + WaterGear.breath(inv)

func to_dict() -> Dictionary:
	return {"health": health, "hunger": hunger, "exhaustion": exhaustion, "air": air,
		"spawn": WorldSave.v3(spawn_point), "bed_spawn": bed_spawn, "world_spawn": WorldSave.v3(world_spawn),
		"last_death": last_death, "fire": _fire_t, "food_told": food_told.keys()}

func load_dict(d: Dictionary) -> void:
	health = clampf(float(d.get("health", MAX_HEALTH)), 0.5, MAX_HEALTH)
	hunger = clampf(float(d.get("hunger", MAX_HUNGER)), 0.0, MAX_HUNGER)
	exhaustion = float(d.get("exhaustion", 0.0))
	air = clampf(float(d.get("air", MAX_AIR)), 0.0, MAX_AIR + 4.0 * WaterGear.BREATH_PIECE)
	spawn_point = WorldSave.to_v3(d.get("spawn"), spawn_point)
	bed_spawn = bool(d.get("bed_spawn", false))
	world_spawn = WorldSave.to_v3(d.get("world_spawn"), Vector3.ZERO if bed_spawn else spawn_point)
	last_death = d.get("last_death", {})
	_fire_t = float(d.get("fire", 0.0))
	food_told = {}
	for k in d.get("food_told", ["heal", "half"]):      # (a world from before the tips: its player knows)
		food_told[String(k)] = true
	send_vitals(true)
