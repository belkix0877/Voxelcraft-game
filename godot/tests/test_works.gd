extends RefCounted
## What is built from blueprints (world/works.gd): sites, the chest beside them, and the builder at work.

var tree: SceneTree
var world: VoxelWorld
var player: Player
var mobs: MobManager
var towns: Towns
var chests: BlockEntities
var id := ""
var at := Vector3i.ZERO                  # a lawn in the air over a village, 40 by 30
var plan: Blueprint
var told: Array = []
var toasts: Array = []
var _was: Array = []

func setup(t: SceneTree) -> void:
	tree = t
	_was = [Game.world_info, Game.rain, Game.daylight, Game.gloom]
	Game.world_info = {"gen": 2}
	Game.daylight = 1.0
	Game.gloom = 0.0
	world = VoxelWorld.new(4242)
	world.render_distance = 5             # (with 4 the corners never come, and it waits all 90 s for them)
	tree.root.add_child(world)
	var v: Dictionary = world.gen.structures.nearest_village(0, 0)
	id = String(v.id)
	var mid := Vector3(float(v.x), 70, float(v.z))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000 and world.meshed_around(mid, 3).x < 49:
		world.update(mid, 50.0)
		await tree.process_frame
	player = Player.new()
	at = Vector3i(int(v.x) - 14, 104, int(v.z) - 14)
	player.position = Vector3(at.x + 1, 104, at.z + 1)
	mobs = MobManager.new()
	tree.root.add_child(mobs)
	mobs.set_physics_process(false)
	mobs.setup(world, player)
	chests = BlockEntities.new()
	tree.root.add_child(chests)
	chests.set_physics_process(false)
	chests.setup(world)
	towns = Towns.new(world, null)
	towns.player = player
	towns.update(0.3, 5.4)
	towns.known[id].rank = 2
	Events.on("plan", _plan)
	Events.on("toast", _toast)
	_lawn()
	_hut(at + Vector3i(4, 0, 4))
	plan = Blueprint.capture(world, at + Vector3i(4, 0, 4), at + Vector3i(8, 0, 9))
	plan.name = "Hut"

func _plan(d: Dictionary) -> void: told.append(String(d.what))
func _toast(d: Dictionary) -> void: toasts.append(String(d.text))

func _lawn() -> void:
	for z in 30:
		for x in 40:
			for y in range(-1, 14):
				if y >= 0 and world.get_block(at.x + x, at.y + y, at.z + z) == Blocks.AIR: continue
				world.set_block(at.x + x, at.y + y, at.z + z, Blocks.GRASS if y == -1 else Blocks.AIR)

func _hut(o: Vector3i) -> void:
	for z in 6:
		for x in 5:
			world.set_block(o.x + x, o.y - 1, o.z + z, Blocks.COBBLE)
			for y in 3: world.set_block(o.x + x, o.y + y, o.z + z, Blocks.PLANKS if x == 0 or x == 4 or z == 0 or z == 5 else Blocks.AIR)
			world.set_block(o.x + x, o.y + 3, o.z + z, Blocks.PLANKS)
	world.set_block(o.x + 2, o.y + 1, o.z + 5, Blocks.DOOR, Blocks.DOOR_TOP)
	world.set_block(o.x + 2, o.y, o.z + 5, Blocks.DOOR, 0)
	world.set_block(o.x + 1, o.y + 1, o.z + 3, Blocks.TORCH, 2)
	world.set_block(o.x + 1, o.y, o.z + 1, Blocks.BED)

func _works(saved = null) -> Works:
	var w := Works.new(world, saved)
	w.player = player; w.towns = towns; w.mobs = mobs; w.chests = chests
	mobs.works = w
	return w

func _chest(p: Vector3i, what: Array) -> Array:
	world.set_block(p.x, p.y, p.z, Blocks.AIR)
	world.set_block(p.x, p.y, p.z, Blocks.CHEST)
	var slots: Array = chests.chest_at(p).slots
	var bag := Works._as_bag(slots)
	for e: Array in what: bag.add(int(e[0]), int(e[1]))
	return slots

func _builder(p: Vector3) -> Villager:
	mobs.clear()
	var m := mobs.spawn("villager", p) as Villager
	m.set_villager("builder", Vector2(at.x + 14.5, at.z + 14.5), id, 3, [])
	return m

