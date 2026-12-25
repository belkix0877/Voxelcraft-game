class_name SaveRoom
extends RefCounted
## Disk space kept for saves (the player's wish). Two files of nothing, but really on the disk, beside the worlds: made at the
## first start, by a worker, where there's plenty. When a save doesn't fit the first is given up by itself, and the player is
## told; the second when the disk is full once more and they choose to overwrite their last save (main.gd). Both are taken back
## when there's room again.

const SIZE := 16 << 20                   # each. A changed chunk takes 1 to 3 KB, one filled at random 18: a thousand of them at least
const PARTS := 2
const ROOM := 48 << 20                   # only taken where this much is free
const LOW := 16 << 20                    # with less than this free the player is warned

static var path := "user://space_kept_for_saves_%d.bin"
static var pretend := -1                 # tests: a disk with this much free
static var _task := -1
static var _stop := false

## bytes free where the worlds are, or -1 when nobody knows
static func free_space() -> int:
	if pretend >= 0: return pretend
	if OS.get_name() == "Windows":          # (there Godot 4.3 looks at the drive the game was started from, and the worlds may be on another)
		var said := []
		if OS.execute("cmd.exe", ["/c", "dir", "/-c", "/ad", OS.get_user_data_dir().replace("/", "\\")], said) == 0 and not said.is_empty():
			var n := last_number(String(said[0]))
			if n >= 0: return n
	var d := DirAccess.open(path.get_base_dir())
	return d.get_space_left() if d != null else -1

## "5 Dir(s)  47810138112 bytes free", in whatever language: the last number there is, or -1
static func last_number(text: String) -> int:
	var r := RegEx.create_from_string("\\d+").search_all(text)
	return int(r[-1].get_string()) if not r.is_empty() else -1

static func low() -> bool:
	var n := free_space()
	return n >= 0 and n < LOW

## how many of the two are there
static func held() -> int:
	var n := 0
	for i in PARTS:
		var f := FileAccess.open(path % i, FileAccess.READ)
		n += int(f != null and f.get_length() == SIZE)
	return n

## takes the space, or takes it back, when there's plenty. Cheap when there's nothing to do
static func keep() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task): return
		stop()
	if held() == PARTS or free_space() < ROOM: return
	_stop = false
	_task = WorkerThreadPool.add_task(_fill, false, "space for saves")

static func _fill() -> void:
	# (noise: a disk that packs its files would make nothing of zeros)
	var noise := Crypto.new().generate_random_bytes(1 << 20)
	for n in PARTS:
		var f := FileAccess.open(path % n, FileAccess.READ)
		if f != null and f.get_length() == SIZE: continue
		var part := path % n + ".part"
		f = FileAccess.open(part, FileAccess.WRITE)
		if f == null: return
		for i in SIZE >> 20:
			if _stop: break
			f.store_buffer(noise)
		f.close()
		f = FileAccess.open(part, FileAccess.READ)
		var whole := f != null and f.get_length() == SIZE
		f = null
		if _stop or not whole or DirAccess.rename_absolute(part, path % n) != OK:
			DirAccess.remove_absolute(part)
			return

## the game closes, or needs the space: whoever is still writing leaves off
static func stop() -> void:
	_stop = true
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1

## gives one of them to whoever saves. false when there was none
static func give_up() -> bool:
	stop()
	for i in PARTS:
		if FileAccess.file_exists(path % i) and DirAccess.remove_absolute(path % i) == OK:
			if pretend >= 0: pretend += SIZE
			return true
	return false

## tests: as much of it as the pretended disk still takes
static func pretended(b: PackedByteArray) -> PackedByteArray:
	var n := mini(b.size(), pretend)
	pretend -= n
	return b.slice(0, n)
