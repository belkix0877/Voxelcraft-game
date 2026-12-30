extends RefCounted
## A changed game joins a real world and says what it shouldn't (net/host.gd, drove.gd, goods.gd, happenings.gd): the host goes
## on as it was. The liar is a bare line that writes its own messages.

class Liar:
	var link := Link.new()
	var got: Array = []              # [kind, body]
	var in_world := false
	var out := false
	var at := Vector3.ZERO
	var ms := 1000
	var key := ""
	func _init(tree: SceneTree, port: int, called: String, k := "ab".repeat(32)) -> void:
		key = k
		tree.root.add_child(link)
		link.came.connect(func(_i: int) -> void: link.send(1, Wire.HELLO, Wire.pack({"proto": Wire.PROTOCOL, "app": Game.app_version(), "name": called, "key": key})))
		link.gone.connect(func(_i: int) -> void: out = true)
		link.got.connect(func(_i: int, kind: int, b: PackedByteArray) -> void:
			got.append([kind, b])
			if kind == Wire.WELCOME:
				in_world = true
				at = WorldSave.to_v3(Wire.unpack(b).spawn))
		link.reach("127.0.0.1", port)
	func say(kind: int, d: Dictionary) -> void: link.send(1, kind, Wire.pack(d))
	func stand(p: Vector3, flags := Wire.GROUND) -> void:
		var s := Wire.Step.new()
		ms += 50
		s.ms = ms; s.pos = p; s.flags = flags
		link.send(1, Wire.MOVE, Wire.step(s))
	func count(kind: int) -> int: return got.filter(func(e: Array) -> bool: return e[0] == kind).size()
	func leave() -> void:
		link.stop()
		link.queue_free()

var tree: SceneTree
var main: Node
var host: Host
var port := 0
var bad: Array[String] = []

func setup(t: SceneTree) -> void: tree = t

func _frames(n: int) -> void:
	for i in n: await tree.process_frame

func _until(yes: Callable, most := 8000) -> bool:
	var t0 := Time.get_ticks_msec()
	while not yes.call():
		if Time.get_ticks_msec() - t0 > most: return false
		await tree.process_frame
	return true

func _wait(ms: int) -> void: await _until(func() -> bool: return false, ms)

func _ok(yes: bool, what: String) -> void:
	if not yes: bad.append(what)
	print("    liar: %s  %s" % ["held" if yes else "NOT SO", what])

func _join(called: String, k := "ab".repeat(32)) -> Liar:
	var l := Liar.new(tree, port, called, k)
	await _until(func() -> bool: return l.in_world or l.out)
	l.stand(l.at)
	await _wait(200)
	return l

func _visitor(called: String) -> Host.Visitor:
	for v: Host.Visitor in host.visitors.values(): if v.called == called: return v
	return null

func test_a_guest_who_lies() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Liar test", "31337", "survival")
	Game.play_world(info)
	await _until(func() -> bool: return Game.state == Game.State.PLAYING, 120000)
	if Game.state != Game.State.PLAYING: return "never reached PLAYING"
	port = 25000 + randi() % 20000
	host = Host.new()
	main.add_child(host)
	main.company = host
	if host.open(main, "Hanna", port) != OK: return "the world didn't open"
	var parts := ["_the_door", "_sizes", "_blows", "_away", "_sleep", "_blocks", "_things", "_prints_flood", "_drops", "_up_again", "_noise", "_the_book", "_a_bed", "_a_journey", "_from_nothing", "_a_bag_of_lies", "_a_chest", "_twice", "_strong", "_through_walls", "_never_falls", "_honest"]
	var third := OS.get_environment("LIAR_THIRD")        # (three at once is quicker)
	if third != "": parts = parts.filter(func(q: String) -> bool: return parts.find(q) * 3 / parts.size() == int(third))
	for part: String in parts + ["_says_so"]:
		print("  -- " + part)
		await call(part)
	host.stop()
	main.company = null
	host.queue_free()
	main._close_world()
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(3)
	return "; ".join(bad)

## another version, somebody else's name, somebody else's key, and no key
func _the_door() -> void:
	var o := await _join("Otto", "cd".repeat(32))
	for e: Array in [["Otto", "ab".repeat(32)], ["Hanna", "ab".repeat(32)], ["H4nna", "ab".repeat(32)], ["Liara", "cd".repeat(32)], ["Liara", "no"]]:
		var l := Liar.new(tree, port, e[0], e[1])
		await _until(func() -> bool: return l.in_world or l.out)
		_ok(not l.in_world and l.count(Wire.SORRY) == 1, "comes in as %s with a key of %d" % [e[0], e[1].length()])
		l.leave()
		await _wait(100)
	o.leave()
	await _wait(300)

## a real bedroll is somewhere to get up; one that isn't there isn't
func _a_bed() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	var b := Vector3i(l.at.floor()) + Vector3i(20, 6, 0)
	var feet := Vector3(b) + Vector3(0.5, 1, 0.5)
	var way := Vector3(300, 0, 0)
	l.link.send(1, Wire.THINGS, Wire.pack({"vitals": {"spawn": WorldSave.v3(l.at + way)}}))
	l.stand(l.at, Wire.DOWN)
	l.stand(l.at + way)
	await _wait(200)
	_ok(v.at.distance_to(l.at) < 5.0, "gets up at a bedroll that isn't there")
	main.world.set_block(b.x, b.y, b.z, Blocks.BED)
	l.stand(l.at)
	l.link.send(1, Wire.THINGS, Wire.pack({"vitals": {"spawn": WorldSave.v3(feet)}}))
	await _wait(100)
	for i in 8:                      # (100 blocks off, by running)
		l.at.x -= 12.0
		l.stand(l.at)
		v.watch.comes_in(l.at)       # (over hill and dale: the ground is where they are)
		await _wait(550)
	l.stand(l.at, Wire.DOWN)
	l.stand(feet)
	await _wait(200)
	_ok(v.at.distance_to(feet) < 1.0 and v.woke, "(and at a real one everybody can)")
	l.leave()
	await _wait(300)

