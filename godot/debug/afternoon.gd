class_name Afternoon
extends TestRun
## Playtest builds only: somebody who plays along in a world with friends, unhurried, with a player's own keys: builds a hut with the
## others, fells trees, digs, hunts, looks round, fights what comes, goes to bed when it's dark, and writes in the chat.
##     Highloam -- --host=Alex --parts=casual --minutes=15 --plan=house,wood,rest --says="hello|off to the hut|goodbye" [--kit]
##     Highloam -- --join=Mike@127.0.0.1 --parts=casual --plan=mine,fight,follow:Alex --orders=<file>
## A line "PLAY Mike: hunt, rest" or "SAYS Mike: anybody seen a cow?" in the orders file steers them while they play.
##     Highloam -- --join=Mike@127.0.0.1 --parts=casual --talk=<folder>
## To play along with a person: every chat line is written to <folder>/Mike.txt as it's heard, orders are read from <folder>/orders.txt
## twice a second, and a plain "follow me", "stop", "get some wood" in the chat is done at once.
## The host opens the hut's place with a line in the chat, and says when it's over.

const HERE := "A hut here? "            # the host's line, with the place behind it
const OVER := "That was it for today."
const DAWN := 0.34                       # when it begins: a day is twenty minutes, so the night falls after nine or ten
const W := 6                             # the hut outside, and how high its walls are
const L := 5
const H := 3
const ARM := 4.7
const TORCH := 38
const NAMES := ["Alex", "Mike", "Sam", "John"]

var with: Together
var called := ""
var minutes := 15.0
var plan: PackedStringArray = []
var orders := ""
var talk := ""
var own: PackedStringArray = []          # what they themselves want to say: hello, a line for each thing they start on, and goodbye
var site = null                          # Vector3i: the hut's corner, on the ground
var over := false
var stat := {"placed": 0, "broken": 0, "beaten": 0, "deaths": 0, "chat": 0, "jumped back": 0, "walked": 0.0}
var _seen_orders := 0
var _given_up := {}                      # cell -> times it wouldn't go
var _t0 := 0
var _last := Vector3.ZERO
var _busy_until := 0
var _slept := false
var _next_shot := 0
var _was_night := false
var _laid_bed := false
var _prowl := false
var _tools_done := false
var _nights := 0
var _next_f3 := 0
var _fell := Vector3.INF
var _next_look := 0
var _doing := ""
var _house_told := false
var _gone := 0.0
var _told := false                        # what they do now, somebody asked for
var _met := {}                            # who has written something

func _init(t: Together) -> void:
	super(t.main)
	with = t

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.render_loop_enabled = not _blind()
	Events.on("player_died", _on_died)
	Events.on("chat", _on_chat)
	Events.on("toast", _on_toast)
	Events.on("block_placed", _on_placed)
	Events.on("block_broken", _on_broken)
	Events.on("mob_killed", _on_beaten)

func _exit_tree() -> void:
	RenderingServer.render_loop_enabled = true
	Events.off("player_died", _on_died)
	Events.off("chat", _on_chat)
	Events.off("toast", _on_toast)
	Events.off("block_placed", _on_placed)
	Events.off("block_broken", _on_broken)
	Events.off("mob_killed", _on_beaten)

func _process(_dt: float) -> void: pass

func _physics_process(_dt: float) -> void:
	if talk != "" and _t0 > 0 and (main.company == null or main.world == null):
		_gone += _dt
		if _gone > 4.0: get_tree().quit()          # (the host has closed the world)
		return
	if p == null or not is_instance_valid(p): return
	var d := Vector2(p.position.x - _last.x, p.position.z - _last.z).length()
	if d > 3.0 and _died == "" and Time.get_ticks_msec() > _busy_until:
		stat["jumped back"] += 1
		say("LOOK HERE  moved %.1f blocks at once, from %s to %s" % [d, _last.round(), p.position.round()])
	elif d < 3.0: stat.walked += d
	_last = p.position
	if DisplayServer.get_name() != "headless":
		var n := int((Time.get_ticks_msec() - _t0) / 1000.0 / EACH)
		if n > _snaps:
			_snaps = n
			_snap(n)
	if talk != "" and _t0 > 0 and Time.get_ticks_msec() > _next_look:
		_next_look = Time.get_ticks_msec() + 500
		_read_orders()
	if Time.get_ticks_msec() > _next_f3 and main.ui != null:
		_next_f3 = Time.get_ticks_msec() + 30000
		say("F3 " + main.ui.hud.debug_label.text.replace("\n", " | "))

## what's on the screen right now, all four at about the same moments: snap_<number>.jpg
const EACH := 15.0
var _snaps := -1
func _snap(n: int) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 2: await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	RenderingServer.render_loop_enabled = not _blind()
	if img != null and not img.is_empty(): img.save_jpg("%s/snap_%s_%03d.jpg" % [folder, called, n], 0.88)

func say(s: String) -> void:
	print("%s %s: %s" % [clock_now(), called, s])

func clock_now() -> String:
	var s := (Time.get_ticks_msec() - _t0) / 1000
	return "%02d:%02d" % [s / 60, s % 60]

func write(line: String) -> void:
	if main.company != null:
		stat.chat += 1
		if with.guest: say("writes: " + line)
		main.company.write(line.left(Names.LINE_MOST))

func _on_toast(d: Dictionary) -> void:
	var t := String(d.get("text", ""))
	if t.contains("prowling"): _prowl = true
	if p != null: say("(%s)" % t)

func _on_placed(_d: Dictionary) -> void: stat.placed += 1
func _on_broken(_d: Dictionary) -> void: stat.broken += 1
func _on_beaten(_d: Dictionary) -> void: stat.beaten += 1

func _on_chat(d: Dictionary) -> void:
	var t := String(d.text)
	print("%s%s <%s> %s" % [clock_now(), (" " + called + " reads") if with.guest else "", d.who, t])
	if t.begins_with(HERE):
		var n := t.substr(HERE.length()).split(" ", false)
		if n.size() == 3 and site == null:
			site = Vector3i(int(n[0]), int(n[1]), int(n[2]))
			_plan_of_hut.call_deferred()       # (before anybody has changed the ground)
	elif t.begins_with(OVER): over = true
	if talk != "":
		_note("<%s> %s%s" % [d.who, t, "" if d.who in NAMES else _where_i_am(String(d.who))])
		if d.who not in NAMES and not t.begins_with(HERE) and not t.begins_with(OVER): _asked(String(d.who), t)
	if d.who != called and not _met.has(d.who):
		_met[d.who] = true
		if not with.guest and site != null: write.call_deferred(HERE + "%d %d %d" % [site.x, site.y, site.z])      # (who comes later)

