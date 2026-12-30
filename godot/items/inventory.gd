class_name Inventory
extends RefCounted
## The player's 36 slots (0–8 are the hotbar) and 4 armor slots (head, chest, legs, feet).
## Ported from the web version. Every change should be followed by changed() so the HUD and screens refresh.

const SIZE := 36
const HOTBAR := 9

var slots: Array = []     # stack Dictionary or null
var armor: Array = [null, null, null, null]
var known: Array = []     # what this player can make because they've had one (recipes marked "found"): item ids

func _init(n := SIZE) -> void:
	slots.resize(n)
	slots.fill(null)

## tell listeners (HUD, open screens) that the contents changed
func changed() -> void:
	for id in _learn(slots):
		Events.emit_event("toast", {"text": "You know how %s %s is made now" % ["an" if Data.name_of(id).left(1) in ["A", "E", "I", "O", "U"] else "a", Data.name_of(id)], "icon": id})
	Events.emit_event("inventory_changed", {"inv": self})

## notes what's in these slots (and in packs in them) that can only be made once you've had one; returns what was new
func _learn(from: Array) -> Array:
	var new := []
	for s in from:
		if s == null: continue
		if Crafting.found_first(int(s.id)) and not known.has(int(s.id)):
			known.append(int(s.id))
			new.append(int(s.id))
		if s.get("bag") is Array: new.append_array(_learn(s.bag))
	return new

## adds items, stacking onto matching stacks first; returns how many did not fit
func add(id: int, count := 1, dur := -1) -> int:
	if id <= 0 or count <= 0:
		return 0
	var mx := Items.max_stack(id)
	if mx > 1:
		for i in slots.size():
			if count <= 0: break
			var s = slots[i]
			if s != null and int(s.id) == id and int(s.count) < mx:
				var t: int = min(count, mx - int(s.count))
				s.count = int(s.count) + t
				count -= t
	for i in slots.size():
		if count <= 0: break
		if slots[i] == null:
			var t: int = min(count, mx)
			slots[i] = Items.mk_stack(id, t, dur)
			count -= t
	return count

## the slots inside a pack (a satchel, a creel), made when it's first asked for
static func bag_of(s: Dictionary) -> Array:
	if not (s.get("bag") is Array): s.bag = []
	while s.bag.size() < int(Items.info(int(s.id)).get("bag", 0)): s.bag.append(null)
	return s.bag

## one of an item into a pack made for its kind (a fish into a creel): onto its own kind first, then a free slot.
## False: no such pack, or they're all full
func stow(id: int) -> bool:
	for onto in [true, false]:
		for s in slots:
			if s == null or not Items.info(id).has(Items.info(int(s.id)).get("only", "-")): continue
			var bag := bag_of(s)
			for i in bag.size():
				if onto and bag[i] != null and int(bag[i].id) == id and int(bag[i].count) < Items.max_stack(id):
					bag[i].count = int(bag[i].count) + 1
					return true
				if not onto and bag[i] == null:
					bag[i] = Items.mk_stack(id, 1)
					return true
	return false

## how many you carry, with what's in the packs made for it (fish: loose and in the creel)
func count_all(id) -> int:
	var n := count(id)
	for s in slots:
		if s == null or not Items.info(int(s.id)).has("only"): continue
		for inner in bag_of(s):
			if inner != null and _matches(id, int(inner.id)): n += int(inner.count)
	return n

## takes n of them: the loose ones first, then out of those packs
func take_all(id, n: int) -> void:
	n -= take(id, n).size()
	for s in slots:
		if n <= 0: return
		if s == null or not Items.info(int(s.id)).has("only"): continue
		var bag := bag_of(s)
		for i in bag.size():
			if n <= 0 or bag[i] == null or not _matches(id, int(bag[i].id)): continue
			var t := mini(n, int(bag[i].count))
			bag[i].count = int(bag[i].count) - t
			n -= t
			if int(bag[i].count) <= 0: bag[i] = null

## adds a whole stack (keeps durability); returns what is left over (or null)
func add_stack(stack):
	if stack == null:
		return null
	if Items.max_stack(int(stack.id)) == 1:
		# a tool, armor piece or gun keeps every field it carries (durability, magazine, attachments)
		for i in slots.size():
			if slots[i] == null:
				var one: Dictionary = stack.duplicate(true)
				one.count = 1
				slots[i] = one
				if int(stack.count) <= 1:
					return null
				var more: Dictionary = stack.duplicate(true)
				more.count = int(stack.count) - 1
				return add_stack(more)
		return stack
	var left := add(int(stack.id), int(stack.count), int(stack.get("dur", -1)))
	if left <= 0:
		return null
	var rest: Dictionary = stack.duplicate()
	rest.count = left
	return rest