## the wrong sort of thing in every place: the host's own state is as it was
func _sizes() -> void:
	var l := await _join("Liara")
	_ok(l.in_world, "comes in")
	main.mobs.clear()
	var m: Mob = main.mobs._spawn_saved("cow", main.player.position + Vector3(1, 0, 0))
	await _wait(200)
	for crit in ["yes", 1, [], {}, null, Vector3.ONE]:
		l.say(Wire.HIT, {"n": m.net, "what": "hit", "hand": true, "damage": 0.1, "crit": crit, "from": Vector3.ZERO})
		l.say(Wire.HIT, {"n": m.net, "what": "hit", "hand": crit, "damage": 0.1})
	await _wait(300)
	_ok(main.mobs.player == main.mobs.you, "a blow with nonsense in it leaves the creatures with the host's player")
	main.mobs.turn(main.mobs.you)
	var rubbish := ["x", 5, -1.5, NAN, INF, [], {}, null, true, Vector3.INF, Vector3i.MAX, PackedByteArray([1]), [[[[]]]], {"id": []}]
	for kind in [Wire.HIT, Wire.PUT, Wire.TAKE, Wire.BORROW, Wire.RETURN, Wire.UP, Wire.HEAR, Wire.SHOT, Wire.BED, Wire.SAY, Wire.LOOKS]:
		for x in rubbish:
			var d := {}
			for k in ["n", "what", "hand", "damage", "from", "crit", "push", "stack", "at", "vel", "wait", "room", "data", "done", "lies", "text", "filters", "pos", "name", "vol", "mat", "armor", "att"]: d[k] = x
			l.say(kind, d)
		await _wait(60)
	await _wait(300)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 2000:
		var b := PackedByteArray()
		b.resize(r.randi() % 80)
		for j in b.size(): b[j] = r.randi() & 255
		if i % 2 == 0 and b.size() > 8: b.encode_u32(0, TYPE_DICTIONARY)
		var kind := r.randi() % (Wire.KINDS + 3)
		if kind != Wire.BYE: l.link.send(1, kind, b)
		if i % 40 == 0: await _wait(120)
	await _wait(300)
	_ok(not l.out, "(2000 broken messages, and it's still on the line)")
	_ok(main.mobs.player == main.mobs.you, "nor does nonsense everywhere")
	_ok(_visitor("Liara") != null and Game.state == Game.State.PLAYING, "and the world goes on")
	l.leave()
	await _wait(300)

func _blows() -> void:
	var l := await _join("Liara")
	main.mobs.clear()
	var m: Mob = main.mobs._spawn_saved("cow", main.player.position + Vector3(30, 0, 0))
	await _wait(200)
	var hp := m.hp
	l.say(Wire.HIT, {"n": m.net, "what": "hit", "hand": true, "damage": 5.0})
	await _wait(200)
	_ok(m.hp == hp, "a hand's blow from 30 blocks off")
	m.body.pos = l.at + Vector3(1, 0, 0)
	l.say(Wire.HIT, {"n": m.net, "what": "hit", "hand": true, "damage": 80.0})
	await _wait(200)
	print("    (a bare hand said 80: cow %s of %s)" % [m.hp, hp])
	l.leave()
	await _wait(300)

## down and up again is how somebody comes back to their bed. Not anywhere they like
func _away() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	l.stand(l.at + Vector3(400, 0, 0))
	await _wait(200)
	_ok(v.at.distance_to(l.at) < 5.0, "400 blocks in a step")
	l.stand(l.at)
	await _wait(200)
	l.stand(l.at, Wire.DOWN)
	l.stand(l.at + Vector3(4000, 0, 0))
	await _wait(200)
	_ok(v.at.distance_to(l.at) < 5.0, "4000 blocks by falling down and getting up")
	l.leave()
	await _wait(300)

func _sleep() -> void:
	var l := await _join("Liara")
	main.time_of_day = 0.5
	var day: int = main.day
	var toasts := [0]
	var hear := func(_d: Dictionary) -> void: toasts[0] += 1
	Events.on("toast", hear)
	for i in 60: l.say(Wire.BED, {"lies": i % 2 == 0})
	await _wait(400)
	Events.off("toast", hear)
	_ok(toasts[0] <= 5, "in and out of bed 30 times: %d lines on the screen" % toasts[0])
	main.time_of_day = 0.95
	await _wait(500)
	_ok(not main.too_light_to_sleep(), "(it's night)")
	toasts[0] = 0
	_visitor("Liara").beds = 3.0
	Events.on("toast", hear)
	for i in 60: l.say(Wire.BED, {"lies": i % 2 == 0})
	await _wait(400)
	Events.off("toast", hear)
	_ok(toasts[0] in [1, 2, 3], "in and out of bed 30 times at night: %d lines on the screen" % toasts[0])
	main.time_of_day = 0.5
	await _wait(300)
	main.survival.dead = true
	l.say(Wire.BED, {"lies": true})
	await _wait(300)
	var asleep: bool = main._sleeping
	main.survival.dead = false
	_ok(not asleep, "the day goes by at noon, while the host is down")
	if asleep: await _until(func() -> bool: return not main._sleeping)
	host.news.abed.clear()
	main.day = day
	l.leave()
	await _wait(300)

