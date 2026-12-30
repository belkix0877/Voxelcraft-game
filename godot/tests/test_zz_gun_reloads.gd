extends RefCounted
## Reloads in steps, in a running world: a step that's done stays done, through a shot, another thing in hand and saving; no round is
## lost or doubled; from empty it takes as long as it always did; and a stuck case (Weapons.dice says when).

var tree: SceneTree
var main
var w: Weapons
var inv: Inventory
var heard: Array = []

func setup(t: SceneTree) -> void: tree = t

func _frames(n: int) -> void:
	for i in n: await tree.physics_frame

func _id(k: String) -> int: return int(Data.item_ids.get(k, 0))

func _on_sfx(d: Dictionary) -> void: heard.append(String(d.get("name", "")))

func _saved(s: Dictionary) -> Dictionary: return Inventory._clean(JSON.parse_string(JSON.stringify(s)))

## what a save may say about a half-done reload and a stuck case
func test_notes_in_saves() -> String:
	var gun := _id("SIDEARM")
	for old in [{"id": gun, "count": 1}, {"id": gun, "count": 1, "mag": 5, "att": ["grip"]}]:
		if _saved(old) != Inventory._clean(old) or _saved(old).has("step") or _saved(old).has("jam"): return "an old gun: %s" % _saved(old)
	for step in [1, 2]:
		var s := _saved({"id": gun, "count": 1, "mag": 12, "step": step, "jam": true})
		if s.get("step") != step or typeof(s.step) != TYPE_INT or s.get("jam") != true: return "lost: %s" % s
	for bad in [0, 3, -1, 99, "1", null, {}, [1], true]:
		if _saved({"id": gun, "count": 1, "mag": 12, "step": bad}).has("step"): return "step %s got in" % [bad]
	for bad in [false, 1, "yes", null]:
		if _saved({"id": gun, "count": 1, "mag": 12, "jam": bad}).has("jam"): return "jam %s got in" % [bad]
	if _saved({"id": gun, "count": 1, "mag": 0, "step": 2}).has("step"): return "loaded, with nothing in it"
	if _saved({"id": _id("SCATTERGUN"), "count": 1, "mag": 3, "step": 1}).has("step"): return "a scattergun has no such steps"
	var stick := _saved({"id": _id("STICK"), "count": 3, "step": 1, "jam": true})
	if stick.has("step") or stick.has("jam"): return "a stick: %s" % stick
	for key in Data.tables.guns:
		var g: Dictionary = Data.tables.guns[key]
		if float(g.jam) != 0.01 or float(g.clear) > (0.6 if key == "REPEATER" else 1.0): return "%s jams %s, cleared in %s" % [key, g.jam, g.clear]
		if g.has("steps"):
			var at: Array = g.steps.values()
			var sorted := at.duplicate()
			sorted.sort()
			if at != sorted or at[-1] >= 1.0 or not g.steps.has_all(["out", "in", "shut"]): return "%s's steps %s" % [key, g.steps]
	return ""

func test_in_a_world() -> String:
	Events.on("sfx", _on_sfx)
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Reload test", "2024", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000: await _frames(1)
	var bad := "never reached PLAYING"
	if Game.state == Game.State.PLAYING:
		w = main.weapons
		inv = main.inventory
		main.mobs.spawning = false
		main.mobs.clear()
		for f in [_from_empty, _clicked, _broken_off, _topping_up, _shells, _rifle, _revolver, _stuck]:
			if bad != "" and bad != "never reached PLAYING": break
			bad = await f.call()
	Weapons.dice = 1.0
	Input.action_release("attack")
	Events.off("sfx", _on_sfx)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return bad

## this gun in hand, so many rounds in it and in the pack, and ready to shoot
func _hold(key: String, mag: int, pack: int) -> Dictionary:
	inv.clear()
	var s := Items.mk_stack(_id(key))
	s.mag = mag
	inv.slots[0] = s
	if pack > 0: inv.add(Guns.ammo_id(s), pack)
	main.interaction.select(0)
	inv.changed()
	await _frames(1)
	w.cd = 0.0
	w._trigger = false
	heard.clear()
	return s