## Sort (the inventory screens' button, as in the web version): the 27 slots above the hotbar are merged
## into full stacks and ordered blocks, then tools and weapons, armor, food and the rest; by id, bigger stacks
## first. The hotbar stays as it is. Returns whether anything moved.
func sort() -> bool:
	var before := str(slots)
	var items := []
	for i in range(HOTBAR, slots.size()):
		if slots[i] != null:
			items.append(slots[i])
			slots[i] = null
	var merged := []
	for s in items:
		var mx := Items.max_stack(int(s.id))
		if mx > 1:
			for m in merged:
				if int(s.count) <= 0:
					break
				if int(m.id) == int(s.id) and int(m.count) < mx:
					var t: int = mini(int(s.count), mx - int(m.count))
					m.count = int(m.count) + t
					s.count = int(s.count) - t
		if int(s.count) > 0:
			merged.append(s)
	merged.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca := sort_group(int(a.id))
		var cb := sort_group(int(b.id))
		if ca != cb:
			return ca < cb
		if int(a.id) != int(b.id):
			return int(a.id) < int(b.id)
		return int(a.count) > int(b.count))
	for i in merged.size():
		slots[HOTBAR + i] = merged[i]
	return str(slots) != before

## 0 blocks, 1 tools and weapons, 2 armor, 3 food, 4 everything else
static func sort_group(id: int) -> int:
	if Data.is_block(id):
		return 0
	var it: Dictionary = Data.items.get(id, {})
	if it.has("tool") or it.has("dmg"):
		return 1
	if it.has("armor"):
		return 2
	if it.has("food"):
		return 3
	return 4

## how many of this id would still fit
func room(id: int) -> int:
	var mx := Items.max_stack(id)
	var n := 0
	for s in slots:
		if s == null: n += mx
		elif int(s.id) == id and mx > 1: n += mx - int(s.count)
	return n

## how many items match id (an int, or an Array of ids for a group such as "any planks")
func count(id) -> int:
	var n := 0
	for s in slots:
		if s != null and _matches(id, int(s.id)):
			n += int(s.count)
	return n

## removes n matching items, last slots first; returns the ids taken (one per item)
func take(id, n: int) -> Array:
	var got := []
	for i in range(slots.size() - 1, -1, -1):
		if n <= 0: break
		var s = slots[i]
		if s == null or not _matches(id, int(s.id)):
			continue
		var t: int = min(n, int(s.count))
		s.count = int(s.count) - t
		n -= t
		for k in t: got.append(int(s.id))
		if int(s.count) <= 0:
			slots[i] = null
	return got

static func _matches(want, id: int) -> bool:
	if want is Array:
		for w in want:
			if int(w) == id: return true
		return false
	return int(want) == id

func armor_points() -> int:
	var n := 0
	for s in armor:
		if s != null:
			n += int(Items.info(int(s.id)).get("armor", {}).get("points", 0))
	return n

## how many armour pieces of one material you wear (Thornhide, mat 4, hurts creatures that strike you)
func armor_pieces(mat: int) -> int:
	var n := 0
	for s in armor:
		if s != null and int(Items.info(int(s.id)).get("armor", {}).get("mat", -1)) == mat:
			n += 1
	return n

func is_empty() -> bool:
	for s in slots:
		if s != null: return false
	for s in armor:
		if s != null: return false
	return true

func clear() -> void:
	slots.fill(null)
	armor = [null, null, null, null]

func to_dict() -> Dictionary:
	return {"slots": slots.duplicate(true), "armor": armor.duplicate(true), "known": known.duplicate()}

## loads saved contents; unknown ids are dropped (content may change between versions)
func load_dict(d: Dictionary) -> void:
	clear()
	var src: Array = d.get("slots", [])
	for i in min(src.size(), slots.size()):
		slots[i] = _clean(src[i])
	var arm: Array = d.get("armor", [])
	for i in min(arm.size(), 4):
		var s = _clean(arm[i])
		if s != null and Items.info(int(s.id)).has("armor"):
			armor[i] = s
	# what they can make: as saved, and whatever they carry now (a save from before this was kept)
	known = []
	var had = d.get("known", [])
	if had is Array:
		for id in had:
			if (id is float or id is int) and Crafting.found_first(int(id)) and not known.has(int(id)): known.append(int(id))
	_learn(slots)

static func _clean(s):
	if not (s is Dictionary) or not s.has("id"):
		return null
	for k in ["id", "count", "dur", "mag"]:
		if s.has(k) and not (s[k] is int or s[k] is float): return null
	var id := int(s.id)
	if not (Data.is_block(id) or Data.items.has(id)) or int(s.get("count", 0)) <= 0:
		return null
	var out := {"id": id, "count": int(s.count)}
	if s.has("dur"):
		out.dur = int(s.dur)
	if s.has("mag"):
		out.mag = int(s.mag)            # rounds loaded in a gun
	if s.get("att") is Array:
		var att: Array = []
		for a in s.att:
			if a is String or a is StringName: att.append(String(a))         # fitted gun attachments: scope, mag, muzzle, grip
		out.att = att
	Guns.clean_notes(s, out)           # a reload left halfway, a stuck case
	var bag_n := int(Items.info(id).get("bag", 0))
	if bag_n > 0 and s.get("bag") is Array:
		var bag: Array = []
		for i in bag_n:
			var inner = _clean(s.bag[i]) if i < (s.bag as Array).size() else null
			bag.append(null if inner != null and Items.info(int(inner.id)).has("bag") else inner)   # no packs in packs
		out.bag = bag
	return out
