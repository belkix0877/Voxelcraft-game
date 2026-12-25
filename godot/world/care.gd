class_name Care
extends RefCounted
## A world that remembers how you treat it (docs/design/NEXT-UPDATE.md, section 4). The land is split into regions 64 blocks
## across. What you do in one adds to its care or takes from it, -100 to 100; every dawn its mood, which is what you see,
## moves a little way towards that. So nothing happens at once, and a week of planting shows.
##
##   thriving    deeper green, flowers spread and grass grows up, more animals, fewer monsters, burnt ground and worn trails
##               heal faster, and a villager has something for you now and then
##   worn out    the grass goes to straw, tall grass dies back, more monsters, everything heals slowly, villagers
##               grumble, and when it's very bad one after another packs up. Mend it and they come back
##
## Land nobody touches stays as it is, and what was harmed slowly forgets it. In creative nothing counts.

const SIZE := 64
const A_DAWN := 6.0                      # how far the mood goes in one dawn
const FORGIVES := 1.0                    # and how much of a wrong is forgotten in one
const A_DAY := 16.0                      # the most one day's good deeds count for in one region; harm has no limit
const STEP := 5.0                        # the colour changes in steps of this, so the land is seldom drawn anew
const CATCH_UP := 12                     # dawns at most, after a long absence
const LEAVES_AT := -50.0                 # this bad, and villagers begin to go
const STAY := 2                          # but these always stay
const GIFT_DAYS := 4.0
const WORTH := {"sapling": 2.0, "crop": 0.4, "flower": 0.5, "light": 0.3, "log": -0.35, "trade": 1.5, "monster": 0.4, "animal": -0.7, "villager": -40.0}

var world: VoxelWorld
var player: Player
var mobs: MobManager
var inv: Inventory
var trails: Trails
var overgrowth: Overgrowth
var here := true                         # you are in the Overworld
var today := 0.0                         # the day and its hours as one number
var land := {}                           # Vector2i -> [care, mood, what today's good deeds have added]
var shown := {}                          # Vector2i -> the mood its colour shows
var gone := {}                           # village id -> [the dawn the last one left or came back, the ones who are gone...]
var gifts := {}                          # village id -> the day of the last gift
var _dawn := -1                          # the last dawn that was counted
var _back: Array = []                    # [village id, which villager]: come home, not yet standing there
var _t := 0.0
var _look := 0.0

func _init(w: VoxelWorld, saved = null) -> void:
	world = w
	if saved is Dictionary:
		var l := WorldSave.unpack(saved.get("land", []))
		for i in range(0, l.size() - 4, 5):
			land[Vector2i(int(l[i]), int(l[i + 1]))] = [clampf(float(l[i + 2]), -100, 100), clampf(float(l[i + 3]), -100, 100), float(l[i + 4])]
		var g = saved.get("gone", {})
		if g is Dictionary:
			for v in g:
				if g[v] is Array and not g[v].is_empty(): gone[String(v)] = (g[v] as Array).map(func(n): return int(n))
		var f = saved.get("gifts", {})
		if f is Dictionary:
			for v in f: gifts[String(v)] = float(f[v])
		_dawn = int(saved.get("dawn", -1))
	for r in land: shown[r] = snappedf(land[r][1], STEP)
	for e in _events(): Events.on(e, _events()[e])

func _events() -> Dictionary:
	return {"block_placed": _on_placed, "block_broken": _on_broken, "villager_trade": _on_trade, "mob_killed": _on_killed}

## before the world closes
func stop() -> void:
	for e in _events(): Events.off(e, _events()[e])

func to_dict() -> Dictionary:
	var l := []
	for r: Vector2i in land:
		var s: Array = land[r]
		l.append_array([r.x, r.y, snappedf(s[0], 0.01), snappedf(s[1], 0.01), snappedf(s[2], 0.01)])
	return {"land": WorldSave.pack(l), "gone": gone, "gifts": gifts, "dawn": _dawn}

