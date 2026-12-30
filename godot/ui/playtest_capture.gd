class_name PlaytestCapture
extends Node
## Playtest builds only (exported with the "playtest" feature: tools/godot_export.sh with PLAYTEST=1): while a world
## is open, saves a screenshot of the game every second (HUD and menus included) to the player's
## game's folder, under playtest_shots/<date>_<world>/, with a shots.log line per picture: the time, where
## the player stood, the frame rate and the graphics preset, and contact sheets (sheet_01.jpg, ...) small enough to
## send in one go. Nothing is taken in the game menu. A small "REC" mark in the corner shows it's on.
## Normal builds never create this node (main.gd checks OS.has_feature("playtest")).

const INTERVAL := 1.0
const KEEP := 60            # a minute of play: older pictures go, and the contact sheets before the last one
const MAX_WIDTH := 1600     # larger windows are scaled down so a picture stays around 150-300 KB
const TILE_W := 240         # contact sheets (sheet_01.jpg, ...): SHEET_COLS x SHEET_ROWS small pictures each, a few
const SHEET_COLS := 8       # hundred KB, so a whole session fits in one message; number and time in each corner
const SHEET_ROWS := 6
const SHEET_EVERY := 6      # rewritten every this many pictures, and when the world closes
const FREEZE_MS := 400.0     # a frame this long gets its own line in the log, at once
const ROOT := "user://playtest_shots"

var main: Node
var folder := ""
var _t := 3.0               # first picture a few seconds after the world appears
var _n := 0
var _busy := false
var _task := -1
var _label: Label
var _sheet: Image = null       # the contact sheet being filled (only the worker touches it while _busy)
var _sheet_no := 0
var _sheet_n := 0              # pictures on it
var _sheet_saved := 0
var _prev_us := 0              # the slowest frame since the last picture, and what took it (Perf.last)
var _worst_ms := 0.0
var _worst_why := ""

## on in playtest exports, or when the game is started with "-- --playtest" (any build, e.g. from a terminal)
static func enabled() -> bool:
	return OS.has_feature("playtest") or "--playtest" in OS.get_cmdline_user_args()

## a new Survival world named "boss test" (playtest builds only) starts you ready for the Mire Warden: full iron, an
## iron sword, a bow, blocks, food, and a pin on the map at the nearest Drowned Hollow; and a Bramble Horn the Thornback
## answers (the Barrow Knight counts as beaten)
static func boss_kit(m: Node) -> bool:
	if String(Game.world_info.get("name", "")).strip_edges().to_lower() != "boss test" or m.player.creative:
		return false
	var inv: Inventory = m.inventory
	for i in 4:
		inv.armor[i] = Items.mk_stack(_named("Iron " + ["Helmet", "Chestplate", "Leggings", "Boots"][i]), 1)
	var ids := Data.item_ids
	for s in [[_named("Iron Sword"), 1], [int(ids.BOW), 1], [Blocks.COBBLE, 64], [Blocks.COBBLE, 64], [int(ids.STEAK), 24], [_named("Iron Pickaxe"), 1],
			[int(Data.block_ids.TORCH), 32], [int(ids.ARROW), 64], [Blocks.COBBLE, 64], [int(ids.BRAMBLE_HORN), 1]]:
		inv.add(int(s[0]), int(s[1]))
	inv.changed()
	Progression.progress()["knight"] = true
	if m.world.gen.gen_version >= 3 and m.nav != null:
		var p: Vector3 = m.player.position
		var h: Dictionary = m.world.gen.structures.hollows.nearest(p.x, p.z, 2400.0)
		if not h.is_empty():
			var pool: Vector2i = h.pool
			m.nav.waypoints.add(Vector3i(pool.x, int(h.pool_top), pool.y), Dims.OVER, "Drowned Hollow", null, "danger")
	Events.emit_event("toast", {"text": "Boss test: you have the gear, and the map has a pin"})
	return true

## what the guide of the 1.4 test build asks for, in the order it lies in the pack: the first nine are the hotbar
const TRY_KIT := [["Iron Axe", 1], ["Iron Sword", 1], ["Sidearm", 1], ["Revolver", 1], ["Scattergun", 1], ["Repeater", 1], ["Long Rifle", 1], ["Bow", 1],
	["Amber Rod", 1], ["Worm", 16], ["Creel", 1], ["Rounds", 320], ["Shells", 96], ["Arrow", 64], ["Steak", 24], ["Torch", 32], ["Iron Pickaxe", 1],
	["Cobblestone", 64], ["Basalt", 14], ["Ember Striker", 1], ["Ember Effigy", 1]]
