class_name GunHands
extends Node3D
## The hands on a gun in first person and what they move: magazine, slide, bolt, pump, cylinder. PlayerView says what the player does
## (the fields below), calls step(), turns the gun by `moved`, and calls place(). It sits in the gun, so everything here is in the gun's
## space: metres, the grip at the origin, -z ahead.
##   A movement ("act") is a row of keys for each hand and part, read at `p` (0..1, Weapons' own clock, so a sound and the parts
## meeting fall together). A key says where a hand is, on what: "" the gun, "rig" your body, or a moving part, which then
## carries the hand along, so the two are never apart. When one movement ends or is broken off, whatever the next one has
## different is taken up from where the hand is (_from_here) or dies away (Follow): nothing jumps, whenever you stop.

# told by PlayerView
var act := ""                 # "", "reload", "topup", "clear", "pump", "rack", "open", "load", "shut"; "half", "powder", "ram", "prime", "cock"
var p := 0.0
var long := 1.0              # how many seconds all of it takes
var out := false              # left halfway: the magazine out, the bolt or cylinder open
var back := false             # the slide stands back: nothing in it, or not shut yet
var jam := false
var shot_in := false          # (the bolt gun) a shot case is in it still
var shots := 0
var pull := false             # the trigger
var both := true              # is the left hand on it?
var rounds := 0
var more := 0                 # rounds still going in after this one
var steps := 0                # (the flintlock) movements of its loading that are done
var struck := 0               # ...and how often its flint has fallen
# for PlayerView
var moved := Transform3D()    # how the gun itself moves in it
var drawn_at := Vector3.ZERO  # ...and as it comes up, in the rig
var drawn_turn := Basis()
var dropped := 0              # empties that fell since it last looked

var kind := ""
var hand_l: ViewHand
var hand_r: ViewHand
var parts := {}
var _g := {}                  # GunModel.meshes()
var _m := {}                  # the model's own numbers
var _gun := Transform3D()
var _acts := {}               # act -> Moves
var _was := ""                # the movement shown last, and how far
var _was_p := 0.0
var _way_l: Array[Stand] = []  # the keys the hands follow now: the movement's own, but from where they were as it began
var _way_r: Array[Stand] = []
var _t := 0.0                 # seconds since it was taken up
var _since := 10.0            # ...since the last shot
var _seen := 0
var _own := ""                # a movement of the hands' own, not Weapons': "stow" (a magazine back to the belt), "back" (to the pump)
var _own_t := 0.0
var _with := false            # a magazine or round in the left hand
var _l := Follow.new()
var _r := Follow.new()
var _body := Follow.new()
var _n := {}                  # slide, hammer...: Vector2(value, speed) of what is still to die away
var _now := {}                # ...and as they are shown
var _pulled := Vector2.ZERO
var _up := 0.3
var _round: MeshInstance3D    # in the fingers
var _fall: MeshInstance3D     # the old magazine on its way down
var _fall_at := Transform3D()
var _fall_v := Vector3.ZERO
var _fall_t := 10.0
var _thumb: MeshInstance3D
var _breech: MeshInstance3D   # what lies in the open breech
var _mag_in := true
# the revolver
var _due := false             # the chamber on top has been shot, and the next is still to come round
var _turn := 0                # which chamber is on top
var _wrench_from := 0.0
var _spin := Vector2.ZERO     # where the cylinder is turned, in chambers
var _in: Array[MeshInstance3D] = []
var _cyl_shown := []          # how the cylinder and what's in it were drawn last
# the flintlock
var _fell := 10.0             # seconds since its flint fell
var _struck := 0
var _rod_from := 0.0          # where the rod was as the loading was broken off
var _horn: MeshInstance3D
var _pour: MeshInstance3D     # powder on its way
var _chamber: Array[int] = [0, 0, 0, 0, 0, 0]      # 0 empty, 1 a round, 2 an empty case

class Stand:
	var t: float
	var at: Transform3D       # the hand's frame at its wrist (ViewHand.frame), on what `on` names
	var on := ""
	var shape := ""
	var wide := 0.0
	var stop := true          # comes to rest here; false: passes through

class Moves:
	var l: Array[Stand] = []
	var r: Array[Stand] = []
	var gun: Array[Stand] = []
	var num := {}             # part -> [[t, value], ...]
	var held := Vector2(2, 2) # from when to when the left hand has the magazine (or a shell), or the right one a round
	var old := Vector2(2, 2)  # ...and the old one

## something that goes where it should, and takes up a jump from where it is
class Follow:
	var shown := Transform3D()
	var speed := Vector3.ZERO
	var _off := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var _rot := Quaternion.IDENTITY
	var _rs := Vector2(0, 0)       # what's left of it (1: all), and how fast that goes
	func jump(to: Transform3D) -> void:
		var d := shown.origin - to.origin
		for i in 3: _off[i] = Vector2(d[i], clampf(speed[i], -1.5, 1.5))
		_rot = (shown.basis.get_rotation_quaternion() * to.basis.get_rotation_quaternion().inverse()).normalized()
		if _rot.w < 0.0: _rot = -_rot
		_rs = Vector2(1, 0)
	func go(to: Transform3D, w: float, dt: float) -> Transform3D:
		for i in 3: _off[i] = BowView.eased(_off[i], 0.0, w, dt)
		_rs = BowView.eased(_rs, 0.0, w, dt)
		var q := Quaternion.IDENTITY.slerp(_rot, clampf(_rs.x, 0.0, 1.0))
		var now := Transform3D(Basis(q * to.basis.get_rotation_quaternion()), to.origin + Vector3(_off[0].x, _off[1].x, _off[2].x))
		if dt > 0.0: speed = (now.origin - shown.origin) / dt
		shown = now
		return now
	func still() -> void:
		_off = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		_rs = Vector2.ZERO
		speed = Vector3.ZERO

const BELT_L := Vector3(-0.20, -0.62, -0.24)        # out of sight, in the rig
const BELT_R := Vector3(0.24, -0.60, -0.20)
const POUCH_R := Vector3(0.24, -0.47, -0.30)      # (nearer, for one round after the other)
const AWAY_L := Vector3(-0.36, -0.62, -0.16)
const ELBOW_L := Vector3(-0.42, -0.62, -0.06)
const ELBOW_R := Vector3(0.34, -0.52, 0.12)
const ROUND := ["grip", "stock", "support", "fore", "cradle", "hold"]      # shapes that go round something
const FASTEST := 4.0          # metres a second, on average, that a hand may go
const STILL := 20.0           # how quickly a taken-up jump dies away

# how each gun comes up: from where (in the rig) and turned how
const DRAW := {
	"sidearm": [Vector3(0.10, -0.40, 0.10), Vector3(-1.15, 0.0, 0.35), 0.74],
	"repeater": [Vector3(-0.20, -0.42, 0.06), Vector3(0.55, 0.85, 0.30), 0.80],
	"scatter": [Vector3(0.14, -0.46, 0.02), Vector3(0.95, -0.20, -0.30), 0.78],
	"longrifle": [Vector3(0.04, -0.50, 0.10), Vector3(-0.65, -0.55, 0.0), 0.86],
	"revolver": [Vector3(0.05, -0.42, 0.14), Vector3(-1.45, 0.0, 0.10), 0.58],
	"flintlock": [Vector3(-0.30, -0.36, 0.12), Vector3(-0.75, 0.95, -0.55), 0.70]}

func _init(mat: Material) -> void:
	hand_r = ViewHand.new(false, mat)
	hand_l = ViewHand.new(true, mat)
	add_child(hand_r)
	add_child(hand_l)
	_round = _mi(GunModel.round_mesh(), mat)
	_fall = _mi(null, mat)
	_breech = _mi(null, mat)
	_thumb = _mi(ViewHand.mesh("thumb", false), mat)
	_horn = _mi(GunModel.horn_mesh(), mat)
	_pour = _mi(GunModel.powder_mesh(), mat)
	for i in 6: _in.append(_mi(GunModel.cartridge_mesh(), mat))

func _mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m

## this gun is taken in hand: `of`: its parts' nodes, by name
func take_up(id: int, of: Dictionary, quick := false) -> void:
	kind = String(Guns.spec(id).get("kind", ""))
	_up = Guns.QUICK_UP if quick else float(Guns.spec(id).get("up", 0.3))
	parts = of
	_g = GunModel.meshes(id)
	_m = GunModel.model_of(id)
	_acts = {}
	_t = 0.0
	_since = 10.0
	_seen = shots
	_fell = 10.0
	_struck = struck
	_was = "fresh"
	_own = ""
	_n = {}
	_now = {}
	_with = false
	_fall_t = 10.0
	_mag_in = not out
	_round.mesh = GunModel.shell_mesh() if kind == "scatter" else GunModel.cartridge_mesh() if kind == "revolver" else GunModel.ball_mesh() if kind == "flintlock" else GunModel.round_mesh()
	_turn = 0
	_cyl_shown = []
	_due = jam
	_spin = Vector2.ZERO
	for i in 6: _chamber[i] = 1 if i < rounds else (0 if out else 2)
	for m: MeshInstance3D in _in: m.visible = false
	step(0.0)

## the same gun, its parts built anew (a fitting put on)
func refit(of: Dictionary) -> void:
	_cyl_shown = []
	parts = of

## how the gun is: how far a reload stands (Guns.step_of), a case stuck in it, what's in it
func as_it_is(step_: int, jammed: bool, in_it: int) -> void:
	out = step_ == 1
	jam = jammed
	shot_in = step_ == 3
	steps = step_
	rounds = in_it
	back = in_it <= 0 or step_ == 2

