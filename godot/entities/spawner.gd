class_name Spawner
extends RefCounted
## Decides where and when creatures appear and disappear, from assets/data/spawns.json
## (ported from legacy-web/game/js/17_spawn.js). MobManager calls update() every tick; the work runs once per
## `interval` seconds:
##   despawn  — hostiles on peaceful or beyond despawn.hostile, animals beyond despawn.passive, anything
##              fallen out of the world, and old hostiles that wandered off (age); never a befriended Mossling
##   groups may add: capOwn (the cap counts only the group's own kinds), chance (per interval), biomes
##              (biome names), twilight (dawn and dusk only)
##   spawn    — for each group of this dimension under its cap, a few tries at random spots in a ring
##              around the player: "grass" (animals by day: grass under open sky, in herds; "snow":
##              who lives where the ground is always white), "dark"
##              (monsters where the light is low, on the surface or in caves), "surface" (other dims)
## Only in loaded chunks, on solid ground (not leaves) with two free blocks above.

const OLD_AGE := 300.0          # hostiles older than this may leave when you're not near
const OLD_DIST := 32.0

var rules: Dictionary
var timer := 0.0
var dim := "over"
var villagers := VillagerSpawner.new()

func _init() -> void:
	rules = Data.tables.get("spawns", {})

static func _pick(pairs: Array) -> String:
	var r := randf()
	for p in pairs:
		r -= float(p[1])
		if r <= 0.0:
			return String(p[0])
	return String(pairs[0][0])

## highest solid block that isn't leaves (the ground under trees), or -1
static func ground_y(world: VoxelWorld, x: int, z: int) -> int:
	var c: Chunk = world.chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.stage != Chunk.Stage.READY:
		return -1
	var col := (x & 15) + (z & 15) * Blocks.CS
	for y in range(c.top, 0, -1):
		var id := c.blocks[col + y * Blocks.AREA]
		if id != Blocks.AIR and Blocks.solid[id] == 1 and not Items.is_leaves(id):
			return y
	return -1

## two free (air) blocks at y and y+1 over solid, non-leaf ground
static func standable(world: VoxelWorld, x: int, y: int, z: int) -> bool:
	if not world.is_ready_at(x, z):
		return false
	var below := world.get_block(x, y - 1, z)
	return world.get_block(x, y, z) == Blocks.AIR and world.get_block(x, y + 1, z) == Blocks.AIR \
		and Blocks.solid[below] == 1 and not Items.is_leaves(below)

func update(dt: float, mm: MobManager) -> void:
	timer -= dt
	if timer > 0.0:
		return
	timer = float(rules.get("interval", 1.0))
	despawn(mm)
	if mm.others.is_empty(): _round(mm)
	else:
		for who in [mm.you] + mm.others:      # round everybody
			mm.turn(who)
			_round(mm)
		mm.turn(mm.you)

func _round(mm: MobManager) -> void:
	if dim == "over":
		villagers.update(mm)
	var peaceful := Game.difficulty() == "peaceful"
	for g: Dictionary in rules.get("groups", []):
		if not Array(g.get("dims", ["over"])).has(dim):
			continue
		var hostile := bool(g.get("hostile", false))
		if hostile and peaceful:
			continue
		if String(g.get("name", "")) == "animals" and dim == "over": YearLife.births(mm, int(g.get("cap", 10)))
		var have := _count_own(g, mm) if bool(g.get("capOwn", false)) else mm.count(hostile)
		var cap := int(g.get("cap", 10))
		if hostile and wild_night():
			cap = cap * 3 / 2
		elif hostile and dim == "over" and Game.daylight < 0.45 and not bool(g.get("capOwn", false)):
			cap = roundi(cap * long_night())
		# land that's cared for has more animals and fewer monsters, worn land the other way round
		if dim == "over" and mm.care != null and not bool(g.get("capOwn", false)):
			var k := mm.care.at(mm.player.position.x, mm.player.position.z) / 100.0
			cap = maxi(1, roundi(cap * (1.0 - 0.35 * k if hostile else 1.0 + 0.5 * k)))
		if have >= cap or mm.mobs.size() >= MobManager.MAX_MOBS:
			continue
		if g.has("chance") and randf() >= float(g.chance):
			continue
		for i in int(g.get("tries", 4)):
			if try_group(g, mm):
				break

## a group with its own cap ("capOwn"): counts only its own kinds (a befriended Mossling doesn't count)
static func _count_own(g: Dictionary, mm: MobManager) -> int:
	var kinds := {}
	for t in g.get("types", []):
		kinds[String(t[0])] = true
	var n := 0
	for m in mm.mobs:
		if kinds.has(m.type) and m.alive() and m.get("owned") != true:
			n += 1
	return n

## a thunderstorm overhead with "more monsters in thunderstorms" on: they come out as if it were night (off by default)
static func wild_night() -> bool:
	return Game.rain > 0.85 and bool(Settings.get_value("storm_monsters"))

