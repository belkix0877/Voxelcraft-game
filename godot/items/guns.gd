class_name Guns
extends RefCounted
## Gun specs from assets/data/guns.json (keyed by item key: SIDEARM, REPEATER, SCATTERGUN, LONG_RIFLE) and the rules
## for magazines and attachments, ported from the web version (02_blocks.js / 17_game.js).
## A gun stack carries "mag" (rounds loaded; missing = full) and "att" (fitted attachments).
## Besides damage, reload and so on, a gun may say: "aimSpread" and "sway" (its cone when aimed and still, and what
## moving adds), "range" and "far" (how far it reaches, and what's left of its damage past 40 blocks), "zoom" [iron
## sights, scope], "scope" (what its scope looks like), "bolt" (it loads one round by hand after every shot) and "fits"
## (the only fittings it takes: an old gun takes its own, which are marked "own" in items.json and go on nothing else).

static var _by_id := {}

static func spec(id: int) -> Dictionary:
	if _by_id.is_empty():
		var t: Dictionary = Data.tables.get("guns", {})
		for key in t:
			var gid := int(Data.item_ids.get(key, 0))
			if gid > 0:
				_by_id[gid] = t[key]
		if _by_id.is_empty():
			_by_id[-1] = {}
	return _by_id.get(id, {})

static func is_gun(stack) -> bool:
	return stack != null and not spec(int(stack.id)).is_empty()

static func has_att(stack, k: String) -> bool:
	return stack != null and (stack.get("att", []) as Array).has(k)

static func mag_cap(stack) -> int:
	return roundi(float(spec(int(stack.id)).get("mag", 1)) * (1.5 if has_att(stack, "mag") else 1.0))

static func mag_of(stack) -> int:
	return int(stack.mag) if stack.has("mag") else mag_cap(stack)

## does this fitting go on this gun?
static func takes(gun_id: int, fitting: int) -> bool:
	var g := spec(gun_id)
	var info := Items.info(fitting)
	if g.is_empty() or not info.has("attach"):
		return false
	if g.has("fits"):
		return (g.fits as Array).any(func(key): return int(Data.item_ids.get(key, 0)) == fitting)
	return not info.get("own", false) and not (info.attach == "scope" and String(g.get("kind", "")) == "scatter")

static func ammo_id(stack) -> int:
	return int(Data.item_ids.get(String(spec(int(stack.id)).get("ammo", "")), 0))
