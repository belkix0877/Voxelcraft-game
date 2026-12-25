extends SceneTree
# How you treat the land and where that leaves it: Care itself, fed with what different players do in a day.
# each: [logs on days 1-3 for the house, logs a day after, saplings a day, wheat a day, flowers a day, torches outside (first day), animals a day, monsters a day, trades a day at home]
const WHO := {
	"ordinary, never replants": [100, 8, 0, 6, 0, 12, 1.5, 4, 0],
	"ordinary, replants half": [100, 8, 2.5, 6, 0.5, 12, 1.5, 4, 0],
	"same, all trees elsewhere": [0, 0, 0, 6, 0, 12, 1.5, 4, 0],
	"peaceful builder, no fights": [150, 15, 0, 0, 0, 12, 1, 0, 0],
	"lives by a village": [100, 8, 0, 6, 0, 12, 1, 4, 3],
	"woodcutter, 60 a day": [100, 60, 0, 0, 0, 5, 1, 4, 0],
	"hunter, 8 a day": [60, 5, 0, 0, 0, 5, 8, 4, 0],
	"gardener": [40, 5, 4, 12, 4, 12, 0.5, 4, 0],
	"fighter, 25 a night": [60, 5, 0, 0, 0, 5, 1, 25, 0],
	"big house, 400 logs": [400, 8, 0, 6, 0, 20, 1.5, 4, 0],
}
func _initialize() -> void:
	await process_frame
	var w = load("res://world/world.gd").new(4242, 3); root.add_child(w); var C = load("res://world/care.gd"); var W: Dictionary = C.WORTH
	print("%-30s %s" % ["care / mood after dawn", "    ".join([2, 3, 5, 7, 10, 15, 20, 30].map(func(d): return "day %2d" % d))])
	for who: String in WHO:
		var a: Array = WHO[who]; var c = C.new(w); c.stop(); var row := []; var owed := {}
		for d in range(1, 31):
			var n := func(k: String, x: float) -> int:
				owed[k] = float(owed.get(k, 0.0)) + x; var i := int(owed[k]); owed[k] -= i; return i
			for i in n.call("log", a[0] / 3.0 if d <= 3 else a[1]): c.add(8, 8, W.log)
			for i in n.call("sap", a[2]): c.add(8, 8, W.sapling)
			for i in n.call("crop", a[3]): c.add(8, 8, W.crop)
			for i in n.call("fl", a[4]): c.add(8, 8, W.flower)
			if d == 1: for i in a[5]: c.add(8, 8, W.light)
			for i in n.call("an", a[6]): c.add(8, 8, W.animal)
			for i in n.call("mo", a[7]): c._on_killed({"type": "zombie", "pos": Vector3(8, 60, 8), "by_player": true})
			for i in n.call("tr", a[8]): c.add(8, 8, W.trade)
			c.dawn(d + 1)
			if d + 1 in [2, 3, 5, 7, 10, 15, 20, 30]: var s: Array = c.land.get(Vector2i(0, 0), [0, 0, 0]); row.append("%4d/%-4d" % [roundi(s[0]), roundi(s[1])])
		print("%-30s %s" % [who, " ".join(row)])
	quit()
