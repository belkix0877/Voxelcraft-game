extends Node
## The Field Journal: quest progress for one world (main.gd makes one per world, next to Navigation).
## The quests come from assets/data/quests.json (Data.tables.quests): chapters, each with quests that have
## tasks and rewards. This node listens to gameplay events, counts each task, marks a quest complete when
## all its tasks are done and its "requires" quests are complete ("toast" + a "chime"), and hands out the
## rewards when the player claims them in the book (ui/journal_screen.gd; J, or the Share button).
##
## Task kinds and what counts them:
##   collect {item, count}  the most of the item held at once (checked on "inventory_changed")
##   craft {item, count}    "item_crafted" {id, count} from the crafting grids (ui/slot_logic.gd)
##   place {block, count}   "block_placed" {id, pos} (player/interaction.gd)
##   kill {mob, count}      "mob_killed" {type, by_player} when by_player is true
##   boss {type}            "mob_killed" for "tyrant" or "wyrm"
##   visit {dim}            "dimension_changed" {dim}: "ember" or "sky"
##   trick {points}         "trick_landed" {points}: points in total
##   trade {count}          "villager_trade" {count} (ui/trade_panel.gd)
##   town {what}, plan {what}  a village: "home", "moved", "village"; a blueprint: "drawn", "set", "built"
##   year {what, count}     "year" {what, count?}: "harvest", "glasshouse" (wheat), "coat" (a sheep's), "ice" (blocks walked),
##                          "equator" (crossed), "midnight_sun" (seen). A quest's "season" (0 spring .. 3 winter) is when it
##                          can be done: until then it isn't the one to show first
##   waypoint {count}       how many waypoints you have ("waypoints_changed")
## It also keeps the Barrow rumours villagers tell you ("barrow_rumour" {text, x, z, rx, rz}, world gen 2).
## An "item", "block" or "mob" may be a list: any of them counts. Locked quests still count, so a quest you
## already did the work for completes the moment it unlocks. In creative nothing counts.
##
## Saved as journal.json in the world folder (main.gd save_game). Sends "journal_changed" {} after any
## change so the open book redraws, and "open_journal" {journal} when the key is pressed.

const FILE := "journal.json"
const EVENTS := ["journal_asked", "inventory_changed", "item_crafted", "block_placed", "mob_killed", "dimension_changed",
	"trick_landed", "villager_trade", "waypoints_changed", "barrow_rumour", "barrow_reached", "sky_sign", "town", "plan", "year"]
const MAX_FILE := 1 << 20

var inv: Inventory = null
var creative := false
var dir := ""                 # the world folder ("" in tests that don't save)
var nav = null                # Navigation, for the waypoint count
var player: Node3D = null     # where reward overflow drops
var progress := {}            # quest id -> Array of counts, one per task
var done := {}                # quest id -> true
var claimed := {}             # quest id -> true
var hinted := false           # the "J to open the journal" hint was shown in this world
var towns: Towns = null       # the villages you know (world/towns.gd)
var care: Care = null         # how the land is (world/care.gd)
var beasts: BeastManager = null      # the ones with a name (world/beasts.gd)
var fishes = null                    # and the old fish (entities/fishes.gd)
var signs := {}               # what you've seen the sky foretell: a key of SIGNS -> true
var rumours := {}             # "rx:rz" -> {"text", "x", "z", "hx", "hz", "hr"}: Barrows a villager told you about
                             # (and "hollow…": the Drowned Hollow you heard of when the Thornback fell)
                              # (world gen 2); hx, hz, hr: the map's search circle (it holds the Barrow, off-centre)
var _fns := {}

static var _name_keys := {}   # "WOODEN_PICKAXE" -> 110, from the item names

