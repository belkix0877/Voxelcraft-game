class_name Tally
extends RefCounted
## What one guest can own, as the host counts it: what came in (picked up, broken, out of a chest, traded, fished) less what went
## out (put down, thrown, laid in a chest, shot). It isn't a second bag and repeats nothing the guest's game does: it only knows sums.
## When their game says what's in the bag, one question is asked: can that have been made of what came in? The recipes, the furnace
## and the mill say what can be made of what. A sum may go below nought for a while: they used something the host hasn't seen
## made yet. What nobody can explain is what bag() gives back.

const FURNACE := -1                  # a turn of a furnace: smelting needs one, and there's one every Crafting.COOK_TIME
const DEEP := 6                      # so many steps from what was found to what was made of it
const STEPS := 2000                  # and so much thought a question may take

var sum := {}                        # item -> how many
var uses := {}                       # item that wears -> uses left, all of that kind together
var turns := 0                       # of a furnace, while one is open or has just been
var worn := {}                       # kind of tool -> blocks taken out that ask for one, since the last bag
var said := 0                        # the number of the last thing we gave or took
var open = null                      # what lay in the chest or furnace they have open (a heap), or null
var open_said := 0
var _later: Array = []               # [number, heap, when]: given or taken, and not in a bag of theirs yet
var _since = null                    # they lie there: what the host has given them since (a heap)
var _could := {}                     # what they hadn't, and can have made since the last bag
var _steps := 0

# ── heaps: {"n": {item: how many}, "u": {item: uses left}} ──
static func heap(stacks: Array) -> Dictionary:
	var h := {"n": {}, "u": {}}
	for s in stacks: if s != null: _onto(h, s)
	return h

static func one(id: int, n := 1) -> Dictionary: return {"n": {id: n}, "u": {id: wears(id) * n} if wears(id) > 0 else {}}

## how many uses a new one has; 0: it doesn't wear, or fills itself again (the Noonglass)
static func wears(id: int) -> int:
	return 0 if id == Noonglass.id() else int(Items.info(id).get("dur", 0))

static func _onto(h: Dictionary, s: Dictionary) -> void:
	var id := int(s.id)
	var n := int(s.count)
	h.n[id] = int(h.n.get(id, 0)) + n
	var most := wears(id)
	if most > 0: h.u[id] = int(h.u.get(id, 0)) + int(s.get("dur", most)) * n
	if Guns.is_gun(s):                                    # the rounds in it, and what is fitted to it
		var ammo := Guns.ammo_id(s)
		h.n[ammo] = int(h.n.get(ammo, 0)) + maxi(Guns.rounds_in(s), 0) * n
		for k in s.get("att", []):
			var f := fitting(id, String(k))
			if f > 0: h.n[f] = int(h.n.get(f, 0)) + n
	for inner in s.get("bag", []): if inner != null: _onto(h, inner)

static func fitting(gun: int, k: String) -> int:
	for id: int in Data.items:
		if String(Data.items[id].get("attach", "")) == k and Guns.takes(gun, id): return id
	return 0

static func _add(to: Dictionary, what: Dictionary, times := 1) -> void:
	for id in what:
		to[id] = int(to.get(id, 0)) + int(what[id]) * times
		if to[id] == 0: to.erase(id)

# ── what can be made of what ──
static var _ways := {}               # item -> [{out, needs: [[[items], how many], ...], back: {item: n}}, ...]

static func ways(id: int) -> Array:
	if _ways.is_empty(): _learn()
	return _ways.get(id, [])

static func _way(id: int, out: int, needs: Array, back := {}) -> void:
	if not _ways.has(id): _ways[id] = []
	_ways[id].append({"out": out, "needs": needs, "back": back})

static func _learn() -> void:
	_ways[0] = []
	for r: Dictionary in Data.recipes:
		var count := {}
		var first := {}
		if r.has("items"):
			for w in r.items:
				count[str(w)] = int(count.get(str(w), 0)) + 1
				first[str(w)] = w
		else:
			for row in r.rows:
				for ch in String(row):
					if ch == ".": continue
					var w = r.key[ch]
					count[str(w)] = int(count.get(str(w), 0)) + 1
					first[str(w)] = w
		var needs := []
		var back := {}
		for k in count:
			var ids := []
			for w in (first[k] if first[k] is Array else [first[k]]): ids.append(int(w))
			needs.append([ids, count[k]])
			var empties := int(Items.info(ids[0]).get("empties", 0))
			if empties > 0: _add(back, {empties: count[k]})
		var id := int(r.out[0])
		if Guns.is_gun({"id": id}):                       # (a new gun is loaded)
			_add(back, {Guns.ammo_id({"id": id}): Guns.mag_cap({"id": id}) * int(r.out[1])})
		_way(id, int(r.out[1]), needs, back)
	for from in Data.smelting: _way(int(Data.smelting[from]), 1, [[[int(from)], 1], [[FURNACE], 1]])
	Interaction._mill_table()
	for ore in Interaction.MILL: _way(int(Interaction.MILL[ore]), Interaction.MILL_DUST, [[[int(ore)], 1]])
	for id: int in Data.items:                            # (a bucket can always be emptied)
		var empties := int(Data.items[id].get("empties", 0))
		if empties > 0: _way(empties, 1, [[[id], 1]])