# ── time ──
func step(dt: float) -> void:
	_t += dt
	_since += dt
	_fall_t += dt
	_fell += dt
	if struck != _struck:
		_struck = struck
		_fell = 0.0
	if shots != _seen:
		_seen = shots
		_since = 0.0
		_chamber[posmod(_turn, 6)] = 2
		_due = true
	if _own != "":
		_own_t += dt / (0.85 if _own == "rodback" else 0.42)
		if _own_t >= 1.0 or act in ["reload", "topup", "clear", "load", "pump", "rack", "ram", "prime"]: _own = ""
	var what := act
	var f := clampf(p, 0.0, 1.0)
	if _was != "fresh" and what == "" and _with and _was in ["reload", "topup"]:
		_own = "stow"
		_own_t = 0.0
	if what == "" and _was == "load" and kind == "scatter":
		_own = "back"
		_own_t = 0.0
	if _was == "ram" and what == "" and float(_now.get("rod", 0.0)) > 0.02:      # it doesn't stay in the barrel
		_own = "rodback"
		_own_t = 0.0
		_rod_from = _now.rod
	if what == "" and _own != "":
		what = _own
		f = _own_t
	var name := what if what != "" else ("both" if both else "one")
	var m := _moves(name)
	var fresh := _was == "fresh"
	var jumped := not fresh and (name != _was or f < _was_p - 0.001)
	_step_numbers(m, name, f, dt, jumped)
	var body := _at(m.gun, f) if not m.gun.is_empty() else Transform3D()
	if jumped: _body.jump(body)
	if fresh:
		_body.still()
		_body.shown = body
	moved = _body.go(body, 13.0, dt)
	_draw_up()
	_note_moments(m, name, f, jumped)
	_was = name
	_was_p = f
	_dt = dt
	_f = f
	_jumped = _jumped or jumped
	_fresh = _fresh or fresh      # (till place() has seen it)

var _dt := 0.0
var _f := 0.0
var _jumped := false
var _fresh := true

## it comes up out of the holster or off the shoulder: quick, a little too far, and back (solved, not stepped)
func _draw_up() -> void:
	var how: Array = DRAW.get(kind, DRAW.sidearm)
	var d: float = how[2]
	var w := 4.4 / _up
	var wd := w * sqrt(1.0 - d * d)
	var left := exp(-d * w * _t) * (cos(wd * _t) + d * w / wd * sin(wd * _t))
	if left > -0.0002 and left < 0.0002: left = 0.0
	drawn_at = (how[0] as Vector3) * left
	drawn_turn = Basis.from_euler((how[1] as Vector3) * left)

# ── the parts ──
## how far each part is, where there's more than one reason for it the furthest
func _step_numbers(m: Moves, name: String, f: float, dt: float, jumped: bool) -> void:
	_pulled = BowView.eased(_pulled, 1.0 if pull or _since < 0.07 else 0.0, 55.0, dt)
	var to := {}
	match kind:
		"sidearm":
			to.slide = _read(m, "slide", f, float(_m.slide_travel) * 0.8 if back and not (act in ["reload", "topup"]) else (0.013 if jam and act != "clear" else 0.0))
			to.hammer = 1.0
		"repeater": to.handle = _read(m, "handle", f, 0.0)
		"scatter":
			to.pump = _read(m, "pump", f, STUCK if jam else 0.0)
			to.gate = _read(m, "gate", f, 0.0)
		"longrifle":
			var b := Weapons.bolt_at(name, f) if name in ["open", "load", "shut", "clear"] else (Vector2.ONE if out else Vector2.ZERO)
			to.lift = b.x
			to.draw = b.y
		"revolver":
			to.crane = _read(m, "crane", f, 1.0 if out else 0.0)
			to.rod = _read(m, "rod", f, 0.0)
			_now.wrench = _read(m, "wrench", f, 0.0)
			to.hammer = _read(m, "hammer", f, 0.0 if out or jam else 1.0)
		"flintlock":
			var ready := rounds > 0 and not jam
			to.hammer = _read(m, "hammer", f, 1.0 if ready else float(_m.half) if steps > 0 else 0.0)
			to.lid = _read(m, "lid", f, 0.0 if ready or steps > 3 else 1.0)
			to.rod = _rod_from * (1.0 - smoothstep(0.0, 0.66, f)) if name == "rodback" else _read(m, "rod", f, 0.0)
			_now.elbow = _read(m, "elbow", f, 0.0)
	for k: String in to:
		if jumped and _now.has(k): _n[k] = Vector2(float(_now[k]) - float(to[k]), 0.0)
		_n[k] = BowView.eased(_n.get(k, Vector2.ZERO), 0.0, STILL, dt)
		_now[k] = float(to[k]) + (_n[k] as Vector2).x
	if kind == "sidearm":      # the shot throws the slide back and it comes home, all within its own next shot
		var t := _since
		var far := float(_m.slide_travel)
		var kicked := far * (smoothstep(0.0, 0.022, t) if t < 0.034 else 1.0 - smoothstep(0.034, 0.085, t))
		_now.slide = maxf(_now.slide, kicked) if t < 0.2 else _now.slide
		_now.hammer = 0.0 if t < 0.012 else 1.0
	elif kind == "revolver" and act == "" and not jam:
		# the hammer falls, and the thumb brings it back, and the next chamber with it
		if _since < COCK.y + 0.1: _now.hammer = 0.0 if _since < COCK.x else smoothstep(COCK.x, COCK.y, _since)
		# (it's carried with the hammer down, and cocked on the way up)
		elif _t < _up: _now.hammer = smoothstep(COCK_UP.x * _up, COCK_UP.y * _up, _t)
	elif kind == "flintlock" and _fell < 0.12:      # the flint comes down on the steel and throws it off the pan
		_now.hammer = 1.0 - smoothstep(0.0, 0.022, _fell)
		_now.lid = smoothstep(0.014, 0.040, _fell)
		_n.hammer = Vector2.ZERO
		_n.lid = Vector2.ZERO
	if kind == "revolver": _turn_cylinder(name, f, dt)

const COCK := Vector2(0.12, 0.26)
const STUCK := 0.016          # so far back the pump has gone when a shell sticks
const RACK := Vector2(0.44, 0.62)      # from when to when the pump goes back, once the hand is on it again
const COCK_UP := Vector2(0.35, 0.90)      # (in shares of the time it takes to come up)

func _read(m: Moves, part: String, f: float, otherwise: float) -> float:
	if not m.num.has(part): return otherwise
	var row: Array = m.num[part]
	if f <= float(row[0][0]): return row[0][1]
	for i in range(1, row.size()):
		if f <= float(row[i][0]): return lerpf(row[i - 1][1], row[i][1], smoothstep(row[i - 1][0], row[i][0], f))
	return row[row.size() - 1][1]

func _turn_cylinder(name: String, f: float, dt: float) -> void:
	# the next one comes round as the hammer goes back
	var stuck := jam or name == "clear"
	if _due and (_since >= COCK.x or act != "") and (not stuck or (name == "clear" and f >= WRENCH.y)):
		_due = false
		_turn += 1
	if name == "clear" and f >= WRENCH.x and f < WRENCH.y:      # ...in the hand that turns it, exactly
		_spin = Vector2(_wrench_from + float(_now.wrench), 0.0)
		return
	_wrench_from = _spin.x
	var to := float(_turn)
	if name == "load" or (name == "open" and f > 0.80) or (out and name in ["one", "both"]):
		# the next empty chamber to where the round goes in
		to = float(_turn + mini(rounds, 5)) - SPOT
		to = _spin.x + wrapf(to - _spin.x, -3.0, 3.0)
	else: to = _spin.x + wrapf(to - _spin.x, -3.0, 3.0)
	_spin = BowView.eased(_spin, to, 34.0, dt)

const PUSHED := 0.022         # so far the thumb pushes a round on, out of the fingers and into its chamber
const SPOT := 0.0             # which way round of the open cylinder a round goes in, in chambers from what was its top

