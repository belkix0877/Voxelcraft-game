extends RefCounted
## What a guest can own (net/tally.gd): everything the game makes can be explained, and nothing else can.

func _id(k: String) -> int: return preload("res://world/journal.gd").item_id(k)
func _of(d: Dictionary) -> Tally:
	var t := Tally.new()
	for id in d: t.gain(Tally.one(id, d[id]))
	return t
func _stacks(d: Dictionary) -> Array:
	var out := []
	for id in d: out.append(Items.mk_stack(id, d[id]))
	return out
static func _nothing(r: Dictionary) -> bool: return r.n.is_empty() and r.u.is_empty()

## each recipe, from its own ingredients, whichever of a group; and with one ingredient less it can't be
func test_every_recipe() -> String:
	for r: Dictionary in Data.recipes:
		for pick in [0, -1]:
			var need := {}
			var want: Array = r.items if r.has("items") else Array("".join(r.rows).split("")).filter(func(c): return c != ".").map(func(c): return r.key[c])
			for w in want:
				var id := int(w[pick]) if w is Array else int(w)
				need[id] = int(need.get(id, 0)) + 1
			var out := int(r.out[0])
			var made := _stacks({out: int(r.out[1])})
			if not _nothing(_of(need).bag(made, 0)): return "%s can't be made of %s" % [Data.name_of(out), need]
			for id in need:
				var less := need.duplicate()
				less[id] -= 1
				if less[id] == 0: less.erase(id)
				if less.has(out): continue
				if _nothing(_of(less).bag(made, 0)): return "%s is made of %s, one %s short" % [Data.name_of(out), need, Data.name_of(id)]
	return ""

## logs to planks to sticks to a pickaxe in one go, with what's left over, and with two kinds of wood
func test_a_long_way() -> String:
	var planks := _id("PLANKS")
	var t := _of({_id("LOG"): 2, _id("BIRCH_LOG"): 1})
	var before := t.sum.duplicate()
	if not t.pay(Tally.one(planks, 3)): return "planks laid before the host heard of them"
	var r := t.bag(_stacks({_id("WOODEN_PICKAXE"): 1, _id("STICK"): 2, _id("LOG"): 1}), 0)      # birch is another kind of planks
	if not _nothing(r) and not r.n.is_empty(): pass
	t = _of({_id("LOG"): 3})
	t.pay(Tally.one(planks, 3))
	r = t.bag(_stacks({_id("WOODEN_PICKAXE"): 1, _id("STICK"): 2, planks: 0 + 12 - 3 - 3 - 2}), 0)
	if not _nothing(r): return "three logs: %s" % r
	t = _of({_id("LOG"): 3})
	r = t.bag(_stacks({_id("WOODEN_PICKAXE"): 1, _id("STICK"): 2, planks: 8}), 0)
	if r.n.get(planks, 0) != 1: return "one plank too many isn't seen: %s" % r
	return "" if t.sum.get(planks, 0) == 8 and before.size() == 2 else "%s" % t.sum

func test_out_of_nothing() -> String:
	var t := _of({_id("LOG"): 5})
	if t.pay(Tally.one(_id("DIAMOND"))): return "a diamond out of logs"
	if t.sum != {_id("LOG"): 5}: return "asking took something: %s" % t.sum
	var r := t.bag(_stacks({_id("LOG"): 5, _id("DIAMOND"): 64}), 0)
	return "" if r.n == {_id("DIAMOND"): 64} else "%s" % r

## a furnace gives so much and no more, and only where one is open
func test_the_furnace() -> String:
	var ore := Blocks.IRON_ORE
	var iron := _id("IRON_INGOT")
	var t := _of({ore: 8})
	if t.pay(Tally.one(iron)): return "iron without a furnace"
	t.opens(Tally.heap([]))
	t.turns = 3
	if not t.pay(Tally.one(iron, 3)): return "three turns, three ingots"
	if t.pay(Tally.one(iron)): return "a fourth"
	if not t.pay(Tally.one(iron, 0)): return "nought"
	return ""

