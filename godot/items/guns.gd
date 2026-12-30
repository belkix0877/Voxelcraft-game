class_name Guns
extends RefCounted
## Gun specs from assets/data/guns.json (keyed by item key: SIDEARM, REPEATER, SCATTERGUN, LONG_RIFLE, REVOLVER, FLINTLOCK) and the rules
## for magazines and attachments, ported from the web version (02_blocks.js / 17_game.js).
## A gun stack carries "mag" (rounds loaded; missing = full), "att" (fitted attachments), "step" while a reload stands
## unfinished (1: the old magazine or case is out, 2: the new rounds are in and it isn't shut yet; a bolt gun or revolver: 1 the bolt or cylinder is open,
## a bolt gun 3: the spent case is still in it; a flintlock 1 to 4: so many of its movements are done, the last but one being the pan) and "jam" (true: a case is stuck).
## Besides damage, reload and so on, a gun may say: "aimSpread" and "sway" (its cone when aimed and still, and what
## moving adds), "range" and "far" (how far it reaches, and what's left of its damage from LESS_FROM blocks on), "zoom" [iron
## sights, scope], "steps" (how far through a reload each step is done: "open" the bolt, "out" the old magazine or case,
## "in" the new rounds, "shut" the slide or bolt), "topUp" (how long a reload takes with a round still in the chamber), "jam" (the
## chance that a shot's case sticks) and "clear" (how long getting it out takes), "scope" (what its scope looks like), "bolt" (a bolt worked by hand between shots, and rounds put
## in one by one), "work" (a gun loaded round by round, the bolt gun and the revolver: how long its three movements take, "open",
## "load" (each round) and "shut") and "fits"
## (the only fittings it takes: an old gun takes its own, which are marked "own" in items.json and go on nothing else).

## Its round (bullets.gd): "speed" (blocks a second as it leaves), "air" (how quickly the air takes that) and "set_for" (at so many blocks
## it's exactly where you look); "marks": the distances its scope is marked for.
## How it handles: "up" (seconds from taking it in hand to the first shot), "aim" (how quickly it comes to the eye), "drag" (how far it
## trails behind your turning), "kick" {first: how much harder the first shot of a burst throws the view up, back: the share of that
## which settles again, speed: how quickly}, "drift" (radians sideways, shot by shot through a burst, always the same) and "rest" (a
## block under the barrel steadies it).

## A flintlock ("lock": how long after the trigger it goes off) is loaded in five movements ("work"), each done for good, and "jam" is the
## chance of a flash in the pan. "full_to", "less_from": where its damage begins to go and where only "far" of it is left, if not as below.

## "gift": the one thing this gun does and no other: "run" (it shoots, and true, while you sprint or hang on a ladder; the others
## slow you to a walk, and on a ladder they want both hands), "focus" (each hit on the same creature draws its shots closer
## together), "throw" (up close it breaks off what a creature is about to do and throws it back), "through" (the shot goes on
## through one creature into the next), "quick" (it's up at once, and the first shot goes exactly where you look) and "smoke" (its smoke
## hangs where you shot, and creatures don't see through it: entities/smoke_banks.gd).

const FOCUS_HITS := 10           # so many hits on one creature, and the shots are as close together as they get
const FOCUS_BEST := 0.3          # what's left of the spread then
const FOCUS_HOLDS := 1.2         # seconds without a hit before it's gone
const THROW_REACH := 4.5         # blocks
const THROW_PELLETS := 4         # so many of the blast's must land on it
const THROW_HARD := 13.0         # against 7 for any other blow
const QUICK_UP := 0.12           # seconds from the belt to the first shot
const QUICK_HOLDS := 1.0         # so long after that the first shot still goes true
const QUICK_AGAIN := 1.5         # seconds since its last shot before it can be done again (or you'd swap it out and in for every shot)

## the gift in words, for the item's card
static func gift_line(g: Dictionary) -> String:
	match String(g.get("gift", "")):
		"run": return "Shoots true on the run and on a ladder"
		"focus": return "Closer together with every hit on the same foe"
		"throw": return "Up close: breaks off an attack and throws the foe back"
		"through": return "Goes through one creature into the next"
		"quick": return "Up in a blink, and its first shot goes where you look"
		"smoke": return "Its smoke hides you for four seconds"
	return ""

const FULL_TO := 30.0            # blocks: all of its damage as far as this...
const LESS_FROM := 50.0          # ...and "far" of it from here on

## what's left of a round's damage so far out
static func left_at(g: Dictionary, dist: float) -> float:
	return lerpf(1.0, float(g.get("far", 0.7)), clampf((dist - float(g.get("full_to", FULL_TO))) / (float(g.get("less_from", LESS_FROM)) - float(g.get("full_to", FULL_TO))), 0.0, 1.0))

