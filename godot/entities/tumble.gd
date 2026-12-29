extends RefCounted
## A creature that falls the way it was struck: every part is a body of its own that has weight, swings on its joints (or has
## none left: a skeleton, an empty suit of armour), and comes to lie on whatever is really there, a slope, a step, a wall.
## A shot in the head throws the head back, one in the leg takes the leg away. For a moment it's still stiff, then it's limp.
## Positions are corrected first and speeds follow from them, in small fixed steps, until everything lies still; after that
## it costs nothing. mob_model.gd asks for the pose. Places here are the world's.

const H := 1.0 / 120.0                # one small step
const MOST_STEPS := 6                 # in a frame: slower than that, it falls slower
const G := 21.0
const GRIP := 0.7                     # how well things stick to the ground
const SLIDES := 0.38                  # ...once they slide
const ON_ICE := 0.04
const MOST := 4                       # so many at a time; the rest fall as they always did (zombie_fall.gd, bones_fall.gd)
const MOST_HIGH := 8                  # from High up
const LONGEST := 4.0                  # seconds, then it lies as it lies
const ROLLS := 8.0                    # ...if it isn't still rolling down a hill
const AFLOAT := 20.0                  # and in the water, where it goes on drifting

const WEIGHS := {"torso": 4.0, "head": 1.3, "armL": 0.8, "armR": 0.8, "A": 1.4, "B": 1.4, "KA": 0.8, "KB": 0.8}
## how far a part swings from its rest at the body: [the way it points on the body, the way it points on itself, radians]
const SWINGS := {
	"head": [Vector3(0, 1, 0), Vector3(0, 1, 0), 0.75],
	"A": [Vector3(-0.1, -1, 0.35), Vector3(0, -1, 0), 1.15], "B": [Vector3(0.1, -1, 0.35), Vector3(0, -1, 0), 1.15],
	"KA": [Vector3(0, -1, -1), Vector3(0, -1, 0), 0.85], "KB": [Vector3(0, -1, -1), Vector3(0, -1, 0), 0.85],      # (against the thigh)
	"armL": [Vector3(-0.5, -0.2, 0.8), Vector3(0, 0, 1), 1.75], "armR": [Vector3(0.5, -0.2, 0.8), Vector3(0, 0, 1), 1.75],
}

class Part:
	var i := 0
	var tag := ""
	var on: Part = null               # what it hangs on: the body, or for a shin its thigh
	var x := Vector3.ZERO             # its middle, how it's turned, and how fast both change
	var q := Quaternion.IDENTITY
	var v := Vector3.ZERO
	var w := Vector3.ZERO
	var x0 := Vector3.ZERO
	var q0 := Quaternion.IDENTITY
	var im := 1.0                     # one over its weight, and over what it takes to turn it (about its own axes)
	var ii := Vector3.ONE
	var mid := Vector3.ZERO           # its middle seen from the pivot
	var ends: Array[Vector3] = []     # its corners, from its middle
	var wait := 0.0                   # stands as it stood until then
	var hold := Vector3.ZERO          # where it hangs: on that, and on itself
	var pin := Vector3.ZERO
	var rel := Quaternion.IDENTITY    # how it was turned against that when it died
	var swing: Array = []
	var touched := false
	var landed := false
	var icy := false
	var hits := 0.0                   # how hard it came down in this step

static var falling := 0               # how many there are now

var parts: Array[Part] = []
var body: Part = null                 # what the others hang on; null when nothing holds together
var stiff := 0.3                      # seconds until it's limp
var bounce := 0.0
var still := false
var t := 0.0
var landed: Callable                  # (place, how hard) as a part comes down
var current: Callable                 # (place) -> how fast the water there runs; none: still water
var floats := false                   # it stays on top of the water
var _wet := false
var _cur := Vector3.ZERO
var _world: VoxelWorld
var _rest := 0.0
var _left := 0.0
var _counted := false

static func most() -> int: return MOST if String(Settings.get_value("surfaces")) == "flat" else MOST_HIGH
static func room() -> bool: return falling < most()