## what a person writes, and how things stand, for whoever reads along
func _note(line: String) -> void:
	var path := "%s/%s.txt" % [talk, called]
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null: return
	f.seek_end()
	f.store_line("%s %s" % [Time.get_time_string_from_system(), line])
	f.close()

func _where_i_am(who: String) -> String:
	if p == null: return ""
	var f: Friend = null
	for x: Friend in main.company.friends.values(): if x.called == who: f = x
	var bag := {}
	for s in main.inventory.slots: if s != null: bag[Data.name_of(int(s.id))] = int(bag.get(Data.name_of(int(s.id)), 0)) + int(s.count)
	return "   [%s: %s blocks from them, doing %s, health %.0f, has %s]" % [called, "?" if f == null else "%.0f" % f.position.distance_to(p.position), _doing, main.survival.health, bag]

## the plain wishes a person writes: [what to do, how many times over, the answer]
const WISHES := [
	[["stop", "stay", "wait here", "stand still"], "stay", 8, ["Okay, staying here", "Stopping"]],
	[["follow", "come here", "come with", "come to", "over here", "lets go", "let's go"], "follow", 10, ["On my way", "Right behind you"]],
	[["want one", "want this", "want it", "take this", "take it", "pick it up", "for you"], "take", 1, ["Yes please! Drop it in front of me", "Sure, throw it over here"]],
	[["build", "base", "house", "hut", "shelter"], "house", 4, ["Yes, let's build", "Okay, I'll help build"]],
	[["wood", "tree", "trees", "logs", "chop"], "wood", 1, ["Okay, getting wood", "I'll cut some wood"]],
	[["hunt", "cow", "cows", "pig", "pigs", "food", "meat"], "hunt", 1, ["Okay, off hunting", "I'll find us some food"]],
	[["mine", "dig", "stone", "cobble", "cobblestone"], "mine", 1, ["Okay, going digging", "I'll get some stone"]],
	[["fight", "guard", "protect", "monsters", "zombies"], "fight", 2, ["I'll keep them off you", "Okay, keeping watch"]],
	[["explore", "look around"], "explore", 1, ["Okay, having a look round", "Let's see what's out there"]]]

## which wish a line holds, or an empty list. "Don't", "that's mine" and long stories are none
static func wish_in(line: String) -> Array:
	var words := " " + line.to_lower().replace("’", "'") + " "
	for c in [".", ",", "!", "?", ":"]: words = words.replace(c, " ")
	if words.split(" ", false).size() > 9: return []
	for no in [" don't ", " dont ", " not ", " is mine ", " that's mine ", " thats mine ", " what ", " why ", " how "]: if words.contains(no): return []
	for w: Array in WISHES:
		for k: String in w[0]: if words.contains(" %s " % k): return w
	return []

func _asked(who: String, line: String) -> void:
	var low := line.to_lower()
	var others := NAMES.filter(func(n: String) -> bool: return n != called and low.contains(n.to_lower()))
	if not others.is_empty() and not low.contains(called.to_lower()): return      # (somebody else was meant)
	if low.contains("where"):
		if low.contains("build") or low.contains("house"):
			write.call_deferred("Nowhere yet. Say 'build a house' and I'll find a place" if site == null else "At %d %d %d. Say 'build' and I'll help" % [site.x, site.y, site.z])
		elif low.contains("you"): write.call_deferred("I'm at %d %d %d" % [p.position.x, p.position.y, p.position.z])
		return
	var w := wish_in(line)
	if w.is_empty(): return
	var todo: PackedStringArray = []
	for i in int(w[2]): todo.append(w[1] + (":" + who if w[1] == "follow" else ""))
	if w[1] == "house": todo.append_array(["torches", "house", "chest", "house"] if called != "Mike" else ["house", "torches", "house"])
	_steer(todo)
	write.call_deferred((w[3] as Array).pick_random())
	if w[1] == "house" and site == null and (low.contains(called.to_lower()) or called == NAMES[0]):      # (one of us picks the place, both hear of it)
		var by := p.position
		for f: Friend in main.company.friends.values(): if f.called == who: by = f.position
		var at := _level_ground(by)
		write.call_deferred("There's no level ground here. Lead me somewhere flat" if at.y < 0 else HERE + "%d %d %d" % [at.x, at.y, at.z])

## leaves what they're at for something else
const CALLED_AWAY := "(called away)"
func _steer(to_do: PackedStringArray) -> void:
	plan = to_do
	_told = true
	if talk != "" and _doing != "" and _died == "": _died = CALLED_AWAY

func left() -> float: return minutes * 60.0 - (Time.get_ticks_msec() - _t0) / 1000.0

# ── the whole of it ──
func play() -> void:
	_t0 = Time.get_ticks_msec()
	_busy_until = _t0 + 3000
	p = main.player
	called = main.company.called
	_last = p.position
	folder = "user://casual"
	DirAccess.make_dir_recursive_absolute(folder)
	if talk != "":
		DirAccess.make_dir_recursive_absolute(talk)
		orders = talk + "/orders.txt"
		if FileAccess.file_exists(orders): _seen_orders = FileAccess.get_file_as_string(orders).split("\n", false).size()      # (of an earlier round)
		_note("%s is in the world" % called)
	if "--kit" in OS.get_cmdline_user_args(): _kit()
	await tap("debug")
	if not main.debug_on: main.debug_on = true
	if not with.guest:
		main.time_of_day = float(Together.asked("--from=")) if Together.asked("--from=") != "" else DAWN
		Game.time_of_day = main.time_of_day
		await until(func() -> bool: return _met.size() >= int(maxf(1.0, float(Together.asked("--friends=")))), 60.0)
		await wait(1.0)
		var at := _level_ground()
		if "--no-hut" in OS.get_cmdline_user_args(): pass      # (like a person: what they want they write)
		elif at.y < 0: say("LOOK HERE  no level ground for a hut")
		else: write(HERE + "%d %d %d" % [at.x, at.y, at.z])
	else:
		await wait(randf_range(0.5, 2.0))
		if own.is_empty(): write(["Hi!", "Hello, I'm in", "Hey, made it in"][randi() % 3])
		else: _own_line()
		await until(func() -> bool: return site != null or not plan.is_empty(), 70.0 if talk == "" else 4.0)
	await wait(randf_range(1.0, 4.0))
	while not over and main.world != null and main.company != null:
		if left() <= 0.0 and not with.guest:
			write(OVER + " " + _score())
			over = true
			break
		if left() < -120.0: break                  # (the host is gone without a word)
		_read_orders()
		if _died == CALLED_AWAY: _died = ""
		if _died != "": await _up_again()
		elif foe(12.0) != null: await _defend()
		elif _dark() and not _slept and site != null: await _to_bed()
		else:
			if not _dark(): _slept = false
			var next := "rest"
			if not _tools_done and _tool("Axe") == false:
				await _tools()
				_tools_done = true
				continue
			if not plan.is_empty():
				next = plan[0]
				plan.remove_at(0)
			elif _told:
				_told = false
				next = "follow" if talk != "" else "rest"
			elif left() > 60.0: next = (["house", "fight", "mine", "rest"] if _dark() else ["wood", "house", "house", "hunt", "explore", "mine", "rest"]).filter(func(w: String) -> bool: return site != null or w != "house").pick_random()
			say("-- " + next)
			_doing = next
			await _do(next)
			_doing = ""
		let_go()
		if Game.state == Game.State.INVENTORY: main.ui.close_container()
		var f := _nearest_friend()
		var company := f != null and f.position.distance_to(p.position) < 14.0 and _sees(f.eye_position())
		if Time.get_ticks_msec() > _next_shot + (0 if company else 40000):
			_next_shot = Time.get_ticks_msec() + 25000
			await _picture()
		await wait(0.3)
	let_go()
	if not own.is_empty(): _own_line()
	# once more together, for the picture
	if main.world != null and main.company != null and site != null and _died == "":
		var c := Vector3(site) + Vector3(W * 0.5, 0, L + 3.0)
		await go(c + (Vector3(0, 0, 5.0) if called == "Mike" else Vector3({"Alex": -1.5, "Sam": 0.0}.get(called, 1.5), 0, 0)), 0.7, 25.0)
		aim(c + (Vector3(0, 1.8, 0) if called == "Mike" else Vector3(0, 1.6, 5.0)))      # (Mike has the camera)
		await wait(6.0)
		await _picture()
		await wait(1.0)
	say("DONE %s" % JSON.stringify(stat))

