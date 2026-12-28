class_name FishLog
extends RefCounted
## What you've caught: the journal's Fish page (docs/design/FISHING.md). Kept with the world as world_info.fish, one entry a
## kind: {n: how many, cm: the biggest, day: when that was, date: and in words, x, z: where}.

## where and when to look, told of each kind you haven't had yet. In the order of the page
static var HINTS := {
	"trout": "In rivers, nose to the current. Look behind stones.",
	"perch": "In still water, by day.",
	"carp": "In slow, warm water on a summer's day.",
	"reedpike": "By the bank of still water, as the sun comes and goes.",
	"sunfin": "Right at the top of warm water, at noon.",
	"pebble": "In the shallows, on a spring day.",
	"glasseye": "Over deep water, at night. Its eyes give it away.",
	"frostling": "Beneath the ice.",
	"stormback": "Nobody goes out in the weather it likes.",
}

static func all() -> Dictionary:
	var d = Game.world_info.get("fish")
	return d if d is Dictionary else {}

static func of(kind: String) -> Dictionary:
	var d = all().get(kind)
	return d if d is Dictionary else {}

static func kinds() -> int:
	var n := 0
	for k in HINTS: n += int(not of(k).is_empty())
	return n

## one more. True if it's the first of its kind, or bigger than any before
static func add(kind: String, cm: int, at: Vector3, day: int) -> bool:
	if not Game.world_info.get("fish") is Dictionary: Game.world_info["fish"] = {}
	var had := of(kind)
	var best := had.is_empty() or cm > int(had.get("cm", 0))
	var e := had if not best else {"cm": cm, "day": day, "x": floori(at.x), "z": floori(at.z)}
	if best and Seasons.current != null and Seasons.current.over: e["date"] = Seasons.current.date()
	e["n"] = int(had.get("n", 0)) + 1
	Game.world_info["fish"][kind] = e
	return best

static func title(kind: String) -> String:
	return Data.name_of(int(Data.item_ids[Fish.KINDS[kind].item])) if not of(kind).is_empty() else "?"

## the lines under its name
static func told(kind: String) -> Array[String]:
	var e := of(kind)
	if e.is_empty(): return [HINTS[kind]]
	var out: Array[String] = ["%d caught  ·  the biggest %d cm" % [int(e.get("n", 1)), int(e.get("cm", 0))]]
	out.append("%s, at %d, %d" % [String(e.get("date", "Day %d" % int(e.get("day", 1)))), int(e.get("x", 0)), int(e.get("z", 0))])
	return out