func setup(p_inv: Inventory, p_creative: bool, p_dir: String, p_nav = null, p_player: Node3D = null) -> void:
	inv = p_inv
	creative = p_creative
	dir = p_dir
	nav = p_nav
	player = p_player
	if dir != "":
		load_file()
	for ev in EVENTS:
		var fn := Callable(self, "_on_" + ev)
		_fns[ev] = fn
		Events.on(ev, fn)

func _exit_tree() -> void:
	for ev in _fns:
		Events.off(ev, _fns[ev])
	_fns.clear()

## the pause menu's row for it
func _on_journal_asked(_d: Dictionary) -> void:
	if inv != null and Game.is_playing(): Events.emit_event("open_journal", {"journal": self})

func _unhandled_input(event: InputEvent) -> void:
	if inv == null or not Game.is_playing():
		return
	if event.is_action_pressed("journal") and not event.is_echo():
		Events.emit_event("open_journal", {"journal": self})
		get_viewport().set_input_as_handled()

# ── the book's contents ──
## the chapters as the open world can have them: a quest's "gen" is the first world generation with what it asks for (2:
## Barrows, 3: Drowned Hollows, 4: poles and an equator), so an older world leaves it out, and nothing there waits for it. With no world open
## (or in a new one) that's everything.
static func chapters() -> Array:
	var t = Data.tables.get("quests", {})
	var all: Array = t.get("chapters", []) if t is Dictionary else []
	var gen := NEWEST_GEN if Game.world_info.is_empty() else int(Game.world_info.get("gen", 1))
	if gen >= NEWEST_GEN:
		return all
	if not is_same(_old_from, all):
		_old_from = all
		_old_chapters = {}
	if not _old_chapters.has(gen):
		_old_chapters[gen] = _chapters_for(all, gen)
	return _old_chapters[gen]

const NEWEST_GEN := 4
static var _old_chapters := {}   # gen -> the chapters without what that world can't have
static var _old_from: Array = []

static func _chapters_for(all: Array, gen: int) -> Array:
	var gone := {}
	for c in all:
		for q in c.get("quests", []):
			if int(q.get("gen", 1)) > gen:
				gone[String(q.id)] = true
	var out := []
	for c in all:
		var c2: Dictionary = c.duplicate()
		c2.quests = []
		for q in c.get("quests", []):
			if gone.has(String(q.id)):
				continue
			var q2: Dictionary = q.duplicate()
			q2.requires = (q.get("requires", []) as Array).filter(func(r) -> bool: return not gone.has(String(r)))
			c2.quests.append(q2)
		if gen < 2 and c.has("old_text"):
			c2.text = c.old_text
		out.append(c2)
	return out

static func all_quests() -> Array:
	var out := []
	for c in chapters():
		out.append_array(c.get("quests", []))
	return out

static func quest(id: String) -> Dictionary:
	for q in all_quests():
		if String(q.get("id", "")) == id:
			return q
	return {}

## an item or block key ("COAL", "TORCH", "WOODEN_PICKAXE") to its id; 0 if there is none
static func item_id(key: String) -> int:
	if Data.item_ids.has(key):
		return int(Data.item_ids[key])
	if Data.block_ids.has(key):
		return int(Data.block_ids[key])
	if _name_keys.is_empty():
		for id in Data.items:
			_name_keys[name_key(String(Data.items[id].get("name", "")))] = int(id)
	return int(_name_keys.get(key, 0))

## "Wooden Pickaxe" -> "WOODEN_PICKAXE"
static func name_key(n: String) -> String:
	var out := ""
	for ch in n.to_upper():
		out += ch if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")

## a task's item, block or mob field as a list
static func refs(v) -> Array:
	return v if v is Array else [v]

static func ids_of(v) -> Array:
	return refs(v).map(func(k): return item_id(String(k)))

static func task_target(t: Dictionary) -> int:
	match String(t.get("kind", "")):
		"visit", "boss", "barrow", "town", "plan": return 1
		"trick": return maxi(1, int(t.get("points", 1)))
	return maxi(1, int(t.get("count", 1)))

