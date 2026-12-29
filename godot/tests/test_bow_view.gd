extends RefCounted
## The bow in the hands (player/bow_view.gd, entities/bow_model.gd, entities/bow_body.gd): the string never gets longer, the
## hands are where the bow and the arrow are on every frame, nothing jumps whenever you stop, an arrow is on the string before
## it can be shot, and it looks the same at 30 pictures a second and at 144.

var tree: SceneTree
func setup(t: SceneTree) -> void: tree = t

## what a player might do, in seconds: when the button goes down, how long it's held, and how it ends
func _play(v: BowView, seconds: float, hz: float, seed: int, look: Callable) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var dt := 1.0 / hz
	var t := 0.0
	var next := 0.4
	var ends := -1.0
	var shoot := false
	while t < seconds:
		if ends < 0.0 and t >= next:
			ends = t + [0.05, 0.14, 0.3, 0.7, 1.0, 2.5][rng.randi() % 6]
			shoot = rng.randf() < 0.6
			v.draw = 0.0
		if ends >= 0.0:
			v.drawing = true
			v.draw = minf(1.0, v.draw + dt / Weapons.BOW_DRAW_TIME)
			if t >= ends:
				v.drawing = false
				if shoot and v.draw >= BowView.READY_BY: v.loosed += 1
				v.draw = 0.0
				ends = -1.0
				next = t + [0.25, 0.3, 0.45, 0.8, 1.6][rng.randi() % 5]
				v.running = rng.randf() < 0.3
				v.arrows = rng.randf() < 0.85
		if v.drawing: v.arrows = true
		v.step(dt)
		t += dt
		var err: String = look.call(dt)
		if err != "": return "%s (at %.2f s, %d a second)" % [err, t, int(hz)]
	return ""

func test_the_string_keeps_its_length() -> String:
	var bow := BowModel.new()
	var rest := BowModel.at_rest()
	var long := 0.0
	var err := ""
	for i in 21:
		var at := rest + Vector3(0, 0, BowModel.PULL * i / 20.0)
		bow.pull_to(at)
		var sum: float = (bow.tips()[0] as Vector3).distance_to(at) + (bow.tips()[1] as Vector3).distance_to(at)
		if i == 0: long = sum
		elif absf(sum - long) > 0.002: err = "the string is %.3f long, not %.3f, when it's %d of 20 back" % [sum, long, i]
	if err == "" and (bow.tips()[0] as Vector3).z < rest.z + 0.06: err = "the limbs don't bend"
	if err == "" and BowModel.ARROW_LONG < rest.z + BowModel.PULL + 0.03: err = "the arrow falls off the shelf"
	bow.free()
	return err

func test_hands_on_it_and_no_jumps() -> String:
	for hz in [30.0, 60.0, 144.0]:
		for n in 4:
			var v := BowView.new()
			var was := {"r": v.hand_r.palm.position, "b": v.bow.transform, "s": 0}
			var err := _play(v, 45.0, hz, 77 + n, func(dt: float) -> String:
				var end: Vector3 = v.hand_r.palm.position
				if not v.hand_l.palm.transform.is_equal_approx(v.bow.transform): return "the left hand isn't on the grip"
				if v.ready() and v._since > BowView.SNAP and end.distance_to(v.bow.transform * v.bow.nock) > 0.0005: return "the fingers aren't on the string"
				if v.bow.arrow.visible and end.distance_to(v.bow.transform * v.bow.arrow.position) > 0.0005: return "the arrow isn't in the hand"
				if v.nock > BowView.AT_BELT and not v.bow.arrow.visible: return "a hand on the string with no arrow"
				var hand: float = end.distance_to(was.r)
				var grip: float = v.bow.position.distance_to(was.b.origin)
				var turned: float = v.bow.basis.get_rotation_quaternion().angle_to(was.b.basis.get_rotation_quaternion())
				was.r = end
				was.b = v.bow.transform
				if hand > 20.0 * dt + 0.01: return "the right hand jumps %.3f" % hand
				if grip > 5.0 * dt + 0.004: return "the bow jumps %.3f" % grip
				if turned > 12.0 * dt + 0.01: return "the bow jerks round by %.2f" % turned
				return "")
			v.free()
			if err != "": return err
	return ""

func test_an_arrow_is_on_before_it_can_go() -> String:
	for hz in [30.0, 60.0, 144.0]:
		var v := BowView.new()
		for i in 120: v.step(1.0 / 60.0)
		for wait in [0.25, 0.3, 0.5, 1.2]:
			v.loosed += 1
			var t := 0.0
			while t < wait:
				v.step(1.0 / hz)
				t += 1.0 / hz
			v.drawing = true
			v.draw = 0.0
			while v.draw < BowView.READY_BY + 0.02:
				v.draw += 1.0 / hz / Weapons.BOW_DRAW_TIME
				v.step(1.0 / hz)
			var ok := v.ready()
			v.drawing = false
			v.draw = 0.0
			if not ok:
				v.free()
				return "%.2f s after a shot the next arrow isn't on the string in time (%d a second)" % [wait, int(hz)]
		v.free()
	return ""

