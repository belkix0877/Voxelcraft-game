extends Control
## The Field Journal screen (J, or the Share button on a controller). Left: the chapters, each with how many
## of its quests are done. Right: the chosen chapter's quests: icon, title, one line of text, a progress bar
## for each task ("12 / 16 Oak Log"), the rewards and a Claim button once it is complete. A quest whose
## earlier quests aren't done yet is dimmed and says which ones ("Finish Timber first").
## It opens on your next quest (Journal.next_quest), which has an ochre edge and says "Next".
## The world keeps running behind it, as with the map. UIRoot opens it on "open_journal" (sent by the
## world's journal, world/journal.gd) and closes it on J, Escape or B; LB / RB change chapter.

signal close_requested

const UITheme := preload("res://ui/theme.gd")
const W := preload("res://ui/widgets.gd")
const ItemIcon := preload("res://ui/item_icon.gd")
const JournalScript := preload("res://world/journal.gd")

const LEFT_W := 210.0
const SCROLL_SPEED := 1100.0               # pixels a second at full tilt

var journal = null                    # world/journal.gd

var is_open := false
var chapter := 0
var chapter_buttons: Array[Button] = []
var chapter_list: VBoxContainer
var heading: Label
var blurb: Label
var summary: Label
var creative_note: Label
var claim_all_btn: Button
var quest_scroll: ScrollContainer
var quest_list: VBoxContainer
var _group := ButtonGroup.new()
var _opened_frame := -1
var _scroll_rest := 0.0
var _fn_changed := Callable()
var next_id := ""                     # the quest the journal points at

func _init() -> void:
	name = "JournalScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.065, 0.058, 0.9)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var frame := W.panel()
	margin.add_child(frame)
	var box := W.vbox(8)
	frame.add_child(box)
	# header: title, how far along, Claim all, close
	var top := W.hbox(10)
	box.add_child(top)
	var title := W.label("Field Journal", "HeadingLabel")
	top.add_child(title)
	summary = W.label("", "RowSub")
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(summary)
	claim_all_btn = W.button("Claim all", "PrimaryButton", _claim_all, 36.0)
	top.add_child(claim_all_btn)
	var close := W.button("×", "SegButton", func() -> void: close_requested.emit(), 36.0)
	close.custom_minimum_size.x = 40
	close.tooltip_text = "Close the journal"
	top.add_child(close)
	creative_note = W.label("Quests are tracked in survival. In creative, nothing completes on its own.", "HintLabel")
	creative_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(creative_note)
	# body: chapters on the left, quests on the right
	var body := W.hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.custom_minimum_size.x = LEFT_W
	left_scroll.follow_focus = true
	body.add_child(left_scroll)
	chapter_list = W.vbox(6)
	chapter_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(chapter_list)
	var right := W.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	heading = W.label("", "RowTitle")
	right.add_child(heading)
	blurb = W.label("", "RowSub")
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(blurb)
	quest_scroll = ScrollContainer.new()
	quest_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	quest_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quest_scroll.follow_focus = true
	right.add_child(quest_scroll)
	quest_list = W.vbox(8)
	quest_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_scroll.add_child(quest_list)

func _enter_tree() -> void:
	_fn_changed = func(_d: Dictionary) -> void:
		if is_open:
			refresh()
	Events.on("journal_changed", _fn_changed)
	Events.on("input_device_changed", _fn_changed)          # (the rewards' names)

func _exit_tree() -> void:
	Events.off("journal_changed", _fn_changed)
	Events.off("input_device_changed", _fn_changed)

func open(j) -> void:
	journal = j
	is_open = true
	_opened_frame = Engine.get_process_frames()
	chapter = _chapter_of(j.next_quest() if not j.creative else "")
	_build_chapters()
	refresh()
	_show_next()

## a controller's right stick turns the pages: most quests have nothing on them the D-pad could stop at
func _process(dt: float) -> void:
	if not is_open or not Pad.active or not is_visible_in_tree(): return
	_scroll_rest += Pad.shape(Pad.right_stick(), Pad.deadzone(), 1.5).y * SCROLL_SPEED * dt
	var whole := int(_scroll_rest)
	_scroll_rest -= whole
	if whole != 0: quest_scroll.scroll_vertical += whole

func close() -> void:
	is_open = false
	journal = null

