extends RefCounted
## The whole road in one Survival world, by the real rules (docs/qa). SEED, WHAT (road | peaceful) from the environment.
var tree: SceneTree; var root: Node; var game; var main; var said := []; var t0 := 0; var info := {}; var id := ""
func say(s) -> void: print("[%5.1f s] %s" % [(Time.get_ticks_msec() - t0) / 1000.0, s])
func _toast(d) -> void: say("      toast: " + String(d.get("text", "")))
func ticks(n: int) -> void:
	for i in n:
		await tree.physics_frame
		if main != null and main.get("survival") != null and main.survival != null and not main.survival.dead: main.survival.health = 20.0; main.survival.hunger = 20.0
func until(f: Callable, secs: float) -> bool:
	var a := Time.get_ticks_msec()
	while Time.get_ticks_msec() - a < secs * 1000.0:
		if f.call(): return true
		await ticks(2)
	return false
func next() -> String:
	var out := []
	for c in main.journal.chapters():
		if String(c.title) in ["Good Neighbours", "Below", "Into the Deep", "Above the Clouds"]:
			var a := []
			for q in c.quests: if main.journal.status(String(q.id)) == "active": a.append(String(q.title))
			var n = main.journal.chapter_counts(c); out.append("%s %d/%d: %s" % [c.title, n.x, n.y, ", ".join(a) if not a.is_empty() else "-"])
	return " | ".join(out)
func stand(p: Vector3) -> bool:
	main.player.flying = true; main.player.spawn_at(p)
	var ok: bool = await until(func() -> bool:
		main.player.spawn_at(p)
		for x in [-24, 0, 24]:
			for z in [-24, 0, 24]: if not main.world.is_ready_at(floori(p.x) + x, floori(p.z) + z): return false
		return true, 60.0)
	return ok
func ground(x: int, z: int) -> Vector3: return Vector3(x + .5, Spawner.ground_y(main.world, x, z) + 1, z + .5)
func put(x: int, y: int, z: int, b: int, m := 0) -> void:
	main.world.set_block(x, y, z, b, m)
	if b != 0: Events.emit_event("block_placed", {"id": b, "pos": Vector3i(x, y, z)})
func held(name) -> Object:
	var i: int = name if name is int else int(Data.item_ids[name])
	main.interaction.select(0); main.inventory.slots[0] = Items.mk_stack(i, 1); main.inventory.changed(); return main.interaction
func use() -> void: main.dims.use_item(main.interaction, main.inventory.slots[0])
func hut(k: Dictionary) -> Vector3i:
	var a: Vector3i = plot(k, 20, 38)
	if a.y < 1: return a
	for y in range(-1, 4):
		for z in 5:
			for x in 5:
				var wall := x == 0 or z == 0 or x == 4 or z == 4
				put(a.x + x, a.y + y, a.z + z, Blocks.PLANKS if y == -1 or y == 3 or wall else 0)
	put(a.x + 2, a.y, a.z, Structures.DOOR, 2); main.world.set_block(a.x + 2, a.y + 1, a.z, Structures.DOOR, 2 | Structures.DOOR_TOP)
	put(a.x + 1, a.y, a.z + 1, Blocks.TORCH); put(a.x + 3, a.y, a.z + 3, Blocks.BED)
	return Vector3i(a.x + 3, a.y, a.z + 3)
func night(bed: Vector3i) -> bool:
	var d: int = main.day; main.time_of_day = 0.86; await ticks(20)
	for m in main.mobs.mobs.duplicate(): if m.hostile and not m.def.get("boss", false): main.mobs.remove(m)
	Events.emit_event("sleep_requested", {"pos": bed}); await ticks(260); await ticks(40)
	return main.day > d
func beat(type: String) -> float:
	var n := 0; var b = null
	for m in main.mobs.mobs: if m.type == type and m.alive(): b = m
	if b == null: return -1.0
	while is_instance_valid(b) and b.alive() and n < 900:
		main.mobs.hit(b, 9.0, main.player.position, false); n += 1; await ticks(6)
	if is_instance_valid(b) and b.alive(): return -2.0
	await ticks(180); return n * 0.1