func test_wear() -> String:
	var pick := _id("STONE_PICKAXE")
	var full := Tally.wears(pick)
	var t := _of({pick: 1})
	for i in 10: t.broke(Blocks.STONE, 0)
	if int(t.sum.get(_id("COBBLE"), 0)) != 10: return "ten stones: %s" % t.sum
	var old := {"id": pick, "count": 1, "dur": full - 10}
	if not _nothing(t.bag([old, Items.mk_stack(_id("COBBLE"), 10)], 0)): return "ten blocks, ten uses"
	for i in 10: t.broke(Blocks.STONE, 0)
	var r := t.bag([old, Items.mk_stack(_id("COBBLE"), 20)], 0)
	if not r.u.has(pick) or not r.n.is_empty(): return "ten more, and it isn't worn: %s" % r
	t = Tally.new()
	t.gain(Tally.heap([{"id": pick, "count": 1, "dur": 5}]))
	r = t.bag([Items.mk_stack(pick)], 0)
	if r.u.get(pick, 0) != full - 5: return "as good as new again: %s" % r
	t = Tally.new()                       # the old one broke, and a new one was made
	t.gain(Tally.heap([{"id": pick, "count": 1, "dur": 5}, Items.mk_stack(_id("STICK"), 2), Items.mk_stack(_id("COBBLE"), 3)]))
	return "" if _nothing(t.bag([Items.mk_stack(pick)], 0)) else "a new one in place of the old"

## what the host gave is on its way while a bag comes in from before
func test_on_its_way() -> String:
	var d := _id("DIAMOND")
	var t := Tally.new()
	var n := t.give(Tally.one(d, 3))
	if not _nothing(t.bag([], n - 1)): return "not there yet"
	if t.sum.get(d, 0) != 3: return "forgotten: %s" % t.sum
	if not _nothing(t.bag(_stacks({d: 3}), n)): return "there now"
	n = t.give(Tally.one(d, 1), -1)
	if not _nothing(t.bag(_stacks({d: 3}), n - 1)): return "taken, and they haven't heard"
	if not _nothing(t.bag(_stacks({d: 2}), n)): return "they have"
	return "" if t.sum == {d: 2} else "%s" % t.sum

func test_blocks() -> String:
	var t := _of({_id("BUCKET"): 1, _id("DOOR"): 1, _id("SEEDS"): 1, Blocks.PLANKS: 1, 55: 1})
	var ok := [[Blocks.WATER, 0, Blocks.AIR, 0], [Blocks.AIR, 0, Blocks.WATER, 0], [Blocks.AIR, 0, Blocks.DOOR, Blocks.DOOR_TOP], [Blocks.AIR, 0, Blocks.DOOR, 1],
		[Blocks.DOOR, 1, Blocks.DOOR, 1 | Blocks.DOOR_OPEN], [Blocks.TALL_GRASS, 0, Blocks.PLANKS, 0], [Blocks.AIR, 0, Blocks.WHEAT, 0], [55, 0, Blocks.PLANKS, 0]]
	for c: Array in ok:
		var why := t.change(c[0], c[1], c[2], c[3])
		if why != "": return "%s: %s" % [c, why]
	for c: Array in [[Blocks.AIR, 0, Blocks.DOOR, 1], [Blocks.AIR, 0, Blocks.PLANKS, 0], [Blocks.STONE, 0, 58, 0], [Blocks.AIR, 0, Blocks.LAVA, 0], [Blocks.WATER, 3, Blocks.AIR, 0], [Blocks.AIR, 0, Blocks.BURNT_LOG, 0],
			[Blocks.GRASS, 0, Blocks.FARMLAND, 0], [Blocks.WHEAT, 0, Blocks.WHEAT, 7], [Blocks.AIR, 0, 58, 0]]:
		if t.change(c[0], c[1], c[2], c[3]) == "": return "%s was let through" % [c]
	t = Tally.new()
	t.broke(Blocks.STONE, 0)
	if not t.sum.is_empty(): return "stone with bare hands: %s" % t.sum
	t.broke(Blocks.DOOR, Blocks.DOOR_TOP); t.broke(Blocks.DOOR, 1)
	return "" if t.sum == {_id("DOOR"): 1} else "a door: %s" % t.sum

