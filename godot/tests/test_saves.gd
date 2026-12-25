extends RefCounted
## A save is one thing (world/save.gd): all of its files are the new ones or, when it doesn't fit or is stopped halfway, all of
## them the old ones. And the space kept for saves (world/save_room.gd).

const DIR := "user://test_saves/w1"
const FILES := ["world.json", "player.json", "entities.json", "journal.json"]

var _room := ""

func setup(_t: SceneTree) -> void:
	_room = SaveRoom.path
	SaveRoom.stop()
	SaveRoom.path = "user://test_saves/room_%d.bin"
	_clear()

func _clear() -> void:
	WorldSave.close()
	SaveRoom.pretend = -1
	Game._remove_recursive("user://test_saves")
	DirAccess.make_dir_recursive_absolute(DIR)

func _chunk(x: int, id: int) -> Chunk:
	var c := Chunk.new(x, 0)
	for i in 400: c.blocks[i * 7] = 1 + (i * id) % 60
	c.set_block(1, 10, 1, id)
	c.save_dirty = true
	c.modified = true
	return c

## writes save number n: three chunks, one of them in another dimension, and the files
func _write(n: int) -> Array:
	var all := []
	for d in [[DIR, 0], [DIR, 1], [DIR + "/dims/ember", 0]]:
		var c := _chunk(d[1], n)
		all.append(c)
		WorldSave.new(d[0]).save_chunk(c)
	for f in FILES: WorldSave.write_text_atomic(DIR + "/" + f, JSON.stringify({"n": n, "much": "x".repeat(3000)}))
	WorldSave.new(DIR + "/dims/ember").save_json("entities.json", {"n": n})
	return all

## which saves the files on the disk are from
func _found() -> Array:
	var out := {}
	for f in FILES + ["dims/ember/entities.json"]:
		var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/" + f)) if FileAccess.file_exists(DIR + "/" + f) else null
		out[int(d.n) if d is Dictionary else -1] = true
	for d in [[DIR, 0], [DIR, 1], [DIR + "/dims/ember", 0]]:
		var c := Chunk.new(d[1], 0)
		out[c.get_block(1, 10, 1) if WorldSave.new(d[0]).load_chunk(c) else -1] = true
	return out.keys()

func _left_over(at := DIR) -> Array:
	var d := DirAccess.open(at)
	var out := Array(d.get_files()).filter(func(f: String) -> bool: return f.ends_with(".tmp") or f == WorldSave.LIST)
	for s in d.get_directories(): out += _left_over(at + "/" + s)
	return out

func test_all_of_it_or_nothing() -> String:
	_clear()
	WorldSave.begin(DIR)
	_write(1)
	if not WorldSave.commit() or _found() != [1]: return "the first save: %s" % [_found()]
	if not _left_over().is_empty(): return "left lying about: %s" % [_left_over()]
	# the disk is full after so many bytes, wherever that falls
	var whole := 0
	for room in range(0, 40000, 700):
		SaveRoom.pretend = room
		WorldSave.begin(DIR)
		var chunks := _write(2)
		var ok := WorldSave.commit()
		SaveRoom.pretend = -1
		if ok:
			whole = room
			break
		if _found() != [1]: return "with room for %d bytes the world is a mixture of %s" % [room, _found()]
		if not _left_over().is_empty(): return "with room for %d bytes it leaves %s" % [room, _left_over()]
		if chunks.any(func(c: Chunk) -> bool: return not c.save_dirty): return "a chunk that wasn't saved is taken for saved"
		if not WorldSave.failed: return "nobody hears of it"
	if whole < 10000 or _found() != [2]: return "it never fits, or isn't there: %d %s" % [whole, _found()]
	return ""

## the game is stopped (the power, a crash) in the middle of a save
func test_stopped_halfway() -> String:
	# before all is written: the old one
	_clear()
	WorldSave.begin(DIR)
	_write(1)
	WorldSave.commit()
	WorldSave.begin(DIR)
	_write(2)
	WorldSave._batch = null
	if _left_over().size() < 8: return "nothing was under way"
	WorldSave.open(DIR)
	if _found() != [1]: return "stopped before it was whole: %s" % [_found()]
	if not _left_over().is_empty(): return "it leaves %s" % [_left_over()]
	WorldSave.close()
	# after the list is there, with so many of them in their places: the new one
	for done in 9:
		_clear()
		WorldSave.begin(DIR)
		_write(1)
		WorldSave.commit()
		WorldSave.begin(DIR)
		_write(2)
		var files: Array = WorldSave._batch.keys()
		WorldSave._batch = null
		WorldSave._write(DIR + "/" + WorldSave.LIST, JSON.stringify(files.map(func(p: String) -> String: return p.trim_prefix(DIR + "/"))).to_utf8_buffer())
		WorldSave._place(DIR + "/" + WorldSave.LIST)
		for i in mini(done, files.size()): WorldSave._place(files[i])
		WorldSave.open(DIR)
		if _found() != [2] or not _left_over().is_empty(): return "stopped with %d files in place: %s, left %s" % [done, _found(), _left_over()]
		WorldSave.close()
	# a list that is itself cut short (it never took its place) counts for nothing
	WorldSave._write(DIR + "/world.json", "{\"n\": 3}".to_utf8_buffer())
	WorldSave.open(DIR)
	if _found() != [2]: return "half a save counts"
	WorldSave.close()
	return ""