## and what the 1.5 one asks for beside it, to share out: a "try 1.5" world is for playing it with friends
const TOGETHER_KIT := [["Bedroll", 4], ["Chest", 2], ["Iron Sword", 3], ["Iron Axe", 3], ["Flintlock", 1]]

## a new Survival world named "try 1.4" or "try 1.5" (playtest builds only) starts you with every weapon, a rod, iron armour, what the way to the
## Cinder Tyrant takes, and a pin on the map at the nearest river
static func try_kit(m: Node) -> bool:
	var called := String(Game.world_info.get("name", "")).strip_edges().to_lower()
	if called not in ["try 1.4", "try 1.5"] or m.player.creative: return false
	var inv: Inventory = m.inventory
	for i in 4:
		inv.armor[i] = Items.mk_stack(_named("Iron " + ["Helmet", "Chestplate", "Leggings", "Boots"][i]), 1)
	for s: Array in TRY_KIT + (TOGETHER_KIT if called == "try 1.5" else []): inv.add(_named(s[0]), s[1])
	inv.changed()
	var at := river_near(m.world.gen, m.player.position.x, m.player.position.z)
	if m.nav != null and at != Vector2i.MAX:
		m.nav.waypoints.add(Vector3i(at.x, Blocks.SEA + 1, at.y), Dims.OVER, "River", null, "leaf")
	Events.emit_event("toast", {"text": "You have the gear, and the map has a pin at the river"})
	return true

## the nearest running water in a river's bed, or MAX: none within 800 blocks
static func river_near(gen, x: float, z: float) -> Vector2i:
	for r in range(8, 800, 8):
		var n := maxi(8, r / 4)
		for k in n:
			var p := Vector2(x, z) + Vector2.from_angle(TAU * k / n) * r
			if gen.river_way(p.x, p.y).length() > 0.3 and gen.surface_height(floori(p.x), floori(p.y)) < Blocks.SEA - 1: return Vector2i(p.floor())
	return Vector2i.MAX

## Keys for seeing in minutes what takes days (playtest builds only): K brings a thunderstorm, N lets a day go by, as
## if you had slept through it: burnt ground heals, unused paths grass over, ivy climbs; L shows the land about you as if you
## had cared for it, then as if you had stripped it, then as it is; I grows the village you stand in; O brings a Mossling that knows you well
## enough to go digging; Y turns the year on by half a month; H says where the nearest beast with a name lives, and again: it's night;
## U jams the gun in your hand. A key you bound yourself stays yours.
func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or Game.state != Game.State.PLAYING: return
	if not event.physical_keycode in [KEY_K, KEY_N, KEY_L, KEY_I, KEY_O, KEY_Y, KEY_H, KEY_U]: return
	for a in InputMap.get_actions():
		if not a.begins_with("ui_") and event.is_action(a): return
	var said := not_with_friends(event.physical_keycode)
	if said != "":
		Events.emit_event("toast", {"text": said})
		return
	match event.physical_keycode:
		KEY_K: said = storm_comes(main)
		KEY_N: said = day_goes_by(main)
		KEY_L: said = land_turns(main)
		KEY_I: said = village_grows(main)
		KEY_O: said = mossling_comes(main)
		KEY_Y: said = year_turns(main)
		KEY_H: said = beast_known(main)
		KEY_U: said = gun_jams(main)
	Events.emit_event("toast", {"text": said})

## the world is the host's to change, and what a guest's game isn't told of (the year, the care of the land) nobody changes while friends are here
static func not_with_friends(key: Key) -> String:
	if key == KEY_U: return ""
	if Game.visiting(): return "Play test: only the host can press this one"
	return "Play test: not while friends are here" if Game.together and key in [KEY_Y, KEY_L] else ""

## nobody can judge a movement they see once in a hundred shots
static func gun_jams(m) -> String:
	var s = m.weapons.held()
	if not Guns.is_gun(s): return "Play test: take a gun in your hand first"
	s.jam = true
	m.inventory.changed()
	return "Play test: a case is stuck in it. Pull the trigger, then R"