func _stands(p: Blueprint, o: Vector3i) -> String:
	for i in p.ids.size():
		var q := o + p.cell(i)
		var b := world.get_block(q.x, q.y, q.z)
		if p.ids[i] != Blueprint.KEEP and not Works.same(p.ids[i], b): return "at %s is a %s, not a %s" % [p.cell(i), Data.name_of(b), Data.name_of(p.ids[i])]
		if p.ids[i] in [Blocks.DOOR, Blocks.TORCH] and world.get_meta_at(q.x, q.y, q.z) != p.metas[i]: return "the %s is turned the wrong way" % Data.name_of(p.ids[i])
	return ""

func test_in_creative_it_goes_up_by_itself() -> String:
	_lawn()
	var w := _works()
	w.creative = true
	w.update(0.02, 5.4)
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	if o.y != at.y - 1: return "its floor doesn't go into the ground: %s" % o
	if w.refuses(plan, o) != "": return w.refuses(plan, o)
	# a tree and a flower in the way are nobody's
	for y in 5: world.set_block(o.x + 1, o.y + 1 + y, o.z + 1, Blocks.LOG)
	world.set_block(o.x + 1, o.y + 6, o.z + 1, Blocks.LEAVES)
	world.set_block(o.x + 2, o.y + 1, o.z + 2, Blocks.RED_FLOWER)
	if not w.in_the_way(plan, o).is_empty(): return "a tree can't be cleared away: %s" % [w.in_the_way(plan, o)]
	# somebody's wall is
	world.set_block(o.x + 2, o.y + 1, o.z + 3, 22)
	if w.refuses(plan, o) == "": return "it would tear down somebody's wall"
	world.set_block(o.x + 2, o.y + 1, o.z + 3, Blocks.AIR)
	told.clear()
	var s := w.set_out(plan, o)
	for i in 200:
		w.update(0.02, 5.4)
		if w.sites.is_empty(): break
	if not w.sites.is_empty(): return "it isn't finished: step %d, %d to do" % [s.step, s.todo.size()]
	if told != ["set", "built"]: return "told %s" % [told]
	return _stands(plan, o)

## where the ground falls away, earth is filled in under the floor
func test_nothing_hangs_over_a_slope() -> String:
	_lawn()
	var w := _works()
	w.creative = true
	w.update(0.02, 5.4)
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	for z in plan.size.z:
		for y in 3: world.set_block(o.x, o.y - y, o.z + z, Blocks.AIR)
		world.set_block(o.x, o.y - 3, o.z + z, Blocks.STONE)
	w.set_out(plan, o)
	for i in 200:
		w.update(0.02, 5.4)
		if w.sites.is_empty(): break
	var res := ""
	for y in [1, 2]:
		if world.get_block(o.x, o.y - y, o.z + 2) != Blocks.DIRT: res = "%d under the floor is %s" % [y, Data.name_of(world.get_block(o.x, o.y - y, o.z + 2))]
	for z in plan.size.z:
		for y in range(1, 4): world.set_block(o.x, o.y - y, o.z + z, Blocks.AIR)
	return res

func test_a_builder_builds_it() -> String:
	_lawn()
	var w := _works()
	w.has_builder(id)
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	w.update(0.02, 5.4)
	var s := w.set_out(plan, o)
	if s.village != id: return "it isn't the village's"
	s.manned = true
	s.look = 1000.0                        # (whoever lives there: this one does)
	var slots := _chest(o + Vector3i(-2, 1, 2), plan.needs())
	for x in range(1, 8):                  # (and the ground falls away by a block or two on one side of it)
		for z in range(1, 4):
			for y in (2 if x > 4 else 1): world.set_block(o.x + x, at.y - 1 - y, o.z - z, Blocks.AIR)
			world.set_block(o.x + x, at.y - (3 if x > 4 else 2), o.z - z, Blocks.GRASS)
	var m := _builder(Vector3(at.x + 6, at.y, at.z + 12))
	var top := 0.0
	var steps := 0
	var fell := 0
	for i in 60 * 420:
		steps = i
		w.update(1.0 / 60.0, 5.4 + i * 1e-6)
		mobs.tick(1.0 / 60.0)
		top = maxf(top, m.body.pos.y)
		if m.body.pos.y < at.y - 2.0: fell += 1
		if w.sites.is_empty(): break
	if not w.sites.is_empty(): return "after seven minutes %d blocks are laid, step %d, layer %d, up %s, lacks %s, at %s" % [s.laid, s.step, s.layer, m.job != null and m.job.up, s.lacks, m.body.pos - Vector3(o)]
	var err := _stands(plan, o)
	if err != "": return err
	if fell > 0: return "the builder fell through the ground"
	if top < o.y + 1 + 1.9: return "the builder never climbed: %.1f" % (top - o.y - 1)
	if m.job != null: return "still at work"
	for e in slots:
		if e != null and int(e.id) != Blocks.DIRT: return "%d %s are left over" % [e.count, Data.name_of(int(e.id))]
	print("    the hut took %.0f s" % (steps / 60.0))
	mobs.clear()
	return ""