## the longer the night, the thinner monsters are spread through it: a winter's day holds no more danger than one in spring,
## only more dark, and in a polar winter, when no sun burns them, half as many roam. 1: a night as long as the day, or shorter
static func long_night() -> float:
	return 1.0 if Seasons.current == null else clampf(0.25 / Seasons.current.sunrise(), 0.5, 1.0)

## dawn or dusk (for "twilight" groups): the sun low over the horizon
static func is_twilight(t: float) -> bool:
	return (t > 0.2 and t < 0.32) or (t > 0.68 and t < 0.8)

## removes creatures that are too far, not allowed on this difficulty, or lost in the void
func despawn(mm: MobManager) -> void:
	var D: Dictionary = rules.get("despawn", {})
	var peaceful := Game.difficulty() == "peaceful"
	for m in mm.mobs.duplicate():
		var mob: Mob = m
		# villagers are measured from their village, so they stay while it is near
		var at: Vector3 = mob.call("anchor") if mob.has_method("anchor") else mob.body.pos
		var p := (mm.player if mm.others.is_empty() else mm.nearest(at)).position
		var d := Vector2(at.x - p.x, at.z - p.z).length()
		var go := false
		if mob.has_method("persistent") and mob.persistent():
			go = false   # a befriended Mossling stays wherever it is
		elif bool(mob.def.get("boss", false)):
			go = d > float(D.get("boss", 220))
		elif mob.hostile:
			go = peaceful or d > float(D.get("hostile", 72)) \
				or (mob.age > OLD_AGE and d > OLD_DIST and mob.alive() and randf() < 1.0 / 30.0)
		else:
			go = d > float(D.get("passive", 110))
		if go and mob.barrow != "" and not peaceful and mob.alive():
			mm.guard_left.emit(mob)   # parked by BarrowManager, back when you return to its room
		if go or mob.body.pos.y < 0.5:   # fell into the void (bodies come to rest on the y = 0 floor)
			mm.remove(mob)

## one attempt at one random spot; true when something spawned
func try_group(g: Dictionary, mm: MobManager) -> bool:
	var w := mm.world
	var p := mm.player.position
	var dist: Array = g.get("dist", [24, 56])
	var a := randf() * TAU
	var r := float(dist[0]) + randf() * (float(dist[1]) - float(dist[0]))
	var x := floori(p.x + cos(a) * r)
	var z := floori(p.z + sin(a) * r)
	if not w.is_ready_at(x, z):
		return false
	if bool(g.get("hostile", false)) and mm.towns != null and mm.towns.here and mm.towns.safe(x, z):
		return false
	var surf := ground_y(w, x, z)
	if surf < 1:
		return false
	var where := String(g.get("where", "surface"))
	if where == "grass":
		var snow := w.get_block(x, surf, z) == Blocks.SNOW_GRASS
		if (snow and not g.has("snow")) or (not snow and w.get_block(x, surf, z) != Blocks.GRASS) or MobLight.sky(w, x, surf + 1, z) < int(g.get("minSky", 12)):
			return false
		if bool(g.get("twilight", false)) and not is_twilight(Game.sun_time):
			return false
		if g.has("biomes") and w.gen != null and not Array(g.biomes).has(WorldGen.BIOME_NAMES[w.gen.biome_at(x, z)]):
			return false
		var type := _pick(g.snow if snow else g.types)
		var herd: Array = g.get("herd", [1, 1])
		var n := int(herd[0]) + randi() % (int(herd[1]) - int(herd[0]) + 1)
		var made := 0
		for k in n:
			var hx := x + randi() % 3 - 1
			var hz := z + randi() % 3 - 1
			var hy := ground_y(w, hx, hz)
			if hy > 0 and standable(w, hx, hy + 1, hz):
				if mm.spawn(type, Vector3(hx + 0.5, hy + 1, hz + 0.5)) != null:
					made += 1
					if made == 1: YearLife.with_young(mm, type, Vector3(hx + 0.5, hy + 1, hz + 0.5))
		return made > 0
	if where == "dark":
		var y := surf + 1
		if randf() >= 1.0 - float(g.get("caveChance", 0.5)):
			y = clampi(floori(p.y + (randf() - 0.5) * 32.0), 2, surf)
		if not standable(w, x, y, z):
			return false
		if MobLight.effective(w, x, y, z, 0.0 if wild_night() else Game.daylight) > int(g.get("maxLight", 7)):
			return false
		var type := _pick(g.types)
		var m := mm.spawn(type, Vector3(x + 0.5, y, z + 0.5))
		if m != null and type == "slime":
			m.set_size(2)
		return m != null
	# surface: any solid ground that isn't lava
	var y := surf + 1
	var ground := w.get_block(x, y - 1, z)
	if y < 3 or not standable(w, x, y, z) or ground == Blocks.LAVA:
		return false
	var type := _pick(g.types)
	return mm.spawn(type, Vector3(x + 0.5, y + (1.5 if bool(mm.defs().get(type, {}).get("flies", false)) else 0.0), z + 0.5)) != null