static func year_turns(m) -> String:
	if not _outdoors(m) or m.seasons == null: return "Play test: no seasons here"
	m.seasons.from = posmod(m.seasons.from + Seasons.MONTH / 2, Seasons.YEAR)
	m.seasons.move(float(m.day) + m.time_of_day, m.player.position, true)
	m.seasons.settle()
	return "Play test: %s. Lakes take a few seconds. Y again: five days on" % m.seasons.date()

## the nearest one you haven't found is on the map, as if a villager had told you. Told already: it's ten at night, when they are all out.
## At night: six of the ordinary kind come up at you
static func beast_known(m) -> String:
	if not _outdoors(m) or m.beasts == null: return "Play test: they only live in the Overworld"
	if Game.daylight < 0.3: return hill_night(m)
	var at: Vector3 = m.player.position
	for r: Dictionary in m.beasts.around(at.x, at.z, 3000.0):
		if BeastManager.note_of(r.id).has("found"): continue
		var way := BeastManager.home_of(r) - Vector2(at.x, at.z)
		var where := "%s is about %d blocks to the %s" % [BeastManager.title(r), roundi(way.length() / 10.0) * 10, Barrows.direction_word(way.x, way.y)]
		if not BeastManager.note_of(r.id).has("told"):
			m.beasts._note(r.id, "told")
			Events.emit_event("journal_changed", {})
			return "Play test: %s, and on your map. H again: it's night, and once more: company" % where
		m.time_of_day = 22.0 / 24.0
		return "Play test: it's ten at night. %s" % where
	return "Play test: you've found every one round here"

const HILL_FOES := ["zombie", "skeleton", "zombie", "zombie", "skeleton", "zombie"]
const HILL_FAR := 14.0

## what the guide's night on a hill needs: six at most of those it brought live at a time, however often you press
static func hill_night(m) -> String:
	if Game.difficulty() == "peaceful": return "Play test: nothing comes on Peaceful"
	var here := 0
	for x in m.mobs.mobs:
		if x.has_meta("hill") and x.alive(): here += 1
	if here >= HILL_FOES.size(): return "Play test: they're on their way to you"
	var way := downhill(m.world, m.player.position)
	var came := 0
	if way != Vector2.ZERO:
		var at := hill_spots(m.world, m.player.position, way)
		for i in at.size():
			if here + came >= HILL_FOES.size() or m.mobs.mobs.size() >= MobManager.MAX_MOBS: break
			var x: Mob = m.mobs.spawn(HILL_FOES[i], at[i])
			if x == null: continue
			x.set_meta("hill", true)
			came += 1
	if came == 0: return "Play test: no ground round here for them to come over. Try a few steps on"
	return "Play test: %d of them, from the %s" % [came, Barrows.direction_word(way.x, way.y)]

## the side with the most ways up to you, and of those the one that falls away most; ZERO: none
static func downhill(world: VoxelWorld, from: Vector3) -> Vector2:
	var best := 0.0
	var out := Vector2.ZERO
	for k in 16:
		var way := Vector2.from_angle(TAU * k / 16.0)
		var at := hill_spots(world, from, way)
		var score := at.size() * 100.0
		for q in at: score += clampf(from.y - q.y, -12.0, 12.0) / 6.0
		if not at.is_empty() and score > best:
			best = score
			out = way
	return out

## up to six places over a quarter of the circle round `way`, from which one can walk to you
static func hill_spots(world: VoxelWorld, from: Vector3, way: Vector2) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for off: float in [0.0, -2.0, 2.0]:      # (a line too steep to walk: another two blocks nearer or farther on one that isn't)
		for i in HILL_FOES.size():
			if out.size() >= HILL_FOES.size(): break
			var d := way.rotated((i / float(HILL_FOES.size() - 1) - 0.5) * PI / 2.0)
			var y := floori(from.y + 0.1)
			for n in range(1, int(HILL_FAR + off) + 1):
				y = _step_on(world, floori(from.x + d.x * n), y, floori(from.z + d.y * n))
				if y < 0: break
			if y >= 0: out.append(Vector3(floorf(from.x + d.x * (HILL_FAR + off)) + 0.5, y + 0.05, floorf(from.z + d.y * (HILL_FAR + off)) + 0.5))
	return out