## what a moving part has done to it, from the shut gun
func _part(what: String) -> Transform3D:
	match what:
		"slide", "handle", "pump": return Transform3D(Basis.IDENTITY, Vector3(0, 0, float(_now.get(what, 0.0))))
		"bolt":
			var axis: Vector3 = _g.bolt_axis
			return Transform3D(Basis.IDENTITY, axis + Vector3(0, 0, 0.078 * float(_now.draw))) * Transform3D(Basis(Vector3.BACK, 1.15 * float(_now.lift)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -axis)
		"knob": return Transform3D(Basis(Vector3.BACK, 0.45 * float(_now.lift)), _part("bolt") * (_g.bolt_knob as Vector3))
		"crane":
			var c := GunModel._v3(_m.crane)
			return Transform3D(Basis.IDENTITY, c) * Transform3D(Basis(Vector3.BACK, deg_to_rad(float(_m.crane_turn)) * float(_now.crane)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -c)
		"cylinder": return _part("crane") * _cylinder(0.0)
		"wrench":
			var c := GunModel._v3(_m.cyl_axis)
			return Transform3D(Basis.IDENTITY, c) * Transform3D(Basis(Vector3.BACK, -0.25 + deg_to_rad(60.0) * float(_now.wrench)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -c)
		"lid": return _hinged(GunModel._v3(_m.lid), deg_to_rad(float(_m.lid_turn)) * float(_now.lid))
		"steel": return Transform3D(Basis.IDENTITY, _part("lid") * STEEL)      # (the hand on it doesn't turn with it)
		"rod": return Transform3D(Basis.IDENTITY, _rod_at(float(_now.rod)))
		"rig": return _gun.affine_inverse()
	return Transform3D()

func _cylinder(turned: float) -> Transform3D:
	var c := GunModel._v3(_m.cyl_axis)
	return Transform3D(Basis(Vector3.BACK, deg_to_rad(60.0) * turned), c)

const STEEL := Vector3(0.0265, 0.088, -0.052)
## the rod on its way: 0 under the barrel, 1 drawn out before it, 2 lifted to the bore, 3 down on the ball
func _rod_at(r: float) -> Vector3:
	var up := smoothstep(1.0, 2.0, r)
	return Vector3(0.0, float(_m.rod_up) * up, -float(_m.rod_out) * clampf(r, 0.0, 1.0) - 0.012 * sin(PI * up) + float(_m.rod_in) * clampf(r - 2.0, 0.0, 1.0))

## the back of the open cylinder, where the empties come out
func cylinder_mouth() -> Vector3:
	return _part("crane") * (GunModel._v3(_m.cyl_axis) + Vector3(0, 0, -0.035))

func _hinged(at: Vector3, angle: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, angle), at) * Transform3D(Basis.IDENTITY, -at)

func _show_parts() -> void:
	var set_to := func(what: String, t: Transform3D) -> void:
		if parts.has(what): (parts[what] as Node3D).transform = t
	set_to.call("trigger", Transform3D(Basis.IDENTITY, Vector3(0, 0, float(_m.get("trigger_travel", 0.0)) * _pulled.x)))
	match kind:
		"sidearm":
			set_to.call("slide", _part("slide"))
			set_to.call("hammer", _hinged(Vector3(0, 0.034, 0.024), -deg_to_rad(float(_m.hammer_turn)) * float(_now.hammer)))
			set_to.call("att_scope", _part("slide"))
		"repeater": set_to.call("handle", _part("handle"))
		"scatter":
			set_to.call("pump", _part("pump"))
			set_to.call("gate", _hinged(Vector3(0, -0.0062, -0.0885), -0.42 * float(_now.gate)))
		"longrifle": set_to.call("bolt", _part("bolt"))
		"flintlock":
			var cock := _hinged(GunModel._v3(_m.lock), -deg_to_rad(float(_m.hammer_turn)) * float(_now.hammer))
			set_to.call("hammer", cock)
			_thumb.transform = cock * Transform3D(Basis.IDENTITY, SPUR)
			set_to.call("lid", _part("lid"))
			set_to.call("rod", _part("rod"))
		"revolver":
			var hammer := _hinged(Vector3(0, 0.030, -0.0115), -deg_to_rad(float(_m.hammer_turn)) * float(_now.hammer))
			set_to.call("hammer", hammer)
			_thumb.transform = hammer
			var crane := _part("crane")
			var now := [_spin.x, _now.crane, _now.rod, _chamber.duplicate()]
			if now == _cyl_shown: return      # (it stands still nearly always)
			_cyl_shown = now
			set_to.call("crane", crane)
			set_to.call("rod", crane * Transform3D(Basis.IDENTITY, Vector3(0, 0, float(_m.rod_travel) * float(_now.rod))))
			var c := GunModel._v3(_m.cyl_axis)
			set_to.call("cyl", crane * _cylinder(_spin.x) * Transform3D(Basis.IDENTITY, -c))
			for i in 6:
				_in[i].visible = _chamber[i] > 0
				var slid := float(_m.rod_travel) * float(_now.rod) if _chamber[i] == 2 else 0.0
				_in[i].mesh = GunModel.case_mesh() if _chamber[i] == 2 else GunModel.cartridge_mesh()
				_in[i].transform = crane * _cylinder(_spin.x - float(i)) * Transform3D(Basis.IDENTITY, Vector3(0, float(_m.chamber), float(_m.round_z) + slid))
func _show_case() -> void:
	if parts.has("case"): (parts.case as Node3D).visible = jam and not (act == "clear" and p >= float(Weapons.CLEARED.get(kind, 0.5)))
	if parts.has("case") and kind == "sidearm": (parts.case as Node3D).transform = _part("slide")

# ── the hands ──
## `gun`: where the gun is in the rig, now that it has been turned by `moved`
func place(gun: Transform3D) -> void:
	_gun = gun
	var m := _moves(_was)
	_r_shape(m)
	if _fresh or _jumped:
		_way_l = _from_here(m.l, _l, hand_l)
		_way_r = _from_here(m.r, _r, hand_r)
	var look_l := _hand(_way_l, _f)
	var look_r := _hand(_way_r, _f)
	for side: Array in [[_l, look_l], [_r, look_r]]:
		var who: Follow = side[0]
		var to: Transform3D = side[1][0]
		if _fresh:
			who.still()
			who.shown = to
		elif _jumped: who.jump(to)
		who.go(to, STILL, _dt)
	_jumped = false
	_fresh = false
	_put(hand_l, _l.shown, look_l)
	_put(hand_r, _r.shown, look_r)
	_show_parts()
	_show_case()
	if kind == "longrifle": _show_breech(_was, _f)
	else: _breech.visible = false
	_show_held(m)

## a movement begins where the hand is, and is on its way from there: nothing is left over by the time it has hold of something. (Taken up
## halfway, or with nowhere to go, what differs dies away instead)
func _from_here(keys: Array[Stand], who: Follow, hand: ViewHand) -> Array[Stand]:
	if _fresh or keys.size() < 2 or _f > 0.08: return keys
	var here := Stand.new()
	here.at = who.shown
	here.shape = "grip" if hand.shape == "cock" else hand.shape
	here.wide = hand._wide
	# what it would only pass on the way is left out if there's no time for it; and if there's none for the rest, that dies away too
	var next := 1
	while next < keys.size():
		var far := who.shown.origin.distance_to((_part(keys[next].on) * keys[next].at).origin)
		if far <= FASTEST * keys[next].t * long: break
		if keys[next].stop: return keys
		next += 1
	var way: Array[Stand] = [here]
	way.append_array(keys.slice(next))
	return way

func _put(hand: ViewHand, at: Transform3D, look: Array) -> void:
	var inv := _gun.affine_inverse()
	var shape: String = look[1]
	var elbow := ELBOW_L if hand.left else ELBOW_R
	var wrist := _gun * at.origin
	if hand.left:
		elbow += Vector3(0.10, -0.02, 0.0) * smoothstep(-0.05, 0.10, wrist.x)
	else:
		# near the middle, up to the eye, the forearm hangs down out of the view
		elbow = elbow.lerp(Vector3(0.20, -0.74, -0.02), smoothstep(0.16, 0.03, wrist.x))
	elbow.y += minf(0.0, wrist.y + 0.30)
	if hand.left and kind == "flintlock": elbow += Vector3(-0.10, 0.42, 0.0) * float(_now.elbow)      # (up, to pour)
	hand.hold(shape, at * ViewHand.unframe(shape, hand.left), inv * elbow, look[2])

func _r_shape(_moves_now: Moves) -> void:
	_thumb.visible = _cocking()

## is the thumb on the hammer?
func _cocking() -> bool:
	if kind == "flintlock": return (act == "half" and p > 0.12 and p < 0.56) or (act == "cock" and p > 0.20 and p < 0.70) or (act == "clear" and (p < 0.20 or (p > 0.77 and p < 0.94)))
	return kind == "revolver" and ((act == "" and not jam and not out and ((_since > COCK.x - 0.05 and _since < COCK.y + 0.03) or _t < _up + 0.03)) or (act == "shut" and p > 0.74 and p < 0.98))

## where the hand should be, as what, how wide
func _hand(keys: Array[Stand], f: float) -> Array:
	var i := 0
	while i < keys.size() - 2 and f > keys[i + 1].t: i += 1
	var a := keys[i]
	var b := keys[mini(i + 1, keys.size() - 1)]
	var u := clampf((f - a.t) / maxf(b.t - a.t, 0.0001), 0.0, 1.0)
	var to := _between(keys, i, u)
	# (the fingers open as they leave, and close round it at the last)
	var who := b if a.shape == b.shape or u > (0.80 if b.shape in ROUND else 0.06) else a
	var shape := who.shape
	if shape == "grip" and _cocking(): shape = "cock"
	return [to, shape, who.wide]

func _at(keys: Array[Stand], f: float) -> Transform3D:
	var i := 0
	while i < keys.size() - 2 and f > keys[i + 1].t: i += 1
	var b := keys[mini(i + 1, keys.size() - 1)]
	return _between(keys, i, clampf((f - keys[i].t) / maxf(b.t - keys[i].t, 0.0001), 0.0, 1.0))

## between key i and the next: slow out of a stop and into one, straight on through the others
func _between(keys: Array[Stand], i: int, u: float) -> Transform3D:
	var a := keys[i]
	if keys.size() == 1: return _part(a.on) * a.at
	var b := keys[i + 1]
	if a.on == b.on and a.at.is_equal_approx(b.at): return _part(a.on) * a.at
	var pa := _part(a.on) * a.at
	var pb := _part(b.on) * b.at
	var long := b.t - a.t
	var va := Vector3.ZERO
	var vb := Vector3.ZERO
	if not a.stop and i > 0: va = (pb.origin - (_part(keys[i - 1].on) * keys[i - 1].at).origin) / (b.t - keys[i - 1].t) * long
	if not b.stop and i + 2 < keys.size(): vb = ((_part(keys[i + 2].on) * keys[i + 2].at).origin - pa.origin) / (keys[i + 2].t - a.t) * long
	var u2 := u * u
	var u3 := u2 * u
	var at := pa.origin * (2.0 * u3 - 3.0 * u2 + 1.0) + va * (u3 - 2.0 * u2 + u) + pb.origin * (3.0 * u2 - 2.0 * u3) + vb * (u3 - u2)
	var turn := pa.basis.get_rotation_quaternion().slerp(pb.basis.get_rotation_quaternion(), u2 * (3.0 - 2.0 * u))
	return Transform3D(Basis(turn), at)

const FIST := Vector3(0.0, -0.01, -0.085)      # the middle of the hand, from its wrist (ViewHand.frame)

## told to the body, seen from outside: what each hand has hold of on the gun, or where it is by you
func tell(m: GunBody.Moment) -> void:
	m.kind = kind
	m.l = _l.shown * FIST
	m.r = _r.shown * FIST
	m.gripped = hand_r.shape in ["grip", "stock", "cock"]
	m.l_at = GunBody.by_body(_gun * m.l)
	m.r_at = GunBody.by_body(_gun * m.r)
	m.l_on = _on_gun(m.l)
	m.r_on = _on_gun(m.r)

func _on_gun(at: Vector3) -> float:
	var ahead := (_g.muzzle as Vector3).z * (0.6 if kind != "flintlock" else 1.1)      # (loaded from the front, and the rod still further)
	if kind == "flintlock" and float(_now.get("rod", 0.0)) > 0.02: ahead -= float(_m.rod_out)
	var near := Vector3(0.0, 0.02, clampf(at.z, ahead, 0.12))
	return 1.0 - smoothstep(0.12, 0.30, at.distance_to(near))

# ── what is in the hands ──
## moments that happen once: the old magazine let go, the empties falling out, a round in its chamber
func _note_moments(m: Moves, name: String, f: float, jumped: bool) -> void:
	var from := _was_p if name == _was and not jumped else -1.0
	var passed := func(t: float) -> bool: return from < t and f >= t and from >= 0.0
	if kind == "revolver":
		if name == "open" and passed.call(Weapons.WORK_MOMENT.revolver.open):
			for i in 6:
				if _chamber[i] == 2:
					_chamber[i] = 0
					dropped += 1
		if name == "load" and passed.call(Weapons.WORK_MOMENT.revolver.load): _chamber[posmod(_turn + rounds - 1, 6)] = 1
	if kind in ["sidearm", "repeater"]:
		var had := _mag_in
		_mag_in = not (f >= m.old.x and f < m.held.y) if name in ["reload", "topup"] else not out
		if had and not _mag_in and name == "reload" and kind == "sidearm" and passed.call(m.old.x): _let_fall(Transform3D(), Vector3(-0.05, -0.55, 0.02))
		if name == "reload" and kind == "repeater" and passed.call(m.old.y): _let_fall(_mag_with_hand(), Vector3(-0.9, -0.7, 0.25))

func _let_fall(at: Transform3D, v: Vector3) -> void:
	if not parts.has("mag"): return
	_fall.mesh = (parts.mag as MeshInstance3D).mesh
	_fall_at = _gun * at
	_fall_v = v
	_fall_t = 0.0

## the long rifle's open breech: the shot case comes back with the bolt till it's thrown out; the round on top lies there till the bolt takes it
func _show_breech(name: String, f: float) -> void:
	var back := float(_now.draw)
	var spent: bool = (name == "open" and shot_in) or (name == "clear" and f < float(Weapons.CLEARED.longrifle))
	var lies: bool = not spent and out and rounds > 0 and back > 0.30 and not (name == "open" and f < float(Weapons.WORK_MOMENT.longrifle.open))
	_breech.visible = lies or (spent and back > 0.12)
	if not _breech.visible: return
	_breech.mesh = GunModel.spent_mesh() if spent else GunModel.round_mesh()
	_breech.position = Vector3(0.0085, 0.0485, -0.140 + 0.078 * back) if spent else Vector3(0.0085, 0.0475, -0.074 - 0.050 * (1.0 - back))

func _show_held(m: Moves) -> void:
	_round.visible = false
	_with = false
	if kind in ["sidearm", "repeater"]:
		var in_hand := _own == "stow" and _was == "stow" and _f < 0.45
		if _was in ["reload", "topup"]: in_hand = (_f >= m.old.x and _f < m.old.y) or (_f >= m.held.x and _f < m.held.y)
		_with = in_hand
		var at := _mag_with_hand() if in_hand else Transform3D()
		for what: String in ["mag", "att_mag", "mag_round"]:
			if parts.has(what):
				(parts[what] as Node3D).transform = at
				(parts[what] as Node3D).visible = in_hand or _mag_in
	elif kind == "flintlock": _show_powder(m)
	elif _was == "load":
		_round.visible = _f >= m.held.x and _f < m.held.y
		if _round.visible:
			var hand := hand_l if kind == "scatter" else hand_r
			# (between the tips of the fingers, and in line with where it's going by the time it gets there)
			var at := hand.palm.transform * Transform3D(Basis.IDENTITY, TIP[kind])
			var line := Quaternion.IDENTITY
			var straight := 1.0 if kind == "revolver" else smoothstep(0.40, 0.62, _f)
			_round.transform = Transform3D(Basis(at.basis.get_rotation_quaternion().slerp(line, straight)), at.origin)
			if kind == "revolver": _round.position.z -= PUSHED * smoothstep(0.52, 0.70, _f)
	_fall.visible = _fall_t < 0.6
	if _fall.visible:
		var t := _fall_t
		var spin := Basis.from_euler(Vector3(2.2, 0.6, 3.0 if kind == "repeater" else 0.7) * t)
		var c := Vector3(0, -0.07, 0) if kind == "sidearm" else Vector3(0, -0.09, -0.14)
		var fell := _fall_v * t + Vector3(0, -4.9 * t * t, 0)
		_fall.transform = _gun.affine_inverse() * Transform3D(Basis.IDENTITY, fell) * _fall_at * Transform3D(Basis.IDENTITY, c) * Transform3D(spin, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -c)

## the horn, what pours out of it, the ball
func _show_powder(m: Moves) -> void:
	_horn.visible = _was == "powder" or (_was == "half" and _f > 0.72)
	if _horn.visible: _horn.transform = hand_l.palm.transform
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	if _was == "powder" and _f > 0.38 and _f < 0.68:
		from = hand_l.palm.transform * HORN_TIP
		to = (_g.muzzle as Vector3) + Vector3(0, 0, 0.004)
	elif (_was == "prime" and _f > 0.58 and _f < 0.70) or (_was == "clear" and _f > 0.48 and _f < 0.62):
		from = hand_l.palm.transform * (TIP.flintlock as Vector3)
		to = GunModel._v3(_m.pan)
	_pour.visible = from != to
	if _pour.visible:
		var down := to - from
		var aside := Vector3.RIGHT if absf(down.normalized().x) < 0.9 else Vector3.UP
		_pour.transform = Transform3D(Basis.looking_at(down, aside) * Basis.from_scale(Vector3(1, 1, down.length())), from)
	_round.visible = _was == "ram" and _f < m.held.y
	if _round.visible: _round.transform = Transform3D(Basis.IDENTITY, hand_l.palm.transform * (TIP.flintlock as Vector3))

func _mag_with_hand() -> Transform3D:
	return hand_l.palm.transform * _foot().affine_inverse()

## the middle of the magazine's underside, the magazine standing on it
func _foot() -> Transform3D:
	var longer := 0.078 if parts.has("att_mag") else 0.0
	if kind == "sidearm":
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(-8))
		return Transform3D(tilt, Vector3(0, -0.110, -0.0035) + tilt * Vector3(0, -0.011 - longer, 0.0))
	var lean := Basis(Vector3.RIGHT, deg_to_rad(12))
	return Transform3D(lean, Vector3(0, -0.166, -0.136) + lean * Vector3(0, -0.010 - longer, 0.0))

# ── the movements themselves ──
func _key(t: float, left: bool, shape: String, at: Transform3D, on := "", stop := true, wide := 0.0) -> Stand:
	var k := Stand.new()
	k.t = t
	k.shape = shape
	k.at = at * ViewHand.frame(shape, left)
	k.on = on
	k.stop = stop
	k.wide = wide
	return k

## the left hand open, on its way round the gun from one hold to the next: `at`: how far from where it holds a pistol
func _open_l(t: float, at: Vector3, roll := 0.2) -> Stand:
	return _key(t, true, "loose", _to(at, Vector3(0.1, 0.15, roll)), "", false)

func _turned(t: float, at: Vector3, turn: Vector3, stop := true) -> Stand:
	var k := Stand.new()
	k.t = t
	k.at = Transform3D(Basis.from_euler(turn), at)
	k.stop = stop
	return k

static func _to(at: Vector3, turn := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(turn), at)

## the left hand's place while nothing happens
func _rest_l(t: float) -> Stand:
	if parts.has("att_grip"):
		var f: Vector3 = _g.fore if _g.fore != null else Vector3(0, 0, -0.12)
		return _key(t, true, "hold", _to(Vector3(f.x, _low() - 0.050, f.z)), "pump" if kind == "scatter" else "")
	match kind:
		"repeater": return _key(t, true, "fore", _to(Vector3(0, -0.012, -0.345)), "", true, 0.031)
		"scatter": return _key(t, true, "fore", _to(Vector3(0, -0.016, -0.372)), "pump", true, 0.0275)
		"longrifle": return _key(t, true, "fore", _to(Vector3(0, -0.024, -0.505)), "", true, 0.0195)
	return _key(t, true, "support", Transform3D())

func _low() -> float:
	return minf((_g.fore as Vector3).y - 0.004, GunModel._pump_bottom(_m)) if _g.fore != null else -0.01

func _rest_r(t: float) -> Stand:
	return _key(t, false, "stock" if kind in ["scatter", "longrifle"] else "grip", Transform3D())

func _away_l(t: float) -> Stand:
	return _key(t, true, "mag", _to(AWAY_L, Vector3(0.6, -0.3, 0.3)), "rig")

func _moves(name: String) -> Moves:
	if _acts.has(name): return _acts[name]
	var m := Moves.new()
	m.r = [_rest_r(0.0)]
	match name:
		"both": m.l = [_rest_l(0.0)]
		"one": m.l = [_away_l(0.0)]
		"back": m.l = [_open_l(0.0, Vector3(-0.03, -0.06, -0.14), 0.4), _open_l(0.45, Vector3(-0.055, -0.070, -0.26), 0.7), _rest_l(0.92), _rest_l(1.0)]
		"stow": m.l = [_key(0.0, true, "mag", _to(Vector3(-0.10, -0.40, -0.30), Vector3(0.3, -0.3, 0.2)), "rig"), _belt_l(0.45), _rest_l(1.0) if both else _away_l(1.0)]
		_:
			if has_method("_" + kind + "_" + name): call("_" + kind + "_" + name, m)
			else: push_error("no %s for the %s" % [name, kind])
	if m.l.is_empty(): m.l = [_rest_l(0.0)]
	if name != "stow": _acts[name] = m
	return m

func _belt_l(t: float) -> Stand:
	return _key(t, true, "clip" if kind == "repeater" else "mag", _to(BELT_L, Vector3(0.35, -0.35, 0.25)), "rig")

## a key for the hand under the magazine, that far out along it and turned
func _under(t: float, down: float, stop := true, turn := 0.0, about := Vector3.ZERO, aside := Vector3.ZERO) -> Stand:
	var foot := _foot()
	var at := Transform3D(Basis.IDENTITY, -foot.basis.y * down + aside) * foot
	if turn != 0.0: at = Transform3D(Basis.IDENTITY, -foot.basis.y * down + aside) * _hinged(about, turn) * foot
	return _key(t, true, "clip" if kind == "repeater" else "mag", at, "", stop)

# THE SIDEARM. Empty: the magazine drops out of it by itself while the hand is already on its way for the next; pushed home with the heel of
# the hand; then over the top, and the slide pulled off its catch and let go. With a round in it the old one is taken out and kept
func _sidearm_reload(m: Moves) -> void:
	_sidearm_topup(m)
	m.old = Vector2(0.20, 0.20)
	var on := _to(Vector3(0, 0.076, 0.004))
	m.l = [_rest_l(0.0), _open_l(0.05, Vector3(-0.030, -0.015, 0.01)), _open_l(0.20, Vector3(-0.100, -0.130, 0.03), 0.4), _belt_l(0.41),
		_under(0.605, 0.085, false, 0.0, Vector3.ZERO, Vector3(-0.004, -0.004, 0.004)), _under(0.68, 0.0), _under(0.715, -0.0),
		_open_l(0.738, Vector3(-0.070, -0.010, 0.02), 0.0), _key(0.775, true, "rack", _to(Vector3(-0.060, 0.115, 0.050), Vector3(0, 0, 0.30)), "", false),
		_key(0.805, true, "rack", on, "slide"), _key(0.88, true, "rack", on, "slide"),
		_key(0.915, true, "rack", _to(Vector3(-0.030, 0.115, 0.080), Vector3(0.15, 0.1, 0.2)), "", false), _open_l(0.962, Vector3(-0.045, 0.010, 0.02)), _rest_l(1.0)]
	m.num.slide = [[0.0, 0.036], [0.81, 0.036], [0.865, 0.045], [0.88, 0.045], [0.897, 0.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.13, Vector3(-0.065, 0.135, -0.050), Vector3(0.30, 0.10, -0.50)),
		_turned(0.20, Vector3(-0.070, 0.150, -0.050), Vector3(0.36, 0.12, -0.42)), _turned(0.33, Vector3(-0.075, 0.130, -0.050), Vector3(0.24, 0.14, -0.55)),
		_turned(0.60, Vector3(-0.080, 0.132, -0.050), Vector3(0.26, 0.14, -0.58)), _turned(0.68, Vector3(-0.078, 0.152, -0.055), Vector3(0.30, 0.13, -0.55)),
		_turned(0.74, Vector3(-0.075, 0.126, -0.050), Vector3(0.18, -0.10, -0.15)), _turned(0.81, Vector3(-0.070, 0.122, -0.050), Vector3(0.10, -0.85, 0.10)),
		_turned(0.875, Vector3(-0.068, 0.126, -0.025), Vector3(0.14, -0.90, 0.12)), _turned(0.91, Vector3(-0.058, 0.112, -0.074), Vector3(-0.02, -0.78, 0.06)),
		_turned(1.0, Vector3.ZERO, Vector3.ZERO)]

func _sidearm_topup(m: Moves) -> void:
	m.old = Vector2(0.125, 0.41)
	m.held = Vector2(0.41, 0.68)
	m.l = [_rest_l(0.0), _open_l(0.045, Vector3(-0.070, -0.075, 0.02)), _under(0.085, 0.045, false), _under(0.125, 0.0), _under(0.215, 0.10, false, 0.0, Vector3.ZERO, Vector3(-0.012, 0, 0.01)), _belt_l(0.41),
		_under(0.605, 0.085, false, 0.0, Vector3.ZERO, Vector3(-0.004, -0.004, 0.004)), _under(0.68, 0.0), _under(0.73, 0.0), _under(0.80, 0.055, false, 0.0, Vector3.ZERO, Vector3(-0.015, 0, 0)), _open_l(0.90, Vector3(-0.045, -0.030, 0.02)), _rest_l(1.0)]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.14, Vector3(-0.065, 0.130, -0.050), Vector3(0.24, 0.10, -0.50)),
		_turned(0.21, Vector3(-0.072, 0.118, -0.050), Vector3(0.20, 0.12, -0.52)), _turned(0.60, Vector3(-0.080, 0.132, -0.050), Vector3(0.26, 0.14, -0.58)),
		_turned(0.68, Vector3(-0.078, 0.152, -0.055), Vector3(0.30, 0.13, -0.55)), _turned(0.76, Vector3(-0.065, 0.126, -0.050), Vector3(0.20, 0.10, -0.42)),
		_turned(1.0, Vector3.ZERO, Vector3.ZERO)]

