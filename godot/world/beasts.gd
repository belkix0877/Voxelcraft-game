class_name BeastManager
extends Node
## Named beasts (docs/design/NAMED-BEASTS.md): every world has creatures with a name of their own, each at home in one place,
## from the day the world is made. The further from the start they live, the worse they are.
##
## THE RULE: a beast is what the seed made it, and nothing that happens in the game changes that. Your deaths, your wins and
## the bosses you beat change no beast, and none knows of another. (beast_at() gives read-only records, so nothing can.)
##
##   where        the Overworld is cut into squares of SQUARE blocks; about two in three have one, EDGE or more from the
##                square's rim, so any two are twice that apart, and you never meet two at home at once. On good_land(), START_FREE or more from the world's start.
##                Nothing in the land is changed for them, so worlds of every age have them.
##   the record   beast_at(sx, sz): {id: "sx,sz", type, name, epithet, traits, strength (1 to 3), x, z}, or {}. Always the same
##                for the same world, whatever was asked before. NAMES, EPITHETS, LAND, TRAITS and the numbers below are part
##                of the seed's answer: changing one changes the beasts of every world there is (test_beasts.gd watches it).
##   what's kept  world.json "beasts": id -> {told: day, found: day, beaten: day}, each once it has happened. That is about you.
##                A beaten one is dead: it never comes back, and nobody takes its place.
##   the creature its Beast (entities/beast.gd) is made whenever you come near its home, and put away when you've gone.
##
## main.gd owns one (main.beasts) while a world is open: setup() after the mobs and dimensions exist.

const SQUARE := 384
const EDGE := 60
const SHARE := 0.67              # of the squares that have one
const START_FREE := 200.0        # none lives nearer than this to the world's start
const VILLAGE_FREE := 80.0
const TRIES := 12                # places looked at in a square
static var STRONGER := [700.0, 1600.0]      # from the world's start: this far off they have strength 2, then 3

## These lists are read by a job and by the game at once, so none may be a const: Godot 4.3 mixes up what two threads read from
## a constant list, and breaks it (test_worker_tables_not_read_only). Nobody changes them.
## what each kind can be. NUMBERS only make it more of what it is: one of those at most
static var TRAITS := {
	"zombie": ["quick", "tough", "keen", "sunproof"],
	"skeleton": ["sharpshooter", "quick", "tough", "keen", "sunproof"],
	"spider": ["venomous", "quick", "tough", "keen"],
	"slime": ["splitter", "quick", "tough"],
}
static var KINDS := ["zombie", "skeleton", "spider", "slime"]
static var NUMBERS := ["quick", "tough", "keen"]

## a name is one of the first with one of the second; "" between them for those that grow together
static var NAMES := {
	"zombie": [["Old", "Sour", "Muddy", "Slow", "Gaunt", "Low", "Sallow", "Crooked", "Hollow"], " ", ["Marrow", "Hob", "Mutter", "Gristle", "Clod", "Barley", "Turnip", "Harrow", "Stubble"]],
	"skeleton": [["Grim", "Pale", "Dry", "Thin", "Loose", "Chalk", "Brittle", "Lank", "Cold"], " ", ["Rattle", "Knuckle", "Tallow", "Shank", "Clatter", "Reed", "Splinter", "Quill", "Latch"]],
	"spider": [["Skitter", "Thread", "Hush", "Needle", "Dust", "Creep", "Tangle", "Rafter", "Spindle"], "", ["jack", "wick", "shade", "toe", "weft", "lace", "thorn", "moth", "skein"]],
	"slime": [["Moss", "Bog", "Sump", "Puddle", "Dew", "Glum", "Fen", "Silt", "Murk"], "", ["gut", "wobble", "belly", "drip", "lump", "quake", "jowl", "slop", "dollop"]],
}
static var EPITHETS := {
	"quick": ["the Swift", "the Never-Late"], "tough": ["the Unbroken", "the Scarred"], "keen": ["the Watchful", "the One-Eyed"],
	"sharpshooter": ["the Steady-Handed", "Twice-Strung"], "sunproof": ["the Helmed", "the Unburnt"],
	"venomous": ["the Bitter", "the Green-Fanged"], "splitter": ["the Many", "the Uncounted"],
}
## and those that come from the land one lives in (John's; looked up, no known character has any of them)
static var LAND := {
	WorldGen.BIOME_PLAINS: ["the Hedgeborn", "the Haywalker", "the Fieldworn", "the Long-Grass"],
	WorldGen.BIOME_FOREST: ["the Mossbacked", "the Rootbound", "the Fernhide", "the Underbough"],
	WorldGen.BIOME_BIRCH: ["the Paperskin", "the Pale-Barked", "the Curl-Bark", "the Ringbark"],
	WorldGen.BIOME_TAIGA: ["the Needlecoat", "the Pinewalker", "the Resin-Stained", "the Sprucehide"],
	WorldGen.BIOME_SNOWY: ["the Rimed", "the Snow-Crusted", "the Frostbitten", "the Icebound"],
	WorldGen.BIOME_DESERT: ["the Sun-Cracked", "the Sand-Scoured", "the Dustcoat", "the Parched"],
	WorldGen.BIOME_MOUNTAINS: ["the Cliffborn", "the Scree-Footed", "the Crag-Hide", "the Windworn"],
}

