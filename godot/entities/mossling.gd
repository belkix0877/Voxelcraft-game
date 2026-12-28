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
## bed (or the world spawn) with half its health.
## Bond levels (C3), from time together (following you) and fights won: bond 2 (about 30 minutes) it
## fetches drops within 6 blocks and flicks them to you (not in a fight, not fresh drops, never arrows), and
## carries a 9-slot pouch (crouch + empty hand); bond 3 (about five days) it digs up a small find once a day
## and, in a Barrow, growls and stops at a pressure plate or cracked floor near you.

const MAX_TRUST := 100
const NAMES: Array[String] = ["Pip", "Moss", "Bramble", "Tuft", "Clover", "Fern", "Burr", "Sprout", "Pebble", "Hazel",
	"Thistle", "Nettle"]
const FAVOURITES: Array[String] = ["APPLE", "COOKED_PORK", "COOKED_MUTTON", "ROASTED_GLOWCAP", "SKYFRUIT"]
const LITTLE_FISH: Array[String] = ["SANDLING", "SILVER_PERCH", "FROSTLING"]      # every one of them loves these, raw, besides its own favourite
const REFUSED: Array[String] = ["FLESH"]      # spoiled meat: it sniffs and turns away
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
const BOND_2 := 1800.0                        # seconds together (30 min, so the pouch lands in a first long
                                              # session: Mike's fun pass); fights won add FIGHT_BOND
const BOND_3 := 6000.0
const FIGHT_BOND := 120.0
const FETCH_RANGE := 6.0
const FETCH_FRESH := 3.0                      # drops younger than this are left alone (one you just threw)
const POUCH_SIZE := 9
const FINDS := [["SEEDS", 2, 4, 0.3], ["BONE_MEAL", 1, 3, 0.25], ["COAL", 1, 3, 0.2], ["IRON_DUST", 1, 2, 0.15],
	["GOLD_DUST", 1, 1, 0.07], ["AMBER", 1, 1, 0.03]]
const TRAP_KEYS := ["PRESSURE_PLATE", "CRACKED_BRICK"]

var trust := 0
var owned := false
var pet_name := ""
var following := true
var fav := ""                 # its favourite food's item key
var stay_at := Vector3.ZERO   # where it was told to stay
var startle_cd := 0.0
var _startled_t := 0.0        # shows "startled" next to its trust for a moment after it lost some
var _greeted := false         # chirped the first time you came within 20 blocks (so you notice it)
var _stuck_t := 0.0
var _best := INF              # closest it got to you since it last made progress
var _cue_t := 0.0             # time to the next "sniff" cue at its favourite
var _hop := 0.0               # the happy hop when befriended
var _tag: Label3D = null
var downed := false           # dug in after a fight: gone until the next morning
var _night_passed := false
var trip := {}                # out digging since you sent it (Burrows.plan), {} when it isn't; it's "downed" meanwhile: hidden
var limp := false             # came home hurt: no fighting or digging until it's fed up again
var _last_tod := -1.0
var foe: Mob = null           # what it's biting
var _bark_cd := 0.0
var bond_xp := 0.0
var pouch: Array = []         # 9 slots (null or a stack), opened like a chest
var _fetch = null             # the drop it's going for (a DropManager entry)
var _fetch_t := 0.0
var _scan_t := 0.0
var _find_ready := false      # a night has passed since its last find
var _find_tod := -1.0
var _growl_t := 0.0
var _growl_at := Vector3.ZERO
var _warned := {}             # trap block positions it already growled at
# its body language, read by FarmMoves (0 or 1; the model eases between them)
var pose_sit := 0.0
var pose_growl := 0.0
var pose_dig := 0.0
var pose_happy := 0.0
var pose_curious := 0.0       # head on one side: you hold something it likes
var pose_shy := 0.0
var pose_doze := 0.0          # asleep in the cold
var _cold := false            # it freezes where it is (looked at now and then)
var _cold_t := 0.0
var _puff_t := 0.0
const DOZE_AFTER := 9.0       # yours nods off when you have both stood this long in the cold
const WAKES := 2.6            # a wild one sleeps until you are this close, unless you creep or come running
var pose_toss := 0.0          # 1 .. 0 as it flicks a drop over to you
var _still := 0.0             # how long it has stood where it is
var _dig_t := 0.0             # digging up its daily find
var _dirt_t := 0.0
var pose_proud := 0.0
var pose_shame := 0.0
var pose_limp := 0.0
var pose_no := 0.0
var pose_point := 0.0
var pose_sink := 0.0          # 0 on the ground .. 1 under it
var shake_off := false        # FarmMoves: shake the dirt off now
var _act := ""                # what it's busy with on a burrow trip: "leave", "rise", "proud", "ashamed" or "no"
var _act_t := 0.0             # how long already
var _act_n := 0               # puffs and hops made so far
var _tale := ""               # what it does once it's up: "proud" or "ashamed"
var _scrap_shown: Node3D = null
var _goal = null              # the buried room it smells (the middle of its floor), or null
var _goal_t := 0.0
var _told := Vector3.INF      # the room it has already told you about...
var _dug := Vector3.INF       # ...and dug over
var _hold_t := 0.0            # stands and points for this long yet
var _walk_t := 0.0            # until it stops to point again
var _lost_t := 0.0            # walking and getting nowhere
var _here_t := 0.0            # over the spot: it digs, looks at you, and digs again
var _pointing := false
const LEAD := 5.5             # so far ahead of you it waits, pointing
const LEAD_MOST := 10.0       # further apart than this it comes back to you first
const LEAVE_TIME := 1.7       # spins and digs itself in
const RISE_TIME := 0.9        # up it comes, and shakes itself
const TALE_TIME := 3.4        # shows you how it went
const NO_TIME := 0.9
const HOME_RANGE := 20.0      # it comes up when you're this close to your bed, so you see it
const EARTH_BROWN := Color(0.42, 0.3, 0.2)
const SIT_AFTER := 4.0        # it sits down beside you when you've both stood this long
const DIG_TIME := 1.6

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
## its own favourite, or a little fish
static func loves(id: int, favourite_key: String) -> bool:
	return item_key(id) == favourite_key or LITTLE_FISH.has(item_key(id))