## what a task is about, for its progress bar ("Oak Log", "Zombie", "Trick points")
static func task_label(t: Dictionary) -> String:
	if t.has("label"):
		return String(t.label)
	match String(t.get("kind", "")):
		"collect", "craft":
			return Data.name_of(item_id(String(refs(t.get("item", ""))[0])))
		"place":
			return Data.name_of(item_id(String(refs(t.get("block", ""))[0])))
		"kill", "boss":
			var key := String(refs(t.get("mob", t.get("type", "")))[0])
			var m = Data.tables.get("mobs", {}).get(key, {})
			return String(m.get("name", key.capitalize())) if m is Dictionary else key.capitalize()
		"visit":
			return Dims.display_name(String(t.get("dim", "")))
		"trick": return "Trick points"
		"trade": return "Trades"
		"waypoint": return "Waypoints"
	return ""

## the verb in front of the label: "Collect", "Craft", "Place", "Defeat", "Reach"...
static func task_verb(t: Dictionary) -> String:
	return {"collect": "Have", "craft": "Craft", "place": "Place", "kill": "Defeat", "boss": "Defeat",
		"visit": "Reach", "barrow": "Reach", "trick": "Land", "trade": "Make", "waypoint": "Add"}.get(String(t.get("kind", "")), "")

static func icon_of(q: Dictionary) -> int:
	return item_id(String(q.get("icon", "")))

# ── state ──
func task_progress(id: String, i: int) -> int:
	var p: Array = progress.get(id, [])
	return int(p[i]) if i < p.size() else 0

func is_unlocked(id: String) -> bool:
	for r in quest(id).get("requires", []):
		if not done.has(String(r)):
			return false
	return true

## "locked", "active", "done" (ready to claim) or "claimed"
func status(id: String) -> String:
	if claimed.has(id):
		return "claimed"
	if done.has(id):
		return "done"
	return "active" if is_unlocked(id) else "locked"

## the quests still waiting for theirs to be done ("Finish Timber first")
func missing_requires(id: String) -> Array:
	var out := []
	for r in quest(id).get("requires", []):
		if not done.has(String(r)):
			out.append(String(r))
	return out

## the quest to show first: a reward that waits for you, else what to do next. That's First Light until it's done, then
## whatever the quest you finished last leads to, else what's open in its chapter; "" when nothing is left
func next_quest() -> String:
	var open := {}               # active quest -> its chapter
	var home := {}               # quest -> its chapter
	var cs := chapters()
	for i in cs.size():
		for q in cs[i].get("quests", []):
			var id := String(q.id)
			home[id] = i
			var st := status(id)
			if st == "done": return id
			# (nobody comes to fight you on Peaceful: such a quest can't be next)
			if st == "active" and not (bool(q.get("foes", false)) and Game.difficulty() == "peaceful") and in_season(q):
				open[id] = i
	if open.is_empty(): return ""
	var ids := open.keys()
	if int(open[ids[0]]) == 0: return ids[0]
	var last := done.keys()
	last.reverse()
	for d in last:
		for id in ids:
			if (quest(id).get("requires", []) as Array).has(d): return id
		for id in ids:
			if int(open[id]) == int(home.get(d, -1)): return id
	return ids[0]

## a quest of one season can be done now (or there's no telling)
static func in_season(q: Dictionary) -> bool:
	var s := Seasons.current
	return not q.has("season") or s == null or s.season() == int(q.season)

## a reward with something to eat in it that waits to be claimed
func food_waiting() -> bool:
	for q in all_quests():
		if status(String(q.id)) == "done" and (q.get("rewards", []) as Array).any(func(r) -> bool: return Items.food_of(item_id(String(r.item))) > 0):
			return true
	return false

func unclaimed() -> int:
	var n := 0
	for id in done:
		if not claimed.has(id):
			n += 1
	return n

