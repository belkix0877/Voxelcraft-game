extends RefCounted
## Barrow rumours (M4): villagers name the nearest Barrow's direction, distance and biome, the same every time
## from the seed alone; the journal keeps each Barrow's rumour once and saves it.

const JournalScript := preload("res://world/journal.gd")

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

var _lands: Array[WorldGen] = []      # a land's structures live only as long as the land does

func _barrows(seed_value: int) -> Barrows:
	var g := WorldGen.new(seed_value)
	g.gen_version = 2
	_lands.append(g)
	return g.structures.barrows

func _first(bs: Barrows) -> Dictionary:
	for rz in range(-4, 5):
		for rx in range(-4, 5):
			var b := bs.barrow_at(rx, rz)
			if not b.is_empty():
				return b
	return {}

func test_words() -> String:
	var cases := [[0.0, -10.0, "north"], [10.0, 0.0, "east"], [0.0, 10.0, "south"], [-10.0, 0.0, "west"],
		[-10.0, -10.0, "north-west"], [10.0, 10.0, "south-east"], [3.0, -10.0, "north"]]
	for c: Array in cases:
		var w := Barrows.direction_word(c[0], c[1])
		if w != c[2]: return "(%s, %s) gave %s, not %s" % [c[0], c[1], w, c[2]]
	if Barrows.distance_word(50) != "not far" or Barrows.distance_word(200) != "a fair walk" or Barrows.distance_word(390) != "a long walk":
		return "distance words are off"
	if Barrows.landmark(WorldGen.BIOME_BIRCH) == "" or Barrows.landmark(WorldGen.BIOME_OCEAN) != "":
		return "landmarks are off"
	return ""

func test_points_at_the_barrow() -> String:
	var bs := _barrows(4242)
	var b := _first(bs)
	if b.is_empty(): return "no Barrow near the origin of seed 4242"
	# 50 blocks north of it: Barrows sit at least 88 apart on an axis, so this one is the nearest
	var r := bs.rumour(float(b.x), float(b.z) - 50.0)
	if r.is_empty(): return "no rumour 50 blocks from a Barrow"
	if int(r.rx) != int(b.rx) or int(r.rz) != int(b.rz): return "the rumour names another Barrow"
	var t := String(r.text)
	if t.find("to the south") < 0 or t.find("not far") < 0: return "wrong way or distance: %s" % t
	# the map's search circle holds the Barrow but isn't centred on it
	var off := Vector2(float(r.hx) - float(b.x), float(r.hz) - float(b.z)).length()
	if off < 10.0 or off > float(r.hr) - 15.0: return "search circle centre %.0f blocks off (radius %d)" % [off, int(r.hr)]
	# deterministic: a fresh world of the same seed says the same
	var again := _barrows(4242).rumour(float(b.x), float(b.z) - 50.0)
	if JSON.stringify(again) != JSON.stringify(r): return "a second world of the seed said something else"
	return ""

func test_nearest_and_range() -> String:
	var bs := _barrows(77)
	for i in 6:
		var x := -300.0 + i * 117.0
		var z := 250.0 - i * 91.0
		var n := bs.nearest(x, z)
		if n.is_empty():
			continue
		var d := Vector2(float(n.x) - x, float(n.z) - z).length()
		if d > Barrows.RUMOUR_RANGE: return "nearest() went past its range"
		# nothing closer in the regions around
		for rz in range(floori((z - d) / Barrows.REGION), floori((z + d) / Barrows.REGION) + 1):
			for rx in range(floori((x - d) / Barrows.REGION), floori((x + d) / Barrows.REGION) + 1):
				var o := bs.barrow_at(rx, rz)
				if not o.is_empty() and Vector2(float(o.x) - x, float(o.z) - z).length() < d - 0.01:
					return "a closer Barrow was skipped"
	if not bs.nearest(0.0, 0.0, 0.0).is_empty(): return "a zero range still found a Barrow"
	return ""