func _blocks() -> void:
	var l := await _join("Liara")
	var w: VoxelWorld = main.world
	var p := Vector3i(l.at.floor()) + Vector3i(2, 4, 0)
	w.set_block(p.x, p.y, p.z, Blocks.STONE)
	var ask := func(q: Vector3i, to: int, meta: int, was: int) -> void: l.link.send(1, Wire.ASK, Wire.cells([[q, to, meta, was]], 1))
	ask.call(p + Vector3i(40, 0, 0), Blocks.STONE, 0, Blocks.AIR)
	ask.call(p, Blocks.DIAMOND_ORE if "DIAMOND_ORE" in Blocks else Blocks.PLANKS, 0, Blocks.STONE)
	await _wait(200)
	_ok(w.get_block(p.x + 40, p.y, p.z) != Blocks.STONE, "a block 40 off")
	print("    (stone turned straight into something else: now %d, stone is %d)" % [w.get_block(p.x, p.y, p.z), Blocks.STONE])
	# every block with every sort of meta: the world still draws it
	var q := p + Vector3i(0, 1, 0)
	for id in range(1, Blocks.count):
		for meta in [255, 128, 7]:
			w.set_block(q.x, q.y, q.z, Blocks.AIR)
			ask.call(q, id, meta, Blocks.AIR)
		if id % 20 == 0: await _wait(120)
	await _wait(500)
	w.set_block(q.x, q.y, q.z, Blocks.AIR)
	l.leave()
	await _wait(300)

func _things() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	var w: VoxelWorld = main.world
	var p := Vector3i(l.at.floor()) + Vector3i(2, 1, 0)
	w.set_block(p.x, p.y, p.z, Blocks.CHEST)
	l.say(Wire.BORROW, {"at": p})
	await _wait(200)
	_ok(host.goods.lent.has(p), "a chest is lent")
	for i in 12:
		l.at.x -= 12.0
		l.stand(l.at)
		await _wait(550)
	print("    (now %.0f off)" % v.at.distance_to(Vector3(p)))
	_ok(not host.goods.lent.has(p), "and kept from the others from far away")
	l.say(Wire.RETURN, {"at": p, "data": {"slots": [{"id": Blocks.STONE, "count": 64}]}})
	await _wait(200)
	_ok(main.block_entities.chest_at(p).slots[0] == null, "and filled from there")
	l.leave()
	await _wait(300)
	w.set_block(p.x, p.y, p.z, Blocks.AIR)

func _worst(ms: int) -> int:
	var worst := 0
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - t0 < ms:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
	return worst / 1000

func _prints_flood() -> void:
	var l := await _join("Liara")
	print("    (a quiet second: worst frame %d ms)" % await _worst(1000))
	var ps := {}
	for p: Vector2i in main.world.chunks: ps[p] = 1
	for i in 20: l.link.send(1, Wire.PRINTS, Wire.prints(ps))
	var worst := await _worst(3000)
	_ok(worst < 250, "says %d pieces of land are other than ours, 20 times: worst frame %d ms, sent back %d" % [ps.size(), worst, l.count(Wire.LAND)])
	l.leave()
	await _wait(300)

func _drops() -> void:
	var l := await _join("Liara")
	main.drops.clear()
	main.drops.spawn(Items.mk_stack(Blocks.PLANKS, 5), main.player.position + Vector3(3, 1, 0))
	_own("Liara", Blocks.STONE, 64 * 1500)
	for i in 1500: l.say(Wire.PUT, {"stack": {"id": Blocks.STONE, "count": 64}, "at": l.at + Vector3(0, 1, 0), "vel": Vector3(randf() * 9, 9, randf() * 9)})
	var worst := await _worst(3000)
	var ours: bool = main.drops.drops.any(func(d: Dictionary) -> bool: return int(d.stack.id) == Blocks.PLANKS)
	_ok(ours, "1500 stacks thrown down push away what the host dropped (%d lie there, worst frame %d ms)" % [main.drops.drops.size(), worst])
	main.drops.clear()
	l.leave()
	await _wait(300)

## getting up clears the creatures round your bed. It isn't a weapon
func _up_again() -> void:
	var l := await _join("Liara")
	main.mobs.clear()
	var m: Mob = main.mobs._spawn_saved("zombie", l.at + Vector3(3, 0, 0))
	await _wait(200)
	l.say(Wire.UP, {})
	await _wait(200)
	_ok(is_instance_valid(m) and m in main.mobs.mobs, "says it got up, without having been down: the zombie's gone")
	main.mobs.clear()
	l.leave()
	await _wait(300)