func test_waits_for_what_is_missing() -> String:
	_lawn()
	var w := _works()
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	w.update(0.02, 5.4)
	var s := w.set_out(plan, o)
	s.manned = true
	s.look = 1000.0
	var slots := _chest(o + Vector3i(-2, 1, 2), [[Blocks.COBBLE, 30], [Blocks.PLANKS, 5]])
	var m := _builder(Vector3(o.x - 3, at.y, o.z))
	for i in 60 * 70:
		w.update(1.0 / 60.0, 5.4)
		mobs.tick(1.0 / 60.0)
	if s.laid != 35: return "%d of 35 blocks are laid" % s.laid
	if not s.lacks.has(Blocks.PLANKS) or not m.job.waits(): return "it lacks %s" % [s.lacks]
	if w.word(m) == "" or not w.word(m).contains(Data.name_of(Blocks.PLANKS)): return "says '%s'" % w.word(m)
	if w.missing(s).get(Blocks.PLANKS, 0) != Dictionary(_count(plan)).get(Blocks.PLANKS) - 5: return "missing %s" % [w.missing(s)]
	# you lay one yourself: it counts
	for i in s.todo:
		var q := s.at + s.plan.cell(i)
		world.set_block(q.x, q.y, q.z, Blocks.PLANKS)
	Works._as_bag(slots).add(Blocks.PLANKS, 20)
	for i in 60 * 10:
		w.update(1.0 / 60.0, 5.4)
		mobs.tick(1.0 / 60.0)
	if s.layer < 2 or s.laid < 38: return "what you laid yourself doesn't count: layer %d, %d laid" % [s.layer, s.laid]
	# at night: down, and home
	for i in 60 * 25:
		w.update(1.0 / 60.0, 5.8)
		mobs.tick(1.0 / 60.0)
	if m.job.up: return "still up there at night"
	# saved and opened again, the next noon: the hours of daylight between are made up
	var kept = JSON.parse_string(JSON.stringify(w.to_dict()))
	var before := s.laid
	mobs.clear()
	Works._as_bag(slots).add(Blocks.PLANKS, 40)
	w = _works(kept)
	s = w.sites[0]
	s.manned = true
	s.look = 1000.0
	if s.plan.ids != plan.ids or s.at != o or s.laid != before: return "it comes back from the save changed"
	for i in 30: w.update(0.02, 6.5)
	if s.laid < before + 39: return "of 40 planks %d are laid while you were away" % (s.laid - before)
	w.take_up(s)
	return "" if w.sites.is_empty() else "it can't be taken up"

func _count(p: Blueprint) -> Dictionary:
	var out := {}
	for e: Array in p.needs(): out[e[0]] = e[1]
	return out

func test_the_way_round_it() -> String:
	var s := Works.Site.new()
	s.plan = plan
	s.at = Vector3i(100, 60, 200)
	var last := s.spot(0.0)
	for i in range(1, 200):
		var p := s.spot(s.around() * i / 200.0)
		if p.distance_to(last) > s.around() / 200.0 + 0.01: return "it jumps from %s to %s" % [last, p]
		last = p
	if last.distance_to(s.spot(0.0)) > 0.3: return "it doesn't close"
	for i in plan.ids.size():
		var c := plan.cell(i)
		var p := s.spot(s.beside(i)) - Vector2(100, 200)
		if absf(p.x - c.x - 0.5) > 0.01 and absf(p.y - c.z - 0.5) > 0.01: return "beside %s is %s" % [c, p]
	if Works.daylight_between(5.5, 6.5) != 0.44 * Works.DAY and absf(Works.daylight_between(5.5, 6.5) - 0.44 * Works.DAY) > 0.01: return "a day has %.0f s of daylight" % Works.daylight_between(5.5, 6.5)
	return "" if Works.daylight_between(5.8, 6.2) == 0.0 else "they work at night"

