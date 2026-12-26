class_name WorldMap
extends Node
## The explored map (stage 4b). Keeps a 16 × 16-pixel colour tile for each loaded chunk of the current
## dimension (MapColors.tile, made on worker threads) and copies every tile into two places:
##   - the explored map: regions of 32 × 32 chunks (512 × 512 px), saved as map/<dim>/<rx>_<rz>.png in the
##     world folder with the game's save (only the regions that changed), read back lazily (on a worker
##     thread) when a tile lands in them or the map screen shows them, and dropped from memory when far away
##   - the minimap's window: one MINI_CHUNKS-chunk square image used as a wrap-around (toroidal) texture —
##     chunk (cx, cz) always lives in slot (cx mod N, cz mod N), so walking only rewrites the slots of chunks
##     that came into range; the minimap's shader samples it with repeat and masks what's outside the window.
## A chunk's tile is made when it first shows (it has a mesh), again when one of its blocks changes
## ("block_changed": the chunk, and the one south/east of it when the change is on that edge, as their
## height shading looks at this one), and once more when a north/west neighbour arrives after it.
## Frame cost: a scan of the loaded chunks every SCAN_SECONDS, at most MAX_JOBS jobs of BATCH chunks in
## flight, blits of finished tiles, and the minimap texture re-uploaded at most every UPLOAD_SECONDS.

const REGION := 32                 # chunks per region side
const RPX := REGION * 16           # region image size in pixels (blocks)
const MINI_CHUNKS := 32            # the minimap window, in chunks per side
const MINI_PX := MINI_CHUNKS * 16
const SCAN_SECONDS := 0.25
const UPLOAD_SECONDS := 0.2
const MAX_JOBS := 2
const BATCH := 12
const KEEP_REGIONS := 12           # regions kept in memory before far, saved ones are dropped

var world: VoxelWorld
var world_dir := ""
var dim := "over"
var tiles := {}                    # Vector2i chunk -> Image (16×16 RGBA8), loaded chunks only
var full := {}                     # Vector2i chunk -> true when its tile was made with both north/west neighbours
var regions := {}                  # Vector2i region -> Region
var region_files := {}             # Vector2i region -> true: saved on disk for this dimension (map screen)
var mini_img: Image
var mini_tex: ImageTexture
var mini_center := Vector2i(1 << 20, 0)   # the chunk the window is centred on
var focus := Vector3.ZERO          # the player's position (set by Navigation every frame)
var tiles_made := 0                # (tests and the F3 screen)

var _queue := {}                   # Vector2i chunk -> true: waiting for a (re)build
var _in_flight := {}               # Vector2i chunk -> true: in a job right now
var _tasks := {}                   # WorkerThreadPool task id -> true
var _done: Array = []              # [gen, key, bytes, full]
var _region_done: Array = []       # [gen, region key, Image or null]
var _mutex := Mutex.new()
var _gen := 0                      # bumped when the dimension changes: older results are dropped
var _scan_t := 0.0
var _upload_t := 0.0
var _mini_dirty := false
var _evict_t := 5.0
var _save_task := -1               # the worker writing the last save's PNGs

class Region:
	var img: Image = null          # null while it is being read from disk
	var loading := false
	var dirty := false             # changed since it was saved
	var tex: ImageTexture = null   # for the map screen (with mipmaps)
	var tex_dirty := true
	var pending: Array = []        # [chunk key, Image] tiles waiting for the image to load

func setup(w: VoxelWorld, dir: String, d: String) -> void:
	world = w
	world_dir = dir
	MapColors.build()
	mini_img = Image.create(MINI_PX, MINI_PX, false, Image.FORMAT_RGBA8)
	mini_img.fill(Color(0, 0, 0, 0))
	mini_tex = ImageTexture.create_from_image(mini_img)
	_set_dim(d)
	Events.on("block_changed", _on_block_changed)

func _exit_tree() -> void:
	Events.off("block_changed", _on_block_changed)
	shutdown()

func region_dir(d := dim) -> String:
	return "%s/map/%s" % [world_dir, d]

func region_path(r: Vector2i, d := dim) -> String:
	return "%s/%d_%d.png" % [region_dir(d), r.x, r.y]

static func chunk_region(k: Vector2i) -> Vector2i:
	return Vector2i(floori(k.x / float(REGION)), floori(k.y / float(REGION)))

# ── the dimension ──
## follows the player into another dimension: what was explored here is saved, everything else starts afresh
func set_dim(d: String) -> void:
	if d == dim:
		return
	save()
	_set_dim(d)