## Trying things out: every change is noted, and what came to nothing is undone to where it began
var _notes: Array = []

func _put(have: Dictionary, id: int, n: int) -> void:
	_notes.append(id)
	_notes.append(int(have.get(id, 0)))
	have[id] = n

func _undo(have: Dictionary, to: int) -> bool:
	while _notes.size() > to:
		var was: int = _notes.pop_back()
		have[_notes.pop_back()] = was
	return false

## takes n of an item out of what there is, making what's missing. False: it can't be, and nothing is taken
func _draw(have: Dictionary, id: int, n: int, trail: Array) -> bool:
	_steps -= 1
	if _steps < 0: return false
	var there := maxi(int(have.get(id, 0)), 0)
	if there >= n:
		_put(have, id, there - n)
		return true
	if id in trail or trail.size() >= DEEP or ways(id).is_empty(): return false
	var from := _notes.size()
	_put(have, id, 0)
	return _make(have, id, n - there, trail + [id]) or _undo(have, from)

func _make(have: Dictionary, id: int, n: int, trail: Array) -> bool:
	var from := _notes.size()
	for w: Dictionary in ways(id):
		var times := ceili(float(n) / w.out)
		if not _with(have, w, times, trail): continue
		_put(have, id, int(have.get(id, 0)) + times * int(w.out) - n)
		return true
	if n <= 1 or ways(id).size() < 2: return false
	var left := n                                         # some this way and some that
	while left > 0:
		var made := false
		for w: Dictionary in ways(id):
			if left <= 0 or not _with(have, w, 1, trail): continue
			left -= int(w.out)
			made = true
		if not made: return _undo(have, from)
	_put(have, id, int(have.get(id, 0)) - left)
	return true

func _with(have: Dictionary, w: Dictionary, times: int, trail: Array) -> bool:
	var from := _notes.size()
	for need: Array in w.needs: if not _any(have, need[0], int(need[1]) * times, trail): return _undo(have, from)
	for id: int in w.back: _put(have, id, int(have.get(id, 0)) + int(w.back[id]) * times)
	return true

## n of these, whichever: first those that are there
func _any(have: Dictionary, ids: Array, n: int, trail: Array) -> bool:
	var from := _notes.size()
	for id: int in ids:
		var t := mini(maxi(int(have.get(id, 0)), 0), n)
		if t <= 0: continue
		_put(have, id, int(have[id]) - t)
		n -= t
	if n == 0: return true
	for id: int in ids: if _draw(have, id, n, trail): return true
	if ids.size() < 2 or n < 2: return _undo(have, from)
	while n > 0:
		if not ids.any(func(id: int) -> bool: return _draw(have, id, 1, trail)): return _undo(have, from)
		n -= 1
	return true

## how much of what's wanted can't be made of what there is. What's used is gone from `have` afterwards
func _short(want: Dictionary, have: Dictionary) -> Dictionary:
	if want.is_empty(): return {}
	_notes.clear()
	_steps = STEPS
	var ids := want.keys()                                # what is made of things first, and of those a tool, a gun or a hat
	var rank := func(id: int) -> int: return (4 if Guns.is_gun({"id": id}) else 2 if Items.max_stack(id) == 1 else 1) if ways(id).size() > 0 else 0
	ids.sort_custom(func(a: int, b: int) -> bool: return rank.call(a) > rank.call(b) if rank.call(a) != rank.call(b) else a > b)
	var orders := [ids, ids.duplicate()]                  # (what is taken first can be in the way of the rest)
	orders[1].reverse()
	for order: Array in orders:
		if order.all(func(id: int) -> bool: return _draw(have, id, int(want[id]), [])): return {}
		_undo(have, 0)
	var out := {}
	_steps = maxi(_steps, STEPS / 2)
	for id: int in ids:
		var n := int(want[id])
		var step := n
		while n > 0 and step > 0 and _steps > 0:
			if step <= n and _draw(have, id, step, []): n -= step
			else: step /= 2
		if n > 0: out[id] = n
	return out

