class_name Census
extends RefCounted
## What the game holds at one moment: its memory, its nodes by kind, and how long every list and dictionary is that a script
## keeps (static ones too). Two of them, taken at the same place an hour apart, say by name what creeps up. For the test run
## (debug/test_run.gd, --test-run=long); it takes half a second or so, and changes nothing.

const DEEP := 4                  # so many objects down from a node
const FROM := 24                 # a list shorter than this isn't worth a word
const ENOUGH := 8                # so many in a row before a drip can be told from chance
const TOTALS := ["objects", "resources", "nodes", "nodes in no tree", "video memory (KB)"]      # (lists may well grow a little each time: places you've seen)

## {what: how many}
static func take(tree: SceneTree) -> Dictionary:
	var c := {}
	c["memory (KB)"] = OS.get_static_memory_usage() / 1024
	var rss := _resident()
	if rss > 0: c["memory of the whole program (KB)"] = rss
	c["video memory (KB)"] = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024
	c["objects"] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	c["resources"] = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	c["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	c["nodes in no tree"] = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var seen := {}
	var todo: Array[Node] = [tree.root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n is TestRun: continue
		var kind := "node " + _kind(n)
		c[kind] = int(c.get(kind, 0)) + 1
		todo.append_array(n.get_children())
		_lists(n, _kind(n), DEEP, seen, c)
	for s: Dictionary in ProjectSettings.get_global_class_list(): _static_lists(String(s.path), String(s["class"]), c)
	for event: String in Events._listeners: c["listens to " + event] = Events._listeners[event].size()
	return c

static func _resident() -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)      # (Linux only; elsewhere the engine's own count has to do)
	if f == null: return 0
	while not f.eof_reached():
		var l := f.get_line()
		if l.begins_with("VmRSS:"): return int(l)
	return 0

static func _kind(o: Object) -> String:
	var s: Script = o.get_script()
	if s == null: return o.get_class()
	return String(s.get_global_name()) if s.get_global_name() != &"" else s.resource_path.get_file()

static func _lists(o: Object, called: String, deep: int, seen: Dictionary, c: Dictionary) -> void:
	if o.get_script() == null or seen.has(o.get_instance_id()): return
	seen[o.get_instance_id()] = true
	for v: Dictionary in o.get_property_list():
		if not (int(v.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
		var held = o.get(v.name)
		_count(held, "%s.%s" % [called, v.name], c)
		if deep > 0 and typeof(held) == TYPE_OBJECT and is_instance_valid(held) and not held is Node: _lists(held, _kind(held), deep - 1, seen, c)

## (of several with one name, all of them together)
static func _count(held, called: String, c: Dictionary) -> void:
	var t := typeof(held)
	if t == TYPE_DICTIONARY or t >= TYPE_ARRAY:
		if held.size() > 0: c[called] = int(c.get(called, 0)) + held.size()

static var _statics := {}        # a script's path -> the names of its static variables
static func _static_lists(path: String, called: String, c: Dictionary) -> void:
	var s := load(path) as GDScript
	if s == null: return
	if not _statics.has(path):
		var names: PackedStringArray = []
		var r := RegEx.create_from_string("(?m)^static var (\\w+)")
		for m in r.search_all(s.source_code): names.append(m.get_string(1))
		_statics[path] = names
	for n: String in _statics[path]: _count(s.get(n), "%s.%s (static)" % [called, n], c)

## what is steadily more in the later ones: [{what, from, to}], the most grown first. The first few are left to the warming up;
## then the middle of the earlier half is held against the middle of the later one, and the last one may not have come down.
## A total that goes up nearly every time is told however little it is: a few things left behind at each opening.
## every: 2 when each second one was taken after something else than the one before (a world opened again, one played on). What only
## goes up and down between the two isn't told: it has to creep in one kind held by itself, once there are enough of each to say
static func creeps(all: Array, every := 1) -> Array:
	var warm := maxi(1, all.size() / 5)
	var some := all.slice(warm)
	if some.size() < 4: return []
	var names := {}
	for c: Dictionary in some: names.merge(c)
	var found := []
	for n: String in names:
		var row: Array = some.map(func(c: Dictionary) -> int: return int(c.get(n, 0)))
		if not _more(n, row): continue
		if every > 1 and row.size() >= ENOUGH * every and not range(every).any(func(k: int) -> bool: return _more(n, row.slice(k, row.size(), every))): continue
		found.append({"what": n, "from": _middle(row.slice(0, row.size() / 2)), "to": _middle(row.slice(row.size() / 2))})
	found.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p.to) / maxf(p.from, 1.0) > float(q.to) / maxf(q.from, 1.0))
	return found

static func _more(n: String, row: Array) -> bool:
	if n in TOTALS and _drips(row): return true
	var a := _middle(row.slice(0, row.size() / 2))
	var b := _middle(row.slice(row.size() / 2))
	var least := FROM if not n.contains("KB") else 4096
	return b - a >= maxf(least, a * 0.05) and int(row[-1]) >= b * 0.9

static func _drips(row: Array) -> bool:
	if row.size() < ENOUGH: return false
	var up := 0
	for i in range(1, row.size()): up += int(row[i] > row[i - 1])
	return up >= (row.size() - 1) * 0.9

static func _middle(row: Array) -> int:
	var r := row.duplicate()
	r.sort()
	return int(r[r.size() / 2])
