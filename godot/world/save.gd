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
## A save is many files that belong together: begin(), then everything is written, then commit(). Each file is first written
## beside the old one (.tmp) and looked at: is all of it there? Only when every one of them is whole do they take the old ones'
## places. On a full disk none of them does, and the save before stays as it was: with some of them new and some old, what you
## had just put in a chest would be neither in your hands nor in the chest.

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
	var raw := c.blocks + c.meta
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var b := PackedByteArray()
	b.resize(16)
	b.encode_u32(0, MAGIC)
	b.encode_u32(4, FORMAT)
	b.encode_u32(8, raw.size())
	b.encode_u32(12, packed.size())
	b.append_array(packed)
	if not _put(chunk_path(c.cx, c.cz), b): return false
	c.save_dirty = false
	if _batch != null: _chunks.append(c)
	return true

## replaces a freshly generated chunk's blocks with the saved ones; false if there is no (valid) save
func load_chunk(c: Chunk) -> bool:
	var b := _waits(chunk_path(c.cx, c.cz))
	if b.is_empty():
		var f := FileAccess.open(chunk_path(c.cx, c.cz), FileAccess.READ)
		if f == null:
			return false
		b = f.get_buffer(mini(f.get_length(), Blocks.VOL * 4))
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
static var failed := false               # the save under way, or the last one, didn't fit
static var _live := false                # a world is being played
static var _root := ""                   # its folder
static var _batch = null                 # the save under way: path -> true, or null when there is none
static var _chunks: Array[Chunk] = []    # the chunks in it
static var _waiting := {}                # path -> what didn't fit, or belongs with it (worker threads read chunks from here)
static var _lock := Mutex.new()

static func open(world_dir: String) -> void:
	close()
	_root = world_dir
	_live = true

## a world closes. What still waits didn't fit: the save before it holds
static func close() -> void:
	_live = false
	failed = false
	_lock.lock()
	_waiting.clear()
	_lock.unlock()

static func begin(world_dir: String) -> void:
	_root = world_dir
	_batch = {}
	_chunks.clear()
	failed = false
	_lock.lock()
	var before := _waiting.duplicate()
	_lock.unlock()
	for path: String in before: _put(path, before[path])

## true: all of it is on the disk now. false: none of it is, and the save before is as it was
static func commit() -> bool:
	var files: Array = _batch.keys()
	_batch = null
	if failed:
		for p: String in files: DirAccess.remove_absolute(p + ".tmp")
		for c in _chunks: c.save_dirty = true
		_chunks.clear()
		return false
	_chunks.clear()
	for p: String in files:
		var there := _place(p)
		_lock.lock()
		if there: _waiting.erase(p)
		else: _waiting[p] = FileAccess.get_file_as_bytes(p + ".tmp")      # (another program holds it: with the next save)
		_lock.unlock()
	return true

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
	if not (_live and failed) and _write(path, b) and _place(path):
		_lock.lock()
		_waiting.erase(path)
		_lock.unlock()
		return true
	if not _live or not path.begins_with(_root + "/"): return false
	# the disk is full while you play: a chunk that goes out of range stays in memory until a save fits, and so do those after it
	failed = true
	_lock.lock()
	_waiting[path] = b
	_lock.unlock()
	return true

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
	if a is Array and a.size() == 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return def