func _pull() -> void:
	w._trigger = true
	Input.action_press("attack")
	await _frames(1)
	Input.action_release("attack")

func _rounds(s: Dictionary) -> int: return inv.count(Guns.ammo_id(s)) + int(s.mag)

func _until_done() -> int:
	var n := 0
	while w.reload > 0.0 and n < 1200:
		await _frames(1)
		n += 1
	return n

## until the running reload has written this step on the gun
func _until_step(s: Dictionary, step: int) -> void:
	for i in 400:
		if Guns.step_of(s) == step: return
		await _frames(1)

func _steps_heard() -> Array: return heard.filter(func(n): return String(n).begins_with("rev_") or n in ["magout", "magin", "slide", "bolt_open", "bolt_close", "pump", "shell"])

## a whole reload takes what it took before there were steps
func _from_empty() -> String:
	for e in [["SIDEARM", 1.35], ["REPEATER", 2.1]]:
		var s: Dictionary = await _hold(e[0], 0, 40)
		w.start_reload()
		var n := await _until_done()
		if absf(n - e[1] * 60.0) > 2.0: return "%s: %d ticks from empty, it was %.0f" % [e[0], n, e[1] * 60.0]
		if int(s.mag) != Guns.mag_cap(s) or _rounds(s) != 40 or s.has("step"): return "%s after a reload: %s, %d rounds" % [e[0], s, _rounds(s)]
		if _steps_heard() != ["magout", "magin", "slide"]: return "%s sounded like %s" % [e[0], _steps_heard()]
	return ""

## left off at each step, saved and opened, and gone on with
func _broken_off() -> String:
	for key in ["SIDEARM", "REPEATER"]:
		for step in [1, 2]:
			var s: Dictionary = await _hold(key, 0, 40)
			var whole := float(Guns.spec(int(s.id)).reload) * 60.0
			w.start_reload()
			await _until_step(s, step)
			main.interaction.select(1)
			await _frames(5)
			if w.reload > 0.0 or Guns.step_of(s) != step: return "%s put away at step %d: %s" % [key, step, s]
			if _rounds(s) != 40: return "%s put away at step %d: %d rounds" % [key, step, _rounds(s)]
			var again := Inventory.new()
			again.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
			inv.slots[0] = again.slots[0]
			s = inv.slots[0]
			main.interaction.select(0)
			await _frames(30)
			if Guns.step_of(s) != step or w.reload > 0.0: return "%s back in hand: %s" % [key, s]
			# the magazine stays out of it, and is in it once it's in
			if (main.view._gun_parts.mag as Node3D).visible != (step == 2): return "%s at step %d: its magazine" % [key, step]
			heard.clear()
			await _pull()      # it isn't ready to shoot: the trigger goes on with the reload
			if heard.has("gun_" + String(Guns.spec(int(s.id)).kind)) or w.reload <= 0.0: return "%s shot at step %d: %s" % [key, step, heard]
			var n := await _until_done()
			var left := whole * (1.0 - float(Guns.spec(int(s.id)).steps["out" if step == 1 else "in"]))
			if absf(n - left) > 3.0: return "%s from step %d: %d ticks, wanted %.0f" % [key, step, n, left]
			if _steps_heard() != (["magin", "slide"] if step == 1 else ["slide"]): return "%s from step %d sounded like %s" % [key, step, _steps_heard()]
			if int(s.mag) != Guns.mag_cap(s) or _rounds(s) != 40 or s.has("step"): return "%s in the end: %s, %d rounds" % [key, s, _rounds(s)]
	return ""

