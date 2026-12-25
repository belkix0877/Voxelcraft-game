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
var bags: Array = []                     # brought home and not emptied yet: [{"whose", "name", "slots": 9 stacks or null, "scrap", "at"}]
var mobs: MobManager = null              # where the bags are drawn, and what finds them under the crosshair
var _lying: Array[FindsBag] = []         # the bags as they lie in the world, in the order of `bags`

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
				var slots := _nine()
				var had = x.get("slots")
				if had is Array:
					for i in mini(had.size(), FindsBag.SLOTS):
						if had[i] is Dictionary and int(had[i].get("id", 0)) > 0 and int(had[i].get("count", 0)) > 0: slots[i] = had[i]
				bags.append({"whose": String(x.get("whose", YOU)), "name": String(x.get("name", "")), "slots": slots,
					"scrap": bool(x.get("scrap", false)), "at": WorldSave.v3(WorldSave.to_v3(x.get("at")))})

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

static func _nine() -> Array:
	var a := []
	a.resize(FindsBag.SLOTS)
	return a

## it's home: what it carried waits in a bag by your bed. An older bag with room for it is brought along and filled up
func bring(trip: Dictionary, at: Vector3, pet := "") -> void:
	var items := _stacks(trip.items)
	if items.is_empty():
		return
	var into := {}
	for b in bags:
		if b.whose == trip.whose and _fits(b.slots, items):
			into = b
			break
	if into.is_empty():
		into = {"whose": trip.whose, "name": pet, "slots": _nine(), "scrap": false, "at": []}
		bags.append(into)
	for s in items: _put(into.slots, s)
	into.scrap = into.scrap or trip.scrap
	into.at = WorldSave.v3(at)
	# flung up out of the ground ahead of the one who brought it, to the side where there's room
	_lay_out()
	var i := bags.find(into)
	if i < _lying.size():
		var lies := _lying[i]
		lies.place(at)
		var to := Vector3(1, 0, 0)
		if mobs != null and mobs.player != null:
			to = (mobs.player.position - at) * Vector3(1, 0, 1)
			to = (to.normalized() if to.length() > 0.1 else Vector3(1, 0, 0)).rotated(Vector3.UP, 0.7)
		lies.fling(to * 1.9 + Vector3(0, 5.0, 0))

static func _fits(slots: Array, items: Array) -> bool:
	var new := 0
	for s in items:
		if not slots.any(func(x): return x != null and int(x.id) == int(s.id) and int(x.count) + int(s.count) <= Items.max_stack(int(s.id))): new += 1
	return new <= slots.count(null)

static func _put(slots: Array, s: Dictionary) -> void:
	for x in slots:
		if x != null and int(x.id) == int(s.id) and int(x.count) + int(s.count) <= Items.max_stack(int(s.id)):
			x.count = int(x.count) + int(s.count)
			return
	slots[slots.find(null)] = Items.mk_stack(int(s.id), int(s.count))

# ── the bags in the world ──
## every frame (main.gd): the day and the hour, and whether you're in the Overworld, where the bags lie
func update(dt: float, day: float, here: bool) -> void:
	today = day
	if bags.is_empty() and _lying.is_empty():
		return
	_lay_out()
	for i in range(_lying.size() - 1, -1, -1):
		var b := _lying[i]
		b.visible = here
		if not here or not Game.simulating() or not b.body.world.is_ready_at(floori(b.body.pos.x), floori(b.body.pos.z)):
			continue
		b.settle(minf(dt, 0.05))
		if b.empty() and Game.state == Game.State.PLAYING:      # (not while its window is open: you may put things back)
			if mobs != null and mobs.fx != null: mobs.fx.poof(b.body.pos, Vector3(0.2, 0.15, 0.2), Color(0.6, 0.46, 0.29), 1.0, 8)
			bags.remove_at(i)
			_lying.remove_at(i)
			b.queue_free()

func _lay_out() -> void:
	if mobs == null or not is_instance_valid(mobs) or mobs.world == null:
		return
	while _lying.size() < bags.size():
		var rec: Dictionary = bags[_lying.size()]
		var b := FindsBag.new()
		b.manager = mobs
		b.title = "%s's finds" % rec.name if rec.name != "" else "Finds"
		mobs.add_child(b)
		b.lie(rec, mobs.world, WorldSave.to_v3(rec.at))
		_lying.append(b)

## the nearest bag on a look from `o` along `d`, for MobManager.raycast: {} or {"mob", "dist"}
func looked_at(o: Vector3, d: Vector3, max_dist: float) -> Dictionary:
	var best := {}
	for b in _lying:
		if not b.visible: continue
		var box := b.body.aabb()
		var t := MobManager._ray_box(o, d, box.position, box.end)
		if t >= 0.0 and t <= max_dist:
			max_dist = t
			best = {"mob": b, "dist": t}
	return best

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
static func scrap_in_mouth(model: MobModel, light := 1.0) -> Node3D:
	var head := model.part_index("jaw")
	if head < 0:
		return null
	var img := Image.create(14, 10, false, Image.FORMAT_RGBA8)
	for y in 10:
		for x in 14:
			var torn := (x == 0 and y % 3 != 1) or (x == 13 and y % 4 == 2) or (y == 9 and x % 5 == 3)
			var old := 0.84 if x < 2 or x > 11 or y < 1 or y > 7 else 1.0       # browner round the edge
			img.set_pixel(x, y, Color(0, 0, 0, 0) if torn else Color(0.86 * old, 0.75 * old, 0.53 * old))
	for p in [Vector2i(2, 2), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 4), Vector2i(3, 7), Vector2i(4, 7), Vector2i(5, 7)]:
		img.set_pixelv(p, Color(0.35, 0.26, 0.17))
	for p in [Vector2i(9, 3), Vector2i(10, 3), Vector2i(8, 4), Vector2i(11, 4), Vector2i(8, 5), Vector2i(11, 5), Vector2i(9, 6), Vector2i(10, 6)]:
		img.set_pixelv(p, Color(0.62, 0.16, 0.1))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://entities/drop_item.gdshader")
	mat.set_shader_parameter("atlas", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("light_level", light)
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