# a stuck case: over the top, the slide pulled hard, and it flies
func _sidearm_clear(m: Moves) -> void:
	var on := _to(Vector3(0, 0.076, 0.004))
	m.l = [_rest_l(0.0), _open_l(0.07, Vector3(-0.045, 0.010, 0.01)), _key(0.20, true, "rack", _to(Vector3(-0.060, 0.135, 0.050), Vector3(0, 0, 0.30)), "", false), _key(0.31, true, "rack", on, "slide"),
		_key(0.60, true, "rack", on, "slide"), _key(0.71, true, "rack", _to(Vector3(-0.035, 0.120, 0.080), Vector3(0.15, 0.1, 0.2)), "", false), _open_l(0.88, Vector3(-0.045, 0.015, 0.02)), _rest_l(1.0)]
	m.num.slide = [[0.0, 0.013], [0.33, 0.013], [0.50, 0.045], [0.60, 0.045], [0.635, 0.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.30, Vector3(-0.060, 0.095, -0.04), Vector3(0.10, -0.75, 0.16)),
		_turned(0.50, Vector3(-0.062, 0.100, -0.010), Vector3(0.18, -0.82, 0.22)), _turned(0.62, Vector3(-0.060, 0.085, -0.05), Vector3(0.0, -0.66, 0.12)),
		_turned(1.0, Vector3.ZERO, Vector3.ZERO)]