## clicking away all the while saves no time (Mike): from empty, and topping up once the new rounds are in
func _clicked() -> String:
	for key in Data.tables.guns:
		var spec: Dictionary = Data.tables.guns[key]
		if not spec.has("steps"): continue
		for mag in [0, 5]:
			var s: Dictionary = await _hold(key, mag, 60)
			w.start_reload()
			if mag > 0:
				while not w._quick and w.reload > 0.0: await _frames(1)      # before that a click may shoot the one in the chamber
			var want := w.reload * 60.0
			var n := 0
			while not heard.has("gun_" + String(spec.kind)) and n < 400:
				w._trigger = true
				Input.action_press("attack")
				await _frames(1)
				n += 1
			Input.action_release("attack")
			if absf(n - want) > 2.0: return "%s from %d, clicked all the while, shoots after %d ticks, not %.0f" % [key, mag, n, want]
	# shell by shell a shot may break it off: that's what it's for
	var sg: Dictionary = await _hold("SCATTERGUN", 2, 10)
	w.start_reload()
	await _pull()
	if int(sg.mag) != 1 or w.reload > 0.0: return "a shot doesn't break the scattergun's reload off: %s" % sg
	return ""

## a round in the chamber: quicker, needn't be shut, and can be shot with the magazine out
func _topping_up() -> String:
	for key in ["SIDEARM", "REPEATER"]:
		var s: Dictionary = await _hold(key, 5, 40)
		w.start_reload()
		var last := 0.0
		var n := 0
		while w.reload > 0.0 and n < 400:
			if w.progress() < last or w.progress() - last > 0.05: return "%s: the bar jumps from %.2f to %.2f" % [key, last, w.progress()]
			last = w.progress()
			await _frames(1)
			n += 1
		if absf(n - float(Guns.spec(int(s.id)).topUp) * 60.0) > 2.0: return "%s topped up in %d ticks" % [key, n]
		if int(s.mag) != Guns.mag_cap(s) or _rounds(s) != 45 or s.has("step") or _steps_heard() != ["magout", "magin"]: return "%s topped up: %s, %s" % [key, s, _steps_heard()]
		s = await _hold(key, 5, 40)
		w.start_reload()
		await _until_step(s, 1)
		if int(s.mag) != 1 or _rounds(s) != 45: return "%s with the magazine out: %s, %d rounds" % [key, s, _rounds(s)]
		await _pull()
		if int(s.mag) != 0 or w.reload > 0.0 or Guns.step_of(s) != 1: return "%s, the one in the chamber: %s" % [key, s]
		w.cd = 0.0
		await _pull()
		if w.reload <= 0.0: return "%s: a pull on the empty one doesn't go on" % key
		await _until_done()
		if int(s.mag) != Guns.mag_cap(s) or _rounds(s) != 44: return "%s after that shot: %s, %d rounds" % [key, s, _rounds(s)]
		if _steps_heard().count("magout") != 1 or _steps_heard()[-1] != "slide": return "%s sounded like %s" % [key, _steps_heard()]
		# a pack with no room: nothing falls out of the world
		s = await _hold(key, 9, 64)
		for i in inv.slots.size():
			if inv.slots[i] == null: inv.slots[i] = Items.mk_stack(_id("STICK"), 64)
		w.start_reload()
		await _until_step(s, 1)
		if _rounds(s) != 73: return "%s, a full pack: %d rounds" % [key, _rounds(s)]
		# the rounds go while it's out: it waits
		inv.take(Guns.ammo_id(s), 999)
		s.mag = 0
		await _until_done()
		if int(s.mag) != 0 or Guns.step_of(s) != 1: return "%s loaded from nothing: %s" % [key, s]
	return ""

func _shells() -> String:
	var s: Dictionary = await _hold("SCATTERGUN", 0, 10)
	w.start_reload()
	var n := await _until_done()
	if absf(n - 180.0) > 6.0 or int(s.mag) != 6 or _rounds(s) != 10: return "a scattergun from empty: %d ticks, %s" % [n, s]
	await _frames(int(Weapons.RACK_TIME * 60.0) + 3)
	if _steps_heard()[-1] != "pump": return "from empty the pump isn't worked: %s" % [_steps_heard()]
	s = await _hold("SCATTERGUN", 4, 10)
	w.start_reload()
	await _until_done()
	if _steps_heard()[-1] != "shell" or int(s.mag) != 6: return "topping up: %s" % [_steps_heard()]
	return ""