## where feet are one column on, walking outwards from height y: coming back it's one block up at most; -1: no way
static func _step_on(world: VoxelWorld, x: int, y: int, z: int) -> int:
	for h in range(y + 3, y - 2, -1):       # (down a drop from there is no trouble for them)
		if not world.is_solid(x, h - 1, z): continue
		if world.is_solid(x, h, z) or world.is_solid(x, h + 1, z): return -1
		return h if world.get_block(x, h, z) not in [Blocks.WATER, Blocks.LAVA] else -1
	return -1

static func _outdoors(m) -> bool:
	return m.world != null and m.weather != null and (m.dims == null or m.dims.dim == Dims.OVER)

## the village you stand in has grown up, and you have what a first blueprint takes
static func village_grows(m) -> String:
	if not _outdoors(m) or m.towns == null: return "Play test: there's no village here"
	for v: Dictionary in m.towns._near(): m.towns._meet(v)
	var id: String = ""
	for v: String in m.towns.known:
		if Vector2(m.towns.known[v].x - m.player.position.x, m.towns.known[v].z - m.player.position.z).length() < Towns.REACH: id = v
	if id == "": return "Play test: walk into a village first"
	var town: bool = m.towns.rank(id) >= 2
	if town: return town_grows(m, id)
	m.towns._rise(id, 2)
	var inv: Inventory = m.interaction.inv
	if inv.count(Surveyor.quill()) == 0: inv.add(Surveyor.quill(), 1)
	for e: Array in [[Blocks.PLANKS, 128], [Blocks.LOG, 32], [Blocks.COBBLE, 64], [Blocks.GLASS, 16], [Blocks.TORCH, 16], [int(Data.item_ids.DOOR), 1], [Blocks.BED, 1], [Blocks.CHEST, 2]]: inv.add(e[0], e[1])
	inv.changed()
	return "Play test: %s has grown up, and you have a Surveyor's Quill and something to build with. I again: a town" % m.towns.known[id].name

## pressed again there: it's a town, with a tower and the map maker who lives in it, and you have the amber they ask for
static func town_grows(m, id: String) -> String:
	if not m.towns.has_map_maker(id):
		var at := _plot(m.world, m.towns.known[id])
		if at.y < 1: return "Play test: there's no room for a tower here"
		var bed := raise_tower(m.world, at)
		m.towns.beds[id][bed] = ""
		m.towns.known[id].people.append({"prof": "mapmaker", "x": at.x + 2.5, "y": at.y, "z": at.z - 0.5, "vi": int(m.towns.known[id].next), "bed": bed})
		m.care._back.append([id, int(m.towns.known[id].next)])
		m.towns.known[id].next = int(m.towns.known[id].next) + 1
		m.towns._tell_structures()
	if m.towns.rank(id) < 3: m.towns._rise(id, 3)
	var inv: Inventory = m.interaction.inv
	inv.add(int(Data.item_ids.AMBER), 40)
	inv.changed()
	return "Play test: %s is a town. The map maker lives in the new tower: look for the blue coat" % m.towns.known[id].name

## the most level place for a tower, not too near the well: the corner of it, or y 0
static func _plot(w: VoxelWorld, k: Dictionary) -> Vector3i:
	var best := Vector3i.ZERO
	var least := 5
	for far in range(12, 40, 3):
		for a in 24:
			var x := int(k.x) + roundi(cos(TAU * a / 24.0) * far) - 2
			var z := int(k.z) + roundi(sin(TAU * a / 24.0) * far) - 2
			var lo := 999
			var hi := 0
			for dz in range(-3, 6):
				for dx in range(-1, 6):
					if hi - lo >= least and hi > 0: break
					var y := Spawner.ground_y(w, x + dx, z + dz)
					var free := y > Blocks.SEA and w.get_block(x + dx, y, z + dz) in Blueprint.SOIL
					lo = mini(lo, y if free else -99)
					hi = maxi(hi, y)
			if hi - lo < least:
				least = hi - lo
				best = Vector3i(x, hi + 1, z)
	for dz in range(-2, 5):                    # (earth under it and in front of the door where the ground falls away)
		for dx in 5:
			if best.y < 1: break
			for y in range(Spawner.ground_y(w, best.x + dx, best.z + dz) + 1, best.y): w.set_block(best.x + dx, y, best.z + dz, Blocks.DIRT)
	return best

