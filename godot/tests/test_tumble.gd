extends RefCounted
## the fall by its own weight (entities/tumble.gd): on flat ground, down steps, down a slope and against a wall

const Tumble = preload("res://entities/tumble.gd")
const KnightFall = preload("res://entities/knight_fall.gd")

class Land extends VoxelWorld:        # solid below a height that depends on the place
	var high := func(_x: int, _z: int) -> int: return 0
	var ground := Blocks.STONE
	func get_block(x: int, y: int, z: int) -> int: return ground if y < int(high.call(x, z)) else Blocks.AIR

class Herd:
	var world: VoxelWorld
	func sfx(_n: String, _p: Vector3, _v := 1.0, _o := {}) -> void: pass

class Body extends Node3D:            # what MobModel reads of a creature
	var type := "zombie"; var yaw := 0.0; var hspeed := 0.0; var speed := 2.3; var dead := 0.0; var hurt := 0.0; var burn := 0.0
	var sheared := false; var size := 2; var vel_y := 0.0; var on_ground := true; var chasing := false; var looking := false
	var look_at := Vector3.ZERO; var head_y := 1.6; var attack_anim := 0.0; var draw := 0.0; var sky := 1.0; var blk := 0.0
	var kb := Vector2.ZERO; var lies := 5.0; var body := {"pos": Vector3.ZERO}; var struck := {}; var manager = null
	var raise := 0.0; var guard := 0.0; var slump := 0.0

const LANDS := ["flat", "steps", "slope", "wall"]
var land: Land

func setup(_t: SceneTree) -> void: land = Land.new(1)

func _shape(name: String) -> void:
	match name:
		"steps": land.high = func(x: int, _z: int) -> int: return -clampi(x, 0, 6)
		"slope": land.high = func(_x: int, z: int) -> int: return clampi(-z, -8, 8)
		"wall": land.high = func(_x: int, z: int) -> int: return 3 if z < -1 else 0
		_: land.high = func(_x: int, _z: int) -> int: return 0

func _one(kind: String, at: Vector3, way: Vector3, hard: float, yaw := 0.0) -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	var a := Body.new()
	a.type = kind
	a.yaw = yaw
	a.manager = Herd.new()
	a.manager.world = land
	tree.root.add_child(a)
	a.global_position = Vector3(0.5, int(land.high.call(0, 0)), 0.5)
	a.body.pos = a.global_position
	var m := MobModel.new(kind)
	a.add_child(m)
	m.yaw_s = yaw
	for i in 30: m.animate(a, 1.0 / 60)
	a.struck = {"at": a.global_position + at, "way": way.normalized(), "hard": hard, "moving": Vector3.ZERO, "ms": Time.get_ticks_msec()}
	return [a, m]

func _mid(m: MobModel, tag: String) -> Vector3:
	var i := m.part_index(tag)
	return m.skel.global_transform * m.skel.get_bone_pose(i) * (m.parts[i].box as AABB).get_center()

func test_it_lands_on_what_is_there() -> String:
	for kind: String in ["zombie", "skeleton"]:
		for name: String in LANDS:
			_shape(name)
			for n in (26 if kind == "zombie" and name == "flat" else 6):
				seed(n * 7 + 1)
				var r := _one(kind, Vector3(0, [1.7, 1.1, 0.4][n % 3], 0), Vector3(sin(n * 1.3), 0.1, cos(n * 1.3)), 2.6 + n % 8 * 0.5, n * 0.9)
				var a: Body = r[0]
				var m: MobModel = r[1]
				var err := ""
				var was := {}
				var deep := 0
				for f in 270:
					a.dead += 1.0 / 60
					m.animate(a, 1.0 / 60)
					if m._tumble == null: return "it doesn't tumble"
					for p in m._tumble.parts:
						if not p.x.is_finite() or not p.q.is_finite(): err = "%s is nowhere" % p.tag
						elif was.has(p.tag) and p.x.distance_to(was[p.tag]) > 0.35: err = "%s jumps %.2f in a frame" % [p.tag, p.x.distance_to(was[p.tag])]
						was[p.tag] = p.x
						if p != m._tumble.body and m._tumble.body != null:
							var gap: float = (p.x + p.q * p.pin).distance_to(m._tumble.body.x + m._tumble.body.q * p.hold)
							if gap > 0.12: err = "%s is off by %.2f, frame %d" % [p.tag, gap, f]
						for e: Vector3 in p.ends:
							var o: Vector3 = m._tumble._out(p.x + p.q * e)
							if f > 30 and o.length() > 0.12: deep += 1
					if err != "": break
				if err == "" and deep > 6: err = "%d times a corner is deep in the ground" % deep
				if err == "" and not m._tumble.still: err = "it never lies still: %s" % [m._tumble.parts.map(func(p): return "%s %.2f %.2f" % [p.tag, p.v.length(), p.w.length()])]
				if err == "":
					for p in m._tumble.parts:
						var up := 99.0
						for e: Vector3 in p.ends:
							var q: Vector3 = p.x + p.q * e
							up = minf(up, q.y - int(land.high.call(floori(q.x), floori(q.z))))
						if up > (0.45 if kind == "zombie" else 0.12) and name == "flat": err = "%s hangs %.2f in the air" % [p.tag, up]
					for tag in ["armL", "armR", "A", "B"]:
						if kind == "zombie" and name == "flat" and ((m.skel.global_transform * m.skel.get_bone_pose(m.part_index(tag))).basis * (Vector3(0, 0, 1) if tag.begins_with("arm") else Vector3.DOWN)).y > 0.4: err = "%s stands up in the air" % tag
					if name == "flat" and _mid(m, "torso").y > 0.45: err = "it's still up, %.2f" % _mid(m, "torso").y
				a.free()
				if err != "": return "%s on the %s, blow %d: %s" % [kind, name, n, err]
	return ""