## the chapters, and once you've heard of a creature with a name, or found one, a page for those
static func pages() -> Array:
	var cs := JournalScript.chapters()
	if not FishLog.all().is_empty() or not OldFish.notes().is_empty(): cs = cs + [{"id": FISH, "title": "Fish", "icon": "BROOK_TROUT", "quests": [],
		"text": "Every fish has its water and its hour. What you've caught is written here, and where to look for the rest."}]
	if BeastManager.notes().is_empty(): return cs
	return cs + [{"id": BEASTS, "title": "Named Beasts", "icon": "BOW", "quests": [],
		"text": "Some creatures have a name and a home they never leave. The land they live in marks them, and the further you go from where you began, the harder they are to beat."}]
const BEASTS := "beasts"
const FISH := "fish"

func _chapter_of(id: String) -> int:
	var cs := pages()
	for i in cs.size():
		for q in cs[i].get("quests", []):
			if String(q.id) == id: return i
	return 0

## turns the page to the next quest, unless it shows already. The cards have their places only after they're laid out
func _show_next() -> void:
	quest_scroll.scroll_vertical = 0
	if not is_inside_tree(): return
	var was := chapter
	quest_list.modulate.a = 0.0
	for i in 2: await get_tree().process_frame
	quest_list.modulate.a = 1.0
	if not is_open or chapter != was: return
	var card := quest_list.get_node_or_null("Quest_" + next_id) as Control
	if card == null or card.position.y + card.size.y <= quest_scroll.size.y: return
	quest_scroll.scroll_vertical = int(card.position.y) - 8

func _build_chapters() -> void:
	for c in chapter_list.get_children():
		chapter_list.remove_child(c)
		c.queue_free()
	chapter_buttons.clear()
	var cs := pages()
	for i in cs.size():
		var c: Dictionary = cs[i]
		var b := W.button("", "RowButton", select_chapter.bind(i), 52.0)
		b.toggle_mode = true
		b.button_group = _group
		b.clip_contents = true
		var row := W.hbox(8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.offset_right = -8
		b.add_child(row)
		var ic := ItemIcon.new()
		ic.item_id = JournalScript.item_id(String(c.get("icon", "")))
		ic.custom_minimum_size = Vector2(26, 26)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var t := W.label(String(c.get("title", "")), "")
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.max_lines_visible = 2
		t.add_theme_constant_override("line_spacing", -2)
		row.add_child(t)
		var n := W.label("", "RowSub", HORIZONTAL_ALIGNMENT_RIGHT)
		n.name = "Count"
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(n)
		chapter_list.add_child(b)
		chapter_buttons.append(b)

func select_chapter(i: int) -> void:
	var cs := pages()
	if cs.is_empty():
		return
	chapter = clampi(i, 0, cs.size() - 1)
	refresh()
	quest_scroll.scroll_vertical = 0

## LB / RB on a controller
func cycle_chapter(d: int) -> void:
	var n := pages().size()
	if n == 0:
		return
	select_chapter(posmod(chapter + d, n))
	if Pad.active and chapter < chapter_buttons.size():
		chapter_buttons[chapter].grab_focus()

func default_focus() -> Control:
	var card := quest_list.get_node_or_null("Quest_" + next_id) if next_id != "" else null
	var claim := card.find_child("Claim", true, false) as Control if card != null else null
	if claim != null: return claim
	return chapter_buttons[chapter] if chapter < chapter_buttons.size() else null

func refresh() -> void:
	if journal == null:
		return
	var cs := pages()
	var total := 0
	var finished := 0
	for i in cs.size():
		var beasts: bool = cs[i].get("id") == BEASTS
		var fish: bool = cs[i].get("id") == FISH
		var cnt := Vector2i(FishLog.kinds(), FishLog.HINTS.size())
		if not fish: cnt = journal.chapter_counts(cs[i]) if not beasts else Vector2i(BeastManager.notes().keys().filter(BeastManager.is_beaten).size(), BeastManager.notes().size())
		if not beasts and not fish:
			total += cnt.y
			finished += cnt.x
		if i < chapter_buttons.size():
			var b := chapter_buttons[i]
			b.set_pressed_no_signal(i == chapter)
			(b.find_child("Count", true, false) as Label).text = "%d/%d" % [cnt.x, cnt.y]
	summary.text = "%d of %d quests done" % [finished, total]
	if Seasons.current != null and Seasons.current.over: summary.text = "%s  ·  %s" % [Seasons.current.date(), summary.text]
	var waiting: int = journal.unclaimed()
	claim_all_btn.visible = waiting > 1
	claim_all_btn.text = "Claim all (%d)" % waiting
	creative_note.visible = journal.creative
	next_id = journal.next_quest() if not journal.creative else ""
	var had_focus := _focus_inside(quest_list)
	for c in quest_list.get_children():
		quest_list.remove_child(c)
		c.queue_free()
	if cs.is_empty():
		heading.text = "No quests"
		blurb.text = ""
		return
	var c: Dictionary = cs[chapter]
	heading.text = String(c.get("title", ""))
	blurb.text = String(c.get("text", ""))
	# (where something stands out it comes first; until then it only says what counts, after the quests)
	var told: bool = chapter == 0 and journal.care != null and not journal.creative
	var first: bool = told and not journal.care.report().is_empty()
	if first: quest_list.add_child(_land_card())
	for q in c.get("quests", []):
		quest_list.add_child(_quest_card(q))
	if told and not first: quest_list.add_child(_land_card())
	if String(c.get("id", "")) == "neighbours" and journal.towns != null and not journal.towns.known.is_empty():
		quest_list.add_child(_towns_card())
		quest_list.move_child(quest_list.get_child(-1), 0)
	if String(c.get("id", "")) == "below" and not journal.rumours.is_empty():
		quest_list.add_child(_rumours_card())
	if chapter == 0 and not journal.signs.is_empty():
		quest_list.add_child(_signs_card())
	if String(c.get("id", "")) == BEASTS and journal.beasts != null:
		for r: Dictionary in journal.beasts.known(): quest_list.add_child(_beast_card(r))
	if String(c.get("id", "")) == FISH:
		if journal.fishes != null:
			for o: Dictionary in journal.fishes.old_known(): quest_list.add_child(_old_fish_card(o))
		for k: String in FishLog.HINTS: quest_list.add_child(_fish_card(k))
	if had_focus and Pad.active:
		default_focus().grab_focus.call_deferred()

## how the land is where you've been, and what it goes by
func _land_card() -> Control:
	var card := W.panel("InsetPanel")
	card.name = "Land"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := W.vbox(4)
	card.add_child(col)
	col.add_child(W.label("How the land is", "RowTitle"))
	var lines: Array = journal.care.report()
	for l: Array in lines:
		var line := W.label(String(l[0]), "RowSub")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_color_override("font_color", Color(0.62, 0.80, 0.45) if float(l[1]) > 0.0 else Color(0.86, 0.66, 0.38))
		col.add_child(line)
	var tip := W.label("The land remembers. Plant trees, crops and flowers, light the way and trade with villagers, and it thrives. Fell more than you plant, or harm its people, and it wears out. It changes a little each dawn.", "RowSub")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tip)
	return card