## a tower of planks, five by five, with a ladder up to a room with windows all round. Gives back where the bed is
static func raise_tower(w: VoxelWorld, at: Vector3i) -> Vector3i:
	for y in range(-1, 12):
		for z in 5:
			for x in 5:
				var wall := x == 0 or z == 0 or x == 4 or z == 4
				var post := (x == 0 or x == 4) and (z == 0 or z == 4)
				var id := Blocks.AIR
				if y == -1 or y == 11 or y == 6 or wall: id = Blocks.COBBLE if y < 1 and wall else (Blocks.LOG if post else Blocks.PLANKS)
				if y in [8, 9] and wall and not post: id = Blocks.GLASS
				w.set_block(at.x + x, at.y + y, at.z + z, id)
	for y in 7: w.set_block(at.x + 3, at.y + y, at.z + 3, Structures.LADDER, 2)
	w.set_block(at.x + 2, at.y, at.z, Structures.DOOR, 2)
	w.set_block(at.x + 2, at.y + 1, at.z, Structures.DOOR, 2 | Structures.DOOR_TOP)
	w.set_block(at.x + 1, at.y, at.z + 1, Blocks.TORCH)
	w.set_block(at.x + 3, at.y + 7, at.z + 1, Blocks.TORCH)
	w.set_block(at.x + 1, at.y + 7, at.z + 1, Structures.BOOKSHELF)
	var bed := Vector3i(at.x + 1, at.y + 7, at.z + 3)
	w.set_block(bed.x, bed.y, bed.z, Blocks.BED)
	return bed

## your Mossling, or a new one beside you, is fit and has the bond it takes to go digging; and you have something for its lunch
static func mossling_comes(m) -> String:
	if not _outdoors(m) or m.mobs == null: return "Play test: Mosslings live in the Overworld"
	var pet: Mossling = null
	for x: Mob in m.mobs.mobs:
		if x is Mossling and x.owned: pet = x
	if pet == null:
		var at: Vector3 = m.player.position
		for i in 8:
			var x := floori(at.x + cos(TAU * i / 8.0) * 2.0)
			var z := floori(at.z + sin(TAU * i / 8.0) * 2.0)
			pet = m.mobs.spawn("mossling", Vector3(x + 0.5, Spawner.ground_y(m.world, x, z) + 1, z + 0.5)) as Mossling
			if pet != null: break
		if pet == null: return "Play test: there's no room for a Mossling here"
		pet.befriend()
	if pet.downed or not pet.trip.is_empty(): return "Play test: %s isn't here now. N lets a day go by" % pet.pet_name
	pet.hp = pet.max_hp
	pet.limp = false
	if pet.bond() < 2: pet.add_bond(Mossling.BOND_2 - pet.bond_xp)
	var inv: Inventory = m.interaction.inv
	inv.add(int(Data.item_ids.APPLE), 5)
	inv.changed()
	return "Play test: %s knows you well now. Crouch and right-click it with an empty hand" % pet.pet_name

static func storm_comes(m) -> String:
	if not _outdoors(m): return "Play test: there's no weather here"
	var s: Storm = m.weather.storm
	if s.thunder and s.stage in [Storm.LIGHT, Storm.FULL]: return "Play test: this is the storm"
	s.brews = true
	s.enter(Storm.GATHER)
	s.timer = 40.0
	s.length = 40.0
	return "Play test: a thunderstorm is gathering"

static func day_goes_by(m) -> String:
	if not _outdoors(m): return "Play test: days only go by in the Overworld"
	m.day += 1
	m.weather.storm.skip(1200.0)
	return "Play test: a day went by. It's day %d" % m.day

## only how it looks: what you've really done to it (Care.land) isn't touched, and that is what's saved
static func land_turns(m) -> String:
	if not _outdoors(m) or m.care == null: return "Play test: the land only changes in the Overworld"
	var care: Care = m.care
	var turn := (int(care.get_meta("turn", 0)) + 1) % 3
	care.set_meta("turn", turn)
	var all := care.shown.duplicate()
	care.shown.clear()
	for r: Vector2i in care.land: care.shown[r] = snappedf(care.land[r][1], Care.STEP)
	if turn > 0:
		var here := Care.region(m.player.position.x, m.player.position.z)
		for z in range(-3, 4):
			for x in range(-3, 4): care.shown[here + Vector2i(x, z)] = 100.0 if turn == 1 else -100.0
	all.merge(care.shown)
	for r: Vector2i in all: care._repaint(r)
	care.draw_map()
	return ["Play test: the land as you've really treated it", "Play test: the land as if you'd looked after it for weeks", "Play test: the land as if you'd stripped it bare"][turn]

