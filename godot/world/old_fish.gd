class_name OldFish
extends RefCounted
## The old ones (docs/design/FISHING.md): here and there a deep, still water has one fish that is far older and bigger than the
## rest, with a name. What the seed made it, it is, and nothing you do changes that; once it's landed it's gone for good.
##
##   where        the Overworld is cut into squares of SQUARE blocks; most that have water deep enough, with a bank within a
##                throw, have one: a trout in a river, one of the others in a lake. Nothing in the land is changed for them.
##   the record   make(): {id: "f:sx,sz", kind, name, cm, season, wet, x, z}, or {}. NAMES, KINDS and the numbers here are
##                part of the seed's answer: changing one changes the fish of every world there is.
##   when         its kind's hours, in two seasons of the year (`season` and the one after), and either in fair weather or
##                while it's wet out. Then it's always there; at any other time nobody sees it.
##   what's kept  world_info "old_fish": id -> {told: day, found: day, caught: day}, each once it has happened.

const SQUARE := 448
const EDGE := 40
const SHARE := 0.8
const TRIES := 260
const DEEP := 4                    # blocks of water it needs
const THROW := 14                  # and land as near as this

## (read by a job as well as the game: never const. PROJECT_RULES, rule 6)
static var KINDS := {"carp": [112, 138], "reedpike": [138, 168], "glasseye": [118, 146], "sunfin": [84, 104], "trout": [88, 112]}
static var ORDER := ["carp", "reedpike", "glasseye", "sunfin"]
static var FIRST := ["Old", "Grandmother", "Uncle", "Lady", "Slow", "Silent", "Widow", "Patient"]
static var NAMES := {
	"carp": ["Puddinghead", "Mudwick", "Barrelback", "Dumpling", "Ladle"],
	"reedpike": ["Sliver", "Needlegrin", "Hookbreaker", "Rushlurk", "Longjaw"],
	"glasseye": ["Lanternlid", "Moonpenny", "Candlewick", "Nightglass", "Palelamp"],
	"trout": ["Specklejack", "Stonewarden", "Riffleback", "Thunderbrook", "Fernshadow"],
	"sunfin": ["Marigold", "Butterlamp", "Noonbell", "Brasspenny", "Honeyscale"],
}
static var PARTS := {"carp": ["day", "noon"], "reedpike": ["dusk"], "glasseye": ["night"], "sunfin": ["noon"], "trout": ["dusk", "day", "noon"]}

static func square_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / SQUARE), floori(z / SQUARE))

## from the seed and the square, and nothing else
static func make(g: WorldGen, seed_: int, sx: int, sz: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_, sx, sz, 73])
	if rng.randf() > SHARE: return {}
	var lake_kind: String = ORDER[rng.randi() % ORDER.size()]
	var a := rng.randi() % FIRST.size(); var b := rng.randi() % 5
	var big := rng.randf()
	var season := rng.randi() % 2          # (spring and summer, or summer and autumn: in winter much of it is under ice)
	var wet := rng.randf() < 0.4
	var river := Vector2i.MAX
	var lake := Vector2i.MAX
	for i in TRIES:
		var x := sx * SQUARE + rng.randi_range(EDGE, SQUARE - EDGE)
		var z := sz * SQUARE + rng.randi_range(EDGE, SQUARE - EDGE)
		if g.surface_height(x, z) > Blocks.SEA - DEEP: continue
		var runs: bool = g.river_way(x, z).length() > 0.05
		if runs and (river != Vector2i.MAX or g.river_way(x, z).length() < Fishes.RUNNING): continue
		var bank := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			bank = bank or g.surface_height(x + d.x * THROW, z + d.y * THROW) > Blocks.SEA
		if not bank: continue
		if runs: river = Vector2i(x, z)
		elif closed_in(g, x, z): lake = Vector2i(x, z); break      # (a lake is rarer: it goes first)
	var at := lake if lake != Vector2i.MAX else river
	if at == Vector2i.MAX: return {}
	var kind := lake_kind if lake != Vector2i.MAX else "trout"
	return {"id": "f:%d,%d" % [sx, sz], "kind": kind, "name": "%s %s" % [FIRST[a], NAMES[kind][b]], "cm": roundi(lerpf(KINDS[kind][0], KINDS[kind][1], big)),
		"season": season, "wet": wet, "x": at.x, "z": at.y}

## a lake and not the sea (the land itself knows no difference): shores on three sides at least
static func closed_in(g: WorldGen, x: int, z: int) -> bool:
	var n := 0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for far in range(THROW, 100, 11):
			if g.surface_height(x + d.x * far, z + d.y * far) > Blocks.SEA: n += 1; break
	return n >= 3

## is it about? when: Fishes.time_of
static func out(r: Dictionary, when: Dictionary) -> bool:
	if when.is_empty() or when.storm or bool(when.wet) != bool(r.wet) or not when.part in PARTS[r.kind]: return false
	return when.tropic or when.season == r.season or when.season == r.season + 1

# ── what you know of them ──
static func notes() -> Dictionary:
	var n = Game.world_info.get("old_fish")
	return n if n is Dictionary else {}

static func note_of(id: String) -> Dictionary:
	var n = notes().get(id)
	return n if n is Dictionary else {}

static func is_caught(id: String) -> bool:
	return note_of(id).has("caught")

static func note(id: String, what: String, day: int) -> void:
	if not Game.world_info.get("old_fish") is Dictionary: Game.world_info["old_fish"] = {}
	var all: Dictionary = Game.world_info["old_fish"]
	if not all.get(id) is Dictionary: all[id] = {}
	all[id][what] = day

## when to look for it, in words
static func hours(r: Dictionary) -> String:
	var part: String = {"carp": "by day", "reedpike": "at dawn and at dusk", "glasseye": "at night", "sunfin": "at noon", "trout": "from dawn to dusk"}[r.kind]
	return "%s, %s, %s" % ["In spring and summer" if r.season == 0 else "In summer and autumn", part, "when it rains or has just rained" if r.wet else "in dry weather"]

## what the journal says of one, line by line, for somebody standing at `at`
static func told(r: Dictionary, at: Vector2) -> Array[String]:
	var n := note_of(r.id)
	var what := Data.name_of(int(Data.item_ids[Fish.KINDS[r.kind].item]))
	if n.has("caught"): return ["A %s, %d cm. You landed it on day %d." % [what, int(r.cm), int(n.caught)]]
	var way := Vector2(r.x, r.z) - at
	var where := "to the %s, some %d blocks from here" % [Barrows.direction_word(way.x, way.y), maxi(roundi(way.length() / 10.0) * 10, 10)] if way.length() > 25.0 else "right about here"
	var out_: Array[String] = ["%s. Its water is %s." % ["A %s, %d cm by the look of it" % [what, int(r.cm)] if n.has("found") else "You've only heard of it", where], hours(r) + "."]
	if n.has("found"): out_.append("It will take out all your line: walk after it. A rod gives you more time.")
	return out_