# ── what you do ──
static func region(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / SIZE), floori(z / SIZE))

func add(x: float, z: float, what: float, capped := true) -> void:
	var r := region(x, z)
	if not land.has(r): land[r] = [0.0, 0.0, 0.0]
	var s: Array = land[r]
	if what > 0.0 and capped:
		what = minf(what, maxf(0.0, A_DAY - float(s[2])))
		s[2] = float(s[2]) + what
	s[0] = clampf(float(s[0]) + what, -100.0, 100.0)

func _counts() -> bool:
	return here and not (player != null and player.creative)

static func _is_log(id: int) -> bool:
	return Wildfire.burns(id) == "wood"

func _on_placed(d: Dictionary) -> void:
	if not _counts(): return
	var id := int(d.id)
	var p: Vector3i = d.pos
	if id in [Blocks.OAK_SAPLING, Blocks.BIRCH_SAPLING, Blocks.PINE_SAPLING]: add(p.x, p.z, WORTH.sapling)
	elif id == Blocks.WHEAT: add(p.x, p.z, WORTH.crop)
	elif Blocks.is_flower(id): add(p.x, p.z, WORTH.flower)
	elif _is_log(id): add(p.x, p.z, -float(WORTH.log), false)         # (what you build with and take down again costs nothing)
	elif Blocks.emit[id] > 0 and not Cover.over(world, p.x, p.y, p.z): add(p.x, p.z, WORTH.light)

func _on_broken(d: Dictionary) -> void:
	if not _counts(): return
	var id := int(d.id)
	var p: Vector3i = d.pos
	if _is_log(id): add(p.x, p.z, WORTH.log)
	elif id in [Blocks.OAK_SAPLING, Blocks.BIRCH_SAPLING, Blocks.PINE_SAPLING]: add(p.x, p.z, -float(WORTH.sapling))
	elif Blocks.is_flower(id): add(p.x, p.z, -float(WORTH.flower))

func _on_trade(d: Dictionary) -> void:
	if _counts() and player != null: add(player.position.x, player.position.z, WORTH.trade * clampi(int(d.get("count", 1)), 1, 4))

func _on_killed(d: Dictionary) -> void:
	if not _counts() or not bool(d.get("by_player", false)): return
	var type := String(d.get("type", ""))
	var at: Vector3 = d.pos
	if type == "villager": add(at.x, at.z, WORTH.villager)
	elif bool(MobManager.defs().get(type, {}).get("hostile", false)): add(at.x, at.z, WORTH.monster)
	else: add(at.x, at.z, WORTH.animal)

# ── how the land is ──
func mood(r: Vector2i) -> float:
	return float(land[r][1]) if land.has(r) else 0.0

## smooth from one region to the next
static func _between(of: Dictionary, x: float, z: float) -> float:
	var u := x / SIZE - 0.5
	var v := z / SIZE - 0.5
	var i := floori(u)
	var j := floori(v)
	return lerpf(lerpf(of.get(Vector2i(i, j), 0.0), of.get(Vector2i(i + 1, j), 0.0), u - i),
		lerpf(of.get(Vector2i(i, j + 1), 0.0), of.get(Vector2i(i + 1, j + 1), 0.0), u - i), v - j)

func at(x: float, z: float) -> float:
	return _between(shown, x, z) if not shown.is_empty() else 0.0

## how fast the land heals here, 1 as ever (world/scars.gd, world/trails.gd)
func pace(x: float, z: float) -> float:
	return 1.0 + at(x, z) * 0.006

static func stage(m: float) -> int:
	return 2 if m >= 60.0 else (1 if m >= 25.0 else (-2 if m <= -60.0 else (-1 if m <= -25.0 else 0)))
const STAGES := {2: "thriving", 1: "doing well", 0: "as it always was", -1: "wearing thin", -2: "stripped bare"}