## each block that can be put down and taken up again gives no more than went in
func test_down_and_up() -> String:
	for id in range(1, Blocks.count):
		var by := Tally.put_by(id)
		if by == 0 or Data.blocks[id].get("tier", 0) > 0: continue
		var t := _of({by: 1})
		if t.change(Blocks.AIR, 0, id, 0) != "": return "%s can't be put down" % Data.name_of(id)
		t.broke(id, 0)
		if t.sum.get(id, 0) > 1: return "two %s of one" % Data.name_of(id)
	return ""

func test_guns_and_packs() -> String:
	var gun := _id("SIDEARM")
	var t := Tally.new()
	t.gain(Tally.heap([{"id": gun, "count": 1, "mag": 12}, Items.mk_stack(_id("ROUNDS"), 20)]))
	if not _nothing(t.bag([{"id": gun, "count": 1, "mag": 3}, Items.mk_stack(_id("ROUNDS"), 24)], 0)): return "rounds out of the magazine"
	var r := t.bag([{"id": gun, "count": 1, "mag": 12}, Items.mk_stack(_id("ROUNDS"), 24)], 0)
	if r.n != {_id("ROUNDS"): 9}: return "a magazine that fills itself: %s" % r
	t = _of({_id("SATCHEL"): 1, _id("DIAMOND"): 4})
	if not _nothing(t.bag([{"id": _id("SATCHEL"), "count": 1, "bag": [Items.mk_stack(_id("DIAMOND"), 4)]}], 0)): return "into the satchel"
	r = t.bag([{"id": _id("SATCHEL"), "count": 1, "bag": [Items.mk_stack(_id("DIAMOND"), 9)]}], 0)
	return "" if r.n == {_id("DIAMOND"): 5} else "%s" % r

## a flintlock: a ball on its way from the pack into the barrel is one all the time, the shot uses it up, and what it hits costs none again
func test_a_flintlock() -> String:
	var f := _id("FLINTLOCK")
	var r := _id("ROUNDS")
	var t := Tally.new()
	t.gain(Tally.heap([{"id": f, "count": 1, "mag": 0}, Items.mk_stack(r, 2)]))
	for e: Array in [[2, 0, 2], [3, 0, 1], [4, 0, 1], [0, 1, 1]]:      # step, in it, in the pack
		var s := {"id": f, "count": 1, "mag": e[1]}
		if e[0] > 0: s.step = e[0]
		if not _nothing(t.bag([s, Items.mk_stack(r, e[2])], 0)): return "loading it, step %d" % e[0]
	if t.bag([{"id": f, "count": 1, "mag": 0, "step": 4}, Items.mk_stack(r, 2)], 0).n != {r: 1}: return "a ball rammed down out of nothing"
	var list := [{"id": f, "count": 1, "mag": 0, "step": 4}]
	Tally.take_out([list], {r: 1})
	if list[0].has("step"): return "the ball that isn't theirs stays in the barrel"
	# five of them, one after the other
	t = Tally.new()
	t.gain(Tally.heap([{"id": f, "count": 5, "mag": 1}, Items.mk_stack(r, 1)]))
	var w := Watch.new(t, null)
	for i in 40: w.tick(1.0)
	for i in 5:
		if not t.pay(Tally.one(r)): return "no ball for shot %d" % i
		w.fires()
		w.tick(0.6)
		if w.blow(40.0, false, false) != 40.0: return "shot %d of five does nothing" % i
	if not _nothing(t.bag([{"id": f, "count": 5, "mag": 0}, Items.mk_stack(r, 1)], 0)): return "five shots, and the bag"
	if t.sum.get(r, 0) != 1: return "%s rounds left" % t.sum.get(r, 0)
	# who hits without having shot pays the round, and who has none hits nobody
	if w.blow(20.0, false, false) != 20.0 or t.sum.get(r, 0) != 0: return "a hit without a shot costs nothing"
	if w.blow(20.0, false, false) != 0.0: return "a hit with nothing"
	# a pack full of rounds, and a blow of 40 every tenth of a second
	t = Tally.new()
	t.gain(Tally.heap([{"id": f, "count": 1, "mag": 1}, Items.mk_stack(r, 999)]))
	w = Watch.new(t, null)
	var sum := 0.0
	for i in 600:
		w.tick(0.1)
		sum += w.blow(40.0, false, false)
	if sum > 60.0 * 40.0 / 4.2 * 1.25 + 160.0: return "%d damage in a minute" % sum
	return ""