var main: Node
var out := {}                    # a beast's id -> its Beast, while that is in the world
var trophies: Trophies
var folk: Everybody = null            # you, and friends in this world
var _known := {}                 # Vector2i square -> its record ({}: none)
var _look_t := 1.0
var _fell := Vector3.ZERO        # where the last one beaten went down
var _venom := 0                  # bites of venom still to come
var _venom_t := 0.0

func _init() -> void:
	name = "BeastManager"

func setup(m: Node) -> void:
	main = m
	folk = Everybody.new(m)
	Events.on("player_damage", _on_player_damage)
	Events.on("got_up", _on_got_up)
	Events.on("mob_killed", _on_mob_killed)
	Events.on("hud_hidden", _on_hud_hidden)
	Beast.no_tags = false
	trophies = Trophies.new()
	add_child(trophies)
	trophies.setup(self)

func _exit_tree() -> void:
	Events.off("player_damage", _on_player_damage)
	Events.off("got_up", _on_got_up)
	Events.off("mob_killed", _on_mob_killed)
	Events.off("hud_hidden", _on_hud_hidden)

# ── who lives where ──
## the Overworld's own land (the world's generator is another one while you're in the Emberdeep or the Skyreach), and where
## the world begins
func gen() -> WorldGen:
	if _gen == null:
		var w: VoxelWorld = main.world
		_gen = w.gen
		if _gen is EmberGen or _gen is SkyGen:
			_gen = Dims.make_gen(Dims.OVER, w.world_seed)
			_gen.gen_version = w.gen_version
	return _gen
var _gen: WorldGen

func start() -> Vector2:
	if _start == Vector2.INF:
		var at: Vector3 = main.survival.world_spawn
		_start = _flat(at if at != Vector3.ZERO else gen().find_spawn())      # (some old saves don't say)
	return _start
var _start := Vector2.INF

## the beast of a square, or {}
func beast_at(sx: int, sz: int) -> Dictionary:
	var k := Vector2i(sx, sz)
	if not _known.has(k): _known[k] = make(gen(), start(), sx, sz)
	return _known[k]

## the squares round (x, z) that nobody has asked for yet are worked out on another thread, so that no villager you talk to and
## no step you take has to wait for them (a square is a fraction of a millisecond, or fifteen when it holds a new village)
func _ahead(x: float, z: float) -> void:
	if _job >= 0:
		if not WorkerThreadPool.is_task_completed(_job): return
		_done()
	var ask := []
	var a := square_of(x - HEARD_OF, z - HEARD_OF)
	var b := square_of(x + HEARD_OF, z + HEARD_OF)
	for sz in range(a.y, b.y + 1):
		for sx in range(a.x, b.x + 1):
			if not _known.has(Vector2i(sx, sz)): ask.append(Vector2i(sx, sz))
	if ask.is_empty(): return
	var g := gen()
	var from := start()
	_got = {}
	var got := _got
	_job = WorkerThreadPool.add_task(func() -> void:
		for q: Vector2i in ask: got[q] = make(g, from, q.x, q.y))