func test_a_real_village_has_a_builder() -> String:
	var w := _works()
	var n := 0
	var all := 0
	for v: Dictionary in world.gen.structures.villages_near(-1500, -1500, 1500, 1500):
		all += 1
		n += int(world.gen.structures.residents(v).any(func(r: Dictionary) -> bool: return r.prof == "builder"))
	print("    %d of %d villages have a builder; this one: %s" % [n, all, w.has_builder(id)])
	return "" if n * 2 > all else "only %d of %d villages have a builder" % [n, all]

## the Surveyor's Quill, from the first corner to the pegs in the ground
func test_the_quill_draws_and_sets_out() -> String:
	_lawn()
	_hut(at + Vector3i(4, 0, 4))
	var works := _works()
	var sv := Surveyor.new()
	tree.root.add_child(sv)
	sv.setup(player, world, works)
	var opened: Array = []
	var fn := func(d: Dictionary) -> void: opened.append(d)
	Events.on("open_plans", fn)
	# from in front of it, low at one corner, then low at the opposite one
	var res := ""
	_look_from(Vector3(at) + Vector3(0.5, 0, 1.5), Vector3(at) + Vector3(4.02, 0.5, 4.5))
	sv.step(true, 0.1)
	sv.use(false)
	if sv.corner != at + Vector3i(4, 0, 4): res = "the first corner is %s" % [sv.corner]
	_look_from(Vector3(at) + Vector3(12.5, 0, 12.5), Vector3(at) + Vector3(8.98, 0.5, 9.5))
	sv.step(true, 0.1)
	sv.use(false)
	if res == "" and (opened.size() != 1 or not opened[0].get("new") is Blueprint): res = "two corners don't draw it up"
	if res == "" and opened[0].new.size != plan.size: res = "it's %s, not %s" % [opened[0].new.size, plan.size]
	sv.use(true)
	if res == "" and (opened.size() != 2 or opened[1].has("new")): res = "crouching doesn't open the book"
	# set out, turned, somewhere free; and not on top of the hut
	Events.emit_event("plan_set_out", {"plan": plan})
	_look_from(Vector3(at) + Vector3(20.5, 0, 6.5), Vector3(at) + Vector3(9.5, 0, 6.5))
	for i in 9: sv.step(true, 0.1)
	if res == "" and sv._bad.is_empty(): res = "it can be set out on top of a house"
	sv.use(false)
	if res == "" and not works.sites.is_empty(): res = "and is"
	sv.turn()
	_look_from(Vector3(at) + Vector3(24.5, 0, 24.5), Vector3(at) + Vector3(24.5, 0, 14.5))
	for i in 9: sv.step(true, 0.1)
	if res == "" and (sv._why != "" or not sv._bad.is_empty()): res = "there's no room on the lawn: " + sv._why
	sv.use(false)
	if res == "" and (works.sites.size() != 1 or works.sites[0].plan.size.x != plan.size.z or sv.plan != null): res = "it isn't pegged out, turned a quarter"
	if res == "":
		sv.ghost.with_quill = true
		player.position = Vector3(works.sites[0].at) + Vector3(-3, 0, -3)
		works.sites[0].high = 1
		for i in 9: sv.ghost.show_sites(works, 0.1)
		var n: Dictionary = sv.ghost._sites.get(works.sites[0].id, {})
		for part in ["stakes", "scaffold", "ghost"]:
			var node = n.get(part)
			if node != null and part == "ghost": node = node.layers[1]
			if node == null or node.mesh == null or node.mesh.get_surface_count() == 0: res = "no " + part
	sv.step(false, 0.1)
	Events.off("open_plans", fn)
	works.stop()
	sv.free()
	return res

func _look_from(p: Vector3, to: Vector3) -> void:
	player.position = p
	var d := (to - player.eye_position()).normalized()
	player.yaw = atan2(-d.x, -d.z)
	player.pitch = asin(d.y)