func _noise() -> void:
	var l := await _join("Liara")
	var o := await _join("Otto", "cd".repeat(32))
	_ok(o.in_world, "a second guest comes in")
	o.got.clear()
	l.say(Wire.HEAR, {"name": "boom", "pos": l.at + Vector3(30, 0, 0)})
	l.say(Wire.SHOT, {"at": l.at + Vector3(0, 0, 30), "vel": Vector3(0, 0, 9)})
	await _wait(300)
	# (by name: a sheep nearby is heard too)
	var named := func(n: String) -> int: return o.got.filter(func(e: Array) -> bool: return e[0] == Wire.HEAR and Wire.unpack(e[1]).get("name") == n).size()
	Events.emit_event("sfx", {"name": "sheep", "pos": l.at, "by": 1})
	_ok(named.call("boom") == 0, "a noise 30 blocks away from whoever made it")
	_ok(o.count(Wire.SHOT) == 0, "a shot from 30 blocks away from whoever fired it")
	l.say(Wire.HEAR, {"name": "bow", "pos": l.at, "junk": "x".repeat(900)})
	_own("Liara", int(Data.item_ids.BOW))
	_own("Liara", int(Data.item_ids.ARROW), 5)
	l.say(Wire.SHOT, {"at": l.at + Vector3(0, 1.6, 0), "vel": Vector3(0, 0, 30), "junk": "x".repeat(9000)})
	await _wait(300)
	for i in 8:                               # (a noise may be lost on the way when the computer is busy)
		if named.call("bow") > 0: break
		l.say(Wire.HEAR, {"name": "bow", "pos": l.at, "junk": "x".repeat(900)})
		await _wait(100)
	_ok(named.call("bow") >= 1 and o.count(Wire.SHOT) == 1, "(and their own noises are heard: %d and %d)" % [named.call("bow"), o.count(Wire.SHOT)])
	main.mobs.smoke.clear()
	var flint := int(Data.item_ids.FLINTLOCK)
	var rounds := Guns.ammo_id({"id": flint})
	var t: Tally = _visitor("Liara").tally
	l.say(Wire.SHOT, {"smoke": Vector3(0, 0, 1)})
	_own("Liara", rounds, 6)
	await _wait(200)
	_ok(main.mobs.smoke.banks.is_empty(), "the smoke of a flintlock they haven't got")
	var had := int(t.sum.get(rounds, 0))
	_own("Liara", flint, 2)
	for i in 12: l.say(Wire.SHOT, {"at": l.at + Vector3(200, 0, 0), "smoke": Vector3(0, 0, 90)})
	l.say(Wire.SHOT, {"smoke": Vector3(NAN, 0, 0)})
	l.say(Wire.SHOT, {"smoke": "a lot"})
	await _wait(300)
	var banks: Array = main.mobs.smoke.banks
	_ok(had == 6 and int(t.sum.get(rounds, 0)) == 0, "twelve shots with six rounds: %d left of %d" % [int(t.sum.get(rounds, 0)), had])
	_ok(banks.size() == 3 and banks[0].at.distance_to(l.at) < 3.0 and absf(banks[0].way.length() - 1.0) < 0.01, "six flintlocks at once, 200 blocks away: %d banks (3), where they stand" % banks.size())
	_ok(o.count(Wire.SHOT) == 4, "(and the other guest sees those: %d)" % (o.count(Wire.SHOT) - 1))
	main.mobs.smoke.clear()
	var seen := o.count(Wire.SHOT)
	Events.emit_event("gun_smoke", {"at": l.at, "smoke": Vector3(0, 0, 1)})
	await _wait(200)
	var shots := o.got.filter(func(e: Array) -> bool: return e[0] == Wire.SHOT)
	_ok(shots.size() == seen + 1 and Wire.unpack(shots[-1][1]).get("smoke") == Vector3(0, 0, 1), "(and the host's own flintlock)")
	var most := 0
	for e: Array in o.got: if e[0] in [Wire.HEAR, Wire.SHOT]: most = maxi(most, e[1].size())
	_ok(most < 300, "what one guest says reaches the other as it is: %d bytes" % most)
	o.got.clear()
	for i in 300: l.say(Wire.LOOKS, {"armor": [0, 0, 0, 0], "att": ["scope"] if i % 2 else []})
	await _wait(1000)
	_ok(o.count(Wire.LOOKS) < 60, "changes clothes 300 times in a second: %d passed on" % o.count(Wire.LOOKS))
	l.leave()
	o.leave()
	await _wait(300)

func _the_book() -> void:
	var l := await _join("Liara")
	l.link.send(1, Wire.THINGS, Wire.pack({"pos": [900000.0, 200.0, 5.0], "inventory": {}}))
	await _wait(200)
	l.leave()
	await _wait(400)
	l = await _join("Liara")
	var v := _visitor("Liara")
	_ok(v != null and v.at.distance_to(main.player.position) < 300.0, "comes back somewhere else than they left: %s" % [v.at if v else "?"])
	l.link.send(1, Wire.THINGS, Wire.pack({"pos": [{}, [], "x"]}))
	await _wait(200)
	l.leave()
	await _wait(400)
	l = await _join("Liara")
	_ok(l.in_world and _visitor("Liara") != null and host.friends.size() == 1, "a place that isn't one, and back again")
	l.leave()
	await _wait(400)
	_ok(host.inside() == 0 and host.friends.is_empty() and host.visitors.is_empty(), "nobody left behind")