## five in it: the bolt between shots, only the missing ones in a reload, and what's in stays in
func _rifle() -> String:
	var spec: Dictionary = Data.tables.guns.LONG_RIFLE
	var open := float(spec.work.open) * 60.0
	var one := float(spec.work.load) * 60.0
	var shut := float(spec.work.shut) * 60.0
	for have in [0, 2, 4]:
		var s: Dictionary = await _hold("LONG_RIFLE", have, 20)
		w.start_reload()
		await _frames(1)
		var n := 1
		var last := 0.0
		while w.work != "" and n < 900:
			if w.progress() >= 0.0 and w.progress() < last - 0.001: return "the bar goes back from %.2f to %.2f" % [last, w.progress()]
			last = w.progress()
			await _frames(1)
			n += 1
		var want: float = open + one * (5 - have) + shut
		if absf(n - want) > 5.0: return "the rifle with %d in it: %d ticks to fill, not %.0f" % [have, n, want]
		var heard_want := ["bolt_open"]
		for i in 5 - have: heard_want.append("magin")
		heard_want.append("bolt_close")
		if _steps_heard() != heard_want: return "the rifle with %d in it sounded like %s" % [have, _steps_heard()]
		if int(s.mag) != 5 or _rounds(s) != 20 + have or s.has("step"): return "the rifle filled from %d: %s, %d rounds" % [have, s, _rounds(s)]
		w.start_reload()
		await _frames(3)
		if w.work != "": return "a full rifle is loaded again"
	# shot after shot, clicking away: the bolt by itself, no round from the pack, one shot each time it's home
	var s: Dictionary = await _hold("LONG_RIFLE", 5, 20)
	var at: Array = []
	for i in 500:
		w._trigger = true
		var was: int = heard.count("gun_longrifle")
		await _frames(1)
		if heard.count("gun_longrifle") > was: at.append(i)
		if at.size() == 5: break
	var every := float(spec.rate) * 60.0 + open + shut
	for i in range(1, at.size()):
		if absf(at[i] - at[i - 1] - every) > 3.0: return "shots at %s, not every %.0f ticks" % [at, every]
	if at.size() != 5 or int(s.mag) != 0 or inv.count(_id("ROUNDS")) != 20: return "five shots: %s, %s" % [at, s]
	if _steps_heard() != ["bolt_open", "bolt_close", "bolt_open", "bolt_close", "bolt_open", "bolt_close", "bolt_open", "bolt_close"]: return "five shots sounded like %s" % [_steps_heard()]
	# empty, it goes on into loading; a pull is enough: the round in your fingers goes in, then it's shut
	for i in 400:
		if int(s.mag) == 2: break
		await _frames(1)
	await _frames(20)
	await _pull()
	for i in 200:
		if w.work == "": break
		await _frames(1)
	if int(s.mag) != 3 or _rounds(s) != 20 or s.has("step") or w.reload > 0.0: return "a pull while loading: %s, %d rounds, still %.2f" % [s, _rounds(s), w.reload]
	await _pull()
	if int(s.mag) != 2 or Guns.step_of(s) != 3: return "then it doesn't shoot: %s" % s
	# put away at any moment, saved and opened: nothing lost or doubled, and it ends shut and loaded
	for wait in [5, 20, 40, 52, 58, 75, 90, 110]:
		s = await _hold("LONG_RIFLE", 1, 20)
		w._trigger = true
		await _frames(1)
		w._trigger = false
		await _frames(wait + 24)
		main.interaction.select(1)
		await _frames(5)
		if w.work != "" or _rounds(s) != 20: return "put away after %d: %s, %d rounds" % [wait, s, _rounds(s)]
		var again := Inventory.new()
		again.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
		if again.slots[0] != inv.slots[0]: return "saved as %s, not %s" % [again.slots[0], inv.slots[0]]
		main.interaction.select(0)
		await _frames(2)
		if Guns.step_of(s) == 1 and (main.view._gun_parts.bolt as Node3D).transform.origin.z < 0.07: return "its bolt has shut itself"
		await _frames(30)
		for i in 500:
			if w.work == "": break
			await _frames(1)
		if int(s.mag) < 1 or _rounds(s) != 20 or s.has("step"): return "put away after %d, in the end: %s, %d rounds" % [wait, s, _rounds(s)]
	# the last case comes out, and with nothing to load the bolt stays open; a pull clicks
	s = await _hold("LONG_RIFLE", 1, 0)
	await _pull()
	await _frames(120)
	if w.work != "" or int(s.mag) != 0 or Guns.step_of(s) != 1: return "the last one shot: %s" % s
	heard.clear()
	await _pull()
	await _frames(5)
	if not heard.has("dryfire") or w.work != "": return "with nothing in it: %s" % [heard]
	inv.add(_id("ROUNDS"), 2)
	await _frames(400)
	if int(s.mag) != 2 or s.has("step"): return "two rounds found: %s" % s
	# a rifle saved when it held one
	var old := _saved({"id": _id("LONG_RIFLE"), "count": 1, "mag": 1, "step": 2})
	if old.get("step") != 1 or int(old.mag) != 1: return "an old rifle: %s" % old
	for bad in [0, 4, -1, "3", null]:
		if _saved({"id": _id("LONG_RIFLE"), "count": 1, "mag": 1, "step": bad}).has("step"): return "the rifle's step %s got in" % [bad]
	return ""