## from: the model's parts and its skeleton as it stands; joined: it stays in one piece
func _init(world: VoxelWorld, from: Array, skel: Skeleton3D, joined: bool) -> void:
	_world = world
	var place := skel.global_transform
	for i in from.size():
		var p := Part.new()
		var pose := place * skel.get_bone_pose(i)
		var box: AABB = from[i].box
		p.i = i
		p.tag = String(from[i].tag)
		p.mid = box.get_center()
		p.q = pose.basis.get_rotation_quaternion()
		p.x = pose.origin + p.q * p.mid
		p.ends.assign(from[i].ends)
		var m := float(WEIGHS.get(p.tag, 1.0))
		var s := box.size.max(Vector3.ONE * 0.16)
		p.im = 1.0 / m
		p.ii = Vector3(12.0 / (m * (s.y * s.y + s.z * s.z)), 12.0 / (m * (s.x * s.x + s.z * s.z)), 12.0 / (m * (s.x * s.x + s.y * s.y)))
		parts.append(p)
		if joined and p.tag == "torso": body = p
	if body != null:
		for p in parts:
			if p == body: continue
			p.on = parts[p.i - 1] if p.tag == "KA" or p.tag == "KB" else body
			p.pin = -p.mid
			p.hold = p.on.q.inverse() * (p.x + p.q * p.pin - p.on.x)
			p.rel = (p.on.q.inverse() * p.q).normalized()
			p.swing = SWINGS.get(p.tag, [])
	falling += 1
	_counted = true

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _counted: falling -= 1      # (nothing can be called any more by then)

func wet() -> bool: return _wet

func _done() -> void:
	if _counted: falling -= 1
	_counted = false

## the blow: where it landed, its way, how hard (blocks a second), and how it was moving
func strike(at: Vector3, way: Vector3, hard: float, moving: Vector3) -> void:
	var near: Part = null
	var best := INF
	for p in parts:
		var c := _nearest(p, at)
		if c.distance_squared_to(at) < best:
			best = c.distance_squared_to(at)
			near = p
	if near == null: return
	at = _nearest(near, at)
	way = way.rotated(Vector3.UP, randf_range(-0.25, 0.25))       # (no two alike)
	for p in parts:
		var share := 0.30 + 0.35 * exp(-p.x.distance_squared_to(at) * 3.0)
		p.v = moving + way * hard * share
		p.w = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 3.0
		if body == null:             # nothing holds it: every bone goes its own way too, out from the blow
			var out := (p.x - at).normalized()
			p.v += (out + Vector3.UP * randf_range(0.1, 0.7)) * hard * randf_range(0.10, 0.28)
			p.w = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 9.0
	if body != null:                 # it turns as it goes, and one knee gives before the other
		body.w.y += randf_range(-3.0, 3.0)
		var knee := randi() % 2
		for p in parts:
			if p.tag == ["A", "B"][knee]: p.v += body.q * Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-3.5, 2.0))
	near.v += way * hard * 0.75
	near.w += _turn(near, (at - near.x).cross(way * hard * 0.9 / near.im))
	near.w = near.w.limit_length(16.0)

func _nearest(p: Part, at: Vector3) -> Vector3:
	var lo := p.ends[0]
	var hi := lo
	for e in p.ends:
		lo = lo.min(e)
		hi = hi.max(e)
	return p.x + p.q * (p.q.inverse() * (at - p.x)).clamp(lo, hi)

func _turn(p: Part, a: Vector3) -> Vector3: return p.q * (p.ii * (p.q.inverse() * a))

func step(dt: float) -> void:
	if still: return
	_cur = current.call(parts[0].x) if _wet and current.is_valid() else Vector3.ZERO
	_wet = false
	_left = minf(_left + dt, H * MOST_STEPS)
	while _left >= H and not still:
		_left -= H
		_small()