static func _named(item: String) -> int:
	for k in Data.items:
		if String(Data.items[k].get("name", "")) == item:
			return int(k)
	for id in range(1, Data.blocks.size()):
		if String(Data.blocks[id].name) == item: return id
	return 0

## the session folder for a world: playtest_shots/2026-12-19_1430_My World (characters a file name can't hold
## are replaced)
static func session_folder(world_name: String, unix_time: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(unix_time)
	var safe := world_name.strip_edges()
	for ch in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		safe = safe.replace(ch, "_")
	if safe == "":
		safe = "world"
	return "%s/%04d-%02d-%02d_%02d%02d_%s" % [ROOT, d.year, d.month, d.day, d.hour, d.minute, safe.left(40)]

## a picture's file name: shot_0001.jpg, shot_0002.jpg, ...
static func shot_name(n: int) -> String:
	return "shot_%04d.jpg" % n

## the size a picture is saved at: the window's, scaled down to at most MAX_WIDTH wide
static func saved_size(w: int, h: int) -> Vector2i:
	if w <= MAX_WIDTH:
		return Vector2i(w, h)
	return Vector2i(MAX_WIDTH, maxi(1, roundi(float(h) * MAX_WIDTH / w)))

func _ready() -> void:
	var info: Dictionary = Game.world_info
	folder = session_folder(String(info.get("name", "world")), int(Time.get_unix_time_from_system()))
	DirAccess.make_dir_recursive_absolute(folder)
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_label = Label.new()
	_label.text = "● REC playtest"
	_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3, 0.85))
	_label.add_theme_font_size_override("font_size", 13)
	_label.offset_left = 8      # top-left: the compass and minimap use the top centre and right
	_label.offset_top = 4
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)
	Events.emit_event("toast", {"text": "Playtest build: a screenshot every second (the last minute is kept) goes to " + ProjectSettings.globalize_path(folder)})

func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _prev_us > 0:
		var ms := float(now - _prev_us) / 1000.0
		if ms > FREEZE_MS:
			_log("%s  FREEZE %.0f ms (%s) window %s" % [Time.get_datetime_string_from_system(), ms, _top_systems(),
				"in front" if DisplayServer.window_is_focused() else "behind"])
		if ms > _worst_ms:
			_worst_ms = ms
			_worst_why = _top_systems()
	_prev_us = now
	_t -= dt
	if _t > 0.0 or _busy:
		return
	_t = INTERVAL
	if Game.state == Game.State.PAUSED or Game.state == Game.State.MENU or Game.state == Game.State.LOADING:
		return      # the game menu: 23 of the first 32 pictures the player sent were of it
	if not DisplayServer.window_is_focused() or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		return
	_capture()

func _capture() -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	var s := saved_size(img.get_width(), img.get_height())
	_n += 1
	var path := "%s/%s" % [folder, shot_name(_n)]
	var n := _n
	var clock := Time.get_time_string_from_system().left(5)
	var line := "%s  %s  %s\n" % [shot_name(_n), Time.get_datetime_string_from_system(), _status()]
	_busy = true
	# shrinking and JPEG encoding take a few tens of milliseconds: off the main thread, so the game doesn't hitch
	_task = WorkerThreadPool.add_task(func() -> void:
		if s.x != img.get_width():
			img.resize(s.x, s.y, Image.INTERPOLATE_BILINEAR)
		img.save_jpg(path, 0.85)
		_add_tile(img, n, clock)
		_done.call_deferred(line))

func _done(line: String) -> void:
	_busy = false
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)   # already finished: just releases the task
		_task = -1
	_log(line.strip_edges())
	if _n > KEEP:
		DirAccess.remove_absolute("%s/%s" % [folder, shot_name(_n - KEEP)])
	if _sheet_no > 2 and FileAccess.file_exists("%s/sheet_%02d.jpg" % [folder, _sheet_no - 2]):
		DirAccess.remove_absolute("%s/sheet_%02d.jpg" % [folder, _sheet_no - 2])

## the window going behind and coming back, for freezes that are macOS holding a covered window
func _notification(what: int) -> void:
	if folder == "":
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_log("%s  window %s" % [Time.get_datetime_string_from_system(), "in front" if what == NOTIFICATION_APPLICATION_FOCUS_IN else "behind"])

