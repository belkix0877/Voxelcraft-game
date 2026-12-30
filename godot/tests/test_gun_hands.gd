extends RefCounted
## The hands on the guns in first person (player/gun_hands.gd), stepped through every movement of every gun: they never jump, wherever a
## movement is broken off and however many pictures a second there are; what a hand moves stays in it; and what is heard is seen then.

const GUNS := {"SIDEARM": ["reload", "topup", "clear"], "REPEATER": ["reload", "topup", "clear"], "SCATTERGUN": ["pump", "load", "rack", "clear"],
	"LONG_RIFLE": ["open", "load", "shut", "clear"], "REVOLVER": ["open", "load", "shut", "clear"],
	"FLINTLOCK": ["half", "powder", "ram", "prime", "cock", "clear"]}
const HIP := Vector3(0.24, -0.22, -0.42)

var tree: SceneTree
var _nodes := []

func setup(t: SceneTree) -> void:
	tree = t

func _spec(gun: String) -> Dictionary:
	return Data.tables.guns[gun]

## how long that movement takes, in seconds
func _long(gun: String, act: String) -> float:
	var g := _spec(gun)
	if act == "clear": return float(g.clear)
	if act == "pump": return Weapons.PUMP_TIME
	if act == "rack": return Weapons.RACK_TIME
	if g.has("work"): return float(g.work[act])
	return float(g.topUp if act == "topup" else g.reload)

func _up(gun: String, act := "") -> GunHands:
	var holder := Node3D.new()
	_nodes.append(holder)
	var h := GunHands.new(null)
	h.set_meta("gun", gun)
	holder.add_child(h)
	var id := int(Data.item_ids[gun])
	var parts := {}
	for tag: String in GunModel.PARTS:
		var mesh = GunModel.meshes(id)[tag]
		if mesh == null: continue
		var m := MeshInstance3D.new()
		m.mesh = mesh
		holder.add_child(m)
		parts[tag] = m
	h.rounds = 0 if act == "reload" else 2
	h.back = act == "reload"
	h.jam = act == "clear"
	h.out = act in ["load", "shut"]
	if gun == "FLINTLOCK" and act not in ["", "clear"]:
		h.rounds = 0
		h.steps = (GUNS.FLINTLOCK as Array).find(act)
	h.take_up(id, parts)
	for i in 120: _step(h, "", 0.0, 1.0 / 60.0)      # up, and still
	return h

func _step(h: GunHands, act: String, p: float, dt: float) -> void:
	h.act = act
	if act != "": h.long = _long(h.get_meta("gun"), act)
	h.p = p
	h.step(dt)
	h.place(Transform3D(h.drawn_turn, HIP + h.drawn_at) * h.moved)

## everything that must not jump, in the rig
func _seen(h: GunHands) -> Dictionary:
	var g: Transform3D = h._gun
	var out := {"left": g * h._l.shown.origin, "right": g * h._r.shown.origin, "gun": g.origin, "muzzle": g * (h._g.muzzle as Vector3)}
	for what: String in ["slide", "handle", "pump", "bolt", "crane", "rod", "lid", "hammer"]:
		if h.parts.has(what): out[what] = g * ((h.parts[what] as Node3D).transform * Vector3(0.03, 0.05, -0.05))
	return out

func _done() -> void:
	for n: Node in _nodes: n.free()
	_nodes.clear()

func test_never_jumps() -> String:
	var err := await _never_jumps()
	_done()
	return err

func _never_jumps() -> String:
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for gun: String in GUNS:
		for act: String in GUNS[gun]:
			var long := _long(gun, act)
			for rate: float in [30.0, 60.0, 144.0]:
				# all of it, and broken off at any moment for the trigger, for another try, or for another movement
				for stop: float in [1.0, dice.randf_range(0.05, 0.35), dice.randf_range(0.35, 0.65), dice.randf_range(0.65, 0.95)]:
					var h := _up(gun, act)
					var was := _seen(h)
					var dt := 1.0 / rate
					var t := 0.0
					var then: String = ["", act, (GUNS[gun] as Array)[dice.randi() % (GUNS[gun] as Array).size()]][dice.randi() % 3]
					while t < long * stop + 0.8:
						t += dt
						var p := t / long
						if p < stop: _step(h, act, p, dt)
						elif stop < 1.0 and then != "" and t - long * stop < _long(gun, then): _step(h, then, (t - long * stop) / _long(gun, then), dt)
						else: _step(h, "", 0.0, dt)
						var now := _seen(h)
						for what: String in now:
							# (a hand at its fastest does some 8 metres a second; the slide springs home)
							var most := (9.0 if what in ["left", "right"] else 6.5) * dt + 0.004
							var far := (now[what] as Vector3).distance_to(was[what])
							if far > most: return "%s, %s at %.2f, broken off at %.2f for %s, %d a second: the %s jumps %.0f mm" % [gun, act, p, stop, then, rate, what, far * 1000.0]
						was = now
		_done()
		await tree.process_frame
	return ""