func again() -> void:
	var before := next(); var ranks = main.towns.known.duplicate(true) if main.towns else {}
	main.save_game(); game.quit_to_menu(); await until(func() -> bool: return game.state == game.State.MENU and main.world == null, 30.0); await ticks(5)
	for w in game.list_worlds(): if w.id == info.id: info = w
	game.play_world(info); await until(func() -> bool: return game.state == game.State.PLAYING and main.journal != null, 60.0); await ticks(30)
	say("SAVED, LEFT, OPENED AGAIN. The journal is the same: %s; the village's rank and people too: %s" % [before == next(), ranks.is_empty() or (main.towns.known.has(id) and main.towns.known[id].rank == ranks[id].rank and main.towns.known[id].people.size() == ranks[id].people.size())])
	main.mobs.spawning = true
func plot(k: Dictionary, a0: int, a1: int) -> Vector3i:
	var best := Vector3i.ZERO; var least := 99
	for ox in range(-a1, a1, 2):
		for oz in range(-a1, a1, 2):
			if maxi(absi(ox + 2), absi(oz + 2)) < a0: continue
			var lo := 999; var hi := 0
			for dz in range(-3, 6):
				for dx in range(-1, 6):
					var x: int = k.x + ox + dx; var z: int = k.z + oz + dz; var y := Spawner.ground_y(main.world, x, z)
					if not main.world.get_block(x, y, z) in Blueprint.SOIL or y <= Blocks.SEA: lo = -99
					lo = mini(lo, y); hi = maxi(hi, y)
			if hi - lo < least: least = hi - lo; best = Vector3i(k.x + ox, hi + 1, k.z + oz)
	for dz in range(-3, 6):
		for dx in range(-1, 6):
			if best.y < 1: break
			for y in range(Spawner.ground_y(main.world, best.x + dx, best.z + dz) + 1, best.y): main.world.set_block(best.x + dx, y, best.z + dz, Blocks.DIRT)
			for y in range(best.y, best.y + 12): main.world.set_block(best.x + dx, y, best.z + dz, 0)
	return best
func hutat(o: Vector3i) -> void:
	for z in 5:
		for x in 5:
			put(o.x + x, o.y + 3, o.z + z, Blocks.PLANKS)
			for y in 3: if x == 0 or z == 0 or x == 4 or z == 4: put(o.x + x, o.y + y, o.z + z, Blocks.PLANKS)
	put(o.x + 2, o.y, o.z, Structures.DOOR, 0); put(o.x + 2, o.y + 1, o.z, Structures.DOOR, Structures.DOOR_TOP); put(o.x + 1, o.y, o.z + 1, Blocks.TORCH); put(o.x + 1, o.y, o.z + 3, Blocks.BED)

var built := []; var toasts := []
func stock() -> int:
	var n := 0
	for c in main.block_entities.chests: 
		if c == box: for s in main.block_entities.chests[c].slots: if s != null: n += int(s.count)
	return n
var box := Vector3i.ZERO; var site_at := Vector3i.ZERO; var plan = null
func site(): return main.works.sites[0] if not main.works.sites.is_empty() else null
func builder():
	for m in main.mobs.mobs: if m is Villager and m.prof == "builder" and m.village == id and m.alive(): return m
	return null
func tell(what: String) -> void:
	var s = site(); var b = builder()
	var wrong := 0
	for i in plan.ids.size():
		if plan.ids[i] == Blueprint.KEEP: continue
		var q: Vector3i = site_at + plan.cell(i)
		if not Works.same(plan.ids[i], main.world.get_block(q.x, q.y, q.z)): wrong += 1
	say("%-34s day %d %.2f gloom %.1f | laid %s, step %s, chest %d, chest+laid %d | not as drawn: %d | builder %s" % [what, main.day, main.time_of_day, Game.gloom, s.laid if s else "-", s.step if s else "over", stock(), stock() + (s.laid if s else 0), wrong,
		"gone" if b == null else "%s, %.0f from it%s%s" % ["at work" if b.job != null and b.job.up else ("on the job" if b.job != null else "free"), Vector2(b.body.pos.x - site_at.x - 4, b.body.pos.z - site_at.z - 4).length(), ", under a roof" if Cover.covered(main.world, b.body.pos) else "", ", says '%s'" % main.works.word(b)]])