func _own_line() -> void:
	write(own[0])
	own.remove_at(0)

func _score() -> String:
	return "%d of the hut's %d blocks stand" % [_plan_of_hut().filter(_stands).size(), _plan_of_hut().size()] if site != null else "No hut, though"

## what somebody says when they start on something, now and then
static var PLANKS := [Blocks.PLANKS, 26, 29]
static var LOGS := [Blocks.LOG, Blocks.BIRCH_LOG, Blocks.PINE_LOG]

const SAYS := {"wood": ["Getting us some wood", "Timber! Mind your heads", "We're low on planks, off to the trees"], "house": ["Back to the hut", "I'll do some walls", "Who's got the roof?"],
	"mine": ["I'll dig a bit over there", "Going down for stone", "Anybody need cobble?"], "hunt": ["Dinner time", "Seen any pigs?"], "explore": ["Having a look round", "Back in a minute, going for a walk"],
	"chest": ["There's a chest inside, help yourselves"], "torches": ["Some light round the hut"], "fight": ["I'll keep watch"], "follow": ["Wait for me", "Coming along"], "rest": ["Nice spot, this", "Five minutes' rest", "Looks good from here"]}

func _do(what: String) -> void:
	var lines: Array = SAYS.get(what.get_slice(":", 0).strip_edges(), [])
	if own.size() > 1: _own_line()
	elif not lines.is_empty() and not _told and randf() < 0.4: write(lines[randi() % lines.size()])
	match what.get_slice(":", 0).strip_edges():
		"wood": await _wood()
		"house": await _house(100.0)
		"mine": await _mine()
		"hunt": await _hunt()
		"explore": await _explore()
		"chest": await _chest()
		"torches": await _torches()
		"fight": await _patrol()
		"stay": await _stay()
		"take": await _take()
		"follow": await _follow(what.get_slice(":", 1).strip_edges() if what.contains(":") else "")
		_: await _rest()

## "PLAY Mike: wood, house" and "SAYS Mike: hello" lines, each read once
func _read_orders() -> void:
	if orders == "" or not FileAccess.file_exists(orders): return
	var all := FileAccess.get_file_as_string(orders).split("\n", false)
	var asked_for: PackedStringArray = []
	for i in range(_seen_orders, all.size()):
		var s := all[i].strip_edges()
		if s.begins_with("PLAY %s:" % called):
			for w in s.get_slice(":", 1).split(",", false): asked_for.append(w.strip_edges().to_lower().replace("follow ", "follow:"))
			say("steered: " + ", ".join(asked_for))
		elif s.begins_with("SAYS %s:" % called): write(s.substr(6 + called.length()).strip_edges())
	_seen_orders = all.size()
	if not asked_for.is_empty(): _steer(asked_for)

func _kit() -> void:
	var inv: Inventory = main.inventory
	for i in 4: inv.armor[i] = Items.mk_stack(PlaytestCapture._named("Iron " + ["Helmet", "Chestplate", "Leggings", "Boots"][i]), 1)
	for s: Array in [["Iron Sword", 1], ["Iron Axe", 1], ["Iron Pickaxe", 1], ["Oak Planks", 64], ["Oak Log", 16], ["Glass", 8], ["Torch", 24], ["Bedroll", 1], ["Steak", 16], ["Oak Planks", 64], ["Chest", 1]]:
		inv.add(PlaytestCapture._named(s[0]), s[1])
	inv.changed()

## takes it in the hand: out of the bag into the last place of the hotbar if it must
func hold(item: String) -> bool: return hold_id(PlaytestCapture._named(item))

func hold_any(ids: Array) -> bool: return ids.any(hold_id)

func has(ids: Array) -> int: return ids.reduce(func(n: int, id: int) -> int: return n + main.inventory.count(id), 0)

func hold_id(id: int) -> bool:
	var inv: Inventory = main.inventory
	for i in inv.slots.size():
		if inv.slots[i] != null and int(inv.slots[i].id) == id:
			var to := i
			if i >= 9:
				to = 8
				var was = inv.slots[8]
				inv.slots[8] = inv.slots[i]
				inv.slots[i] = was
				inv.changed()
			main.interaction.select(to)
			return true
	return false

# ── where, and who ──
func _dark() -> bool: return main.time_of_day > 0.84 or main.time_of_day < 0.2

func foe(within: float) -> Mob:
	var best: Mob = null
	for m: Mob in main.mobs.mobs:
		if not m.alive() or not m.hostile or m.type == "spider" and Game.daylight > 0.5 or absf(m.body.pos.y - p.position.y) > 4.0: continue
		var d := m.body.pos.distance_to(p.position)
		if d < within and _sees(m.body.pos + Vector3(0, 1.0, 0)):
			within = d
			best = m
	return best