func test_the_same_at_any_rate() -> String:
	for gun: String in GUNS:
		for act: String in GUNS[gun]:
			var ends := []
			for rate: float in [30.0, 144.0]:
				var h := _up(gun, act)
				var long := _long(gun, act)
				for i in ceili(0.6 * long * rate) + 1: _step(h, act, minf(0.6, i / (long * rate)), 1.0 / rate)
				ends.append(_seen(h))
			for what: String in ends[0]:
				if (ends[0][what] as Vector3).distance_to(ends[1][what]) > 0.02:
					_done()
					return "%s, %s: the %s is %.0f mm elsewhere at 144 a second" % [gun, act, what, (ends[0][what] as Vector3).distance_to(ends[1][what]) * 1000.0]
	_done()
	return ""

## what a hand moves, from when to when, stays where it is in the hand
func test_held_fast() -> String:
	var err := _held_fast()
	_done()
	return err

func _held_fast() -> String:
	for e: Array in [["SIDEARM", "reload", "slide", 0.812, 0.878], ["SIDEARM", "reload", "mag", 0.45, 0.70], ["SIDEARM", "topup", "mag", 0.13, 0.40], ["SIDEARM", "clear", "slide", 0.32, 0.59],
			["REPEATER", "reload", "mag", 0.13, 0.25], ["REPEATER", "reload", "mag", 0.45, 0.70], ["REPEATER", "reload", "handle", 0.815, 0.878], ["REPEATER", "topup", "mag", 0.13, 0.40], ["REPEATER", "clear", "handle", 0.35, 0.55],
			["SCATTERGUN", "pump", "pump", 0.05, 0.95], ["SCATTERGUN", "clear", "pump", 0.05, 0.95], ["SCATTERGUN", "rack", "pump", 0.42, 0.98], ["REVOLVER", "clear", "cyl", 0.35, 0.515], ["FLINTLOCK", "ram", "rod", 0.31, 0.89]]:
		var h := _up(e[0], e[1])
		var first := Transform3D()
		var moved := 0.0
		var n := 0
		for i in 401:
			var p := i / 400.0
			_step(h, e[1], minf(p, 0.9999), _long(e[0], e[1]) / 400.0)
			if p < e[3] or p > e[4]: continue
			var part: Transform3D = (h.parts[e[2]] as Node3D).transform
			var in_hand := h.hand_l.palm.transform.affine_inverse() * part
			if n == 0: first = in_hand
			n += 1
			moved = maxf(moved, part.origin.length() + (1.0 - part.basis.x.x))
			var middle := Vector3(0.0, 0.03, -0.05)
			if (in_hand * middle).distance_to(first * middle) > 0.002: return "%s, %s: the %s slips %.1f mm in the hand at %.2f" % [e[0], e[1], e[2], (in_hand * middle).distance_to(first * middle) * 1000.0, p]
		if moved < 0.02: return "%s, %s: the %s doesn't move (%.3f)" % [e[0], e[1], e[2], moved]
	# the bolt's knob in the right hand, all the way back and forward again
	for act: String in ["open", "shut", "clear"]:
		var h := _up("LONG_RIFLE", act)
		for i in 201:
			var p := i / 200.0
			_step(h, act, minf(p, 0.9999), _long("LONG_RIFLE", act) / 200.0)
			if p < (0.21 if act == "shut" else 0.17) or p > (0.79 if act == "shut" else 0.99): continue
			var knob := (h.parts.bolt as Node3D).transform * (h._g.bolt_knob as Vector3)
			if h.hand_r.palm.position.distance_to(knob) > 0.006: return "the hand is %.0f mm off the bolt's knob (%s, %.2f)" % [h.hand_r.palm.position.distance_to(knob) * 1000.0, act, p]
	return ""