# ── coming in and going out ──
func gain(h: Dictionary) -> void:
	_add(sum, h.n)
	_add(uses, h.u)

## something the host gives them, or takes (n below nought): numbered, because a bag that's on its way here can't have it yet
func give(h: Dictionary, times := 1) -> int:
	said += 1
	var what := {"n": {}, "u": {}}
	_add(what.n, h.n, times)
	_add(what.u, h.u, times)
	gain(what)
	_later.append([said, what, Time.get_ticks_msec()])
	if _since != null:
		_add(_since.n, what.n)
		_add(_since.u, what.u)
	return said

static var _kinds: Array = []
static func _rounds() -> Array:
	if _kinds.is_empty():
		var all := {}
		for id: int in Data.items: if Guns.is_gun({"id": id}): all[Guns.ammo_id({"id": id})] = true
		_kinds = all.keys()
	return _kinds

const FLIES := 5000                   # ms a round may be on its way, slow lines and all
var air := {}                        # ammunition -> [how many, since when]: shot before the bag was told, and not landed

func _in_air(a: int) -> int:
	return air[a][0] if air.has(a) and Time.get_ticks_msec() - air[a][1] < FLIES else 0

## a round lands: one that was in the air, or one that's still in the bag we know
func pay_round(a: int) -> bool:
	if _in_air(a) > 0:
		air[a][0] -= 1
		return true
	return pay(one(a))

## it goes out of their hands. False: they can't have had it, and it stays as it was
func pay(h: Dictionary, sure := false) -> bool:
	_add(sum, h.n, -1)
	_add(uses, h.u, -1)
	if sure or _afford(): return true
	_add(sum, h.n)
	_add(uses, h.u)
	return false

func _afford() -> bool:
	if sum.values().all(func(n: int) -> bool: return n >= 0) and uses.values().all(func(n: int) -> bool: return n >= 0): return true
	return _debts(true).is_empty()

## what was used and can't have been there. just_ask: the sums stay as they are; else what it was made of is taken off them
func _debts(just_ask: bool) -> Dictionary:
	var want := {}
	var have := {FURNACE: turns}
	for id: int in sum: (want if sum[id] < 0 else have)[id] = absi(sum[id])
	for id: int in uses:
		var more := ceili((-int(uses[id]) - int(want.get(id, 0)) * wears(id)) / float(maxi(wears(id), 1)))
		if uses[id] < 0 and more > 0: want[id] = int(want.get(id, 0)) + more
	var out := _short(want, have)
	if just_ask: return out
	turns = int(have.get(FURNACE, 0))
	have.erase(FURNACE)
	sum = have
	return out

## have they one of these, or can they have made one since?
func has(id: int) -> bool:
	if int(sum.get(id, 0)) > 0 or _could.has(id): return true
	if not pay({"n": {id: 1}, "u": {}}): return false
	_add(sum, {id: 1})
	_could[id] = true
	return true

func has_any(ids: Array) -> bool: return ids.any(func(id: int) -> bool: return int(sum.get(id, 0)) > 0) or ids.any(has)

func owned() -> Array: return sum.keys().filter(func(id: int) -> bool: return sum[id] > 0) + _could.keys()

