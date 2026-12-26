class_name RivalManager
extends Node
## Named rivals (docs/design/NAMED-RIVALS.md): the monster that killed you gets a name, a scar and a trait, and goes to live
## somewhere not far off, until you settle it.
##
##   who          only a zombie, a skeleton, a spider or a big slime, in the Overworld, that dealt the killing blow itself
##                (an arrow knows its archer: Arrow.by). Not a Barrow's guard, nor anything beside a boss, nor your echo.
##                None on peaceful.
##   how many     at most three alive. A fourth killer only gloats and stays a common creature.
##   the lair     60 blocks or more from where you fell (150 at most, if the land allows), from your bed and from the
##                world's start, on dry land, away from villages, and 120 from the other lairs: so you never meet all
##                three at once (the player's rule).
##   bested       when a rival kills you again it gains a rank and, while there are any left for its kind, a trait. Rank 2
##                needs the Barrow Knight beaten, rank 3 the Thornback.
##   the record   world.json "rivals", one each: {id, type, name, epithet, traits, rank, kills, x, z (its lair), from_x,
##                from_z (where it got you), day, hp (0..1), seen}, and once you've beaten it "beaten": the day. Beaten
##                ones stay for the journal.
##
## main.gd owns one (main.rivals) while a world is open: setup() after the mobs and dimensions exist.

const MOST := 3
const APART := 120.0             # between two lairs
const HOME_FREE := 60.0          # no lair nearer than this to your bed, the start, or where you fell
const VILLAGE_FREE := 80.0
const RINGS := [[60.0, 150.0], [150.0, 260.0], [260.0, 420.0]]      # how far from where you fell: the first that has room
const TRIES := 48                # places looked at in each
const BOSS_NEAR := 48.0
const FAR_SHOT := 12.0
const MAX_RANK := 3
const RANK_NEEDS := {2: "knight", 3: "thornback"}

## what each kind can be. NUMBERS only make it more of what it is: one of those at most
const TRAITS := {
	"zombie": ["quick", "tough", "keen", "sunproof"],
	"skeleton": ["sharpshooter", "quick", "tough", "keen", "sunproof"],
	"spider": ["venomous", "quick", "tough", "keen"],
	"slime": ["splitter", "quick", "tough"],
}
const NUMBERS := ["quick", "tough", "keen"]

## a name is one of the first with one of the second; "" between them for those that grow together
const NAMES := {
	"zombie": [["Old", "Sour", "Muddy", "Slow", "Gaunt", "Low"], " ", ["Marrow", "Hob", "Mutter", "Gristle", "Clod", "Barley"]],
	"skeleton": [["Grim", "Pale", "Dry", "Thin", "Loose", "Chalk"], " ", ["Rattle", "Knuckle", "Tallow", "Shank", "Clatter", "Reed"]],
	"spider": [["Skitter", "Thread", "Hush", "Needle", "Dust", "Creep"], "", ["jack", "wick", "shade", "toe", "weft", "lace"]],
	"slime": [["Moss", "Bog", "Sump", "Puddle", "Dew", "Glum"], "", ["gut", "wobble", "belly", "drip", "lump", "quake"]],
}
const EPITHETS := {
	"rain": ["Stormborn"], "far": ["the Far-Shot"], "one_blow": ["the Finisher"], "cave": ["the Deep-Dweller"],
	"quick": ["the Swift", "the Never-Late"], "tough": ["the Unbroken", "the Scarred"], "keen": ["the Watchful", "the One-Eyed"],
	"sharpshooter": ["the Steady-Handed", "Twice-Strung"], "sunproof": ["the Helmed", "the Day-Walker"],
	"venomous": ["the Bitter", "the Green-Fanged"], "splitter": ["the Many", "the Uncounted"], "night": ["of the Long Dark"],
}
const RARE := ["rain", "far", "one_blow", "cave"]

var main: Node
var rng := RandomNumberGenerator.new()
var _blows: Array = []           # [creature's instance id, when (ms)]: who struck you in this fight
var _tell := ""                  # what to say once you're on your feet

func _init() -> void:
	name = "RivalManager"

func setup(m: Node) -> void:
	main = m
	Events.on("player_damage", _on_player_damage)
	Events.on("player_died", _on_player_died)
	Events.on("got_up", _on_got_up)

func _exit_tree() -> void:
	Events.off("player_damage", _on_player_damage)
	Events.off("player_died", _on_player_died)
	Events.off("got_up", _on_got_up)