## the villages you know, what they've become and what they need to grow (world/towns.gd), the nearest first
func _towns_card() -> Control:
	var card := W.panel("InsetPanel")
	card.name = "Towns"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := W.vbox(4)
	card.add_child(col)
	var t: Towns = journal.towns
	var ids := t.known.keys()
	var at: Vector3 = t.player.position if t.player != null else Vector3.ZERO
	ids.sort_custom(func(a: String, b: String) -> bool:
		return Vector2(t.known[a].x - at.x, t.known[a].z - at.z).length_squared() < Vector2(t.known[b].x - at.x, t.known[b].z - at.z).length_squared())
	for id: String in ids.slice(0, 4):
		var k: Dictionary = t.known[id]
		col.add_child(W.label(String(k.name), "RowTitle"))
		var kind := ["You've only passed through", "A hamlet", "A village", "A town"][int(k.rank)] as String
		var free: int = t.free_homes(id).size()
		var line := "%s · %d people" % [kind, t.people(id)]
		if free > 0: line += " · %s free" % ("a home" if free == 1 else "%d homes" % free)
		col.add_child(W.label(line, "RowSub"))
		for n: Array in t.needs(id):
			var l := W.label(("✓ " if n[1] else "–  ") + String(n[0]), "RowSub")
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_color_override("font_color", Color(0.62, 0.80, 0.45) if n[1] else Color(0.86, 0.66, 0.38))
			col.add_child(l)
	var tip := W.label("People move in where there's a home for them: a closed room with a door, a light and a bedroll, near the village. One comes at a dawn, unless the land is wearing out. A furnace in the room draws a smith, a workbench a builder, wool a shepherd, hay a farmer, and in a village a window high above the door a map maker.", "RowSub")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tip)
	return card

