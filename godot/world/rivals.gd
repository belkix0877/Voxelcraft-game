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
##                "whom" is kept free for who it killed, once there can be more than one player: without it, it was the
##                one whose world it is.
##
##   the creature its Rival (entities/rival.gd) is made from the record whenever you come near the lair, and put away when
##                you've gone. The one that got you stands over you, named, until you get up.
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
var out := {}                    # a record's id -> its Rival, while that is in the world
var trophies: Trophies
var _look_t := 1.0
var _fell := Vector3.ZERO        # where the last one beaten went down
var _venom := 0                  # bites of venom still to come
var _venom_t := 0.0
var _tell := ""                  # what to say once you're on your feet

func _init() -> void:
	name = "RivalManager"

func setup(m: Node) -> void:
	main = m
	Events.on("player_damage", _on_player_damage)
	Events.on("player_died", _on_player_died)
	Events.on("got_up", _on_got_up)
	Events.on("mob_killed", _on_mob_killed)
	Events.on("hud_hidden", _on_hud_hidden)
	Rival.no_tags = false
	trophies = Trophies.new()
	add_child(trophies)
	trophies.setup(self)

func _exit_tree() -> void:
	Events.off("player_damage", _on_player_damage)
	Events.off("player_died", _on_player_died)
	Events.off("got_up", _on_got_up)
	Events.off("mob_killed", _on_mob_killed)
	Events.off("hud_hidden", _on_hud_hidden)

# ── the records ──
static func records() -> Array:
	var r = Game.world_info.get("rivals")
	return r if r is Array else []

## the list to write in (a world that never had one gets it now, and not for being looked at)
static func book() -> Array:
	if not Game.world_info.get("rivals") is Array: Game.world_info["rivals"] = []
	return Game.world_info["rivals"]

static func living() -> Array:
	return records().filter(func(r) -> bool: return r is Dictionary and not r.has("beaten"))

static func find(id: int) -> Dictionary:
	for r in records():
		if r is Dictionary and int(r.get("id", -1)) == id: return r
	return {}

static func title(r: Dictionary) -> String:
	return Rival.title(r)

const WAYS := {
	"quick": "Faster than its kind.", "tough": "It takes a great deal of beating.", "keen": "It sees you from twice as far.",
	"sharpshooter": "It draws fast, and now and then looses two arrows.", "sunproof": "It wears a helmet: the sun won't stop it.",
	"venomous": "Its bite goes on hurting.", "splitter": "Its small ones hit hard."}
const MOVES := {"skeleton": "When a blue light grows in it, a volley is coming: get behind something, or run.",
	"zombie": "When it roars and glows, step aside: it charges straight on, and has to catch its breath after.",
	"spider": "When it rears up, move: it spits a web that holds your feet.",
	"slime": "When it lights up, be somewhere else: it leaps, and lands hard."}

## what the journal says of one, line by line, for somebody standing at (x, z)
static func told(r: Dictionary, at: Vector2) -> Array:
	var out := []
	var kills := int(r.get("kills", 1))
	var got := "It got you on day %d" % int(r.get("day", 1)) + ("." if kills < 2 else ", and %s." % ("once more since" if kills == 2 else ("twice more since" if kills == 3 else "%d more times since" % (kills - 1))))
	if r.has("beaten"): return ["A %s. %s" % [r.type, got], "You beat it on day %d." % int(r.beaten)]
	out.append("A %s%s. %s" % [r.type, ["", ", and a bolder one", ", and the worst of them"][clampi(int(r.get("rank", 1)), 1, 3) - 1], got])
	var way := Vector2(float(r.x), float(r.z)) - at
	out.append("Last seen to the %s, some %d blocks from here." % [Barrows.direction_word(way.x, way.y), maxi(roundi(way.length() / 10.0) * 10, 10)] if way.length() > 25.0 else "It lives right about here.")
	if shuns_the_sun(r): out.append("It only comes out after dark.")
	for t in r.get("traits", []): out.append(String(WAYS.get(t, "")))
	if int(r.get("rank", 1)) >= 2: out.append(String(MOVES[r.type]))
	return out