## the book: a new one is named and kept, set out, a site taken up, and thrown away only at the second press
func test_the_book_of_blueprints() -> String:
	_lawn()
	_hut(at + Vector3i(4, 0, 4))
	var works := _works()
	var dir := "user://test_plans"
	for p: Blueprint in Blueprint.library(dir): p.forget()
	var b: Control = load("res://ui/blueprint_screen.gd").new()
	b.dir = dir
	tree.root.add_child(b)
	var out: Array = []
	var fn := func(d: Dictionary) -> void: out.append(d.plan)
	Events.on("plan_set_out", fn)
	var res := ""
	b.open(works, Blueprint.from_dict(plan.to_dict()))
	# it fits into the smallest window, with a list and without
	for area: Vector2 in [Vector2(712, 420), Vector2(960, 540), Vector2(1280, 720)]:
		b.set_anchors_preset(Control.PRESET_TOP_LEFT)
		b.size = area
		b.fit(area)
		for i in 3: await tree.process_frame
		var need: Vector2 = b._panel.get_combined_minimum_size()
		if need.x > area.x or need.y > area.y: res = "a new one takes %s of %s" % [need, area]
	b.field.text = "Mill  "
	if not b.save_name() or Blueprint.library(dir).size() != 1 or Blueprint.library(dir)[0].name != "Mill": res = "it isn't kept under its name"
	b.set_out()
	if res == "" and (out.size() != 1 or out[0].name != "Mill"): res = "it isn't set out"
	var s := works.set_out(plan, at + Vector3i(20, -plan.sink, 14))
	b.open(works)
	b._pick(null, s)
	for area: Vector2 in [Vector2(712, 420), Vector2(960, 540), Vector2(1280, 720)]:
		b.set_anchors_preset(Control.PRESET_TOP_LEFT)
		b.size = area
		b.fit(area)
		for i in 3: await tree.process_frame
		var need: Vector2 = b._panel.get_combined_minimum_size()
		if res == "" and (need.x > area.x or need.y > area.y): res = "the book takes %s of %s" % [need, area]
	if res == "" and (not b.away.text == "Take it up" or b.go.visible or b.needs.get_child_count() == 0): res = "a site isn't shown as one"
	b.throw_away()
	if res == "" and works.sites.is_empty(): res = "one press takes it up"
	b.throw_away()
	if res == "" and not works.sites.is_empty(): res = "two don't"
	b._pick(b.plans[0], null)
	b.throw_away()
	b.throw_away()
	if res == "" and (not Blueprint.library(dir).is_empty() or not b.empty.visible): res = "it isn't thrown away"
	b.close()
	Events.off("plan_set_out", fn)
	works.stop()
	b.free()
	return res

## what Mike broke him with: water that runs in, a block where the door's upper half goes, a pig that stays put
func test_what_gets_in_his_way() -> String:
	_lawn()
	var w := _works()
	w.creative = true
	w.update(0.02, 5.4)
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	var s := w.set_out(plan, o)
	for i in plan.ids.size():          # (all of it under water, floor and walls)
		var q := o + plan.cell(i)
		if world.get_block(q.x, q.y, q.z) == Blocks.AIR: world.set_block(q.x, q.y, q.z, Blocks.WATER)
	for i in 300:
		w.update(0.02, 5.4)
		if w.sites.is_empty(): break
	if not w.sites.is_empty(): return "under water it's never finished"
	for i in plan.ids.size():
		var q := o + plan.cell(i)
		if plan.ids[i] != Blocks.AIR and plan.ids[i] != Blueprint.KEEP and not Works.same(plan.ids[i], world.get_block(q.x, q.y, q.z)): return "water keeps out the %s at %s" % [Data.name_of(plan.ids[i]), plan.cell(i)]
	_lawn()
	var door := -1
	for i in plan.ids.size():
		if plan.ids[i] == Blocks.DOOR and plan.metas[i] & Blocks.DOOR_TOP == 0: door = i
	var over := o + plan.cell(door) + Vector3i.UP
	s = w.set_out(plan, o)
	world.set_block(over.x, over.y, over.z, Blocks.DIAMOND_ORE)
	for i in 300:
		w.update(0.02, 5.4)
		if w.sites.is_empty(): break
	if world.get_block(over.x, over.y, over.z) != Blocks.DIAMOND_ORE: return "the door went over your block"
	if not w.sites.is_empty(): return "it waits for the door for ever"
	world.set_block(over.x, over.y, over.z, Blocks.AIR)
	_lawn()
	w.creative = false
	s = w.set_out(plan, o)
	s.step = Works.LAY
	s.layer = 1
	s.todo.assign([plan.at(0, 1, 0)])
	var c := o + plan.cell(plan.at(0, 1, 0))
	var pig := mobs.spawn("pig", Vector3(c) + Vector3(0.5, 0.0, 0.5))
	w.creative = true
	if w.choose(s, 0.0) >= 0 or s.shy != "pig": return "a pig in the wall: '%s'" % s.shy
	w.creative = false
	mobs.remove(pig)
	w.choose(s, 0.0)
	if s.shy != "": return "the pig has gone: '%s'" % s.shy
	w.take_up(s)
	return ""

