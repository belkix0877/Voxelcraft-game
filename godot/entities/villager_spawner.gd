class_name VillagerSpawner
extends RefCounted
## Villagers live in their village (ported from legacy-web/game/js/17_spawn.js Spawner.villagers): when the player
## comes within spawns.json "villageRadius" of a village whose houses are loaded and none of its villagers
## are about, one villager appears in front of each house (smithy: a smith, big house: a builder, houses:
## farmers, shepherds and butchers), with the deals chosen for that house.
## A village is only peopled once while you stay near it (villagers you lose don't pop back in front of
## you); it can be peopled again after you have gone away and come back.
## Only villages that chunk generation has already laid out are considered, so this never lays out a
## village on the main thread.

const FORGET := 40.0              # beyond villageRadius + this, a village may be peopled again

var radius := 72.0
var peopled := {}                 # village id -> true while the player stays near it

func _init() -> void:
	radius = float(Data.tables.get("spawns", {}).get("villageRadius", 72))

func update(mm: MobManager) -> void:
	var w := mm.world
	if w == null or w.gen == null or mm.player == null:
		return
	var p := mm.player.position
	# forget villages the player has left far behind
	for id in peopled.keys():
		var xz := String(id).split(":")
		if xz.size() == 2 and Vector2(float(xz[0]) - p.x, float(xz[1]) - p.z).length() > radius + FORGET:
			peopled.erase(id)
	var reach := radius + 1.0
	for v: Dictionary in w.gen.structures.villages_near(p.x - reach, p.z - reach, p.x + reach, p.z + reach, true):
		var vid: String = v.id
		if peopled.has(vid):
			continue
		if Vector2(float(v.x) - p.x, float(v.z) - p.z).length() > radius or not w.is_ready_at(int(v.x), int(v.z)):
			continue
		var present := false
		for m in mm.mobs:
			if m is Villager and (m as Villager).village == vid:
				present = true
				break
		if present:
			peopled[vid] = true
			continue
		var all := true
		for res: Dictionary in w.gen.structures.residents(v):
			if not w.is_ready_at(floori(res.x), floori(res.z)):
				all = false
		if not all:
			continue       # wait until every house is loaded, so the village is peopled in one go
		people(mm, v)
		peopled[vid] = true

## spawns one villager per house of a village (but not those who have left it: world/care.gd); returns them
func people(mm: MobManager, v: Dictionary) -> Array:
	var out := []
	for res: Dictionary in mm.world.gen.structures.residents(v):
		if mm.care != null and mm.care.left(String(v.id), int(res.vi)): continue
		var m := one(mm, v, res)
		if m != null: out.append(m)
	return out

## one of them, in front of their house
static func one(mm: MobManager, v: Dictionary, res: Dictionary) -> Mob:
	var w := mm.world
	var x := floori(res.x)
	var z := floori(res.z)
	if not w.is_ready_at(x, z): return null
	var y := Spawner.ground_y(w, x, z)
	if y < 1: return null
	var m: Mob = null
	for k in 3:
		m = mm.spawn("villager", Vector3(res.x, y + 1 + k, res.z))
		if m != null: break
	if m == null: return null
	var prof: String = res.prof
	var vi: int = res.vi
	(m as Villager).set_villager(prof, Vector2(float(v.x) + 0.5, float(v.z) + 0.5), String(v.id), vi,
		StructureLoot.villager_trades(prof, String(v.id), vi, 1 if mm.towns != null and mm.towns.rank(String(v.id)) >= 2 else 0))
	return m
