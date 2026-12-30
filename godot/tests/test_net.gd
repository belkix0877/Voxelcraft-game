extends RefCounted
## Playing together: what comes over the wire is somebody else's word (net/wire.gd), and who gets in (net/host.gd). Two whole games
## in one world are tried with debug/together.gd.

class Says:
	var why := ""
	func ok(yes: bool, what: String) -> void:
		if not yes and why == "": why = "not so: " + what
	func eq(got, want, what: String) -> void:
		if got != want and why == "": why = "%s: got %s, not %s" % [what, got, want]

func _noise(r: RandomNumberGenerator, n: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(n)
	for i in n: b[i] = r.randi() & 255
	return b

func test_what_is_said_arrives() -> String:
	var t := Says.new()
	var cells := [[Vector3i(-5, 3, 70000), Blocks.STONE, 2, Blocks.AIR], [Vector3i(9, 127, -1), Blocks.AIR, 0, Blocks.PLANKS]]
	var d = Wire.to_cells(Wire.cells(cells, 77))
	t.eq(d.seq, 77, "which one it was")
	t.eq(d.cells, cells, "the blocks, west and south of nought too")
	var at: Array = [Vector2i(-3, 8), Vector2i(1200, -90000)]
	t.eq(Array(Wire.to_places(Wire.places(at))), at, "chunks")
	t.eq(Wire.to_prints(Wire.prints({Vector2i(-1, 2): 4000000000})), {Vector2i(-1, 2): 4000000000}, "and what they look like")
	var s := Wire.Step.new()
	s.who = 9; s.ms = 123456; s.pos = Vector3(-1000.25, 64.5, 3.75); s.yaw = -1.2; s.pitch = 0.7; s.flags = Wire.SNEAK | Wire.GROUND; s.held = Blocks.TORCH; s.swings = 300
	var o := Wire.to_step(Wire.step(s))
	t.eq([o.who, o.ms, o.pos, o.flags, o.held, o.swings], [9, 123456, s.pos, s.flags, s.held, 300 & 255], "how somebody stands")
	t.ok(absf(angle_difference(o.yaw, s.yaw)) < 0.001 and absf(o.pitch - s.pitch) < 0.001, "and looks")
	return t.why

## ten thousand messages of nonsense, and real ones with a byte changed or the end cut off: nothing comes through that isn't in its range
func test_nonsense_is_thrown_away() -> String:
	var t := Says.new()
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var good := [Wire.cells([[Vector3i(1, 2, 3), 1, 0, 0]], 1), Wire.places([Vector2i(1, 1)]), Wire.prints({Vector2i(1, 1): 5}), Wire.step(Wire.Step.new()), Wire.pack({"a": 1, "b": [1, 2]}), Wire.land(Vector2i(1, 1), PackedByteArray([1, 2, 3]))]
	var bad := 0
	for i in 10000:
		var b := _noise(r, r.randi() % 70) if i % 2 == 0 else (good[i % good.size()] as PackedByteArray).duplicate()
		if i % 2 == 1 and b.size() > 0:
			b[r.randi() % b.size()] = r.randi() & 255
			if i % 3 == 0: b.resize(r.randi() % b.size())
		var c = Wire.to_cells(b)
		if c != null:
			for e: Array in c.cells: if e[0].y < 0 or e[0].y >= Blocks.CH or e[1] >= Blocks.count: bad += 1
		var s := Wire.to_step(b)
		if s != null and (not s.pos.is_finite() or absf(s.pitch) > PI or (s.held != 0 and not Data.is_block(s.held) and not Data.items.has(s.held))): bad += 1
		Wire.to_places(b); Wire.to_prints(b); Wire.to_land(b)
		if b.size() < 4 or b.decode_u32(0) & 0xff != TYPE_DICTIONARY: if Wire.unpack(b) != null: bad += 1
	t.eq(bad, 0, "none got through")
	t.eq(Wire.unpack(var_to_bytes([1, 2, 3])), null, "a list where names belong")
	t.eq(Wire.number(NAN, 0, 1, 0.5), 0.5, "no number at all")
	t.eq(Wire.number("7", 0, 9, 2.0), 2.0, "nor words for one")
	t.eq(Wire.whole(1e30, 0, 100), 100, "nor one too large")
	t.eq(Company.looks_of({"armor": [999999, -4, "x", null, 5, 6, 7], "att": ["scope", "../../x", 5]}), {"armor": [0, 0, 0, 0], "att": ["scope"]}, "and nobody wears what there isn't")
	return t.why

func test_a_chunk_travels_whole() -> String:
	var t := Says.new()
	var w := VoxelWorld.new(4242, 4)
	var c := Chunk.new(3, -2)
	w.gen.generate(c)
	var o := Wire.to_land(Wire.land(Vector2i(3, -2), WorldSave.pack_chunk(c))) as Dictionary
	var far := FarLand.new("user://visits/x")
	far.put(o.at, o.packed)
	var got := Chunk.new(3, -2)
	t.ok(far.has_chunk(3, -2) and far.load_chunk(got), "read as if from a file")
	t.eq(Wire.print_of(got), Wire.print_of(c), "and it's the same land")
	far.put(o.at, PackedByteArray([1, 2, 3, 4]))
	t.ok(not far.load_chunk(Chunk.new(3, -2)), "a broken one is left alone")
	w.free()
	return t.why

## one hosts, others knock: a seat, no seat, another version, and one who only makes noise
func test_who_gets_in() -> String:
	var t := Says.new()
	var tree := Engine.get_main_loop() as SceneTree
	var host := Link.new()
	tree.root.add_child(host)
	var port := 25000 + randi() % 20000
	t.eq(host.open(port), OK, "it opens")
	var heard := []
	host.got.connect(func(id: int, kind: int, b: PackedByteArray) -> void:
		heard.append([kind, b.size()])
		if kind == Wire.HELLO:
			host.send(id, Wire.SORRY, Wire.pack({"why": "full"}))
			host.drop(id, 0.3))
	var got := []
	var guest := Link.new()
	tree.root.add_child(guest)
	guest.reach("127.0.0.1", port)
	guest.came.connect(func(_id: int) -> void: guest.send(Link.HOST, Wire.HELLO, PackedByteArray([1, 2, 3])))
	guest.got.connect(func(_id: int, kind: int, b: PackedByteArray) -> void: got.append([kind, Wire.unpack(b)]))
	guest.gone.connect(func(_id: int) -> void: got.append("gone"))
	await _until(func() -> bool: return got.size() >= 2)
	t.eq(heard, [[Wire.HELLO, 3]], "the host hears it")
	t.eq(got, [[Wire.SORRY, {"why": "full"}], "gone"], "and the other hears why, and then the line is cut")
	var loud := Link.new()
	tree.root.add_child(loud)
	loud.reach("127.0.0.1", port)
	var cut := [false]
	loud.gone.connect(func(_id: int) -> void: cut[0] = true)
	loud.came.connect(func(_id: int) -> void: for i in 6000: loud.send(Link.HOST, Wire.MOVE, PackedByteArray([0])))
	await _until(func() -> bool: return cut[0])
	t.ok(cut[0], "who doesn't stop talking is cut off")
	for l in [host, guest, loud]:
		l.stop()
		l.queue_free()
	return t.why

func _until(yes: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	while not yes.call() and Time.get_ticks_msec() - t0 < 8000: await (Engine.get_main_loop() as SceneTree).process_frame

func test_names() -> String:
	var t := Says.new()
	t.ok(Host.name_trouble("ab", []) != "", "two letters are too few")
	t.ok(Host.name_trouble("a".repeat(25), []) != "", "25 too many")
	t.ok(Host.name_trouble("mike ", ["Alex", "Mike"]) != "", "two of a name")
	t.eq(Host.name_trouble("Joe", ["Alex", "Mike"]), "", "and a good one")
	return t.why


func test_whose_blows_count() -> String:
	# what a guest's game says about a stack, a creature's place and a chat line is brought into bounds
	if Goods.stack_of({"id": 104, "count": 100000}).count > Items.max_stack(104): return "a stack of a hundred thousand"
	if Goods.stack_of({"id": 65000, "count": 1}) != null: return "a thing that isn't one"
	if Goods.stack_of("no") != null or Goods.stack_of({"id": 104, "count": 1, "x": "y".repeat(9000)}) != null: return "rubbish for a stack"
	if Wire.vec(Vector3(NAN, 0, 0)) != Vector3.ZERO or Wire.vec(Vector3(1e30, 0, 0)).x > Wire.FAR: return "nowhere is somewhere"
	if Wire.to_mobs_at(PackedByteArray([1, 2, 3])) != null: return "half a creature"
	return ""

func test_an_address() -> String:
	var F = load("res://ui/friends_screen.gd")
	for e: Array in [["192.168.1.20", ["192.168.1.20", Link.PORT]], [" 10.0.0.4:5000 ", ["10.0.0.4", 5000]], ["", []], ["a b", []], ["1.2.3.4:x", []], ["http://a", []], ["1.2.3.4:99999", []]]:
		if F.parse(e[0]) != e[1]: return "'%s' is read as %s" % [e[0], F.parse(e[0])]
	return ""

func test_what_is_shown_of_a_creature() -> String:
	# both games go through the same list in the same order, and a creature's own thinking stays at home
	for t: String in ["cow", "zombie", "knight"]:
		if not MobManager.has_type(t): continue
		var w := VoxelWorld.new(1)
		var m := Mob.new()
		m.setup(t, MobManager.defs()[t], w, null)
		var names := Drove.shown(m)
		m.free(); w.free()
		if not "hurt" in names or not "dead" in names or not "hp" in names: return "%s: %s" % [t, names]
		if "yaw" in names or "ai_t" in names or "net" in names: return "too much of a %s: %s" % [t, names]
	return ""

func test_a_slow_moment_leaves_no_hole_in_the_wyrm() -> String:
	# a guest's game that stood still for a moment sees the head seven blocks on: the body lies evenly along the way there
	var w := VoxelWorld.new(1)
	var m: Mob = load("res://entities/boss_wyrm.gd").new()
	m.setup("wyrm", MobManager.defs().wyrm, w, null)
	m.trail = PackedVector3Array()
	for i in 80: m.trail.append(Vector3(0, 60.8, i * 0.3))
	m.body.pos = Vector3(0, 60, -7)
	m.position = m.body.pos
	m.follow_word(m.segs, 0.016)
	var worst := 0.0
	var prev: Vector3 = m.position + Vector3(0, 0.8, 0)
	for s: Vector3 in m.segs:
		worst = maxf(worst, absf(s.distance_to(prev) - 1.3))
		prev = s
	# and what a guest is told of it stays told: the host's own, empty field isn't sent after it
	var names := Drove.shown(m)
	var theirs := PackedVector3Array([Vector3.ONE])
	for n: String in names: Drove._give(m, n, theirs if n == "segs" else m.get(n))
	var kept: bool = m.told == theirs
	m.free(); w.free()
	if not kept or "told" in names: return "the host's word about its body is lost again"
	return "" if worst < 0.05 else "its parts are up to %.1f out of place" % worst