## trust a food gives: 20 to 35 by how filling it is, double for its favourite; 0 for what it won't eat
static func trust_gain(id: int, favourite_key: String) -> int:
	var food := Items.food_of(id)
	if food <= 0 or REFUSED.has(item_key(id)):
		return 0
	var g := clampi(14 + food * 2, 20, 35)
	return g * 2 if loves(id, favourite_key) else g

## hit points a food heals once it's yours: twice the food value, double for the favourite
static func heal_of(id: int, favourite_key: String) -> float:
	var food := Items.food_of(id)
	if food <= 0 or REFUSED.has(item_key(id)):
		return 0.0
	return float(food * 2 * (2 if loves(id, favourite_key) else 1))

static var _keys := {}

static func item_key(id: int) -> String:
	if _keys.is_empty():
		for k in Data.item_ids:
			_keys[int(Data.item_ids[k])] = String(k)
	return String(_keys.get(id, ""))

## a name from the list, the same for the same seed
static func name_for(seed_value: int) -> String:
	return NAMES[posmod(seed_value, NAMES.size())]

## the bond level for an amount of time together: 1, 2 or 3
static func bond_for(xp: float) -> int:
	return 3 if xp >= BOND_3 else (2 if xp >= BOND_2 else 1)

func bond() -> int:
	return bond_for(bond_xp) if owned else 0

## time together or a fight won: a toast when the bond grows
func add_bond(amount: float) -> void:
	var before := bond()
	bond_xp += amount
	var now := bond()
	if now > before:
		_chirp(1.2)
		if now == 2:
			_say("%s's bond grew: it fetches what you drop near it, carries a pouch and can go digging for you (crouch + empty hand)" % pet_name)
		else:
			_say("%s's bond grew: it digs up finds and warns you about traps" % pet_name)

## how the bond stands, in words: "bond 2 of 3, 40% to 3" (the pouch's title and the companion card)
func bond_text() -> String:
	var lvl := bond()
	if lvl >= 3:
		return "bond 3 of 3"
	var lo := 0.0 if lvl <= 1 else BOND_2
	var hi := BOND_2 if lvl <= 1 else BOND_3
	return "bond %d of 3, %d%% to %d" % [lvl, int(clampf((bond_xp - lo) / (hi - lo), 0.0, 1.0) * 100.0), lvl + 1]

## the chest window's data for its pouch
func pouch_window() -> Dictionary:
	return {"slots": pouch_slots(), "title": "%s's pouch · %s" % [pet_name, bond_text()]}