func _any_foe(within: float) -> Mob:
	var best: Mob = null
	for m: Mob in main.mobs.mobs:
		if m.alive() and m.hostile and m.body.pos.distance_to(p.position) < within:
			within = m.body.pos.distance_to(p.position)
			best = m
	return best

func _sees(at: Vector3) -> bool:
	var to := at - p.eye_position()
	return main.world.raycast(p.eye_position(), to.normalized(), maxf(to.length() - 0.8, 0.1), false, true).is_empty()

## the levellest W by L near you, above the water and clear of trees
## the flattest place near there
func _level_ground(by := Vector3.INF) -> Vector3i:
	if by == Vector3.INF: by = p.position
	var best := Vector3i(0, -1, 0)
	var least := INF
	for r in range(0, 40, 4):
		for k in maxi(1, r / 2):
			var at := Vector2i((Vector2(by.x, by.z) + Vector2.from_angle(TAU * k / maxf(1.0, r / 2)) * r).floor())
			var low := 999
			var high := 0
			var bad := 0.0
			for z in range(-2, L + 4):
				for x in range(-2, W + 2):
					var g := ground(at.x + x, at.y + z)
					if g <= Blocks.SEA: bad += 50.0
					low = mini(low, g)
					high = maxi(high, g)
					for y in range(1, 7): if Blocks.solid[block(Vector3i(at.x + x, g + y, at.y + z))] == 1: bad += 3.0
			bad += (high - low) * 12.0 + r * 0.3
			if bad < least:
				least = bad
				best = Vector3i(at.x, high + 1, at.y)
	return best if least < 100.0 else Vector3i(0, -1, 0)

# ── the hut ──
## [cell, block]: from the ground up; a gap for the door in the south wall, a window in each other one, and a flat roof between the walls
var _hut: Array = []
func _plan_of_hut() -> Array:
	if not _hut.is_empty() or site == null: return _hut
	for y in range(-3, H):
		for z in L:
			for x in W:
				var q: Vector3i = site + Vector3i(x, y, z)
				var edge := x == 0 or z == 0 or x == W - 1 or z == L - 1
				var corner := (x == 0 or x == W - 1) and (z == 0 or z == L - 1)
				if y < 0:                          # (what the ground lacks)
					if Blocks.solid[block(q)] == 0 and (edge or y == -1): _hut.append([q, Blocks.PLANKS])
				elif edge:
					if x == W / 2 and z == L - 1 and y < 2: continue
					if y == 1 and (z == 0 and x == W / 2 or x in [0, W - 1] and z == L / 2): continue      # (a window)
					_hut.append([q, Blocks.LOG if corner else Blocks.PLANKS])
				elif y == H - 1: _hut.append([q, Blocks.PLANKS])
	return _hut

func _stands(e: Array) -> bool: return Blocks.solid[block(e[0])] == 1

func _in_hut(q: Vector3i, more := 1) -> bool:
	return site != null and q.x >= site.x - more and q.x < site.x + W + more and q.z >= site.z - more and q.z < site.z + L + more

func _house(cap: float) -> void:
	if site == null:
		await wait(3.0)
		return
	if not _house_told: _given_up.clear()          # (what didn't work then may work now)
	if has(PLANKS) < 6 and has(LOGS) < 3: await _wood()
	if has(PLANKS) < 6: await _make_planks()
	var t0 := Time.get_ticks_msec()
	var mid := Vector3(site) + Vector3(W, 0, L) * 0.5
	if p.position.distance_to(mid) > 12.0: await go(mid + Vector3(0, 0, L), 3.0, 30.0)
	while Time.get_ticks_msec() - t0 < cap * 1000.0 and _died == "" and foe(9.0) == null and not over and not (_dark() and not _slept):
		var e = _next_cell()
		if e == null:
			if not _house_told: say("the house: missing %s" % [_plan_of_hut().filter(func(x: Array) -> bool: return not _stands(x)).map(func(x: Array) -> String: return "%s%s" % [x[0] - site, " (%d tries)" % _given_up[x[0]] if _given_up.has(x[0]) else ""])])
			if talk != "" and not _house_told and _plan_of_hut().filter(_stands).size() > _plan_of_hut().size() * 0.85:
				_house_told = true
				if called == NAMES[0] or main.company.friends.size() < 2: write("The house stands! What do we add next?")
			return
		if not await _lay(e[0], int(e[1])) and has(PLANKS) + has(LOGS) > 0: _given_up[e[0]] = int(_given_up.get(e[0], 0)) + 1
		if has(PLANKS) < 2:
			await _make_planks()
			if has(PLANKS) < 2:
				await _wood()
				await _make_planks()
		await wait(0.15)

## the nearest of the lowest that's missing and has something to go against; the friends' own spots are left to them
func _next_cell():
	var best = null
	var least := INF
	for e: Array in _plan_of_hut():
		if _stands(e) or int(_given_up.get(e[0], 0)) > 5: continue
		if Blocks.replaceable[block(e[0])] == 0: continue
		if _faces(e[0]).is_empty(): continue
		var at := Vector3(e[0]) + Vector3(0.5, 0.5, 0.5)
		var d: float = at.distance_to(p.position) + (e[0].y - site.y) * 9.0 + float(_given_up.get(e[0], 0)) * 14.0
		for f: Friend in main.company.friends.values(): if f.position.distance_to(at) < 2.0: d += 8.0
		if d < least:
			least = d
			best = e
	return best

## the sides of its neighbours it can be put against: [where to look, the neighbour, which way the side looks]
func _faces(q: Vector3i) -> Array:
	var out := []
	if block(q) != Blocks.AIR:                     # (grass stands there: it's put into its place)
		if Blocks.replaceable[block(q)] == 1 and not Blocks.is_liquid(block(q)): out.append([Vector3(q) + Vector3(0.5, 0.35, 0.5), q, Vector3i.ZERO])
	for n: Vector3i in [Vector3i.UP, Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD, Vector3i.DOWN]:
		var on := q - n
		if Blocks.solid[block(on)] == 1 and Data.blocks[block(on)].get("interact") == null: out.append([Vector3(on) + Vector3(0.5, 0.5, 0.5) + Vector3(n) * 0.49, on, n])
	return out

func _hits(eye: Vector3, f: Array) -> bool:
	var to: Vector3 = f[0] - eye
	if to.length() > ARM: return false
	var r: Dictionary = main.world.raycast(eye, to.normalized(), ARM)
	return not r.is_empty() and r.pos == f[1] and (f[2] == Vector3i.ZERO or Vector3i(r.normal) == f[2])

