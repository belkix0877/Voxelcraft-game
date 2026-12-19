class_name Mossling
extends Mob
## The Mossling: a shy, knee-high burrower with a mossy back that a player can befriend (companion C1).
## Wild: wanders forests and meadows, backs off from a player who runs at it or swings at it, and burrows
## away when hit. Crouch and hold out food and it comes closer; every food it takes builds trust, its
## favourite (one per Mossling, from the seed of its spawn) twice as much. At 100 trust it's yours.
## Befriended (one per world): food heals it, an empty hand toggles follow and stay. It follows 2-4 blocks
## behind, steps aside or swaps places when you walk into it, burrows up next to you when it falls far
## behind or gets stuck, and never takes damage or loses trust from your own hits, shots or arrows.
## It never despawns.
## Fighting (C2): it bites (5, a short lunge) a monster that hit you or that you hit, within 16 blocks, and the
## monster may strike back. It never goes for animals, villagers or a boss (it barks a warning instead, at most
## every 5 s). Downed, not dead: at 0 HP it digs in and is gone until the next morning, when it's back by your
## bed (or the world spawn) with half its health. The bond levels come in C3.

const MAX_TRUST := 100
const NAMES: Array[String] = ["Pip", "Moss", "Bramble", "Tuft", "Clover", "Fern", "Burr", "Sprout", "Pebble", "Hazel",
	"Thistle", "Nettle"]
const FAVOURITES: Array[String] = ["APPLE", "COOKED_PORK", "COOKED_MUTTON", "ROASTED_GLOWCAP", "SKYFRUIT"]
const REFUSED: Array[String] = ["FLESH"]      # rotten flesh: it sniffs and turns away
const STARTLE := 15                           # trust lost when you run at it or a monster hits you near it
const FOLLOW_NEAR := 2.2                      # stops this close when following
const FOLLOW_FAR := 4.0                       # starts walking again past this
const CATCH_UP := 40.0                        # burrows up beside you beyond this
const STUCK_TIME := 6.0                       # more than 6 blocks behind and no closer for this long: burrows up
const SHY_RANGE := 6.0
const LURE_RANGE := 9.0
const BITE := 5.0
const BITE_CD := 1.1
const GUARD_RANGE := 16.0                     # bites monsters this close to it (and to you)
const FRESH_MS := 8000                        # a monster that hit you, or that you hit, counts this long
const BARK_CD := 5.0

var trust := 0
var owned := false
var pet_name := ""
var following := true
var fav := ""                 # its favourite food's item key
var stay_at := Vector3.ZERO   # where it was told to stay
var startle_cd := 0.0
var _stuck_t := 0.0
var _best := INF              # closest it got to you since it last made progress
var _cue_t := 0.0             # time to the next "sniff" cue at its favourite
var _hop := 0.0               # the happy hop when befriended
var _tag: Label3D = null
var downed := false           # dug in after a fight: gone until the next morning
var _night_passed := false
var _last_tod := -1.0
var foe: Mob = null           # what it's biting
var _bark_cd := 0.0

func setup(t: String, d: Dictionary, w: VoxelWorld, m: MobManager) -> void:
	super.setup(t, d, w, m)
	fav = FAVOURITES[randi() % FAVOURITES.size()]
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.pixel_size = 0.006
	_tag.font_size = 40
	_tag.outline_size = 10
	_tag.position = Vector3(0, body.height + 0.45, 0)
	_tag.visible = false
	add_child(_tag)

# ── rules (pure, for the tests) ──
## trust a food gives: 20 to 35 by how filling it is, double for its favourite; 0 for what it won't eat
static func trust_gain(id: int, favourite_key: String) -> int:
	var food := Items.food_of(id)
	if food <= 0 or REFUSED.has(item_key(id)):
		return 0
	var g := clampi(14 + food * 2, 20, 35)
	return g * 2 if item_key(id) == favourite_key else g

## hit points a food heals once it's yours: twice the food value, double for the favourite
static func heal_of(id: int, favourite_key: String) -> float:
	var food := Items.food_of(id)
	if food <= 0 or REFUSED.has(item_key(id)):
		return 0.0
	return float(food * 2 * (2 if item_key(id) == favourite_key else 1))

static var _keys := {}

static func item_key(id: int) -> String:
	if _keys.is_empty():
		for k in Data.item_ids:
			_keys[int(Data.item_ids[k])] = String(k)
	return String(_keys.get(id, ""))

## a name from the list, the same for the same seed
static func name_for(seed_value: int) -> String:
	return NAMES[posmod(seed_value, NAMES.size())]