# THE REPEATER. The magazine is hooked on by its front edge and rocked: out forward, and empty it's thrown aside; the new one hooked in and
# rocked back till it catches. Then the handle at the back of the receiver
const LIP := Vector3(0, 0.0, -0.172)
func _repeater_reload(m: Moves) -> void:
	_repeater_topup(m)
	m.old = Vector2(0.12, 0.262)
	m.l = [_rest_l(0.0), _open_l(0.045, Vector3(-0.020, -0.050, -0.27), 0.9), _under(0.12, 0.0), _under(0.20, 0.002, true, 0.42, LIP), _under(0.262, 0.10, false, 0.55, LIP, Vector3(-0.10, 0, 0.0)), _belt_l(0.42),
		_under(0.575, 0.045, false, 0.50, LIP), _under(0.625, 0.0, true, 0.38, LIP), _under(0.68, 0.0), _under(0.715, 0.0),
		_open_l(0.738, Vector3(-0.060, 0.010, -0.01)), _key(0.775, true, "rack", _to(Vector3(-0.080, 0.115, 0.13), Vector3(0, 0, 0.35)), "", false),
		_key(0.81, true, "rack", _handle(), "handle"), _key(0.88, true, "rack", _handle(), "handle"),
		_key(0.915, true, "rack", _to(Vector3(-0.07, 0.115, 0.09), Vector3(0.1, 0.2, 0.3)), "", false), _open_l(0.962, Vector3(-0.045, 0.020, -0.20), 0.5), _rest_l(1.0)]
	m.num.handle = [[0.0, 0.0], [0.812, 0.0], [0.872, float(_m.handle_travel)], [0.88, float(_m.handle_travel)], [0.902, 0.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.12, Vector3(-0.040, 0.065, 0.030), Vector3(0.20, 0.05, -0.42)),
		_turned(0.20, Vector3(-0.048, 0.056, 0.035), Vector3(0.12, 0.07, -0.50)), _turned(0.28, Vector3(-0.040, 0.082, 0.030), Vector3(0.28, 0.05, -0.36)),
		_turned(0.58, Vector3(-0.046, 0.076, 0.030), Vector3(0.26, 0.07, -0.44)), _turned(0.625, Vector3(-0.046, 0.084, 0.030), Vector3(0.30, 0.07, -0.44)),
		_turned(0.68, Vector3(-0.044, 0.094, 0.045), Vector3(0.38, 0.06, -0.40)), _turned(0.74, Vector3(-0.080, 0.060, -0.070), Vector3(0.12, 0.12, -0.05)),
		_turned(0.81, Vector3(-0.070, 0.050, -0.120), Vector3(0.0, 0.10, 0.10)), _turned(0.875, Vector3(-0.068, 0.054, -0.088), Vector3(0.06, 0.10, 0.14)),
		_turned(0.915, Vector3(-0.056, 0.042, -0.135), Vector3(-0.035, 0.06, 0.04)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]

func _handle() -> Transform3D:
	return _to(Vector3(0, 0.074, 0.147))

func _repeater_topup(m: Moves) -> void:
	m.old = Vector2(0.12, 0.42)
	m.held = Vector2(0.42, 0.68)
	m.l = [_rest_l(0.0), _open_l(0.045, Vector3(-0.020, -0.050, -0.27), 0.9), _under(0.12, 0.0), _under(0.20, 0.002, true, 0.42, LIP), _under(0.275, 0.11, false, 0.35, LIP, Vector3(-0.03, 0, 0.03)), _belt_l(0.42),
		_under(0.575, 0.045, false, 0.50, LIP), _under(0.625, 0.0, true, 0.38, LIP), _under(0.68, 0.0), _under(0.75, 0.0), _open_l(0.86, Vector3(-0.040, -0.075, -0.20), 0.6), _rest_l(1.0)]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.12, Vector3(-0.040, 0.065, 0.030), Vector3(0.20, 0.05, -0.42)),
		_turned(0.20, Vector3(-0.048, 0.056, 0.035), Vector3(0.12, 0.07, -0.50)), _turned(0.32, Vector3(-0.044, 0.078, 0.030), Vector3(0.25, 0.06, -0.40)),
		_turned(0.58, Vector3(-0.046, 0.076, 0.030), Vector3(0.26, 0.07, -0.44)), _turned(0.625, Vector3(-0.046, 0.084, 0.030), Vector3(0.30, 0.07, -0.44)),
		_turned(0.68, Vector3(-0.044, 0.094, 0.045), Vector3(0.38, 0.06, -0.40)), _turned(0.77, Vector3(-0.050, 0.040, 0.02), Vector3(0.16, 0.12, -0.24)),
		_turned(1.0, Vector3.ZERO, Vector3.ZERO)]

