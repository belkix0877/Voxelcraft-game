extends RefCounted
## The Field Journal: quests.json is sound, events move quests along, rewards are claimed, progress saves,
## and the book opens through UIRoot and fits small screens.

const JournalScript := preload("res://world/journal.gd")
const JournalScreen := preload("res://ui/journal_screen.gd")
const UITheme := preload("res://ui/theme.gd")
const KINDS := ["collect", "craft", "kill", "visit", "place", "boss", "trick", "trade", "waypoint", "barrow", "town", "plan", "year"]
const DIR := "user://test_journal_world"

var tree: SceneTree
var _heard := {}
var _fns := {}

func setup(t: SceneTree) -> void:
	tree = t
	for ev in ["toast", "sfx", "spawn_drop"]:
		_heard[ev] = []
		var fn := func(d: Dictionary) -> void: _heard[ev].append(d)
		_fns[ev] = fn
		Events.on(ev, fn)

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func _make(creative := false, dir := "") -> Node:
	var j: Node = JournalScript.new()
	tree.root.add_child(j)
	j.setup(Inventory.new(), creative, dir)
	return j

func _id(key: String) -> int:
	return JournalScript.item_id(key)

func test_quests_json_is_sound() -> String:
	var cs := JournalScript.chapters()
	if cs.size() < 5: return "only %d chapters" % cs.size()
	var all := JournalScript.all_quests()
	if all.size() < 30 or all.size() > 70: return "%d quests" % all.size()
	var ids := {}
	for q in all:
		if ids.has(q.id): return "duplicate id " + String(q.id)
		ids[q.id] = q
	for c in cs:
		if _id(String(c.get("icon", ""))) <= 0: return "chapter %s icon" % c.id
	for q in all:
		var where := String(q.id)
		for f in ["title", "text"]:
			if String(q.get(f, "")).strip_edges() == "": return where + " has no " + f
		if _id(String(q.get("icon", ""))) <= 0: return where + " icon " + String(q.get("icon", ""))
		for r in q.get("requires", []):
			if not ids.has(r): return "%s requires unknown %s" % [where, r]
		if (q.get("tasks", []) as Array).is_empty(): return where + " has no tasks"
		for t in q.tasks:
			var kind := String(t.get("kind", ""))
			if not KINDS.has(kind): return "%s: task kind %s" % [where, kind]
			for f in ["item", "block"]:
				if t.has(f):
					for k in JournalScript.refs(t[f]):
						if _id(String(k)) <= 0: return "%s: unknown %s %s" % [where, f, k]
			if kind == "place":
				for k in JournalScript.refs(t.block):
					if not Data.is_block(_id(String(k))): return "%s: %s isn't a block" % [where, k]
			if kind == "kill":
				for m in JournalScript.refs(t.mob):
					if not Data.tables.mobs.has(m): return "%s: unknown mob %s" % [where, m]
			if kind == "boss" and not ["tyrant", "wyrm", "knight", "thornback", "warden"].has(String(t.get("type", ""))): return where + " boss type"
			if kind == "barrow" and not ["halls", "crypts", "vault", "hollow"].has(String(t.get("where", ""))): return where + " barrow place"
			if kind == "visit" and not ["ember", "sky"].has(String(t.get("dim", ""))): return where + " dim"
			if JournalScript.task_label(t) == "": return where + " task has no label"
		if (q.get("rewards", []) as Array).is_empty(): return where + " has no rewards"
		for r in q.rewards:
			if _id(String(r.item)) <= 0: return "%s: reward %s" % [where, r.item]
			if int(r.count) < 1 or int(r.count) > 32: return "%s: reward count %d" % [where, int(r.count)]
	# no cycles: every quest can be reached by finishing others first
	var finished := {}
	var moved := true
	while moved:
		moved = false
		for q in all:
			if finished.has(q.id): continue
			if (q.requires as Array).all(func(r): return finished.has(r)):
				finished[q.id] = true
				moved = true
	if finished.size() != all.size(): return "a cycle in requires (%d of %d reachable)" % [finished.size(), all.size()]
	return ""