## lights a portal with nothing, calls the Tyrant with nothing, and talks across a journey to another dimension
func _a_journey() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	var w: VoxelWorld = main.world
	var at := Vector3i(l.at.floor()) + Vector3i(2, 5, 0)
	for x in range(-1, 3):
		for y in range(-1, 4): w.set_block(at.x + x, at.y + y, at.z, Dims.BASALT if x in [-1, 2] or y in [-1, 3] else Blocks.AIR)
	var lit := func() -> bool: return Dims.is_portal(w.get_block(at.x, at.y, at.z))
	var hold := func(id: int) -> void:
		var s := Wire.Step.new()
		l.ms += 50
		s.ms = l.ms; s.pos = l.at; s.flags = Wire.GROUND; s.held = id
		l.link.send(1, Wire.MOVE, Wire.step(s))
	var key := 0
	for id: int in Data.items: if Dims.portal_for_key(id) == Dims.EMBER_PORTAL: key = id
	_own("Liara", key)
	var strike := {"what": "key", "at": at + Vector3i(0, -1, 0), "side": Vector3i(0, 1, 0)}
	hold.call(0)
	l.say(Wire.USE, strike)
	l.say(Wire.USE, {"what": "effigy"})
	await _wait(200)
	_ok(not lit.call(), "lights a portal with an empty hand")
	hold.call(key)
	for d: Dictionary in [{"what": "key", "at": [], "side": "up"}, {"what": 7}, {"what": "key", "at": at, "side": Vector3i(900, 0, 0)}, {"what": "key", "at": at + Vector3i(500, 0, 0), "side": Vector3i(0, 1, 0)}]: l.say(Wire.USE, d)
	await _wait(400)
	_ok(not lit.call() and v.step != null, "strikes where there's nothing to strike")
	l.say(Wire.USE, strike)
	_ok(await _until(lit, 2000), "(and with the key in hand it's lit)")
	l.say(Wire.SHOT, {"at": l.at + Vector3(0, 1.6, 0), "vel": Vector3(0, 9, 0), "kind": "fire", "to": 1})
	await _wait(200)
	_ok(not main.mobs.arrows.any(func(a: Arrow) -> bool: return a is Bolt), "throws the Tyrant's fire")
	# off to the Emberdeep: what they say before they're there counts for nothing
	var stood := l.at
	main.dims.travel(Dims.EMBER)
	_ok(l.count(Wire.WENT) == 0 and v.away == 2, "(the host is on the way)")
	l.say(Wire.HERE, {"n": host.trip, "there": true})
	l.stand(stood)
	await _until(func() -> bool: return not main.dims.traveling and l.count(Wire.WENT) == 1, 60000)
	await _wait(200)
	_ok(v.away == 2 and v.step == null, "is there before the host is")
	for d: Dictionary in [{"n": host.trip - 1, "there": true}, {"n": "x", "there": 1}, {}]: l.say(Wire.HERE, d)
	l.stand(stood)
	var b := Vector3i(v.at.floor()) + Vector3i(0, 2, 0)
	var was: int = main.world.get_block(b.x, b.y, b.z)
	l.link.send(1, Wire.ASK, Wire.cells([[b, Blocks.PLANKS, 0, was]], 1))
	l.link.send(1, Wire.THINGS, Wire.pack({"pos": [9000.0, 50.0, 9000.0]}))
	await _wait(300)
	_ok(v.away == 2 and main.world.get_block(b.x, b.y, b.z) == was, "builds before they're there")
	_ok(WorldSave.to_v3(host.book[v.key].things.pos).distance_to(v.at) < 1.0, "says where they are before they're there")
	l.say(Wire.HERE, {"n": host.trip, "there": true})
	l.at = v.at
	l.stand(l.at)
	await _wait(300)
	_ok(v.away == 0 and v.step != null and v.at.distance_to(main.player.position) < 8.0, "(and then they're there)")
	l.stand(stood + Vector3(400, 0, 0))
	await _wait(200)
	_ok(v.at.distance_to(l.at) < 1.0, "stands somewhere else than where they came in")
	l.say(Wire.USE, {"what": "effigy"})
	await _wait(300)
	_ok(not main.mobs.mobs.any(func(m: Mob) -> bool: return m.type == "tyrant"), "calls the Cinder Tyrant with an empty hand")
	l.leave()
	await _wait(400)

func _own(who: String, id: int, n := 1) -> void: _visitor(who).tally.gain(Tally.one(id, n))
func _lie_about(l: Liar, stacks: Array, more := {}) -> void:
	var d := {"inventory": {"slots": stacks, "armor": []}, "vitals": {}, "heard": 1 << 30}
	d.merge(more, true)
	l.link.send(1, Wire.THINGS, Wire.pack(d))
func _thrown(id: int) -> int:
	var n := 0
	for d: Dictionary in main.drops.drops: if int(d.stack.id) == id: n += int(d.stack.count)
	return n