func _home() -> Vector3:
	return mobs.home_point() if mobs != null else (player.position if player != null else Vector3.ZERO)

## "The land round your home", "The land east of home"
func where(r: Vector2i) -> String:
	var home := _home()
	if region(home.x, home.z) == r: return "The land round your home"
	return "The land %s of home" % Barrows.direction_word((r.x + 0.5) * SIZE - home.x, (r.y + 0.5) * SIZE - home.z)

## for the journal: what stands out, the strongest first, [words, mood]
func report(most := 6) -> Array:
	var out := []
	var home := _home()
	for r: Vector2i in land:
		var m := mood(r)
		if stage(m) == 0: continue
		var far := Vector2((r.x + 0.5) * SIZE - home.x, (r.y + 0.5) * SIZE - home.z).length()
		var how := "" if region(home.x, home.z) == r else ", about %d blocks away," % (roundi(far / 20.0) * 20)
		out.append(["%s%s is %s." % [where(r), how, STAGES[stage(m)]], m])
	out.sort_custom(func(a, b): return absf(a[1]) > absf(b[1]))
	return out.slice(0, most)

# ── its colour ──
## the four corners of a chunk for the mesher, or nothing where the land is as it always was
func corners(cx: int, cz: int) -> PackedFloat32Array:
	var x := cx * 16.0
	var z := cz * 16.0
	var k := PackedFloat32Array([at(x, z), at(x + 16.0, z), at(x, z + 16.0), at(x + 16.0, z + 16.0)])
	return k if absf(k[0]) + absf(k[1]) + absf(k[2]) + absf(k[3]) > 0.5 else PackedFloat32Array()

## (the pictures of grass and leaves are green themselves: a tint this red tells the shader to dry them, dried() in
## terrain_common.gdshaderinc)
static func coloured(c: Color, m: float) -> Color:
	var k := m / 100.0
	if k >= 0.0:
		return Color(c.r * (1.0 - 0.30 * k), c.g * (1.0 + 0.03 * k), c.b * (1.0 - 0.32 * k))
	return c.lerp(Color(1.0, 0.54, 0.52), -k)

## a chunk's grass and leaf colours (3 bytes a column) as its mood has them
static func tints(from: PackedByteArray, k: PackedFloat32Array) -> PackedByteArray:
	if k.size() < 4: return from
	var out := from.duplicate()
	for z in 16:
		var a := lerpf(k[0], k[2], (z + 0.5) / 16.0)
		var b := lerpf(k[1], k[3], (z + 0.5) / 16.0)
		for x in 16:
			var i := (x + z * 16) * 3
			var c := coloured(Color8(from[i], from[i + 1], from[i + 2]), lerpf(a, b, (x + 0.5) / 16.0))
			out[i] = clampi(roundi(c.r * 255.0), 0, 255)
			out[i + 1] = clampi(roundi(c.g * 255.0), 0, 255)
			out[i + 2] = clampi(roundi(c.b * 255.0), 0, 255)
	return out

var repaint: Callable                    # what else to draw anew: called with a chunk's place (world/meadow.gd)

func _repaint(r: Vector2i) -> void:
	for p: Vector2i in world.chunks:
		if p.x < r.x * 4 - 2 or p.x >= r.x * 4 + 6 or p.y < r.y * 4 - 2 or p.y >= r.y * 4 + 6: continue
		(world.chunks[p] as Chunk).dirty = true
		if repaint.is_valid(): repaint.call(p)

# ── as time goes by ──
func update(dt: float, day: float) -> void:
	today = day
	var now := floori(today - 0.25)
	if _dawn < 0: _dawn = now
	if now > _dawn:
		for i in mini(now - _dawn, CATCH_UP): dawn(now - mini(now - _dawn, CATCH_UP) + i + 1)
		_dawn = now
	_t -= dt
	if _t <= 0.0:
		_t = 2.0
		for i in 3: _grow()
	_look -= dt
	if _look <= 0.0:
		_look = 5.0
		_come_and_go()