## the pouch's 9 slots (made on first use)
func pouch_slots() -> Array:
	while pouch.size() < POUCH_SIZE:
		pouch.append(null)
	return pouch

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
	if _act == "leave" or _act == "rise":
		return {"handled": true, "eat": false}
	var id := int(stack.id) if stack != null else 0
	_face(player_pos)
	if id == 0:
		if not owned:
			return {"handled": false, "eat": false}
		var crouching: bool = manager != null and manager.player != null and manager.player.sneaking
		if crouching:
			if bond() < 2:
				_say("%s will carry things for you when your bond is stronger (bond %d of 3)" % [pet_name, bond()])
				return {"handled": true, "eat": false}
			_chirp(1.1, 0.5)
			return {"handled": true, "eat": false, "open": "chest", "data": pouch_window()}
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
			_sniff(loves(id, fav))
			return {"handled": true, "eat": false}
		hp = minf(max_hp, hp + heal)
		_mended()
		_munch(loves(id, fav))
		return {"handled": true, "eat": true}
	var g := trust_gain(id, fav)
	if g <= 0:
		_sniff(false)
		return {"handled": true, "eat": false}
	trust = mini(MAX_TRUST, trust + g)
	_munch(loves(id, fav))
	if loves(id, fav):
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
	if trust > 0:
		_startled_t = 2.5
	trust = maxi(0, trust - STARTLE)
	panic = 2.5

## hit by the player while wild: it burrows away (dig puff, gone)
func burrow_away() -> void:
	_puff(body.pos)
	manager.sfx("dig", body.pos, 0.9, {"mat": "grass"})
	manager.remove(self)

