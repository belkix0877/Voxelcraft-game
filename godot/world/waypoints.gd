class_name Waypoints
extends RefCounted
## The world's waypoints (stage 4b): named, coloured markers at a block position in one dimension, each
## shown or hidden, plus the death point (one per world, in the dimension you died in, replaced by the next
## death, cleared when you get back within CLEAR_RADIUS blocks of it). Kept in waypoints.json at the top of
## the world folder (one file for every dimension; each entry names its dimension). A world from before
## waypoints has no file: it simply has none.
##
## Every change announces "waypoints_changed" {} so the compass, minimap and map screen redraw.
## An entry: {id: int, name: String, color: Color, shape: String (SHAPES), pos: Vector3i, dim: String, shown: bool}
## The death point: {pos: Vector3i, dim: String} or {}.

const FILE := "waypoints.json"
const FORMAT := 1
const CLEAR_RADIUS := 3.0          # blocks from the death point that count as "back"
const MAX_NAME := 32

## a fixed, friendly palette that reads on grass, sand, snow, stone and lava alike (and isn't the death red)
static var PALETTE: Array[Color] = [Color("f2b23a"), Color("4fb4f0"), Color("8fd14f"), Color("c084f5"),
	Color("3fd6c0"), Color("f58ac6"), Color("f5e26a"), Color("f0f0f0")]
## what a pin looks like (NavIcons draws them); a file from before shapes, or a name it doesn't know, gives a gem
const SHAPES := ["gem", "house", "pick", "chest", "danger", "star", "portal", "leaf"]
const DEATH_COLOR := Color("e0483a")
const SPAWN_COLOR := Color("f3ecd9")

var list: Array[Dictionary] = []
var death := {}
var _next_id := 1
var _announce := true              # tests and loading turn the event off

## the next free "Waypoint N" (one more than the highest N in use)
func default_name() -> String:
	var n := 0
	for w in list:
		var s := String(w.name)
		if s.begins_with("Waypoint ") and s.substr(9).is_valid_int():
			n = maxi(n, s.substr(9).to_int())
	return "Waypoint %d" % (n + 1)

## the palette colour after the one the newest waypoint used, so a row of new ones comes out varied
func next_color() -> Color:
	if list.is_empty():
		return PALETTE[0]
	var last: Color = list[-1].color
	var i := palette_index(last)
	return PALETTE[(i + 1) % PALETTE.size()] if i >= 0 else PALETTE[list.size() % PALETTE.size()]

static func palette_index(c: Color) -> int:
	for i in PALETTE.size():
		if PALETTE[i].is_equal_approx(c):
			return i
	return -1

func add(pos: Vector3i, dim: String, wp_name := "", color = null, shape := "gem") -> Dictionary:
	var n := wp_name.strip_edges().left(MAX_NAME)
	var w := {"id": _next_id, "name": n if n != "" else default_name(), "color": color if color is Color else next_color(),
		"shape": shape if SHAPES.has(shape) else SHAPES[0], "pos": pos, "dim": dim, "shown": true}
	_next_id += 1
	list.append(w)
	_changed()
	return w

func find(id: int) -> Dictionary:
	for w in list:
		if int(w.id) == id:
			return w
	return {}

func rename(id: int, new_name: String) -> bool:
	var w := find(id)
	var n := new_name.strip_edges().left(MAX_NAME)
	if w.is_empty() or n == "" or n == String(w.name):
		return false
	w.name = n
	_changed()
	return true

func recolor(id: int, c: Color) -> bool:
	var w := find(id)
	if w.is_empty():
		return false
	w.color = c
	_changed()
	return true

## the next palette colour for a waypoint (a colour button cycles through them)
func cycle_color(id: int) -> Color:
	var w := find(id)
	if w.is_empty():
		return Color.WHITE
	var i := palette_index(w.color)
	recolor(id, PALETTE[(i + 1) % PALETTE.size()])
	return w.color

## the next shape for a pin (the map list's shape button cycles through them; back = the one before)
func cycle_shape(id: int, back := false) -> String:
	var w := find(id)
	if w.is_empty():
		return ""
	w.shape = SHAPES[posmod(SHAPES.find(String(w.shape)) + (-1 if back else 1), SHAPES.size())]
	_changed()
	return w.shape