func dawn(n: int) -> void:
	for r: Vector2i in land.keys():
		var s: Array = land[r]
		s[2] = 0.0
		if float(s[0]) < 0.0: s[0] = minf(float(s[0]) + FORGIVES, 0.0)
		var before := stage(s[1])
		s[1] = move_toward(float(s[1]), float(s[0]), A_DAWN)
		var show := snappedf(s[1], STEP)
		if show != float(shown.get(r, 0.0)):
			shown[r] = show
			_repaint(r)
		if stage(s[1]) != before: _tell(r, before, stage(s[1]))
		_villages(r, float(s[1]), n)
		if is_zero_approx(s[0]) and is_zero_approx(s[1]):
			land.erase(r)
			shown.erase(r)

func _tell(r: Vector2i, before: int, now: int) -> void:
	if player == null or Vector2((r.x + 0.5) * SIZE - player.position.x, (r.y + 0.5) * SIZE - player.position.z).length() > 160.0: return
	var text := "%s is %s." % [where(r), STAGES[now]] if now != 0 else "%s is itself again." % where(r)
	Events.emit_event("toast", {"text": text} if now > before else {"text": text, "kind": "warn"})

## open grass near you: on land that's cared for flowers spread and grass grows up, on worn land the tall grass dies
func _grow() -> void:
	if player == null or shown.is_empty(): return
	var x := floori(player.position.x + randf_range(-48, 48))
	var z := floori(player.position.z + randf_range(-48, 48))
	var m := at(x, z)
	if absf(m) < 20.0 or randf() > absf(m) / 100.0 or not world.is_ready_at(x, z): return
	grow_at(Vector3i(x, Spawner.ground_y(world, x, z), z), m > 0.0)

func grow_at(p: Vector3i, well: bool) -> bool:
	if p.y < 1 or world.get_block(p.x, p.y, p.z) != Blocks.GRASS: return false
	var on := world.get_block(p.x, p.y + 1, p.z)
	if not well:
		return on == Blocks.TALL_GRASS and world.set_block(p.x, p.y + 1, p.z, Blocks.AIR)
	if on != Blocks.AIR or MobLight.sky(world, p.x, p.y + 1, p.z) < 12: return false
	# not where people walk, nor beside what you built
	if trails != null and trails.spots.has(p): return false
	if overgrowth != null and overgrowth.corners.has(Overgrowth.corner_of(p + Vector3i.UP)): return false
	var blooms := 0
	var kind := 0
	var tall := 0
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			for dy in [0, 1, 2]:
				var id := world.get_block(p.x + dx, p.y + dy, p.z + dz)
				if Blocks.is_flower(id):
					blooms += 1
					if kind == 0 or randf() < 0.4: kind = id
				elif id == Blocks.TALL_GRASS: tall += 1
	if blooms > 0 and blooms < 5 and blooms + tall < 9 and randf() < 0.6: return world.set_block(p.x, p.y + 1, p.z, kind)
	return blooms + tall < 8 and world.set_block(p.x, p.y + 1, p.z, Blocks.TALL_GRASS)

# ── the villages ──
func left(village: String, vi: int) -> bool:
	return gone.has(village) and (gone[village] as Array).find(vi, 1) > 0