var _job := -1
var _got := {}

func _done() -> void:
	if _job < 0: return
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	for q in _got:
		if not _known.has(q): _known[q] = _got[q]

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _job >= 0: WorkerThreadPool.wait_for_task_completion(_job)

static func square_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / SQUARE), floori(z / SQUARE))

## from the seed and the square, and nothing else
static func make(g, from: Vector2, sx: int, sz: int) -> Dictionary:
	var h := func(k: int) -> float: return g.structures._hf(sx, k, sz, 947)
	var pick := func(list: Array, k: int): return list[int(h.call(k) * list.size())]
	if h.call(1) >= SHARE: return {}
	var home := Vector2i.MAX
	for i in TRIES:
		var at := Vector2i(sx * SQUARE + EDGE + int(h.call(10 + i * 2) * (SQUARE - 2 * EDGE)), sz * SQUARE + EDGE + int(h.call(11 + i * 2) * (SQUARE - 2 * EDGE)))
		if Vector2(at).distance_to(from) < START_FREE or not good_land(g, at.x, at.y): continue
		home = at
		break
	if home == Vector2i.MAX: return {}
	var type: String = pick.call(KINDS, 2)
	var strength := strength_at(Vector2(home).distance_to(from))
	var traits := []
	for i in strength:
		var numbered := traits.any(func(t) -> bool: return t in NUMBERS)
		var can: Array = TRAITS[type].filter(func(t) -> bool: return not t in traits and not (numbered and t in NUMBERS))
		if not can.is_empty(): traits.append(pick.call(can, 40 + i))
	var n: Array = NAMES[type]
	var called: Array = LAND.get(g.biome_at(home.x, home.y), [])
	if called.is_empty() or h.call(5) < 0.5: called = EPITHETS[traits[0]]
	traits.make_read_only()
	var turn: float = g.structures._hf(home.x, 7, home.y, 947) * TAU
	var r := {"id": "%d,%d" % [sx, sz], "type": type, "name": String(pick.call(n[0], 3)) + String(n[1]) + String(pick.call(n[2], 4)),
		"epithet": pick.call(called, 6), "traits": traits, "strength": strength, "x": home.x, "z": home.y,
		"off": Vector2(sin(turn), cos(turn)) * (15.0 + 30.0 * g.structures._hf(home.x, 8, home.y, 947))}
	r.make_read_only()
	return r

static func strength_at(far: float) -> int:
	return 1 if far < STRONGER[0] else 2 if far < STRONGER[1] else 3

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## dry, level enough to walk about on, and no village's doorstep
static func good_land(g, x: int, z: int) -> bool:
	var h: int = g.surface_height(x, z)
	if h <= WorldGen.SEA or h > 100: return false
	for d in [[6, 0], [-6, 0], [0, 6], [0, -6]]:
		var o: int = g.surface_height(x + d[0], z + d[1])
		if o <= WorldGen.SEA or absi(o - h) > 5: return false
	# (nearest_village looks at 25 regions round about, and that can take 40 ms)
	var far := int(VILLAGE_FREE)
	return not g.structures.villages_near(x - far, z - far, x + far, z + far).any(func(v) -> bool: return Vector2(float(v.x) - x, float(v.z) - z).length() < VILLAGE_FREE)

static func title(r: Dictionary) -> String:
	return Beast.title(r)

## its name where the sentence goes on about it ("Grim Rattle, the One-Eyed, lives there")
static func who(r: Dictionary) -> String:
	return title(r) + ("," if String(r.epithet).begins_with("the ") else "")

## all whose home is within `far` of (x, z), the nearest first
func around(x: float, z: float, far: float) -> Array:
	var some := []
	var a := square_of(x - far, z - far)
	var b := square_of(x + far, z + far)
	for sz in range(a.y, b.y + 1):
		for sx in range(a.x, b.x + 1):
			var r := beast_at(sx, sz)
			if not r.is_empty() and home_of(r).distance_to(Vector2(x, z)) <= far: some.append(r)
	some.sort_custom(func(p, q) -> bool: return home_of(p).distance_squared_to(Vector2(x, z)) < home_of(q).distance_squared_to(Vector2(x, z)))
	return some