## struck in front it goes over backward, from behind onto its face; the head is thrown back by a shot in the head, not by one in the leg
func test_it_matters_where_it_is_struck() -> String:
	_shape("flat")
	for ahead in [-1.0, 1.0]:
		var gone := 0.0
		for n in 10:
			seed(n)
			var r := _one("zombie", Vector3(0, 1.2, -0.15 * ahead), Vector3(0, 0.1, ahead), 4.5)
			for f in 150:
				r[0].dead += 1.0 / 60
				r[1].animate(r[0], 1.0 / 60)
			gone += (_mid(r[1], "torso").z - 0.5) * ahead / 10.0
			r[0].free()
		if gone < 0.35: return "struck %s, it goes %.2f that way" % ["in front" if ahead < 0 else "from behind", gone]
	var back := [0.0, 0.0]
	for low in 2:
		for n in 10:
			seed(n)
			var r := _one("zombie", Vector3(0.12 * low, 1.75 if low == 0 else 0.35, 0.1), Vector3(0, 0.05, -1), 4.5)
			for f in 24:
				r[0].dead += 1.0 / 60
				r[1].animate(r[0], 1.0 / 60)
			back[low] += (_mid(r[1], "torso").z - _mid(r[1], "head").z) / 10.0
			r[0].free()
	return "" if back[0] > back[1] + 0.15 else "the head goes back %.2f from a shot in the head and %.2f from one in the leg" % back

func test_no_two_fall_alike() -> String:
	_shape("flat")
	var ends := []
	for n in 6:
		seed(n)
		var r := _one("zombie", Vector3(0, 1.2, 0.1), Vector3(0, 0.1, -1), 4.5)
		for f in 200:
			r[0].dead += 1.0 / 60
			r[1].animate(r[0], 1.0 / 60)
		ends.append([_mid(r[1], "armL"), _mid(r[1], "head"), _mid(r[1], "A")])
		r[0].free()
	for i in 6:
		for j in i:
			var d := 0.0
			for k in 3: d += (ends[i][k] as Vector3).distance_to(ends[j][k])
			if d < 0.08: return "falls %d and %d are the same" % [i, j]
	return ""

## only a few at a time cost anything; the next ones fall as they did before
func test_a_crowd_costs_no_more() -> String:
	_shape("flat")
	var all := []
	for n in 9: all.append(_one("zombie", Vector3(0, 1.2, 0.1), Vector3(0, 0.1, -1), 4.0))
	var most := 0.0
	var sum := 0.0
	for f in 260:
		var t0 := Time.get_ticks_usec()
		for r in all:
			if r[1]._tumble != null: r[1]._tumble.step(1.0 / 60)
		var t := (Time.get_ticks_usec() - t0) / 1000.0
		if f > 3 and f < 60: sum += t / 56.0
		most = maxf(most, t)
		for r in all:
			r[0].dead += 1.0 / 60
			if f == 0: r[1].animate(r[0], 0.001)
	var n := all.filter(func(r): return r[1]._tumble != null).size()
	print("    %d of 9 tumble: %.2f ms a frame in the first second, at most %.2f" % [n, sum, most])
	for r in all: r[0].free()
	if n != Tumble.MOST: return "%d tumble at once" % n
	return "" if Tumble.falling == 0 else "%d are still counted" % Tumble.falling