# ── the records ──
static func records() -> Array:
	var r = Game.world_info.get("rivals")
	if not r is Array:
		r = []
		Game.world_info["rivals"] = r
	return r

static func living() -> Array:
	return records().filter(func(r) -> bool: return r is Dictionary and not r.has("beaten"))

static func find(id: int) -> Dictionary:
	for r in records():
		if r is Dictionary and int(r.get("id", -1)) == id: return r
	return {}

static func title(r: Dictionary) -> String:
	var e := String(r.get("epithet", ""))
	return String(r.get("name", "")) + ("" if e == "" else (", " if e.begins_with("the ") else " ") + e)

# ── who becomes one ──
## could this creature become a rival by killing you?
static func fits(m: Mob, mobs: Array) -> bool:
	if not TRAITS.has(m.type) or m.barrow != "" or (m.type == "slime" and m.size < 2) or not m.alive():
		return false
	for o: Mob in mobs:      # (the Knight's archers come when he calls)
		if bool(o.def.get("boss", false)) and o.alive() and o.body.pos.distance_to(m.body.pos) < BOSS_NEAR: return false
	return true

func _on_player_damage(d: Dictionary) -> void:
	var by = d.get("mob", d.get("shooter"))
	if by is Mob: _blows.append([by.get_instance_id(), Time.get_ticks_msec()])

func _on_player_died(d: Dictionary) -> void:
	var by = d.get("killer")
	if by == null or not is_instance_valid(by) or not by is Mob or not by.alive() or Game.difficulty() == "peaceful": return
	if by.get("rival_id") != null:
		bested_by(int(by.get("rival_id")))
		return
	if (main.dims != null and main.dims.dim != Dims.OVER) or not fits(by, main.mobs.mobs): return
	if living().size() >= MOST:
		_tell = "The %s that got you looks pleased with itself." % by.type
		return
	born(by, how_it_was(by))

## what kind of death it was, for the name and the trait
func how_it_was(m: Mob) -> Dictionary:
	var p: Vector3 = main.player.position
	var at := Vector3i(floori(p.x), floori(p.y + 0.5), floori(p.z))
	var sky := MobLight.sky(main.world, at.x, at.y, at.z)
	return {"rain": Game.rain > 0.4 and sky >= 12, "far": m.type == "skeleton" and m.body.pos.distance_to(p) >= FAR_SHOT,
		"one_blow": _stole_it(m), "cave": sky <= 2, "day": Game.daylight > 0.75 and sky >= 12, "night": Game.daylight < 0.5}

## others did the work, and this one came for the last blow (which isn't noted yet: survival hears of it before this does)
const FIGHT_MS := 12000
func _stole_it(m: Mob) -> bool:
	var now := Time.get_ticks_msec()
	var lately := _blows.filter(func(b) -> bool: return now - int(b[1]) < FIGHT_MS)
	return not lately.is_empty() and lately.all(func(b) -> bool: return b[0] != m.get_instance_id())

## a new record, from the creature that killed you. {} when there's no place for a lair (an island far out at sea)
func born(m: Mob, how: Dictionary) -> Dictionary:
	var p: Vector3 = main.player.position
	var lair := lair_for(p)
	if lair == Vector2.INF: return {}
	var id := 1
	for r in records(): id = maxi(id, int(r.get("id", 0)) + 1)
	var first := first_trait(m.type, how, rng)
	var r := {"id": id, "type": m.type, "name": name_for(m.type, rng, records()), "epithet": epithet_for(how, first, rng, living()),
		"traits": [first], "rank": 1, "kills": 1, "x": floori(lair.x), "z": floori(lair.y), "from_x": floori(p.x), "from_z": floori(p.z),
		"day": int(main.day), "hp": 1.0, "seen": false}
	records().append(r)
	_tell = "The %s that killed you has a name now: %s" % [m.type, title(r)]
	Events.emit_event("rival_born", {"id": id})
	main.call_deferred("save_game")
	return r

static func name_for(type: String, by: RandomNumberGenerator, taken: Array) -> String:
	var n: Array = NAMES[type]
	var out := ""
	for i in 40:
		out = String(n[0][by.randi() % n[0].size()]) + String(n[1]) + String(n[2][by.randi() % n[2].size()])
		if not taken.any(func(r) -> bool: return r is Dictionary and r.get("name") == out): return out
	return out