## a world from before the Barrows or the Hollows lists only what it can have, and nothing there waits for the rest
func test_old_worlds_list_what_they_have() -> String:
	var keep := Game.world_info
	var bad := ""
	var want := {1: ["bl_horn", "bl_thornback"], 2: ["bl_find", "bl_crypts", "bl_knight", "bl_vault", "bl_horn", "bl_thornback"],
		3: ["bl_find", "bl_crypts", "bl_knight", "bl_vault", "bl_horn", "bl_thornback", "bl_hollow", "bl_warden", "bl_lantern"]}
	want[4] = want[3]
	var n := {}
	for gen in want:
		Game.world_info = {"gen": gen}
		var all := JournalScript.all_quests()
		n[gen] = all.size()
		var got: Array = all.map(func(q): return String(q.id)).filter(func(id): return id.begins_with("bl_"))
		if got != want[gen]: bad = "gen %d lists %s" % [gen, got]
		for q in all:
			for r in q.requires:
				if JournalScript.quest(String(r)).is_empty(): bad = "gen %d: %s waits for %s, which isn't there" % [gen, q.id, r]
	Game.world_info = {}
	if JournalScript.all_quests().size() != n[4]: bad = "with no world open some quests are missing"
	Game.world_info = keep
	if JournalScript.chapters().size() < 5: bad = "chapters went missing"
	return bad

## Knight, horn, Thornback, Hollow: each step opens the next, and a Hollow found early counts once its turn comes
func test_the_way_down_is_told_step_by_step() -> String:
	var keep := Game.world_info
	Game.world_info = {"gen": 3}
	var j := _make()
	var bad := ""
	Events.emit_event("barrow_reached", {"where": "hollow"})
	for w in ["halls", "crypts"]: Events.emit_event("barrow_reached", {"where": w})
	Events.emit_event("mob_killed", {"type": "knight", "by_player": true, "pos": Vector3.ZERO})
	if j.status("bl_horn") != "active": bad = "the horn isn't next after the Knight (%s)" % j.status("bl_horn")
	elif j.status("bl_hollow") != "locked": bad = "the Hollow is listed before anything tells you where it is"
	Events.emit_event("item_crafted", {"id": _id("BRAMBLE_HORN"), "count": 1})
	if bad == "" and j.status("bl_thornback") != "active": bad = "the Thornback isn't next after the horn"
	Events.emit_event("mob_killed", {"type": "thornback", "by_player": true, "pos": Vector3.ZERO})
	if bad == "" and j.status("bl_hollow") != "done": bad = "a Hollow found early didn't count (%s)" % j.status("bl_hollow")
	j.free()
	Game.world_info = keep
	return bad

## a boss that fell under a version whose journal didn't ask for it counts all the same
func test_bosses_beaten_before_count() -> String:
	var keep := Game.world_info
	Game.world_info = {"gen": 3, "progress": {"thornback": true}}
	var j := _make()
	for id in ["bl_find", "bl_crypts", "bl_knight", "bl_horn"]: j.done[id] = true
	j.check()
	var bad := "" if j.status("bl_thornback") == "done" and j.status("bl_hollow") == "active" else "thornback %s, hollow %s" % [j.status("bl_thornback"), j.status("bl_hollow")]
	j.free()
	Game.world_info = keep
	return bad

func test_item_keys() -> String:
	if _id("COAL") != int(Data.item_ids.COAL): return "item key"
	if _id("TORCH") != Blocks.TORCH: return "block key"
	if Data.name_of(_id("WOODEN_PICKAXE")) != "Wooden Pickaxe": return "name key gave %d" % _id("WOODEN_PICKAXE")
	if _id("NOT_A_THING") != 0: return "unknown key"
	return ""

