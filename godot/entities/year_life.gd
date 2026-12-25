class_name YearLife
extends RefCounted
## What the year does to those who live in the land (docs/design/SEASONS.md): young ones in spring, thick wool in the cold,
## villagers with something to say about it. Winter takes nothing away: herds are as many as ever, so there's always food.

const BEARS := ["sheep", "cow", "pig"]
const GROWS := 2400.0                 # seconds until a young one is grown: two days
const NEWBORN := 0.5                  # how big it is at first, next to its mother
const WITH_YOUNG := 0.6               # so many of spring's herds bring one along
const MATE := 9.0                     # two grown ones this near each other have one, once a spring
const SELDOM := 30                     # looked for once in so many seconds
const ROOM := 4                       # and so many more animals than usual about you, at most
const HARD := 0.6                     # snow so thick that people stay in; they come out again below EASES
const EASES := 0.35

static func cold(p: Vector3) -> bool:
	return Seasons.current != null and Seasons.current.freezing(p.x, p.y, p.z)

static func snows(p: Vector3, more_than := HARD) -> bool:
	return Game.rain > more_than and cold(p)

static func spring() -> bool:
	var s := Seasons.current
	return s != null and s.over and s.season() == 0 and Seasons.swing(s.lat) >= Almanac.SEASONLESS

## the size of one that has `young` seconds to grow yet
static func size_of(young: float) -> float:
	return lerpf(1.0, NEWBORN, clampf(young / GROWS, 0.0, 1.0))

## how thick a sheep's wool is here and now, 0 .. 1
static func fleece(p: Vector3) -> float:
	var s := Seasons.current
	return clampf(remap(s.warmth_now(p.x, p.y, p.z), -0.1, Seasons.FREEZES, 0.0, 1.0), 0.0, 1.0) if s != null and s.over else 0.0

## a herd has just come into sight
static func with_young(mm: MobManager, type: String, at: Vector3) -> void:
	if type in BEARS and spring() and randf() < WITH_YOUNG: bear(mm, type, at)

static func bear(mm: MobManager, type: String, at: Vector3) -> Mob:
	var m := mm.spawn(type, at)
	if m != null: m.set_young(GROWS)
	return m

## in spring, once a second: two of a kind that keep together have a young one
static func births(mm: MobManager, cap: int) -> void:
	if not spring() or mm.mobs.is_empty() or randi() % SELDOM != 0 or mm.count(false) >= cap + ROOM: return
	var m: Mob = mm.mobs[randi() % mm.mobs.size()]
	var year := Seasons.current.year()
	if not (m.type in BEARS) or not m.alive() or m.young > 0.0 or m.bore == year or m.panic > 0.0: return
	for o in mm.mobs:
		if o != m and o.type == m.type and o.alive() and o.young <= 0.0 and o.bore != year and o.body.pos.distance_to(m.body.pos) < MATE:
			if bear(mm, m.type, m.body.pos) == null: return
			m.bore = year
			o.bore = year
			mm.sfx(m.type, m.body.pos + Vector3(0, m.head_y, 0), 0.7)
			return

## the grown one it keeps to, or null
static func mother(m: Mob) -> Mob:
	var best: Mob = null
	var near := 28.0
	for o in m.manager.mobs:
		if o.type != m.type or o == m or o.young > 0.0 or not o.alive(): continue
		var d: float = o.body.pos.distance_to(m.body.pos)
		if d < near:
			near = d
			best = o
	return best

const WORDS := [
	["There's a lamb out there still finding its legs. Go and look!", "Everything's coming up at once. Now's the time to sow.", "You can smell the thaw. I'd nearly forgotten what mud smells like."],
	["It's light until I'm asleep on my feet. I'm not complaining.", "The wheat has never been in such a hurry.", "Swim while you can. That water will be hard enough to walk on, come Deepfrost."],
	["Bring it in while it's thick! The sheaves are heavy this time of year.", "Look at those trees. As if somebody had set them alight.", "Fill your chests now. The fields will sleep before long."],
	["Under glass, with a light, the wheat doesn't know it's winter. Don't tell it.", "The sheep have their winter wool. Bring your shears.", "The fields are only asleep. The herds are still out there, if you're hungry.", "They say a Mossling sleeps so deep in the frost that you can walk right up to it."],
]
const SNOWED_IN := ["Come in, come in, and mind the snow!", "I'm not going out in that. Neither should you."]

## what a villager has to say about the time of year, every third day or so, or ""
static func word(v: Villager) -> String:
	var s := Seasons.current
	if s == null: return ""
	if snows(v.body.pos): return SNOWED_IN[posmod(v.vi, 2)]
	if Seasons.swing(s.lat) < Almanac.SEASONLESS or posmod(floori(s.today) + v.vi, 3) != 0: return ""
	var w: Array = WORDS[s.season()]
	return w[posmod(floori(s.today / 3.0) + v.vi, w.size())]