## how far it goes, by what struck it and where it lands: the long rifle throws harder than the Sidearm, a shot full of pellets counts as
## one blow, ice hardly holds it, and it rolls on down a hill
func test_the_harder_the_further() -> String:
	var side := MobManager.throw_of(5.0, 2.5)
	var rifle := MobManager.throw_of(18.0, 4.0)
	if rifle < side * 1.6: return "the rifle throws %.1f, the Sidearm %.1f" % [rifle, side]
	if MobManager.throw_of(2.6 * 8, 1.2) < side * 1.5: return "eight pellets throw no harder than one round"
	var far := {}
	for c: Array in [["side", "flat", side, Vector3(0, 0.1, -1)], ["rifle", "flat", rifle, Vector3(0, 0.1, -1)], ["ice", "flat", rifle, Vector3(0, 0.1, -1)], ["hill", "slope", rifle, Vector3(0, 0.1, 1)]]:
		_shape(c[1])
		land.ground = Blocks.ICE if c[0] == "ice" else Blocks.STONE
		var sum := 0.0
		for n in 8:
			seed(n)
			var r := _one("zombie", Vector3(0, 1.2, 0), c[3], c[2], PI if n % 2 else 0.0)
			var from := _mid(r[1], "torso")
			for f in 540:
				r[0].dead += 1.0 / 60
				r[1].animate(r[0], 1.0 / 60)
				if not r[1]._tumble.still and r[0].lies < r[0].dead + 0.6 and r[0].dead < 6.0: return "on %s it fades while it still moves" % c[0]
				if r[1]._tumble.still: break
			if not r[1]._tumble.still: return "%s: it never lies still" % c[0]
			sum += Vector2(_mid(r[1], "torso").x - from.x, _mid(r[1], "torso").z - from.z).length() / 8.0
			r[0].free()
		far[c[0]] = sum
	land.ground = Blocks.STONE
	print("    how far, in blocks: %s" % far)
	if far.rifle < far.side * 1.3: return "thrown %s" % far
	if far.ice < far.rifle * 1.3: return "on ice it goes %s" % far
	if far.hill < far.rifle * 2.0: return "down a hill it goes %s" % far
	return ""

## twice as many from High up
func test_more_of_them_from_high_up() -> String:
	var was = Settings.get_value("surfaces")
	Settings.values.surfaces = "rich"
	var n := Tumble.most()
	Settings.values.surfaces = "flat"
	var few := Tumble.most()
	Settings.values.surfaces = was
	return "" if n == Tumble.MOST_HIGH and few == Tumble.MOST else "%d and %d" % [few, n]

func test_three_ends_for_the_knight() -> String:
	_shape("flat")
	var seen := {}
	var last := -1
	for n in 14:
		seed(n)
		var r := _one("knight", Vector3(0, 1.4, 0.1), Vector3(0, 0.1, -1), 4.0, n * 0.8)
		var m: MobModel = r[1]
		var err := ""
		for f in 290:
			r[0].dead += 1.0 / 60
			m.animate(r[0], 1.0 / 60)
			if m._tumble != null:
				for p in m._tumble.parts:
					if not p.x.is_finite(): err = "%s is nowhere" % p.tag
					if p.on != null and (p.x + p.q * p.pin).distance_to(p.on.x + p.on.q * p.hold) > 0.05: err = "%s comes off by %.2f" % [p.tag, (p.x + p.q * p.pin).distance_to(p.on.x + p.on.q * p.hold)]
			if f == 130 and m._kfall.how != KnightFall.KNEELS and _mid(m, "head").y > 0.6: err = "way %d: its helmet is %.2f up after two seconds" % [m._kfall.how, _mid(m, "head").y]
			if f == 150 and m._kfall.how == KnightFall.EMPTY and ["A", "B", "KA", "KB"].any(func(tag: String) -> bool: return _mid(m, tag).y > 0.4): err = "its legs still stand"
		var how: int = m._kfall.how
		seen[how] = true
		var ahead := Vector3(sin(r[0].yaw), 0, cos(r[0].yaw))
		if err == "" and (m.mat.get_shader_parameter(&"outlasts") == KnightFall.BLADE_AT) != (how == KnightFall.KNEELS): err = "way %d: the blade doesn't stand alone at the end, or does where it shouldn't" % how
		var lies := (_mid(m, "head") - _mid(m, "A")) * Vector3(1, 0, 1)
		if err == "" and how == KnightFall.FELLED and (lies.length() < 1.2 or lies.normalized().dot(ahead) > -0.5): err = "felled, it doesn't lie stretched out on its back: %.2f long, %.2f back" % [lies.length(), -lies.dot(ahead)]
		if err == "" and KnightFall.crumbled(r[0].dead - m._kfall.late) > KnightFall.EDGE: err = "it's still there at the end"
		r[0].free()
		if how == last: return "the same end twice running"
		last = how
		if err != "": return err
	return "" if seen.size() == 3 else "only %s" % [seen.keys()]

func test_zz_cleanup() -> String:
	land.free()
	return ""