## builds, throws, shoots and grows with what it hasn't got; and breaks thirty stones in one go
func _from_nothing() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	var w: VoxelWorld = main.world
	main.drops.clear()
	var p := Vector3i(l.at.floor()) + Vector3i(2, 4, 0)
	var ask := func(q: Vector3i, to: int, meta: int) -> void: l.link.send(1, Wire.ASK, Wire.cells([[q, to, meta, w.get_block(q.x, q.y, q.z)]], 1))
	w.set_block(p.x, p.y, p.z, Blocks.AIR)
	ask.call(p, Blocks.PLANKS, 0)
	l.say(Wire.PUT, {"stack": {"id": 104, "count": 64}, "at": l.at + Vector3(0, 1, 0)})
	await _wait(200)
	_ok(w.get_block(p.x, p.y, p.z) == Blocks.AIR, "lays planks it hasn't got")
	_ok(_thrown(104) == 0, "throws down 64 diamonds it hasn't got")
	w.set_block(p.x, p.y - 1, p.z, Blocks.FARMLAND)
	w.set_block(p.x, p.y, p.z, Blocks.WHEAT, 0)
	ask.call(p, Blocks.WHEAT, 7)
	await _wait(200)
	_ok(w.get_meta_at(p.x, p.y, p.z) < 7, "says the wheat is ripe")
	_ok(not v.tally.owned().any(func(id: int) -> bool: return Items.info(id).get("tool") is Dictionary and Items.info(id).tool.get("kind") == "pickaxe"), "(it has no pickaxe)")
	var n := 0
	for i in 30: w.set_block(p.x - 2 + i % 5, p.y + i / 5, p.z + 2, Blocks.STONE)
	var cells := []
	for i in 30: cells.append([Vector3i(p.x - 2 + i % 5, p.y + i / 5, p.z + 2), Blocks.AIR, 0, Blocks.STONE])
	l.link.send(1, Wire.ASK, Wire.cells(cells, 1))
	await _wait(300)
	for i in 30: if w.get_block(p.x - 2 + i % 5, p.y + i / 5, p.z + 2) == Blocks.AIR: n += 1
	_ok(n <= 3, "breaks thirty stones in one go with bare hands: %d went" % n)
	for i in 30: w.set_block(p.x - 2 + i % 5, p.y + i / 5, p.z + 2, Blocks.AIR)
	w.set_block(p.x, p.y, p.z, Blocks.AIR); w.set_block(p.x, p.y - 1, p.z, Blocks.AIR)
	# (and what it has goes down as it should, a moment later)
	await _wait(1300)
	_own("Liara", Blocks.LOG)
	ask.call(p, Blocks.PLANKS, 0)
	await _wait(200)
	_ok(w.get_block(p.x, p.y, p.z) == Blocks.PLANKS, "(planks of a log it has do lie there)")
	w.set_block(p.x, p.y, p.z, Blocks.AIR)
	_ok(v.notes >= 4, "(and it's all written down: %d)" % v.notes)
	l.leave()
	await _wait(300)

## says it has what nobody gave it, now, on leaving and on coming back
func _a_bag_of_lies() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	_own("Liara", Blocks.LOG, 2)
	_lie_about(l, [{"id": Blocks.LOG, "count": 1}, {"id": 9, "count": 4}, {"id": 104, "count": 64}, {"id": 125, "count": 1, "dur": 1500}])
	await _wait(200)
	_ok(l.count(Wire.TAKEN) == 1, "64 diamonds and a sword are taken back")
	var kept := Tally.heap(host.book[v.key].things.inventory.slots)
	_ok(kept.n == {Blocks.LOG: 1, 9: 4}, "and not kept for it: %s" % kept.n)
	_ok(int(v.tally.sum.get(104, 0)) == 0, "nor counted")
	l.say(Wire.PUT, {"stack": {"id": 104, "count": 64}, "at": l.at + Vector3(0, 1, 0)})
	await _wait(200)
	_ok(_thrown(104) == 0, "nor thrown down afterwards")
	# lays a block down and hangs up before it says so
	l.say(Wire.PUT, {"stack": {"id": Blocks.LOG, "count": 1}, "at": l.at + Vector3(0, 1, 0)})
	await _wait(100)
	l.leave()
	await _wait(300)
	kept = Tally.heap(host.book["ab".repeat(32)].things.inventory.slots)
	_ok(int(kept.n.get(Blocks.LOG, 0)) == 0, "has a log in the bag and on the ground: %s" % kept.n)
	main.drops.clear()

func _a_chest() -> void:
	var l := await _join("Liara")
	var w: VoxelWorld = main.world
	var p := Vector3i(l.at.floor()) + Vector3i(2, 1, 0)
	w.set_block(p.x, p.y, p.z, Blocks.CHEST)
	main.block_entities.chest_at(p).slots[0] = Items.mk_stack(104, 5)
	l.say(Wire.BORROW, {"at": p})
	await _wait(200)
	l.say(Wire.RETURN, {"at": p, "data": {"slots": [{"id": 104, "count": 64}, {"id": 125, "count": 1}]}, "done": true})
	await _wait(200)
	var c: Dictionary = main.block_entities.chest_at(p)
	_ok(int(c.slots[0].count) == 5 and c.slots[1] == null, "makes 64 diamonds of 5 in a chest")
	l.say(Wire.BORROW, {"at": p})
	await _wait(200)
	l.say(Wire.RETURN, {"at": p, "data": {"slots": [{"id": 104, "count": 2}]}, "done": true})
	await _wait(100)
	_lie_about(l, [{"id": 104, "count": 5}])
	await _wait(200)
	_ok(int(c.slots[0].count) == 2, "(takes three out)")
	_ok(int(Tally.heap(host.book["ab".repeat(32)].things.inventory.slots).n.get(104, 0)) == 3, "and has five of them")
	w.set_block(p.x, p.y, p.z, Blocks.FURNACE)
	main.block_entities.furnace_at(p).input = Items.mk_stack(Blocks.IRON_ORE, 8)
	l.say(Wire.BORROW, {"at": p})
	await _wait(200)
	l.say(Wire.RETURN, {"at": p, "data": {"output": {"id": 102, "count": 8}, "burn": 90000.0, "burn_max": 90000.0}, "done": true})
	await _wait(200)
	var f: Dictionary = main.block_entities.furnace_at(p)
	_ok(f.output == null and f.burn < 1.0, "a furnace that melts eight ores in a moment and burns for a day: %s" % f)
	w.set_block(p.x, p.y, p.z, Blocks.AIR)
	main.drops.clear()
	l.leave()
	await _wait(300)