func _repeater_clear(m: Moves) -> void:
	m.l = [_rest_l(0.0), _open_l(0.075, Vector3(-0.040, 0.000, -0.27), 0.5), _key(0.23, true, "rack", _to(Vector3(-0.095, 0.105, 0.04), Vector3(0, 0, 0.4)), "", false), _key(0.34, true, "rack", _handle(), "handle"),
		_key(0.56, true, "rack", _handle(), "handle"), _key(0.68, true, "rack", _to(Vector3(-0.085, 0.115, 0.07), Vector3(0.1, 0.2, 0.35)), "", false), _open_l(0.86, Vector3(-0.045, 0.020, -0.20), 0.5), _rest_l(1.0)]
	var far := float(_m.handle_travel)
	m.num.handle = [[0.0, 0.0], [0.345, 0.0], [0.50, far], [0.56, far], [0.60, 0.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.32, Vector3(-0.065, 0.055, -0.120), Vector3(0.02, 0.10, 0.35)),
		_turned(0.50, Vector3(-0.065, 0.060, -0.085), Vector3(0.10, 0.11, 0.42)), _turned(0.62, Vector3(-0.056, 0.044, -0.130), Vector3(-0.03, 0.08, 0.22)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]

# THE SCATTERGUN: pumped after every shot, and a shell at a time into the underside, thumbed forward
func _scatter_pump(m: Moves) -> void:
	# (the shot has thrown it up; hauled back against that, a stop at the back, and slammed home: the gun goes with it and settles)
	m.num.pump = [[0.0, 0.0], [0.20, 0.0], [0.50, 0.09], [0.55, 0.09], [0.80, 0.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.20, Vector3(0.002, 0.004, -0.004), Vector3(0.015, 0.0, 0.01)), _turned(0.51, Vector3(0.006, 0.014, 0.034), Vector3(0.115, 0.03, -0.11)),
		_turned(0.57, Vector3(0.006, 0.013, 0.031), Vector3(0.105, 0.03, -0.10)), _turned(0.80, Vector3(-0.002, -0.009, -0.026), Vector3(-0.055, -0.01, 0.035)), _turned(0.91, Vector3(0.0, 0.003, 0.004), Vector3(0.012, 0.0, -0.008)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]

# after loading an empty one: the hand is back on the pump, and one is brought up into the barrel, muzzle high
func _scatter_rack(m: Moves) -> void:
	m.l = [_open_l(0.0, Vector3(-0.03, -0.06, -0.14), 0.4), _open_l(0.20, Vector3(-0.055, -0.070, -0.26), 0.7), _rest_l(0.40), _rest_l(1.0)]
	m.num.pump = [[0.0, 0.0], [RACK.x, 0.0], [RACK.y, 0.09], [RACK.y + 0.04, 0.09], [0.84, 0.0]]
	m.gun = [_turned(0.0, Vector3(-0.05, 0.085, -0.03), Vector3(0.20, 0.10, -0.55)), _turned(0.40, Vector3(-0.045, 0.060, -0.02), Vector3(0.20, 0.08, 0.10)), _turned(RACK.y, Vector3(-0.040, 0.062, 0.020), Vector3(0.31, 0.10, 0.02)),
		_turned(RACK.y + 0.04, Vector3(-0.040, 0.061, 0.018), Vector3(0.30, 0.10, 0.02)), _turned(0.84, Vector3(-0.030, 0.030, -0.034), Vector3(0.05, 0.05, 0.12)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]

# a stuck shell: turned over, a tug that does nothing, then the whole weight on it
func _scatter_clear(m: Moves) -> void:
	m.num.pump = [[0.0, STUCK], [0.22, STUCK], [0.28, STUCK + 0.008], [0.34, STUCK], [0.46, STUCK], [0.60, 0.09], [0.68, 0.09], [0.86, 0.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.20, Vector3(-0.03, 0.030, -0.02), Vector3(0.06, 0.12, 0.40)), _turned(0.28, Vector3(-0.03, 0.036, 0.012), Vector3(0.13, 0.13, 0.44)),
		_turned(0.42, Vector3(-0.03, 0.026, -0.034), Vector3(0.02, 0.12, 0.38)), _turned(0.60, Vector3(-0.03, 0.050, 0.055), Vector3(0.24, 0.16, 0.50)), _turned(0.68, Vector3(-0.03, 0.046, 0.045), Vector3(0.21, 0.15, 0.48)),
		_turned(0.86, Vector3(-0.02, 0.010, -0.030), Vector3(-0.05, 0.05, 0.16)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]

func _scatter_load(m: Moves) -> void:
	m.held = Vector2(0.42, 0.93)
	m.num.gate = [[0.0, 1.0], [0.07, 0.0], [0.78, 0.0], [0.92, 1.0], [1.0, 1.0]]
	var turn := Vector3(0.20, 0.10, -0.55)
	var to := func(at: Vector3) -> Transform3D: return _fingers(true, at, turn, Vector3(-0.47, -0.62, 0.62), Vector3(-0.88, 0.33, -0.33))
	m.l = [_key(0.0, true, "pinch", to.call(Vector3(0, -0.010, -0.140))), _key(0.10, true, "pinch", to.call(Vector3(-0.010, -0.050, -0.105)), "", false),
		_key(0.42, true, "pinch", _to(BELT_L + Vector3(0.05, 0.10, -0.04), Vector3(0.5, -0.4, 0.2)), "rig"),
		_key(0.76, true, "pinch", to.call(Vector3(-0.002, -0.034, -0.105)), "", false), _key(1.0, true, "pinch", to.call(Vector3(0, -0.010, -0.140)))]
	var a := Vector3(-0.05, 0.085, -0.03)
	m.gun = [_turned(0.0, a + Vector3(0.002, 0.016, -0.006), turn + Vector3(0.055, 0, 0.02)), _turned(0.45, a, turn), _turned(0.80, a + Vector3(0, -0.006, 0), turn - Vector3(0.03, 0, 0.03)), _turned(1.0, a + Vector3(0.002, 0.016, -0.006), turn + Vector3(0.055, 0, 0.02))]

# THE LONG RIFLE: the bolt up and back, rounds pressed down into it one by one, and the bolt home (Weapons.bolt_at)
const PORT := Vector3(0.004, 0.045, -0.075)
# a round's middle, from that of the fingers and thumb that hold it by their tips
const TIP := {"flintlock": Vector3(0, 0, -0.016), "revolver": Vector3(0, 0, -0.036), "longrifle": Vector3(0, 0, -0.045), "scatter": Vector3(0, 0, -0.036)}
func _bolt_gun(m: Moves, far: float, name: String) -> void:
	if name == "open":
		m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.16, Vector3(-0.004, -0.003, -0.004) * far, Vector3(-0.012, 0.01, -0.03) * far), _turned(0.42, Vector3(-0.022, 0.012, -0.016) * far, Vector3(0.0, 0.03, 0.19) * far),
			_turned(0.82, Vector3(-0.024, 0.019, 0.020) * far, Vector3(0.080, 0.045, 0.12) * far), _turned(0.92, Vector3(-0.022, 0.010, -0.003) * far, Vector3(0.022, 0.03, 0.14) * far), _turned(1.0, Vector3(-0.022, 0.012, 0.0) * far, Vector3(0.03, 0.03, 0.13) * far)]
	else:
		m.gun = [_turned(0.0, Vector3(-0.022, 0.012, 0.0) * far, Vector3(0.03, 0.03, 0.13) * far), _turned(0.21, Vector3(-0.022, 0.014, 0.004) * far, Vector3(0.04, 0.03, 0.13) * far), _turned(0.58, Vector3(-0.018, 0.006, -0.030) * far, Vector3(-0.035, 0.02, 0.12) * far),
			_turned(0.80, Vector3(-0.004, -0.006, -0.004) * far, Vector3(-0.008, 0.0, -0.075) * far), _turned(0.91, Vector3(0.0, 0.002, 0.002) * far, Vector3(0.006, 0.0, 0.015) * far), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]

func _longrifle_open(m: Moves) -> void:
	m.r = [_rest_r(0.0), _key(0.07, false, "knob", _to(Vector3(0.050, 0.020, 0.050)), "knob", false), _key(0.16, false, "knob", Transform3D(), "knob"), _key(1.0, false, "knob", Transform3D(), "knob")]
	_bolt_gun(m, 1.0, "open")

# a stuck case: the bolt comes up, a tug, it won't; the hand sets itself anew and hauls it out
func _longrifle_clear(m: Moves) -> void:
	m.r = [_rest_r(0.0), _key(0.05, false, "knob", _to(Vector3(0.050, 0.020, 0.050)), "knob", false), _key(0.10, false, "knob", Transform3D(), "knob"), _key(1.0, false, "knob", Transform3D(), "knob")]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.20, Vector3(-0.03, 0.020, -0.02), Vector3(0.0, 0.05, 0.22)), _turned(0.27, Vector3(-0.03, 0.026, 0.020), Vector3(0.08, 0.07, 0.17)),
		_turned(0.42, Vector3(-0.035, 0.018, -0.030), Vector3(-0.02, 0.05, 0.27)), _turned(0.64, Vector3(-0.030, 0.034, 0.045), Vector3(0.15, 0.09, 0.14)), _turned(0.80, Vector3(-0.022, 0.010, -0.004), Vector3(0.02, 0.03, 0.14)),
		_turned(1.0, Vector3(-0.022, 0.012, 0.0), Vector3(0.03, 0.03, 0.13))]