## six in the cylinder: R opens it once and puts in what's missing; it never loads by itself, and a shot needs nothing between
func _revolver() -> String:
	var spec: Dictionary = Data.tables.guns.REVOLVER
	for have in [0, 2, 5]:
		var s: Dictionary = await _hold("REVOLVER", have, 20)
		w.start_reload()
		await _frames(1)
		var n := 1
		while w.work != "" and n < 900:
			await _frames(1)
			n += 1
		var want: float = (float(spec.work.open) + float(spec.work.load) * (6 - have) + float(spec.work.shut)) * 60.0
		if absf(n - want) > 5.0: return "the revolver with %d in it: %d ticks, not %.0f" % [have, n, want]
		var heard_want := ["rev_open", "rev_eject"]
		for i in 6 - have: heard_want.append("rev_round")
		heard_want.append_array(["rev_shut", "rev_cock"])
		if _steps_heard() != heard_want: return "the revolver with %d in it sounded like %s" % [have, _steps_heard()]
		if int(s.mag) != 6 or _rounds(s) != 20 + have or s.has("step"): return "the revolver filled from %d: %s, %d rounds" % [have, s, _rounds(s)]
	# six shots, no faster than it says, and then it only clicks until the reload that click starts
	var s: Dictionary = await _hold("REVOLVER", 6, 20)
	var at: Array = []
	for i in 300:
		w._trigger = true
		var was: int = heard.count("gun_revolver")
		await _frames(1)
		if heard.count("gun_revolver") > was: at.append(i)
		if at.size() == 6: break
	w._trigger = false
	for i in range(1, at.size()):
		if absf(at[i] - at[i - 1] - float(spec.rate) * 60.0) > 2.0: return "the revolver's shots at %s" % [at]
	if at.size() != 6 or int(s.mag) != 0: return "six shots: %s, %s" % [at, s]
	await _frames(90)
	if w.work != "" or int(s.mag) != 0: return "an empty revolver opens by itself"
	await _pull()
	await _frames(5)
	if not heard.has("dryfire") or w.work != "open": return "a click on an empty one: %s, %s" % [heard, w.work]
	# a pull is enough: it shuts on what's in it, and shoots
	for i in 400:
		if int(s.mag) == 2: break
		await _frames(1)
	await _frames(8)
	await _pull()
	for i in 200:
		if w.work == "": break
		await _frames(1)
	if int(s.mag) != 3 or _rounds(s) != 20 or s.has("step"): return "a pull while loading the revolver: %s, %d rounds" % [s, _rounds(s)]
	await _pull()
	if int(s.mag) != 2 or s.has("step"): return "then the revolver doesn't shoot: %s" % s
	# put away open, saved, and taken up again: nothing lost, and it shuts by itself
	for wait in [10, 45, 60, 80]:
		s = await _hold("REVOLVER", 2, 20)
		w.start_reload()
		await _frames(wait)
		main.interaction.select(1)
		await _frames(5)
		var again := Inventory.new()
		again.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
		if again.slots[0] != inv.slots[0] or _rounds(s) != 22: return "the revolver put away after %d: %s, saved %s" % [wait, inv.slots[0], again.slots[0]]
		main.interaction.select(0)
		await _frames(100)
		if w.work != "" or s.has("step") or int(s.mag) < 2 or _rounds(s) != 22: return "the revolver put away after %d, in the end: %s, %s" % [wait, s, w.work]
	if _saved({"id": _id("REVOLVER"), "count": 1, "mag": 3, "step": 3}).has("step"): return "the revolver's step 3 got in"
	if Guns.takes(_id("REVOLVER"), _id("SCOPE")): return "a scope fits the revolver"
	return ""