func _set_dim(d: String) -> void:
	shutdown()
	_gen += 1
	dim = d
	tiles.clear()
	full.clear()
	regions.clear()
	_queue.clear()
	_in_flight.clear()
	mini_img.fill(Color(0, 0, 0, 0))
	mini_center = Vector2i(1 << 20, 0)
	_mini_dirty = true
	region_files.clear()
	if not DirAccess.dir_exists_absolute(region_dir()):
		return
	for f in DirAccess.get_files_at(region_dir()):
		if f.ends_with(".png"):
			var parts := f.trim_suffix(".png").split("_")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				region_files[Vector2i(parts[0].to_int(), parts[1].to_int())] = true

# ── every frame (Navigation calls it) ──
func update(dt: float) -> void:
	if world == null:
		return
	var t := Perf.start()
	_recenter_mini()
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = SCAN_SECONDS
		_scan()
	_dispatch()
	_apply_done()
	_upload_t -= dt
	if _mini_dirty and _upload_t <= 0.0:
		_upload_t = UPLOAD_SECONDS
		_mini_dirty = false
		mini_tex.update(mini_img)
	_evict_t -= dt
	if _evict_t <= 0.0:
		_evict_t = 5.0
		_evict()
	Perf.add("map", t)

## new chunks that have shown, and tiles of chunks that went away
func _scan() -> void:
	for k in tiles.keys():
		if not world.chunks.has(k):
			tiles.erase(k)
			full.erase(k)
	for key in world.chunks:
		var k: Vector2i = key
		var c: Chunk = world.chunks[k]
		if c.shown_seq <= 0 or c.stage != Chunk.Stage.READY:
			continue
		if not tiles.has(k) and not _queue.has(k) and not _in_flight.has(k):
			_queue[k] = true
			# the chunks south and east of it shade their edge from this one
			for n in [Vector2i(k.x + 1, k.y), Vector2i(k.x, k.y + 1)]:
				if tiles.has(n) and not full.has(n):
					_queue[n] = true
		elif tiles.has(k) and not full.has(k) and not _queue.has(k) and not _in_flight.has(k):
			if _ready_at(Vector2i(k.x, k.y - 1)) and _ready_at(Vector2i(k.x - 1, k.y)):
				_queue[k] = true

func _ready_at(k: Vector2i) -> bool:
	var c: Chunk = world.chunks.get(k)
	return c != null and c.stage == Chunk.Stage.READY

func _on_block_changed(d: Dictionary) -> void:
	if world == null:
		return
	var p: Vector3i = d.pos
	var k := Vector2i(p.x >> 4, p.z >> 4)
	if tiles.has(k) or _in_flight.has(k):
		_queue[k] = true
	if (p.x & 15) == 15 and tiles.has(Vector2i(k.x + 1, k.y)):
		_queue[Vector2i(k.x + 1, k.y)] = true
	if (p.z & 15) == 15 and tiles.has(Vector2i(k.x, k.y + 1)):
		_queue[Vector2i(k.x, k.y + 1)] = true

## hands queued chunks to worker threads, nearest first within each batch
func _dispatch() -> void:
	if _queue.is_empty() or _tasks.size() >= MAX_JOBS:
		return
	var pc := Vector2i(floori(focus.x / 16.0), floori(focus.z / 16.0))
	while not _queue.is_empty() and _tasks.size() < MAX_JOBS:
		var keys := _queue.keys()
		var order := PackedInt64Array()
		if keys.size() > BATCH:
			# the closest ones first: distance and index packed in one int, sorted natively
			order.resize(keys.size())
			for i in keys.size():
				var kk: Vector2i = keys[i]
				order[i] = ((kk - pc).length_squared() << 20) | i
			order.sort()
		var batch := []
		for j in keys.size():
			if batch.size() >= BATCH:
				break
			var k: Vector2i = keys[int(order[j] & 0xFFFFF) if not order.is_empty() else j]
			_queue.erase(k)
			if _in_flight.has(k):
				_queue[k] = true      # still being made: again once that job is back
				continue
			var c: Chunk = world.chunks.get(k)
			if c == null or c.stage != Chunk.Stage.READY:
				continue
			var n: Chunk = world.chunks.get(Vector2i(k.x, k.y - 1))
			var w: Chunk = world.chunks.get(Vector2i(k.x - 1, k.y))
			var snap := MapColors.snapshot(c, n, w)
			snap.key = k
			batch.append(snap)
			_in_flight[k] = true
		if batch.is_empty():
			return
		var id := WorkerThreadPool.add_task(_job.bind(batch, _gen), false, "map tiles")
		_tasks[id] = true

