class_name BowView
extends Node3D
## The bow in first person: carried low in the left hand with an arrow on the string, brought up and drawn with the right,
## held, and shot or let down again. PlayerView says what the player does (the fields below) and calls step(); what is seen
## follows on its own, always from where it is, so nothing jumps whenever you stop. In the guns' rig (player_view.gd): metres,
## the eye at the origin, -z ahead, shrunk towards the eye.

# told by PlayerView, every frame
var draw := 0.0                # how far it is drawn (Weapons.draw)
var drawing := false
var loosed := 0                # arrows shot so far (Weapons.loosed): one more, and the string goes
var arrows := true             # is there one to put on?
var bob := 0.0
var walking := 0.0             # 0..1
var running := false
var equip := 0.0               # 1..0 while it comes up
var swing := 1.0               # 0..1, a blow with the bow arm (1: none)
var trail := Transform3D()     # following your turning a little late

# where it stands: x is the value, y how fast it goes
var _pull := Vector2.ZERO      # the string, 0..1
var _raise := Vector2.ZERO     # 0 carried low .. 1 levelled
var _run := Vector2.ZERO
var _kick := Vector2.ZERO      # the bow tips forward out of the hand as the arrow leaves
var nock := AT_BELT            # the right hand's way: 0 just let go .. AT_BELT at the quiver .. 1 the arrow on the string
var _seen := 0                 # the shots this has shown
var _since := 10.0             # seconds since the last one
var _held := 0.0               # seconds at full draw
var _shot_from := 0.0          # how far the string was back
var _down := false             # being let down
var _t := 0.0
var _left := Transform3D()     # where the right hand let go (the rig's space)

var bow: BowModel
var hand_l: MeshInstance3D
var hand_r: MeshInstance3D
var arm_l: MeshInstance3D
var arm_r: MeshInstance3D

const AT_BELT := 0.42
const NOCK_TIME := 0.68        # from letting go to the next arrow on the string
const READY_BY := 0.15         # ...but always before it is drawn this far, from when it can be shot (Weapons)
const SNAP := 0.028            # the string's way home
# the end of the arrow at full draw, and the arrow points where you look
const ANCHOR := Vector3(0.112, -0.165, -0.415)
const CANT := 0.30             # the bow leans to the right, off the arrow and out of the middle of the view
const LOW := Vector3(-0.100, -0.315, -0.60)           # the grip while it's carried
const LOW_TURN := Vector3(-0.42, 0.50, 0.98)         # ...tipped down, turned left, leaning right
const BELT := Vector3(0.36, -0.70, -0.06)            # the quiver at your hip, out of sight
const ELBOW_L := Vector3(-0.46, -0.66, -0.16)
const ELBOW_R := Vector3(0.44, -0.52, -0.02)          # with the string at the cheek
static var TURN_R := Basis(Vector3.UP, 0.26) * Basis(Vector3.RIGHT, 0.26)
const WRIST_L := Vector3(-0.014, -0.022, 0.112)      # in the bow's space
const WRIST_R := Vector3(0.047, -0.019, 0.104)       # in the arrow's

func _init(mat: Material = null) -> void:
	if mat == null: mat = GunModel.flat_material(true)
	bow = BowModel.new(mat)
	add_child(bow)
	hand_l = _mi("hold", mat)
	hand_r = _mi("hook", mat)
	arm_l = _mi("sleeve", mat)
	arm_r = _mi("sleeve", mat)
	step(0.0)

