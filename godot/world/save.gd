class_name WorldSave
extends RefCounted
## Everything a world keeps on disk, under user://worlds/<id>/:
##   world.json            name, seed, mode, rules, time (Game.save_info)
##   chunks/<cx>_<cz>.bin  every chunk the player changed: blocks + metadata, zstd-compressed
##   player.json           position, look, vitals, inventory, spawn point, last death
##   entities.json         furnaces, chests, dropped items, mobs
## Chunk files are read on worker threads while chunks generate (each file is only ever opened by one
## thread at a time: a chunk is written when it unloads and read when it is generated again).
##
## A save is one thing, though it is many files: begin(), then everything is written, then commit(). Each file is first
## written beside the old one (.tmp) and looked at: is all of it there? Only when every one of them is whole is a list of them
## written (save.ready), and only then do they take the old ones' places. Stopped before the list is there: the old save, as it
## was. Stopped after it: settle() puts the rest in place the next time the world is looked at. New and old are never mixed.
## What is written between two saves of a world being played (chunks that go out of range, the dimension you leave) waits in
## memory for the next one: the world would hold blocks newer than your inventory otherwise.

const MAGIC := 0x31434356     # "VCC1"
const FORMAT := 1

var dir := ""

func _init(world_dir: String) -> void:
	dir = world_dir
	DirAccess.make_dir_recursive_absolute(dir + "/chunks")

func chunk_path(cx: int, cz: int) -> String:
	return "%s/chunks/%d_%d.bin" % [dir, cx, cz]

func has_chunk(cx: int, cz: int) -> bool:
	return _waits(chunk_path(cx, cz)).size() > 0 or FileAccess.file_exists(chunk_path(cx, cz))

func save_chunk(c: Chunk) -> bool:
	if not _put(chunk_path(c.cx, c.cz), pack_chunk(c)): return false
	c.save_dirty = false
	if _batch != null: _chunks.append(c)
	return true

## a chunk as its file has it
static func pack_chunk(c: Chunk) -> PackedByteArray:
	var as_water := Frost.thawed(c)      # (winter's ice is not saved)
	var raw: PackedByteArray = as_water[0] + as_water[1]
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var b := PackedByteArray()
	b.resize(16)
	b.encode_u32(0, MAGIC)
	b.encode_u32(4, FORMAT)
	b.encode_u32(8, raw.size())
	b.encode_u32(12, packed.size())
	b.append_array(packed)
	return b

## that file, empty if there is none
func packed_chunk(cx: int, cz: int) -> PackedByteArray:
	var b := _waits(chunk_path(cx, cz))
	if not b.is_empty(): return b
	var f := FileAccess.open(chunk_path(cx, cz), FileAccess.READ)
	return f.get_buffer(mini(f.get_length(), Blocks.VOL * 4)) if f != null else b

## replaces a freshly generated chunk's blocks with the saved ones; false if there is no (valid) save
func load_chunk(c: Chunk) -> bool:
	var b := packed_chunk(c.cx, c.cz)
	if b.is_empty(): return false
	if b.size() < 16 or b.decode_u32(0) != MAGIC or b.decode_u32(4) != FORMAT:
		push_warning("WorldSave: unknown chunk format at %d,%d — keeping generated terrain" % [c.cx, c.cz])
		return false
	var raw_size := b.decode_u32(8)
	var packed_size := b.decode_u32(12)
	# a damaged header must not make us allocate gigabytes: the sizes are known
	if raw_size != Blocks.VOL * 2 or packed_size <= 0 or packed_size > b.size() - 16:
		push_warning("WorldSave: damaged chunk %d,%d — keeping generated terrain" % [c.cx, c.cz])
		return false
	var raw := b.slice(16, 16 + packed_size).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != Blocks.VOL * 2:
		push_warning("WorldSave: damaged chunk %d,%d — keeping generated terrain" % [c.cx, c.cz])
		return false
	c.blocks = raw.slice(0, Blocks.VOL)
	c.meta = raw.slice(Blocks.VOL)
	# ids from a newer version that this one doesn't know become air
	for i in c.blocks.size():
		if c.blocks[i] >= Blocks.count:
			c.blocks[i] = Blocks.AIR
	c.modified = true
	c.save_dirty = false
	return true

func save_json(file: String, data) -> void:
	_put("%s/%s" % [dir, file], JSON.stringify(data, "\t").to_utf8_buffer())

## a long list of numbers as one short text, for world.json: thousands of numbers, each on a line of its own, made every
## autosave a hitch, and the list of worlds reads that file for each world
static func pack(numbers: Array) -> String:
	if numbers.is_empty(): return ""
	var raw := PackedFloat32Array(numbers).to_byte_array()
	return "%d:%s" % [raw.size(), Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_ZSTD))]

## ...and back. (A list that was saved as it is comes back as it is.)
static func unpack(saved) -> Array:
	if saved is Array: return saved
	if not saved is String or not ":" in saved: return []
	var size := int(saved.get_slice(":", 0))
	if size <= 0 or size > 4000000: return []
	var raw := Marshalls.base64_to_raw(saved.get_slice(":", 1))
	return [] if raw.is_empty() else Array(raw.decompress(size, FileAccess.COMPRESSION_ZSTD).to_float32_array())