func test_progress_from_events() -> String:
	_heard.toast.clear(); _heard.sfx.clear()
	var j := _make()
	var inv: Inventory = j.inv
	inv.add(Blocks.LOG, 5)
	inv.changed()
	if j.task_progress("fl_logs", 0) != 5: return "logs %d" % j.task_progress("fl_logs", 0)
	if j.status("fl_logs") != "active": return "done too early"
	inv.add(_id("BIRCH_LOG"), 3)
	inv.changed()
	if j.status("fl_logs") != "done": return "8 logs didn't finish Timber (%s)" % j.status("fl_logs")
	var toast = _heard.toast.filter(func(d): return String(d.text).contains("Timber"))
	if toast.is_empty() or int(toast[0].get("icon", 0)) != Blocks.LOG: return "no completion toast with the icon"
	if not _heard.sfx.any(func(d): return d.name == "chime"): return "no chime"
	# crafting, including several at once
	Events.emit_event("item_crafted", {"id": Blocks.TABLE, "count": 1})
	if j.status("fl_table") != "done": return "table"
	Events.emit_event("item_crafted", {"id": Blocks.TORCH, "count": 8})
	Events.emit_event("item_crafted", {"id": Blocks.TORCH, "count": 8})
	if j.task_progress("fl_torch", 0) != 12: return "torches capped at %d" % j.task_progress("fl_torch", 0)
	# placing: the torch quest is locked behind the pickaxe, but still counts
	for i in 6:
		Events.emit_event("block_placed", {"id": Blocks.TORCH, "pos": Vector3i(i, 50, 0)})
	if j.status("fl_torch") != "locked": return "torch quest should wait for the pickaxe (%s)" % j.status("fl_torch")
	Events.emit_event("item_crafted", {"id": _id("WOODEN_PICKAXE"), "count": 1})
	if j.status("fl_pick") != "done": return "pickaxe"
	if j.status("fl_torch") != "done": return "the finished torch quest didn't complete when it unlocked"
	# kills only count by the player; bosses always
	Events.emit_event("mob_killed", {"type": "zombie", "by_player": false})
	Events.emit_event("mob_killed", {"type": "zombie", "by_player": true})
	if j.task_progress("fl_fight", 1) != 1: return "kills %d" % j.task_progress("fl_fight", 1)
	Events.emit_event("mob_killed", {"type": "tyrant", "by_player": true})
	if j.task_progress("dp_tyrant", 0) != 1: return "boss"
	if j.status("dp_tyrant") != "locked": return "the tyrant quest unlocked early"
	Events.emit_event("dimension_changed", {"dim": "sky"})
	if j.task_progress("sk_visit", 0) != 1: return "visit"
	Events.emit_event("trick_landed", {"points": 600, "bailed": false})
	Events.emit_event("trick_landed", {"points": 900, "bailed": true})
	Events.emit_event("trick_landed", {"points": 500, "bailed": false})
	if j.task_progress("oe_tricks", 0) != 1000: return "tricks %d" % j.task_progress("oe_tricks", 0)
	Events.emit_event("villager_trade", {"count": 1})
	if j.status("oe_trade") != "done": return "trade"
	if j.missing_requires("fl_bed") != ["fl_shelter"]: return "missing %s" % [j.missing_requires("fl_bed")]
	j.free()
	# the listeners went with it
	Events.emit_event("item_crafted", {"id": Blocks.TABLE, "count": 1})
	return ""

## the crafting grid announces what it makes: one click, and shift-craft (several at once)
func test_crafting_grid_sends_item_crafted() -> String:
	var got := []
	var fn := func(d: Dictionary) -> void: got.append(d)
	Events.on("item_crafted", fn)
	var m = preload("res://ui/slot_logic.gd").new()
	m.open("inventory", Inventory.new(), false, {})
	m.set_slot(m.ref("grid", 0), Items.mk_stack(Blocks.LOG, 3))
	m.take_result(false)
	m.cursor = null
	m.take_result(true)
	Events.off("item_crafted", fn)
	if got.size() != 2: return "heard %s" % [got]
	if int(got[0].id) != Blocks.PLANKS or int(got[0].count) != 4: return "one craft %s" % [got[0]]
	if int(got[1].count) != 8: return "shift-craft of 2 logs said %s" % [got[1]]
	return ""