func test_drawn_held_let_down() -> String:
	var v := BowView.new()
	for i in 90: v.step(1.0 / 60.0)
	var err := ""
	if v.string_back() != 0.0 or not v.ready(): err = "carried, the string isn't at rest with an arrow on"
	v.drawing = true
	var was := 0.0
	for i in 60:
		v.draw = minf(1.0, (i + 1) / 48.0)
		v.step(1.0 / 60.0)
		if err == "" and v.string_back() < was - 0.0001: err = "the string goes forward while it's drawn"
		was = v.string_back()
	if err == "" and was < 0.98: err = "drawn, the string is only %.2f back" % was
	# full: the arrow points where you look, below and beside the middle of the view, and the limbs are clear of it
	var a: Transform3D = v.bow.transform * v.bow.arrow.transform
	if err == "" and (-a.basis.z).angle_to(Vector3.FORWARD) > 0.03: err = "the arrow points %.1f degrees off" % rad_to_deg((-a.basis.z).angle_to(Vector3.FORWARD))
	for at in [a.origin, a * Vector3(0, 0, -BowModel.ARROW_LONG), v.bow.transform * (v.bow.tips()[0] as Vector3), v.bow.position]:
		if err == "" and Vector3(at).angle_to(Vector3.FORWARD) < 0.09: err = "something stands in front of the crosshair: %s" % at
	# let down: back the same way, not at once
	v.drawing = false
	v.draw = 0.0
	v.step(1.0 / 60.0)
	if err == "" and v.string_back() < 0.9: err = "let down, the string is home at once"
	for i in 90: v.step(1.0 / 60.0)
	if err == "" and (v.string_back() > 0.01 or not v.ready() or v.raised() > 0.05): err = "let down, it doesn't come to rest with the arrow on: %.2f, raised %.2f" % [v.string_back(), v.raised()]
	# shot: the string is home within a twentieth of a second, and the arrow gone
	v.drawing = true
	for i in 60:
		v.draw = minf(1.0, (i + 1) / 48.0)
		v.step(1.0 / 60.0)
	v.drawing = false
	v.draw = 0.0
	v.loosed += 1
	v.step(1.0 / 60.0)
	if err == "" and v.bow.arrow.visible: err = "the arrow is still on the string after the shot"
	for i in 2: v.step(1.0 / 60.0)
	if err == "" and v.bow.nock.z > BowModel.at_rest().z + 0.02: err = "the string is slow to go home"
	# no arrows left: the hand stays away
	v.arrows = false
	for i in 90: v.step(1.0 / 60.0)
	if err == "" and (v.bow.arrow.visible or v.ready()): err = "an arrow on the string, with none left"
	v.free()
	return err

func test_the_same_at_any_rate() -> String:
	var seen := []
	for hz in [30.0, 144.0]:
		var v := BowView.new()
		var list := []
		var t := 0.0
		for i in int(5.0 * hz):
			v.drawing = (t >= 1.0 and t < 2.4) or (t >= 3.0 and t < 3.7)
			v.draw = clampf((t - (1.0 if t < 2.5 else 3.0)) / Weapons.BOW_DRAW_TIME, 0.0, 1.0) if v.drawing else 0.0
			if t >= 2.4 and v.loosed == 0: v.loosed = 1
			v.step(1.0 / hz)
			t += 1.0 / hz
			if fposmod(t + 0.0001, 0.2) < 1.0 / hz: list.append([v.string_back(), v.raised(), v.nock])
		seen.append(list)
		v.free()
	for i in mini(seen[0].size(), seen[1].size()):
		for k in 3:
			if absf(seen[0][i][k] - seen[1][i][k]) > 0.13: return "at %.1f s: %s at 30 a second, %s at 144" % [(i + 1) * 0.2, seen[0][i], seen[1][i]]
	return ""

func test_in_a_bodys_hands() -> String:
	var body := MobModel.new("player", 0.3)
	tree.root.add_child(body)
	var bow := BowModel.new()
	body.skel.add_child(bow)
	var me := PlayerView.Proxy.new()
	var m := BowBody.Moment.new()
	var err := ""
	for at in [[0.0, 0.0, 1.0, 0.0], [0.5, 0.3, 1.0, 0.2], [1.0, 1.0, 1.0, 0.0], [1.0, 1.0, 1.0, 1.1], [1.0, 1.0, 1.0, -1.1], [1.0, 0.0, 0.2, 0.0], [0.6, 0.0, 0.7, 0.0]]:
		m.raised = at[0]; m.pull = at[1]; m.nock = at[2]; m.pitch = at[3]
		for i in 30:
			BowBody.reach(body, m)
			body.animate(me, 0.05)
			BowBody.hold(body, bow, m)
		if err != "": continue
		if body.fist("armL").distance_to(bow.position) > 0.002: err = "the bow isn't in the left hand (%s)" % str(at)
		if at[2] >= 1.0 and body.fist("armR").distance_to(bow.transform * bow.nock) > 0.03: err = "the right hand is %.2f from the string (%s)" % [body.fist("armR").distance_to(bow.transform * bow.nock), str(at)]
		if at[2] < 0.4 and bow.arrow.visible: err = "an arrow before the hand has one"
	# put away, the arms hang as ever
	body.reach = {}
	for i in 30: body.animate(me, 0.05)
	if err == "" and body.fist("armL").y > 0.85: err = "without a bow the left arm stays up"
	body.free()
	return err
