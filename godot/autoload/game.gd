extends Node
## Game state machine: MENU → LOADING → PLAYING ⇄ PAUSED / INVENTORY → DEAD.
## Every change goes through set_state(), which refuses moves the table doesn't allow and
## announces "state_changed" {from, to} on the event bus.

enum State { MENU, LOADING, PLAYING, PAUSED, INVENTORY, DEAD }
const NAMES := ["Menu", "Loading", "Playing", "Paused", "Inventory", "GameOver"]
const TRANSITIONS := {
	State.MENU: [State.LOADING],
	State.LOADING: [State.PLAYING, State.MENU],
	State.PLAYING: [State.PAUSED, State.INVENTORY, State.DEAD, State.LOADING, State.MENU],
	State.PAUSED: [State.PLAYING, State.LOADING, State.MENU],
	State.INVENTORY: [State.PLAYING, State.PAUSED, State.DEAD, State.MENU],
	State.DEAD: [State.PLAYING, State.LOADING, State.MENU],
}

const WORLDS_DIR := "user://worlds"

var state: int = State.MENU
## the world being played: {id, name, seed, mode, rules: {difficulty, keep_inventory}, created, last_played}
var world_info := {}
var opening := false          # a world has been picked and is on its way (the menu's camera glides out first)
## shared world clock, kept up to date by main.gd while a world is open
var time_of_day := 0.3        # 0..1 (0 = midnight, 0.5 = noon)
var sun_time := 0.3           # the same by the sun: 0.25 whenever it rises, 0.75 when it sets (world/seasons.gd)
var gloom := 0.0              # 0 a fair sky .. 1 closed over: it rains, or will soon (world/weather.gd; 0 outside the Overworld)
var rain := 0.0               # 0..1 falling now
var daylight := 1.0           # 0 at night .. 1 at day (sun height, smoothed through dusk)

const DIFFICULTIES := ["peaceful", "easy", "normal", "hard"]

func difficulty() -> String:
	return String(world_info.get("rules", {}).get("difficulty", "normal"))

func keep_inventory() -> bool:
	return bool(world_info.get("rules", {}).get("keep_inventory", false))

func is_creative() -> bool:
	return String(world_info.get("mode", "survival")) == "creative"

func world_dir() -> String:
	if visiting(): return "user://visits/%s" % world_info.visit       # (your own map and journal of it; the name is made here)
	return "%s/%s" % [WORLDS_DIR, world_info.get("id", "none")]

func set_state(to: int) -> bool:
	if to == state:
		return true
	if not TRANSITIONS[state].has(to):
		push_warning("Game: %s → %s is not allowed" % [NAMES[state], NAMES[to]])
		return false
	var from := state
	state = to
	opening = false
	Events.emit_event("state_changed", {"from": from, "to": to})
	return true

func is_playing() -> bool:
	return state == State.PLAYING

## the world ticks while playing, in the inventory and while dead; and behind the pause menu too when you aren't alone in it
var together := false
func simulating() -> bool:
	return state == State.PLAYING or state == State.INVENTORY or state == State.DEAD or (together and state == State.PAUSED)

func halted() -> bool: return state == State.PAUSED and not together

## a friend's world (net/guest.gd): nothing of it is ours to save
func visiting() -> bool: return world_info.has("visit")

# ── worlds on disk ──
func list_worlds() -> Array:
	var out := []
	DirAccess.make_dir_recursive_absolute(WORLDS_DIR)
	var dir := DirAccess.open(WORLDS_DIR)
	if dir == null:
		return out
	for id in dir.get_directories():
		var info := _read_info(id)
		if not info.is_empty():
			out.append(info)
	out.sort_custom(func(a, b): return a.get("last_played", 0) > b.get("last_played", 0))
	return out

func _read_info(id: String) -> Dictionary:
	WorldSave.settle("%s/%s" % [WORLDS_DIR, id])      # (a save that was whole when the game stopped takes its place first)
	var f := FileAccess.open("%s/%s/world.json" % [WORLDS_DIR, id], FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}

func save_info(info: Dictionary) -> void:
	if info.has("visit"): return
	DirAccess.make_dir_recursive_absolute("%s/%s" % [WORLDS_DIR, info.id])
	WorldSave.write_text_atomic("%s/%s/world.json" % [WORLDS_DIR, info.id], JSON.stringify(info, "\t"))

const NEWEST_GEN := 4      # (world/journal.gd has the same)
func app_version() -> String: return String(ProjectSettings.get_setting("application/config/version", ""))

## is version a ("1.10.0") above version b ("1.9.2")?
func version_above(a: String, b: String) -> bool:
	var x := a.get_slice("-", 0).split(".")
	var y := b.get_slice("-", 0).split(".")
	for i in 3:
		var p := x[i].to_int() if i < x.size() else 0
		var q := y[i].to_int() if i < y.size() else 0
		if p != q: return p > q
	return false

## a world keeps the newest version that has saved it ("app", since 1.3.0)
func mark_version(info: Dictionary) -> void:
	if not version_above(saved_by(info), app_version()): info["app"] = app_version()
	info["numbers"] = 2

## the version that saved a world. The test builds of Dec 29, 2026 called themselves 1.5.0, and what they were came out as 1.4.0; the
## real 1.5.0 came after. Theirs are the worlds without "numbers"
func saved_by(info: Dictionary) -> String:
	var by := String(info.get("app", ""))
	return "1.4.0" if by == "1.5.0" and not info.has("numbers") else by

## has a newer version than this one saved it (or made its land)?
func is_newer(info: Dictionary) -> bool:
	return int(info.get("gen", 1)) > NEWEST_GEN or version_above(saved_by(info), app_version())

func create_world(world_name: String, seed_text: String, mode: String, rules := {}) -> Dictionary:
	var seed_value: int
	seed_text = seed_text.strip_edges()   # " 42" and "42" are the same world
	if seed_text == "":
		seed_value = randi()
	elif seed_text.is_valid_int():
		seed_value = seed_text.to_int()
	else:
		seed_value = seed_text.hash()
	var now := int(Time.get_unix_time_from_system())
	var info := {"id": "w%d%04d" % [now, randi() % 10000], "name": world_name if world_name != "" else "A new world",
		"seed": seed_value, "mode": mode,
		"rules": {"difficulty": String(rules.get("difficulty", "normal")), "keep_inventory": bool(rules.get("keep_inventory", false))},
		"created": now, "last_played": now, "version": 1, "gen": NEWEST_GEN}   # gen 2: Barrows, gen 3: Drowned Hollows, gen 4: poles and an equator (worlds without "gen" are 1)
	save_info(info)
	return info

func delete_world(id: String) -> void:
	var path := "%s/%s" % [WORLDS_DIR, id]
	_remove_recursive(path)

func _remove_recursive(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for f in dir.get_files():
		dir.remove(f)
	for d in dir.get_directories():
		_remove_recursive(path + "/" + d)
	DirAccess.remove_absolute(path)

## asks the main scene to start playing a world (main.gd listens for "play_world")
func play_world(info: Dictionary) -> void:
	if opening: return        # one is on its way already: a second would have the first one's land saved in its folder
	opening = true
	info.last_played = int(Time.get_unix_time_from_system())
	save_info(info)
	world_info = info
	Events.emit_event("play_world", {"info": info})

func quit_to_menu() -> void:
	Events.emit_event("quit_to_menu", {})
