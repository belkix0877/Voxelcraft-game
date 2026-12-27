class_name Works
extends RefCounted
## What is being built from your blueprints (docs/design/LIVING-BLUEPRINTS.md). A site is a blueprint pegged out somewhere. In a
## village that has grown up its builder does the work: clears the ground, then lays one layer after another up a scaffold, with
## what is in a chest beside it; doors, lights and beds last. Anywhere else, and wherever you like to lend a hand, you build it
## yourself: only what stands counts, not who put it there. In Creative it goes up by itself.
## Blocks are only placed here, where the world is.

const MOST := 4                          # sites in a world, one to a village
const CHEST_NEAR := 3                    # blocks from the box to the chest that feeds it
const STROKE := 0.85                     # seconds a builder takes for a stroke (Villager.TRADE)
const LONGEST := 480.0                   # seconds of work the biggest build may take: he lays more at a time
const DAY := 1200.0
const HOURS := Vector2(0.28, 0.72)       # of the day he works
const PACE := 0.75                       # of a stroke's work gets done while you're away (he walks, he looks at it)
const DEEPEST := 5                       # blocks of earth he fills in under a floor
const FAST := 6                          # blocks a frame when he makes up for the time you were away, or in Creative

enum { CLEAR, LAY, LAST, DONE }

var world: VoxelWorld
var player: Player
var towns: Towns
var care: Care
var overgrowth: Overgrowth
var mobs: MobManager
var chests: BlockEntities
var fire: Wildfire = null                # what burnt down and would grow again
var creative := false
var here := true
var today := 0.0
var sites: Array[Site] = []
var view = null                          # Ghost: stakes, scaffold, what flies through the air (null in tests)
var _next_id := 1

func _init(w: VoxelWorld, saved = null) -> void:
	world = w
	if not saved is Dictionary: return
	_next_id = int(saved.get("next", 1))
	for d in saved.get("sites", []):
		var s := Site.read(d)
		if s != null: sites.append(s)

func to_dict() -> Dictionary:
	return {"next": _next_id, "sites": sites.map(func(s: Site) -> Dictionary: return s.to_dict())}

func stop() -> void:
	for s in sites: _let_go(s)
	if view != null and is_instance_valid(view): view.queue_free()
	view = null

# ── pegging one out ──
## how big a blueprint can be, each way
func most() -> int:
	return Blueprint.MOST_TOWN if creative or (towns != null and towns.has_town()) else Blueprint.MOST

## the village whose builder would build here: its id, or ""
func village_at(p: Vector3i) -> String:
	if towns == null: return ""
	for id: String in towns.known:
		if towns.rank(id) >= 2 and Vector2(towns.known[id].x - p.x, towns.known[id].z - p.z).length() < Towns.REACH: return id
	return ""

func has_builder(id: String) -> bool:
	if world.gen == null or world.gen.structures == null or not towns.known.has(id): return false
	var k: Dictionary = towns.known[id]
	for v: Dictionary in world.gen.structures.villages_near(k.x - 1.0, k.z - 1.0, k.x + 1.0, k.z + 1.0, true):
		if String(v.id) != id: continue
		for r: Dictionary in world.gen.structures.residents(v):
			if r.prof == "builder" and (care == null or not care.left(id, int(r.vi))): return true
	return false

## where the corner of a blueprint goes when you point at the top of this block
static func corner_for(p: Blueprint, ground: Vector3i) -> Vector3i:
	return Vector3i(ground.x - p.size.x / 2, ground.y + 1 - p.sink, ground.z - p.size.z / 2)

static func _middle(p: Blueprint, at: Vector3i) -> Vector3i:
	return at + p.size / 2

## pegged out where there was no village yet, and there is one now: its builder takes it on, one at a time
func _taken_on(s: Site) -> void:
	var v := village_at(_middle(s.plan, s.at))
	if v == "" or sites.any(func(o: Site) -> bool: return o.village == v): return
	s.village = v
	s.last = today
	if not creative and has_builder(v):
		Events.emit_event("toast", {"text": "The builder of %s will see to what you've pegged out there: put a chest beside it with what it takes." % towns.known[v].name, "icon": Blocks.PLANKS})

