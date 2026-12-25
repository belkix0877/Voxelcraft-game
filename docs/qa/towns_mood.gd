extends SceneTree
func _initialize() -> void:
	await process_frame
	root.get_node("Game").world_info = {"gen": 2}
	var C = load("res://world/care.gd"); var W = load("res://world/world.gd"); var bases := {}; var best := []; var n := 0
	for seed in [4242, 777, 99, 31]:
		var w = W.new(seed); root.add_child(w); var c = C.new(w); c.stop()
		for v in w.gen.structures.villages_near(-2500, -2500, 2500, 2500, false):
			n += 1; var b: int = w.gen.structures.residents(v).size(); bases[b] = bases.get(b, 0) + 1
			var top := 0.0
			for dx in [-1, 0, 1]: for dz in [-1, 0, 1]:
				c.shown.clear(); c.shown[C.region(v.x, v.z) + Vector2i(dx, dz)] = 100.0; top = maxf(top, c.at(v.x, v.z))
			best.append(top)
		print("  seed ", seed, " so far ", n)
	best.sort(); print(n, " villages; people before you come: ", bases)
	print("all your planting in the one best region, that region at 100: the well feels lowest ", snappedf(best[0], 1), ", a tenth below ", snappedf(best[n / 10], 1), ", half below ", snappedf(best[n / 2], 1), ", highest ", snappedf(best[-1], 1)); print("villages where that never gives 25: ", best.filter(func(x): return x < 25.0).size(), "; never 40: ", best.filter(func(x): return x < 40.0).size())
	quit()