static func home_of(r: Dictionary) -> Vector2:
	return Vector2(float(r.x) + 0.5, float(r.z) + 0.5)

## the middle of its circle on the map, and what the journal measures to: once you've found it its home, before that a place
## 15 to 45 blocks beside it, so that neither gives the home away
static func about(r: Dictionary) -> Vector2:
	return home_of(r) + (Vector2.ZERO if note_of(r.id).has("found") else r.get("off", Vector2.ZERO))

# ── what you know of them ──
static func notes() -> Dictionary:
	var n = Game.world_info.get("beasts")
	return n if n is Dictionary else {}

static func note_of(id: String) -> Dictionary:
	var n = notes().get(id)
	return n if n is Dictionary else {}

static func is_beaten(id: String) -> bool:
	return note_of(id).has("beaten")

func _note(id: String, what: String) -> void:
	if not Game.world_info.get("beasts") is Dictionary: Game.world_info["beasts"] = {}
	var all: Dictionary = Game.world_info["beasts"]
	if not all.get(id) is Dictionary: all[id] = {}
	all[id][what] = int(main.day)

func find(id: String) -> Dictionary:
	var at := id.split(",")
	return beast_at(int(at[0]), int(at[1])) if at.size() == 2 and at[0].is_valid_int() and at[1].is_valid_int() else {}

## the ones you've heard of, found or beaten: those still about first, then the beaten, the latest on top
func known() -> Array:
	var about := []
	var dead := []
	for id: String in notes():
		var r := find(id)
		if not r.is_empty(): (dead if is_beaten(id) else about).append(r)
	dead.sort_custom(func(p, q) -> bool: return int(note_of(p.id).beaten) > int(note_of(q.id).beaten))
	return about + dead

func found(id: String) -> void:
	if note_of(id).has("found"): return
	_note(id, "found")
	Events.emit_event("toast", {"text": "You have found %s · noted in your Journal" % title(find(id))})
	Events.emit_event("beast_found", {"id": id})
	Events.emit_event("journal_changed", {})

func beaten(id: String) -> void:
	var r := find(id)
	if r.is_empty() or is_beaten(id): return
	if not note_of(id).has("found"): _note(id, "found")
	_note(id, "beaten")
	var at := _fell + Vector3(0, 0.6, 0)
	Events.emit_event("spawn_drop", {"id": TrophyModels.block_for(r.type), "count": 1, "delay": 0.4, "pos": at})
	if r.strength >= 3: Events.emit_event("spawn_drop", {"id": int(Data.item_ids.LOST_BREATH), "count": 1, "delay": 0.4, "pos": at})
	Events.emit_event("toast", {"text": "You beat %s" % title(r)})
	Events.emit_event("beast_beaten", {"id": id})
	main.call_deferred("save_game")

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
	var note := note_of(r.id)
	if note.has("beaten"): return ["A %s. You beat it on day %d." % [r.type, int(note.beaten)]]
	var says := []
	var way := about(r) - at
	var where := "to the %s, some %d blocks from here" % [Barrows.direction_word(way.x, way.y), maxi(roundi(way.length() / 10.0) * 10, 10)]
	if not note.has("found"): return ["You've only heard of it. It should be somewhere %s." % where if way.length() > HINT else "You've only heard of it. It should be somewhere about here."]
	says.append("A %s%s. You found it on day %d." % [r.type, ["", ", and a strong one", ", and as strong as they come"][r.strength - 1], int(note.found)])
	says.append("It lives %s." % where if way.length() > 25.0 else "It lives right about here.")
	if shuns_the_sun(r): says.append(_hours(r))
	for t in r.traits: says.append(String(WAYS[t]))
	if r.strength >= 2: says.append(String(MOVES[r.type]))
	return says