## the cells of it where something stands that nobody may clear away
func in_the_way(p: Blueprint, at: Vector3i, y0 := 0, y1 := 999) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var a := p.size.x * p.size.z
	for i in range(y0 * a, mini(y1 * a, p.ids.size())):
		if p.ids[i] == Blueprint.KEEP: continue
		var q := at + p.cell(i)
		var id := world.get_block(q.x, q.y, q.z)
		if id == Blocks.AIR or same(p.ids[i], id): continue
		if q.y < 1 or Blocks.is_liquid(id) or not Blueprint.clears(world, q, id): out.append(q)
	return out

## "" when it can be pegged out here, else why not. looked: nothing is in the way, that has been looked at
func refuses(p: Blueprint, at: Vector3i, looked := false) -> String:
	if not here: return "Blueprints can only be set out in the Overworld."
	if at.y < 1 or at.y + p.size.y >= Blocks.CH: return "There's no room for it here."
	if not _ready_at(p, at): return "That's too far off."
	if sites.size() >= MOST: return "Four are set out already. Finish one, or take it up."
	var v := village_at(_middle(p, at))
	for s in sites:
		if v != "" and s.village == v: return "The builder of %s has work already." % towns.known[v].name
		if AABB(Vector3(s.at), Vector3(s.plan.size)).grow(1.0).intersects(AABB(Vector3(at), Vector3(p.size))): return "Another one is set out here."
	return "" if looked or in_the_way(p, at).is_empty() else "Something is in the way."

func _ready_at(p: Blueprint, at: Vector3i) -> bool:
	for cx in range((at.x - 2) >> 4, ((at.x + p.size.x + 1) >> 4) + 1):
		for cz in range((at.z - 2) >> 4, ((at.z + p.size.z + 1) >> 4) + 1):
			if not world.is_ready_at(cx * 16, cz * 16): return false
	return true

func set_out(p: Blueprint, at: Vector3i) -> Site:
	var s := Site.new()
	s.id = _next_id
	_next_id += 1
	s.plan = Blueprint.from_dict(p.to_dict())          # (its own: what you do to the blueprint later is another matter)
	s.at = at
	s.village = village_at(_middle(p, at))
	s.last = today
	s.layer = s.plan.size.y - 1
	for i in s.plan.ids.size():                        # (a trunk without its crown is still a tree)
		var q := at + s.plan.cell(i)
		if world.get_block(q.x, q.y, q.z) in Blueprint.TREE: s.trees[i] = true
	sites.append(s)
	Events.emit_event("plan", {"what": "set", "id": s.id})
	return s

func take_up(s: Site) -> void:
	_let_go(s)
	sites.erase(s)
	if view != null: view.gone(s, false)

func site_near(p: Vector3, far: float) -> Site:
	var best: Site = null
	for s in sites:
		var c := Vector3(s.at) + Vector3(s.plan.size) * 0.5
		var d := Vector2(maxf(0.0, absf(p.x - c.x) - s.plan.size.x * 0.5), maxf(0.0, absf(p.z - c.z) - s.plan.size.z * 0.5)).length()
		if d < far:
			far = d
			best = s
	return best

# ── what stands ──
## does this block do for that one?
static func same(want: int, id: int) -> bool:
	if want == id: return true
	return (want == Blocks.DIRT and id in Blueprint.SOIL) or (want == Blocks.FURNACE and id == Blocks.FURNACE_LIT)