## (worker thread) makes the tiles of a batch of chunks
func _job(batch: Array, gen: int) -> void:
	var out: Array = []
	for snap: Dictionary in batch:
		var full_n: bool = snap.n_blocks != null and snap.w_blocks != null
		out.append([gen, snap.key, MapColors.tile(snap), full_n])
	_mutex.lock()
	_done.append_array(out)
	_mutex.unlock()

func _apply_done() -> void:
	for id in _tasks.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_tasks.erase(id)
	_mutex.lock()
	var done := _done
	_done = []
	var rdone := _region_done
	_region_done = []
	_mutex.unlock()
	for r in rdone:
		if int(r[0]) == _gen:
			_region_loaded(r[1], r[2])
	for e in done:
		var k: Vector2i = e[1]
		if int(e[0]) != _gen:
			continue
		_in_flight.erase(k)
		if not world.chunks.has(k):
			continue
		var img := Image.create_from_data(16, 16, false, Image.FORMAT_RGBA8, e[2])
		put_tile(k, img, bool(e[3]))

## stores a finished tile: the loaded set, its region (the explored map) and the minimap window
func put_tile(k: Vector2i, img: Image, with_neighbours := true) -> void:
	tiles[k] = img
	if with_neighbours:
		full[k] = true
	else:
		full.erase(k)
	tiles_made += 1
	_blit_region(k, img)
	if _in_window(k):
		mini_img.blit_rect(img, Rect2i(0, 0, 16, 16), _slot(k))
		_mini_dirty = true

# ── the minimap window ──
func _slot(k: Vector2i) -> Vector2i:
	return Vector2i(posmod(k.x, MINI_CHUNKS) * 16, posmod(k.y, MINI_CHUNKS) * 16)

func _in_window(k: Vector2i, center := mini_center) -> bool:
	var h := MINI_CHUNKS / 2
	return k.x >= center.x - h and k.x < center.x + h and k.y >= center.y - h and k.y < center.y + h

## the window follows the player's chunk: slots of chunks that came into range get their tile (or clear)
func _recenter_mini() -> void:
	var pc := Vector2i(floori(focus.x / 16.0), floori(focus.z / 16.0))
	if pc == mini_center:
		return
	var old := mini_center
	mini_center = pc
	var h := MINI_CHUNKS / 2
	var far := absi(pc.x - old.x) >= MINI_CHUNKS or absi(pc.y - old.y) >= MINI_CHUNKS
	if far:
		mini_img.fill(Color(0, 0, 0, 0))
	for z in range(pc.y - h, pc.y + h):
		for x in range(pc.x - h, pc.x + h):
			var k := Vector2i(x, z)
			if not far and _in_window(k, old):
				continue
			var t: Image = tiles.get(k)
			if t != null:
				mini_img.blit_rect(t, Rect2i(0, 0, 16, 16), _slot(k))
			else:
				mini_img.fill_rect(Rect2i(_slot(k), Vector2i(16, 16)), Color(0, 0, 0, 0))
	_mini_dirty = true
	_upload_t = 0.0

## the world position (blocks, x/z) at the window's top-left corner and its size, for the minimap shader
func mini_window() -> Rect2:
	var h := MINI_CHUNKS / 2
	return Rect2((mini_center.x - h) * 16, (mini_center.y - h) * 16, MINI_PX, MINI_PX)

# ── regions (the explored map) ──
func _blit_region(k: Vector2i, img: Image, under := false) -> void:
	var rk := chunk_region(k)
	var r: Region = regions.get(rk)
	if r == null:
		r = Region.new()
		regions[rk] = r
		if region_files.has(rk):
			_load_region_async(rk, r)
		else:
			r.img = _blank_region()
	if r.img == null:
		r.pending.append([k, img, under])
		return
	_paste(r, k, img, under)

## under: only where nothing has been explored yet
static func _paste(r: Region, k: Vector2i, img: Image, under: bool) -> void:
	var at := Vector2i(posmod(k.x, REGION) * 16, posmod(k.y, REGION) * 16)
	if under:
		var both := img.duplicate() as Image
		both.blend_rect(r.img, Rect2i(at, Vector2i(16, 16)), Vector2i.ZERO)
		img = both
	r.img.blit_rect(img, Rect2i(0, 0, 16, 16), at)
	r.dirty = true
	r.tex_dirty = true

## a chunk somebody has drawn for you (world/charts.gd): it shows until you've been there yourself
func sketch(k: Vector2i, img: Image) -> void:
	_blit_region(k, img, true)