## when one that shuns the sun is out. Past the polar circle that changes with the year: at midsummer it has two minutes round midnight
static func _hours(r: Dictionary) -> String:
	var s := Seasons.current
	if s != null and s.world != null:
		var lat := clampf(Seasons.latitude(home_of(r).y, s.world.gen_version), -Seasons.SUN_LIMIT, Seasons.SUN_LIMIT)
		var lean := Seasons.sun_lean(s.year_day())
		if Seasons.on_sky(lat, PI, lean).y > 0.0: return "It shuns the light, and the sun doesn't set there now: look around midnight, when it's at its lowest."
		if Seasons.on_sky(lat, 0.0, lean).y < 0.0: return "It shuns the light, but the sun doesn't rise there now: it can be out at any hour."
	return "It only comes out after dark."

# ── what villagers say ──
const HEARD_OF := 640.0          # as far off as a village has heard of one
const HINT := 70                 # the map's search circle; its middle is 15 to 45 blocks off the home

## what somebody at (x, z) says of the nearest one you haven't found: {id, text}, or {}
func rumour(x: float, z: float) -> Dictionary:
	if gen().structures == null or Game.difficulty() == "peaceful": return {}
	for r: Dictionary in around(x, z, HEARD_OF):
		if note_of(r.id).has("found"): continue
		var way := home_of(r) - Vector2(x, z)
		var where := Barrows.landmark(gen().biome_at(r.x, r.z))
		where = (where + " " if where != "" else "") + "to the " + Barrows.direction_word(way.x, way.y)
		var far := Barrows.distance_word(way.length())
		var k := (absi(r.x) + absi(r.z)) % 3
		var says: Array = ["We don't go %s any more. %s lives there, %s from here.", "There's one %s that has a name: %s. It's %s, and that's near enough for me.",
			"If you're heading %s, mind %s. It's %s from here."]
		return {"id": r.id, "text": says[k] % [where, who(r) if k == 0 else title(r), far]}
	return {}

## the villager's words for you, once the Barrow they know of is no news to you (Villager.talk). It goes in the journal and on
## the map
func word(x: float, z: float, barrow := {}) -> String:
	var j = main.get("journal")
	if not barrow.is_empty() and j != null and not j.rumours.has("%d:%d" % [barrow.rx, barrow.rz]): return ""
	var r := rumour(x, z)
	if r.is_empty(): return ""
	if not note_of(r.id).has("told"):
		_note(r.id, "told")
		Events.emit_event("toast", {"text": "%s · noted in your Journal" % r.text})
		Events.emit_event("journal_changed", {})
	return r.text

## the circles on the map, as Navigation.rumour_rings gives them: wide round one you've only heard of, its own ground round one you've found
func rings() -> Array[Dictionary]:
	var some: Array[Dictionary] = []
	for r: Dictionary in known():
		if is_beaten(r.id): continue
		var seen := note_of(r.id).has("found")
		some.append({"centre": about(r), "r": Beast.LEASH if seen else float(HINT), "beast": title(r), "ink": Beast.TAG_COLORS[r.strength - 1] if seen else Color(0.83, 0.79, 0.7),
			"text": who(r) + (" lives here" if seen else " is somewhere about here")})
	return some

# ── what happens ──
func _on_hud_hidden(d: Dictionary) -> void:
	Beast.no_tags = bool(d.get("hidden", false))
	for m in out.values(): m._tag_t = 0.0

func _on_player_damage(d: Dictionary) -> void:
	var by = d.get("mob")
	if by is Beast and by.has("venomous"): _bitten()

func _on_got_up(_d: Dictionary) -> void:
	_venom = 0
	main.player.snared = 0.0

# ── the creatures ──
const COMES := 56.0              # you this near its home: it's there
const GOES := 80.0               # and this far from where it is: put away
const NEW_DAWN := 0.6            # the undead come out once the light is lower than this

func _physics_process(dt: float) -> void:
	if main == null or main.get("mobs") == null or not Game.simulating(): return
	_sicken(dt)
	_look_t -= dt
	if _look_t > 0.0: return
	_look_t = 1.0
	for who: Player in folk.all(): _ahead(who.position.x, who.position.z)
	_look()