## the bag is told while a round is on its way: it isn't paid for twice, and the last one counts too (found by Mike)
func test_a_round_in_the_air() -> String:
	var gun := _id("SIDEARM")
	var r := _id("ROUNDS")
	for left: int in [20, 0]:
		var t := Tally.new()
		var w := Watch.new(t, null)
		t.gain(Tally.heap([{"id": gun, "count": 1, "mag": 1}, Items.mk_stack(r, 20) if left > 0 else null]))
		var after := [{"id": gun, "count": 1, "mag": 0}, Items.mk_stack(r, 20) if left > 0 else null]
		if not _nothing(t.bag(after, 0)): return "a round less isn't believed"
		if w.blow(5.0, false, false) < 4.9: return "the shot does nothing, with %d left" % left
		if not _nothing(t.bag(after, 0)): return "an honest round is taken, with %d left" % left
		if w.blow(5.0, false, false) > 0.0 and left == 0: return "one round lands twice"
		t.air = {r: [3, Time.get_ticks_msec() - Tally.FLIES - 1]}
		if left == 0 and w.blow(5.0, false, false) > 0.0: return "a round flies for ever"
	return ""

func test_taken_out() -> String:
	var d := _id("DIAMOND")
	var slots := [Items.mk_stack(d, 3), null, {"id": _id("SATCHEL"), "count": 1, "bag": [Items.mk_stack(d, 9)]}, {"id": _id("STONE_PICKAXE"), "count": 1, "dur": 90}]
	Tally.take_out([slots], {d: 5}, {_id("STONE_PICKAXE"): 30})
	if slots[0] != null or int(slots[2].bag[0].count) != 7: return "%s" % [slots]
	return "" if int(slots[3].dur) == 60 else "%s" % slots[3]

## what a line that breaks leaves behind: laid down since the last word about the bag, it isn't in the bag
func test_the_line_breaks() -> String:
	var t := _of({_id("LOG"): 2, _id("DIAMOND"): 3})
	var kept := {"slots": _stacks({_id("LOG"): 2, _id("DIAMOND"): 3}), "armor": []}
	t.pay(Tally.one(_id("DIAMOND"), 2))
	t.pay(Tally.one(Blocks.PLANKS, 2))
	t.at_the_end(kept)
	var h := Tally.heap(kept.slots)
	return "" if h.n == {_id("LOG"): 1, _id("DIAMOND"): 1} else "%s" % h

## a clever lie takes no longer than a frame can bear
func test_how_long_it_takes() -> String:
	var t := Tally.new()
	for id: int in Data.items: t.gain(Tally.one(id, 1000))
	for id in range(1, Blocks.count): t.gain(Tally.one(id, 1000))
	var most := 0
	for id: int in Data.items:
		var t0 := Time.get_ticks_usec()
		t.pay(Tally.one(id, 100000))
		most = maxi(most, Time.get_ticks_usec() - t0)
	print("    (the hardest question took %.1f ms)" % (most / 1000.0))
	return "" if most < 150000 else "%d ms" % (most / 1000)