## Vector2i(done, total) for a chapter
func chapter_counts(c: Dictionary) -> Vector2i:
	var qs: Array = c.get("quests", [])
	var n := 0
	for q in qs:
		if done.has(String(q.id)):
			n += 1
	return Vector2i(n, qs.size())

# ── counting ──
func _bump(kind: String, match_fn: Callable, amount: int, absolute := false) -> void:
	if creative or amount <= 0:
		return
	var changed := false
	for q in all_quests():
		var id := String(q.id)
		if done.has(id):
			continue
		var tasks: Array = q.get("tasks", [])
		var p: Array = progress.get(id, [])
		p.resize(tasks.size())
		for i in tasks.size():
			var t: Dictionary = tasks[i]
			if String(t.get("kind", "")) != kind or not match_fn.call(t):
				continue
			var target := task_target(t)
			var before := int(p[i]) if p[i] != null else 0
			var now := mini(target, maxi(before, amount) if absolute else before + amount)
			if now != before:
				p[i] = now
				changed = true
		for i in p.size():
			if p[i] == null:
				p[i] = 0
		progress[id] = p
	if changed:
		_progressed()

## after any task moved on: the one-time hint, completions, and a redraw of the open book
func _progressed() -> void:
	if not hinted:
		hinted = true
		Events.emit_event("toast", {"text": "Your Field Journal has quests to follow · {journal} to open", "icon": item_id("TORCH")})
	check()
	Events.emit_event("journal_changed", {})

## marks every quest whose tasks are all done and whose required quests are complete; repeats so a chain
## that was already finished completes at once. Returns how many completed.
func check() -> int:
	if creative:
		return 0
	_count_held()
	var n := 0
	var finished: Array = []
	var again := true
	while again:
		again = false
		for q in all_quests():
			var id := String(q.id)
			if done.has(id) or not is_unlocked(id):
				continue
			var tasks: Array = q.get("tasks", [])
			var ok := true
			for i in tasks.size():
				if task_progress(id, i) < task_target(tasks[i]):
					ok = false
					break
			if ok:
				done[id] = true
				finished.append(q)
				n += 1
				again = true
	if not finished.is_empty():
		_announce(finished)
	return n

## a toast per quest, or one for the lot when several finish together (an old world's first look at the
## journal can finish half a chapter at once) and a single chime
func _announce(qs: Array) -> void:
	if qs.size() <= 2:
		for q in qs:
			Events.emit_event("toast", {"text": "Quest complete: %s · {journal} Journal" % String(q.get("title", "")), "icon": icon_of(q)})
	else:
		Events.emit_event("toast", {"text": "%d quests complete · {journal} Journal" % qs.size(), "icon": icon_of(qs[0])})
	Events.emit_event("sfx", {"name": "chime"})
	Events.emit_event("journal_changed", {})

## collect and waypoint tasks count what you have right now (the best so far sticks)
## how many of the items the player carries: the inventory plus what's inside satchels in it
static func carried(i: Inventory, ids: Array) -> int:
	var n := i.count(ids)
	for st in i.slots:
		if st is Dictionary and st.get("bag") is Array:
			for inner in st.bag:
				if inner is Dictionary and ids.has(int(inner.id)):
					n += int(inner.count)
	return n

func _count_held() -> void:
	for q in all_quests():
		var id := String(q.id)
		if done.has(id):
			continue
		var tasks: Array = q.get("tasks", [])
		for i in tasks.size():
			var t: Dictionary = tasks[i]
			var have := -1
			match String(t.get("kind", "")):
				"collect":
					if inv != null:
						have = carried(inv, ids_of(t.get("item", "")))
				"boss":       # beaten before the journal asked for it (an older version): the world remembers
					var type := String(t.get("type", ""))
					for rec in ["progress", "bosses"]:
						if bool((Game.world_info.get(rec, {}) as Dictionary).get(type, false)):
							have = 1
				"waypoint":
					if nav != null and nav.get("waypoints") != null:
						have = nav.waypoints.list.size()
			if have > task_progress(id, i):
				var p: Array = progress.get(id, [])
				p.resize(tasks.size())
				for j in p.size():
					if p[j] == null:
						p[j] = 0
				p[i] = mini(have, task_target(t))
				progress[id] = p