## the other befriended Mossling in this world, or null
func other_companion() -> Mob:
	if manager == null:
		return null
	for m in manager.mobs:
		if m != self and m.alive() and m.get("owned") == true:
			return m
	return null

## kept when far away (a befriended one never despawns)
func persistent() -> bool:
	return owned

## your own hits, shots and arrows never hurt a befriended Mossling
func player_hits_count() -> bool:
	return not owned

# ── using it (MobManager.companion_use) ──
## food in hand: feed (befriend, or heal once it's yours); empty hand: follow or stay. Returns
## {"handled": bool, "eat": bool} (eat: take one of the held food).
func use_by_player(stack, player_pos: Vector3) -> Dictionary:
	var id := int(stack.id) if stack != null else 0
	_face(player_pos)
	if id == 0:
		if not owned:
			return {"handled": false, "eat": false}
		following = not following
		if not following:
			stay_at = body.pos
		_say("%s follows you" % pet_name if following else "%s stays here" % pet_name)
		_chirp(1.0)
		return {"handled": true, "eat": false}
	if Items.food_of(id) <= 0:
		return {"handled": false, "eat": false}
	if owned:
		var heal := heal_of(id, fav)
		if heal <= 0.0 or hp >= max_hp:
			_sniff(item_key(id) == fav)
			return {"handled": true, "eat": false}
		hp = minf(max_hp, hp + heal)
		_munch(item_key(id) == fav)
		return {"handled": true, "eat": true}
	var g := trust_gain(id, fav)
	if g <= 0:
		_sniff(false)
		return {"handled": true, "eat": false}
	trust = mini(MAX_TRUST, trust + g)
	_munch(item_key(id) == fav)
	if item_key(id) == fav:
		Events.emit_event("toast", {"text": "The Mossling loves %s!" % Data.name_of(id)})
	if trust >= MAX_TRUST:
		befriend()
	return {"handled": true, "eat": true}

## trust full: yours, unless another Mossling already is (then this one just stays friendly)
func befriend() -> void:
	var other := other_companion()
	if other != null:
		trust = MAX_TRUST - 1
		_say("%s is already your companion" % String(other.get("pet_name")))
		return
	owned = true
	following = true
	panic = 0.0
	if pet_name == "":
		pet_name = name_for(int(body.pos.x) * 73856093 ^ int(body.pos.z) * 19349663)
	_hop = 1.0
	body.vel.y = 5.0
	_chirp(1.25)
	manager.sfx("chime", body.pos, 0.8)
	Events.emit_event("toast", {"text": "%s trusts you now · empty hand: follow or stay" % pet_name})
	Events.emit_event("mossling_befriended", {"name": pet_name, "mob": self})

## a monster hit you nearby, or you ran at it: a wild one trusts you less
func startle() -> void:
	if owned or startle_cd > 0.0:
		return
	startle_cd = 3.0
	trust = maxi(0, trust - STARTLE)
	panic = 2.5

## hit by the player while wild: it burrows away (dig puff, gone)
func burrow_away() -> void:
	_puff(body.pos)
	manager.sfx("dig_grass" if Audio.has_sound("dig_grass") else "pop", body.pos, 0.7)
	manager.remove(self)