## a site stands in the Overworld: elsewhere none of it is drawn, and it's all there again when you come back
func test_not_drawn_in_another_dimension() -> String:
	_lawn()
	var w := _works()
	w.update(0.02, 5.4)
	var s := w.set_out(plan, Works.corner_for(plan, at + Vector3i(20, -1, 15)))
	s.high = 1
	var g := Ghost.new(world, player)
	tree.root.add_child(g)
	g.with_quill = true
	w.view = g
	var why := await _drawn_only_at_home(w, g, s)
	w.take_up(s)
	w.stop()
	await tree.process_frame
	return why

func _drawn_only_at_home(w: Works, g: Ghost, s: Works.Site) -> String:
	for trip in 2:
		w.here = true
		g.show_sites(w, 0.1)
		var n: Dictionary = g._sites.get(s.id, {})
		for k: String in ["stakes", "scaffold", "ghost"]:
			if n.get(k) == null or not n[k].is_visible_in_tree(): return "at home, trip %d: no %s" % [trip, k]
		w.here = false
		if w.refuses(plan, s.at) == "": return "it can be pegged out in another dimension"
		g.show_sites(w, 0.1)          # (main.gd asks for this itself: Works.update rests while you're away)
		await tree.process_frame
		if not g._sites.is_empty() or g.get_child_count() > 0: return "elsewhere, trip %d: still drawn, %s" % [trip, g.get_children()]
	return ""

## ── where the new things meet (a round of play) ──
func _stocked(o: Vector3i, wall := Blocks.PLANKS) -> void:
	_chest(o + Vector3i(-2, 1, 4), [[wall, 200], [Blocks.COBBLE, 60], [int(Data.item_ids.DOOR), 4], [Blocks.TORCH, 4], [Blocks.BED, 4]])

func _work(w: Works) -> bool:
	for i in 1500:
		w.update(0.05, 5.4)
		if w.sites.is_empty(): return true
		for s in w.sites: s.credit = maxf(s.credit, 1.0)
	return false

## a Mossling that's out digging (or down until the morning) isn't there, though its body waits where it left
func test_a_mossling_that_is_away_is_in_nobodys_way() -> String:
	_lawn()
	mobs.clear()
	var w := _works()
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	var c := o + plan.cell(plan.at(0, 1, 0))
	var m := mobs.spawn("mossling", Vector3(c) + Vector3(0.5, 0.0, 0.5)) as Mossling
	m.owned = true
	m.downed = true
	_stocked(o)
	w.set_out(plan, o)
	var done := _work(w)
	var why: String = "" if done else w.sites[0].shy
	mobs.clear()
	w.stop()
	return "" if done else "the builder waits for a %s nobody sees" % why

## the bag it brought isn't walled in: it comes to lie on top
func test_a_bag_is_not_walled_in() -> String:
	_lawn()
	var w := _works()
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	var c := o + plan.cell(plan.at(0, 1, 2))
	var b := Burrows.new(3)
	var state := Game.state
	Game.state = Game.State.PLAYING
	b.mobs = mobs
	b.bring({"whose": "player", "items": [{"id": 101, "count": 2}], "scrap": false}, Vector3(c) + Vector3(0.5, 0.0, 0.5), "Pip")
	var bag := b._lying[0]
	bag.body.vel = Vector3.ZERO
	for i in 60: b.update(0.05, 5.4, true)
	_stocked(o)
	w.set_out(plan, o)
	var done := _work(w)
	for i in 100: b.update(0.05, 5.4, true)
	var q := Vector3i((bag.body.pos + Vector3(0, 0.1, 0)).floor())
	var walled := Blocks.solid[world.get_block(q.x, q.y, q.z)] == 1
	var kept := WorldSave.to_v3(b.bags[0].at).distance_to(bag.body.pos) < 0.1
	Game.state = state
	w.stop()
	b.stop()
	bag.free()
	if not done: return "it isn't built"
	if walled: return "the bag is in the wall"
	return "" if kept else "it's saved where it lay before"