func _on_inventory_changed(_d: Dictionary) -> void:
	if creative or inv == null:
		return
	var before := progress.duplicate(true)
	_count_held()
	if progress != before:
		_progressed()

func _on_waypoints_changed(_d: Dictionary) -> void:
	_on_inventory_changed(_d)

func _on_item_crafted(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	_bump("craft", func(t): return ids_of(t.get("item", "")).has(id), int(d.get("count", 1)))

func _on_block_placed(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	_bump("place", func(t): return ids_of(t.get("block", "")).has(id), 1)

func _on_mob_killed(d: Dictionary) -> void:
	var type := String(d.get("type", ""))
	_bump("boss", func(t): return String(t.get("type", "")) == type, 1)
	if bool(d.get("by_player", false)):
		_bump("kill", func(t): return refs(t.get("mob", "")).has(type), 1)

func _on_dimension_changed(d: Dictionary) -> void:
	var dim := String(d.get("dim", ""))
	_bump("visit", func(t): return String(t.get("dim", "")) == dim, 1)

func _on_trick_landed(d: Dictionary) -> void:
	if not bool(d.get("bailed", false)):
		_bump("trick", func(_t): return true, int(d.get("points", 0)))

func _on_villager_trade(d: Dictionary) -> void:
	_bump("trade", func(_t): return true, int(d.get("count", 1)))

## BarrowManager: the player set foot in a Barrow's halls, its crypts or its open vault ("where")
func _on_barrow_reached(d: Dictionary) -> void:
	var where := String(d.get("where", ""))
	_bump("barrow", func(t): return String(t.get("where", "")) == where, 1)

## a village you know: a home stands ready, somebody moved in, it has grown ("what")
func _on_town(d: Dictionary) -> void:
	_bump("town", func(t): return String(t.get("what", "")) == String(d.get("what", "")), 1)
	Events.emit_event("journal_changed", {})

## what you did with the year ("what", and how much of it)
func _on_year(d: Dictionary) -> void:
	_bump("year", func(t): return String(t.get("what", "")) == String(d.get("what", "")), int(d.get("count", 1)))

## a blueprint: drawn up, set out, or it stands ("what")
## (set out where it stands already, or all laid by hand, it's no work of a builder's)
func _on_plan(d: Dictionary) -> void:
	if String(d.get("what", "")) == "built" and int(d.get("laid", 1)) <= 0: return
	_bump("plan", func(t): return String(t.get("what", "")) == String(d.get("what", "")), 1)

## a villager told you where a Barrow is: noted once per Barrow (a toast with their words the first time)
func _on_barrow_rumour(d: Dictionary) -> void:
	if not note_rumour(d):
		return
	Events.emit_event("toast", {"text": "%s · noted in your Journal" % String(d.get("text", "")), "icon": item_id("TORCH")})
	Events.emit_event("journal_changed", {})

## what the sky foretells, once you've seen it (weather.gd)
const SIGNS := {
	"red_dusk": "A red sky at dusk: a great storm comes before the next one.",
	"moon_ring": "A ring round the moon: snow before the night is out.",
	"first_snow": "Snow on the ground: crops in the open wait until it's warmer. Under a roof with light they grow on.",
}
func _on_sky_sign(d: Dictionary) -> void:
	var s := String(d.get("sign", ""))
	if not SIGNS.has(s) or signs.has(s): return
	signs[s] = true
	Events.emit_event("toast", {"text": "%s · noted in your Journal" % SIGNS[s]})
	Events.emit_event("journal_changed", {})

## true if this Barrow's rumour is new (and keeps it)
func note_rumour(d: Dictionary) -> bool:
	var key := "%s%d:%d" % [String(d.get("kind", "")), int(d.get("rx", 0)), int(d.get("rz", 0))]
	if rumours.has(key) or String(d.get("text", "")) == "":
		return false
	rumours[key] = {"text": String(d.text), "x": int(d.get("x", 0)), "z": int(d.get("z", 0)),
		"hx": int(d.get("hx", d.get("x", 0))), "hz": int(d.get("hz", d.get("z", 0))), "hr": int(d.get("hr", 50))}
	return true

# ── rewards ──
## gives a finished quest's rewards (what doesn't fit drops at your feet); false if it can't be claimed
func claim(id: String, tell := true) -> bool:
	if status(id) != "done" or inv == null:
		return false
	claimed[id] = true
	Events.emit_event("came_by", {"how": "quest", "id": id})
	if tell: _spilled = false
	var at := player.position + Vector3(0, 1, 0) if player != null and is_instance_valid(player) else Vector3.ZERO
	for r in quest(id).get("rewards", []):
		var rid := item_id(String(r.get("item", "")))
		var n := int(r.get("count", 1))
		if rid <= 0 or n <= 0:
			continue
		var left := inv.add(rid, n)
		if left > 0:
			Events.emit_event("spawn_drop", {"id": rid, "count": left, "pos": at})
			_spilled = true
	if tell: _tell_spilled()
	inv.changed()
	Events.emit_event("sfx", {"name": "pop", "pitch": 1.2})
	Events.emit_event("journal_changed", {})
	return true

var _spilled := false          # some of what was just claimed didn't fit

func _tell_spilled() -> void:
	if _spilled: Events.emit_event("toast", {"text": "Your pack is full. What didn't fit is at your feet.", "kind": "warn"})

## claims every finished quest; returns how many
func claim_all() -> int:
	var n := 0
	_spilled = false
	for q in all_quests():
		if status(String(q.id)) == "done" and claim(String(q.id), false):
			n += 1
	_tell_spilled()
	return n

# ── saving ──
func to_dict() -> Dictionary:
	return {"version": 1, "progress": progress, "done": done.keys(), "claimed": claimed.keys(), "hinted": hinted,
		"rumours": rumours, "signs": signs.keys()}

func from_dict(d: Dictionary) -> void:
	progress = {}
	done = {}
	claimed = {}
	var p = d.get("progress", {})
	if p is Dictionary:
		for id in p:
			if p[id] is Array:
				progress[String(id)] = (p[id] as Array).map(func(v): return int(v) if (v is float or v is int) else 0)
	for id in d.get("done", []):
		if not quest(String(id)).is_empty():   # a quest a later version renamed or removed has no reward to wait
			done[String(id)] = true
	for id in d.get("claimed", []):
		if done.has(String(id)):
			claimed[String(id)] = true
	hinted = bool(d.get("hinted", false))
	signs = {}
	for s in d.get("signs", []):
		if SIGNS.has(String(s)): signs[String(s)] = true
	rumours = {}
	var rs = d.get("rumours", {})
	if rs is Dictionary:
		for k in rs:
			if rs[k] is Dictionary and String(rs[k].get("text", "")) != "":
				var r: Dictionary = rs[k]
				rumours[String(k)] = {"text": String(r.text), "x": int(r.get("x", 0)), "z": int(r.get("z", 0)),
					"hx": int(r.get("hx", r.get("x", 0))), "hz": int(r.get("hz", r.get("z", 0))), "hr": int(r.get("hr", 50))}

func save() -> void:
	if dir == "":
		return
	DirAccess.make_dir_recursive_absolute(dir)
	WorldSave.write_text_atomic("%s/%s" % [dir, FILE], JSON.stringify(to_dict(), "\t"))

func load_file() -> void:
	var path := "%s/%s" % [dir, FILE]
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_FILE:
		return
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		from_dict(d)
