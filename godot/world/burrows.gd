class_name Burrows
extends RefCounted
## The Mossling's burrow trips (docs/design/BURROW-TRIPS.md): you send it digging, it's gone until the next morning, and
## comes home with finds or without, sound or hurt. This file keeps the odds, the finds and what has to be remembered from
## one trip to the next; the going and coming itself is in entities/mossling.gd.
##
## A trip is settled the moment it leaves and saved with the Mossling, and the dice go by the world's seed and the number
## of the trip, so loading an older save changes nothing. Whatever is kept says whose Mossling it is ("whose").

# ── the numbers, all in one place ──
## out of 100 trips: safe with finds, safe and empty-handed, hurt with finds, hurt and empty-handed
const ODDS := {"none": [65, 17, 13, 5], "food": [70, 15, 11, 4], "favourite": [75, 13, 9, 3]}
const SCRAP := 0.25                      # one bag in four has a scrap of a map in it...
const SCRAP_LATEST := 6                  # ...and the sixth without one always does
const THINGS := Vector2i(3, 5)           # so many things in a bag
const HURT := 0.25                       # hurt: it comes home with this much of its health
const FIT := 0.9                         # fit to go (or no longer limping) from this much of it
const DAWN := 0.25                       # the hour it comes home, as part of a day...
const DUSK := 0.72                       # ...and the last one it sets out at
## what it finds, by the land it left from: [item, fewest, most, weight], and the rare things: [item, chance in a bag]
const FINDS := {
	"green": {"common": [["SEEDS", 1, 3, 0.4], ["BONE_MEAL", 1, 2, 0.3], ["COAL", 1, 2, 0.3]], "rare": [["AMBER", 0.12]]},
	"sand": {"common": [["CLAY_BALL", 1, 3, 0.45], ["BONE", 1, 2, 0.35], ["IRON_DUST", 1, 1, 0.2]], "rare": [["GOLD_DUST", 0.1]]},
	"cold": {"common": [["COAL", 1, 2, 0.6], ["IRON_DUST", 1, 1, 0.4]], "rare": [["DIAMOND", 0.02], ["GOLD_DUST", 0.1]]},
}
const EARTH: Array[int] = [Blocks.GRASS, Blocks.DIRT, Blocks.SAND, Blocks.SNOW_GRASS]      # what it can dig into

const YOU := "player"                    # the one player there is, until there are more

## the button on its card. Off until the whole trip is in: its moves, the bag, the map scrap and the rooms
static var offered := false

var world_seed := 0
var today := 0.0                         # the day and its hours as one number (main.gd)
var logs := {}                           # whose -> {"trips", "blanks" (empty ones running), "bags" (since the last scrap)}
var bags: Array = []                     # brought home and not opened yet: [{"whose", "items": [{id, count}], "scrap", "at"}]

func _init(seed_value := 0, saved = null) -> void:
	world_seed = seed_value
	if not saved is Dictionary:
		return
	var l = saved.get("logs")
	if l is Dictionary:
		for who in l:
			if l[who] is Dictionary:
				logs[String(who)] = {"trips": int(l[who].get("trips", 0)), "blanks": int(l[who].get("blanks", 0)), "bags": int(l[who].get("bags", 0))}
	var b = saved.get("bags")
	if b is Array:
		for x in b:
			if x is Dictionary:
				bags.append({"whose": String(x.get("whose", YOU)), "items": _stacks(x.get("items")), "scrap": bool(x.get("scrap", false)),
					"at": WorldSave.v3(WorldSave.to_v3(x.get("at")))})

func to_dict() -> Dictionary:
	return {"logs": logs.duplicate(true), "bags": bags.duplicate(true)}

func log_of(whose: String) -> Dictionary:
	if not logs.has(whose):
		logs[whose] = {"trips": 0, "blanks": 0, "bags": 0}
	return logs[whose]

# ── the rules (pure, for the tests) ──
## which lunch it is: "none", "food" or "favourite"
static func lunch_kind(id: int, favourite_key: String) -> String:
	if id <= 0 or Mossling.heal_of(id, favourite_key) <= 0.0:
		return "none"
	return "favourite" if Mossling.item_key(id) == favourite_key else "food"

## how a throw of 0..100 turns out. A better lunch never turns the same throw into a worse trip
static func outcome(throw: float, lunch: String) -> Dictionary:
	var odds: Array = ODDS.get(lunch, ODDS.none)
	var i := 0
	while i < 3 and throw >= float(odds[i]):
		throw -= float(odds[i])
		i += 1
	return {"hurt": i >= 2, "finds": i == 0 or i == 2}

## the land a biome counts as: "green", "sand" or "cold"
static func land_of(biome: int) -> String:
	match biome:
		WorldGen.BIOME_OCEAN, WorldGen.BIOME_BEACH, WorldGen.BIOME_DESERT, WorldGen.BIOME_RIVER: return "sand"
		WorldGen.BIOME_SNOWY, WorldGen.BIOME_MOUNTAINS, WorldGen.BIOME_TAIGA: return "cold"
	return "green"