## 0: as it should be, or somebody's own and left alone. 1: a block is missing. 2: something is to be cleared
func state(s: Site, i: int) -> int:
	var want := s.plan.ids[i]
	if want == Blueprint.KEEP: return 0
	var q := s.at + s.plan.cell(i)
	if want == Blocks.DOOR and s.plan.metas[i] & Blocks.DOOR_TOP == 0 and _taken(q + Vector3i.UP): return 0          # (it takes both)
	var id := world.get_block(q.x, q.y, q.z)
	if id == Blocks.AIR:
		if want == Blocks.AIR or (Blocks.falls[want] == 1 and world.get_block(q.x, q.y - 1, q.z) == Blocks.AIR): return 0      # (it would only fall)
		return 1
	if same(want, id): return 0
	if Blocks.is_liquid(id): return int(want != Blocks.AIR)                # (water that came in: a wall is laid right through it)
	if not (s.trees.has(i) and id in Blueprint.TREE or Blueprint.clears(world, q, id)): return 0
	return 2

## does something stand there that isn't a door, and isn't his to clear away?
func _taken(q: Vector3i) -> bool:
	var id := world.get_block(q.x, q.y, q.z)
	return id != Blocks.AIR and id != Blocks.DOOR and not Blocks.is_liquid(id) and not Blueprint.clears(world, q, id)

## what is still missing: item -> how many
func missing(s: Site) -> Dictionary:
	var out := {}
	for i in s.plan.ids.size():
		var it := Blueprint.takes(s.plan.ids[i], s.plan.metas[i])
		if it > 0 and state(s, i) != 0: out[it] = int(out.get(it, 0)) + 1
	return out

# ── the chest ──
## the chests beside a site that you have used
func stores(s: Site) -> Array:
	var out := []
	if chests == null: return out
	var box := AABB(Vector3(s.at), Vector3(s.plan.size)).grow(CHEST_NEAR)
	for p: Vector3i in chests.chests:
		if box.has_point(Vector3(p) + Vector3(0.5, 0.5, 0.5)): out.append(chests.chests[p].slots)
	return out

static func _as_bag(slots: Array) -> Inventory:
	var bag := Inventory.new(0)
	bag.slots = slots
	return bag

func in_store(s: Site) -> Dictionary:
	var out := {}
	for slots: Array in stores(s):
		for e in slots:
			if e != null: out[int(e.id)] = int(out.get(int(e.id), 0)) + int(e.count)
	return out

func _take(s: Site, item: int) -> bool:
	if creative: return true
	for slots: Array in stores(s):
		if _as_bag(slots).count(item) > 0:
			_as_bag(slots).take(item, 1)
			return true
	return false

func _put(s: Site, item: int, n: int) -> void:
	if creative: return
	for slots: Array in stores(s):
		n = _as_bag(slots).add(item, n)
		if n <= 0: return

# ── the work ──
## which cells are to be done now: the first step that has something to do, from the top down while clearing, then layer by layer
func _find_work(s: Site) -> void:
	var a := s.plan.size.x * s.plan.size.z
	s.todo.clear()
	while s.step != DONE:
		if s.step == LAST:
			for i in s.plan.ids.size():
				if Blueprint.last(s.plan.ids[i]) and not (s.plan.ids[i] == Blocks.DOOR and s.plan.metas[i] & Blocks.DOOR_TOP) and state(s, i) != 0: s.todo.append(i)
		else:
			for i in range(s.layer * a, (s.layer + 1) * a):
				var k := state(s, i)
				if (k == 2 if s.step == CLEAR else (k != 0 and s.plan.ids[i] != Blocks.AIR and not Blueprint.last(s.plan.ids[i]))): s.todo.append(i)
		if not s.todo.is_empty(): return
		s.go_on()

## the next cell somebody at this place of the scaffold would do, or -1 (then s.lacks says what is missing)
func choose(s: Site, stand: float) -> int:
	s.todo = s.todo.filter(func(i: int) -> bool: return state(s, i) != 0)      # (somebody lent a hand)
	if s.todo.is_empty(): _find_work(s)
	var have := in_store(s)
	var best := -1
	var best_d := INF
	s.lacks = {}
	s.shy = ""
	var held := ""
	for i in s.todo:
		if s.step != CLEAR and not creative:
			var it := Blueprint.takes(s.plan.ids[i], s.plan.metas[i])
			if it > 0 and int(have.get(it, 0)) < 1:
				s.lacks[it] = int(s.lacks.get(it, 0)) + 1
				continue
		if _somebody_in(s, i):
			held = _who
			continue
		var d := absf(s.round_to(stand, s.beside(i))) + float(i % 7) * 0.01
		if d < best_d:
			best_d = d
			best = i
	if best < 0: s.shy = held
	return best