static func _blank_region() -> Image:
	var img := Image.create(RPX, RPX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img

func _load_region_async(rk: Vector2i, r: Region) -> void:
	r.loading = true
	var path := region_path(rk)
	var gen := _gen
	var id := WorkerThreadPool.add_task(func() -> void:
		var img := Image.load_from_file(path) if FileAccess.file_exists(path) else null
		if img != null:
			img.convert(Image.FORMAT_RGBA8)
			if img.get_width() != RPX or img.get_height() != RPX:
				img = null
		_mutex.lock()
		_region_done.append([gen, rk, img])
		_mutex.unlock(), false, "map region")
	_tasks[id] = true

func _region_loaded(rk: Vector2i, img: Image) -> void:
	var r: Region = regions.get(rk)
	if r == null:
		return
	r.loading = false
	r.img = img if img != null else _blank_region()
	r.tex_dirty = true
	for p in r.pending:
		_paste(r, p[0], p[1], p[2])
	r.pending.clear()

## (map screen) a region's texture, or null when nothing was explored there. Starts reading it from disk
## the first time it is asked for; returns null until it has arrived.
func region_texture(rk: Vector2i) -> Texture2D:
	var r: Region = regions.get(rk)
	if r == null:
		if not region_files.has(rk):
			return null
		r = Region.new()
		regions[rk] = r
		_load_region_async(rk, r)
		return null
	if r.img == null:
		return null
	if r.tex == null or r.tex_dirty:
		r.tex_dirty = false
		var m := r.img.duplicate() as Image
		m.generate_mipmaps()
		if r.tex == null or r.tex.get_size() != Vector2(RPX, RPX):
			r.tex = ImageTexture.create_from_image(m)
		else:
			r.tex.update(m)
	return r.tex

## every region that has something in it (saved or in memory)
func known_regions() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k in region_files:
		out.append(k)
	for k in regions:
		if not region_files.has(k):
			out.append(k)
	return out

## the explored colour at a block (x, z), or transparent (map screen: what's under the cursor)
func color_at(x: int, z: int) -> Color:
	var r: Region = regions.get(chunk_region(Vector2i(x >> 4, z >> 4)))
	if r == null or r.img == null:
		return Color(0, 0, 0, 0)
	return r.img.get_pixel(posmod(x, RPX), posmod(z, RPX))

## waits for the loading regions (tests, and before saving)
func finish_loading() -> void:
	for id in _tasks.keys():
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
	_apply_done()

## writes the regions that changed since the last save. The PNGs are encoded on a worker thread (each one took
## ~40 ms on the main thread, a hitch at every autosave while exploring); a region still loading from disk keeps
## its new tiles until the next save, and shutdown() writes whatever is left before the world closes
func save() -> int:
	if world_dir == "":
		return 0
	_wait_save()
	var jobs := []
	for key in regions:
		var r: Region = regions[key]
		if r.img == null or not r.dirty:
			continue
		jobs.append([r.img.duplicate(), region_path(key)])
		r.dirty = false
		region_files[key] = true
	if jobs.is_empty():
		return 0
	DirAccess.make_dir_recursive_absolute(region_dir())
	_save_task = WorkerThreadPool.add_task(_write_pngs.bind(jobs), false, "save map")
	return jobs.size()

static func _write_pngs(jobs: Array) -> void:
	for j in jobs:
		var path: String = j[1]
		var tmp := path + ".tmp.png"
		if (j[0] as Image).save_png(tmp) == OK:
			DirAccess.rename_absolute(tmp, path)
		else:
			push_error("WorldMap: can't write " + tmp)

## blocks until the last save's PNGs are on disk (tests; shutdown does it too)
func wait_saved() -> void:
	_wait_save()

func _wait_save() -> void:
	if _save_task != -1:
		WorkerThreadPool.wait_for_task_completion(_save_task)
		_save_task = -1

## drops regions far from the player that are saved and not needed (memory)
func _evict() -> void:
	if regions.size() <= KEEP_REGIONS:
		return
	if _save_task != -1 and not WorkerThreadPool.is_task_completed(_save_task):
		return
	var pr := chunk_region(Vector2i(floori(focus.x / 16.0), floori(focus.z / 16.0)))
	for key in regions.keys():
		var r: Region = regions[key]
		var rk: Vector2i = key
		if r.dirty or r.loading or not r.pending.is_empty() or maxi(absi(rk.x - pr.x), absi(rk.y - pr.y)) <= 1:
			continue
		regions.erase(rk)
		if regions.size() <= KEEP_REGIONS:
			return

## waits for every worker job (before the world goes away or the dimension changes)
func shutdown() -> void:
	for id in _tasks.keys():
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
	_mutex.lock()
	var rdone := _region_done
	_region_done = []
	_done.clear()
	_mutex.unlock()
	for r in rdone:
		if int(r[0]) == _gen:
			_region_loaded(r[1], r[2])
	_in_flight.clear()
	# the world is closing or the dimension changing: nothing explored is lost
	save()
	_wait_save()