## writes to "<path>.tmp" and renames it over `path`, so a crash mid-write or a full disk leaves the old file whole.
## Used for the files that aren't written through a WorldSave: world.json (Game.save_info), the journal, the waypoints and
## settings.cfg. Between begin() and commit() a file of that world is part of the save.
static func write_text_atomic(path: String, text: String) -> bool:
	var b := text.to_utf8_buffer()
	return _put(path, b) if _batch != null and path.begins_with(_root + "/") else _write(path, b) and _place(path)

func load_json(file: String) -> Variant:
	var b := _waits("%s/%s" % [dir, file])
	if not b.is_empty(): return JSON.parse_string(b.get_string_from_utf8())
	var f := FileAccess.open("%s/%s" % [dir, file], FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())

# ── a save as one thing ──
const LIST := "save.ready"               # in the world's folder: the files of a save that is whole, on their way to their places

static var failed := false               # the save under way, or the last one, couldn't be written
static var _live := false                # a world is being played
static var _root := ""                   # its folder
static var _batch = null                 # the save under way: path -> true, or null when there is none
static var _chunks: Array[Chunk] = []    # the chunks in it
static var _waiting := {}                # path -> what goes there with the next save (worker threads read chunks from here)
static var _lock := Mutex.new()

## a world opens: what a save that was stopped left behind is put right
static func open(world_dir: String) -> void:
	close()
	_root = world_dir
	if settle(world_dir): _sweep(world_dir)
	_live = true

## a world closes. What still waits belongs to a save that never came: the one before it holds, whole
static func close() -> void:
	_live = false
	_lock.lock()
	_waiting.clear()
	_lock.unlock()

static func begin(world_dir: String) -> void:
	_root = world_dir
	_batch = {}
	_chunks.clear()
	failed = not settle(world_dir)       # (a file of the last save is held by another program: that one first)
	_lock.lock()
	var before := _waiting.duplicate()
	_lock.unlock()
	for path: String in before: _put(path, before[path])

## true: all of it is on the disk now. false: none of it is, and the save before is as it was
static func commit() -> bool:
	var files: Array = _batch.keys()
	_batch = null
	var names := files.map(func(p: String) -> String: return p.trim_prefix(_root + "/"))
	var list := _root + "/" + LIST
	if failed or not _write(list, JSON.stringify(names).to_utf8_buffer()) or not _place(list):
		failed = true
		for p: String in files + [list]: DirAccess.remove_absolute(p + ".tmp")
		for c in _chunks: c.save_dirty = true
		_chunks.clear()
		return false
	_chunks.clear()
	# (from here on it's the new save, even if the rest has to wait until the world is opened again)
	settle(_root)
	_lock.lock()
	for p: String in files:
		if FileAccess.file_exists(p + ".tmp"): _waiting[p] = FileAccess.get_file_as_bytes(p + ".tmp")
		else: _waiting.erase(p)
	_lock.unlock()
	return true

## a save that was whole but not yet in its place: puts it there. true when nothing is left to do
static func settle(world_dir: String) -> bool:
	var list := world_dir + "/" + LIST
	if not FileAccess.file_exists(list): return true
	var names = JSON.parse_string(FileAccess.get_file_as_string(list))
	var done := true
	if names is Array:
		for n in names:
			var path := world_dir + "/" + String(n)
			if ".." in path or not FileAccess.file_exists(path + ".tmp"): continue      # (it's there already)
			done = _place(path) and done
	if done: DirAccess.remove_absolute(list)
	return done

## what a save that never became whole left lying about
static func _sweep(world_dir: String) -> void:
	var at := DirAccess.open(world_dir)
	if at == null: return
	for f in at.get_files():
		if f.ends_with(".tmp"): at.remove(f)
	for d in at.get_directories():
		if d != "map": _sweep(world_dir + "/" + d)

## files that are saved, but not on the disk yet
static func waiting() -> Array:
	_lock.lock()
	var all := _waiting.keys()
	_lock.unlock()
	return all

static func _waits(path: String) -> PackedByteArray:
	_lock.lock()
	var b: PackedByteArray = _waiting.get(path, PackedByteArray())
	_lock.unlock()
	return b

static func _put(path: String, b: PackedByteArray) -> bool:
	if _batch != null:
		if failed: return false          # (it won't be used: no need to fill the disk any further)
		_batch[path] = true
		failed = not _write(path, b)
		return not failed
	if _live and path.begins_with(_root + "/"):
		_lock.lock()
		_waiting[path] = b
		_lock.unlock()
		return true
	return _write(path, b) and _place(path)

## writes it beside the old one and looks whether all of it is there: a full disk cuts it short without a word
static func _write(path: String, b: PackedByteArray) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f != null:
		f.store_buffer(b if SaveRoom.pretend < 0 else SaveRoom.pretended(b))
		var err := f.get_error()
		f.close()
		f = FileAccess.open(tmp, FileAccess.READ)
		if err == OK and f != null and f.get_length() == b.size(): return true
		f = null
	push_warning("WorldSave: can't write " + tmp)
	DirAccess.remove_absolute(tmp)
	return false

static func _place(path: String) -> bool:
	for i in 3:
		if DirAccess.rename_absolute(path + ".tmp", path) == OK: return true
		OS.delay_msec(15)                # (Windows: a virus scanner may be looking at it)
	push_warning("WorldSave: can't replace " + path)
	return false

# ── JSON helpers for vectors ──
static func v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]

static func to_v3(a, def := Vector3.ZERO) -> Vector3:
	if a is Array and a.size() == 3 and a.all(func(n) -> bool: return n is float or n is int):
		var v := Vector3(float(a[0]), float(a[1]), float(a[2]))
		if v.is_finite(): return v
	return def