# ── the brain ──
func think(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	startle_cd -= dt
	if _act != "" and _do_act(dt, c, dist):
		_moods(dt, c, dist)
		return
	_hop = maxf(0.0, _hop - dt)
	move_off = 0.0
	chasing = false
	if owned:
		_think_owned(dt, c, to, dist)
	else:
		_think_wild(dt, c, to, dist)
	_moods(dt, c, dist)
	_update_tag(c, dist)

## what its body says
func _moods(dt: float, c: Ctx, dist: float) -> void:
	_cold_t -= dt
	if _cold_t <= 0.0:
		_cold_t = 2.0
		_cold = YearLife.cold(body.pos)
	pose_toss = maxf(0.0, pose_toss - dt / 0.5)
	_still = 0.0 if walking or foe != null or not on_ground else _still + dt
	var p := c.player
	var food := _held_id(c)
	var tempted := looking and dist < LURE_RANGE and food > 0 and Items.food_of(food) > 0 and not (item_key(food) in REFUSED)
	pose_growl = 1.0 if _growl_t > 0.0 or foe != null else 0.0
	pose_dig = 1.0 if _dig_t > 0.0 and foe == null else 0.0
	if _act == "leave": pose_dig = 1.0
	pose_proud = 1.0 if _act == "proud" else 0.0
	pose_shame = 1.0 if _act == "ashamed" else 0.0
	pose_no = 1.0 if _act == "no" else 0.0
	pose_limp = 1.0 if limp else 0.0
	pose_point = 1.0 if _pointing else 0.0
	if _here_t > 0.0 and _here_t < 2.2: pose_dig = 1.0
	var busy := pose_growl + pose_dig > 0.0 or _act != "" or _pointing
	pose_curious = 1.0 if tempted and not busy else 0.0
	pose_sit = 1.0 if owned and not busy and _still > (SIT_AFTER if following else 0.5) else 0.0
	pose_happy = 1.0 if not busy and (_hop > 0.0 or (owned and looking and dist < 4.5)) else 0.0
	pose_doze = 1.0 if _dozes(tempted, busy) else 0.0
	if pose_doze > 0.0:
		pose_sit = 0.0
		pose_happy = 0.0
		looking = false
		_puff_t -= dt
		if _puff_t <= 0.0 and manager != null:         # its breath, small and slow
			_puff_t = 2.6
			if manager.is_near(self, 16.0): manager.fx.add(body.pos + Vector3(sin(yaw) * 0.35, 0.2, cos(yaw) * 0.35), Vector3(sin(yaw) * 0.15, 0.25, cos(yaw) * 0.15), Color(0.9, 0.93, 0.97), 1.1, 0.07, -0.1)
	pose_shy = 1.0 if not owned and not tempted and (panic > 0.0 or (p != null and dist < SHY_RANGE and not p.sneaking)) else 0.0

func _dozes(tempted: bool, busy: bool) -> bool:
	if not _cold or tempted or busy or panic > 0.0 or body.in_liquid: return false
	return _still > DOZE_AFTER if owned else _asleep

var _asleep := false

## in the cold a wild one sleeps where it is: you can walk up to it, and it wakes when you are right beside it
func _sleeps_on(c: Ctx, dist: float, lure: bool) -> bool:
	var p := c.player
	var near := p != null and not p.sneaking and dist < (WAKES * 1.6 if p.sprinting else WAKES)
	_asleep = _cold and panic <= 0.0 and not lure and not near and (_asleep or dist > SHY_RANGE)
	return _asleep

func _think_wild(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	_startled_t -= dt
	# the first time you come within 20 blocks it chirps, so a small creature at dusk doesn't go unseen
	if not _greeted and dist < 20.0:
		_greeted = true
		_chirp(1.1, 0.8)
	var p := c.player
	var held := _held_id(c)
	var lure := p != null and p.sneaking and Items.food_of(held) > 0 and dist < LURE_RANGE
	if _sleeps_on(c, dist, lure):
		walking = false
		looking = false
		set_state(State.IDLE)
		return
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
		_fetch = null
		_fight(dt, c)
		return
	if following and dist < GUARD_RANGE:
		add_bond(dt)
	var lvl := bond()
	if _growl_t > 0.0:
		# growling at a trap: stands and stares at it
		_growl_t -= dt
		walking = false
		target_yaw = atan2(_growl_at.x - body.pos.x, _growl_at.z - body.pos.z)
		set_state(State.IDLE)
		return
	if _dig_t > 0.0:
		_dig_up(dt)
		return
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.5
		if lvl >= 3 and following:
			var trap := find_trap(c)
			if trap != Vector3i(-1, -1, -1):
				growl_at(trap)
				return
		if lvl >= 2 and following and _fetch == null:
			_fetch = find_fetch(c)
			_fetch_t = 0.0
	if lvl >= 3:
		_daily_find(c, dist)
	if _fetch != null and following:
		if _do_fetch(dt, c):
			return
	if _lead_on(dt, c, dist):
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
	if manager == null or limp:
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

## a drop to fetch: within 6 blocks of it, not fresh, not an arrow, not already at your feet, and no
## monster within 8 blocks (fetching stays out of fights). null if none.
func find_fetch(c: Ctx) -> Variant:
	var src = manager.drop_source if manager != null else null
	if src == null or not is_instance_valid(src) or manager.hostiles_near(body.pos, 8.0) > 0:
		return null
	var arrow := int(Data.item_ids.get("ARROW", -1))
	var best = null
	var bd := FETCH_RANGE
	for d in src.drops:
		if float(d.age) < FETCH_FRESH or int(d.stack.id) == arrow:
			continue
		var p: Vector3 = d.body.pos
		if p.distance_to(c.feet) < 2.5 or absf(p.y - body.pos.y) > 2.5:
			continue
		var dd := p.distance_to(body.pos)
		if dd < bd:
			bd = dd
			best = d
	return best

## walks to its drop and flicks it to you with its nose; true while busy with it
func _do_fetch(dt: float, c: Ctx) -> bool:
	var src = manager.drop_source
	_fetch_t += dt
	if src == null or not is_instance_valid(src) or not src.drops.has(_fetch) or _fetch_t > 8.0:
		_fetch = null
		return false
	var p: Vector3 = _fetch.body.pos
	var d := p - body.pos
	var flat := Vector2(d.x, d.z).length()
	if flat > 0.9:
		walking = true
		target_yaw = atan2(d.x, d.z)
		set_state(State.WANDER)
		return true
	toss_to(_fetch, c.feet)
	pose_toss = 1.0
	_chirp(1.1, 0.45)
	_fetch = null
	return false

## flicks a drop in an arc that lands at your feet
static func toss_to(drop: Dictionary, feet: Vector3) -> void:
	var b = drop.body
	var to: Vector3 = feet - b.pos
	var t := 0.6
	b.vel = Vector3(to.x / t, 9.0 * t + to.y / t, to.z / t)   # drops fall at 18 blocks/s² (DropManager)
	b.pos.y += 0.2

## a pressure plate or cracked floor tile it can see within 5 blocks of you that it hasn't growled at
func find_trap(c: Ctx) -> Vector3i:
	var ids := []
	for k in TRAP_KEYS:
		ids.append(int(Data.block_ids.get(k, -1)))
	var f := Vector3i(floori(c.feet.x), floori(c.feet.y), floori(c.feet.z))
	for dz in range(-5, 6):
		for dx in range(-5, 6):
			for dy in [0, -1]:
				var q := Vector3i(f.x + dx, f.y + dy, f.z + dz)
				if _warned.has(q) or not ids.has(c.world.get_block(q.x, q.y, q.z)):
					continue
				var eye := eye_position()
				if Mob._line_of_sight(c.world, eye, Vector3(q) + Vector3(0.5, 1.05, 0.5)):
					return q
	return Vector3i(-1, -1, -1)

## growls and stands facing a trap for 3 s (a bark, and a toast the first time)
func growl_at(q: Vector3i) -> void:
	_warned[q] = true
	_growl_at = Vector3(q) + Vector3(0.5, 0.5, 0.5)
	_growl_t = 3.0
	_fetch = null
	if _bark_cd <= 0.0:
		bark()
	if _warned.size() == 1:
		_say("%s growls at the floor ahead" % pet_name)

## once a day (a night has to pass), standing on grass or dirt near you, it digs up something small
func _daily_find(c: Ctx, dist: float) -> void:
	var tod := Game.time_of_day
	if _find_tod >= 0.0 and tod < _find_tod - 0.3:
		_find_ready = true
	_find_tod = tod
	if not _find_ready or limp or walking or dist > 8.0 or not on_ground:
		return
	var under := c.world.get_block(floori(body.pos.x), floori(body.pos.y) - 1, floori(body.pos.z))
	if under != Blocks.GRASS and under != Blocks.DIRT:
		return
	_find_ready = false
	_dig_t = DIG_TIME
	_dirt_t = 0.0

## its paws go, dirt flies, and up comes the find
func _dig_up(dt: float) -> void:
	walking = false
	set_state(State.IDLE)
	_dig_t -= dt
	_dirt_t -= dt
	if _dirt_t <= 0.0 and manager != null:
		_dirt_t = 0.32
		manager.sfx("dig", body.pos, 0.45, {"mat": "grass", "pitch": 1.3})
		if manager.fx != null:
			manager.fx.poof(body.pos + Vector3(sin(yaw), 0.15, cos(yaw)) * Vector3(0.45, 1.0, 0.45), Vector3(0.12, 0.08, 0.12), Color(0.42, 0.3, 0.2), 0.7, 4)
	if _dig_t > 0.0:
		return
	var f := pick_find(randf())
	var id := int(Data.item_ids.get(String(f[0]), -1))
	if id <= 0:
		return
	_puff(body.pos)
	var n := int(f[1]) + randi() % (int(f[2]) - int(f[1]) + 1)
	Events.emit_event("spawn_drop", {"id": id, "count": n, "pos": body.pos + Vector3(0, 0.4, 0),
		"vel": Vector3(0, 3.0, 0)})
	_chirp(1.3)
	_say("%s dug up %s" % [pet_name, Data.name_of(id)])

## which find a roll gives (weights in FINDS)
static func pick_find(r: float) -> Array:
	for f in FINDS:
		r -= float(f[3])
		if r <= 0.0:
			return f
	return FINDS[0]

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
		if manager.companion_bite(self, foe, BITE):
			add_bond(FIGHT_BOND)
		_chirp(0.7, 0.5)
		# a monster it bites up close may strike back
		if is_instance_valid(foe) and foe.alive() and not bool(foe.def.get("ranged", false)) and foe.attack_cd <= 0.0 \
				and float(foe.def.get("dmg", 0)) > 0.0:
			foe.attack_cd = 1.0
			foe.attack_anim = 1.0
			take_hit(foe.damage_amount() * c.dmul, foe.body.pos)

## a monster's blow lands on it (your own never do); at 0 HP it's downed, not dead
func take_hit(amount: float, from: Vector3) -> void:
	if downed or amount <= 0.0 or not trip.is_empty():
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
	if not trip.is_empty():
		_tick_trip()
		return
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

# ── burrow trips (world/burrows.gd) ──
## why it can't go digging now, in words for its card, or "" if it can
func trip_refusal() -> String:
	if manager == null or manager.burrows == null or not owned or bond() < 2 or downed or not trip.is_empty():
		return "%s can't go digging yet" % pet_name
	if hp < max_hp * Burrows.FIT:
		return "%s is hurt: feed it first" % pet_name
	if manager.spawner.dim != Dims.OVER:
		return "%s only knows the earth of the Overworld" % pet_name
	if not manager.burrows.daylight():
		return "%s sets out by daylight" % pet_name
	if manager.hostiles_near(body.pos, 12.0) > 0:
		return "%s won't leave you with monsters about" % pet_name
	if not on_ground or not Burrows.EARTH.has(_under()):
		return "%s needs grass, dirt, sand or snow under its paws" % pet_name
	return ""

func _under() -> int:
	return body.world.get_block(floori(body.pos.x), floori(body.pos.y - 0.1), floori(body.pos.z))

## off it goes until tomorrow morning, with a lunch (an item id) or without. "" or why not
func send_digging(lunch := 0) -> String:
	var no := trip_refusal()
	if no != "":
		if trip.is_empty() and not downed:
			_begin("no")
		return no
	var land := Burrows.land_of(body.world.gen.biome_at(floori(body.pos.x), floori(body.pos.z)))
	trip = manager.burrows.plan(Burrows.YOU, Burrows.lunch_kind(lunch, fav), land)
	foe = null
	_fetch = null
	_dig_t = 0.0
	walking = false
	body.vel = Vector3.ZERO
	kb = Vector2.ZERO
	_begin("leave")
	_say("%s is off digging. It'll be home tomorrow morning" % pet_name)
	return ""

## called every tick while it's away: home on the morning it's due, or, if you were somewhere else then, when you're back.
## It comes up once the ground by your bed is loaded, so never inside a wall, and once you're near enough to see it
func _tick_trip() -> void:
	if manager == null or manager.burrows == null or manager.burrows.today < float(trip.due):
		return
	var home := manager.home_point()
	var near := manager.player == null or manager.player.position.distance_to(home) < HOME_RANGE
	if not near or not body.world.is_ready_at(floori(home.x), floori(home.z)):
		if not trip.told:
			trip.told = true
			_say("%s is home from its dig, by your bed" % pet_name)
		return
	var spot := _spot_by(home)
	var t := trip
	trip = {}
	downed = false
	visible = true
	if t.hurt:
		hp = minf(hp, max_hp * Burrows.HURT)
		limp = true
	_find_ready = false            # (no small find of its own on top of a trip)
	_find_tod = Game.time_of_day
	place(spot)
	stay_at = spot
	manager.burrows.bring(t, spot, pet_name)
	if manager.player != null:
		yaw = atan2(manager.player.position.x - spot.x, manager.player.position.z - spot.z)
		target_yaw = yaw
	_begin("rise")
	_tale = "ashamed" if t.items.is_empty() else "proud"
	if t.scrap: _show_scrap()
	var bag: bool = not t.items.is_empty()
	if t.hurt:
		_say("%s limped home from its dig%s. Feed it up" % [pet_name, ", with a bag" if bag else " with nothing"])
	else:
		_say("%s is home from its dig, %s" % [pet_name, "and it brought you a bag" if bag else "with nothing but dirt on its nose"])

## a place to stand beside `home`: the nearest with room and a floor, or `home` itself
func _spot_by(home: Vector3) -> Vector3:
	for far in [1.0, 2.0]:
		for off in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
			for up in [0.0, 1.0, -1.0]:
				var p: Vector3 = home + off * far + Vector3(0, up, 0)
				if body.world.is_ready_at(floori(p.x), floori(p.z)) and not body.blocked_at(p) and body.blocked_at(p - Vector3(0, 0.6, 0)):
					return p
	return home

# ── finding the room under a scrap of map ──
## within 30 blocks of a buried room it leads the way: runs ahead, stops and points, waits for you, and digs at the ground
## right above it. False when there's nothing to lead you to
func _lead_on(dt: float, c: Ctx, dist: float) -> bool:
	_pointing = false
	_goal_t -= dt
	if _goal_t <= 0.0:
		_goal_t = 0.5
		_goal = manager.burrows.scent(Burrows.YOU, body.pos) if following and not limp and manager.burrows != null and manager.spawner.dim == Dims.OVER else null
	# underground, on your way down to it, it keeps to your heels
	if _goal == null or dist > LEAD_MOST or c.feet.y < _goal.y + 7.0:
		_here_t = 0.0
		return false
	var to: Vector3 = _goal - body.pos
	var flat := Vector2(to.x, to.z).length()
	if _told != _goal:
		_told = _goal
		_hold_t = 1.6
		_chirp(1.3, 0.7)
		_say("%s has caught a scent" % pet_name)
	target_yaw = atan2(to.x, to.z) if flat > 0.6 else target_yaw
	set_state(State.IDLE)
	walking = false
	if flat < 1.3:
		_here_t += dt
		if _here_t < 2.2:
			_dirt_t -= dt
			if _dirt_t <= 0.0:
				_dirt_t = 0.3
				manager.sfx("dig", body.pos, 0.45, {"mat": "grass", "pitch": 1.3})
				_dirt(0.15, 4, 0.4)
		else:
			target_yaw = atan2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
			if _dug != _goal:
				_dug = _goal
				_chirp(1.35, 0.7)
				_say("%s scratches at the ground: it's right under here" % pet_name)
			if _here_t > 5.0: _here_t = 0.0
		return true
	_here_t = 0.0
	_hold_t -= dt
	if _hold_t > 0.0 or dist > LEAD:
		_pointing = true
		_walk_t = 3.5
		return true
	walking = true
	set_state(State.WANDER)
	_walk_t -= dt
	if _walk_t <= 0.0:
		_hold_t = 1.3
		_chirp(1.15, 0.4)
	# a wall, a ditch or water in the way: it goes under
	_lost_t = _lost_t + dt if hspeed < 0.4 or hold > 0.0 else maxf(0.0, _lost_t - dt * 2.0)
	if _lost_t > 1.6:
		_lost_t = 0.0
		_go_under(c, Vector3(to.x, 0, to.z).limit_length(4.0))
	return true

## burrows on and comes up a few blocks further along, where there's ground to stand on
func _go_under(c: Ctx, ahead: Vector3) -> void:
	for k in [1.0, 0.75, 1.5, 0.5, 2.0]:
		var x := floori(body.pos.x + ahead.x * k)
		var z := floori(body.pos.z + ahead.z * k)
		if not c.world.is_ready_at(x, z): continue
		var y := Spawner.ground_y(c.world, x, z) + 1
		var dest := Vector3(x + 0.5, y, z + 0.5)
		if absf(y - body.pos.y) > 12.0 or body.blocked_at(dest) or _hazard_at(c.world, x, y, z): continue
		_puff(body.pos)
		place(dest)
		body.vel = Vector3(0, 4.0, 0)
		_puff(dest)
		manager.sfx("dig", dest, 0.6, {"mat": "grass"})
		return

# what it shows you on its way out and home
func _begin(act: String) -> void:
	_act = act
	_act_t = 0.0
	_act_n = 0
	_fetch = null
	walking = false
	pose_sink = 1.0 if act == "rise" else 0.0

## a step of what it's busy with; false once that's over
func _do_act(dt: float, c: Ctx, dist: float) -> bool:
	_act_t += dt
	walking = false
	set_state(State.IDLE)
	var to_you := atan2(c.feet.x - body.pos.x, c.feet.z - body.pos.z)
	match _act:
		"no":
			target_yaw = to_you
			if _act_t >= NO_TIME: _act = ""
		"leave":
			# round and round like a drill, slowly at first, and down it goes with the dirt flying
			var k := clampf(_act_t / LEAVE_TIME, 0.0, 1.0)
			yaw = wrapf(yaw + dt * lerpf(2.0, 13.0, k), -PI, PI)
			target_yaw = yaw
			pose_sink = smoothstep(0.5, 1.0, k)      # (it's in sight until it spins its fastest)
			if _act_t > _act_n * 0.17:
				_act_n += 1
				if _act_n % 2 == 1: manager.sfx("dig", body.pos, 0.55, {"mat": "grass", "pitch": 1.25})
				_dirt(lerpf(0.25, 0.4, k), 5)
			if k >= 1.0:
				_puff(body.pos)
				_act = ""
				pose_sink = 0.0
				downed = true
				visible = false
		"rise":
			# the ground stirs, then up it shoots and shakes the dirt off
			var k := _act_t / RISE_TIME
			pose_sink = 1.0 - smoothstep(0.18, 0.42, k)
			if _act_n == 0:
				_act_n = 1
				manager.sfx("dig", body.pos, 0.6, {"mat": "grass", "pitch": 1.1})
				_dirt(0.3, 6)
			elif _act_n == 1 and k > 0.22:
				_act_n = 2
				_puff(body.pos)
				manager.sfx("dig", body.pos, 0.8, {"mat": "grass"})
				if not limp: body.vel.y = 4.6
			elif _act_n == 2 and k > 0.75:
				_act_n = 3
				shake_off = true
				_dirt(0.35, 10)
			if k >= 1.0:
				pose_sink = 0.0
				_begin(_tale)
		"proud":
			target_yaw = to_you
			looking = true
			look_at = c.eye
			# hop, hop, and one more as you look; a limping one only lifts its head
			if not limp and on_ground and _act_n < 3 and _act_t > 0.35 + _act_n * 0.55:
				_act_n += 1
				body.vel.y = 3.6
				_chirp(1.15 + _act_n * 0.07, 0.5)
			elif limp and _act_n == 0 and _act_t > 0.4:
				_act_n = 3
				_chirp(0.95, 0.45)
			if _act_t >= TALE_TIME or dist > 12.0: _end_tale()
		"ashamed":
			# half turned away, it scuffs the ground and gives you the stick it did find
			target_yaw = to_you + 1.9
			looking = false
			if _act_n < 3 and _act_t > 0.75 + _act_n * 0.87:
				_act_n += 1
				_dirt(0.12, 3, 0.35)
				manager.sfx("dig", body.pos, 0.25, {"mat": "grass", "pitch": 1.5})
			if _act_t >= TALE_TIME or dist > 12.0:
				pose_toss = 1.0
				_chirp(0.85, 0.35)
				var over := Vector3(c.feet.x - body.pos.x, 0, c.feet.z - body.pos.z).limit_length(3.0)
				Events.emit_event("spawn_drop", {"id": int(Data.item_ids.STICK), "count": 1, "pos": body.pos + Vector3(0, 0.4, 0), "vel": over / 0.6 + Vector3(0, 4.0, 0)})
				_end_tale()
		_:
			_act = ""
	return _act != ""

func _end_tale() -> void:
	_act = ""
	if _scrap_shown != null:
		_scrap_shown.queue_free()
		_scrap_shown = null

## dirt thrown up round it, or `ahead` of its paws
func _dirt(wide: float, count: int, ahead := 0.0) -> void:
	if manager != null and manager.fx != null:
		manager.fx.poof(body.pos + Vector3(sin(yaw), 0.0, cos(yaw)) * ahead + Vector3(0, 0.1, 0), Vector3(wide, 0.12, wide), EARTH_BROWN, 0.8, count)

## the scrap of a map it holds in its mouth while it's proud of it
func _show_scrap() -> void:
	if model == null or _scrap_shown != null:
		return
	var l := body.world.approx_light(body.pos + Vector3(0, 0.4, 0))
	_scrap_shown = Burrows.scrap_in_mouth(model, clampf(maxf(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0), 0.06, 1.0))

## fed up again after a bad trip: no more limping
func _mended() -> void:
	if limp and hp >= max_hp * Burrows.FIT:
		limp = false
		_hop = 1.0
		_say("%s is on its feet again" % pet_name)

## goes through a portal with you: befriended, following, not downed, within 8 blocks
func travels_with(feet: Vector3) -> bool:
	return owned and following and not downed and trip.is_empty() and body.pos.distance_to(feet) < 8.0

## just came through a portal with you: perks up and looks around
func arrived() -> void:
	stay_at = body.pos
	_hop = 1.0
	body.vel.y = 3.5
	_chirp(1.2, 0.5)

## nothing to hit while it's dug in
func hit_boxes() -> Array:
	return [] if downed or not trip.is_empty() else super.hit_boxes()

## a warning bark (a boss, or later a trap): at most one every 5 s
func bark() -> void:
	_bark_cd = BARK_CD
	if manager != null:
		manager.sfx("pig", body.pos + Vector3(0, head_y, 0), 0.9, {"pitch": 0.75})

func _speed() -> float:
	var sp := super._speed() * (0.65 if limp else 1.0)
	if owned and following and sp > 0.0:
		var d := Vector2(body.pos.x - manager.ctx.feet.x, body.pos.z - manager.ctx.feet.z).length()
		# catches up quickly past FOLLOW_FAR: at your walking pace (4.3) it holds about 5.5 blocks behind instead of
		# trailing to 8 (Mike's fun pass); flat out (x3.2, 4.8) it still loses a sprinting player
		sp *= 1.0 + clampf((d - FOLLOW_FAR) / 0.8, 0.0, 2.2)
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
		if dist < 24.0 and manager != null and manager.may_call(type):
			_chirp(0.9 + randf() * 0.3, 0.45, {"call": true})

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
		text = ("Trust %d%% · startled" if _startled_t > 0.0 else "Trust %d%%") % trust
	elif pose_sink > 0.5:
		pass                                       # (no name over empty ground)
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

func _chirp(pitch: float, vol := 0.6, extra := {}) -> void:
	if manager != null:
		manager.sfx("pig", body.pos + Vector3(0, head_y, 0), vol, {"pitch": 1.7 * pitch}.merged(extra))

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
		d.bond_xp = bond_xp
		d.find_ready = _find_ready
		if not pouch.is_empty():
			d.pouch = pouch.duplicate(true)
		d.owned = true
		d.pet_name = pet_name
		d.following = following
		d.stay_at = [stay_at.x, stay_at.y, stay_at.z]
		if limp:
			d.limp = true
		if not trip.is_empty():
			d.trip = trip.duplicate(true)
		if downed or not trip.is_empty():      # (on its way down counts as gone)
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
	bond_xp = maxf(0.0, float(d.get("bond_xp", 0.0)))
	_find_ready = bool(d.get("find_ready", false))
	pouch = []
	var pp = d.get("pouch", [])
	if pp is Array:
		for st in pp:
			pouch.append(st if st is Dictionary and int(st.get("count", 0)) > 0 else null)
	downed = owned and bool(d.get("downed", false))
	limp = owned and bool(d.get("limp", false))
	trip = Burrows.tidy(d.get("trip")) if downed else {}
	_night_passed = bool(d.get("night_passed", false))
	_last_tod = float(d.get("last_tod", -1.0))
	visible = not downed