## three to five things from that land, the same kinds put together: [{id, count}]
static func fill_bag(land: String, rng: RandomNumberGenerator) -> Array:
	var from: Dictionary = FINDS.get(land, FINDS.green)
	var got := {}
	var n := rng.randi_range(THINGS.x, THINGS.y)
	for r in from.rare:
		if rng.randf() < float(r[1]):
			got[r[0]] = 1
			n -= 1
			break
	for i in n:
		var w := rng.randf()
		var pick: Array = from.common[0]
		for f in from.common:
			pick = f
			w -= float(f[3])
			if w <= 0.0: break
		got[pick[0]] = int(got.get(pick[0], 0)) + rng.randi_range(int(pick[1]), int(pick[2]))
	var out := []
	for key in got:
		var id := int(Data.item_ids.get(String(key), -1))
		if id > 0: out.append({"id": id, "count": got[key]})
	return out

# ── a trip ──
## settles a trip that starts now. The first is always safe, with finds and a scrap; never two empty ones running
func plan(whose: String, lunch: String, land: String) -> Dictionary:
	var l := log_of(whose)
	l.trips += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, whose, l.trips])
	var throw := rng.randf() * 100.0
	var scrap := rng.randf() < SCRAP
	var items := fill_bag(land, rng)
	var how := outcome(throw, lunch)
	if l.trips == 1:
		how = {"hurt": false, "finds": true}
		scrap = true
	elif l.blanks > 0:
		how.finds = true
	l.blanks = 0 if how.finds else l.blanks + 1
	if how.finds:
		l.bags += 1
		scrap = scrap or l.bags >= SCRAP_LATEST
		if scrap: l.bags = 0
	return {"whose": whose, "left": today, "due": floorf(today) + 1.0 + DAWN, "hurt": how.hurt,
		"items": items if how.finds else [], "scrap": scrap and how.finds, "told": false}

## it's home: what it carried waits by your bed
func bring(trip: Dictionary, at: Vector3) -> void:
	if not (trip.items as Array).is_empty():
		bags.append({"whose": trip.whose, "items": trip.items, "scrap": trip.scrap, "at": WorldSave.v3(at)})

## true if it's light enough to set out
func daylight() -> bool:
	var hour := fposmod(today, 1.0)
	return hour >= DAWN and hour <= DUSK

## a saved trip as it was, or {} if it isn't one
static func tidy(d) -> Dictionary:
	if not d is Dictionary or not d.has("due"):
		return {}
	return {"whose": String(d.get("whose", YOU)), "left": float(d.get("left", 0.0)), "due": float(d.due), "hurt": bool(d.get("hurt", false)),
		"items": _stacks(d.get("items")), "scrap": bool(d.get("scrap", false)), "told": bool(d.get("told", false))}

## a torn piece of map between its teeth: old paper with a few lines of ink and a ring round one spot
static func scrap_in_mouth(model: MobModel) -> Node3D:
	var head := model.part_index("jaw")
	if head < 0:
		return null
	var img := Image.create(14, 10, false, Image.FORMAT_RGBA8)
	for y in 10:
		for x in 14:
			var torn := (x == 0 and y % 3 != 1) or (x == 13 and y % 4 == 2) or (y == 9 and x % 5 == 3)
			var old := 0.84 if x < 2 or x > 11 or y < 1 or y > 7 else 1.0       # browner round the edge
			img.set_pixel(x, y, Color(0, 0, 0, 0) if torn else Color(0.72 * old, 0.61 * old, 0.41 * old))
	for p in [Vector2i(2, 2), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 4), Vector2i(3, 7), Vector2i(4, 7), Vector2i(5, 7)]:
		img.set_pixelv(p, Color(0.35, 0.26, 0.17))
	for p in [Vector2i(9, 3), Vector2i(10, 3), Vector2i(8, 4), Vector2i(11, 4), Vector2i(8, 5), Vector2i(11, 5), Vector2i(9, 6), Vector2i(10, 6)]:
		img.set_pixelv(p, Color(0.62, 0.16, 0.1))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.disable_receive_shadows = true      # (its own shadow would speckle so thin a thing)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.21)
	quad.material = mat
	var at := BoneAttachment3D.new()
	model.skel.add_child(at)
	at.bone_idx = head
	var paper := MeshInstance3D.new()
	paper.mesh = quad
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paper.position = Vector3(0, -0.07, 0.2)
	paper.rotation = Vector3(-0.35, 0, 0.12)
	at.add_child(paper)
	return at

static func _stacks(a) -> Array:
	var out := []
	if a is Array:
		for s in a:
			if s is Dictionary and int(s.get("id", 0)) > 0 and int(s.get("count", 0)) > 0:
				out.append({"id": int(s.id), "count": int(s.count)})
	return out