## what their game says is in the bag, in the hand and in what they have open, when it had heard of what we gave up to number `heard`.
## {"n": {item: how many too many}, "u": {item: uses too many}}: what can't be; it isn't counted from here on
func bag(stacks: Array, heard: int, opened := false) -> Dictionary:
	if open != null and not opened and heard >= open_said: let_go()
	_later = _later.filter(func(e: Array) -> bool: return e[0] > heard)
	var now := heap(stacks)
	for e: Array in _later:
		_add(now.n, e[1].n)
		_add(now.u, e[1].u)
	var want := {}
	var have := {FURNACE: turns}
	for id: int in sum.keys() + now.n.keys():
		var d := int(now.n.get(id, 0)) - int(sum.get(id, 0))
		if d > 0: want[id] = d
		elif d < 0: have[id] = -d
	# a tool with more uses than all of them had is a new one (and an old one is gone)
	var new := {}
	for id: int in now.u:
		var full := wears(id)
		var over := int(now.u[id]) - int(uses.get(id, 0)) - int(want.get(id, 0)) * full
		if over > 0: new[id] = ceili(float(over) / full)
	for kind: String in worn:                             # so many blocks can't be taken out without one of these wearing
		var had := 0
		var has_now := 0
		var most := 0
		for id: int in now.u:
			if String(Items.info(id).get("tool", {}).get("type", "")) != kind: continue
			had += (int(want.get(id, 0)) + int(new.get(id, 0))) * wears(id)
			has_now += int(now.u[id])
			if most == 0 or int(now.u[id]) > int(now.u[most]): most = id
		for id: int in uses: if String(Items.info(id).get("tool", {}).get("type", "")) == kind: had += int(uses[id])
		if most > 0 and has_now > had - int(worn[kind]): new[most] = int(new.get(most, 0)) + 1
	_add(want, new)
	var out := {"n": _short(want, have), "u": {}}
	for id: int in out.n.keys():
		if not new.has(id): continue
		var k := mini(int(new[id]), int(out.n[id]))       # (there may be one; it can't be as good as that)
		_add(out.n, {id: -k})
		var least := int(uses.get(id, 0)) + (int(want[id]) - int(new[id])) * wears(id)
		out.u[id] = clampi(int(now.u[id]) - maxi(least, 0), 1, int(now.u[id]))
	for a: int in _rounds():                        # rounds that are gone and haven't landed: they're in the air
		var gone := int(sum.get(a, 0)) - int(now.n.get(a, 0))
		if gone > 0: air[a] = [_in_air(a) + gone, Time.get_ticks_msec()]
	sum = now.n
	uses = now.u
	worn = {}
	_could = {}
	if open == null: turns = 0
	return out

## what they had open is shut, or taken away: what lies in it isn't theirs any more
func let_go() -> void:
	if open != null: pay(open, true)
	open = null

func opens(h: Dictionary) -> int:
	let_go()
	open = h
	open_said = give(h)
	turns = 0
	return open_said

## they fall: all they carry lies there now, and is thrown down by their game...
func fell() -> void:
	if _since != null: return
	_since = {"n": {}, "u": {}}
	for e: Array in _later:                               # (what was on its way to them may have come too late to fall with the rest)
		if e[2] < Time.get_ticks_msec() - 3000: continue
		_add(_since.n, e[1].n)
		_add(_since.u, e[1].u)

## ...and when they get up, what they have is what came to them after that
func got_up() -> void:
	if _since == null: return
	sum = _since.n
	uses = _since.u
	_could = {}
	_since = null

## they're gone, and the bag we keep for them is a little old: what went out since then isn't in it any more
func at_the_end(inventory: Dictionary) -> void:
	let_go()
	_debts(false)
	var kept := heap(Wire.list(inventory.get("slots")) + Wire.list(inventory.get("armor")))
	var over := {}
	for id: int in kept.n: if int(kept.n[id]) > int(sum.get(id, 0)): over[id] = int(kept.n[id]) - maxi(int(sum.get(id, 0)), 0)
	take_out([inventory.get("slots"), inventory.get("armor")], over)

## so many of these out of the slots (lists of stacks), loose ones first, then out of packs and magazines, and uses off what wears
static func take_out(lists: Array, n: Dictionary, u := {}) -> void:
	for id: int in n:
		var left := int(n[id])
		for list in lists: if list is Array: left = _out_of(list, id, left)
		for list in lists:
			if left <= 0 or not list is Array: continue
			for s in list:
				if s == null: continue
				if left > 0 and s.get("bag") is Array: left = _out_of(s.bag, id, left)
				if left > 0 and Guns.is_gun(s) and Guns.ammo_id(s) == id:
					var t := mini(left, maxi(Guns.mag_of(s), 0))
					s.mag = Guns.mag_of(s) - t
					left -= t
					if left > 0 and Guns.rounds_in(s) > 0:      # (a ball that's rammed down)
						s.erase("step")
						left -= 1
				if left > 0 and s.get("att") is Array:
					for k in s.att.duplicate():
						if left > 0 and fitting(int(s.id), String(k)) == id:
							s.att.erase(k)
							left -= 1
	for id: int in u:
		var left := int(u[id])
		for list in lists:
			if not list is Array: continue
			for s in list:
				if s == null or int(s.id) != id or left <= 0: continue
				var t := mini(left, maxi(int(s.get("dur", wears(id))) - 1, 0))
				s.dur = int(s.get("dur", wears(id))) - t
				left -= t

static func _out_of(list: Array, id: int, left: int) -> int:
	for i in range(list.size() - 1, -1, -1):
		var s = list[i]
		if left <= 0 or s == null or int(s.id) != id: continue
		var t := mini(left, int(s.count))
		s.count = int(s.count) - t
		left -= t
		if int(s.count) <= 0: list[i] = null
	return left