func _log(line: String) -> void:
	var f := FileAccess.open(folder + "/shots.log", FileAccess.READ_WRITE if FileAccess.file_exists(folder + "/shots.log") else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_string(line + "\n")
		f.close()

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_save_sheet()

## puts a picture on the contact sheet (on the worker, after the full-size one is saved)
func _add_tile(img: Image, n: int, clock: String) -> void:
	var th := maxi(1, roundi(float(TILE_W) * img.get_height() / img.get_width()))
	if _sheet == null or _sheet_n >= SHEET_COLS * SHEET_ROWS or _sheet.get_height() != th * SHEET_ROWS:
		_save_sheet()
		_sheet = Image.create(TILE_W * SHEET_COLS, th * SHEET_ROWS, false, Image.FORMAT_RGB8)
		_sheet_no += 1
		_sheet_n = 0
		_sheet_saved = 0
	var t: Image = img.duplicate()
	t.resize(TILE_W, th, Image.INTERPOLATE_BILINEAR)
	t.convert(Image.FORMAT_RGB8)
	var at := Vector2i(_sheet_n % SHEET_COLS * TILE_W, _sheet_n / SHEET_COLS * th)
	_sheet.blit_rect(t, Rect2i(0, 0, TILE_W, th), at)
	stamp(_sheet, at, "%d %s" % [n, clock])
	_sheet_n += 1
	if _sheet_n - _sheet_saved >= SHEET_EVERY:
		_save_sheet()

func _save_sheet() -> void:
	if _sheet != null and _sheet_n > _sheet_saved:
		_sheet.save_jpg("%s/sheet_%02d.jpg" % [folder, _sheet_no], 0.8)
		_sheet_saved = _sheet_n

## small numbers drawn straight into an image (a worker thread can't use the game's fonts): 0-9, ':' and ' '
static var GLYPHS := {      # (read by a job: see test_worker_tables_not_read_only)
	"0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [7, 1, 7, 4, 7], "3": [7, 1, 7, 1, 7], "4": [5, 5, 7, 1, 1],
	"5": [7, 4, 7, 1, 7], "6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 2, 2], "8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 7],
	":": [0, 2, 0, 2, 0], " ": [0, 0, 0, 0, 0]}
static func stamp(img: Image, at: Vector2i, text: String) -> void:
	const PX := 2
	img.fill_rect(Rect2i(at, Vector2i(text.length() * 4 * PX + 2 * PX, 7 * PX)), Color.BLACK)
	for i in text.length():
		var g: Array = GLYPHS.get(text[i], GLYPHS[" "])
		for y in 5:
			for x in 3:
				if int(g[y]) & (4 >> x):
					img.fill_rect(Rect2i(at + Vector2i(1 + i * 4 + x, 1 + y) * PX, Vector2i(PX, PX)), Color.WHITE)

## where the player is and how the game runs, for the log
func _status() -> String:
	var parts: Array[String] = []
	var p = main.get("player") if main else null
	if p is Node3D:
		var pos: Vector3 = p.global_position
		parts.append("pos %d %d %d" % [roundi(pos.x), roundi(pos.y), roundi(pos.z)])
	var dims = main.get("dims") if main else null
	if dims != null:
		parts.append("dim %s" % String(dims.get("dim")))
	parts.append("fps %d" % Engine.get_frames_per_second())
	var w = main.get("world") if main else null
	parts.append("physics %.0f ms" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0))
	parts.append("worst frame %.0f ms (%s)%s" % [_worst_ms, _worst_why, (" jobs %d" % w.pending_jobs()) if w != null else ""])
	_worst_ms = 0.0
	parts.append("peaks %s" % _over(Perf.peak, 3.0))
	parts.append("preset %s" % String(Settings.get_value("preset")))
	parts.append("%dx%d" % [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y])
	return "  ".join(parts)

## the systems that took most of the last frame, for the log ("world apply 12, far 3"; "-" when none took 1 ms)
static func _top_systems() -> String:
	return _over(Perf.last, 1.0)

static func _over(b: Dictionary, least: float) -> String:
	var ks := b.keys().filter(func(k): return float(b[k]) >= least)
	ks.sort_custom(func(a, c): return float(b[a]) > float(b[c]))
	return ", ".join(ks.slice(0, 4).map(func(k): return "%s %.0f" % [k, float(b[k])])) if not ks.is_empty() else "-"