func _longrifle_shut(m: Moves) -> void:
	m.r = [_key(0.0, false, "knob", _to(Vector3(0.010, 0.010, 0.020)), "knob"), _key(0.20, false, "knob", Transform3D(), "knob"), _key(0.80, false, "knob", Transform3D(), "knob"), _key(0.90, false, "knob", _to(Vector3(0.050, 0.020, 0.055)), "knob", false), _rest_r(1.0)]
	_bolt_gun(m, 1.0, "shut")

func _longrifle_load(m: Moves) -> void:
	m.held = Vector2(0.29, 0.76)
	var turn := Vector3(0.10, 0.10, 0.36)
	var to := func(at: Vector3) -> Transform3D: return _fingers(false, at, turn, Vector3(0.79, 0.06, 0.61), Vector3(-0.30, 0.90, 0.31))
	var over := PORT + Vector3(0.022, 0.040, 0.012)
	m.r = [_key(0.0, false, "pinch", to.call(over)), _key(0.09, false, "pinch", to.call(over + Vector3(0.070, 0.020, 0.030)), "", false), _key(0.29, false, "pinch", _to(POUCH_R, Vector3(-0.3, 0.2, -0.3)), "rig"), _key(0.50, false, "pinch", to.call(over + Vector3(0.060, 0.015, 0.025)), "", false), _key(0.60, false, "pinch", to.call(PORT + Vector3(0.002, 0.016, 0.004)), "", false),
		_key(0.72, false, "pinch", to.call(PORT)), _key(0.77, false, "pinch", to.call(PORT)), _key(1.0, false, "pinch", to.call(over))]
	var a := Vector3(-0.085, 0.045, -0.05)
	m.gun = [_turned(0.0, a, turn), _turned(0.55, a + Vector3(0, 0.004, 0), turn + Vector3(0.01, 0, 0.02)), _turned(0.73, a + Vector3(0, -0.012, 0), turn - Vector3(0.03, 0, 0)), _turned(1.0, a, turn)]

# THE REVOLVER. The left hand comes under it and pushes the cylinder out, the muzzle goes up and the rod throws out the empties (what is
# unshot stays), the muzzle down, and the right hand puts rounds in where one is missing. Then it's swung shut, and the thumb cocks it
## two fingers and the thumb with a round between their tips at `at`, while the gun is held turned so: where the forearm comes from, and where
## the back of the hand looks, are the rig's
func _fingers(left: bool, at: Vector3, turn: Vector3, from: Vector3, looks: Vector3) -> Transform3D:
	var z := from.normalized()
	var y := looks.slide(z).normalized()
	var b := Basis.from_euler(turn).inverse() * Basis(y.cross(z), y, z) * ViewHand.frame("pinch", left).basis.inverse()
	return Transform3D(b, at - b * (TIP[kind] as Vector3))

## where a round goes in, on the open cylinder, `far` metres behind it; the hand comes to it from the right and from below
func _loading(far: float, aside := Vector3.ZERO) -> Transform3D:
	var c := GunModel._v3(_m.crane)
	var turn := Basis(Vector3.BACK, deg_to_rad(float(_m.crane_turn)))
	var at := c + turn * (GunModel._v3(_m.cyl_axis) - c) + turn * Basis(Vector3.BACK, deg_to_rad(-60.0 * SPOT)) * Vector3(0, float(_m.chamber), 0)
	at.z = float(_m.round_z) + far
	return _fingers(false, at + aside, LOAD_TURN, LOAD_FROM, LOAD_BACK)

const LOAD_TURN := Vector3(-0.70, 0.30, 0.30)    # how the gun is held to load it
const LOAD_FROM := Vector3(0.42, -0.45, 0.78)    # where the forearm comes from, and the back of the hand looks (in the rig)
const LOAD_BACK := Vector3(-0.55, 0.56, 0.62)

## so far back the way the hand came
func _back_off(far: float) -> Vector3:
	return Basis.from_euler(LOAD_TURN).inverse() * LOAD_FROM * far

func _hover_r(t: float) -> Stand:
	return _key(t, false, "pinch", _loading(0.055, _back_off(0.095)))

func _revolver_open(m: Moves) -> void:
	m.l = [_rest_l(0.0), _open_l(0.20, Vector3(-0.040, -0.040, -0.04), 0.6), _key(0.30, true, "cradle", _to(Vector3(-0.004, -0.004, 0.004))), _key(1.0, true, "cradle", _to(Vector3(-0.004, -0.004, 0.004)))]
	m.r = [_rest_r(0.0), _rest_r(0.40), _key(0.49, false, "loose", _to(Vector3(0.035, -0.010, 0.030), Vector3(0, 0.2, 0)), "", false), _key(0.80, false, "pinch", _to(BELT_R, Vector3(-0.3, 0.2, -0.3)), "rig"), _hover_r(1.0)]
	m.num.crane = [[0.0, 0.0], [0.26, 0.0], [0.46, 1.0]]
	m.num.rod = [[0.0, 0.0], [0.50, 0.0], [0.60, 1.0], [0.66, 1.0], [0.80, 0.0]]
	m.num.hammer = [[0.0, 1.0], [0.05, 1.0], [0.18, 0.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.28, Vector3(-0.12, 0.045, 0.02), Vector3(0.25, 0.10, 0.30)), _turned(0.50, Vector3(-0.15, 0.030, 0.00), Vector3(1.00, 0.10, 0.20)),
		_turned(0.60, Vector3(-0.15, 0.012, 0.00), Vector3(1.10, 0.10, 0.15)), _turned(0.68, Vector3(-0.15, 0.030, 0.0), Vector3(0.98, 0.10, 0.15)), _load_way(1.0)]

func _load_way(t: float, down := 0.0) -> Stand:
	return _turned(t, Vector3(-0.150, 0.095 - down, -0.075), LOAD_TURN - Vector3(down * 2.0, 0, 0))

func _revolver_load(m: Moves) -> void:
	m.held = Vector2(0.0, 0.70)
	m.l = [_key(0.0, true, "cradle", _to(Vector3(-0.004, -0.004, 0.004)))]
	m.r = [_hover_r(0.0), _key(0.42, false, "pinch", _loading(0.036), "", false), _key(0.70, false, "pinch", _loading(PUSHED)), _hover_r(1.0)]
	m.num.crane = [[0.0, 1.0]]
	m.num.hammer = [[0.0, 0.0]]
	m.gun = [_load_way(0.0), _load_way(0.45), _load_way(0.70, 0.006), _load_way(1.0)]