## you, or an animal, stand where a wall should go
var _who := ""
func _somebody_in(s: Site, i: int) -> bool:
	_who = "you"
	if s.step == CLEAR or Blocks.solid[s.plan.ids[i]] == 0: return false
	var box := AABB(Vector3(s.at + s.plan.cell(i)), Vector3.ONE)
	if player != null and box.intersects(AABB(player.position - Vector3(Player.HALF_W, 0, Player.HALF_W), Vector3(Player.HALF_W * 2, Player.HEIGHT, Player.HALF_W * 2))): return true
	if mobs == null: return false
	for m in mobs.mobs:
		if m.get("downed") == true: continue      # (a Mossling out digging: only its body waits where it left)
		if m.alive() and m.body.aabb().intersects(box) and not (m is Villager and m.job != null and m.job.up):
			_who = String(MobManager.defs().get(m.type, {}).get("name", m.type)).to_lower()
			return true
	return false

## does one cell. false when it can't be done after all
func do(s: Site, i: int, heard := true) -> bool:
	s.todo.erase(i)
	var q := s.at + s.plan.cell(i)
	var old := world.get_block(q.x, q.y, q.z)
	var mid := Vector3(q) + Vector3(0.5, 0.5, 0.5)
	if state(s, i) == 0: return true
	if old != Blocks.AIR and not Blocks.is_liquid(old):
		for pair in Items.block_drops(old, world.get_meta_at(q.x, q.y, q.z), randf(), null): _put(s, int(pair[0]), int(pair[1]))
		if heard:
			Events.emit_event("sfx", {"name": "break", "mat": Blocks.sounds[old], "pos": mid, "vol": 0.5})
			Events.emit_event("vfx_burst", {"pos": mid, "tile": Blocks.tex[old * 4 + 1], "n": 5})
		if s.step == CLEAR: return world.set_block(q.x, q.y, q.z, Blocks.AIR)
	var id := s.plan.ids[i]
	var meta := s.plan.metas[i]
	if not _take(s, Blueprint.takes(id, meta)): return false
	if id == Blocks.DOOR: world.set_block(q.x, q.y + 1, q.z, id, s.plan.metas[i + s.plan.size.x * s.plan.size.z])
	if not world.set_block(q.x, q.y, q.z, id, meta): return false
	if s.plan.cell(i).y <= s.plan.sink: _underpin(q)
	if heard: Events.emit_event("sfx", {"name": "place", "mat": Blocks.sounds[id], "pos": mid})
	if overgrowth != null: overgrowth._on_placed({"id": id, "pos": q})
	if care != null and care._is_log(id): care._on_placed({"id": id, "pos": q})
	if fire != null: fire.placed({"id": id, "pos": q})
	s.laid += 1
	return true

## earth under a floor that would hang in the air, where the ground falls away (what he dug out, nobody has to bring it)
func _underpin(q: Vector3i) -> void:
	var y := q.y - 1
	while y > 1 and y > q.y - 1 - DEEPEST:
		var b := world.get_block(q.x, y, q.z)
		if b != Blocks.AIR and not Blocks.is_liquid(b) and Blocks.solid[b] == 1: break
		y -= 1
	if y <= 1 or y == q.y - 1 - DEEPEST: return               # (a cliff: it stands on what it has)
	for k in range(y + 1, q.y): world.set_block(q.x, k, q.z, Blocks.DIRT)

static func daylight_between(a: float, b: float) -> float:
	var n := 0.0
	for d in range(floori(a), floori(b) + 1): n += maxf(0.0, minf(b, d + HOURS.y) - maxf(a, d + HOURS.x))
	return n * DAY