## its first trait suits how it got you: an archer from far off shoots well, what walks by day doesn't burn, what lives in a
## cave sees far. Otherwise any its kind can have
static func first_trait(type: String, how: Dictionary, by: RandomNumberGenerator) -> String:
	var can: Array = TRAITS[type]
	if how.get("far", false) and "sharpshooter" in can: return "sharpshooter"
	if how.get("day", false) and "sunproof" in can: return "sunproof"
	if how.get("cave", false) and "keen" in can: return "keen"
	return can[by.randi() % can.size()]

## another one for a rival that has these ("" when its kind has no more)
static func next_trait(type: String, has: Array, by: RandomNumberGenerator) -> String:
	var numbered := has.any(func(t) -> bool: return t in NUMBERS)
	var can: Array = TRAITS[type].filter(func(t) -> bool: return not t in has and not (numbered and t in NUMBERS))
	return "" if can.is_empty() else String(can[by.randi() % can.size()])

## from how it got you, the rare ways first; else from its trait. Never one that another living rival has, while there's choice
static func epithet_for(how: Dictionary, of: String, by: RandomNumberGenerator, others: Array) -> String:
	var from: Array = RARE.filter(func(k) -> bool: return how.get(k, false)) + [of] + (["night"] if how.get("night", false) else [])
	for k in from:
		var some: Array = EPITHETS[k].filter(func(e) -> bool: return not others.any(func(r) -> bool: return r.get("epithet") == e))
		if not some.is_empty(): return some[by.randi() % some.size()]
	return EPITHETS[of][0]

# ── where it lives ──
## a place for its lair, from where you fell (x, z), or Vector2.INF. Only the land's shape is asked: nothing is loaded there yet
func lair_for(fell: Vector3) -> Vector2:
	var homes := [Vector2(fell.x, fell.z), _flat(main.survival.spawn_point), _flat(main.survival.world_spawn)]
	for ring: Array in RINGS:
		for i in TRIES:
			var a := rng.randf() * TAU
			var far := rng.randf_range(ring[0] + 1.0, ring[1])
			var at := Vector2(floorf(fell.x + cos(a) * far) + 0.5, floorf(fell.z + sin(a) * far) + 0.5)
			if homes.any(func(h: Vector2) -> bool: return h != Vector2.ZERO and h.distance_to(at) < HOME_FREE): continue
			if living().any(func(r) -> bool: return Vector2(float(r.x), float(r.z)).distance_to(at) < APART): continue
			if good_land(main.world.gen, floori(at.x), floori(at.y)): return at
	return Vector2.INF

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## dry, level enough to walk about on, and no village's doorstep
static func good_land(gen, x: int, z: int) -> bool:
	var h: int = gen.surface_height(x, z)
	if h <= WorldGen.SEA or h > 100: return false
	for d in [[6, 0], [-6, 0], [0, 6], [0, -6]]:
		var o: int = gen.surface_height(x + d[0], z + d[1])
		if o <= WorldGen.SEA or absi(o - h) > 5: return false
	return gen.nearest_village(x, z, VILLAGE_FREE).is_empty()

# ── it got you again ──
## the highest rank a rival can have in this world now
func rank_cap() -> int:
	var cap := 1
	var chain = main.get("progression")
	for k in range(2, MAX_RANK + 1):
		if chain == null or not chain.beaten(RANK_NEEDS[k]): break
		cap = k
	return cap

func bested_by(id: int) -> void:
	var r := find(id)
	if r.is_empty() or r.has("beaten"): return
	r.kills = int(r.get("kills", 1)) + 1
	r.hp = 1.0
	var more := ""
	if int(r.rank) < rank_cap():
		r.rank = int(r.rank) + 1
		more = next_trait(String(r.type), r.traits, rng)
		if more != "": r.traits.append(more)
	_tell = "%s has bested you %d times" % [title(r), r.kills]
	Events.emit_event("rival_grew", {"id": id, "rank": int(r.rank), "trait": more})
	main.call_deferred("save_game")

func _on_got_up(_d: Dictionary) -> void:
	_blows.clear()
	if _tell != "":
		Events.emit_event("toast", {"text": _tell})
		_tell = ""

## you beat it
func beaten(id: int) -> void:
	var r := find(id)
	if r.is_empty() or r.has("beaten"): return
	r["beaten"] = int(main.day)
	Events.emit_event("toast", {"text": "You beat %s" % title(r)})
	Events.emit_event("rival_beaten", {"id": id})
	main.call_deferred("save_game")
