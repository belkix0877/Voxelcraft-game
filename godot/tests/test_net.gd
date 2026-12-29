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