func _mi(what: String, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = BowModel.mesh(what)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

## taken in hand: the arrow still in the quiver
func take_up() -> void:
	_pull = Vector2.ZERO
	_raise = Vector2.ZERO
	_run = Vector2.ZERO
	_kick = Vector2.ZERO
	_since = 10.0
	_seen = loosed
	_down = false
	nock = AT_BELT

## a value drawn to `to` without a jump in place or speed, the same at 30 pictures a second and at 144 (critically damped)
static func eased(x: Vector2, to: float, w: float, dt: float) -> Vector2:
	var e := x.x - to
	var c := x.y + w * e
	var k := exp(-w * dt)
	return Vector2(to + (e + c * dt) * k, (x.y - w * c * dt) * k)

static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

## how far the string is back for a draw of `d`: a slow start, and heavier towards the end
static func pulled(d: float) -> float:
	return lerpf(_ease(d), 1.0 - (1.0 - d) * (1.0 - d), 0.55)

func string_back() -> float:
	return _pull.x

func raised() -> float:
	return clampf(_raise.x, 0.0, 1.0)

## the arrow is on the string and the fingers round it
func ready() -> bool:
	return nock >= 1.0

func step(dt: float) -> void:
	_t += dt
	_since += dt
	if loosed != _seen:
		_seen = loosed
		_let_go()
	_reach_for_arrow(dt)
	# the string goes back once the fingers are on it, and home at once when they leave it
	var on := ready() and _since > SNAP
	var want := pulled(draw) if on and drawing else 0.0
	_down = on and not drawing and _pull.x > 0.004
	if on: _pull = eased(_pull, want, 9.0 if _down else 26.0, dt)
	_held = _held + dt if drawing and draw >= 1.0 else maxf(0.0, _held - dt * 6.0)
	# up as you draw, and down again a moment after the shot, or once the string is home
	var up := 1.0 if drawing or _since < 0.55 or _pull.x > 0.25 else 0.0
	_raise = eased(_raise, up, 13.0 if up > 0.0 else 7.0, dt)
	_run = eased(_run, 1.0 if running and up == 0.0 else 0.0, 9.0, dt)
	_tip(dt)
	_pose()

func _let_go() -> void:
	_shot_from = _pull.x
	_left = hand_r.transform * Transform3D(TURN_R.inverse(), Vector3.ZERO)
	_since = 0.0
	_pull = Vector2.ZERO
	_kick.y += 9.0 * _shot_from
	nock = 0.0

## the bow, struck forward by the shot, swings back into the hand: a spring that dies out (solved, not stepped)
func _tip(dt: float) -> void:
	const W := 17.0
	const D := 0.42
	var wd := W * sqrt(1.0 - D * D)
	var a := _kick.x
	var b := (_kick.y + D * W * a) / wd
	var k := exp(-D * W * dt)
	var s := sin(wd * dt)
	var c := cos(wd * dt)
	_kick = Vector2((a * c + b * s) * k, (-D * W * (a * c + b * s) + wd * (b * c - a * s)) * k)

func _reach_for_arrow(dt: float) -> void:
	var to := 1.0 if arrows else AT_BELT
	if nock < AT_BELT or to > nock:
		var rate := 1.0 / NOCK_TIME
		if drawing and arrows: rate = maxf(rate, (1.0 - nock) / maxf((READY_BY - draw) * Weapons.BOW_DRAW_TIME, 0.001))
		nock = minf(to, nock + rate * dt)
	elif to < nock and _pull.x < 0.02:       # none left: the one on the string goes back
		nock = maxf(to, nock - dt / NOCK_TIME)

## where the string stands: held, or quivering after a shot
func _string() -> Vector3:
	var at := BowModel.at_rest()
	if _since < SNAP: at.z += BowModel.PULL * _shot_from * cos(_since / SNAP * PI * 0.5)
	elif _since < 1.0:
		var t := _since - SNAP
		at.z -= 0.016 * _shot_from * sin(t * TAU * 13.0) * exp(-t * 9.0)
	at.z += BowModel.PULL * _pull.x
	return at

func _pose() -> void:
	var a := _ease(_raise.x)
	var sp := _string()
	# levelled: the arrow's end by the cheek at full draw, the arrow pointing where you look, whatever the bow must do for it
	var full := BowModel.at_rest() + Vector3(0.0, 0.0, BowModel.PULL)
	var off := (full - BowModel.REST).normalized()
	var square := Quaternion(off, Vector3.BACK)
	var level := Transform3D(Basis(Vector3.BACK, -CANT) * Basis(square), Vector3.ZERO)
	level.origin = ANCHOR - level.basis * full
	var low := Transform3D(Basis(Vector3.UP, LOW_TURN.y) * Basis(Vector3.RIGHT, LOW_TURN.x) * Basis(Vector3.BACK, -LOW_TURN.z), LOW)
	var m := Transform3D(Basis(low.basis.get_rotation_quaternion().slerp(level.basis.get_rotation_quaternion(), a)), low.origin.lerp(level.origin, a))
	# breath and tired arms: a slow sway once it's up, a fine tremble the longer you hold it back
	var tired := smoothstep(0.2, 3.5, _held)
	m.origin += Vector3(sin(_t * 1.3) * 0.0022, sin(_t * 1.9 + 0.6) * 0.0026, 0.0) * (0.5 + 0.5 * a)
	m.origin += Vector3(sin(_t * 47.0) + sin(_t * 31.0), sin(_t * 53.0 + 1.0) + sin(_t * 37.0), 0.0) * 0.0009 * (0.25 + tired) * smoothstep(0.7, 1.0, _pull.x)
	# steps, running, a blow, taking it up
	var free := 1.0 - 0.75 * a
	m.origin += Vector3(sin(bob) * 0.012, -absf(cos(bob)) * 0.014, 0.0) * free * walking
	var r := _run.x
	m = Transform3D(Basis(Vector3.UP, 0.22 * r) * Basis(Vector3.RIGHT, -0.20 * r), Vector3(-0.03, -0.05, 0.03) * r) * m
	var sw := sin(clampf(swing, 0.0, 1.0) * PI)
	m = Transform3D(Basis(Vector3.UP, -0.22 * sw) * Basis(Vector3.RIGHT, -0.10 * sw), Vector3(0.05, 0.05, -0.10) * sw) * m
	m = trail * m
	m.origin.y -= _ease(equip) * 0.42
	m = m * Transform3D(Basis(Vector3.RIGHT, -0.16 * _kick.x), Vector3(0.0, 0.0, -0.035 * _kick.x))
	bow.transform = m
	bow.pull_to(sp)
	hand_l.transform = m
	_arm(arm_l, m * WRIST_L, ELBOW_L + Vector3(0.0, -_ease(equip) * 0.42, 0.0), m.basis.y)
	_pose_right(m, sp)

func _pose_right(m: Transform3D, sp: Vector3) -> void:
	var on_string := m * BowModel.arrow_at(sp)
	var belt := _belt()
	var t := on_string
	var has := nock >= AT_BELT and arrows or nock > AT_BELT
	if nock < AT_BELT:
		# the hand springs back off the string, opens, and goes down to the quiver
		var u := nock / AT_BELT
		var e := _ease(u)
		var by := _left.origin + Vector3(0.05, -0.01, 0.06)
		t = Transform3D(Basis(_left.basis.get_rotation_quaternion().slerp(belt.basis.get_rotation_quaternion(), e)),
			_left.origin.lerp(by, 1.0 - pow(1.0 - minf(1.0, u * 2.5), 2.0)).lerp(belt.origin, _ease((u - 0.10) / 0.90)))
	elif nock < 1.0:
		# up with an arrow: its head goes in between bow and string and slides out along the shelf, and its end comes to the string
		var u := _ease((nock - AT_BELT) / (1.0 - AT_BELT))
		var p1 := m * Vector3(0.24, 0.02, 0.30)
		var p2 := m * Vector3(0.085, BowModel.REST_Y, 0.11)
		var p := belt.origin.bezier_interpolate(p1, p2, on_string.origin, u)
		t = m * BowModel.arrow_at(m.affine_inverse() * p)
		t.basis = Basis(belt.basis.get_rotation_quaternion().slerp(t.basis.get_rotation_quaternion(), _ease(u * 3.0)))
	bow.arrow.visible = has
	bow.arrow.transform = m.affine_inverse() * t
	# the hand is turned a little on the string, in line with the forearm
	t.basis = t.basis * TURN_R
	hand_r.transform = t
	hand_r.mesh = BowModel.mesh("open" if nock < AT_BELT * 0.7 else "hook")
	# the elbow is out behind the hand when the string is back, and low when it isn't
	var elbow := ELBOW_R + Vector3(0.0, -0.18, -0.02) * (1.0 - _pull.x)
	# (at the quiver it's behind you)
	elbow = elbow.lerp(Vector3(0.46, -0.62, 0.50), smoothstep(-0.32, -0.62, t.origin.y))
	_arm(arm_r, t * WRIST_R, elbow, t.basis.y)

## the hand at the quiver, an arrow lying ahead in it
static func _belt() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, 0.15) * Basis(Vector3.RIGHT, -0.20) * Basis(Vector3.BACK, -0.6), BELT)

## a sleeve from the wrist towards the elbow
func _arm(arm: MeshInstance3D, wrist: Vector3, to: Vector3, up: Vector3) -> void:
	var z := (to - wrist).normalized()
	var x := up.cross(z)
	x = x.normalized() if x.length_squared() > 0.0001 else Vector3.RIGHT
	arm.transform = Transform3D(Basis(x, z.cross(x), z), wrist)