func test_journal_keeps_each_once() -> String:
	var j = JournalScript.new()
	var r := {"text": "They say an old barrow lies to the east, not far from here.", "x": 120, "z": -40, "rx": 0, "rz": -1}
	var first: bool = j.note_rumour(r)
	var second: bool = j.note_rumour(r)
	var blank: bool = j.note_rumour({"text": "", "rx": 5, "rz": 5})
	var d: Dictionary = JSON.parse_string(JSON.stringify(j.to_dict()))
	j.free()
	if not first or second: return "the same Barrow was noted twice, or not at all"
	if blank: return "an empty rumour was kept"
	var k = JournalScript.new()
	k.from_dict(d)
	var kept: Dictionary = k.rumours.duplicate(true)
	k.from_dict({"version": 1})
	var old_ok: bool = k.rumours.is_empty()
	k.free()
	if not kept.has("0:-1") or int(kept["0:-1"].x) != 120: return "the rumour didn't survive save and load: %s" % kept
	if int(kept["0:-1"].hx) != 120 or int(kept["0:-1"].hr) != 50: return "an old rumour without a circle should get one at the Barrow"
	if not old_ok: return "an old journal file didn't load clean"
	return ""

func test_villager_wiring() -> String:
	var src := FileAccess.get_file_as_string("res://entities/villager.gd")
	if src.find("\"barrow_rumour\"") < 0 or src.find("data.rumour") < 0: return "talk() doesn't pass the rumour on"
	if src.find("gen_version < 2") < 0: return "old worlds (gen 1) could hear of Barrows they don't have"
	var events: Array = load("res://world/journal.gd").EVENTS
	if not events.has("barrow_rumour"): return "the journal doesn't listen for rumours"
	return ""

## the trade screen shows what the villager has heard, quoted above the deals; no rumour, no line
func test_trade_panel_shows_rumour() -> String:
	var TP: Script = load("res://ui/trade_panel.gd")
	var inv := Inventory.new()
	var with: Control = TP.new(inv, {"trades": [], "rumour": "They say an old barrow lies to the north, not far from here."})
	var without: Control = TP.new(inv, {"trades": []})
	var line: Label = with.get_node_or_null("Rumour")
	var ok := line != null and line.text.contains("old barrow lies to the north") and with.get_child(0) == line
	var none := without.get_node_or_null("Rumour") == null
	with.free()
	without.free()
	if not ok: return "the rumour isn't the trade screen's first line"
	if not none: return "a villager with nothing to say still shows a rumour line"
	return ""

## the map: each rumour is a search circle in the Overworld (none elsewhere), and the pointer finds it
func test_map_search_circle() -> String:
	var gd := GDScript.new()
	gd.source_code = "extends Node\nvar dims\nvar journal\nvar player = null\nvar survival = null\nvar world = null\n"
	gd.reload()
	var m: Node = Node.new()
	m.set_script(gd)
	var j = JournalScript.new()
	j.note_rumour({"text": "They say an old barrow lies to the west.", "x": -300, "z": 40, "hx": -280, "hz": 30, "hr": 50, "rx": -1, "rz": 0})
	m.journal = j
	m.dims = {"dim": Dims.OVER}
	var nav := Navigation.new()
	nav.main = m
	var rings: Array[Dictionary] = nav.rumour_rings()
	var ms: Control = load("res://ui/map_screen.gd").new()
	ms.nav = nav
	ms.canvas.size = Vector2(800, 600)
	ms.center = Vector2(-280, 30)
	ms.scale_px = 2.0
	var inside: Dictionary = ms.ring_at(ms.to_canvas(Vector2(-250, 50)))
	var outside: Dictionary = ms.ring_at(ms.to_canvas(Vector2(-200, 30)))
	m.dims = {"dim": Dims.EMBER}
	var elsewhere: Array[Dictionary] = nav.rumour_rings()
	ms.free(); nav.free(); j.free(); m.free()
	if rings.size() != 1: return "%d circles for one rumour" % rings.size()
	if Vector2(rings[0].centre) != Vector2(-280, 30) or float(rings[0].r) != 50.0: return "the circle is at %s r %s" % [rings[0].centre, rings[0].r]
	if inside.is_empty() or not String(inside.text).contains("west"): return "the pointer inside the circle didn't find it"
	if not outside.is_empty(): return "the pointer 80 blocks off still found the circle"
	if not elsewhere.is_empty(): return "rumour circles show outside the Overworld"
	var src := FileAccess.get_file_as_string("res://ui/map_screen.gd")
	if src.find("_rumour_ring(") < 0: return "the map doesn't draw the circles"
	return ""