## who should be out, and who shouldn't
func _look() -> void:
	var here: bool = main.dims == null or main.dims.dim == Dims.OVER
	var people := folk.all()
	for id in out.keys():
		var m = out[id]
		if not is_instance_valid(m) or not main.mobs.mobs.has(m) or not m.alive():
			out.erase(id)
			continue
		if m.seen_now: found(id)
		if not here or m.gone or m.body.pos.y < 1.0 or Game.difficulty() == "peaceful" or people.all(func(who: Player) -> bool: return _flat(m.body.pos).distance_to(_flat(who.position)) > GOES): _put_away(id)
	if not here or Game.difficulty() == "peaceful" or folk.all_down(): return
	var near := []
	for who: Player in people:
		if not folk.down(who): near.append_array(around(who.position.x, who.position.z, COMES))
	for r: Dictionary in near:
		if out.has(r.id) or is_beaten(r.id): continue
		if Game.daylight > NEW_DAWN and shuns_the_sun(r): continue
		if not main.world.is_ready_at(r.x, r.z): continue
		var at := spot(main.world, r.x, r.z)
		if at.y > 0.0: bring(r, at)

static func shuns_the_sun(r: Dictionary) -> bool:
	return r.type in ["zombie", "skeleton"] and not "sunproof" in r.traits

## where you'd stand on the open ground here (not up a tree); 0: nowhere
static func ground(w: VoxelWorld, x: int, z: int) -> int:
	for y in range(Blocks.CH - 3, 0, -1):
		var id := w.get_block(x, y, z)
		if w.is_solid(x, y, z) and not Items.is_leaves(id) and not Care._is_log(id): return y + 1
	return 0

## the nearest place to (x, z) with room for the widest of them on the ground, or a block above it (on a slope). A home can be in
## a wood: then it's in a gap between the trees. What doesn't fit where it's put is pushed up out of the branches, block by
## block, to the top of the tree. y is 0 when there's no gap within nine blocks
static func spot(w: VoxelWorld, x: int, z: int) -> Vector3:
	for r in 10:
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r: continue
				var y := ground(w, x + dx, z + dz)
				if y <= 0: continue
				for up in 2:
					if _room(w, x + dx, y + up, z + dz): return Vector3(x + dx + 0.5, y + up, z + dz + 0.5)
	return Vector3.ZERO

static func _room(w: VoxelWorld, x: int, y: int, z: int) -> bool:
	for i in 18:
		var bx := x - 1 + i % 3
		var bz := z - 1 + i / 3 % 3
		if w.is_solid(bx, y + i / 9, bz) or Blocks.model[w.get_block(bx, y + i / 9, bz)] == Blocks.M_LIQUID: return false
	return true

## its creature, at this place
func bring(r: Dictionary, at: Vector3) -> Beast:
	var m := Beast.new()
	m.setup(r.type, MobManager.defs()[r.type], main.world, main.mobs)
	m.place(at)
	if main.world.is_ready_at(floori(at.x), floori(at.z)): m.refresh_light(main.world, Game.daylight, true)
	main.mobs.add_child(m)
	m.configure(r)
	main.mobs.mobs.append(m)
	out[r.id] = m
	return m

func _put_away(id: String) -> void:
	var m = out.get(id)
	out.erase(id)
	if m != null and is_instance_valid(m): main.mobs.remove(m)

func _on_mob_killed(d: Dictionary) -> void:
	for id in out.keys():
		var m = out[id]
		if not is_instance_valid(m) or m.alive() or not main.mobs.mobs.has(m): continue
		out.erase(id)
		_fell = d.pos
		# yours if you struck it down, or drove it into whatever did. If not, it's at home again another time
		if d.get("by_player", false) or m.angry > 0.0: beaten(id)

# ── venom ──
const VENOM_EVERY := 1.5
func _bitten() -> void:
	if _venom == 0: _venom_t = VENOM_EVERY
	_venom = Beast.VENOM_BITES

## half a heart at a time, and never your last
func _sicken(dt: float) -> void:
	if _venom <= 0: return
	_venom_t -= dt
	if _venom_t > 0.0: return
	_venom_t = VENOM_EVERY
	_venom -= 1
	if main.survival.health > 2.0: main.survival.damage(1.0, "The venom got you.", {"raw": true})