func _revolver_shut(m: Moves) -> void:
	m.l = [_key(0.0, true, "cradle", _to(Vector3(-0.004, -0.004, 0.004))), _key(0.60, true, "cradle", _to(Vector3(-0.004, -0.004, 0.004))), _open_l(0.72, Vector3(-0.055, -0.040, -0.02), 0.6), _away_l(1.0)]
	m.r = [_hover_r(0.0), _key(0.10, false, "pinch", _loading(0.060, _back_off(0.120)), "", false), _key(0.24, false, "loose", _to(Vector3(0.055, -0.060, 0.050), Vector3(0, 0.1, 0)), "", false), _rest_r(0.38), _rest_r(1.0)]
	m.num.crane = [[0.0, 1.0], [0.36, 1.0], [0.55, 0.0]]
	m.num.hammer = [[0.0, 0.0], [0.78, 0.0], [0.95, 1.0]]
	m.gun = [_load_way(0.0), _turned(0.38, Vector3(-0.15, 0.050, 0.0), Vector3(0.05, 0.12, 0.15)), _turned(0.55, Vector3(-0.12, 0.045, 0.0), Vector3(0.12, 0.06, -0.28)), _turned(0.72, Vector3(-0.06, 0.02, 0.0), Vector3(-0.05, 0.02, 0.05)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]

# a case that has swollen fast: the hand takes the cylinder and wrenches it round
func _revolver_clear(m: Moves) -> void:
	var c := GunModel._v3(_m.cyl_axis)
	var over := _to(Vector3(0, c.y + 0.036, -0.082))
	m.l = [_rest_l(0.0), _key(0.20, true, "rack", _to(Vector3(-0.060, 0.150, -0.060), Vector3(0, 0, 0.3)), "", false), _key(WRENCH.x, true, "rack", over, "wrench"), _key(WRENCH.y, true, "rack", over, "wrench"),
		_key(0.64, true, "rack", _to(Vector3(-0.090, 0.130, -0.060), Vector3(0, 0, 0.9)), "", false), _away_l(1.0)]
	m.num.hammer = [[0.0, 0.0], [0.70, 0.0], [0.90, 1.0]]
	m.num.wrench = [[WRENCH.x, 0.0], [WRENCH.y, 1.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.30, Vector3(-0.08, 0.060, -0.02), Vector3(0.12, 0.10, -0.20)), _turned(WRENCH.y, Vector3(-0.08, 0.070, -0.02), Vector3(0.16, 0.10, 0.25)), _turned(0.68, Vector3(-0.05, 0.030, 0.0), Vector3(0.02, 0.05, -0.08)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]
const WRENCH := Vector2(0.34, 0.52)

# THE FLINTLOCK. The right hand holds it, muzzle up, and cocks it; the left does the rest: powder from the horn, the ball, the rod down on it
# twice, a pinch in the pan and its lid shut
const UP_AT := Vector3(-0.065, -0.075, -0.030)      # how it's held to load it...
const UP_TURN := Vector3(0.94, -0.06, -0.26)
const PAN_AT := Vector3(-0.045, 0.010, -0.030)      # ...and to put powder in its pan
const PAN_TURN := Vector3(0.20, 0.72, 0.42)
const HORN_TIP := Vector3(0.0, 0.0465, -0.1420)
const SPUR := Vector3(0.0100, 0.0045, -0.0120)      # the cock's spur, from where the revolver's is

func _up_way(t: float, off := Vector3.ZERO, turn := Vector3.ZERO, stop := true) -> Stand:
	return _turned(t, UP_AT + off, UP_TURN + turn, stop)

## the horn in the left hand, its mouth at a place on the gun (`off`: in the rig, from there), pointing `to` (in the rig)
func _pouring(t: float, off: Vector3, to: Vector3, stop := true) -> Stand:
	var turn := Basis.from_euler(UP_TURN).inverse()
	var b := turn * Basis.looking_at(to.normalized(), Vector3.UP)
	return _key(t, true, "fore", Transform3D(b, (_g.muzzle as Vector3) + turn * off - b * HORN_TIP), "", stop, 0.0225)

## the fingers on the rod's head, or with the ball before the muzzle
func _on_rod(t: float, at: Vector3, on := "", stop := true, off := Vector3.ZERO) -> Stand:
	var turn := Basis.from_euler(UP_TURN)
	var from := Vector3(-0.72, -0.52, 0.46)
	return _key(t, true, "pinch", _fingers(true, at + turn.inverse() * off, UP_TURN, from, (turn * Vector3.FORWARD).cross(from)), on, stop)

func _to_pan(t: float, at: Vector3, on := "", stop := true, off := Vector3.ZERO) -> Stand:
	return _key(t, true, "pinch", _fingers(true, at + Basis.from_euler(PAN_TURN).inverse() * off, PAN_TURN, Vector3(-0.76, 0.12, 0.62), Vector3(0.1, 1.0, 0.1)), on, stop)

func _horn_belt(t: float) -> Stand:
	return _key(t, true, "fore", _to(BELT_L, Vector3(0.35, -0.55, 0.25)), "rig", true, 0.0225)

func _flintlock_half(m: Moves) -> void:
	m.l = [_away_l(0.0), _horn_belt(0.72), _horn_belt(1.0)]
	m.num.hammer = [[0.0, 0.0], [0.18, 0.0], [0.45, float(_m.half) + 0.06], [0.52, float(_m.half)]]
	m.num.lid = [[0.0, 1.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.45, Vector3(-0.045, 0.015, 0.010), Vector3(0.24, 0.45, 0.20)), _up_way(1.0)]

func _flintlock_powder(m: Moves) -> void:
	var down := Vector3(0.66, -0.52, -0.54)
	m.l = [_horn_belt(0.0), _pouring(0.25, Vector3(-0.055, 0.030, 0.045), Vector3(0.80, 0.05, -0.60), false), _pouring(0.36, Vector3(-0.004, 0.013, 0.004), down), _pouring(0.50, Vector3(-0.003, 0.012, 0.003), down + Vector3(0, -0.10, 0)),
		_pouring(0.69, Vector3(-0.004, 0.013, 0.004), down), _pouring(0.78, Vector3(-0.060, 0.030, 0.045), Vector3(0.80, 0.10, -0.60), false), _horn_belt(1.0)]
	m.num.elbow = [[0.06, 0.0], [0.34, 1.0], [0.70, 1.0], [0.94, 0.0]]
	m.gun = [_up_way(0.0), _up_way(0.36, Vector3(0, 0.004, 0), Vector3(0.05, 0, 0)), _up_way(0.69, Vector3(0, 0.002, 0), Vector3(0.06, 0, 0)), _up_way(1.0)]

func _flintlock_ram(m: Moves) -> void:
	m.held = Vector2(0.0, 0.215)
	var mouth: Vector3 = _g.muzzle
	var head := GunModel._v3(_m.rod_head)
	m.l = [_key(0.0, true, "pinch", _to(BELT_L, Vector3(0.5, -0.4, 0.2)), "rig"), _on_rod(0.155, mouth + Vector3(0, 0, -0.030), "", false), _on_rod(0.205, mouth + Vector3(0, 0, -0.004)), _on_rod(0.235, mouth + Vector3(0, 0, -0.006)),
		_on_rod(0.275, head, "rod", false, Vector3(-0.030, 0.0, 0.010)), _on_rod(0.305, head, "rod"), _on_rod(0.893, head, "rod"), _on_rod(0.935, head, "rod", false, Vector3(-0.060, -0.040, 0.020)), _key(1.0, true, "pinch", _to(Vector3(-0.17, -0.40, -0.32), Vector3(0.4, -0.3, 0.2)), "rig", false)]
	m.num.rod = [[0.0, 0.0], [0.31, 0.0], [0.415, 1.0], [0.48, 2.0], [0.585, 3.0], [0.66, 2.35], [0.745, 3.0], [0.76, 3.0], [0.825, 2.0], [0.855, 1.0], [0.89, 0.0]]
	m.num.elbow = [[0.05, 0.0], [0.32, -0.45], [0.88, -0.45], [1.0, 0.0]]
	var tap := func(t: float, how: float) -> Stand: return _up_way(t, Vector3(0, -0.012, 0.004) * how, Vector3(-0.03, 0, 0.01) * how)
	m.gun = [_up_way(0.0), _up_way(0.205, Vector3(0, -0.003, 0)), _up_way(0.33, Vector3(0.010, -0.018, 0.0), Vector3(-0.02, 0, 0)), _up_way(0.48, Vector3(0.008, -0.010, 0)), tap.call(0.585, 1.0), _up_way(0.66), tap.call(0.745, 1.2),
		_up_way(0.825, Vector3(0, 0.002, 0)), _up_way(0.89, Vector3(0, -0.004, 0)), _up_way(1.0)]

func _flintlock_prime(m: Moves) -> void:
	var pan := GunModel._v3(_m.pan)
	m.l = [_key(0.0, true, "pinch", _to(Vector3(-0.17, -0.40, -0.32), Vector3(0.4, -0.3, 0.2)), "rig", false), _key(0.20, true, "pinch", _to(BELT_L + Vector3(0.02, 0.06, 0), Vector3(0.5, -0.4, 0.2)), "rig"),
		_to_pan(0.46, pan, "", false, Vector3(-0.030, 0.055, 0.010)), _to_pan(0.56, pan, "", true, Vector3(0, 0.020, 0)), _to_pan(0.62, pan, "", true, Vector3(0.004, 0.022, 0)), _to_pan(0.68, pan, "", true, Vector3(-0.002, 0.021, 0)),
		_to_pan(0.70, Vector3.ZERO, "steel", true, Vector3(-0.004, 0.008, 0.006)), _to_pan(0.80, Vector3.ZERO, "steel", true, Vector3(-0.004, 0.008, 0.006)), _to_pan(0.90, pan, "", false, Vector3(-0.110, -0.030, 0.050)), _halfway(1.0)]
	m.num.lid = [[0.0, 1.0], [0.70, 1.0], [0.78, 0.0]]
	m.num.elbow = [[0.22, 0.0], [0.50, 0.25], [0.82, 0.25], [0.96, 0.0]]
	m.gun = [_up_way(0.0), _turned(0.40, PAN_AT, PAN_TURN), _turned(0.70, PAN_AT, PAN_TURN), _turned(0.78, PAN_AT + Vector3(0, -0.006, 0.004), PAN_TURN + Vector3(0.04, 0, 0)), _turned(1.0, PAN_AT + Vector3(0.010, -0.008, 0), PAN_TURN * 0.85)]

## the left hand on its way out of sight
func _halfway(t: float) -> Stand:
	return _key(t, true, "pinch", _to(Vector3(-0.21, -0.36, -0.30), Vector3(0.5, -0.2, 0.2)), "rig", false)

func _flintlock_cock(m: Moves) -> void:
	m.l = [_halfway(0.0), _away_l(0.40), _away_l(1.0)]
	m.num.hammer = [[0.0, float(_m.half)], [0.26, float(_m.half)], [0.55, 1.06], [0.64, 1.0]]
	m.num.lid = [[0.0, 0.0]]
	m.gun = [_turned(0.0, PAN_AT + Vector3(0.010, -0.008, 0), PAN_TURN * 0.85), _turned(0.30, Vector3(-0.045, 0.022, -0.020), Vector3(0.10, 0.60, 0.30)), _turned(0.55, Vector3(-0.040, 0.020, 0.004), Vector3(0.20, 0.48, 0.24)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]

# broken off with the rod out: that goes back first
func _flintlock_rodback(m: Moves) -> void:
	var head := GunModel._v3(_m.rod_head)
	m.l = [_on_rod(0.0, head, "rod"), _on_rod(0.67, head, "rod"), _away_l(1.0)]

# only the pan has burnt: half cock, fresh powder in it, the lid, full cock
func _flintlock_clear(m: Moves) -> void:
	var pan := GunModel._v3(_m.pan)
	m.l = [_away_l(0.0), _key(0.16, true, "pinch", _to(BELT_L + Vector3(0.02, 0.06, 0), Vector3(0.5, -0.4, 0.2)), "rig"), _to_pan(0.37, pan, "", false, Vector3(-0.030, 0.055, 0.010)), _to_pan(0.46, pan, "", true, Vector3(0, 0.020, 0)),
		_to_pan(0.58, pan, "", true, Vector3(0.002, 0.022, 0)), _to_pan(0.64, Vector3.ZERO, "steel", true, Vector3(-0.004, 0.008, 0.006)), _to_pan(0.73, Vector3.ZERO, "steel", true, Vector3(-0.004, 0.008, 0.006)), _to_pan(0.80, pan, "", false, Vector3(-0.110, -0.030, 0.050)), _away_l(1.0)]
	m.num.hammer = [[0.0, 0.0], [0.03, 0.0], [0.14, float(_m.half) + 0.06], [0.18, float(_m.half)], [0.80, float(_m.half)], [0.88, 1.06], [0.92, 1.0]]
	m.num.lid = [[0.0, 1.0], [0.64, 1.0], [0.72, 0.0]]
	m.num.elbow = [[0.18, 0.0], [0.42, 0.25], [0.72, 0.25], [0.94, 0.0]]
	m.gun = [_turned(0.0, Vector3.ZERO, Vector3.ZERO), _turned(0.32, PAN_AT, PAN_TURN), _turned(0.64, PAN_AT, PAN_TURN), _turned(0.72, PAN_AT + Vector3(0, -0.006, 0.004), PAN_TURN + Vector3(0.04, 0, 0)),
		_turned(0.88, Vector3(-0.040, 0.020, 0.004), Vector3(0.20, 0.48, 0.24)), _turned(1.0, Vector3.ZERO, Vector3.ZERO)]