# ── who becomes one ──
## could this creature become a rival by killing you?
static func fits(m: Mob, mobs: Array) -> bool:
	if not TRAITS.has(m.type) or m.barrow != "" or (m.type == "slime" and m.size < 2) or not m.alive():
		return false
	for o: Mob in mobs:      # (the Knight's archers come when he calls)
		if bool(o.def.get("boss", false)) and o.alive() and o.body.pos.distance_to(m.body.pos) < BOSS_NEAR: return false
	return true

func _on_hud_hidden(d: Dictionary) -> void:
	Rival.no_tags = bool(d.get("hidden", false))
	for m in out.values(): m._tag_t = 0.0

func _on_player_damage(d: Dictionary) -> void:
	var by = d.get("mob", d.get("shooter"))
	if not by is Mob: return
	var now := Time.get_ticks_msec()
	_blows = _blows.filter(func(b) -> bool: return now - int(b[1]) < FIGHT_MS)
	_blows.append([by.get_instance_id(), now])
	if by is Rival and by.has("venomous") and d.has("mob"): _bitten()

func _on_player_died(d: Dictionary) -> void:
	var by = d.get("killer")
	if by == null or not is_instance_valid(by) or not by is Mob or not by.alive() or Game.difficulty() == "peaceful": return
	if by is Rival:
		if by.rival_id > 0: bested_by(by.rival_id)
		return
	if (main.dims != null and main.dims.dim != Dims.OVER) or not fits(by, main.mobs.mobs): return
	if living().size() >= MOST:
		_tell = "The %s that got you looks pleased with itself." % by.type
		return
	var r := born(by, how_it_was(by))
	if not r.is_empty(): _in_place_of(by, r)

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
	book().append(r)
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
	_tell = "%s has bested you %d times" % [r.name, r.kills]
	Events.emit_event("rival_grew", {"id": id, "rank": int(r.rank), "trait": more})
	main.call_deferred("save_game")

func _on_got_up(_d: Dictionary) -> void:
	_blows.clear()
	_venom = 0
	main.player.snared = 0.0
	for id in out.keys(): _put_away(id)          # they've walked off by now: each is at its lair again
	if _tell != "":
		Events.emit_event("toast", {"text": _tell})
		_tell = ""

## you beat it
func beaten(id: int) -> void:
	var r := find(id)
	if r.is_empty() or r.has("beaten"): return
	r["beaten"] = int(main.day)
	Events.emit_event("spawn_drop", {"id": TrophyModels.block_for(r.type), "count": 1, "delay": 0.4, "pos": _fell + Vector3(0, 0.6, 0)})
	if int(r.rank) >= MAX_RANK: Events.emit_event("spawn_drop", {"id": int(Data.item_ids.LOST_BREATH), "count": 1, "delay": 0.4, "pos": _fell + Vector3(0, 0.6, 0)})
	Events.emit_event("toast", {"text": "You beat %s" % title(r)})
	Events.emit_event("rival_beaten", {"id": id})
	main.call_deferred("save_game")

# ── the creatures ──
const COMES := 56.0              # you this near its lair: it's there
const GOES := 80.0               # and this far from where it is: put away
const NEW_DAWN := 0.6            # the undead come out once the light is lower than this

func _physics_process(dt: float) -> void:
	if main == null or main.get("mobs") == null or not Game.simulating(): return
	_sicken(dt)
	_look_t -= dt
	if _look_t > 0.0: return
	_look_t = 1.0
	_look()

## who should be out, and who shouldn't
func _look() -> void:
	var here: bool = main.dims == null or main.dims.dim == Dims.OVER
	var p := _flat(main.player.position)
	for id in out.keys():
		var m = out[id]
		if not is_instance_valid(m) or not main.mobs.mobs.has(m) or not m.alive():
			out.erase(id)
			continue
		if m.seen_now and not find(id).get("seen", true): find(id)["seen"] = true
		if not here or m.gone or m.body.pos.y < 1.0 or Game.difficulty() == "peaceful" or _flat(m.body.pos).distance_to(p) > GOES: _put_away(id)
	if not here or Game.difficulty() == "peaceful" or Game.state == Game.State.DEAD: return
	for r in living():
		var id := int(r.id)
		var at := Vector2(float(r.x) + 0.5, float(r.z) + 0.5)
		if out.size() >= MOST - 1 or out.has(id) or at.distance_to(p) > COMES: continue
		if Game.daylight > NEW_DAWN and shuns_the_sun(r): continue
		if not main.world.is_ready_at(floori(at.x), floori(at.y)): continue
		var y := ground(main.world, floori(at.x), floori(at.y))
		if y > 0: bring(r, EchoManager.stand_spot(main.world, Vector3(at.x, y, at.y)))