# ── the brain ──
func think(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	startle_cd -= dt
	_hop = maxf(0.0, _hop - dt)
	move_off = 0.0
	chasing = false
	if owned:
		_think_owned(dt, c, to, dist)
	else:
		_think_wild(dt, c, to, dist)
	_update_tag(c, dist)

func _think_wild(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	var p := c.player
	var held := _held_id(c)
	var lure := p != null and p.sneaking and Items.food_of(held) > 0 and dist < LURE_RANGE
	# running at it: it backs off and trusts you a little less
	if p != null and dist < SHY_RANGE and p.sprinting and Vector2(p.vel.x, p.vel.z).length() > 3.0:
		var toward := Vector2(-to.x, -to.z).normalized().dot(Vector2(p.vel.x, p.vel.z).normalized())
		if toward > 0.6:
			startle()
	if panic > 0.0:
		set_state(State.FLEE)
		if ai_t <= 0.0:
			ai_t = 0.4
			target_yaw = atan2(-to.x, -to.z) + (randf() - 0.5) * 0.8
		walking = true
		looking = false
		return
	if lure:
		# comes up to sniff the food, stops a step away and watches you
		set_state(State.WANDER if dist > 1.6 else State.IDLE)
		target_yaw = atan2(to.x, to.z)
		walking = dist > 1.6
		looking = true
		look_at = c.eye
		_favourite_cue(dt, held)
		return
	if p != null and dist < 3.0 and not p.sneaking:
		# too close for comfort: edges away
		set_state(State.WANDER)
		target_yaw = atan2(-to.x, -to.z)
		walking = true
		looking = false
		return
	super.think(dt, c, to, dist)

func _think_owned(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	panic = 0.0
	_bark_cd -= dt
	var p := c.player
	looking = dist < 10.0
	look_at = c.eye
	_favourite_cue(dt, _held_id(c))
	foe = pick_foe(c)
	if foe != null:
		_fight(dt, c)
		return
	if not following:
		# stays put: turns to watch you, steps back onto its spot if pushed off
		var off := stay_at - body.pos
		walking = Vector2(off.x, off.z).length() > 0.8
		if walking:
			target_yaw = atan2(off.x, off.z)
		elif looking:
			target_yaw = atan2(to.x, to.z)
		set_state(State.WANDER if walking else State.IDLE)
		return
	if dist > CATCH_UP and absf(to.y) < 64.0:
		catch_up(c)
		return
	# never in the way: you walk into it and it steps aside, or swaps places in a 1-wide gap
	if p != null and dist < 1.3 and Vector2(p.vel.x, p.vel.z).length() > 1.0:
		var pv := Vector2(p.vel.x, p.vel.z).normalized()
		if pv.dot(Vector2(-to.x, -to.z).normalized()) > 0.4:
			if not _step_aside(c, pv):
				swap_with_player(c)
			return
	# follow at 2-4 blocks, a bit quicker when far behind
	if dist > FOLLOW_FAR or (walking and dist > FOLLOW_NEAR):
		walking = true
		target_yaw = atan2(to.x, to.z)
		set_state(State.WANDER)
	else:
		walking = false
		set_state(State.IDLE)
	# stuck (more than 6 behind and getting no closer): burrow up beside you
	if dist > 6.0:
		if dist < _best - 0.5:
			_best = dist
			_stuck_t = 0.0
		else:
			_stuck_t += dt
			if _stuck_t > STUCK_TIME:
				catch_up(c)
	else:
		_best = INF
		_stuck_t = 0.0

## the monster to bite: one that hit you or that you hit in the last few seconds, close to it and to you;
## never an animal, a villager or a boss (a boss gets a warning bark instead)
func pick_foe(c: Ctx) -> Mob:
	if manager == null:
		return null
	var now := Time.get_ticks_msec()
	var near_to := body.pos if following else stay_at
	var reach := GUARD_RANGE if following else 5.0
	var best: Mob = null
	for cand in [manager.last_attacker if now - manager.last_attacker_ms < FRESH_MS else null,
			manager.last_struck if now - manager.last_struck_ms < FRESH_MS else null, foe]:
		if cand == null or not is_instance_valid(cand) or not cand.alive() or not cand.hostile or cand == self:
			continue
		var m: Mob = cand
		if m.body.pos.distance_to(near_to) > reach or m.body.pos.distance_to(c.feet) > GUARD_RANGE + 4.0:
			continue
		if bool(m.def.get("boss", false)):
			if _bark_cd <= 0.0:
				bark()
			continue
		if best == null or m.body.pos.distance_squared_to(body.pos) < best.body.pos.distance_squared_to(body.pos):
			best = m
	return best

## runs at its foe and bites; the foe may strike back
func _fight(dt: float, c: Ctx) -> void:
	var d := foe.body.pos - body.pos
	var flat := Vector2(d.x, d.z).length()
	target_yaw = atan2(d.x, d.z)
	looking = true
	look_at = foe.eye_position()
	set_state(State.CHASE)
	var reach := 0.9 + body.half_w + foe.body.half_w
	walking = flat > reach - 0.3
	if flat < reach and absf(d.y) < 1.6 and attack_cd <= 0.0:
		attack_cd = BITE_CD
		attack_anim = 1.0
		kb = Vector2(d.x, d.z) / maxf(flat, 0.01) * 3.0
		manager.companion_bite(self, foe, BITE)
		_chirp(0.7, 0.5)
		# a monster it bites up close may strike back
		if is_instance_valid(foe) and foe.alive() and not bool(foe.def.get("ranged", false)) and foe.attack_cd <= 0.0 \
				and float(foe.def.get("dmg", 0)) > 0.0:
			foe.attack_cd = 1.0
			foe.attack_anim = 1.0
			take_hit(foe.damage_amount() * c.dmul, foe.body.pos)

## a monster's blow lands on it (your own never do); at 0 HP it's downed, not dead
func take_hit(amount: float, from: Vector3) -> void:
	if downed or amount <= 0.0:
		return
	hp -= amount
	hurt = 0.35
	var away := Vector2(body.pos.x - from.x, body.pos.z - from.z)
	away = away.normalized() if away.length_squared() > 1e-6 else Vector2(sin(yaw + PI), cos(yaw + PI))
	kb = away * 5.0
	body.vel.y = 4.0
	if manager != null:
		manager.sfx("pig_hurt", body.pos + Vector3(0, head_y, 0), 0.7, {"pitch": 1.6})
	if hp <= 0.0:
		go_down()

## digs in and is gone until the next morning (losing a pet for good is what makes players stop caring)
func go_down() -> void:
	downed = true
	hp = max_hp * 0.5
	foe = null
	walking = false
	body.vel = Vector3.ZERO
	kb = Vector2.ZERO
	_puff(body.pos)
	visible = false
	_last_tod = Game.time_of_day
	_night_passed = Game.time_of_day < 0.25   # downed after midnight: this morning is the next one
	Events.emit_event("toast", {"text": "%s is resting at home" % pet_name})

## called every tick while downed, near or far: back by your bed once a night has passed and it's morning
func tick_downed() -> void:
	var tod := Game.time_of_day
	if _last_tod >= 0.0 and tod < _last_tod - 0.3:
		_night_passed = true   # past midnight (or you slept)
	_last_tod = tod
	if _night_passed and tod >= 0.25 and tod < 0.6:
		come_back()

## morning: it's back beside your bed (or the world spawn), with half its health
func come_back() -> void:
	downed = false
	_night_passed = false
	visible = true
	hp = maxf(hp, max_hp * 0.5)
	var home: Vector3 = manager.home_point() if manager != null else body.pos
	var spot := home + Vector3(1.0, 0.0, 0.0)
	if body.world.is_ready_at(floori(spot.x), floori(spot.z)) and body.blocked_at(spot):
		spot = home
	place(spot)
	stay_at = spot
	Events.emit_event("toast", {"text": "%s is back by your bed" % pet_name})

## nothing to hit while it's dug in
func hit_boxes() -> Array:
	return [] if downed else super.hit_boxes()

## a warning bark (a boss, or later a trap): at most one every 5 s
func bark() -> void:
	_bark_cd = BARK_CD
	if manager != null:
		manager.sfx("pig", body.pos + Vector3(0, head_y, 0), 0.9, {"pitch": 0.75})

func _speed() -> float:
	var sp := super._speed()
	if owned and following and sp > 0.0:
		var d := Vector2(body.pos.x - manager.ctx.feet.x, body.pos.z - manager.ctx.feet.z).length()
		sp *= 1.0 + clampf((d - FOLLOW_FAR) / 6.0, 0.0, 0.9)
	return sp

## a sidestep to the left or right of your path, if there's room; false if not (a narrow spot)
func _step_aside(c: Ctx, pv: Vector2) -> bool:
	for side: float in [1.0, -1.0]:
		var perp := Vector2(-pv.y, pv.x) * side
		var dest := body.pos + Vector3(perp.x, 0, perp.y) * 1.1
		if not body.blocked_at(dest) and c.world.is_solid(floori(dest.x), floori(dest.y) - 1, floori(dest.z)):
			target_yaw = atan2(perp.x, perp.y)
			walking = true
			hold = 0.0
			set_state(State.WANDER)
			return true
	return false

## swaps places with the player in a 1-wide gap: hops to just behind them
func swap_with_player(c: Ctx) -> void:
	var p := c.player
	var back := -Vector2(p.vel.x, p.vel.z).normalized()
	for k: float in [1.2, 1.8, 0.9]:
		var dest := Vector3(p.position.x + back.x * k, p.position.y, p.position.z + back.y * k)
		if not body.blocked_at(dest) and c.world.is_solid(floori(dest.x), floori(dest.y) - 1, floori(dest.z)):
			place(dest)
			return

## burrows up out of the ground beside the player (hides the jump; follows you across long distances)
func catch_up(c: Ctx) -> bool:
	var f := c.feet
	for i in 12:
		var a := float(i) / 12.0 * TAU + randf() * 0.3
		var r := 1.8 + float(i % 3) * 0.7
		var x := floori(f.x + sin(a) * r)
		var z := floori(f.z + cos(a) * r)
		if not c.world.is_ready_at(x, z):
			continue
		for dy: int in [0, 1, -1, 2, -2]:
			var y := floori(f.y) + dy
			var dest := Vector3(x + 0.5, y, z + 0.5)
			if c.world.is_solid(x, y - 1, z) and not body.blocked_at(dest) and not _hazard_at(c.world, x, y, z):
				_puff(body.pos)
				place(dest)
				body.vel = Vector3(0, 4.0, 0)
				_puff(dest)
				_stuck_t = 0.0
				_best = INF
				return true
	return false

static func _hazard_at(world: VoxelWorld, x: int, y: int, z: int) -> bool:
	for id: int in [world.get_block(x, y - 1, z), world.get_block(x, y, z)]:
		if id == Blocks.LAVA or Blocks.model[id] == Blocks.M_LIQUID:
			return true
	return false

## lava or the void never take a befriended one: it burrows up beside you instead
func _hazards(dt: float, c: Ctx) -> void:
	if owned and (body.liquid_id == Blocks.LAVA or body.pos.y < 2.0):
		hp = maxf(hp, 1.0)
		if not catch_up(c):
			place(c.feet + Vector3(0, 0.5, 0))
		return
	super._hazards(dt, c)

func _sounds(dt: float, dist: float) -> void:
	sound_t -= dt
	if sound_t <= 0.0:
		sound_t = 8.0 + randf() * 16.0
		if dist < 24.0:
			_chirp(0.9 + randf() * 0.3, 0.45)

# ── little things that show what it's thinking ──
func _held_id(c: Ctx) -> int:
	if c.player == null or manager == null:
		return 0
	return manager.held_id()

## a sniff and a heart puff when you hold its favourite near it (before you feed it)
func _favourite_cue(dt: float, held: int) -> void:
	_cue_t -= dt
	if held <= 0 or item_key(held) != fav or _cue_t > 0.0:
		return
	_cue_t = 1.6
	if manager != null and manager.fx != null:
		manager.fx.poof(body.pos + Vector3(0, body.height + 0.1, 0), Vector3(0.15, 0.1, 0.15), Color(0.95, 0.45, 0.6), 1.0, 4)

## over its head: its trust while you hold food near a wild one; its name and "staying" while it stays
func _update_tag(c: Ctx, dist: float) -> void:
	if _tag == null:
		return
	var text := ""
	if not owned and dist < LURE_RANGE and Items.food_of(_held_id(c)) > 0:
		text = "Trust %d%%" % trust
	elif owned and not following and dist < 64.0:
		text = "%s · staying" % pet_name
	elif owned and dist < 8.0 and c.player != null and c.player.sneaking:
		text = pet_name
	_tag.visible = text != ""
	if _tag.text != text:
		_tag.text = text

func _face(p: Vector3) -> void:
	target_yaw = atan2(p.x - body.pos.x, p.z - body.pos.z)
	walking = false
	ai_t = 1.5

func _munch(fav_food: bool) -> void:
	manager.sfx("eat", body.pos + Vector3(0, head_y, 0), 0.7)
	if fav_food:
		manager.fx.poof(body.pos + Vector3(0, body.height + 0.1, 0), Vector3(0.2, 0.12, 0.2), Color(0.95, 0.45, 0.6), 1.0, 8)

func _sniff(fav_food: bool) -> void:
	_chirp(0.8, 0.4)
	if fav_food:
		_cue_t = 0.0

func _chirp(pitch: float, vol := 0.6) -> void:
	if manager != null:
		manager.sfx("pig", body.pos + Vector3(0, head_y, 0), vol, {"pitch": 1.7 * pitch})

func _say(text: String) -> void:
	Events.emit_event("toast", {"text": text})

func _puff(at: Vector3) -> void:
	if manager != null and manager.fx != null:
		manager.fx.poof(at + Vector3(0, 0.1, 0), Vector3(0.35, 0.2, 0.35), Color(0.45, 0.33, 0.22), 1.0, 14)

# ── saving ──
func save() -> Dictionary:
	var d := super.save()
	d.trust = trust
	d.fav = fav
	if owned:
		d.owned = true
		d.pet_name = pet_name
		d.following = following
		d.stay_at = [stay_at.x, stay_at.y, stay_at.z]
		if downed:
			d.downed = true
			d.night_passed = _night_passed
			d.last_tod = _last_tod
	return d

func restore(d: Dictionary) -> void:
	super.restore(d)
	trust = clampi(int(d.get("trust", 0)), 0, MAX_TRUST)
	var f := String(d.get("fav", fav))
	fav = f if FAVOURITES.has(f) else fav
	owned = bool(d.get("owned", false))
	pet_name = String(d.get("pet_name", ""))
	following = bool(d.get("following", true))
	var s = d.get("stay_at", null)
	stay_at = Vector3(float(s[0]), float(s[1]), float(s[2])) if s is Array and s.size() >= 3 else body.pos
	downed = owned and bool(d.get("downed", false))
	_night_passed = bool(d.get("night_passed", false))
	_last_tod = float(d.get("last_tod", -1.0))
	visible = not downed
