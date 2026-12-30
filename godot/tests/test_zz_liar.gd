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
	for part in ["_the_door", "_sizes", "_blows", "_away", "_sleep", "_blocks", "_things", "_prints_flood", "_drops", "_up_again", "_noise", "_the_book", "_a_bed", "_a_journey"]:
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
	_ok(o.count(Wire.HEAR) == 0, "a noise 30 blocks away from whoever made it")
	_ok(o.count(Wire.SHOT) == 0, "a shot from 30 blocks away from whoever fired it")
	l.say(Wire.HEAR, {"name": "bow", "pos": l.at, "junk": "x".repeat(900)})
	l.say(Wire.SHOT, {"at": l.at + Vector3(0, 1.6, 0), "vel": Vector3(0, 0, 30), "junk": "x".repeat(9000)})
	await _wait(300)
	_ok(o.count(Wire.HEAR) == 1 and o.count(Wire.SHOT) == 1, "(and their own noises are heard)")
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