func _stuck() -> String:
	for key in Data.tables.guns:
		var spec: Dictionary = Data.tables.guns[key]
		if spec.has("lock"): continue      # (the flintlock's jam is a flash in the pan: test_zz_flintlock)
		var one := int(spec.mag) == 1
		# just over the number it doesn't, just under it does
		var s: Dictionary = await _hold(key, 1 if one else 3, 10)
		Weapons.dice = float(spec.jam)
		w.fire(s, spec)
		if Guns.jammed(s): return "%s jams more often than it says" % key
		s = await _hold(key, 1 if one else 3, 10)
		Weapons.dice = float(spec.jam) * 0.99
		w.fire(s, spec)
		if not Guns.jammed(s) or not heard.has("gun_" + String(spec.kind)) or int(s.mag) != (0 if one else 2): return "%s: the shot that sticks: %s" % [key, s]
		if not Guns.jammed(_saved(s)): return "%s: saving mends it" % key
		main.interaction.select(1)
		await _frames(3)
		main.interaction.select(0)
		await _frames(60)
		if not Guns.jammed(s) or w.reload > 0.0: return "%s: another thing in hand mends it" % key
		# a trigger that's held clicks once; the next pull gets it out, and shoots nothing
		heard.clear()
		Input.action_press("attack")
		await _frames(40)
		if heard.count("dryfire") != 1 or w.reload > 0.0: return "%s, the trigger held: %s" % [key, heard]
		Input.action_release("attack")
		await _frames(2)
		await _pull()
		if not w.clearing: return "%s: a second pull doesn't clear it" % key
		var n := 1
		while w.clearing and n < 200:
			await _frames(1)
			n += 1
		if absf(n - float(spec.clear) * 60.0) > 3.0: return "%s cleared in %d ticks" % [key, n]
		if Guns.jammed(s) or _rounds(s) != (10 if one else 12): return "%s cleared: %s, %d rounds" % [key, s, _rounds(s)]
		if spec.get("bolt", false):
			await _frames(60)
			if int(s.mag) != 2 or s.has("step") or w.work != "": return "the rifle isn't shut after it: %s" % s
		# R at once
		s.jam = true
		w.start_reload()
		if not w.clearing: return "%s: R doesn't clear it" % key
		w._break_off()
		# on the last round too, also after saving: getting it out goes straight on into the reload
		if not one:
			s = await _hold(key, 1, 10)
			w.fire(s, spec)
			if not Guns.jammed(s): return "%s never jams on its last round" % key
			inv.slots[0] = _saved(s)
			s = inv.slots[0]
			await _frames(30)
			w.start_reload()
			while w.clearing: await _frames(1)
			if spec.has("work"): await _frames(2)
			if Guns.jammed(s) or w.reload <= 0.0: return "%s cleared on its last round: %s, and no reload" % [key, s]
			await _until_done()
			if int(s.mag) != mini(10, Guns.mag_cap(s)) or _rounds(s) != 10: return "%s loaded after it: %s" % [key, s]
			# nothing to load: it's cleared and stays empty, without a word
			s = await _hold(key, 1, 0)
			w.fire(s, spec)
			w._break_off()
			w.start_reload()
			await _until_done()
			if Guns.jammed(s) or w.reload > 0.0: return "%s, nothing to load: %s" % [key, s]
	return ""