func test_creative_tracks_nothing() -> String:
	var j := _make(true)
	j.inv.add(Blocks.LOG, 64)
	j.inv.changed()
	Events.emit_event("item_crafted", {"id": Blocks.TABLE, "count": 1})
	var bad: String = "" if j.done.is_empty() and j.task_progress("fl_logs", 0) == 0 else "creative counted"
	j.free()
	return bad

func test_claim_rewards() -> String:
	_heard.spawn_drop.clear()
	var j := _make()
	if j.claim("fl_logs"): return "claimed an unfinished quest"
	j.inv.add(Blocks.LOG, 8)
	j.inv.changed()
	var apples: int = j.inv.count(_id("APPLE"))
	if not j.claim("fl_logs"): return "claim failed"
	if j.inv.count(_id("APPLE")) != apples + 3: return "no apples"
	if j.status("fl_logs") != "claimed": return "status %s" % j.status("fl_logs")
	if j.claim("fl_logs"): return "claimed twice"
	# a full bag: the reward drops instead
	for i in j.inv.slots.size():
		j.inv.slots[i] = Items.mk_stack(Blocks.DIRT, 64)
	Events.emit_event("item_crafted", {"id": Blocks.TABLE, "count": 1})
	if j.claim_all() != 1: return "claim all"
	var drops = _heard.spawn_drop.filter(func(d): return int(d.id) == _id("STICK"))
	j.free()
	if drops.is_empty() or int(drops[0].count) != 8: return "overflow didn't drop (%s)" % [_heard.spawn_drop]
	return ""

func test_save_load_round_trip() -> String:
	var j := _make(false, DIR)
	j.inv.add(Blocks.LOG, 8)
	j.inv.changed()
	j.claim("fl_logs")
	Events.emit_event("item_crafted", {"id": Blocks.TORCH, "count": 5})
	Events.emit_event("trick_landed", {"points": 220, "bailed": false})
	j.save()
	var want: Dictionary = j.to_dict()
	j.free()
	var k := _make(false, DIR)
	var got: Dictionary = k.to_dict()
	var bad := ""
	if k.status("fl_logs") != "claimed": bad = "status %s" % k.status("fl_logs")
	elif k.task_progress("fl_torch", 0) != 5: bad = "torch progress %d" % k.task_progress("fl_torch", 0)
	elif k.task_progress("oe_tricks", 0) != 220: bad = "trick progress"
	elif JSON.stringify(got) != JSON.stringify(want): bad = "round trip %s vs %s" % [got, want]
	k.free()
	DirAccess.remove_absolute(DIR + "/journal.json")
	DirAccess.remove_absolute(DIR)
	# a damaged file is ignored
	var m: Node = JournalScript.new()
	m.from_dict({"progress": {"x": "nope"}, "done": ["fl_logs"], "claimed": ["fl_pick"]})
	if bad == "" and (m.claimed.has("fl_pick") or not m.progress.is_empty()): bad = "bad data kept"
	m.free()
	return bad

func test_screen_fits_small_windows() -> String:
	var j := _make()
	j.inv.add(Blocks.LOG, 8)
	j.inv.changed()
	var holder := Control.new()
	holder.theme = UITheme.build()
	tree.root.add_child(holder)
	var s := JournalScreen.new()
	holder.add_child(s)
	s.open(j)
	s.visible = true
	var bad := ""
	for sz in [Vector2(1024, 600), Vector2(1280, 720), Vector2(1024, 600) / 1.5, Vector2(1280, 720) / 1.5]:
		holder.size = sz
		await _frames(2)
		var margin := s.get_child(1) as Control
		var need := margin.get_combined_minimum_size()
		if need.x > sz.x + 0.5 or need.y > sz.y + 0.5:
			bad = "at %s the journal needs %s" % [sz, need]
			break
		if s.quest_scroll.size.y < 150 or s.quest_scroll.size.x < 300:
			bad = "at %s the quest list is only %s" % [sz, s.quest_scroll.size]
			break
		var r := Rect2(Vector2.ZERO, sz)
		if not r.grow(0.5).encloses(s.quest_scroll.get_global_rect()):
			bad = "at %s the quest list spills out (%s)" % [sz, s.quest_scroll.get_global_rect()]
			break
	# the chapter with Timber shows it ready to claim; pressing Claim claims it
	if bad == "":
		var card := s.quest_list.find_child("Quest_fl_logs", true, false)
		var btn: Button = card.find_child("Claim", true, false) if card else null
		if btn == null: bad = "no Claim button on a finished quest"
		else:
			btn.pressed.emit()
			await _frames(1)
			if j.status("fl_logs") != "claimed": bad = "the button didn't claim"
	if bad == "":
		var locked := s.quest_list.find_child("Quest_fl_bed", true, false) as Control
		if locked == null or locked.modulate.a > 0.6: bad = "locked quest not dimmed"
	if bad == "":
		s.cycle_chapter(1)
		if s.chapter != 1 or s.heading.text != String(JournalScript.chapters()[1].title): bad = "chapter change"
	s.close()
	holder.queue_free()
	j.queue_free()
	await _frames(1)
	return bad