func _small() -> void:
	t += H
	for p in parts:
		p.x0 = p.x
		p.q0 = p.q
		if t < p.wait: continue
		var wet := Blocks.is_liquid(_world.get_block(floori(p.x.x), floori(p.x.y), floori(p.x.z)))
		if wet:
			_wet = true
			# what floats comes up until the water just covers it; what doesn't, sinks slowly
			var up := 0.2
			if floats: up = -0.25 if Blocks.is_liquid(_world.get_block(floori(p.x.x), floori(p.x.y + 0.2), floori(p.x.z))) else 0.05
			p.v.y -= G * H * up
			p.v += (_cur - p.v) * 3.0 * H
		else:
			p.v.y -= G * H
		p.x += p.v * H
		p.q = _spun(p.q, p.w * H)
		p.touched = false
		p.icy = false
		p.hits = 0.0
	if body != null:
		for k in 2:
			for p in parts:
				if p != body: _join(p)
	for p in parts:
		if t >= p.wait: _ground(p)
	if body != null:                     # (what the ground did to one part, the next one feels)
		for p in parts:
			if p != body and (p.touched or p.on.touched): _join(p)
	var moves := 0.0
	var fast := 0.0
	for p in parts:
		if t < p.wait:
			moves = 9.0
			continue
		p.v = (p.x - p.x0) / H
		var d := p.q * p.q0.inverse()
		p.w = Vector3(d.x, d.y, d.z) * (2.0 if d.w >= 0.0 else -2.0) / H
		p.w *= 1.0 - H * (5.0 if p.touched else 1.2)
		if p.touched:
			p.v *= 1.0 - H * (0.3 if p.icy else 3.0)
			if p.hits > 1.2 and bounce > 0.0: p.v.y += p.hits * bounce
			if not p.landed and p.hits > 1.5:
				p.landed = true
				if landed.is_valid(): landed.call(p.x, p.hits)
		p.v = p.v.limit_length(18.0)
		p.w = p.w.limit_length(22.0)
		fast = maxf(fast, p.v.length())
		moves = maxf(moves, maxf(p.v.length(), p.w.length() * 0.25))
		if body != null and t > stiff and p != body and p.tag != "head":
			# a limp arm or leg doesn't stand up in the air by itself: it goes over to its own side
			var along: Vector3 = p.q * (p.swing[1] as Vector3)
			if along.y > 0.2:
				var aside := (p.x - body.x) * Vector3(1, 0, 1)
				p.w += Vector3.UP.cross(aside.normalized() if aside.length_squared() > 1e-4 else Vector3.RIGHT) * 14.0 * H
				moves = 9.0
	_rest = _rest + H if moves < 0.22 else 0.0
	if _rest > 0.25 or t > (AFLOAT if _wet else (ROLLS if fast > 0.8 else LONGEST)):
		still = true
		_done()

static func _spun(q: Quaternion, a: Vector3) -> Quaternion:
	var l := a.length()
	return q if l < 1e-7 else (Quaternion(a / l, l) * q).normalized()

## moves two parts so that a point of one goes by `c` against the same point of the other
func _pull(a: Part, ra: Vector3, b: Part, rb: Vector3, c: Vector3) -> void:
	var l := c.length()
	if l < 1e-6: return
	var n := c / l
	var ta := ra.cross(n)
	var tb := rb.cross(n)
	var ia := _turn(a, ta)
	var ib := _turn(b, tb) if t >= b.wait else Vector3.ZERO
	var s := l / (a.im + ta.dot(ia) + b.im + tb.dot(ib))
	a.x += n * s * a.im
	a.q = _spun(a.q, ia * s)
	b.x -= n * s * b.im
	b.q = _spun(b.q, -ib * s)

## turns a part by `a` against what it hangs on, each by its share
func _bend(p: Part, a: Vector3) -> void:
	var l := a.length()
	if l < 1e-6: return
	var n := a / l
	var ip := n.dot(_turn(p, n))
	var ib := n.dot(_turn(p.on, n))
	p.q = _spun(p.q, a * ip / (ip + ib))
	p.on.q = _spun(p.on.q, -a * ib / (ip + ib))