static func working_hours(day: float) -> bool:
	return fposmod(day, 1.0) > HOURS.x and fposmod(day, 1.0) < HOURS.y and Game.gloom < 0.45

func update(dt: float, day: float) -> void:
	today = day
	for s: Site in sites.duplicate():
		if not _ready_at(s.plan, s.at):
			_let_go(s)
			continue
		if s.look <= 0.0 and s.village == "": _taken_on(s)
		var built_for := s.village != "" and has_builder(s.village) if s.look <= 0.0 else s.manned
		s.look = 2.0 if s.look <= 0.0 else s.look - dt
		s.manned = built_for
		# the hours of daylight that went by while nobody was here
		if today - s.last > 0.02 and s.manned: s.credit += daylight_between(s.last, today) / STROKE * PACE * s.at_once()
		s.last = today
		if s.step == DONE or s.todo.is_empty(): _find_work(s)
		if creative: s.credit = FAST
		if s.credit >= 1.0:
			for k in FAST:
				if s.credit < 1.0 or s.step == DONE: break
				var i := choose(s, s.stand)
				if i < 0:
					s.credit = 0.0
					break
				do(s, i, k == 0)
				s.credit -= 1.0
				if s.todo.is_empty(): _find_work(s)
		if s.step == DONE and _finished(s): continue
		if s.manned and not creative: _send(s)
		elif s.man != null: _let_go(s)
	if view != null: view.show_sites(self, dt)

## all of it stands: one more look at everything, and it's done
func _finished(s: Site) -> bool:
	for i in s.plan.ids.size():
		if state(s, i) != 0 and not (s.plan.ids[i] == Blocks.DOOR and s.plan.metas[i] & Blocks.DOOR_TOP):
			s.step = CLEAR
			s.layer = s.plan.size.y - 1
			return false
	_let_go(s)
	sites.erase(s)
	if view != null: view.gone(s, true)
	var what := s.plan.name if s.plan.name != "" else "Your build"
	Events.emit_event("sfx", {"name": "chime", "pitch": 1.1})
	Events.emit_event("toast", {"text": "%s is finished: the builder of %s sends word." % [what, towns.known[s.village].name] if s.village != "" and s.laid > 0 and not creative else "%s stands." % what, "icon": Blocks.PLANKS})
	Events.emit_event("plan", {"what": "built", "id": s.id, "village": s.village, "laid": s.laid})
	if towns != null:
		towns._hurry = 0.4
		for i in s.plan.ids.size():
			if s.plan.ids[i] == Blocks.BED: towns._fresh[s.at + s.plan.cell(i)] = true
	return true

# ── the builder ──
func _send(s: Site) -> void:
	var m = s.man.get_ref() if s.man != null else null
	if m != null and is_instance_valid(m) and m.alive() and not m.moving_out and m.job != null: return
	s.man = null
	if mobs == null: return
	var best: Villager = null
	for v in mobs.mobs:
		if v is Villager and v.village == s.village and v.prof == "builder" and v.alive() and not v.moving_out and v.job == null \
				and (best == null or v.body.pos.distance_squared_to(Vector3(s.at)) < best.body.pos.distance_squared_to(Vector3(s.at))): best = v
	if best == null: return
	best.job = Job.new(self, s)
	s.man = weakref(best)

func _let_go(s: Site) -> void:
	var m = s.man.get_ref() if s.man != null else null
	s.man = null
	if m != null and is_instance_valid(m) and m.job != null:
		m.job.leave(m)
		m.job = null