## the signs in the sky you have learned to read, under the first chapter
func _signs_card() -> Control:
	var card := W.panel("InsetPanel")
	card.name = "Signs"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := W.vbox(4)
	card.add_child(col)
	col.add_child(W.label("Signs to know", "RowTitle"))
	for k in JournalScript.SIGNS:
		if not journal.signs.has(k): continue
		var line := W.label(String(JournalScript.SIGNS[k]), "RowSub")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(line)
	return card

## one of those with a name: what it can do and which way it lives. Beaten, there's a line through it
## one plain colour in the shape of the icon
static func _outline() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment() { COLOR = vec4(vec3(0.30, 0.31, 0.30), texture(TEXTURE, UV).a * COLOR.a); }"
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

## a kind of fish: what you've had of it, or a blank and where to look
func _fish_card(kind: String) -> Control:
	var had := not FishLog.of(kind).is_empty()
	var card := W.panel("InsetPanel")
	card.name = "Fish_" + kind
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := W.hbox(12)
	card.add_child(row)
	var ic := ItemIcon.new()
	ic.name = "Icon"
	ic.item_id = int(Data.item_ids[Fish.KINDS[kind].item])
	ic.custom_minimum_size = Vector2(48, 48)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not had: ic.material = _outline()
	row.add_child(ic)
	var col := W.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var top := W.label(FishLog.title(kind), "RowTitle")
	top.name = "Name"
	if not had: top.modulate = Color(1, 1, 1, 0.55)
	col.add_child(top)
	for l: String in FishLog.told(kind):
		var line := W.label(l, "RowSub")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(line)
	return card

## one with a name (world/old_fish.gd)
func _old_fish_card(o: Dictionary) -> Control:
	var card := W.panel("InsetPanel")
	card.name = "Old_" + String(o.id).replace(",", "_").replace(":", "_")
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := W.vbox(2)
	card.add_child(col)
	var top := W.label(o.name, "RowTitle")
	top.name = "Name"
	top.modulate = Color(1, 1, 1, 0.55) if OldFish.is_caught(o.id) else Color(0.70, 0.88, 1.0)
	col.add_child(top)
	var p = journal.get("player")
	for l: String in OldFish.told(o, Vector2(p.position.x, p.position.z) if p != null else Vector2.ZERO):
		var line := W.label(l, "RowSub")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(line)
	return card

func _beast_card(r: Dictionary) -> Control:
	var card := W.panel("InsetPanel")
	card.name = "Beast_" + String(r.id).replace(",", "_")
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := W.vbox(4)
	card.add_child(col)
	var beaten := BeastManager.is_beaten(r.id)
	var top := W.label(BeastManager.title(r), "RowTitle")
	top.name = "Name"
	top.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.modulate = Color(1, 1, 1, 0.55) if beaten else Beast.TAG_COLORS[r.strength - 1] if BeastManager.note_of(r.id).has("found") else Color(1, 1, 1, 0.8)
	if beaten:
		var through := ColorRect.new()
		through.name = "Through"
		through.color = Color(1, 1, 1, 0.9)
		through.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
		through.offset_top = 0.0
		through.offset_bottom = 2.0
		through.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(through)
	col.add_child(top)
	var at := Vector2.ZERO
	var p = journal.get("player")
	if p != null: at = Vector2(p.position.x, p.position.z)
	for l: String in BeastManager.told(r, at):
		var line := W.label(l, "RowSub")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(line)
	return card

## what villagers have told you about Barrows, under the "Below" chapter: their words and where it points from
func _rumours_card() -> Control:
	var card := W.panel("InsetPanel")
	card.name = "Rumours"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := W.vbox(4)
	card.add_child(col)
	col.add_child(W.label("Rumours", "RowTitle"))
	for k in journal.rumours:
		var r: Dictionary = journal.rumours[k]
		var line := W.label("\u201c%s\u201d" % String(r.get("text", "")), "RowSub")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(line)
	return card

func _focus_inside(n: Control) -> bool:
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return f != null and n.is_ancestor_of(f)