func _join(p: Part) -> void:
	# as stiff as it still is: back toward how it was held
	var s := 1.0 - t / stiff
	if s > 0.0:
		var d := (p.on.q * p.rel) * p.q.inverse()
		_bend(p, Vector3(d.x, d.y, d.z) * (2.0 if d.w >= 0.0 else -2.0) * 0.3 * minf(1.0, s * 2.0))
	if not p.swing.is_empty():
		var rest: Vector3 = p.on.q * (p.swing[0] as Vector3).normalized()
		var now: Vector3 = p.q * (p.swing[1] as Vector3)
		var over := rest.angle_to(now) - float(p.swing[2])
		if over > 0.0:
			var ax := now.cross(rest)
			if ax.length_squared() > 1e-8: _bend(p, ax.normalized() * over * 0.5)
	var rp := p.q * p.pin
	var rb := p.on.q * p.hold
	_pull(p, rp, p.on, rb, (p.on.x + rb) - (p.x + rp))

## out of whatever solid thing its corners are in, by the nearest open side, and it holds on there
func _ground(p: Part) -> void:
	for e in p.ends:
		var r := p.q * e
		var out := _out(p.x + r)
		if out == Vector3.ZERO: continue
		var l := out.length()
		var n := out / l
		p.touched = true
		p.hits = maxf(p.hits, -(p.v + p.w.cross(r)).dot(n))
		_push(p, r, n, l)
		r = p.q * e
		var slid := (p.x + r) - (p.x0 + p.q0 * e)
		slid -= n * slid.dot(n)
		var far := slid.length()
		if far < 1e-6: continue
		var grip := lerpf(GRIP, SLIDES, smoothstep(0.5, 2.5, far / H))
		var on := p.x + r - n * 0.05
		if _world.get_block(floori(on.x), floori(on.y), floori(on.z)) == Blocks.ICE:
			grip = ON_ICE
			p.icy = true
		_push(p, r, -slid / far, minf(far, grip * maxf(l, 0.0015)))

func _push(p: Part, r: Vector3, n: Vector3, l: float) -> void:
	var a := r.cross(n)
	var i := _turn(p, a)
	var s := l / (p.im + a.dot(i))
	p.x += n * s * p.im
	p.q = _spun(p.q, i * s)

func _out(at: Vector3) -> Vector3:
	var x := floori(at.x)
	var y := floori(at.y)
	var z := floori(at.z)
	var id := _world.get_block(x, y, z)
	if Blocks.solid[id] == 0: return Vector3.ZERO
	var o := id * 6
	var f := at - Vector3(x, y, z)
	if f.x < Blocks.box[o] or f.y < Blocks.box[o + 1] or f.z < Blocks.box[o + 2] or f.x > Blocks.box[o + 3] or f.y > Blocks.box[o + 4] or f.z > Blocks.box[o + 5]: return Vector3.ZERO
	var best := INF
	var out := Vector3.ZERO
	if Blocks.solid[_world.get_block(x, y + 1, z)] == 0:
		best = Blocks.box[o + 4] - f.y
		out = Vector3(0, best, 0)
	for s in 4:
		var d := f.x - Blocks.box[o] if s == 0 else (Blocks.box[o + 3] - f.x if s == 1 else (f.z - Blocks.box[o + 2] if s == 2 else Blocks.box[o + 5] - f.z))
		if d >= best: continue
		var dx := -1 if s == 0 else int(s == 1)
		var dz := -1 if s == 2 else int(s == 3)
		if Blocks.solid[_world.get_block(x + dx, y, z + dz)] == 1: continue
		best = d
		out = Vector3(dx, 0, dz) * d
	return out if best < INF else Vector3(0, 0.02, 0)

func apply(skel: Skeleton3D) -> void:
	var back := skel.global_transform.affine_inverse()
	var turn := back.basis.get_rotation_quaternion()
	for p in parts:
		skel.set_bone_pose_rotation(p.i, turn * p.q)
		skel.set_bone_pose_position(p.i, back * (p.x - p.q * p.mid))