## a cell of the plan, put there by hand: walk to where its neighbour's side can be seen, look at it, and click; jump if it's too high
func _lay(q: Vector3i, id: int) -> bool:
	if not (id == Blocks.LOG and hold_any(LOGS)) and not (id in PLANKS and hold_any(PLANKS)) and not hold_id(id) and not hold_any(PLANKS): return false
	var best := []
	var least := INF
	for f: Array in _faces(q):
		for high: float in [0.0, 1.0]:                    # on your feet, or at the top of a jump
			for k in 48:
				var at: Vector2 = Vector2(q.x + 0.5, q.z + 0.5) + Vector2.from_angle(TAU * k / 12.0) * [1.7, 2.8, 1.1, 0.5][k / 12]
				var y := _floor_at(at, mini(q.y, floori(p.position.y + 0.1)))      # (not on the roof: nobody gets up there)
				if y < 0 or absf(y + 1 - p.position.y) > 3.0: continue
				var eye := Vector3(at.x, y + 1.0 + p.eye_position().y - p.position.y + high, at.y)
				if not _hits(eye, f): continue
				var d: float = at.distance_to(Vector2(p.position.x, p.position.z)) + high * 2.0 + randf() * 2.0 * int(_given_up.get(q, 0))      # (another place each time)
				if d < least:
					least = d
					best = [Vector3(at.x, y + 1.0, at.y), f, high]
	if best.is_empty(): return false
	if Vector2(best[0].x - p.position.x, best[0].z - p.position.z).length() > 0.35:
		for by: Vector3 in _round_the_walls(best[0] as Vector3): await go(by, 0.4, 6.0)
		if not await go(best[0], 0.3, 6.0): return false
	await wait(0.1)
	var f: Array = best[1]
	press("jump", best[2] > 0.0 and not _hits(p.eye_position(), f))
	for i in 80:
		aim(f[0])
		var on: bool = main.interaction.target.get("pos") == f[1] and (f[2] == Vector3i.ZERO or Vector3i(main.interaction.target.get("normal", Vector3i.ZERO)) == f[2])
		_click(on)
		await get_tree().physics_frame
		if Blocks.solid[block(q)] == 1: break
	_click(false)
	press("jump", false)
	return Blocks.solid[block(q)] == 1

## over which corners, or through the door, they get there without walking into a wall. Empty: straight on, or there is no way
func _round_the_walls(to: Vector3) -> Array:
	var c := Vector3(site)
	var spots := [p.position, to, c + Vector3(W / 2 + 0.5, 0, L + 1.0), c + Vector3(W / 2 + 0.5, 0, L - 1.5),
		c + Vector3(-1.2, 0, -1.2), c + Vector3(W + 1.2, 0, -1.2), c + Vector3(W + 1.2, 0, L + 1.2), c + Vector3(-1.2, 0, L + 1.2)]
	var over := {0: -1}
	var next := [0]
	while not next.is_empty():
		var i: int = next.pop_front()
		if i == 1: break
		for k in range(1, spots.size()):
			if over.has(k) or not _open_way(spots[i], spots[k]): continue
			over[k] = i
			next.append(k)
	var out := []
	var at: int = over.get(1, 0)
	while at > 0:
		out.push_front(spots[at])
		at = over[at]
	return out

func _open_way(a: Vector3, b: Vector3) -> bool:
	var y := floori(p.position.y + 0.1)
	var side := Vector3(b.z - a.z, 0, a.x - b.x).normalized() * 0.3
	var n := ceili(Vector2(b.x - a.x, b.z - a.z).length() / 0.3)
	for i in range(1, n + 1):
		for s: Vector3 in [side, -side]:
			var q := a.lerp(b, i / float(n)) + s
			var full := func(up: int) -> bool: return Blocks.solid[block(Vector3i(floori(q.x), y + up, floori(q.z)))] == 1
			if full.call(1) or (full.call(0) and full.call(2)): return false
	return true

func _click(down: bool) -> void:
	if down: Input.action_press("use")
	else: Input.action_release("use")

## the ground somebody of your size can stand on there, at most a little above or below; -1: none
func _floor_at(at: Vector2, near: int) -> int:
	for y in range(near, near - 5, -1):
		var c := Vector3i(floori(at.x), y, floori(at.y))
		if Blocks.solid[block(c)] == 1 and Blocks.solid[block(c + Vector3i.UP)] == 0 and Blocks.solid[block(c + Vector3i.UP * 2)] == 0:
			# (room for your shoulders)
			for o: Vector2 in [Vector2(0.3, 0), Vector2(-0.3, 0), Vector2(0, 0.3), Vector2(0, -0.3)]:
				for up in [1, 2]: if Blocks.solid[block(Vector3i(floori(at.x + o.x), y + up, floori(at.y + o.y)))] == 1: return -1
			return y
	return -1

# ── wood, stone, meat ──
func _wood() -> void:
	var at := _nearest(func(q: Vector3i) -> bool: return WildTrees.is_log(block(q)) and not WildTrees.is_log(block(q + Vector3i.DOWN)) and not _in_hut(q, 2) and not _theirs(q), 34)
	if at.y < 0:
		await _explore()
		return
	if not await go(Vector3(at) + Vector3(0.5, 0, 0.5), 2.0, 30.0) and p.position.distance_to(Vector3(at)) > 4.5: return
	_tool("Axe")
	for up in [1, 0]:
		var q := at + Vector3i(0, up, 0)
		if not WildTrees.is_log(block(q)): continue
		await _dig(q, 12.0)
		if not WildTrees.is_log(block(q)): break
	press("move_back", true)                       # out of its way
	await wait(1.2)
	press("move_back", false)
	await wait(5.0)
	await _pick_up(Vector3(at), 11.0, 16.0)

## what lies about there, walked to one after the other
func _pick_up(at: Vector3, within: float, cap: float) -> void:
	var t0 := Time.get_ticks_msec()
	var tried := {}
	while Time.get_ticks_msec() - t0 < cap * 1000.0 and _died == "" and foe(7.0) == null:
		var best = null
		var least := within
		for d: Dictionary in main.drops.drops:
			var pos: Vector3 = d.body.pos
			if pos.distance_to(at) > within or tried.has(Vector3i(pos.floor())): continue
			if pos.distance_to(p.position) < least or best == null:
				least = pos.distance_to(p.position)
				best = pos
		if best == null: return
		tried[Vector3i((best as Vector3).floor())] = true
		await go(best, 0.8, 5.0)
		await wait(0.2)

## somebody else is at it already
func _theirs(q: Vector3i) -> bool:
	return main.company.friends.values().any(func(f: Friend) -> bool: return Vector2(f.position.x - q.x, f.position.z - q.z).length() < 3.5)