func _villages(r: Vector2i, m: float, n: int) -> void:
	if (m > LEAVES_AT and gone.is_empty()) or world.gen == null or world.gen.structures == null: return
	for v: Dictionary in world.gen.structures.villages_near(r.x * SIZE, r.y * SIZE, (r.x + 1) * SIZE, (r.y + 1) * SIZE, true):
		if region(v.x, v.z) != r: continue
		var id := String(v.id)
		var g: Array = gone.get(id, [n - 3])
		if m <= LEAVES_AT and n - int(g[0]) >= 3:
			var there := []
			for res: Dictionary in world.gen.structures.residents(v):
				if g.find(int(res.vi), 1) < 0: there.append(res)
			if there.size() <= STAY: continue
			var who: Dictionary = there[posmod(hash(id) + n, there.size())]
			g.append(int(who.vi))
			g[0] = n
			gone[id] = g
			_news(v, "A %s has packed up and left the village. The land can't feed them all." % String(Structures.PROF_NAMES.get(who.prof, "Villager")).to_lower(), true)
		elif m >= 0.0 and g.size() > 1 and n - int(g[0]) >= 2:
			_back.append([id, int(g.pop_back())])
			g[0] = n
			if g.size() == 1: gone.erase(id)
			_news(v, "Somebody who had left the village has come home.", false)

func _news(v: Dictionary, text: String, bad: bool) -> void:
	if player != null and Vector2(float(v.x) - player.position.x, float(v.z) - player.position.z).length() < 160.0:
		Events.emit_event("toast", {"text": text, "kind": "warn"} if bad else {"text": text})

## who left goes when you aren't beside them, and who came home stands at their door when you aren't
func _come_and_go() -> void:
	if mobs == null or player == null or (gone.is_empty() and _back.is_empty()): return
	for m in mobs.mobs.duplicate():
		if m is Villager and left(m.village, m.vi) and m.body.pos.distance_to(player.position) > 20.0: mobs.remove(m)
	for b: Array in _back.duplicate():
		var about := false
		var stands := false
		for m in mobs.mobs:
			if m is Villager and m.village == b[0]:
				about = true
				stands = stands or m.vi == int(b[1])
		if not about or stands or left(b[0], b[1]):       # (a village that isn't there now is peopled whole when you come)
			_back.erase(b)
			continue
		var xz := String(b[0]).split(":")
		for v: Dictionary in world.gen.structures.villages_near(float(xz[0]) - 1, float(xz[1]) - 1, float(xz[0]) + 1, float(xz[1]) + 1, true):
			if String(v.id) != b[0]: continue
			for res: Dictionary in world.gen.structures.residents(v):
				if int(res.vi) == int(b[1]) and Vector2(res.x - player.position.x, res.z - player.position.z).length() > 20.0 \
						and VillagerSpawner.one(mobs, v, res) != null: _back.erase(b)

const WORDS := {
	2: ["I've never seen the land like this. People say it's you.", "Things grow here the moment you look away."],
	1: ["The land is doing well. We notice who looks after it.", "There are more flowers than last year."],
	-1: ["The land is tired. A few young trees would do it good.", "The grass has gone thin. Haven't you seen it?"],
	-2: ["Nothing grows here any more. Some of us talk of leaving.", "First the trees, then the grass. What's next?"],
}
const GIFTS := {"farmer": [109, 3], "smith": [102, 2], "builder": [20, 6], "shepherd": [44, 4], "butcher": [135, 2]}      # bread, iron, glass, wool, meat

## what a villager has to say about it when you talk to them, and what they give you: once in a while, where the land thrives
func word(v: Villager) -> String:
	var m := at(v.body.pos.x, v.body.pos.z)
	if v.village != "" and stage(m) == 2 and inv != null and today - float(gifts.get(v.village, -99.0)) >= GIFT_DAYS:
		var g: Array = GIFTS.get(v.prof, GIFTS.farmer)
		var id := int(g[0])
		gifts[v.village] = today
		var over := inv.add(id, int(g[1]))
		if over > 0: Events.emit_event("drop_stack", {"stack": Items.mk_stack(id, over)})
		Events.emit_event("toast", {"text": "The %s gives you %d %s." % [v.display_name().to_lower(), int(g[1]), Items.info(id).get("name", "things")], "icon": id})
		v.thank()
		return "This is for you. The land has never looked better."
	var w: Array = WORDS.get(stage(m), [])
	return String(w[posmod(v.vi + floori(today), 2)]) if not w.is_empty() else ""