# ── blocks ──
static var _drops := {}
static var _placed_by := {}

## the most that can come out of a block (chance at its kindest), harvested by hand or by the right tool, or cut with shears
static func most_of(id: int, meta: int, shears: bool) -> Dictionary:
	var k := [id, meta, shears]
	if _drops.has(k): return _drops[k]
	var most := {}
	var with: Array = [null]
	if shears: with.append({"id": int(Data.item_ids.SHEARS), "count": 1})
	for h in with:
		for i in 50:
			for e: Array in Items.block_drops(id, meta, i / 50.0, h): most[int(e[0])] = maxi(int(most.get(int(e[0]), 0)), int(e[1]))
	if id == Blocks.WHEAT and meta >= 7: _add(most, {int(Data.item_ids.WHEAT): 1})       # (an autumn field)
	_drops[k] = most
	return most

## what is put down to have this block: a seed for a field, the item for a door, the block itself. 0: nobody can put it down
static func put_by(block: int) -> int:
	if _placed_by.is_empty():
		for id: int in Data.items:
			var i: Dictionary = Data.items[id]
			if i.has("places") and not i.has("empties"): _placed_by[int(i.places)] = id
	if _placed_by.has(block): return _placed_by[block]
	return 0 if block <= 0 or Data.blocks[block].get("hidden", false) else block

static func _bucket(full_of: int) -> int:
	return int(Data.item_ids["WATER_BUCKET" if full_of == Blocks.WATER else "LAVA_BUCKET"])

## tools of theirs of a kind, at least this good
func tools(kind: String, tier := 0) -> Array:
	var out := []
	for id: int in Data.items:
		var t: Dictionary = Data.items[id].get("tool", {})
		if String(t.get("type", "")) == kind and int(t.get("tier", 0)) >= tier: out.append(id)
	return out

## they turned one block into another. "" and it's counted, or why it can't have been
func change(old: int, om: int, to: int, tm: int) -> String:
	if old == to:
		return "makes it grow" if tm > om and (old == Blocks.WHEAT or Chunk.grows(old)) else ""
	if BlockEntities.is_furnace(old) and BlockEntities.is_furnace(to): return ""
	if Blocks.is_liquid(old) and to == Blocks.AIR:
		var bucket := int(Data.item_ids.BUCKET)
		if om != 0 or not pay(one(bucket)): return "takes up %s without a bucket" % Data.name_of(old)
		gain(one(_bucket(old)))
		return ""
	if to == Blocks.AIR:
		broke(old, om)
		return ""
	if to == Blocks.FARMLAND and old in [Blocks.GRASS, Blocks.DIRT, Blocks.BURNT_GROUND]:
		return "" if has_any(tools("hoe")) else "tills without a hoe"
	if old != Blocks.AIR and not Blocks.is_liquid(old) and Blocks.replaceable[old] == 0:
		var half := int(Data.blocks[old].get("slabOf", 0))
		if half != to: return "turns %s into %s" % [Data.name_of(old), Data.name_of(to)]
		return "" if pay(one(old)) else "puts down %s and has none" % Data.name_of(old)
	if Blocks.is_liquid(to):
		if tm != 0 or not pay(one(_bucket(to))): return "pours out %s and has none" % Data.name_of(to)
		gain(one(int(Data.item_ids.BUCKET)))
		return ""
	if Blocks.shape[to] == Blocks.S_DOOR and tm & Blocks.DOOR_TOP: return ""        # (one door, two blocks: the lower one counts)
	var by := put_by(to)
	if by == 0 or not pay(one(by)): return "puts down %s and has none" % Data.name_of(to)
	return ""

## a block came out: what may have come of it
func broke(id: int, meta: int) -> void:
	if Blocks.shape[id] == Blocks.S_DOOR and meta & Blocks.DOOR_TOP: return
	var b: Dictionary = Data.blocks[id]
	var tier := int(b.get("tier", 0))
	if tier > 0:
		if not has_any(tools(String(b.get("tool", "")), tier)): return
		if Blocks.hardness[id] > 0.0: worn[String(b.tool)] = int(worn.get(String(b.tool), 0)) + 1
	var shears := (Items.is_leaves(id) or id == Blocks.TALL_GRASS) and has_any(tools("shears"))
	_add(sum, most_of(id, meta, shears))
	if id in [Blocks.GRASS, Blocks.DIRT] and has_any([Angling.line_id(), Angling.rod_id()]): _add(sum, {int(Data.item_ids.WORM): 1})
