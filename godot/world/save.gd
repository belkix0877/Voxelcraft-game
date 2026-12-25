class_name WorldSave
extends RefCounted
## Everything a world keeps on disk, under user://worlds/<id>/:
##   world.json            name, seed, mode, rules, time (Game.save_info)
##   chunks/<cx>_<cz>.bin  every chunk the player changed: blocks + metadata, zstd-compressed
##   player.json           position, look, vitals, inventory, spawn point, last death
##   entities.json         furnaces, chests, dropped items, mobs
## Chunk files are read on worker threads while chunks generate (each file is only ever opened by one
## thread at a time: a chunk is written when it unloads and read when it is generated again).

const MAGIC := 0x31434356     # "VCC1"
const FORMAT := 1

var dir := ""

func _init(world_dir: String) -> void:
	dir = world_dir
	DirAccess.make_dir_recursive_absolute(dir + "/chunks")

func chunk_path(cx: int, cz: int) -> String:
	return "%s/chunks/%d_%d.bin" % [dir, cx, cz]

func has_chunk(cx: int, cz: int) -> bool:
	return FileAccess.file_exists(chunk_path(cx, cz))

func save_chunk(c: Chunk) -> bool:
	var raw := c.blocks + c.meta
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var tmp := chunk_path(c.cx, c.cz) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return _failed(tmp)
	f.store_32(MAGIC)
	f.store_32(FORMAT)
	f.store_32(raw.size())
	f.store_32(packed.size())
	f.store_buffer(packed)
	f.close()
	# write then rename, so a crash mid-write never leaves a half chunk behind
	if not _into_place(tmp, chunk_path(c.cx, c.cz), 16 + packed.size()): return false
	c.save_dirty = false
	return true

## replaces a freshly generated chunk's blocks with the saved ones; false if there is no (valid) save
func load_chunk(c: Chunk) -> bool:
	var f := FileAccess.open(chunk_path(c.cx, c.cz), FileAccess.READ)
	if f == null:
		return false
	if f.get_32() != MAGIC or f.get_32() != FORMAT:
		push_warning("WorldSave: unknown chunk format at %d,%d — keeping generated terrain" % [c.cx, c.cz])
		return false
	var raw_size := f.get_32()
	var packed_size := f.get_32()
	# a damaged header must not make us allocate gigabytes: the sizes are known
	if raw_size != Blocks.VOL * 2 or packed_size <= 0 or packed_size > f.get_length() - f.get_position():
		push_warning("WorldSave: damaged chunk %d,%d — keeping generated terrain" % [c.cx, c.cz])
		return false
	var packed := f.get_buffer(packed_size)
	var raw := packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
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
	write_text_atomic("%s/%s" % [dir, file], JSON.stringify(data, "\t"))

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

## writes to "<path>.tmp" and renames it over `path`, so a crash mid-write leaves the old file whole.
## Used for every save file: world data, world.json (Game.save_info) and settings.cfg.
static func write_text_atomic(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return _failed(tmp)
	f.store_string(text)
	f.close()
	return _into_place(tmp, path, text.to_utf8_buffer().size())

static var failed := false     # something couldn't be written; main.gd tells the player, and sets it back

## the new file takes the old one's place, but only if all of it was written: on a full disk it's cut short, and would
## leave a world that can't be opened again. Then the old one stays
static func _into_place(tmp: String, path: String, size: int) -> bool:
	var f := FileAccess.open(tmp, FileAccess.READ)
	var whole := f != null and f.get_length() == size
	f = null
	if whole and DirAccess.rename_absolute(tmp, path) == OK: return true
	return _failed(tmp)

static func _failed(tmp: String) -> bool:
	push_warning("WorldSave: can't write " + tmp)
	DirAccess.remove_absolute(tmp)
	failed = true
	return false

func load_json(file: String) -> Variant:
	var f := FileAccess.open("%s/%s" % [dir, file], FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())

# ── JSON helpers for vectors ──
static func v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]

static func to_v3(a, def := Vector3.ZERO) -> Vector3:
	if a is Array and a.size() == 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return def