func set_shown(id: int, on: bool) -> bool:
	var w := find(id)
	if w.is_empty() or bool(w.shown) == on:
		return false
	w.shown = on
	_changed()
	return true

func remove(id: int) -> bool:
	for i in list.size():
		if int(list[i].id) == id:
			list.remove_at(i)
			_changed()
			return true
	return false

## every waypoint in a dimension (shown or not), in the order they were made
func in_dim(dim: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w in list:
		if String(w.dim) == dim:
			out.append(w)
	return out

func shown_in(dim: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w in list:
		if String(w.dim) == dim and bool(w.shown):
			out.append(w)
	return out

# ── the death point ──
func set_death(pos: Vector3i, dim: String) -> void:
	death = {"pos": pos, "dim": dim}
	_changed()

func clear_death() -> bool:
	if death.is_empty():
		return false
	death = {}
	_changed()
	return true

func death_in(dim: String) -> bool:
	return not death.is_empty() and String(death.dim) == dim

## clears the death point when `feet` (in `dim`) is back within CLEAR_RADIUS of it; true if it did
func check_death_reached(feet: Vector3, dim: String) -> bool:
	if not death_in(dim):
		return false
	var p: Vector3i = death.pos
	var c := Vector3(p.x + 0.5, p.y, p.z + 0.5)
	if Vector2(feet.x - c.x, feet.z - c.z).length() <= CLEAR_RADIUS and absf(feet.y - c.y) <= CLEAR_RADIUS + 1.0:
		return clear_death()
	return false

# ── saving ──
func to_dict() -> Dictionary:
	var out := []
	for w in list:
		var c: Color = w.color
		var p: Vector3i = w.pos
		out.append({"id": int(w.id), "name": String(w.name), "color": c.to_html(false), "shape": String(w.shape), "pos": [p.x, p.y, p.z],
			"dim": String(w.dim), "shown": bool(w.shown)})
	var d := {"version": FORMAT, "next_id": _next_id, "waypoints": out}
	if not death.is_empty():
		var dp: Vector3i = death.pos
		d.death = {"pos": [dp.x, dp.y, dp.z], "dim": String(death.dim)}
	return d

## reads what to_dict wrote (JSON numbers come back as floats); anything malformed is skipped
func from_dict(d: Dictionary) -> void:
	list.clear()
	death = {}
	_next_id = maxi(1, int(d.get("next_id", 1)))
	var arr: Variant = d.get("waypoints", [])
	if arr is Array:
		for e in arr:
			if not (e is Dictionary):
				continue
			var pos: Variant = _v3i(e.get("pos"))
			if pos == null:
				continue
			var col := Color.from_string(String(e.get("color", "")), PALETTE[0])
			var id := int(e.get("id", _next_id))
			var shape := String(e.get("shape", ""))
			list.append({"id": id, "name": String(e.get("name", "Waypoint")).left(MAX_NAME), "color": col,
				"shape": shape if SHAPES.has(shape) else SHAPES[0], "pos": pos,
				"dim": String(e.get("dim", "over")), "shown": bool(e.get("shown", true))})
			_next_id = maxi(_next_id, id + 1)
	var de: Variant = d.get("death")
	if de is Dictionary:
		var dpos: Variant = _v3i(de.get("pos"))
		if dpos != null:
			death = {"pos": dpos, "dim": String(de.get("dim", "over"))}

static func _v3i(a: Variant) -> Variant:
	if a is Array and a.size() == 3:
		return Vector3i(int(a[0]), int(a[1]), int(a[2]))
	return null

func save(world_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(world_dir)
	var tmp := "%s/%s.tmp" % [world_dir, FILE]
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Waypoints: can't write " + tmp)
		return
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, "%s/%s" % [world_dir, FILE])

## a world's waypoints (none if it has no file yet)
static func load_from(world_dir: String) -> Waypoints:
	var w := Waypoints.new()
	var f := FileAccess.open("%s/%s" % [world_dir, FILE], FileAccess.READ)
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			w._announce = false
			w.from_dict(d)
			w._announce = true
	return w

func _changed() -> void:
	if _announce:
		Events.emit_event("waypoints_changed", {})