## chunks that go out of range while you play wait for the next save, and are read from there
func test_what_is_written_between_saves_waits() -> String:
	_clear()
	WorldSave.begin(DIR)
	_write(1)
	WorldSave.commit()
	WorldSave.open(DIR)
	var sv := WorldSave.new(DIR)
	var far := _chunk(1, 5)
	if not sv.save_chunk(far) or far.save_dirty: return "a chunk out of range isn't taken"
	var back := Chunk.new(1, 0)
	if not sv.has_chunk(1, 0) or not sv.load_chunk(back) or back.get_block(1, 10, 1) != 5: return "coming back it's another one"
	# you ignore a full disk: the save on it stays as it was, what you did is still there
	SaveRoom.pretend = 20
	WorldSave.begin(DIR)
	_write(2)
	if WorldSave.commit(): return "it fits in 20 bytes"
	SaveRoom.pretend = -1
	back = Chunk.new(1, 0)
	sv.load_chunk(back)
	if back.get_block(1, 10, 1) != 5: return "what waited is gone after a save that didn't fit"
	WorldSave.close()
	if _found() != [1]: return "the old save has changed: %s" % [_found()]
	# and with room it goes with the next one
	WorldSave.open(DIR)
	sv.save_chunk(_chunk(1, 6))
	WorldSave.begin(DIR)
	if not WorldSave.commit(): return "it doesn't fit"
	WorldSave.close()
	back = Chunk.new(1, 0)
	sv.load_chunk(back)
	return "" if back.get_block(1, 10, 1) == 6 else "what waited isn't in the save"

func test_space_is_kept_and_given_up() -> String:
	_clear()
	SaveRoom.pretend = SaveRoom.ROOM - 1
	SaveRoom.keep()
	if SaveRoom._task >= 0 or SaveRoom.held() > 0: return "it takes space where there's little"
	if SaveRoom.low(): return "%d MB left is taken for low" % (SaveRoom.pretend >> 20)
	SaveRoom.pretend = SaveRoom.LOW - 1
	if not SaveRoom.low(): return "%d MB left isn't low" % (SaveRoom.pretend >> 20)
	SaveRoom.pretend = -1
	if SaveRoom.free_space() < SaveRoom.ROOM: return ""        # (this machine's own disk is full)
	SaveRoom.keep()
	var t0 := Time.get_ticks_msec()
	while SaveRoom.held() < SaveRoom.PARTS and Time.get_ticks_msec() - t0 < 20000: OS.delay_msec(10)
	if SaveRoom.held() < SaveRoom.PARTS: return "no space is kept"
	print("    kept after %d ms" % (Time.get_ticks_msec() - t0))
	var b := FileAccess.get_file_as_bytes(SaveRoom.path % 0)
	if b.slice(0, 1 << 20).compress(FileAccess.COMPRESSION_ZSTD).size() < 1 << 20: return "a disk that packs its files would make it small"
	if not SaveRoom.give_up() or SaveRoom.held() != 1: return "one part isn't given up"
	# the one that's missing is taken back
	SaveRoom.keep()
	t0 = Time.get_ticks_msec()
	while SaveRoom.held() < SaveRoom.PARTS and Time.get_ticks_msec() - t0 < 20000: OS.delay_msec(10)
	if SaveRoom.held() < SaveRoom.PARTS: return "it isn't taken back"
	SaveRoom.give_up(); SaveRoom.give_up()
	if SaveRoom.held() != 0 or SaveRoom.give_up(): return "there's more than two"
	# given up while it's being written
	SaveRoom.keep()
	while SaveRoom.give_up(): pass
	for i in SaveRoom.PARTS:
		if FileAccess.file_exists(SaveRoom.path % i) or FileAccess.file_exists(SaveRoom.path % i + ".part"): return "half of it stays"
	return ""

func test_zz_cleanup() -> String:
	_clear()
	Game._remove_recursive("user://test_saves")
	SaveRoom.path = _room
	return ""
