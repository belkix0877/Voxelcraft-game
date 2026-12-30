extends RefCounted
## The long test run's counting (debug/census.gd): it finds a list that grows, wherever a script keeps it, and says nothing of
## one that went up once and stayed, or goes up and down.

class Hoard extends Node:
	var things := []
	var gone: Object = null
	var deeper := Inner.new()
class Inner extends RefCounted:
	var more := {}

func test_it_counts() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var h := Hoard.new()
	h.things.resize(700)
	h.deeper.more = {1: 1, 2: 2}
	h.gone = Node.new()
	h.gone.free()            # (something let go that a script still points at)
	tree.root.add_child(h)
	var c := Census.take(tree)
	h.free()
	for what in ["objects", "nodes", "memory (KB)"]:
		if int(c.get(what, 0)) <= 0: return "no %s" % what
	var things := 0
	var more := 0
	for k: String in c:
		if k.ends_with(".things"): things = maxi(things, c[k])
		if k.ends_with(".more"): more = maxi(more, c[k])
	if things < 700 or more < 2: return "%d things, %d deeper" % [things, more]
	return ""

func test_what_creeps() -> String:
	var all := []
	for i in 12:
		all.append({"up": 100 + i * 20, "once": 10 if i < 2 else 300, "level": 500 + i % 2, "wave": 200 + 80 * (i % 3), "memory (KB)": 200000 + i * 100, "world (KB)": 100000 + i * 4000})
	var found := Census.creeps(all).map(func(m: Dictionary) -> String: return m.what)
	found.sort()
	if found != ["up", "world (KB)"]: return "creeping: %s" % [found]
	if not Census.creeps(all.slice(0, 3)).is_empty(): return "three are too few to say"
	return ""

## the hour of Dec 27: 13 objects stayed behind at every opening of a world, too few of 7000 for a share of them to show it
func test_a_drip() -> String:
	var menu := [6839, 6870, 6905, 6929, 6944, 6962, 6975, 6988, 7001, 7014, 7046, 7060, 7074, 7072, 7085, 7098, 7111, 7124, 7137, 7150, 7163, 7176, 7189, 7202, 7215, 7227, 7241]
	var there := [7635, 7649, 7690, 7686, 7699, 7721, 7743, 7755, 7788, 7766, 7778, 7782, 7794, 7804, 7840, 7824, 7834, 7836, 7842, 7846, 7885, 7884, 7898, 7897, 7911, 7910, 7949]
	var as_counts := func(row: Array) -> Array: return row.map(func(n: int) -> Dictionary: return {"objects": n, "Care.land": n})
	var found := Census.creeps(as_counts.call(menu)).map(func(m: Dictionary) -> String: return m.what)
	if found != ["objects"]: return "in the menu: %s" % [found]
	if not Census.creeps(as_counts.call(there)).is_empty(): return "in the world it goes up and down"
	return ""

## the 26 minutes of Dec 29: the bag's screen keeps the last bag it showed until the world is opened again, so 36 slots were 72 after
## every second round, and the later half happened to have more of those
func test_two_kinds_of_round() -> String:
	var all := []
	for i in 22: all.append({"slots": 72 if i % 2 == 1 else 36, "leak": 100 + i * 10 + 50 * (i % 2), "objects": 7000 + 400 * (i % 2), "late": 40 if i < 13 else 200})
	var names := func(found: Array) -> Array:
		var out := found.map(func(m: Dictionary) -> String: return m.what)
		out.sort()
		return out
	if not "slots" in names.call(Census.creeps(all)): return "this no longer shows what went wrong"
	var found: Array = names.call(Census.creeps(all, 2))
	if found != ["late", "leak"]: return "creeping: %s" % [found]
	if names.call(Census.creeps(all.slice(0, 12), 2)) != names.call(Census.creeps(all.slice(0, 12))): return "with too few of each kind it keeps quiet"
	return ""
