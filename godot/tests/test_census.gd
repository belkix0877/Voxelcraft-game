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