static func shuns_the_sun(r: Dictionary) -> bool:
	return r.type in ["zombie", "skeleton"] and not "sunproof" in r.traits

## where you'd stand on the open ground here (not up a tree); 0: nowhere
static func ground(w: VoxelWorld, x: int, z: int) -> int:
	for y in range(Blocks.CH - 3, 0, -1):
		var id := w.get_block(x, y, z)
		if w.is_solid(x, y, z) and not Items.is_leaves(id) and not Care._is_log(id): return y + 1
	return 0

## its creature, at this place
func bring(r: Dictionary, at: Vector3) -> Rival:
	var m := _make(String(r.type), at)
	m.configure(r)
	main.mobs.mobs.append(m)
	out[int(r.id)] = m
	return m

func _make(type: String, at: Vector3) -> Rival:
	var m := Rival.new()
	m.setup(type, MobManager.defs()[type], main.world, main.mobs)
	m.place(at)
	if main.world.is_ready_at(floori(at.x), floori(at.z)): m.refresh_light(main.world, Game.daylight, true)
	main.mobs.add_child(m)
	return m

## the one that got you is its Rival from that moment on: you look up and it has a name
func _in_place_of(was: Mob, r: Dictionary) -> void:
	var i: int = main.mobs.mobs.find(was)
	if i < 0: return
	var m := _make(was.type, was.body.pos)
	m.configure(r)
	_like(m, was)
	main.mobs.mobs[i] = m
	out[int(r.id)] = m
	was.queue_free()

static func _like(m: Mob, was: Mob) -> void:
	m.yaw = was.yaw
	m.target_yaw = was.yaw
	m.model.yaw_s = was.yaw
	m.body.vel = was.body.vel
	m.kb = was.kb

func _put_away(id: int) -> void:
	var m = out.get(id)
	out.erase(id)
	if m == null or not is_instance_valid(m): return
	find(id)["hp"] = 1.0             # (you left it, or it left you: it heals)
	main.mobs.remove(m)

## saved as hurt as it is: leaving the game doesn't heal it
func note_health() -> void:
	for id in out:
		if is_instance_valid(out[id]) and out[id].alive(): find(id)["hp"] = snappedf(out[id].hp / out[id].max_hp, 0.01)

func _on_mob_killed(d: Dictionary) -> void:
	for id in out.keys():
		var m = out[id]
		if not is_instance_valid(m) or m.alive() or not main.mobs.mobs.has(m): continue
		out.erase(id)
		if m.has("splitter"): _split(d.pos)
		_fell = d.pos
		# yours if you struck it down, or drove it into whatever did
		if d.get("by_player", false) or m.angry > 0.0: beaten(id)
		else: find(id)["hp"] = 1.0

## the small ones that sprang from a splitter just now
func _split(at: Vector3) -> void:
	for i in main.mobs.mobs.size():
		var s: Mob = main.mobs.mobs[i]
		if s.type != "slime" or s.size != 1 or s.age > 0.0 or s is Rival or s.body.pos.distance_to(at) > 2.0: continue
		var m := _make("slime", s.body.pos)
		m.configure_minion()
		_like(m, s)
		main.mobs.mobs[i] = m
		s.queue_free()

# ── venom ──
const VENOM_EVERY := 1.5
func _bitten() -> void:
	if _venom == 0: _venom_t = VENOM_EVERY
	_venom = Rival.VENOM_BITES

## half a heart at a time, and never your last
func _sicken(dt: float) -> void:
	if _venom <= 0: return
	_venom_t -= dt
	if _venom_t > 0.0: return
	_venom_t = VENOM_EVERY
	_venom -= 1
	if main.survival.health > 2.0: main.survival.damage(1.0, "The venom got you.", {"raw": true})