static var _lifts := {}
## how far up the barrel points when you look level (radians, small), so that a round crosses the line you look along at "set_for" blocks
static func lift(g: Dictionary) -> float:
	var what := [g.speed, g.air, g.set_for]
	if not _lifts.has(what):
		var lo := 0.0
		var hi := 0.1
		for k in 22:
			var mid := (lo + hi) * 0.5
			if fall_at(g, float(g.set_for), mid).x < 0.0: lo = mid
			else: hi = mid
		_lifts[what] = (lo + hi) * 0.5
	return _lifts[what]

## how high a round is against the line you look along, so many blocks out, and the seconds it took
static func fall_at(g: Dictionary, dist: float, up := -1.0) -> Vector2:
	if up < 0.0: up = lift(g)
	var vel := Vector3(0, up, -1).normalized() * float(g.speed)
	var at := Vector3.ZERO
	var t := 0.0
	while t < 5.0:
		var m := Bullets.moved(vel, float(g.air), Bullets.TICK)
		var step: Vector3 = m[0]
		if -(at.z + step.z) >= dist:
			var part := (dist + at.z) / -step.z
			return Vector2(at.y + step.y * part, t + Bullets.TICK * part)
		at += step
		vel = m[1]
		t += Bullets.TICK
	return Vector2(at.y, t)

static var _by_id := {}

static func spec(id: int) -> Dictionary:
	if _by_id.is_empty():
		var t: Dictionary = Data.tables.get("guns", {})
		for key in t:
			var gid := int(Data.item_ids.get(key, 0))
			if gid > 0:
				_by_id[gid] = t[key]
		if _by_id.is_empty():
			_by_id[-1] = {}
	return _by_id.get(id, {})

static func is_gun(stack) -> bool:
	return stack != null and not spec(int(stack.id)).is_empty()

static func has_att(stack, k: String) -> bool:
	return stack != null and (stack.get("att", []) as Array).has(k)

static func mag_cap(stack) -> int:
	return roundi(float(spec(int(stack.id)).get("mag", 1)) * (1.5 if has_att(stack, "mag") else 1.0))

static func mag_of(stack) -> int:
	return int(stack.mag) if stack.has("mag") else mag_cap(stack)

## the rounds that are in it, a flintlock's ball too that's rammed down and not primed yet
static func rounds_in(stack) -> int:
	return mag_of(stack) + (1 if spec(int(stack.id)).has("lock") and step_of(stack) >= 3 else 0)

## does this fitting go on this gun?
static func takes(gun_id: int, fitting: int) -> bool:
	var g := spec(gun_id)
	var info := Items.info(fitting)
	if g.is_empty() or not info.has("attach"):
		return false
	if g.has("fits"):
		return (g.fits as Array).any(func(key): return int(Data.item_ids.get(key, 0)) == fitting)
	return not info.get("own", false) and not (info.attach == "scope" and String(g.get("kind", "")) == "scatter")

static func ammo_id(stack) -> int:
	return int(Data.item_ids.get(String(spec(int(stack.id)).get("ammo", "")), 0))

## how far a reload that was left off has got: 0 (none), 1 or 2 (see the top)
static func step_of(stack) -> int:
	return int(stack.get("step", 0)) if stack != null else 0

## the last of the steps this gun's reload can stand at
static func last_step(g: Dictionary) -> int:
	return 4 if g.has("lock") else 3 if g.get("bolt", false) else 1 if g.has("work") else 2 if g.has("steps") else 0

## what the hands can be at on this gun (player/gun_hands.gd)
static func moves(g: Dictionary) -> Array:
	var out := ["", "clear"]
	if g.has("work"): out.append_array((g.work as Dictionary).keys())
	elif g.get("shells", false): out.append("load")
	else: out.append_array(["reload", "topup"])
	if g.get("pump", false): out.append_array(["pump", "rack"])
	return out

## how long one of them takes, in seconds
static func takes_long(g: Dictionary, act: String) -> float:
	match act:
		"clear": return float(g.clear)
		"pump": return Weapons.PUMP_TIME
		"rack": return Weapons.RACK_TIME
	return float(g.work[act]) if g.has("work") else float(g.get("reload", 1.0))

static func jammed(stack) -> bool:
	return stack != null and bool(stack.get("jam", false))

## the two notes above as a save may hold them (`from`, anything at all), onto a cleaned stack: what can't be so is left out
static func clean_notes(from: Dictionary, onto: Dictionary) -> void:
	var g := spec(int(onto.id))
	if g.is_empty():
		return
	var step = from.get("step", 0)
	if g.has("steps") and (step is float or step is int) and int(step) in [1, 2] and not (int(step) == 2 and mag_of(onto) <= 0):
		onto.step = int(step)
	if String(g.get("kind", "")) == "revolver" and (step is float or step is int) and int(step) == 1: onto.step = 1
	if g.has("lock") and (step is float or step is int) and int(step) in [1, 2, 3, 4] and mag_of(onto) <= 0: onto.step = int(step)
	if g.get("bolt", false) and (step is float or step is int) and int(step) in [1, 2, 3]:      # (2: from before it held five)
		onto.step = 1 if int(step) == 2 else int(step)
	if from.get("jam") is bool and from.jam:
		onto.jam = true