func _quest_card(q: Dictionary) -> Control:
	var id := String(q.id)
	var st: String = journal.status(id)
	var card := W.panel("InsetPanel")
	card.name = "Quest_" + id
	if id == next_id:
		card.add_theme_stylebox_override("panel", UITheme.plate(UITheme.WELL, UITheme.OCHRE, Vector4i(3, 0, 0, 0), 8, 8))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := W.hbox(10)
	card.add_child(row)
	var ic := ItemIcon.new()
	ic.item_id = JournalScript.icon_of(q)
	ic.custom_minimum_size = Vector2(40, 40)
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(ic)
	var mid := W.vbox(4)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(mid)
	var title := W.label(String(q.get("title", "")), "RowTitle")
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if st == "done":
		title.add_theme_color_override("font_color", UITheme.OCHRE)
	if id == next_id and st == "active":
		var tag := W.label("Next", "SectionLabel")
		tag.name = "Next"
		mid.add_child(tag)
	mid.add_child(title)
	var text := W.label(String(q.get("text", "")), "RowSub")
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(text)
	if st == "locked":
		var names := []
		for r in journal.missing_requires(id):
			names.append(String(JournalScript.quest(r).get("title", r)))
		var lk := W.label("Finish %s first" % _and_list(names), "RowSub")
		lk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lk.add_theme_color_override("font_color", UITheme.EMBER.lightened(0.25))
		mid.add_child(lk)
	if q.get("foes", false) and st != "done" and st != "claimed" and Game.difficulty() == "peaceful":
		var pl := W.label("Not on Peaceful: nobody comes to fight you there.", "RowSub")
		pl.name = "Peaceful"
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pl.add_theme_color_override("font_color", UITheme.EMBER.lightened(0.25))
		mid.add_child(pl)
	var tasks: Array = q.get("tasks", [])
	for i in tasks.size():
		mid.add_child(_task_row(id, i, tasks[i], st))
	# rewards and the button
	var side := W.vbox(6)
	side.custom_minimum_size.x = 112
	row.add_child(side)
	var rl := W.label("Rewards", "SectionLabel")
	side.add_child(rl)
	var icons := HFlowContainer.new()
	icons.add_theme_constant_override("h_separation", 4)
	icons.add_theme_constant_override("v_separation", 4)
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(icons)
	for r in q.get("rewards", []):
		icons.add_child(_reward_icon(r))
		if Pad.active:          # (the mouse has the name under the pointer)
			var l := W.label("%d %s" % [int(r.get("count", 1)), Data.name_of(JournalScript.item_id(String(r.get("item", ""))))], "RowSub")
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 112
			icons.add_child(l)
	match st:
		"done":
			var b := W.button("Claim", "PrimaryButton", func() -> void: journal.claim(id), 34.0)
			b.name = "Claim"
			side.add_child(b)
		"claimed":
			side.add_child(W.label("Claimed", "RowSub"))
	if st == "locked":
		card.modulate = Color(1, 1, 1, 0.5)
	elif st == "claimed":
		card.modulate = Color(1, 1, 1, 0.75)
	return card

func _task_row(id: String, i: int, t: Dictionary, st: String) -> Control:
	var target := JournalScript.task_target(t)
	var have: int = target if (st == "done" or st == "claimed") else journal.task_progress(id, i)
	var box := W.vbox(2)
	var verb := JournalScript.task_verb(t)
	var lbl := JournalScript.task_label(t)
	var l := W.label("%d / %d  %s %s" % [have, target, verb, lbl], "RowSub")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0
	bar.max_value = target
	bar.value = have
	bar.custom_minimum_size = Vector2(0, 10)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar)
	return box

func _reward_icon(r: Dictionary) -> Control:
	var id := JournalScript.item_id(String(r.get("item", "")))
	var n := int(r.get("count", 1))
	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(32, 32)
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	slot.tooltip_text = "%d %s" % [n, Data.name_of(id)] if n > 1 else Data.name_of(id)
	var ic := ItemIcon.new()
	ic.item_id = id
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.offset_left = 3
	ic.offset_top = 3
	ic.offset_right = -3
	ic.offset_bottom = -3
	slot.add_child(ic)
	if n > 1:
		var c := W.label(str(n), "HudSmall", HORIZONTAL_ALIGNMENT_RIGHT)
		c.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		c.grow_vertical = Control.GROW_DIRECTION_BEGIN
		c.offset_right = -1
		c.offset_bottom = 2
		slot.add_child(c)
	return slot

static func _and_list(names: Array) -> String:
	if names.size() <= 1:
		return "" if names.is_empty() else String(names[0])
	return "%s and %s" % [", ".join(names.slice(0, names.size() - 1)), names[-1]]

func _claim_all() -> void:
	if journal != null:
		journal.claim_all()

func _input(event: InputEvent) -> void:
	if not is_open or not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("journal") and Engine.get_process_frames() != _opened_frame:
			get_viewport().set_input_as_handled()
			close_requested.emit()
	elif event is InputEventJoypadButton and event.pressed:
		if event.is_action_pressed("journal") and Engine.get_process_frames() != _opened_frame:
			get_viewport().set_input_as_handled()
			close_requested.emit()