## the sounds are Weapons' (guns.json "steps", WORK_MOMENT, WORK_SOUNDS): the parts must meet then
func test_seen_when_heard() -> String:
	var err := _seen_when_heard()
	_done()
	return err

func _at(gun: String, act: String, p: float) -> GunHands:
	var h := _up(gun, act)
	var n := 120
	for i in n + 1: _step(h, act, p * i / n, _long(gun, act) * p / n)
	return h

func _seen_when_heard() -> String:
	for gun: String in ["SIDEARM", "REPEATER"]:
		var s: Dictionary = _spec(gun).steps
		for act: String in ["reload", "topup"]:
			var before := _at(gun, act, float(s["in"]) - 0.04)
			if (before.parts.mag as Node3D).transform.origin.length() < 0.002 and (before.parts.mag as Node3D).transform.basis.y.y > 0.9999: return "%s, %s: the magazine is home before it clicks" % [gun, act]
			var after := _at(gun, act, float(s["in"]) + 0.005)
			if not (after.parts.mag as Node3D).visible or (after.parts.mag as Node3D).transform.origin.length() > 0.003: return "%s, %s: it clicks before the magazine is home" % [gun, act]
			var out := _at(gun, act, float(s.out) + 0.06)
			if (out.parts.mag as Node3D).visible and (out.parts.mag as Node3D).transform.origin.length() < 0.02: return "%s, %s: the old magazine is still in it" % [gun, act]
		var part := "slide" if gun == "SIDEARM" else "handle"
		if float(_at(gun, "reload", float(s.shut) - 0.01)._now[part]) < 0.03: return "%s: the %s goes home too early" % [gun, part]
		if float(_at(gun, "reload", float(s.shut) + 0.03)._now[part]) > 0.003: return "%s: the %s isn't home" % [gun, part]
	var when: Dictionary = Weapons.WORK_SOUNDS.revolver
	if float(_at("REVOLVER", "open", float(when.open[0][0]) - 0.02)._now.crane) > 0.05 or float(_at("REVOLVER", "open", float(when.open[0][0]) + 0.20)._now.crane) < 0.98: return "the cylinder doesn't swing out when it's heard"
	if float(_at("REVOLVER", "shut", float(when.shut[0][0]) + 0.05)._now.crane) > 0.02 or float(_at("REVOLVER", "shut", float(when.shut[0][0]) - 0.10)._now.crane) < 0.5: return "the cylinder isn't home when it's heard"
	return ""

## six chambers: the shot ones fall out, the others stay, and the rounds go in where one is missing
func test_the_cylinder() -> String:
	var h := _up("REVOLVER")
	h.rounds = 6
	h.take_up(int(Data.item_ids.REVOLVER), h.parts)
	for i in 60: _step(h, "", 0.0, 1.0 / 60.0)
	if h._chamber != [1, 1, 1, 1, 1, 1]: return "a full one: %s" % [h._chamber]
	for shot in 4:
		h.shots += 1
		h.rounds -= 1
		for i in 25: _step(h, "", 0.0, 1.0 / 60.0)
	if h._chamber.count(2) != 4 or h._chamber.count(1) != 2 or h._chamber[posmod(h._turn, 6)] != 1: return "after four shots: %s, %d on top" % [h._chamber, posmod(h._turn, 6)]
	for i in 60: _step(h, "open", i / 60.0, 0.8 / 60.0)
	if h.dropped != 4 or h._chamber.count(1) != 2 or h._chamber.count(0) != 4: return "opened: %d fell, %s" % [h.dropped, h._chamber]
	h.out = true
	for k in 3:
		for i in 60:
			if i == ceili(60 * float(Weapons.WORK_MOMENT.revolver.load)): h.rounds += 1
			_step(h, "load", i / 60.0, 0.36 / 60.0)
			# it goes into the chamber in front of the hand, and that one is there by then
			if i == 41:
				var hole: Vector3 = h._in[posmod(h._turn + h.rounds, 6)].position
				if Vector2(hole.x - h._round.position.x, hole.y - h._round.position.y).length() > 0.004: return "round %d goes in %.1f mm beside its chamber" % [k, Vector2(hole.x - h._round.position.x, hole.y - h._round.position.y).length() * 1000.0]
	h.out = false
	for i in 60: _step(h, "shut", i / 60.0, 0.5 / 60.0)
	for i in 60: _step(h, "", 0.0, 1.0 / 60.0)
	if h._chamber.count(1) != 5 or h._chamber[posmod(h._turn, 6)] != 1 or absf(wrapf(h._spin.x - h._turn, -3.0, 3.0)) > 0.01: return "shut on five: %s, %d on top, turned %.2f" % [h._chamber, posmod(h._turn, 6), h._spin.x]
	for i in 4:
		if h._chamber[posmod(h._turn + i, 6)] != 1: return "the five aren't in a row: %s from %d" % [h._chamber, posmod(h._turn, 6)]
	_done()
	return ""