## what a builder says about it when you talk to them, or ""
func word(v: Villager) -> String:
	if v.prof != "builder" or towns == null or not towns.known.has(v.village): return ""
	for s in sites:
		if s.village != v.village: continue
		if creative: return ""
		if not s.lacks.is_empty() and stores(s).is_empty(): return "I can start as soon as there's a chest beside it, with something in it to build with."
		if not s.lacks.is_empty(): return "What I need next isn't in the chest: %s. Put some in and I'll go on." % ", ".join(s.lacks.keys().slice(0, 3).map(func(i: int) -> String: return Data.name_of(i)))
		if s.shy == "you": return "You're standing where the wall goes."
		if s.shy != "": return "I can't go on: there's a %s standing where the wall goes. Would you see to it?" % s.shy
		if s.laid > 0 and not Works.working_hours(today):
			return ("Not in this weather. I'll go on when the storm has passed. %d blocks laid so far." if Game.gloom >= 0.45 else "I'll go on in the morning. %d blocks laid so far.") % s.laid
		return "It's coming along. %d blocks laid so far." % s.laid if s.laid > 0 else "I'll clear the ground first, then we'll see."
	if towns.rank(v.village) >= 2: return "Have you a blueprint for me? Set it out where you'd like it, with a chest beside it, and I'll build it."
	return "If this were a proper village, I'd build whatever you can draw." if towns.rank(v.village) == 1 and posmod(floori(today), 2) == 0 else ""


## a blueprint pegged out in the world
class Site:
	var id := 0
	var plan: Blueprint
	var at := Vector3i.ZERO              # its lowest corner
	var village := ""
	var last := 0.0                      # when it was last looked after
	var credit := 0.0                    # blocks to make up for
	var laid := 0
	var step := CLEAR
	var layer := 0
	var todo: Array[int] = []
	var trees := {}                      # cells where a tree stood when it was pegged out
	var shy := ""                        # who stands in the only places left to do: "you", "pig"
	var lacks := {}                      # item -> how many of this layer
	var manned := false
	var look := 0.0
	var man: WeakRef = null
	var stand := 0.0                     # where on the way round it the builder is
	var high := 0                        # the highest floor of the scaffold so far

	func to_dict() -> Dictionary:
		return {"id": id, "plan": plan.to_dict(), "at": [at.x, at.y, at.z], "village": village, "last": snappedf(last, 0.001), "credit": snappedf(credit, 0.1),
			"laid": laid, "step": step, "layer": layer, "high": high, "trees": trees.keys()}

	static func read(d) -> Site:
		if not d is Dictionary or not d.get("at") is Array or d.at.size() != 3: return null
		var p := Blueprint.from_dict(d.get("plan"))
		if p == null: return null
		var s := Site.new()
		s.plan = p
		s.id = int(d.get("id", 0))
		s.at = Vector3i(int(d.at[0]), int(d.at[1]), int(d.at[2]))
		s.village = String(d.get("village", ""))
		s.last = float(d.get("last", 0.0))
		s.credit = maxf(0.0, float(d.get("credit", 0.0)))
		s.laid = int(d.get("laid", 0))
		s.step = clampi(int(d.get("step", CLEAR)), CLEAR, LAST)
		s.layer = clampi(int(d.get("layer", 0)), 0, p.size.y - 1)
		s.high = maxi(0, int(d.get("high", 0)))
		if d.get("trees") is Array:
			for i in d.trees: s.trees[int(i)] = true
		return s

	## on to the next layer, or the next kind of work
	func go_on() -> void:
		if step == CLEAR:
			layer -= 1
			if layer >= 0: return
			step = LAY
			layer = 0
		elif step == LAY:
			layer += 1
			if layer < plan.size.y: return
			step = LAST
			layer = plan.size.y - 1
		else: step = DONE

	## how many blocks he lays at a stroke: a big build doesn't take for ever
	func at_once() -> int:
		if step == CLEAR: return 4
		return maxi(1, ceili(plan.blocks() * STROKE * 1.4 / LONGEST))

	# ── the way round it ──
	# The scaffold goes all round, a step off the walls. A place on it is one number: how far you've walked from the corner where
	# the ladder is, along +x, +z, -x and -z.
	const OFF := 0.8

	func lengths() -> Vector2:
		return Vector2(plan.size.x + 2.0 * OFF, plan.size.z + 2.0 * OFF)

	func around() -> float:
		var l := lengths()
		return 2.0 * (l.x + l.y)

	func spot(s: float) -> Vector2:
		var l := lengths()
		s = fposmod(s, 2.0 * (l.x + l.y))
		var o := Vector2(at.x - OFF, at.z - OFF)
		if s < l.x: return o + Vector2(s, 0)
		s -= l.x
		if s < l.y: return o + Vector2(l.x, s)
		s -= l.y
		if s < l.x: return o + Vector2(l.x - s, l.y)
		return o + Vector2(0, l.y - (s - l.x))

	## the place on it nearest to a cell
	func beside(i: int) -> float:
		var c := plan.cell(i)
		var l := lengths()
		var x := c.x + 0.5 + OFF
		var z := c.z + 0.5 + OFF
		var n := z
		var e := l.x - x
		var so := l.y - z
		var w := x
		var m := minf(minf(n, e), minf(so, w))
		if m == n: return x
		if m == e: return l.x + z
		if m == so: return l.x + l.y + l.x - x
		return l.x + l.y + l.x + l.y - z

	## the shorter way from one place to another, minus for backwards
	func round_to(from: float, to: float) -> float:
		var r := around()
		return wrapf(to - from, -r * 0.5, r * 0.5)

	## which floor of the scaffold a cell is done from: 0 the ground, then one every two blocks
	func floor_for(i: int) -> int:
		if step == CLEAR: return 0
		return maxi(0, (plan.cell(i).y - plan.sink) / 2)

	func floor_y(k: int) -> float:
		return at.y + plan.sink + 2.0 * k