## the same thing told twice, or never seen
func _twice() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	var q := "fl_logs"
	var apple := int(Data.item_ids.APPLE)
	var had := int(v.tally.sum.get(apple, 0))
	for i in 5: l.say(Wire.FROM, {"how": "quest", "id": q})
	for i in 5: l.say(Wire.FROM, {"how": "fish", "id": 104})
	for i in 5: l.say(Wire.FROM, {"how": "trade", "n": 1, "offer": [104, 0, 104, 64], "paid": {}})
	for i in 5: l.say(Wire.FROM, {"how": "gift", "n": 1})
	for x in ["x", 5, NAN, [], {}, null, Vector3.INF, [[[]]]]: l.say(Wire.FROM, {"how": "trade", "n": x, "offer": [x, x, x, x], "paid": x, "id": x})
	await _wait(300)
	_ok(int(v.tally.sum.get(apple, 0)) - had == 3, "one reward five times: %d apples" % (int(v.tally.sum.get(apple, 0)) - had))
	_ok(int(v.tally.sum.get(104, 0)) == 0 or int(v.tally.sum.get(104, 0)) == 3, "fishes and trades for diamonds: %d" % int(v.tally.sum.get(104, 0)))
	l.leave()
	await _wait(400)
	l = await _join("Liara")
	v = _visitor("Liara")
	had = int(v.tally.sum.get(apple, 0))
	l.say(Wire.FROM, {"how": "quest", "id": q})
	await _wait(200)
	_ok(int(v.tally.sum.get(apple, 0)) == had, "and once more after coming back")
	l.leave()
	await _wait(300)

func _strong() -> void:
	var l := await _join("Liara")
	main.mobs.clear()
	var m: Mob = main.mobs._spawn_saved("zombie", l.at + Vector3(1.2, 0, 0))
	m.hp = 1000.0
	var hold := func() -> void: if is_instance_valid(m): m.body.pos = l.at + Vector3(1.2, 0, 0)
	await _wait(200)
	hold.call()
	for i in 60: l.say(Wire.HIT, {"n": m.net, "what": "hit", "hand": true, "damage": 80.0, "from": l.at})
	await _wait(200)
	_ok(1000.0 - m.hp < 60.0, "strikes 60 times for 80 with a bare hand: %.0f" % (1000.0 - m.hp))
	m.hp = 1000.0
	hold.call()
	for i in 60: l.say(Wire.HIT, {"n": m.net, "what": "hit", "hand": false, "push": 4.0, "damage": 36.0, "from": l.at})
	for i in 10: l.say(Wire.HIT, {"n": m.net, "what": "thorns", "damage": 10.0})
	await _wait(200)
	_ok(m.hp > 990.0, "shoots a gun it hasn't got: %.0f" % (1000.0 - m.hp))
	_own("Liara", 189)                       # a sidearm and four rounds: that's twelve hits less than sixty
	_own("Liara", 192, 4)
	_visitor("Liara").watch.fury = 1000.0
	host.herd._blows.clear()
	m.hp = 1000.0
	hold.call()
	for i in 40: l.say(Wire.HIT, {"n": m.net, "what": "hit", "hand": false, "push": 2.5, "damage": 5.0, "from": l.at})
	await _wait(300)
	_ok(1000.0 - m.hp >= 4.9, "(its four rounds do land)")
	_ok(1000.0 - m.hp <= 40.1, "hits 40 times with four rounds: %.0f" % (1000.0 - m.hp))
	main.mobs.clear()
	l.leave()
	await _wait(300)

func _through_walls() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	var w: VoxelWorld = main.world
	var o := Vector3i(l.at.floor()) + Vector3i(0, 12, 0)          # a floor in the sky with a wall across it
	for x in range(-1, 9):
		for z in range(-3, 4):
			for y in 4: w.set_block(o.x + x, o.y + y, o.z + z, Blocks.STONE if y == 0 or x == 3 else Blocks.AIR)
	var a := Vector3(o) + Vector3(0.5, 1.0, 0.5)
	v.at = a; v.watch.comes_in(a)
	l.at = a
	for i in 60:
		l.at.x = minf(l.at.x + 0.2, a.x + 6.0)
		l.stand(l.at)
		await _wait(33)
	_ok(v.at.x < o.x + 3.0, "walks through a wall")
	v.at = a; v.put = 0; v.watch.comes_in(a)
	l.at = a
	for i in 80:                              # (and there's nothing wrong with walking about in front of it)
		l.at = a + Vector3(sin(i * 0.2) * 1.2, absf(sin(i * 0.3)) * 1.2, cos(i * 0.2) * 1.2 - 1.2)
		l.stand(l.at)
		await _wait(33)
	_ok(v.at.distance_to(l.at) < 1.0, "(hops about on this side)")
	for i in 100:
		l.at = a + Vector3(-6.0, 3.0, 0)
		if i > 0: l.stand(l.at)
		await _wait(33)
		if v.put > 0: break
	_ok(v.at.x > a.x - 3.0, "hangs in the air beside it")
	for x in range(-1, 9):
		for z in range(-3, 4):
			for y in 4: w.set_block(o.x + x, o.y + y, o.z + z, Blocks.AIR)
	l.leave()
	await _wait(300)