func _dig(q: Vector3i, cap: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Blocks.solid[block(q)] == 1 and Time.get_ticks_msec() - t0 < cap * 1000.0 and _died == "":
		aim(Vector3(q) + Vector3(0.5, 0.5, 0.5))
		press("attack", true)
		await get_tree().physics_frame
	press("attack", false)
	return Blocks.solid[block(q)] == 0

## the nearest block of a kind round you, looked for column by column; y < 0: none
func _nearest(what: Callable, within: int) -> Vector3i:
	var o := Vector3i(p.position.floor())
	for r in range(2, within):
		for i in range(-r, r + 1):
			for e: Vector2i in [Vector2i(i, -r), Vector2i(i, r), Vector2i(-r, i), Vector2i(r, i)]:
				for y in range(-4, 7):
					var q := o + Vector3i(e.x, y, e.y)
					if what.call(q): return q
	return Vector3i(0, -1, 0)

## steps down into the ground, away from the hut, a torch at the end, and back up
func _mine() -> void:
	if not _tool("Pickaxe"):
		await _tools()
		if not _tool("Pickaxe"): return
	var out := Vector3(p.position)
	if site != null and _in_hut(Vector3i(out.floor()), 7):
		await go(Vector3(site) + Vector3(-14.0 if called == "Mike" else W + 14.0, 0, L * 0.5), 2.0, 20.0)
		out = p.position
	var d := Vector3i(-1 if called == "Mike" else 1, 0, 0)
	_tool("Pickaxe")
	var found := {}
	for i in 9:
		if _died != "" or foe(5.0) != null: break
		var f := Vector3i(p.position.floor()) + d
		for q: Vector3i in [f + Vector3i(0, 1, 0), f, f + Vector3i(0, -1, 0)]:
			var id := block(q)
			if id == Blocks.WATER or id == Blocks.LAVA: return
			if Blocks.solid[id] == 1 and await _dig(q, 6.0): found[Data.name_of(id)] = int(found.get(Data.name_of(id), 0)) + 1
		for c: Vector3i in _ores(f):               # what shows in the walls
			if await _dig(c, 6.0): found["ore"] = int(found.get("ore", 0)) + 1
		if not await go(Vector3(f) + Vector3(0.5, 0, 0.5), 0.3, 3.0): break
		await wait(0.2)
	if hold("Torch"):
		p.pitch = -0.9
		await wait(0.15)
		await _use_once()
	say("dug %s" % found)
	if main.inventory.count(PlaytestCapture._named("Coal")) > 0: write("Coal! Got some coal")
	await go(out, 1.0, 14.0)
	if main.inventory.count(Blocks.COBBLE) >= 3: await _tools()

func _ores(at: Vector3i) -> Array:
	var out := []
	for y in range(-1, 3):
		for z in range(-2, 3):
			for x in range(-2, 3):
				var q := at + Vector3i(x, y, z)
				if Data.name_of(block(q)).ends_with("Ore") and _sees(Vector3(q) + Vector3(0.5, 0.5, 0.5)): out.append(q)
	return out

func _use_once() -> void:
	_click(true)
	await wait(0.1)
	_click(false)
	await wait(0.2)

func _hunt() -> void:
	var best: Mob = null
	var within := 60.0
	for m: Mob in main.mobs.mobs:
		if m.alive() and m.type in ["cow", "pig", "sheep", "chicken"] and m.body.pos.distance_to(p.position) < within:
			within = m.body.pos.distance_to(p.position) + (0.0 if m.type == "sheep" else 25.0)
			best = m
	if best == null:
		write("No animals about here. Seen any?")
		await _explore()
		return
	var kind := best.type
	_weapon()
	await _go_for(best, 30.0)
	if not is_instance_valid(best) or not best.alive(): say("hunted a " + kind)
	await _pick_up(p.position, 5.0, 5.0)
	await _bed_for_me()

## to them and at them with what's in your hand
func _go_for(m: Mob, cap: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < cap * 1000.0 and _died == "" and is_instance_valid(m) and m.alive():
		var away := m.body.pos.distance_to(p.position)
		aim(m.body.pos + Vector3(0, float(m.def.get("h", 1.6)) * 0.6, 0))
		press("move_forward", away > 2.2)
		press("sprint", away > 4.0)
		press("jump", p.hit_wall or p.in_water)
		press("attack", away < 3.6)
		await wait(0.1)
		press("attack", false)
		await wait(0.05)
	let_go()

func _defend() -> void:
	var m := foe(12.0)
	if m == null: return
	_weapon()
	var kind := m.type
	await _go_for(m, 25.0)
	if not is_instance_valid(m) or not m.alive():
		say("beat a " + kind)
		if randf() < 0.35: write(["Got that %s" % kind, "One %s less" % kind, "Who let the %s in?" % kind][randi() % 3])
	await _eat()

func _eat() -> void:
	if main.survival.hunger > 16.0: return
	var food := -1
	for st in main.inventory.slots: if st != null and Items.food_of(int(st.id)) > 0: food = int(st.id)
	if food < 0 or not hold_id(food): return
	p.pitch = 0.6                                  # (not at a chest)
	_click(true)
	await wait(2.4)
	_click(false)

func _patrol() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000 and _died == "":
		await wait(0.1)                    # (one that's seen and too far to fight mustn't hold up the game)
		var m := foe(20.0)
		if m != null:
			await _defend()
			continue
		if site == null: break
		var a := randf() * TAU
		await go(Vector3(site) + Vector3(W, 0, L) * 0.5 + Vector3(cos(a), 0, sin(a)) * 10.0, 1.5, 8.0)
	let_go()

# ── round and about ──
func _explore() -> void:
	var a := randf() * TAU
	var from := p.position
	var to := from
	for i in 12:                                   # a way that stays on land
		a += TAU / 12.0
		var wet := 0
		for s in range(8, 64, 8): if main.world.gen.surface_height(floori(from.x + cos(a) * s), floori(from.z + sin(a) * s)) <= Blocks.SEA: wet += 1
		if wet == 0: break
	to = from + Vector3(cos(a), 0, sin(a)) * randf_range(35.0, 60.0)
	await go(to, 3.0, 22.0)
	if foe(12.0) == null:
		p.yaw += PI
		await wait(1.0)
		await _picture()
		if site != null: await go(Vector3(site) + Vector3(W * 0.5, 0, L + 4.0), 3.0, 26.0)

func _follow(who: String) -> void:
	var f: Friend = null
	for x: Friend in main.company.friends.values(): if f == null or x.called == who: f = x
	if f == null: return
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000 and _died == "" and is_instance_valid(f) and foe(9.0) == null:
		if Vector2(f.position.x - p.position.x, f.position.z - p.position.z).length() > 3.0: await go(f.position, 2.5, 2.0)
		else:                              # (or right above or below you: on the roof, down a shaft)
			aim(f.eye_position())
			await wait(0.5)
			if randf() < 0.1: await tap("jump")

func _stay() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000 and _died == "" and foe(9.0) == null:
		var f := _nearest_friend()
		if f != null and is_instance_valid(f): aim(f.eye_position())
		await wait(0.5)

## what somebody throws them
func _take() -> void:
	for i in 5:
		var f := _nearest_friend()
		if f == null or _died != "": return
		if f.position.distance_to(p.position) > 3.0: await go(f.position, 2.5, 8.0)
		await _pick_up(p.position, 7.0, 5.0)
		await wait(1.5)

func _rest() -> void:
	var f := _nearest_friend()
	if f != null:
		if f.position.distance_to(p.position) > 5.0: await go(f.position, 3.0, 12.0)
		if is_instance_valid(f): aim(f.eye_position())
	press("sneak", true)
	await wait(1.0)
	press("sneak", false)
	await wait(0.4)
	press("sneak", true)
	await wait(3.0)
	press("sneak", false)
	await _eat()
	await wait(3.0)

func _nearest_friend() -> Friend:
	var best: Friend = null
	for f: Friend in main.company.friends.values():
		if best == null or f.position.distance_to(p.position) < best.position.distance_to(p.position): best = f
	return best

func _torches() -> void:
	if site == null: return
	if main.inventory.count(TORCH) == 0 and main.inventory.count(int(Data.item_ids.COAL)) > 0:
		await _craft(["Stick"], [])
		await _craft(["Torch"], [])
	if main.inventory.count(TORCH) == 0:
		write("No coal for torches yet")
		await _mine()
		return
	for c: Vector2 in [Vector2(-1.5, L + 1.5), Vector2(W + 1.5, L + 1.5), Vector2(W + 1.5, -1.5), Vector2(-1.5, -1.5)]:
		if not hold("Torch") or _died != "" or foe(9.0) != null: return
		await go(Vector3(site) + Vector3(c.x, 0, c.y), 0.8, 9.0)
		p.pitch = -0.85
		await wait(0.15)
		await _use_once()

## one chest for everybody inside the hut: put what you've gathered in it, by opening it
func _chest() -> void:
	if site == null: return
	var q: Vector3i = site + Vector3i(1, 0, 1)
	await go(Vector3(site) + Vector3(W * 0.5, 0, L + 1.0), 0.6, 12.0)      # through the door
	await go(Vector3(site) + Vector3(2.5, 0, 2.5), 0.5, 8.0)
	if block(q) != Blocks.CHEST:
		if main.inventory.count(Blocks.CHEST) == 0:
			await _need_planks(8)
			await _craft(["Chest"], [], true)
			await go(Vector3(site) + Vector3(W * 0.5, 0, L + 1.0), 0.6, 12.0)
			await go(Vector3(site) + Vector3(2.5, 0, 2.5), 0.5, 8.0)
		if not hold_id(Blocks.CHEST): return
		aim(Vector3(q) + Vector3(0.5, 0.0, 0.5))
		await wait(0.15)
		await _use_once()
	_weapon()
	aim(Vector3(q) + Vector3(0.5, 0.5, 0.5))
	await wait(0.2)
	await _use_once()
	if not await until(func() -> bool: return Game.state == Game.State.INVENTORY, 4.0):
		say("the chest didn't open (%s there)" % Data.name_of(block(q)))
		return
	await wait(1.0)
	var c = main.company.goods.mine.get("data") if with.guest else main.block_entities.chest_at(q)
	var put := []
	if c != null:
		for i in main.inventory.slots.size():
			var s = main.inventory.slots[i]
			if s == null or not int(s.id) in [Blocks.COBBLE, Blocks.DIRT, Blocks.STONE, PlaytestCapture._named("Oak Sapling"), PlaytestCapture._named("Apple")]: continue
			for k in c.slots.size():
				if c.slots[k] == null:
					c.slots[k] = s
					main.inventory.slots[i] = null
					put.append("%d %s" % [int(s.count), Data.name_of(int(s.id))])
					break
		main.inventory.changed()
	await wait(1.5)
	main.ui.close_container()
	say("in the chest: %s" % ", ".join(put))
	await go(Vector3(site) + Vector3(W * 0.5, 0, L + 2.0), 0.6, 8.0)

# ── the night ──
func _to_bed() -> void:
	if not _laid_bed and main.inventory.count(PlaytestCapture._named("Bedroll")) == 0:
		_slept = true
		write(["No bed for me tonight. I'll stay up", "I haven't got a bedroll. I'll keep watch", "No wool, no bed. Let's stay by the hut", "I forgot to look for a sheep. Up all night, then"][maxi(0, NAMES.find(called))])
		return
	_prowl = false
	if not _was_night:
		_was_night = true
		write("It's getting dark. Beds?")
	var i := maxi(0, NAMES.find(called))
	var at := Vector3(site) + Vector3(1.5 + (i % 3) * 1.5, 0, 2.5)
	await go(Vector3(site) + Vector3(W * 0.5, 0, L + 1.0), 0.6, 20.0)
	await go(at + Vector3(0, 0, 1.2), 0.5, 8.0)
	var bed := int(Data.block_ids.BEDROLL)
	var q := _nearest_in(bed, 3) if not _laid_bed else _nearest_in(bed, 6)
	if q.y < 0:
		if not hold("Bedroll"):
			_slept = true
			return
		for turn in 8:                             # a free spot of floor before your feet
			p.yaw += TAU / 8.0
			p.pitch = -0.85
			await wait(0.15)
			await _use_once()
			if main.interaction.held_id() != PlaytestCapture._named("Bedroll"): break
		_laid_bed = main.interaction.held_id() != PlaytestCapture._named("Bedroll")
		q = _nearest_in(bed, 4)
		if q.y < 0:
			say("no room for the bedroll at %s" % p.position.round())
			await wait(3.0)
			return
	_weapon()
	aim(Vector3(q) + Vector3(0.5, 0.2, 0.5))
	await wait(0.2)
	await _use_once()
	await wait(0.3)
	if _prowl:                                     # nobody could sleep: go and see to it
		_nights += 1
		if _nights > 6: _slept = true
		var m := _any_foe(16.0)
		if m != null:
			_weapon()
			await _go_for(m, 14.0)
		return
	var day: int = main.day
	var morning := await until(func() -> bool: return main.day > day or main.time_of_day > 0.2 and main.time_of_day < 0.8 or _died != "" or foe(6.0) != null, 25.0)
	if morning and not _dark() and _died == "":
		_slept = true
		say("slept; day %d, %.2f" % [main.day, main.time_of_day])
		await wait(2.0)
		write(["Morning!", "Slept well. Morning, you two", "Is it morning already?", "Good morning, everybody"][i])
		await go(Vector3(site) + Vector3(W * 0.5, 0, L + 2.0), 0.6, 10.0)

func _nearest_in(id: int, r: int) -> Vector3i:
	var o := Vector3i(p.position.floor())
	for y in range(-2, 4):
		for z in range(-r, r + 1):
			for x in range(-r, r + 1): if block(o + Vector3i(x, y, z)) == id: return o + Vector3i(x, y, z)
	return Vector3i(0, -1, 0)

func _up_again() -> void:
	stat.deaths += 1
	say("died: " + _died)
	_fell = p.position
	let_go()
	await until(func() -> bool: return main.ui.death.buttons_enabled(), 10.0)
	_busy_until = Time.get_ticks_msec() + 60000
	main.ui.death.respawn_button.pressed.emit()
	if not await until(func() -> bool: return Game.state == Game.State.PLAYING, 40.0): say("LOOK HERE  doesn't get up again")
	await wait(1.0)
	_last = p.position
	_busy_until = Time.get_ticks_msec() + 1000
	_died = ""
	write("Ouch. On my way back")
	if _fell.distance_to(p.position) < 90.0:
		await go(_fell, 1.5, 30.0)
		await _pick_up(_fell, 6.0, 8.0)

## looks at the nearest friend for a moment, or at the hut
func _picture() -> void:
	var f := _nearest_friend()
	if over: pass
	elif f != null and f.position.distance_to(p.position) < 30.0: aim(f.eye_position())
	elif site != null: aim(Vector3(site) + Vector3(W * 0.5, 1.5, L * 0.5))
	await wait(0.8)

# ── making things ──
## the best of that kind you have, in the hand
func _tool(kind: String) -> bool:
	for of: String in ["Diamond ", "Iron ", "Stone ", "Wooden "]: if hold(of + kind): return true
	return false

func _weapon() -> void:
	if not _tool("Sword"): _tool("Axe")

## makes these, one of each, as the recipe book does: open the screen, click the recipe, take what comes out
func _craft(what: Array, times: Array, bench := false) -> int:
	if bench:
		if not await _at_the_bench(): return 0
	else: main.interaction.open_container("inventory")
	if not await until(func() -> bool: return Game.state == Game.State.INVENTORY, 4.0): return 0
	var logic = main.ui.container.logic
	var made := 0
	for i in what.size():
		for n in (int(times[i]) if i < times.size() else 1):
			for r: Dictionary in Data.recipes:
				if Data.name_of(int(r.out[0])) != what[i] or logic.fill_recipe(r) != "": continue
				await wait(0.35)
				if not logic.take_result(false): continue
				var c = logic.cursor
				logic.cursor = null
				main.inventory.add(int(c.id), int(c.count))
				made += 1
				break
	await wait(0.3)
	main.ui.close_container()
	await wait(0.2)
	if made > 0: say("made %d of %s" % [made, ", ".join(PackedStringArray(what))])
	return made

func _make_planks() -> void:
	var n := has(LOGS) - 4                         # (a few logs for the corners)
	if n > 0: await _craft(["Oak Planks", "Birch Planks", "Pine Planks"], [mini(n, 12), mini(n, 12), mini(n, 12)])

func _need_planks(n: int) -> bool:
	for i in 3:
		if has(PLANKS) >= n: return true
		if has(LOGS) * 4 < n - has(PLANKS): await _wood()
		if has(LOGS) > 0: await _craft(["Oak Planks", "Birch Planks", "Pine Planks"], [4, 4, 4])
	return has(PLANKS) >= n

## the bench stands beside the hut, one for everybody
func _bench_at() -> Vector3i:
	var x: int = site.x - 3
	var z: int = site.z + 1
	for y in range(site.y + 3, site.y - 5, -1): if block(Vector3i(x, y, z)) == WORKBENCH: return Vector3i(x, y, z)
	return Vector3i(x, ground(x, z) + 1, z)

const WORKBENCH := 18

func _at_the_bench() -> bool:
	if site == null: return false
	var spot := Vector3(_bench_at()) + Vector3(-1.0, 0, 0.5)
	await go(spot, 1.2, 25.0)
	var q := _nearest_in(WORKBENCH, 6)
	if q.y < 0:
		if main.inventory.count(WORKBENCH) == 0:
			if not await _need_planks(4): return false
			await _craft(["Workbench"], [])
			await go(spot, 1.2, 25.0)
			q = _nearest_in(WORKBENCH, 6)          # (somebody else may have put theirs there)
		if q.y < 0: q = await _set_down(WORKBENCH)
	if q.y < 0:
		say("the bench wouldn't stand round %s" % p.position.round())
		return false
	for i in 3:
		if p.eye_position().distance_to(Vector3(q) + Vector3(0.5, 0.5, 0.5)) > 3.5: await go(Vector3(q) + Vector3(0.5, 0, 0.5), 1.6, 6.0)
		_weapon()
		aim(Vector3(q) + Vector3(0.5, 0.6, 0.5))
		await wait(0.2)
		if main.interaction.target.get("pos") == q: break
		p.yaw += PI                                 # (something's in between: from another side)
		press("move_forward", true)
		await wait(0.5)
		press("move_forward", false)
	await _use_once()
	return true

## on the first free spot of floor round you; where it stands then (y < 0: nowhere)
func _set_down(id: int) -> Vector3i:
	if not hold_id(id): return Vector3i(0, -1, 0)
	var had: int = main.inventory.count(id)
	for down: float in [-0.75, -0.95, -0.6]:
		for turn in 8:
			p.yaw += TAU / 8.0
			p.pitch = down
			await wait(0.15)
			await _use_once()
			if main.inventory.count(id) < had: return _nearest_in(id, 6)
	return Vector3i(0, -1, 0)

## an axe, a pickaxe and a sword, of stone if there's cobble
func _tools() -> void:
	var stone: bool = main.inventory.count(Blocks.COBBLE) >= 3
	var of := "Stone " if stone else "Wooden "
	var want := ["Pickaxe", "Axe", "Sword"].filter(func(k: String) -> bool: return main.inventory.count(PlaytestCapture._named(of + k)) == 0).map(func(k: String) -> String: return of + k)
	if want.is_empty(): return
	if not await _need_planks(4 if stone else 16): return
	await _craft(["Stick"], [2])
	await _craft(want, [], true)

func _bed_for_me() -> void:
	if _laid_bed or main.inventory.count(PlaytestCapture._named("Bedroll")) > 0 or has([44, 45, 46, 47]) < 3: return
	if await _need_planks(3) and await _craft(["Bedroll"], [], true) > 0: write("Made myself a bedroll")