func clock(h: float) -> void:
	main.time_of_day = h
	if site(): site().last = main.day + h; main.works.today = main.day + h
func calm() -> void:
	for m in main.mobs.mobs.duplicate(): if m.hostile: main.mobs.remove(m)
func run(t: SceneTree) -> void:
	tree = t; root = t.root
	t0 = Time.get_ticks_msec(); game = root.get_node("Game"); var st = root.get_node("Settings"); st.hold_saves = true; st.apply_preset("low"); st.set_value("render_distance", 4); st.set_value("far_terrain", "off")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await ticks(3); Events.on("toast", _toast); Events.on("plan", func(d): built.append(d); say("      plan event %s" % d))
	info = game.create_world("Build", OS.get_environment("SEED"), "survival", {"difficulty": "normal"}); game.play_world(info); await until(func() -> bool: return game.state == game.State.PLAYING, 60.0)
	var v: Dictionary = main.world.gen.structures.nearest_village(main.player.position.x, main.player.position.z); id = String(v.id); var o := Vector3i(int(v.x) + 4, 100, int(v.z) + 4)
	await stand(Vector3(o) + Vector3(14.5, 1, 14.5)); for z in 30: for x in 30: main.world.set_block(o.x + x, o.y - 1, o.z + z, Blocks.GRASS)
	main.weather.storm.enter(0); main.weather.storm.timer = 9999.0
	main.player.spawn_at(Vector3(o) + Vector3(14.5, .1, 14.5)); main.player.flying = false; main.time_of_day = .3; Events.emit_event("villager_trade", {"count": 1, "village": id}); await ticks(20); main.towns.known[id].rank = 2
	# a house of two floors, 9 by 8, with windows, a slab roof, lights, a bed
	var a := o + Vector3i(3, 0, 3); var glass := int(Data.block_ids.GLASS)
	for y in 8: for z in 8: for x in 9:
		var wall := x == 0 or z == 0 or x == 8 or z == 7; var b := 0
		if y == 3 or y == 7: b = Blocks.PLANKS if not (y == 3 and x == 7 and z == 6) else 0
		elif wall: b = glass if (y in [1, 5]) and (x + z) % 3 == 0 and not ((x == 0 or x == 8) and (z == 0 or z == 7)) else (4 if y < 3 else Blocks.PLANKS)
		if b != 0: put(a.x + x, a.y + y, a.z + z, b)
	put(a.x + 4, a.y, a.z, Structures.DOOR, 0); put(a.x + 4, a.y + 1, a.z, Structures.DOOR, Structures.DOOR_TOP); put(a.x + 1, a.y, a.z + 1, Blocks.TORCH); put(a.x + 2, a.y, a.z + 5, Blocks.BED); put(a.x + 1, a.y + 4, a.z + 1, Blocks.TORCH)
	var why := [""]; plan = Blueprint.capture(main.world, a, a + Vector3i(8, 7, 7), why); if plan == null: say("NO PLAN %s" % [why]); tree.quit(); return
	plan.name = "House"; site_at = Works.corner_for(plan, o + Vector3i(21, -1, 20)); box = Vector3i(site_at.x - 2, o.y, o.z + 20); var box2 := box + Vector3i(0, 0, 3)
	var need := {}; var needs := 0
	for e: Array in plan.needs(): need[int(e[0])] = int(e[1]); needs += int(e[1])
	var given := {}
	var give := func(b: Vector3i, it: int, k: int) -> void:
		if k > 0: Works._as_bag(main.block_entities.chest_at(b).slots).add(it, k); given[it] = int(given.get(it, 0)) + k
	main.works.set_out(plan, site_at); say("PLAN %d blocks, takes %s" % [plan.blocks(), plan.needs()]); main.weather.storm.enter(0); main.weather.storm.timer = 99999.0
	say("1. NO CHEST"); await ticks(900); tell("   15 s"); lack()
	say("2. A CHEST, NEVER OPENED, THEN EMPTY"); put(box.x, box.y, box.z, Blocks.CHEST); await ticks(300); tell("   5 s"); main.block_entities.chest_at(box); await ticks(300); tell("   opened, empty, 5 s"); lack()
	say("3. THINGS HE CAN'T USE"); Works._as_bag(main.block_entities.chest_at(box).slots).add(109, 5); await ticks(300); tell("   bread in it"); lack(); Works._as_bag(main.block_entities.chest_at(box).slots).take(109, 5)
	say("4. HALF OF THE STONE, NOTHING ELSE"); give.call(box, 4, int(need[4]) / 2)
	for i in 12:
		await ticks(300); if stock() == 0: break
	tell("   it's gone"); lack(); await ticks(1800); tell("   30 s with nothing"); lack()
	say("5. AWAY FOR 60 s WITH NOTHING"); await stand(Vector3(o) + Vector3(700, 40, 0)); await ticks(3600); await stand(Vector3(o) + Vector3(14.5, .1, 14.5)); main.player.flying = false; await ticks(120); tell("   back"); lack()
	say("6. SAVED AND OPENED WITH NOTHING"); await again(); await ticks(300); tell("   open"); lack()
	say("7. THE REST OF THE STONE, AND AWAY FOR 60 s"); give.call(box, 4, int(need[4]) - int(given[4])); await stand(Vector3(o) + Vector3(700, 40, 0)); await ticks(3600); await stand(Vector3(o) + Vector3(14.5, .1, 14.5)); main.player.flying = false; await ticks(120); tell("   back"); lack()
	say("8. A NIGHT WITH NOTHING"); clock(0.8); await ticks(900); calm(); tell("   evening"); var bed := o + Vector3i(1, 0, 26); put(bed.x, bed.y, bed.z, Blocks.BED); clock(0.86); await ticks(5); calm(); Events.emit_event("sleep_requested", {"pos": bed}); await ticks(360); tell("   you wake"); lack()
	say("9. A SECOND CHEST WITH ALL THE REST BUT THE DOOR AND THE BED"); put(box2.x, box2.y, box2.z, Blocks.CHEST)
	var keep := []
	for it in need: 
		if Data.name_of(it) in ["Wooden Door", "Oak Door", "Door", "Bed", "Bedroll"]: keep.append(it)
		else: give.call(box2, it, int(need[it]) - int(given.get(it, 0)))
	say("      kept back: %s" % [keep.map(func(i): return Data.name_of(i))])
	for i in 40:
		await ticks(900); if not Works.working_hours(main.time_of_day): clock(0.3)
		var s = site(); if i % 6 == 5: tell("   %d s" % [(i + 1) * 15])
		if s == null: break
		if main.works.in_store(s).is_empty(): break
	tell("   both chests empty"); lack()
	say("10. YOU LEND A HAND WITH THE DOOR (put by you), AND GIVE THE BED"); var s9 = site()
	if s9 != null:
		for i in plan.ids.size():
			var q: Vector3i = site_at + plan.cell(i)
			if plan.ids[i] == Structures.DOOR: main.world.set_block(q.x, q.y, q.z, plan.ids[i], plan.metas[i])
		for it in keep: if plan != null and not "Door" in Data.name_of(it): give.call(box, it, int(need[it]))
		for i in 10:
			await ticks(600); if not Works.working_hours(main.time_of_day): clock(0.3)
			if site() == null: break
	tell("THE END"); lack(); var sum := 0
	for it in given: sum += given[it]
	var over := 0
	for b in [box, box2]: for e in main.block_entities.chest_at(b).slots: if e != null: over += int(e.count)
	say("takes %d; given %d; left %d; drops lying about %d" % [needs, sum, over, main.drops.drops.size()]); tree.quit()
func lack() -> void:
	var s = site(); if s == null: say("      (no site: finished)"); return
	say("      short of now: %s | whole house still needs: %s" % [str(s.lacks.keys().map(func(i): return "%s %d" % [Data.name_of(i), s.lacks[i]])), str(main.works.missing(s).keys().map(func(i): return "%s %d" % [Data.name_of(i), main.works.missing(s)[i]]))])