func _never_falls() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	# a charm holds once a day, and only if there is one
	var day := int(main.day)
	v.watch.hp = -11.0
	l.say(Wire.FROM, {"how": "wind", "day": day})
	await _wait(150)
	_ok(v.watch.hp < 0.0, "a Second Wind it hasn't got")
	_own("Liara", int(Data.item_ids.SECOND_WIND))
	l.say(Wire.FROM, {"how": "wind", "day": day})
	await _wait(150)
	_ok(v.watch.hp >= 2.0, "(and one it has holds)")
	v.watch.hp = -11.0
	for d in [day, day - 1, day + 99, "x"]: l.say(Wire.FROM, {"how": "wind", "day": d})
	await _wait(150)
	_ok(v.watch.hp < 0.0, "the same charm again on the same day")
	v.watch.hp = 20.0
	for i in 4: host.friends[v.id].hurt({"amount": 10.0, "cause": "x", "raw": true})
	for i in 70:
		if l.out: break
		l.stand(l.at)
		await _wait(120)
	_ok(l.out, "takes forty points and goes on")
	l.leave()
	await _wait(300)

func _says_so() -> void:
	print("    what was written down:")
	var seen := {}
	for n in host.notes:
		var k := n.left(28)
		if not seen.has(k) and seen.size() < 24: print("      " + n)
		seen[k] = true

## and what's so is counted: a fish, a trade, a gift, a field that grows
func _honest() -> void:
	var l := await _join("Liara")
	var v := _visitor("Liara")
	var w: VoxelWorld = main.world
	var t := v.tally
	var had := func(id: int) -> int: return int(t.sum.get(id, 0))
	main.mobs.clear()
	var m = main.mobs._spawn_saved("villager", l.at + Vector3(1.5, 0, 0))
	if not m is Villager:
		_ok(false, "(no villager came)")
		return
	m.set_profession("farmer")
	m.village = "Testford"
	m.trades = StructureLoot.villager_trades("farmer", "Testford", 0, 0)
	await _wait(300)
	var offer: Array = m.trades[0]
	var cost: int = offer[0][0] if offer[0] is Array else offer[0]
	_own("Liara", cost, int(offer[1]))
	var before: int = had.call(int(offer[2]))
	m.body.pos = v.at + Vector3(1.5, 0, 0)        # (there may be no ground there)
	l.say(Wire.FROM, {"how": "trade", "n": m.net, "offer": offer, "paid": {cost: int(offer[1])}})
	await _wait(200)
	_ok(had.call(int(offer[2])) == before + int(offer[3]) and had.call(cost) == 0, "(a trade counts: %s)" % str(offer))
	m.body.pos = v.at + Vector3(1.5, 0, 0)        # (there may be no ground there)
	l.say(Wire.FROM, {"how": "trade", "n": m.net, "offer": offer, "paid": {cost: int(offer[1])}})
	await _wait(200)
	_ok(had.call(int(offer[2])) == before + int(offer[3]), "the same goods paid with twice")
	var g: Array = Care.GIFTS.get(m.prof, Care.GIFTS.farmer)
	before = had.call(int(g[0]))
	m.body.pos = v.at + Vector3(1.5, 0, 0)        # (there may be no ground there)
	for i in 3: l.say(Wire.FROM, {"how": "gift", "n": m.net})
	await _wait(200)
	_ok(had.call(int(g[0])) == before + int(g[1]), "a gift three times over (and once is right)")
	main.mobs.clear()
	var p := Vector3i(l.at.floor()) + Vector3i(2, 4, 0)
	var fish := int(Data.item_ids[Fish.KINDS.values()[0].item])
	_own("Liara", Angling.rod_id())
	w.set_block(p.x, p.y - 1, p.z, Blocks.STONE)
	w.set_block(p.x, p.y, p.z, Blocks.WATER)
	v.catches = 3.0
	for i in 9: l.say(Wire.FROM, {"how": "fish", "id": fish, "at": Vector3(p) + Vector3(0.9, 1.1, 0.2)})
	await _wait(200)
	_ok(had.call(fish) >= 1 and had.call(fish) <= 3, "nine fish in a moment: %d (and a few are fine)" % had.call(fish))
	v.catches = 3.0
	var n: int = had.call(fish)
	l.say(Wire.FROM, {"how": "fish", "id": fish, "at": l.at + Vector3(0, 40, 0)})
	l.say(Wire.FROM, {"how": "fish", "id": fish, "at": l.at + Vector3(900, 0, 0)})
	l.say(Wire.FROM, {"how": "fish", "id": fish})
	await _wait(200)
	_ok(had.call(fish) == n, "fish out of the air")
	w.set_block(p.x, p.y - 1, p.z, Blocks.FARMLAND)
	w.set_block(p.x, p.y, p.z, Blocks.WHEAT, 0)
	var meal := int(Data.item_ids.BONE_MEAL)
	_own("Liara", meal, 2)
	host.friends[v.id].now.held = meal
	v.step.held = meal
	l.say(Wire.USE, {"what": "meal", "at": p})
	await _wait(300)
	_ok(w.get_meta_at(p.x, p.y, p.z) > 0 or had.call(meal) == 2, "(bone meal is used up only if it grew)")
	_ok(l.count(Wire.USED) >= 1, "(and they're told)")
	w.set_block(p.x, p.y, p.z, Blocks.AIR); w.set_block(p.x, p.y - 1, p.z, Blocks.AIR)
	l.leave()
	await _wait(300)
