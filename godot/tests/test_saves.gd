extends RefCounted
## On a full disk a save is all new or all old (world/save.gd), never some of each. And the space kept for saves
## (world/save_room.gd).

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
	var out := Array(d.get_files()).filter(func(f: String) -> bool: return f.ends_with(".tmp"))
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

## stopped halfway, before all is written: the old one, and the next save clears up
func test_stopped_while_it_is_written() -> String:
	_clear()
	WorldSave.begin(DIR)
	_write(1)
	WorldSave.commit()
	WorldSave.begin(DIR)
	_write(2)
	WorldSave._batch = null                 # (the power goes)
	if _left_over().size() < 7: return "nothing was under way"
	WorldSave.open(DIR)
	if _found() != [1]: return "stopped before it was whole: %s" % [_found()]
	WorldSave.begin(DIR)
	_write(3)
	if not WorldSave.commit() or _found() != [3]: return "the next save: %s" % [_found()]
	return "" if _left_over().is_empty() else "it leaves %s" % [_left_over()]

## you ignore a full disk and walk on: a chunk that goes out of range stays in memory, is read from there, and is in the next
## save that fits. On the disk nothing changes till then, however small it is
func test_what_does_not_fit_waits() -> String:
	_clear()
	WorldSave.begin(DIR)
	_write(1)
	WorldSave.commit()
	WorldSave.open(DIR)
	var sv := WorldSave.new(DIR)
	var far := _chunk(1, 5)
	SaveRoom.pretend = 20
	if not sv.save_chunk(far): return "a chunk out of range isn't taken"
	SaveRoom.pretend = -1                   # (there's room for a chunk again, but the last save is still an old one)
	sv.save_chunk(_chunk(0, 5))
	if _on_disk(0) != 1 or _on_disk(1) != 1: return "chunks newer than your inventory: %d %d" % [_on_disk(0), _on_disk(1)]
	for x in 2:
		var back := Chunk.new(x, 0)
		if not sv.has_chunk(x, 0) or not sv.load_chunk(back) or back.get_block(1, 10, 1) != 5: return "coming back it's another one"
	SaveRoom.pretend = 20
	WorldSave.begin(DIR)
	_write(2)
	if WorldSave.commit(): return "it fits in 20 bytes"
	SaveRoom.pretend = -1
	var again := Chunk.new(1, 0)
	sv.load_chunk(again)
	if again.get_block(1, 10, 1) != 5: return "what waited is gone after a save that didn't fit"
	# with room it goes with the next one, and then chunks are written as they always were
	WorldSave.begin(DIR)
	if not WorldSave.commit() or _on_disk(0) != 5 or _on_disk(1) != 5: return "what waited isn't in the save"
	sv.save_chunk(_chunk(1, 7))
	if _on_disk(1) != 7 or not WorldSave._waiting.is_empty(): return "it still waits"
	WorldSave.close()
	return ""

func _on_disk(x: int) -> int:
	var was := WorldSave._waiting
	WorldSave._waiting = {}
	var c := Chunk.new(x, 0)
	WorldSave.new(DIR).load_chunk(c)
	WorldSave._waiting = was
	return c.get_block(1, 10, 1)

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