func test_opens_through_ui_root() -> String:
	var ui = load("res://ui/ui_root.gd").new()
	tree.root.add_child(ui)
	await _frames(2)
	Game.set_state(Game.State.LOADING)
	Game.set_state(Game.State.PLAYING)
	var j := _make()
	var bad := ""
	Events.emit_event("open_journal", {"journal": j})
	if ui.current_screen() != "journal" or not ui.journal_screen.is_open: bad = "didn't open (%s)" % ui.current_screen()
	elif Game.state != Game.State.INVENTORY: bad = "state %s" % Game.state
	elif ui.hud.visible: bad = "the HUD stayed up"
	elif ui.journal_screen.creative_note.visible: bad = "creative note in survival"
	if bad == "":
		ui.handle_escape()
		if ui.journal_screen.is_open or Game.state != Game.State.PLAYING: bad = "Escape didn't close it"
	Game.set_state(Game.State.MENU)
	j.queue_free()
	ui.queue_free()
	await _frames(1)
	return bad

func test_zz_cleanup() -> String:
	for ev in _fns:
		Events.off(ev, _fns[ev])
	return ""


## the "Below" chapter follows a Barrow down: its halls, its crypts, the Knight, the vault (BarrowManager and the
## Knight's death send the events)
func test_below_chapter() -> String:
	var j := _make()
	var order := [["bl_find", "barrow_reached", {"where": "halls"}], ["bl_crypts", "barrow_reached", {"where": "crypts"}],
		["bl_knight", "mob_killed", {"type": "knight", "by_player": true}], ["bl_vault", "barrow_reached", {"where": "vault"}]]
	var err := ""
	for step in order:
		var id: String = step[0]
		if j.status(id) != "active":
			err = "%s is %s before its step" % [id, j.status(id)]
			break
		Events.emit_event(step[1], step[2])
		if j.status(id) != "done":
			err = "%s is %s after %s %s" % [id, j.status(id), step[1], step[2]]
			break
	# out of order counts for nothing: the vault before the crypts
	var j2 := _make()
	Events.emit_event("barrow_reached", {"where": "vault"})
	var early: String = j2.status("bl_vault")
	j.queue_free()
	j2.queue_free()
	if err != "": return err
	if early == "done": return "the vault counted before the chapter got there"
	return ""

# ── every quest can be done, and only by doing it (a round of play, all of them in a Survival world) ──
## a boss that falls once in a world leaves enough for what only it can give
func test_the_wyrm_leaves_enough_scales() -> String:
	var need := 0
	for r in Data.recipes:
		if int(r.out[0]) != _id("AETHERITE_CHESTPLATE") or not r.has("key"): continue
		var n := 0
		for row in r.rows:
			for ch in String(row):
				if r.key.has(ch) and r.key[ch] is float and int(r.key[ch]) == _id("WYRM_SCALE"): n += 1
		need = maxi(need, n)
	if need == 0: return "no chestplate of scales"
	for d in MobManager.drop_table("wyrm"):
		if int(d[0]) == _id("WYRM_SCALE"): return "" if int(d[1]) >= need else "it may leave %d scales, Scale Mail takes %d" % [d[1], need]
	return "the Wyrm drops no scales"

