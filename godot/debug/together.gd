class_name Together
extends Node
## Playtest builds only: hosts or joins without the menus, for tests.
##     Highloam -- --host=<name>[:port] [--seed=<number>] [--mode=creative] [--world=<name>]
##     Highloam -- --join=<name>@<address>[:port]
## The host opens a throwaway world (deleted on the way out), or with --world one of yours by its name. With --parts=... each side
## plays its half of these and says OK or LOOK HERE; --stay=<seconds> just stands there. Works with --headless too.

const PARTS := ["meet", "build", "look", "leave"]

var main: Node
var guest := false
var wrong := 0
var parts: PackedStringArray = []
var _made := ""

static func requested() -> bool:
	return PlaytestCapture.enabled() and (asked("--host=") != "" or asked("--join=") != "")

static func asked(what: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(what): return a.substr(what.length())
	return ""

func _init(m: Node) -> void:
	main = m
	guest = asked("--join=") != ""
	parts = asked("--parts=").split(",", false)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	TestRun.on = true
	if TestRun._blind(): RenderingServer.render_loop_enabled = false      # (nothing is drawn but the pictures)
	Events.on("chat", _on_chat)
	_run.call_deferred()

func _exit_tree() -> void:
	TestRun.on = false
	Events.off("chat", _on_chat)

func say(s: String) -> void: print("%s: %s" % ["GUEST" if guest else "HOST", s])

func check(what: String, ok: bool, more := "") -> bool:
	if not ok: wrong += 1
	say("%s  %s%s" % ["OK       " if ok else "LOOK HERE", what, (": " + more) if more != "" else ""])
	return ok

func wait(seconds: float) -> void: await get_tree().create_timer(seconds, true, false, true).timeout

## waits until `yes` says so, at most so long
func until(yes: Callable, most := 20.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not yes.call():
		if Time.get_ticks_msec() - t0 > most * 1000.0: return false
		await get_tree().process_frame
	return true

func _run() -> void:
	await wait(0.3)
	if guest:
		var a := asked("--join=")
		var at := a.get_slice("@", 1).split(":")
		var answer := [null]
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 60000:          # (the host may still be opening its world)
			answer[0] = null
			main.join_friend(at[0], a.get_slice("@", 0), int(at[1]) if at.size() > 1 else Link.PORT, func(why: String) -> void: answer[0] = why)
			await until(func() -> bool: return answer[0] != null, 30.0)
			if answer[0] == null or not String(answer[0]).begins_with("Nobody"): break
		say("answered after %d ms: %s" % [Time.get_ticks_msec() - t0, "you're in" if answer[0] == "" else str(answer[0])])
		if answer[0] != "":
			await _done(3)
			return
	else:
		var info := {}
		for w: Dictionary in Game.list_worlds():
			if asked("--world=") != "" and w.name == asked("--world="): info = w
		if info.is_empty():
			info = Game.create_world("Together test", asked("--seed=") if asked("--seed=") != "" else "4242", "creative" if asked("--mode=") == "creative" else "survival", {})
			_made = String(info.id)
		main._on_play_world({"info": info})
	if not await until(func() -> bool: return Game.state == Game.State.PLAYING, 90.0):
		check("the world opens", false)
		await _done(1)
		return
	say("playing")
	for part in parts:
		if not has_method("_part_" + part): continue
		say("-- " + part)
		if not part in ["meet", "crowd", "casual", "go"]: await _all_ready(part)
		await call("_part_" + part)
		if main.world == null: break
	if asked("--stay=") != "": await wait(float(asked("--stay=")))
	if parts.is_empty() and asked("--stay=") == "": return          # (it stays open)
	await _done(0 if wrong == 0 else 2)

## what a guest needs for a part comes from the host's game, like anything else it owns (out of nothing it would be taken back)
func _given(id: int, n := 1) -> bool:
	var had: int = main.inventory.count(id)
	main.company.write("give me %d of %d" % [n, id])
	var t0 := Time.get_ticks_msec()
	var came := await until(func() -> bool: return main.inventory.count(id) >= had + n, 40.0)
	if not came or Time.get_ticks_msec() - t0 > 3000: check("%d %s were handed to me" % [n, Data.name_of(id)], came, "after %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	return came

func _give(who: String, id: int, n: int) -> void:
	for v: Host.Visitor in main.company.visitors.values():
		if v.called != who: continue
		var s := Items.mk_stack(id, n)
		main.company.link.send(v.id, Wire.GOT, Wire.pack({"n": 0, "stack": s, "said": v.tally.give(Tally.heap([s])) if v.tally != null else 0}))

## nobody starts a part before everybody is there: said in the chat
var _ready_for := {}
func _on_chat(d: Dictionary) -> void:
	var t := String(d.text)
	if t.begins_with("ready for "): _ready_for[String(d.who) + t.substr(10)] = true
	elif t.begins_with("give me ") and main.company is Host: _give(String(d.who), int(t.get_slice(" ", 4)), clampi(int(t.get_slice(" ", 2)), 1, 64))

func _all_ready(part: String) -> void:
	if main.company == null: return
	main.company.write("ready for " + part)
	await until(func() -> bool: return main.company == null or main.company.friends.values().all(func(f: Friend) -> bool: return _ready_for.has(f.called + part)), 90.0)

func _done(code: int) -> void:
	say("ALL WELL" if code == 0 else "%d TO LOOK AT" % maxi(wrong, 1))
	main._close_world()
	if _made != "": Game.delete_world(_made)
	await wait(0.5)
	get_tree().quit(code)

func friend() -> Friend:
	return main.company.friends.values()[0] if main.company != null and not main.company.friends.is_empty() else null

# ── the parts ── (both sides play the same one at the same time; what they agree on is where the host stood when it opened)
var home := Vector3i.ZERO

func _part_meet() -> void:
	check("the other one is here", await until(func() -> bool: return friend() != null and friend().position_known, 60.0))
	if friend() == null: return
	await wait(1.5)
	var f := friend()
	say("I'm %s at %v; %s is at %v, %.1f blocks off" % [main.company.called, main.player.position.snapped(Vector3.ONE * 0.1), f.called, f.position.snapped(Vector3.ONE * 0.1), f.position.distance_to(main.player.position)])
	check("close by", f.position.distance_to(main.player.position) < 6.0)
	# the host stands at home; both take the ground under it for their marks
	home = Vector3i((f.position if guest else main.player.position).floor())

func mark(i: int) -> Vector3i: return home + Vector3i(-3 + i, 3, -3)

func _part_build() -> void:
	var w: VoxelWorld = main.world
	var get_it := func(i: int) -> int: return w.get_block(mark(i).x, mark(i).y, mark(i).z)
	if not guest:
		await wait(1.0)
		w.set_block(mark(0).x, mark(0).y, mark(0).z, Blocks.STONE)
		check("I see what they built", await until(func() -> bool: return get_it.call(1) == Blocks.PLANKS))
		check("and what they broke", await until(func() -> bool: return get_it.call(0) == Blocks.AIR))
		w.set_block(mark(2).x, mark(2).y, mark(2).z, Blocks.BEDROCK)
		check("nobody breaks bedrock", not await until(func() -> bool: return get_it.call(2) != Blocks.BEDROCK, 4.0) or Game.is_creative())
	else:
		check("I see what the host built", await until(func() -> bool: return get_it.call(0) == Blocks.STONE))
		await _given(Blocks.PLANKS)
		main.inventory.take(Blocks.PLANKS, 1)
		w.set_block(mark(1).x, mark(1).y, mark(1).z, Blocks.PLANKS)
		await wait(0.5)
		w.set_block(mark(0).x, mark(0).y, mark(0).z, Blocks.AIR)
		await until(func() -> bool: return get_it.call(2) == Blocks.BEDROCK)
		w.set_block(mark(2).x, mark(2).y, mark(2).z, Blocks.AIR)
		check("what can't be is put back", await until(func() -> bool: return get_it.call(2) == Blocks.BEDROCK, 4.0) or Game.is_creative())
		var far := mark(1) + Vector3i(0, 0, -30)
		var was := w.get_block(far.x, 100, far.z)
		w.set_block(far.x, 100, far.z, Blocks.STONE)
		check("nor what's out of reach", await until(func() -> bool: return w.get_block(far.x, 100, far.z) == was, 4.0))
		check("nothing left waiting for an answer", main.company._pending.is_empty() and main.company._batches.is_empty(), "%d" % main.company._pending.size())

## the same land on both sides: each prints what it has round home, and the runner compares
func _part_look() -> void:
	await wait(6.0)
	var w: VoxelWorld = main.world
	await until(func() -> bool: return range(-4, 5).all(func(x: int) -> bool: return range(-4, 5).all(func(z: int) -> bool: return w.is_ready_at(home.x + x * 16, home.z + z * 16))), 30.0)
	var sum := {}
	for p: Vector2i in w.chunks:
		if w.chunks[p].stage == Chunk.Stage.READY and maxi(absi(p.x - (home.x >> 4)), absi(p.y - (home.z >> 4))) <= 4: sum[p] = Wire.print_of(w.chunks[p])
	var keys := sum.keys()
	keys.sort()
	say("LAND %d chunks, %d" % [keys.size(), hash(keys.map(func(k): return sum[k]))])
	say("CLOCK day %d, %.4f; storm %s" % [main.day, main.time_of_day, main.weather.storm.stage])

func _part_leave() -> void:
	if guest:
		main._leave()
		await wait(1.0)
	else: check("they have left", await until(func() -> bool: return main.company.friends.is_empty()))

## the host strikes poses three blocks off, and the guest takes a picture of each (needs a screen: pictures/together.png in its user folder)
const POSES := [[125, []], [Blocks.TORCH, ["sneak"]], [165, ["use"]], [223, ["use"]], [0, ["move_forward"]]]      # item, keys
func _part_pose() -> void:
	var pics: Array[Image] = []
	if guest:
		main.hud_hidden = true
		main.ui.visible = false
	else:
		for i in 4: main.inventory.armor[i] = Items.mk_stack(158 + i, 1)
		for i in POSES.size():
			main.inventory.slots[i] = Items.mk_stack(int(POSES[i][0]), 1) if POSES[i][0] > 0 else null
		main.inventory.slots[7] = Items.mk_stack(164, 20)
		main.inventory.changed()
	for i in POSES.size():
		var t0 := Time.get_ticks_msec()
		if not guest:
			main.interaction.selected = i
			main.player.yaw = -PI * 0.35
			for a: String in POSES[i][1]: Input.action_press(a)
		await wait(1.2)
		if guest:
			var f := friend()
			var off: Vector3 = f.eye_position() + Vector3(0, -0.35, 0) - main.player.eye_position()
			main.player.yaw = atan2(-off.x, -off.z)
			main.player.pitch = atan2(off.y, Vector2(off.x, off.z).length())
			await wait(0.2)
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			pics.append(im.get_region(Rect2i(im.get_width() / 2 - 130, 0, 260, im.get_height())))
		else: await wait(1.4)
		if not guest: for a: String in POSES[i][1]: Input.action_release(a)
		await wait(maxf(3.2 - (Time.get_ticks_msec() - t0) / 1000.0, 0.0))
	if guest:
		var all := Image.create(260 * pics.size(), pics[0].get_height(), false, pics[0].get_format())
		for i in pics.size(): all.blit_rect(pics[i], Rect2i(Vector2i.ZERO, pics[i].get_size()), Vector2i(260 * i, 0))
		all.save_png("user://together.png")
		say("picture in " + ProjectSettings.globalize_path("user://together.png"))

func _near_other(off: Vector3) -> Vector3: return friend().position + off

## a cow and a zombie: both see them, the guest strikes the one and is bitten by the other
func _part_mobs() -> void:
	var mm: MobManager = main.mobs
	var kind := func(t: String) -> Mob:
		for m in mm.mobs: if m.type == t and (m.body.pos.distance_to(main.player.position) < 9.0 if guest else m.has_meta("ours")): return m
		return null
	if not guest:
		mm.spawning = false
		mm.clear()
		main.time_of_day = 0.0
		main.player.creative = true
		for t: String in ["cow", "zombie"]:
			var m := mm.spawn(t, _near_other(Vector3(2.0 if t == "cow" else -5.0, 0.5, 0)))
			if m != null: m.set_meta("ours", true)
			else: check("room for a " + t, false)
		var cow: Mob = kind.call("cow")
		if cow == null: return
		cow.speed = 0.0
		check("the guest's blow lands here", await until(func() -> bool: return cow.hp < cow.max_hp, 15.0), "%.1f of %.1f" % [cow.hp, cow.max_hp])
		check("and kills it", await until(func() -> bool: return not is_instance_valid(cow) or not cow.alive(), 15.0))
		var z: Mob = kind.call("zombie")
		check("the zombie goes for the guest", z != null and mm.nearest(z.body.pos, true) == friend())
		await until(func() -> bool: return kind.call("zombie") == null, 30.0)
	else:
		await wait(1.0)
		check("I see the cow and the zombie", await until(func() -> bool: return kind.call("cow") != null and kind.call("zombie") != null))
		var cow: Mob = kind.call("cow")
		if cow == null: return
		main.survival.health = 20.0
		await _given(125)                         # (a sword)
		await wait(0.5)
		var far := cow.position.distance_to(main.player.position)
		check("the cow is near", far < 5.0, "%.1f" % far)
		for i in 12:
			if not is_instance_valid(cow) or not cow.alive(): break
			main.player.position = cow.position + Vector3(1.5, 0.1, 0)
			await wait(0.15)
			mm.hit(cow, 4.0, main.player.position, false)
			await wait(0.35)
		check("it falls here too", await until(func() -> bool: return not is_instance_valid(cow) or cow.dead > 0.0, 5.0))
		check("the zombie bites me", await until(func() -> bool: return main.survival.health < 20.0, 25.0), "%.1f" % main.survival.health)
		var z: Mob = kind.call("zombie")
		if z == null: return
		var moved := z.position
		await wait(1.0)
		say("the zombie went %.1f blocks, state %s, health %.0f of %.0f" % [z.position.distance_to(moved), z.state_name(), z.hp, z.max_hp])
		for i in 20:
			if not is_instance_valid(z) or not z.alive(): break
			mm.hit(z, 6.0, main.player.position, false)
			await wait(0.4)
		check("and the zombie falls", not is_instance_valid(z) or not z.alive())
		check("its body goes", await until(func() -> bool: return kind.call("zombie") == null, 20.0))

## what lies about, a chest and a furnace
func _part_goods() -> void:
	var inv: Inventory = main.inventory
	var id := 104                                # a diamond
	var chest := home + Vector3i(2, 0, 2)
	var oven := home + Vector3i(-2, 0, 2)
	var w: VoxelWorld = main.world
	if not guest:
		w.set_block(chest.x, chest.y, chest.z, Blocks.CHEST)
		w.set_block(oven.x, oven.y, oven.z, Blocks.FURNACE)
		main.block_entities.chest_at(chest).slots[0] = Items.mk_stack(id, 5)
		main.drops.spawn(Items.mk_stack(id, 3), _near_other(Vector3(1.0, 1.0, 0)), Vector3.ZERO, 0.0)
		check("the guest took it", await until(func() -> bool: return main.drops.drops.filter(func(d): return int(d.stack.id) == id).is_empty(), 40.0))
		check("and threw one", await until(func() -> bool: return not main.drops.drops.filter(func(d): return int(d.stack.id) == id and int(d.stack.count) == 1).is_empty() or inv.count(id) == 1, 40.0))
		check("they took two from the chest", await until(func() -> bool: return main.block_entities.chest_at(chest).slots[0] != null and int(main.block_entities.chest_at(chest).slots[0].count) == 3, 15.0))
		check("nobody else gets in meanwhile", main.interaction._taken(chest))
		check("and closed it", await until(func() -> bool: return main.block_entities.lent.is_empty(), 15.0))
		var f: Dictionary = main.block_entities.furnace_at(oven)
		check("the furnace they lit burns on here", await until(func() -> bool: return f.output != null and main.block_entities.lent.is_empty(), 40.0), str(f))
	else:
		main.interaction.lies = false
		inv.clear()
		await _given(int(Data.item_ids.SECOND_WIND))
		main.survival.damage(1000.0, "A test got you.", {"raw": true})
		check("my Second Wind holds", not main.survival.dead and absf(main.survival.health - 2.0) < 1.5, "%.1f" % main.survival.health)
		main.survival.health = 20.0
		check("I pick up what lies there", await until(func() -> bool: return inv.count(id) == 3, 40.0), "%d" % inv.count(id))
		await wait(1.0)
		if inv.take(id, 1).is_empty(): return
		Events.emit_event("drop_stack", {"stack": Items.mk_stack(id, 1)})
		await wait(1.0)
		main.interaction._interact("chest", chest)
		check("the chest opens", await until(func() -> bool: return not main.company.goods.mine.is_empty() and Game.state == Game.State.INVENTORY, 6.0))
		if main.company.goods.mine.is_empty(): return
		var c: Dictionary = main.company.goods.mine.data
		check("with what's in it", c.slots[0] != null and int(c.slots[0].count) == 5)
		c.slots[0].count = 3
		inv.add(id, 2)
		await wait(1.5)
		main.ui.close_container()
		await _given(Blocks.IRON_ORE, 2)
		await _given(int(Data.item_ids.COAL))
		main.interaction._interact("furnace", oven)
		check("the furnace opens", await until(func() -> bool: return not main.company.goods.mine.is_empty(), 6.0))
		if main.company.goods.mine.is_empty(): return
		var f: Dictionary = main.company.goods.mine.data
		inv.take(Blocks.IRON_ORE, 2)
		inv.take(int(Data.item_ids.COAL), 1)
		f.input = Items.mk_stack(Blocks.IRON_ORE, 2)
		f.fuel = Items.mk_stack(int(Data.item_ids.COAL), 1)
		await wait(2.0)
		check("it burns while I look", f.burn > 0.0, str(f))
		main.ui.close_container()
		check("and glows", await until(func() -> bool: return w.get_block(oven.x, oven.y, oven.z) == Blocks.FURNACE_LIT, 10.0))
		await wait(20.0)

## lightning into a tree, what burns there, a tree the guest cuts, words, and the night
func _part_sky() -> void:
	var w: VoxelWorld = main.world
	var said := []
	var hears := func(d: Dictionary) -> void: said.append([d.who, d.text])
	Events.on("chat", hears)
	var tree := home + Vector3i(6, 0, 6)
	var other := home + Vector3i(-6, 0, 6)
	var fire: Wildfire = main.weather.fire
	if not guest:
		for t: Vector3i in [tree, other]:
			w.set_block(t.x, t.y - 1, t.z, Blocks.GRASS)
			var cells: Dictionary = w.gen.tree_cells(WorldGen.T_OAK, t.x, t.y - 1, t.z)
			for q: Vector3i in cells: w.set_block(q.x, q.y, q.z, cells[q][0], cells[q][1])
			main.felling.trees.grown[t] = WorldGen.T_OAK
		await wait(2.0)
		main.weather._struck(main.weather.lightning.strike(Lightning.top(w, tree.x, tree.z)))
		check("the tree burns", fire.fires.size() > 5, "%d" % fire.fires.size())
		check("the other tree comes down", await until(func() -> bool: return not main.felling.down.is_empty(), 25.0))
		check("and is gone", await until(func() -> bool: return main.felling.down.is_empty() and w.get_block(other.x, other.y + 3, other.z) == Blocks.AIR, 20.0))
		check("the fire goes out", await until(func() -> bool: return fire.fires.is_empty(), 60.0))
		main.company.write("Good evening")
		check("I read theirs", await until(func() -> bool: return said.any(func(e: Array) -> bool: return e[0] == friend().called and e[1] == "Hello [b]there[/b]"), 10.0), str(said))
		main.time_of_day = 0.9
		var day: int = main.day
		await wait(3.0)
		main.company.to_bed()
		await wait(1.0)
		check("the night waits for both", main.day == day and not main._sleeping)
		check("and then goes by", await until(func() -> bool: return main.day == day + 1, 15.0), "day %d, %.3f" % [main.day, main.time_of_day])
	else:
		check("I see it burn", await until(func() -> bool: return fire.fires.size() > 5, 15.0), "%d" % fire.fires.size())
		main.player.position = Vector3(other) + Vector3(0.5, 0.05, -1.5)
		await wait(1.0)
		main.interaction.remove_block_at(other, true)
		check("the tree I cut falls here", await until(func() -> bool: return not main.felling.down.is_empty() and main.felling.down[0].state == 1, 10.0))
		check("and lies there", await until(func() -> bool: return main.felling.down.is_empty() and w.get_block(other.x, other.y + 3, other.z) == Blocks.AIR, 20.0))
		check("its logs are there", await until(func() -> bool: return main.drops.drops.any(func(d: Dictionary) -> bool: return int(d.stack.id) == Blocks.LOG) or main.inventory.count(Blocks.LOG) > 0, 10.0))
		check("the fire goes out here too", await until(func() -> bool: return fire.fires.is_empty(), 60.0))
		check("I read theirs", await until(func() -> bool: return said.any(func(e: Array) -> bool: return e[1] == "Good evening"), 10.0), str(said))
		main.company.write("Hello [b]there[/b]")
		check("it gets dark", await until(func() -> bool: return main.time_of_day > 0.85, 10.0))
		var day: int = main.day
		await wait(5.0)
		main.company.to_bed()
		check("morning", await until(func() -> bool: return main.day == day + 1 and main.time_of_day < 0.5, 15.0), "day %d, %.3f" % [main.day, main.time_of_day])
	Events.off("chat", hears)

## each reads and writes with their own chat filter: the host has it on all along, the guest turns it off
func _part_talk() -> void:
	var bad := ""
	for line in Marshalls.base64_to_utf8("".join(preload("res://net/names_list.gd").PACKED)).split("\n", false):
		if line.begins_with("A"): bad = line.substr(2); break
	var said := []
	var hears := func(d: Dictionary) -> void: said.append([d.who, d.text])
	Events.on("chat", hears)
	var got := func(start: String) -> String:
		for e: Array in said: if String(e[1]).begins_with(start): return e[1]
		return ""
	var before: Variant = Settings.get_value("chat_filter")
	Settings.set_value("chat_filter", not guest)
	await wait(2.0)
	await _all_ready("their own filters")
	main.company.write(("from the guest " if guest else "from the host ") + bad)
	for from: String in ["from the guest ", "from the host "]:
		await until(func() -> bool: return got.call(from) != "", 10.0)
		var plain: bool = guest and from == "from the guest "       # both wanted it so; the host's own line is starred by their filter
		check("%s: %s" % [from.strip_edges(), "as written" if plain else "with stars"], got.call(from) != "" and got.call(from).contains("*") != plain)
	Settings.set_value("chat_filter", before)
	Events.off("chat", hears)

## the host sends the guest off somewhere (their own feet couldn't)
func _send(to: Vector3) -> void:
	var v: Host.Visitor = main.company.visitors.values()[0]
	v.at = to
	v.put = 1
	if v.watch != null: v.watch.comes_in(to)      # (we sent them: they didn't go through anything)
	main.company.link.send(v.id, Wire.PUT_BACK, Wire.pack({"at": WorldSave.v3(to)}))
	await wait(1.0)
	var ready := await until(func() -> bool: return v.put == 0 and main.world.is_ready_at(floori(v.at.x), floori(v.at.z)), 40.0)
	check("they're there, %d blocks from me" % roundi(to.distance_to(main.player.position)), ready)
	await wait(3.0)

## what waits for somebody to come near, when only the guest does: a Barrow's guards, a named beast, the Mire Warden
func _part_far() -> void:
	var toasts := []
	var bars := []
	var hears := func(d: Dictionary) -> void: toasts.append(String(d.get("text", "")))
	var shows := func(d: Dictionary) -> void: bars.append(String(d.get("name", "")) if d.get("visible") == true else "")
	Events.on("toast", hears)
	Events.on("boss_bar", shows)
	var said := func(what: String) -> bool: return toasts.any(func(t: String) -> bool: return t.contains(what))
	var some := func(type: String) -> bool: return main.mobs.mobs.any(func(m: Mob) -> bool: return m.type == type and m.alive())
	var gen: WorldGen = main.world.gen
	var ss = gen.structures
	var h: Dictionary = ss.hollows.nearest(home.x, home.z, 4000.0)
	if not guest:
		main.mobs.spawning = false
		main.mobs.clear()
		main.time_of_day = 0.8
		var b: Dictionary = ss.barrows.nearest(home.x, home.z, 4000.0)
		var room := {}
		for i in b.floors[0].rooms.size():
			if room.is_empty() and not ss.barrows.guards(b, 0, i).is_empty(): room = b.floors[0].rooms[i]
		await _send(Vector3(room.cx + 0.5, float(b.floors[0].y) + 0.05, room.cz + 0.5))
		check("the Barrow's guards come for them", await until(func() -> bool: return main.mobs.mobs.any(func(m: Mob) -> bool: return m.barrow != ""), 15.0))
		await _all_ready("guards seen")
		var beasts: Array = []
		for far: float in [600.0, 1500.0, 3000.0]:
			if beasts.is_empty(): beasts = main.beasts.around(home.x, home.z, far)
		var r: Dictionary = beasts[0]
		main.time_of_day = 0.85
		await _send(Vector3(r.x + 14.5, main.beasts.ground(main.world, r.x + 14, r.z) if main.world.is_ready_at(r.x + 14, r.z) else gen.surface_height(r.x + 14, r.z) + 1.0, r.z + 0.5))
		check("%s (%s) is at home for them" % [main.beasts.title(r), r.type], await until(func() -> bool: return main.beasts.out.has(r.id), 30.0))
		await _all_ready("beast seen")
		var b2 = main.beasts.out.get(r.id)
		if b2 != null: main.beasts._put_away(r.id)
		var c := Hollows.chamber_centre(h)
		await _send(Vector3(c) + Vector3(4.5, 0.05, 0.5))
		check("the Warden wakes for them", await until(main.hollows.fighting, 20.0))
		await _all_ready("warden seen")
		check("it's still their fight", main.hollows.fighting())
		var boss: Mob = main.hollows._fight.boss if main.hollows.fighting() else null
		if boss != null:
			var f := friend()
			main.mobs.hit(boss, boss.hp * 10.0 + 1000.0, f.position, false)
			check("beaten", await until(func() -> bool: return not main.hollows.down.is_empty(), 20.0))
		await _all_ready("back again")
	else:
		await _all_ready("guards seen")
		check("I see the guards", await until(func() -> bool: return main.mobs.mobs.size() > 0, 5.0), str(main.mobs.mobs.map(func(m: Mob) -> String: return m.type)))
		await _all_ready("beast seen")
		var theirs: Array = main.mobs.mobs.filter(func(m: Mob) -> bool: return m is Beast)
		check("I see the beast", theirs.size() == 1, "%s, bar %s" % [theirs[0].rec.get("name", "?") if theirs.size() > 0 else "none", str(bars.slice(-1))])
		await until(func() -> bool: return some.call("warden"), 60.0)
		check("I see the Warden", some.call("warden"))
		check("and read that it wakes", await until(func() -> bool: return said.call("Warden wakes"), 5.0), str(toasts.slice(-3)))
		await wait(4.0)
		check("and its bar", bars.any(func(t: String) -> bool: return t.contains("Warden")), str(bars.slice(-2)))
		var hp: float = main.survival.health
		check("it goes for me", await until(func() -> bool: return main.survival.health < hp or main.survival.dead, 40.0), "%.1f, %d" % [main.survival.health, int(main.survival.dead)])
		await _all_ready("warden seen")
		check("and read that it's beaten", await until(func() -> bool: return said.call("water runs out"), 25.0), str(toasts.slice(-3)))
		check("this Hollow is clear here too", await until(func() -> bool: return main.hollows.down.has(HollowManager.key_of(h)), 5.0))
		await _all_ready("back again")
	Events.off("toast", hears)
	Events.off("boss_bar", shows)

func _come_in(to: String, as_name: String) -> String:
	var answer := [null]
	var at := to.split(":")
	main.join_friend(at[0], as_name, int(at[1]), func(why: String) -> void: answer[0] = why)
	await until(func() -> bool: return answer[0] != null, 30.0)
	if answer[0] == "": await until(func() -> bool: return Game.state == Game.State.PLAYING and main.company != null, 60.0)
	return str(answer[0])

## four in one world: everybody sees everybody and what each builds; one goes and comes back with what they had, where they were
func _part_crowd() -> void:
	var names := ["Alex", "Joe", "John", "Mike"]
	var w: VoxelWorld = main.world
	check("four of us", await until(func() -> bool: return main.company.friends.size() == 3 and main.company.friends.values().all(func(f: Friend) -> bool: return f.position_known), 90.0), str(main.company.friends.values().map(func(f: Friend) -> String: return f.called)))
	await wait(1.5)
	var h: Vector3 = main.player.position
	var close := INF
	for f: Friend in main.company.friends.values(): close = minf(close, f.position.distance_to(h))
	check("nobody stands inside me", close > 0.9, "%.1f blocks" % close)
	if guest:
		for f: Friend in main.company.friends.values(): if f.called == "Alex": h = f.position
	home = Vector3i(h.floor())
	var i := names.find(main.company.called)
	var spot := func(k: int) -> Vector3i: return home + Vector3i(k - 2, 4, 0)
	var p: Vector3i = spot.call(i)
	if guest:
		await _given(Blocks.PLANKS)
		main.inventory.take(Blocks.PLANKS, 1)
	w.set_block(p.x, p.y, p.z, Blocks.PLANKS)
	check("I see what each of us built", await until(func() -> bool: return range(4).all(func(k: int) -> bool: return w.get_block(spot.call(k).x, spot.call(k).y, spot.call(k).z) == Blocks.PLANKS)))
	await wait(4.0)                              # (the fifth knocks meanwhile)
	if main.company.called == "Mike":
		main.inventory.clear()
		await _given(104, 7)
		main.survival.health = 13.0
		var stood: Vector3 = main.player.position
		var to := asked("--join=").get_slice("@", 1)
		await wait(1.0)
		main._leave()
		await wait(2.0)
		say("back: '%s'" % await _come_in(to, "Mike"))
		await wait(1.0)
		if not check("I'm in again", main.player != null): return
		check("with what I had", main.inventory.count(104) == 7, "%d" % main.inventory.count(104))
		check("as hurt as I was", absf(main.survival.health - 13.0) < 1.6, "%.1f" % main.survival.health)
		check("where I was", main.player.position.distance_to(stood) < 1.5, "%.1f" % main.player.position.distance_to(stood))
		await until(func() -> bool: return main.company.friends.size() == 3, 20.0)
	else:
		check("Mike goes", await until(func() -> bool: return main.company.friends.size() == 2, 30.0))
		check("and is back", await until(func() -> bool: return main.company.friends.size() == 3, 60.0))
	check("four of us again", main.company.friends.size() == 3)
	await wait(4.0)

## through a portal together, both ways, and what there is to do over there
func _part_trip() -> void:
	var w: VoxelWorld = main.world
	var o := home + Vector3i(3, 0, -4)                 # the frame's inside, two wide and three high
	var inv: Inventory = main.inventory
	var toasts := []
	var hears := func(d: Dictionary) -> void: toasts.append(String(d.get("text", "")))
	Events.on("toast", hears)
	var said := func(what: String) -> bool: return toasts.any(func(t: String) -> bool: return t.contains(what))
	var some := func(type: String) -> Mob:
		for m in main.mobs.mobs: if m.type == type and m.alive(): return m
		return null
	var there := func(d: String) -> Callable: return func() -> bool: return main.dims.dim == d and not main.dims.traveling and Game.state == Game.State.PLAYING
	var in_it := func() -> Vector3: return Vector3(o) + Vector3(0.9 if guest else 0.4, 0.05, 0.5)
	main.mobs.spawning = false
	if not guest:
		main.mobs.clear()
		main.player.creative = false
		main.time_of_day = 0.4
		for x in range(-2, 4):
			for z in range(-3, 4):
				w.set_block(o.x + x, o.y - 1, o.z + z, Blocks.STONE)
				for y in range(0, 6): w.set_block(o.x + x, o.y + y, o.z + z, Blocks.AIR)
		for x in range(-1, 3):
			for y in range(-1, 4):
				if x in [-1, 2] or y in [-1, 3]: w.set_block(o.x + x, o.y + y, o.z, Dims.BASALT)
	else: inv.clear()
	await _all_ready("the frame")
	if guest:
		var striker := 0
		for id: int in Data.items: if Dims.portal_for_key(id) == Dims.EMBER_PORTAL: striker = id
		inv.clear()
		await _given(striker)
		main.interaction.selected = 0
		inv.changed()
		main.player.spawn_at(Vector3(o) + Vector3(0.9, 0.05, 2.0))
		await wait(1.0)
		var full: int = inv.slots[0].dur
		main.interaction.target = {"pos": Vector3i(o.x, o.y - 1, o.z), "id": Dims.BASALT, "normal": Vector3i(0, 1, 0)}
		main.dims.use_item(main.interaction, inv.slots[0])
		check("I light the portal", await until(func() -> bool: return Dims.is_portal(w.get_block(o.x, o.y + 1, o.z)), 10.0))
		check("and the key wears", await until(func() -> bool: return inv.slots[0] != null and int(inv.slots[0].dur) == full - 1, 5.0))
		main.player.spawn_at(in_it.call())
	else:
		check("they lit it", await until(func() -> bool: return Dims.is_portal(w.get_block(o.x, o.y + 1, o.z)), 15.0))
		main.player.spawn_at(Vector3(home) + Vector3(-7.5, 0.05, 0.5))
	check("it says who is missing", await until(func() -> bool: return said.call("Still missing: Alex"), 15.0), str(toasts.slice(-2)))
	check("and waits", main.dims.dim == Dims.OVER)
	if not guest: main.player.spawn_at(in_it.call() + Vector3(0, 0, 1.4))
	check("it takes us both", await until(there.call(Dims.EMBER), 60.0), main.dims.dim)
	if main.dims.dim != Dims.EMBER: return
	main.mobs.spawning = false
	if not guest: main.mobs.clear()
	await _all_ready("the Emberdeep")
	var here := func() -> bool: return friend() != null and friend().position_known and not friend().dead and friend().position.distance_to(main.player.position) < 8.0
	check("we're side by side", await until(here, 20.0), "%.1f blocks" % friend().position.distance_to(main.player.position))
	await wait(1.0)
	home = Vector3i((friend().position if guest else main.player.position).floor())
	await _part_build()
	await _all_ready("the effigy")
	var hp: float = main.survival.health
	if guest:
		inv.clear()
		await _given(Dimensions.effigy())
		main.interaction.selected = 0
		inv.changed()
		await wait(0.6)
		main.dims.use_effigy(main.interaction)
		check("the effigy is used up", await until(func() -> bool: return inv.slots[0] == null or said.call("no open room"), 10.0), str(toasts.slice(-2)))
	else:
		await wait(4.0)
		if some.call("tyrant") == null:
			say("(no room there: called him myself)")
			main.dims.spawn_boss("tyrant", Vector3(home) + Vector3(4.5, 3.0, 4.5))
	check("the Tyrant comes", await until(func() -> bool: return some.call("tyrant") != null, 20.0))
	check("and I read it", await until(func() -> bool: return said.call("awakens"), 5.0))
	var boss: Mob = some.call("tyrant")
	if guest:
		check("I see what he throws", await until(func() -> bool: return main.mobs.arrows.any(func(a: Arrow) -> bool: return a is Bolt), 30.0))
		var many := 0
		for i in 80:
			many = maxi(many, main.mobs.arrows.filter(func(a: Arrow) -> bool: return a is Bolt).size())
			await wait(0.1)
		check("and it goes out again", many in [1, 2, 3], "%d in the air at most" % many)
		check("he hurts me", await until(func() -> bool: return main.survival.health < hp or main.survival.dead, 60.0), "%.1f" % main.survival.health)
		if not main.survival.dead: main.survival.damage(1000.0, "A test got you.", {"raw": true})
		await wait(1.0)
		say(main.survival.wake_text())
		Events.emit_event("respawn_requested", {})
		check("I get up where we came in", await until(func() -> bool: return Game.state == Game.State.PLAYING and main.dims.dim == Dims.EMBER and main.player.position.distance_to(main.dims.landing) < 3.0, 10.0))
		await wait(1.5)
		check("and may stay there", main.player.position.distance_to(main.dims.landing) < 6.0)
	else: main.survival.health = 20.0
	await _all_ready("his end")
	if not guest and boss != null and is_instance_valid(boss):
		main.mobs.turn(friend())
		main.mobs.hit(boss, 100000.0, friend().position, true)
		for i in 5: if is_instance_valid(boss) and boss.alive(): main.mobs.hit(boss, 100000.0, friend().position, true)
		main.mobs.turn(main.mobs.you)
	check("he has fallen", await until(func() -> bool: return said.call("has fallen"), 10.0), str(toasts.slice(-3)))
	await _part_look()
	if not guest: main.mobs.clear()
	# back the way we came: the portal by which we stand
	await _all_ready("the way back")
	var gate := Portals.find_near(w, floori(main.dims.landing.x), floori(main.dims.landing.z), Dims.EMBER_PORTAL, 24)
	check("our portal is here", not gate.is_empty())
	if not gate.is_empty():
		if main.survival.dead: Events.emit_event("respawn_requested", {})
		main.player.spawn_at(Vector3(gate.pos) + Vector3(0.5, 0.05, 0.5))
	check("and takes us home", await until(there.call(Dims.OVER), 60.0), "%s %s" % [main.dims.dim, str(toasts.slice(-2))])
	if not guest: main.mobs.clear()
	await _all_ready("home")
	check("side by side again", await until(here, 20.0), "%.1f blocks" % friend().position.distance_to(main.player.position))
	home = Vector3i((friend().position if guest else main.player.position).floor())
	Events.off("toast", hears)

## all of us to the Emberdeep, before another part is played there
func _part_go() -> void:
	await until(func() -> bool: return main.company.friends.size() == 3 and main.company.friends.values().all(func(f: Friend) -> bool: return f.position_known), 90.0)
	await wait(2.0)
	if not guest: main.dims.travel(Dims.EMBER)
	check("we're in the Emberdeep", await until(func() -> bool: return main.dims.dim == Dims.EMBER and not main.dims.traveling and Game.state == Game.State.PLAYING, 90.0))
	main.mobs.spawning = false
	if not guest: main.mobs.clear()
	await until(func() -> bool: return main.company.friends.values().all(func(f: Friend) -> bool: return f.position_known and not f.dead), 60.0)

## a picture from each side, over there with its boss (needs a screen: together.png in the user folder): --there=ember or sky
func _part_there() -> void:
	var to := Dims.SKY if asked("--there=") == "sky" else Dims.EMBER
	if not guest: main.dims.travel(to)
	await until(func() -> bool: return main.dims.dim != Dims.OVER and not main.dims.traveling and Game.state == Game.State.PLAYING, 120.0)
	main.mobs.spawning = false
	await until(func() -> bool: return friend() != null and friend().position_known and not friend().dead, 60.0)
	main.player.creative = true
	main.ui.visible = not guest or asked("--there=") != ""
	if not guest:
		main.mobs.clear()
		main.dims.bosses_beaten()["wyrm"] = true
		var at: Vector3 = main.player.position + main.player.look_dir() * 9.0
		main.dims.spawn_boss("wyrm" if to == Dims.SKY else "tyrant", at + (Vector3(18, 16, 0) if to == Dims.SKY else Vector3(0, 2, 0)))
	var boss := func() -> Mob:
		for m in main.mobs.mobs: if m.def.get("boss", false) and m.alive(): return m
		return null
	check("the boss is there", await until(func() -> bool: return boss.call() != null, 40.0))
	for i in 12:
		var m: Mob = boss.call()
		if m != null:
			var off: Vector3 = m.position + Vector3(0, 1.5, 0) - main.player.eye_position()
			var side: Vector3 = friend().position + Vector3(0, 1, 0) - main.player.eye_position()
			off = off.normalized() + side.normalized() * 0.5 if off.dot(side) > 0.0 else off
			main.player.yaw = atan2(-off.x, -off.z)
			main.player.pitch = atan2(off.y, Vector2(off.x, off.z).length())
		await wait(0.1)
	if DisplayServer.get_name() == "headless":
		await wait(8.0)
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://together.png")
	say("picture in " + ProjectSettings.globalize_path("user://together.png"))
	await wait(6.0)

## the Skyreach: the Wyrm comes for a guest too; who falls off, or goes and comes back, is with the others again
func _part_reach() -> void:
	var toasts := []
	var hears := func(d: Dictionary) -> void: toasts.append(String(d.get("text", "")))
	Events.on("toast", hears)
	var said := func(what: String) -> bool: return toasts.any(func(t: String) -> bool: return t.contains(what))
	var over_there := func() -> bool: return main.dims != null and main.dims.dim == Dims.SKY and not main.dims.traveling and Game.state == Game.State.PLAYING
	var wyrm := func() -> Mob:
		for m in main.mobs.mobs: if m.type == "wyrm" and m.alive(): return m
		return null
	if not guest:
		main.mobs.spawning = false
		main.player.creative = false
		main.dims.travel(Dims.SKY)
	check("we're in the Skyreach", await until(over_there, 60.0), main.dims.dim)
	if main.dims.dim != Dims.SKY: return
	main.mobs.spawning = false
	await _all_ready("the Skyreach")
	var here := func() -> bool: return friend() != null and friend().position_known and not friend().dead and friend().position.distance_to(main.player.position) < 8.0
	check("side by side", await until(here, 20.0))
	home = Vector3i((friend().position if guest else main.player.position).floor())
	if not guest:
		main.dims._maybe_wyrm()
	check("the Wyrm is there", await until(func() -> bool: return wyrm.call() != null, 20.0), "%s, %d blocks from the middle" % [main.mobs.mobs.map(func(m: Mob) -> String: return m.type), roundi(Vector2(main.player.position.x, main.player.position.z).length())])
	var w: Mob = wyrm.call()
	if w != null:
		var worst := 0.0
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 8000 and is_instance_valid(w):
			var prev: Vector3 = w.position + Vector3(0, 0.8, 0)
			for s: Vector3 in w.segs:
				if s.distance_to(prev) > maxf(worst, 3.0): say("GAP at %d ms: %s to %s; head %s (body %s, before %s), %s, trail %s, word %s" % [Time.get_ticks_msec() - t0, prev, s, w.position, w.body.pos, w._prev, w.boss_state, w.trail.slice(0, 3), w._word])
				worst = maxf(worst, s.distance_to(prev))
				prev = s
			await get_tree().process_frame
		check("its body hangs together", worst < 3.0 and worst > 0.5, "widest gap %.1f" % worst)
		if not guest: main.mobs.remove(w)
	if not guest: main.dims.bosses_beaten()["wyrm"] = true
	# over the edge
	await _all_ready("the edge")
	if guest:
		main.inventory.clear()
		await _given(104, 3)
		main.player.position = Vector3(main.player.position.x, -13.0, main.player.position.z)
		check("the void has me", await until(func() -> bool: return main.survival.dead, 10.0))
		Events.emit_event("respawn_requested", {})
		check("I'm back on the island", await until(func() -> bool: return Game.state == Game.State.PLAYING and main.player.position.distance_to(main.dims.landing) < 3.0, 10.0))
		# up again the moment they fall, over and over: the host has to have heard each time that they were down
		var stayed := 0
		for i in 6:
			await wait(0.6)
			if main.player.position.distance_to(main.dims.landing) < 6.0 and not main.survival.dead: stayed += 1
			if i == 5: break
			main.player.position = Vector3(main.player.position.x, -13.0, main.player.position.z)
			await until(func() -> bool: return main.survival.dead, 10.0)
			Events.emit_event("respawn_requested", {})
		check("and stay there", stayed == 6, "%d of 6 times; %s" % [stayed, main.player.position])
	await _all_ready("the host's turn")
	if not guest:
		main.survival.damage(1000.0, "A test got you.", {"raw": true})
		await wait(1.0)
		Events.emit_event("respawn_requested", {})
		check("I get up here too", await until(over_there, 10.0) and main.player.position.distance_to(main.dims.landing) < 3.0)
	await _all_ready("in and out")
	if guest:
		var to := asked("--join=").get_slice("@", 1)
		main.inventory.clear()
		await _given(104, 7)
		await wait(1.0)
		main._leave()
		await wait(2.0)
		check("I come back into the Skyreach", await _come_in(to, "Mike") == "" and over_there.call(), main.dims.dim if main.dims != null else "nowhere")
		await wait(1.0)
		check("where I was, with what I had", main.inventory.count(104) == 7 and main.player.position.distance_to(main.dims.landing) < 8.0)
		main._leave()
		await wait(12.0)
		check("I come in while they're home", await _come_in(to, "Mike") == "" and main.dims.dim == Dims.OVER, main.dims.dim if main.dims != null else "nowhere")
		await wait(1.0)
		check("with what I had", main.inventory.count(104) == 7)
	else:
		check("they go", await until(func() -> bool: return friend() == null, 20.0))
		check("and come", await until(func() -> bool: return friend() != null, 60.0))
		check("and go", await until(func() -> bool: return friend() == null, 30.0))
		await wait(1.0)
		main.survival.damage(1000.0, "A test got you.", {"raw": true})
		say(main.survival.wake_text())
		await wait(0.5)
		Events.emit_event("respawn_requested", {})
		check("alone I get up at home", await until(func() -> bool: return main.dims.dim == Dims.OVER and not main.dims.traveling and Game.state == Game.State.PLAYING, 30.0))
		check("they come again", await until(func() -> bool: return friend() != null, 60.0))
	await _all_ready("after the Skyreach")
	check("side by side again", await until(here, 20.0))
	home = Vector3i((friend().position if guest else main.player.position).floor())
	Events.off("toast", hears)

func _part_leaveall() -> void:
	if guest: main._leave()
	else: check("they have left", await until(func() -> bool: return main.company.friends.is_empty(), 30.0))
	await wait(1.0)

## what a guest sees of creatures and a falling tree (needs a screen: together.png in its user folder)
func _part_sight() -> void:
	var w: VoxelWorld = main.world
	var tree := home + Vector3i(0, 0, -9)
	if not guest:
		main.time_of_day = 0.45
		main.mobs.spawning = false
		main.mobs.clear()
		main.player.creative = true
		for z in range(-14, 3):
			for x in range(-8, 9):
				w.set_block(home.x + x, home.y - 1, home.z + z, Blocks.GRASS)
				for y in range(0, 12): w.set_block(home.x + x, home.y + y, home.z + z, Blocks.AIR)
		var cells: Dictionary = w.gen.tree_cells(WorldGen.T_OAK, tree.x, tree.y - 1, tree.z)
		for q: Vector3i in cells: w.set_block(q.x, q.y, q.z, cells[q][0], cells[q][1])
		main.felling.trees.grown[tree] = WorldGen.T_OAK
		main.player.spawn_at(Vector3(home) + Vector3(6.5, 0.05, -6.5))
		var x := -5.0
		for t: String in ["cow", "sheep", "spider", "slime"]:
			main.mobs.spawn(t, Vector3(home) + Vector3(x, 0.1, -6.0))
			x += 2.6
		main.drops.spawn(Items.mk_stack(104, 3), Vector3(home) + Vector3(0.5, 1.0, -3.0), Vector3.ZERO, 0.0)
		await wait(5.0)
		w.set_block(tree.x, tree.y, tree.z, Blocks.AIR)
		main.felling.cut(tree, Blocks.LOG, 0, Vector3(tree) + Vector3(3, 0, 1))
		await wait(9.0)
		return
	main.player.spawn_at(Vector3(home) + Vector3(0.5, 0.05, 1.0))
	main.player.creative = true
	main.player.yaw = 0.0
	main.player.pitch = -0.05
	var pics: Array[Image] = []
	for s: float in [4.0, 1.9, 0.9, 1.4]:
		await wait(s)
		await RenderingServer.frame_post_draw
		pics.append(get_viewport().get_texture().get_image())
	var size := pics[0].get_size()
	var all := Image.create(size.x * 2, size.y * 2, false, pics[0].get_format())
	for i in 4: all.blit_rect(pics[i], Rect2i(Vector2i.ZERO, size), Vector2i(size.x * (i % 2), size.y * (i / 2)))
	all.save_png("user://together.png")
	say("%d creatures here: %s" % [main.mobs.mobs.size(), main.mobs.mobs.map(func(m: Mob) -> String: return m.type)])
	await wait(3.0)

## so many minutes in one world, unhurried: debug/afternoon.gd
func _part_casual() -> void:
	var a := Afternoon.new(self)
	if asked("--minutes=") != "": a.minutes = float(asked("--minutes="))
	a.plan = asked("--plan=").split(",", false)
	a.orders = asked("--orders=")
	a.talk = asked("--talk=")
	for l in asked("--says=").split("|", false): a.own.append(l.strip_edges())
	add_child(a)
	await a.play()
	wrong += a.stat["jumped back"]
	a.queue_free()

## the flintlock (docs/design/FLINTLOCK.md): each shoots and loads while the other watches, then a zombie loses the guest in their smoke
func _part_flint() -> void:
	Weapons.dice = 1.0
	var w: VoxelWorld = main.world
	main.player.creative = not guest
	if not guest:
		main.time_of_day = 0.9
		main.mobs.spawning = false
		main.mobs.clear()
		for z in range(-16, 14):
			for x in range(-9, 10):
				w.set_block(home.x + x, home.y - 1, home.z + z, Blocks.STONE)
				for y in range(0, 6): w.set_block(home.x + x, home.y + y, home.z + z, Blocks.AIR)
	await wait(4.0)
	main.inventory.clear()
	if guest:                                     # (into the first slots: two of them, then the rounds)
		for i in 2: await _given(int(Data.item_ids.FLINTLOCK))
		await _given(int(Data.item_ids.ROUNDS), 20)
	else:
		for i in 2: main.inventory.slots[i] = Items.mk_stack(int(Data.item_ids.FLINTLOCK), 1)
		main.inventory.add(int(Data.item_ids.ROUNDS), 20)
	main.player.spawn_at(Vector3(home) + Vector3(1.5 if guest else -1.5, 0.05, 0.5))
	main.player.yaw = 0.0
	main.player.pitch = 0.0
	main.player.flying = false
	for turn in ["host", "guest"]:
		await _all_ready("flint " + turn)
		if guest == (turn == "guest"): await _flint_shoot()
		else: await _flint_watch()
	await _all_ready("flint zombie")
	if guest: await _flint_flee()
	else: await _flint_fooled()
	await _all_ready("flint end")
	Weapons.dice = -1.0

func _flint_ready(slot: int) -> Dictionary:
	var s: Dictionary = main.inventory.slots[slot]
	if Guns.rounds_in(s) == 0: main.inventory.take(int(Data.item_ids.ROUNDS), 1)      # (loaded at once, but not out of nothing)
	s.mag = 1
	s.erase("step")
	main.interaction.select(slot)
	main.inventory.changed()
	return s

func _flint_shoot() -> void:
	var g: Weapons = main.weapons
	var s := _flint_ready(0)
	await wait(1.5)
	g._trigger = true
	check("my shot goes off", await until(func() -> bool: return Guns.mag_of(s) == 0, 2.0))
	await wait(0.6)
	g.start_reload()
	check("I break off with the powder in", await until(func() -> bool: return Guns.step_of(s) == 2, 6.0))
	g.strike()
	await wait(1.5)
	var t0 := Time.get_ticks_msec()
	g.start_reload()
	check("and load the rest", await until(func() -> bool: return Guns.mag_of(s) == 1, 8.0), "%d ms" % (Time.get_ticks_msec() - t0))
	await wait(2.0)

func _flint_watch() -> void:
	var f := friend()
	var heard_ := {}
	var on := func(d: Dictionary) -> void:
		var n := String(d.name)
		if n.contains("flint"): heard_[n] = heard_.get(n, 0) + 1
	Events.on("sfx", on)
	var acts := []
	var seen := {"rod": 0.0, "shots": 0, "flash": false, "banks": 0, "off": 99.0, "drawn": false, "back": 0, "rounds": []}
	var before := f._hands.shots if f._hands != null else 0
	var far := 0.0
	await until(func() -> bool:
		if f._hands == null: return false
		if f._act != "" and (acts.is_empty() or acts[-1] != f._act): acts.append(f._act)
		if f._act != "" and acts[-1] == f._act and f._far < far - 0.05: seen.back += 1
		far = f._far if f._act != "" else 0.0
		seen.rod = maxf(seen.rod, float(f._hands._now.rod))
		seen.shots = f._hands.shots - before
		seen.flash = seen.flash or f._flash.visible
		if seen.rounds.is_empty() or seen.rounds[-1] != f.now.rounds: seen.rounds.append(f.now.rounds)
		var k: SmokeBanks = main.mobs.smoke
		seen.banks = maxi(seen.banks, k.banks.size())
		seen.drawn = seen.drawn or k.visible
		if not k.banks.is_empty(): seen.off = minf(seen.off, k.banks[0].at.distance_to(f.position + Vector3(0, Player.EYE, 0)))
		return false, 11.5)
	Events.off("sfx", on)
	check("I see their shot, once", seen.shots == 1, "%d, muzzle flash %s" % [seen.shots, seen.flash])
	check("and one bank of smoke by them", seen.banks == 1 and seen.off < 1.6, "%d, %.1f blocks from their eye, drawn %s" % [seen.banks, seen.off, seen.drawn])
	check("their hands do it all in order", acts == ["half", "powder", "ram", "prime", "cock"] or acts == ["half", "powder", "ram", "ram", "prime", "cock"], str(acts))
	check("the rod comes out", seen.rod > 2.0, "%.2f" % seen.rod)
	check("no movement runs backwards", seen.back <= 1, "%d times" % seen.back)
	say("rounds seen in it %s; heard %s" % [seen.rounds, heard_])
	var loading: int = ["flint_half", "flint_powder", "flint_rod", "flint_ram", "flint_rod_in", "flint_prime", "flint_lid", "flint_cock"].filter(func(n: String) -> bool: return heard_.has(n)).size()
	check("I hear the shot once and the loading", heard_.get("gun_flintlock", 0) == 1 and loading >= 6, "%d of its 8 noises" % loading)      # (a bad line loses one now and then)

func _flint_fooled() -> void:
	var mm: MobManager = main.mobs
	main.player.spawn_at(Vector3(home) + Vector3(-7.5, 0.05, 10.0))
	for round_ in 3:
		await _all_ready("flint z%d" % round_)
		mm.clear()
		mm.smoke.clear()
		await wait(0.6)
		var f := friend()
		var at := f.position
		var m := mm.spawn("zombie", at + Vector3(0, 0, -9))
		if m == null:
			check("room for a zombie", false)
			return
		m.hp = 200.0
		m.max_hp = 200.0
		check("the zombie sees the guest", await until(func() -> bool: return m.sees, 8.0))
		check("their ball lands here", await until(func() -> bool: return m.hp < 200.0, 12.0), "%.0f" % (200.0 - m.hp))
		var t0 := Time.get_ticks_msec()
		check("the smoke stands here", mm.smoke.banks.size() == 1, "%d" % mm.smoke.banks.size())
		if round_ < 2: check("and it loses them", await until(func() -> bool: return m.fooled and not m.sees, 1.0), "after %d ms; it goes %.1f blocks from where they shot" % [Time.get_ticks_msec() - t0, m.lost_at.distance_to(at)])
		var got := [0.0, 99.0, 0]
		if round_ == 2:
			await wait(1.7)
			var by_second := mm.smoke.banks.filter(func(b) -> bool: return b.at.x > at.x + 2.0).size()
			check("the second pistol's smoke hides them too", by_second == 1, "%d banks here, %d of them its own; the zombie sees them: %s" % [mm.smoke.banks.size(), by_second, m.sees])
		await until(func() -> bool:
			got[0] = maxf(got[0], f.position.distance_to(at))
			got[1] = minf(got[1], Vector2(m.body.pos.x - at.x, m.body.pos.z - at.z).length())
			got[2] = Time.get_ticks_msec() - t0
			return not m.fooled, 9.0)
		say("  round %d: the guest went %.1f blocks; the zombie came within %.1f of the old place; found or gave up after %d ms: sees %s, angry %.1f, now %.1f from them" % [round_, got[0], got[1], got[2], m.sees, m.angry, m.body.pos.distance_to(f.position)])
		await _all_ready("flint y%d" % round_)

func _flint_flee() -> void:
	var g: Weapons = main.weapons
	for round_ in 3:
		g.strike()
		main.player.spawn_at(Vector3(home) + Vector3(0.5, 0.05, 4.5))
		main.player.yaw = 0.0
		main.player.pitch = 0.0
		main.survival.health = 20.0
		var s := _flint_ready(0)
		await wait(1.2)
		await _all_ready("flint z%d" % round_)
		await wait(1.1)      # (the one before is cleared away by then)
		var here := [null]
		check("I see the zombie", await until(func() -> bool:
			for m: Mob in main.mobs.mobs: if m.type == "zombie" and m.alive(): here[0] = m
			return here[0] != null and here[0].body.pos.distance_to(main.player.position) < 8.0, 8.0))
		var z: Mob = here[0]
		if z == null: return
		var to: Vector3 = z.position + Vector3(0, z.body.height * 0.5, 0) - main.player.eye_position()
		main.player.yaw = atan2(-to.x, -to.z)
		main.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		g.cd = 0.0
		g._trigger = true
		check("I shoot", await until(func() -> bool: return Guns.mag_of(s) == 0, 2.0))
		var health: float = main.survival.health
		var t0 := Time.get_ticks_msec()
		# aside and back from it, as a player would, loading on the way
		if round_ == 2:
			# the second pistol right after the first, from beside the smoke: does the host get that smoke too?
			var s2 := _flint_ready(1)
			main.player.spawn_at(main.player.position + Vector3(4.0, 0, 0))
			await until(func() -> bool: return g.cd <= 0.0, 2.0)
			g._trigger = true
			check("the second goes off", await until(func() -> bool: return Guns.mag_of(s2) == 0, 2.0), "%d ms after the first" % (Time.get_ticks_msec() - t0))
			await wait(0.3)
			say("  %d banks of smoke here" % main.mobs.smoke.banks.size())
		else: Input.action_press("move_back" if round_ == 0 else "move_left")
		g.start_reload()
		await wait(1.6)
		for a in ["move_left", "move_back"]: Input.action_release(a)
		await _all_ready("flint y%d" % round_)
		say("  round %d: health %.0f to %.0f; loading at step %d, %d in it" % [round_, health, main.survival.health, Guns.step_of(s), Guns.mag_of(s)])

## what an honest guest may see, and the count mustn't mind: the bag is told while a round is in the air, and a charm turns a blow aside
func _part_honest() -> void:
	var mm: MobManager = main.mobs
	mm.spawning = false
	main.player.creative = not guest
	var gun: int = preload("res://world/journal.gd").item_id("SIDEARM")
	var rounds: int = Guns.ammo_id({"id": gun})
	if not guest:
		mm.clear()
		main.time_of_day = 0.0
		var at := Vector3i(friend().position.floor())
		for z in range(-34, 2):
			for x in range(-2, 3):
				main.world.set_block(at.x + x, at.y - 1, at.z + z, Blocks.STONE)
				for y in 5: main.world.set_block(at.x + x, at.y + y, at.z + z, Blocks.AIR)
		await wait(2.0)
		for i in 2:
			await _all_ready("shot %d" % i)
			var z := mm.spawn("zombie", friend().position + Vector3(0, 0.1, -32.0))
			z.speed = 0.0; z.max_hp = 100.0; z.hp = 100.0
			await until(func() -> bool: return z.hp < 100.0, 8.0)
			check("their round lands (%s)" % ("the last one they have" if i == 0 else "20 more in the bag"), z.hp < 100.0, "%.0f" % (100.0 - z.hp))
			await wait(1.0)
			mm.clear()
		await _all_ready("the wind")
		friend().hurt({"amount": 18.0, "cause": "Many small ones got you.", "raw": true})
		await wait(1.0)
		friend().hurt({"amount": 13.5, "cause": "The Void Wyrm got you."})      # (its blow on hard)
		await wait(7.0)
		check("they're still here", main.company.visitors.values().any(func(w: Host.Visitor) -> bool: return w.in_world))
		for n: String in main.company.notes: say("  NOTE " + n)
		return
	Weapons.dice = 1.0
	main.inventory.clear()
	await _given(gun)
	for i in 2:
		var g: Weapons = main.weapons
		for k in 36: if main.inventory.slots[k] != null and int(main.inventory.slots[k].id) == gun: main.interaction.selected = k; main.inventory.slots[k].mag = 0
		main.inventory.changed()
		main.company.tell_things()
		await wait(0.5)
		await _given(rounds, 1 if i == 0 else 21)
		if i == 1: main.inventory.take(rounds, 9)
		main.company.tell_things()
		g.start_reload()
		check("it's loaded", await until(func() -> bool: return Guns.mag_of(g.held()) > 0 and g.reload <= 0.0, 6.0), "%d in it, %d in the bag" % [Guns.mag_of(g.held()), main.inventory.count(rounds)])
		main.company.tell_things()
		await _all_ready("shot %d" % i)
		check("I see it", await until(func() -> bool: return mm.mobs.size() > 0, 10.0))
		await wait(1.0)
		var had: int = main.inventory.count(rounds) + Guns.mag_of(g.held()) - 1
		var z: Mob = mm.mobs[0]
		var to: Vector3 = z.position + Vector3(0, z.body.height * 0.5, 0) - main.player.eye_position()
		main.player.yaw = atan2(-to.x, -to.z)
		main.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await wait(0.3)
		Input.action_release("attack")
		g._trigger = true
		check("I shoot", await until(func() -> bool: return main.inventory.count(rounds) + Guns.mag_of(g.held()) == had, 3.0))
		main.company.tell_things()                 # (every 6 s anyway, and whenever a chest is shut)
		await wait(2.0)
		main.company.tell_things()
		await wait(1.0)
		check("nothing of mine is taken", main.inventory.count(rounds) + Guns.mag_of(g.held()) == had, "%d of %d" % [main.inventory.count(rounds) + Guns.mag_of(g.held()), had])
	await _given(203)
	main.survival.health = 20.0
	main.company.tell_things()
	await _all_ready("the wind")
	await wait(2.0)
	check("my Second Wind held", main.survival.health > 0.0, "health %.0f" % main.survival.health)
	await wait(7.0)
	check("I'm still in the world", main.company != null and main.company.link.on and Game.state == Game.State.PLAYING)

## a repeater fired at something far off, magazine after magazine, while the bag is told every few seconds as ever: every round that
## left the bag is paid once, nothing is taken, and what the guest sees land lands with the host
func _part_volley() -> void:
	const FAR_OFF := 44
	const MAGS := 5
	var mm: MobManager = main.mobs
	mm.spawning = false
	main.player.creative = not guest
	var gun: int = preload("res://world/journal.gd").item_id("REPEATER")
	var ammo: int = Guns.ammo_id({"id": gun})
	if not guest:
		mm.clear()
		main.time_of_day = 0.0
		var at := Vector3i(friend().position.floor())
		for z in range(-FAR_OFF - 3, 2):
			for x in range(-3, 4):
				main.world.set_block(at.x + x, at.y - 1, at.z + z, Blocks.STONE)
				for y in 6: main.world.set_block(at.x + x, at.y + y, at.z + z, Blocks.AIR)
		main.player.position = Vector3(at) + Vector3(3.5, 0.1, 1.5)
		await wait(2.0)
		await _all_ready("the volley")
		var z := mm.spawn("zombie", Vector3(at) + Vector3(0.5, 0.1, -FAR_OFF))
		z.max_hp = 9000.0; z.hp = 9000.0
		while not _ready_for.has("Mikethe count"):
			if is_instance_valid(z): z.speed = 0.0; z.body.pos = Vector3(at) + Vector3(0.5, 0.1, -FAR_OFF); z.body.vel = Vector3.ZERO
			await get_tree().process_frame
		say("  it is %s" % ["gone" if not is_instance_valid(z) else "there with %.0f less, %.0f blocks from them" % [9000.0 - z.hp, z.body.pos.distance_to(friend().position)]])
		await _all_ready("the count")
		var bad: Array = Array(main.company.notes).filter(func(n: String) -> bool: return n.contains("strikes") or n.contains("nobody knows"))
		check("nobody is accused", bad.is_empty(), "%d times%s" % [bad.size(), "" if bad.is_empty() else ", as: " + bad[0]])
		mm.clear()
		return
	Weapons.dice = 1.0
	main.inventory.clear()
	await _given(gun)
	for i in 3:
		await wait(2.0)                    # (what's written is counted too)
		await _given(ammo, 50)
	var g: Weapons = main.weapons
	for k in 36: if main.inventory.slots[k] != null and int(main.inventory.slots[k].id) == gun: main.interaction.selected = k
	var all := func() -> int: return main.inventory.count(ammo) + (Guns.mag_of(g.held()) if Guns.is_gun(g.held()) else 0)
	var landed := [0.0]
	await _all_ready("the volley")
	check("I see it", await until(func() -> bool: return mm.mobs.size() > 0, 15.0))
	await wait(1.0)
	say("  %s, %s" % [mm.mobs.map(func(m: Mob) -> String: return m.type), main.player.position])
	var had: int = all.call()
	var shots0: int = g.shots
	var least := 0
	for m in MAGS:
		await until(func() -> bool: return Guns.mag_of(g.held()) > 0 and g.reload <= 0.0, 8.0)
		var t0 := Time.get_ticks_msec()
		Input.action_press("attack")
		while Guns.mag_of(g.held()) > 0 and Time.get_ticks_msec() - t0 < 9000:
			if mm.mobs.is_empty(): break
			var z: Mob = mm.mobs[0]
			var to: Vector3 = z.position + Vector3(0, z.body.height * 0.5, 0) - main.player.eye_position()
			main.player.yaw = atan2(-to.x, -to.z)
			main.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
			await get_tree().process_frame
		Input.action_release("attack")
		await wait(0.3)
		if Guns.mag_of(g.held()) == 0 and main.inventory.count(ammo) > 0: g.start_reload()
	await wait(7.0)
	var gone: int = had - all.call()
	check("only what I shot is gone", gone == g.shots - shots0, "%d shot, %d gone, %d left" % [g.shots - shots0, gone, all.call()])
	await _all_ready("the count")

## a flintlock at arm's length: its ball lands in the moment it goes off. Each is paid once, and nobody is accused
func _part_close() -> void:
	var mm: MobManager = main.mobs
	mm.spawning = false
	main.player.creative = not guest
	var gun := int(Data.item_ids.FLINTLOCK)
	var ammo := int(Data.item_ids.ROUNDS)
	if not guest:
		mm.clear()
		main.time_of_day = 0.0
		await _all_ready("the close one")
		var at := friend().position + Vector3(0, 0.1, -3.0)
		var z := mm.spawn("zombie", at)
		z.max_hp = 9000.0; z.hp = 9000.0
		z.sight = 0.0
		while not _ready_for.has("Mikethe close count"):
			if is_instance_valid(z): z.speed = 0.0; z.body.pos = at; z.body.vel = Vector3.ZERO
			await get_tree().process_frame
		say("  %.0f taken off it" % (9000.0 - z.hp if is_instance_valid(z) else -1.0))
		await _all_ready("the close count")
		check("nobody is accused", main.company.notes.is_empty(), "%s" % [main.company.notes])
		mm.clear()
		return
	Weapons.dice = 1.0
	main.inventory.clear()
	await _given(gun)
	await wait(2.0)
	await _given(ammo, 20)
	var g: Weapons = main.weapons
	for k in 36: if main.inventory.slots[k] != null and int(main.inventory.slots[k].id) == gun: main.interaction.select(k)
	var all := func() -> int: return main.inventory.count(ammo) + Guns.rounds_in(g.held())
	await _all_ready("the close one")
	check("I see it", await until(func() -> bool: return mm.mobs.size() > 0, 15.0))
	await wait(1.0)
	var had: int = all.call()
	var shots0: int = g.shots
	for m in 5:
		if Guns.mag_of(g.held()) == 0: g.start_reload()
		await until(func() -> bool: return Guns.mag_of(g.held()) > 0 and g.reload <= 0.0, 8.0)
		await wait(0.4)
		if mm.mobs.is_empty(): break
		main.survival.health = 20.0
		var z: Mob = mm.mobs[0]
		var to: Vector3 = z.position + Vector3(0, z.body.height * 0.5, 0) - main.player.eye_position()
		main.player.yaw = atan2(-to.x, -to.z)
		main.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		var n: int = g.shots
		g._trigger = true
		await until(func() -> bool: return g.shots > n, 3.0)
		await wait(0.3)
		main.company.tell_things()
	await wait(2.0)
	var gone: int = had - all.call()
	check("only what I shot is gone", gone == g.shots - shots0 and gone > 0, "%d shot, %d gone, %d left" % [g.shots - shots0, gone, all.call()])
	await _all_ready("the close count")