## A builder at work on a site: to it on foot, then round it and up and down its scaffold.
class Job:
	const PACE := 2.3                    # blocks a second along the scaffold
	const CLIMB := 1.7
	const LOOKS := 60

	var works: Works
	var site: Site
	var up := false                      # on the site: their feet go where the scaffold is (Villager._physics)
	var cell := -1
	var h := 0.0                         # how high their feet are
	var on := 0                          # the floor of the scaffold they're on; 0: the ground, up and down with it
	var _way: Rounds.Way
	var _walk: Array = []
	var _at := 0
	var _left := 0.0
	var _tries := 0
	var _struck := false
	var _idle := false                   # he looked, and there's nothing he can do
	var _again := 0.0                    # nothing to build with: seconds until he looks into the chest again

	func _init(w: Works, s: Site) -> void:
		works = w
		site = s

	func leave(v) -> void:
		up = false
		cell = -1
		_way = null
		_walk = []
		v.work_t = 0.0
		v.spot = null

	## waiting for something to build with
	func waits() -> bool:
		return _idle and not site.lacks.is_empty()

	## one step of the brain: false while there's nothing to do and they go about their day
	func think(v, w, dt: float) -> bool:
		if not Works.working_hours(works.today):
			if not up: return false
			cell = -1
			return _come_down(v)
		if not up: return _come(v, w, dt)
		return true

	func _come(v, w, dt: float) -> bool:
		v.rounds.leave()
		v.work_t = 0.0
		var foot := site.spot(0.0)
		if Vector2(v.body.pos.x, v.body.pos.z).distance_to(foot) < 1.6:
			_start_here(v)
			return true
		if _way == null and _walk.is_empty():
			var fx := floori(foot.x)
			var fz := floori(foot.y)
			_way = Rounds.Way.new(Vector3i((v.body.pos + Vector3(0, 0.1, 0)).floor()), Vector3i(fx, Spawner.ground_y(w, fx, fz) + 1, fz), 1)
		v.walking = false
		if _way != null:
			if not _way.look(w, LOOKS): return true
			_walk = _way.found
			_way = null
			_at = 0
			_left = _walk.size() * 1.5 + 6.0
			_tries += int(_walk.is_empty())
		_left -= dt
		if _left <= 0.0: _tries += 1
		if _tries >= 3:                      # no way to it on foot: there all the same
			_start_here(v)
			return true
		if _left <= 0.0:
			_walk = []
			return true
		while _at < _walk.size():
			var p: Vector3i = _walk[_at]
			var to := Vector2(p.x + 0.5 - v.body.pos.x, p.z + 0.5 - v.body.pos.z)
			if to.length() > 0.4:
				v.walking = true
				v.ai_t = maxf(v.ai_t, 0.3)
				v.target_yaw = atan2(to.x, to.y)
				v.set_state(Mob.State.WANDER)
				return true
			_at += 1
		_start_here(v)
		return true

	func _start_here(v) -> void:
		_tries = 0
		_walk = []
		up = true
		on = 0
		h = v.body.pos.y
		site.stand = 0.0

	func _come_down(v) -> bool:
		if on > 0 or h > ground(v.body.world) + 0.3 or absf(site.round_to(site.stand, 0.0)) > 0.3: return true
		leave(v)
		return false

	## where the ground is at this place of the way round
	func ground(w) -> float:
		var p := site.spot(site.stand)
		var y := Spawner.ground_y(w, floori(p.x), floori(p.y)) + 1.0
		return clampf(y, site.floor_y(0) - 4.0, site.floor_y(0) + 6.0)

	## where they are and what they do there, instead of walking about
	func move(v, w, dt: float) -> void:
		var before: Vector3 = v.body.pos
		var day := Works.working_hours(works.today)
		_again -= dt
		if day and cell < 0 and (_again <= 0.0 or site.lacks.is_empty()):
			cell = works.choose(site, site.stand)
			_idle = cell < 0
			_again = 0.5 if _idle else 0.0
			_struck = false
		var to := 0.0
		var k := 0
		if day and cell >= 0:
			to = site.beside(cell)
			k = site.floor_for(cell)
			site.high = maxi(site.high, k)
		var floor_now := ground(w) if k == 0 else maxf(site.floor_y(k), ground(w))
		var climbing := k != on
		var aim := 0.0 if climbing else to
		var way := site.round_to(site.stand, aim)
		var there := absf(way) < 0.12
		if not there:
			site.stand = fposmod(site.stand + clampf(way, -PACE * dt, PACE * dt), site.around())
			if on == 0: h = move_toward(h, ground(w), 5.0 * dt)
		elif climbing:
			h = move_toward(h, floor_now, CLIMB * dt)
			if is_equal_approx(h, floor_now): on = k
		else: h = move_toward(h, floor_now, 5.0 * dt)
		var p := site.spot(site.stand)
		v.body.pos = v.body.pos.lerp(Vector3(p.x, h, p.y), minf(1.0, dt * 12.0))
		v.body.vel = Vector3.ZERO
		v.body.on_ground = true
		v.on_ground = true
		v.vel_y = 0.0
		var d: Vector3 = v.body.pos - before
		v.hspeed = Vector2(d.x, d.z).length() / maxf(dt, 0.0001)
		v.walking = false                    # (nothing of his own steers him up here)
		var busy := there and not climbing and cell >= 0
		if not there: v.target_yaw = atan2(d.x, d.z)
		elif busy:
			var c: Vector3 = Vector3(site.at + site.plan.cell(cell)) + Vector3(0.5, 0.5, 0.5) - v.body.pos
			v.target_yaw = atan2(c.x, c.z)
		v.work = move_toward(v.work, 1.0 if busy else 0.0, dt * 5.0)
		v.work_t = 1.0 if busy else 0.0
		if not busy: return
		var was: float = v.stroke
		v.stroke += dt / Works.STROKE
		v.lift = v._lift()
		if was < Villager.BLOW and v.stroke >= Villager.BLOW and not _struck:
			_struck = true
			for n in site.at_once():
				if cell < 0 or (n > 0 and site.floor_for(cell) != k): break
				if works.view != null: works.view.toss(site, cell, v.body.pos + Vector3(0, 1.1, 0))
				works.do(site, cell, n == 0)
				cell = works.choose(site, site.stand) if n < site.at_once() - 1 and not site.todo.is_empty() else -1
		if v.stroke >= 1.0:
			v.stroke = fmod(v.stroke, 1.0)
			_struck = false
			cell = -1
			_again = 0.0