## the Tyrant's own ingots aren't mined
func test_aetherite_has_to_be_mined() -> String:
	var j := _make()
	j.from_dict({"done": ["sk_visit", "dp_dpick"]})
	j.inv.add(_id("AETHER_INGOT"), 5)
	j.inv.changed()
	var early: String = j.status("sk_aether")
	j.inv.add(_id("RAW_AETHER"), 1)
	j.inv.changed()
	var after: String = j.status("sk_aether")
	j.free()
	if early != "active": return "a boss's ingots do for mining it"
	return "" if after == "done" else "mined and smelted, it's " + after

## a blueprint set out where the thing stands already is no work of a builder's
func test_many_hands_takes_a_builder() -> String:
	var j := _make()
	j.from_dict({"done": ["gn_drawn", "gn_village"]})
	Events.emit_event("plan", {"what": "built", "id": 1, "village": "0:0", "laid": 0})
	var early: String = j.status("gn_built")
	Events.emit_event("plan", {"what": "built", "id": 2, "village": "0:0", "laid": 40})
	var after: String = j.status("gn_built")
	j.free()
	if early != "active": return "nothing was laid, and it counts"
	return "" if after == "done" else "the builder built it, and it's " + after

## a cabin of logs is four walls too
func test_a_log_cabin_is_a_shelter() -> String:
	var j := _make()
	j.from_dict({"done": ["fl_table"]})
	for i in 40: Events.emit_event("block_placed", {"id": [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG, Blocks.STONE, _id("SANDSTONE")][i % 5], "pos": Vector3i(i, 0, 0)})
	var n: int = j.task_progress("fl_shelter", 0)
	j.free()
	return "" if n == 40 else "%d of 40 blocks count" % n

## what can't be done on Peaceful says so, there and nowhere else
func test_peaceful_is_told() -> String:
	var keep := Game.world_info
	var j := _make()
	j.from_dict({"done": ["bl_knight"]})
	var s: Control = JournalScreen.new()
	s.theme = UITheme.build()
	tree.root.add_child(s)
	s.open(j)
	var bad := ""
	for diff: String in ["peaceful", "normal"]:
		Game.world_info = {"gen": 3, "rules": {"difficulty": diff}}
		for q: Dictionary in JournalScript.all_quests():
			var card: Control = s._quest_card(q)
			var says := card.find_child("Peaceful", true, false) != null
			if says != (diff == "peaceful" and q.id in ["fl_fight", "sk_stalkers", "sk_wyrm", "bl_warden"]): bad = "%s, %s: %s" % [diff, q.id, says]
			card.free()
	Game.world_info = keep
	s.close()
	s.free()
	j.free()
	return bad

## no monsters come on Peaceful: only quests that are about them wait for that
func test_peaceful_keeps_the_farm() -> String:
	for id in ["fh_hunt", "fh_cook", "fh_bow"]:
		var open := [id]
		while not open.is_empty():
			var q := JournalScript.quest(open.pop_back())
			if q.id != id and q.tasks.any(func(t): return t.kind == "kill" and JournalScript.refs(t.mob).has("zombie")): return "%s waits for %s" % [id, q.id]
			open.append_array(q.requires)
	return ""

## with a full pack you're told where the reward went, once however many there were
func test_a_full_pack_is_told() -> String:
	var j := _make()
	for i in j.inv.slots.size(): j.inv.slots[i] = Items.mk_stack(Blocks.DIRT, 64)
	j.from_dict({"done": ["fl_logs", "fl_table"]})
	var said := []
	var fell := []
	var on_toast := func(d: Dictionary) -> void: said.append(String(d.text))
	var on_drop := func(d: Dictionary) -> void: fell.append(int(d.count))
	Events.on("toast", on_toast)
	Events.on("spawn_drop", on_drop)
	j.claim_all()
	Events.off("toast", on_toast)
	Events.off("spawn_drop", on_drop)
	j.free()
	if fell != [3, 8]: return "at your feet: %s" % [fell]
	return "" if said.size() == 1 and said[0].contains("feet") else "said %s" % [said]