## pegged out in a hamlet, and then the hamlet grows up: its builder sees to it
func test_a_hamlets_site_gets_the_builder_of_the_village() -> String:
	_lawn()
	var w := _works()
	towns.known[id].rank = 1
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	_stocked(o)
	var s := w.set_out(plan, o)
	for i in 100: w.update(0.05, 5.4)
	var early := s.village
	towns.known[id].rank = 2
	toasts.clear()
	for i in 100: w.update(0.05, 5.4)
	var got := s.village
	var said := toasts.any(func(x: String) -> bool: return x.contains("builder of"))
	w.stop()
	if early != "": return "a hamlet's builder builds"
	if got != id: return "the village has a builder, and nobody comes"
	return "" if said else "nobody tells you"

## a wall that goes right through a site stays, and the rest is built round it
func test_a_wall_through_a_site() -> String:
	_lawn()
	var w := _works()
	var o := Works.corner_for(plan, at + Vector3i(20, -1, 15))
	_stocked(o)
	w.set_out(plan, o)
	for x in range(-3, 9):
		for y in 4: world.set_block(o.x + x, o.y + 1 + y, o.z + 2, Blocks.STONE)
	var done := _work(w)
	var stone := 0
	for x in range(-3, 9):
		for y in 4: stone += int(world.get_block(o.x + x, o.y + 1 + y, o.z + 2) == Blocks.STONE)
	w.stop()
	if stone != 48: return "%d of 48 blocks of the wall stand" % stone
	return "" if done else "it's never finished"

## a crown burnt down, and a house of logs stands there now: no leaves grow in its rooms
func test_no_leaves_in_a_log_house() -> String:
	_lawn()
	var w := _works()
	var logs := Blueprint.from_dict(plan.to_dict())
	for i in logs.ids.size():
		if logs.ids[i] == Blocks.PLANKS: logs.ids[i] = Blocks.LOG
	var o := Works.corner_for(logs, at + Vector3i(20, -1, 15))
	var fire := Wildfire.new()
	fire.world = world
	fire.today = 5.4
	w.fire = fire
	var room := o + Vector3i(1, logs.sink + 1, 2)
	var yours := at + Vector3i(2, 0, 20)
	var trunk := at + Vector3i(2, 0, 24)
	for p: Vector3i in [room, yours, trunk]: fire.burnt[p] = [Blocks.LEAVES, 0, 6.0]
	world.set_block(trunk.x + 1, trunk.y, trunk.z, Blocks.LOG)           # (a trunk that was there: this one does sprout)
	_stocked(o, Blocks.LOG)
	w.set_out(logs, o)
	var done := _work(w)
	world.set_block(yours.x + 1, yours.y, yours.z, Blocks.LOG)          # (and one you put there yourself)
	fire.placed({"id": Blocks.LOG, "pos": yours + Vector3i.RIGHT})
	fire.today = 7.0
	for i in 6: fire.sprout(4)
	var grew := [room, yours, trunk].map(func(p: Vector3i) -> bool: return world.get_block(p.x, p.y, p.z) == Blocks.LEAVES)
	fire.free()
	w.stop()
	if not done: return "it isn't built"
	return "" if grew == [false, false, true] else "leaves in the room, by your log, on the trunk: %s" % [grew]

func test_zz_cleanup() -> String:
	Events.off("plan", _plan)
	Events.off("toast", _toast)
	towns.stop()
	mobs.clear()
	mobs.queue_free()
	chests.queue_free()
	player.free()
	world.queue_free()
	Game.world_info = _was[0]; Game.rain = _was[1]; Game.daylight = _was[2]; Game.gloom = _was[3]
	await tree.process_frame
	return ""