## seen from outside: the body's hands are where the first person's are on the gun, through every movement, and nothing jumps
func test_in_a_bodys_hands() -> String:
	var err := _in_a_bodys_hands()
	_done()
	return err

func _in_a_bodys_hands() -> String:
	for gun: String in GUNS:
		for act: String in GUNS[gun]:
			var h := _up(gun, act)
			var body := MobModel.new("player", 0.3)
			tree.root.add_child(body)
			_nodes.append(body)
			var held := Node3D.new()
			body.skel.add_child(held)
			var me := PlayerView.Proxy.new()
			var m := GunBody.Moment.new()
			var was := {}
			var n := ceili(_long(gun, act) * 60.0)
			for i in n + 30:
				_step(h, act if i >= 20 and i < n + 20 else "", clampf((i - 20.0) / n, 0.0, 0.9999), 1.0 / 60.0)
				h.tell(m)
				m.moved = h.moved
				GunBody.reach(body, m, 1.0 / 60.0)
				body.animate(me, 1.0 / 60.0)
				GunBody.hold(body, held, m)
				if i < 5: continue
				var t := held.transform
				if m.r_on > 0.99 and body.fist("armR").distance_to(t * m.r) > 0.05: return "%s, %s: the right hand is %.0f mm off the gun at %d" % [gun, act, body.fist("armR").distance_to(t * m.r) * 1000.0, i]
				# (the left may take a long barrel nearer than the first person does, but it's on it)
				var l := t.affine_inverse() * body.fist("armL")
				if m.l_on > 0.99 and Vector2(l.x, l.y).distance_to(Vector2(m.l.x, m.l.y)) > 0.13: return "%s, %s: the left hand is beside the gun at %d: %s, not %s" % [gun, act, i, l, m.l]
				var now := {"gun": t.origin, "muzzle": t * (h._g.muzzle as Vector3), "left": body.fist("armL"), "right": body.fist("armR")}
				for k: String in now:
					if was.has(k) and (now[k] as Vector3).distance_to(was[k]) > (0.16 if k == "muzzle" else 0.11): return "%s, %s: the %s jumps %.2f at %d" % [gun, act, k, (now[k] as Vector3).distance_to(was[k]), i]
				was = now
	return ""

## on a ladder the gun is in the right fist, wherever that is, and held out when it shoots there
func test_on_a_ladder() -> String:
	var body := MobModel.new("player", 0.3)
	tree.root.add_child(body)
	var held := Node3D.new()
	body.skel.add_child(held)
	var me := PlayerView.Proxy.new()
	me.climb = 1.0
	var m := GunBody.Moment.new()
	m.kind = "sidearm"
	var err := ""
	for up: float in [0.0, 1.0]:
		m.up = up
		m.aimed = up
		for i in 20:
			me.climb_y += 0.05
			GunBody.reach(body, m)
			body.animate(me, 0.05)
			GunBody.hold(body, held, m)
		if held.position.distance_to(body.fist("armR")) > 0.03: err = "the gun is %.2f from the fist" % held.position.distance_to(body.fist("armR"))
		if up == 1.0 and (held.basis * Vector3.FORWARD).z < 0.95: err = "it isn't held out: %s" % (held.basis * Vector3.FORWARD)
	body.free()
	return err
