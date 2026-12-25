extends RefCounted
## How the farm animals' jointed models ("cow_v2", ...) move: MobModel asks for each part's turn and shift, by tag.
##
## Walking: four beats, one hoof after another, turning into a trot as the animal runs. The stride's length comes from
## the real speed, so a planted hoof doesn't slide, and the legs are lowered until the lowest hoof touches the ground.
## Standing: grazing (neck down, forelegs apart, tearing and chewing), chewing the cud, sniffing, ears flicking one at a
## time, the tail swishing and now and then lashing at a fly, a shake after water or shearing, a flinch when hurt, and a
## fold of the legs in death. Everything eases, and nothing here changes what the animal does.

## each animal's numbers, in blocks and radians: hip and knee heights and the z of the front and hind legs (as in
## 12_models.js), how far down and forward the neck goes to graze, how it chews, how long its jaw is; "root": it roots
const KINDS := {
	"cow": {"hip": 0.72, "knee": 0.38, "front": 0.33, "hind": -0.43, "mid": 0.92,
		"neck": 1.22, "head": -0.24, "down": 0.1, "reach": 0.02, "stretch": 0.1, "spread": 0.42, "chew": 6.2, "ear": 0.22, "swish": 0.2, "muzzle": 0.36},
	"sheep": {"hip": 0.58, "knee": 0.32, "front": 0.28, "hind": -0.36, "mid": 0.8,
		"neck": 1.3, "head": -0.25, "down": 0.12, "reach": 0.04, "stretch": 0.08, "spread": 0.36, "chew": 9.0, "ear": 0.3, "swish": 0.1, "muzzle": 0.3},
	"pig": {"hip": 0.42, "knee": 0.22, "front": 0.27, "hind": -0.34, "mid": 0.6,
		"neck": 0.62, "head": 0.18, "down": 0.05, "reach": 0.02, "stretch": 0.02, "spread": 0.2, "chew": 7.5, "ear": 0.12, "swish": 0.35, "muzzle": 0.29, "root": 1.0},
	# the companion moves on the same joints, and has moods as well (Mossling.pose_*)
	"mossling": {"hip": 0.22, "knee": 0.12, "front": 0.13, "hind": -0.2, "mid": 0.34, "hoof": 0.065,
		"neck": 0.62, "head": 0.3, "down": 0.03, "reach": 0.03, "stretch": 0.03, "spread": 0.2, "chew": 8.0, "ear": 0.1, "swish": 0.25, "muzzle": 0.23, "root": 0.7, "pet": true},
}

## the parts it moves; `turn` and `shift` (in the model's space) are kept in this order
const PARTS := ["body", "neck", "head", "earL", "earR", "jaw", "tail", "tailtip", "legFL", "shinFL", "legFR", "shinFR", "legBL", "shinBL", "legBR", "shinBR",
	"sprout", "bloomA", "bloomB"]            # (only the Mossling grows these)
const SPROUT := 16
const DEEP := 1.0                        # sunk this far, not even its sprout shows
const BLOOM := 17
enum {BODY, NECK, HEAD, EAR_L, EAR_R, JAW, TAIL, TAILTIP, LEGS}
var turn: Array[Quaternion] = []
var shift: Array[Vector3] = []
var slot := PackedInt32Array()          # for each part of the model, its place in PARTS (-1: it stays as it is)
var _parent := PackedInt32Array()       # and its parent's place in PARTS (-1: none)
var _rest := PackedVector3Array()       # where its bone rests, under its parent
var _wool := PackedInt32Array()         # 1: only while it has its wool, 2: only while it's sheared
var _put: Array[Vector3] = []           # what the skeleton was last given: a bone that hasn't moved isn't set again
var _put_q: Array[Quaternion] = []
var _bare := -1
const PUFF := 0.14
var _big := 1.0
var _thick := 1.0
var _doze := 0.0              # curled up asleep in the cold
var _neck_at := Vector3.ZERO
var _tail_at := Vector3.ZERO
var _bloom_at := [Vector3.ZERO, Vector3.ZERO]
var _pet := false
# the companion's moods, eased 0 .. 1
var _sit := 0.0
var _growl := 0.0
var _dig := 0.0
var _happy := 0.0
var _curious := 0.0
var _shy := 0.0
# ...and what it does on its burrow trips
var _proud := 0.0             # head high with what it found
var _shame := 0.0             # head down, one paw scuffing the ground
var _limp := 0.0              # its left forepaw won't bear weight
var _no := 0.0                # it shakes its head: not now
var _point := 0.0             # nose and tail in one line, a paw up: here it is
var _hoof := 0.08
# this animal's numbers (KINDS)
var _hip := 0.7
var _thigh := 0.3
var _knee := 0.4
var _front := 0.3
var _hind := -0.4
var K: Dictionary
var _stride := 0.0            # how far the legs swing, in radians
var _run := 0.0               # 0 walking .. 1 trotting
var _swim := 0.0
var _wet := 0.0               # how long it has been in water
var _soaked := 0.0            # seconds until it shakes off the rain, once that has stopped
var _shake := 0.0             # 1 .. 0 while it shakes itself
var _was_sheared := false
var _flinch := 0.0            # the recoil from a blow: up in a few frames, then away
var _blow := 0.0
var _hurt_was := 0.0
var _chew_t := 0.0            # the jaw's clock
var _cud := 0.0
var _cud_t := 0.0
var _cud_on := false
var _bite := 0
var _chews := 0
var _sniff := 0.0
var _sniff_t := 0.0
var _ear := [0.0, 0.0]        # each ear's flick, 1 .. 0
var _ear_t := [0.0, 0.0]
var _lash := 0.0
var _lash_t := 0.0
var _started := false

static func has_kind(type: String) -> bool:
	return KINDS.has(type)

func _init(type: String, parts: Array) -> void:
	K = KINDS[type]
	_hip = K.hip
	_knee = K.knee
	_thigh = _hip - _knee
	_front = K.front
	_hind = K.hind
	_hoof = K.get("hoof", 0.08)
	_pet = K.get("pet", false)
	turn.resize(PARTS.size())
	shift.resize(PARTS.size())
	turn.fill(Quaternion.IDENTITY)
	for p: Dictionary in parts:
		slot.append(PARTS.find(p.tag))
		var up: Dictionary = parts[p.parent] if int(p.parent) >= 0 else {}
		_parent.append(PARTS.find(up.tag) if not up.is_empty() else -1)
		_rest.append(p.pivot - (up.pivot if not up.is_empty() else Vector3.ZERO))
		_wool.append(1 if p.wool else (2 if p.skin else 0))
		_put.append(Vector3.INF)
		_put_q.append(Quaternion(9, 9, 9, 9))
		if p.tag == "neck":
			_neck_at = p.pivot
		elif p.tag == "tail":
			_tail_at = p.pivot
		elif String(p.tag).begins_with("bloom"):
			_bloom_at[0 if p.tag == "bloomA" else 1] = p.pivot
	_cud_t = randf() * 6.0
	_sniff_t = 3.0 + randf() * 10.0
	_ear_t = [randf() * 4.0, randf() * 4.0]
	_lash_t = 2.0 + randf() * 8.0

static func _x(a: float) -> Quaternion: return Quaternion(Vector3.RIGHT, a)
static func _y(a: float) -> Quaternion: return Quaternion(Vector3.UP, a)
static func _z(a: float) -> Quaternion: return Quaternion(Vector3.BACK, a)

## puts the parts where `update` worked them out
func pose(skel: Skeleton3D, sheared: bool, fleece := 0.0, small := 1.0) -> void:
	# (a young one has a big head; a winter coat stands out all round)
	var big := 1.0 + (1.0 - small) * 0.5
	var thick := 1.0 + fleece * PUFF
	if int(sheared) != _bare or absf(big - _big) > 0.01 or absf(thick - _thick) > 0.01:
		_bare = int(sheared)
		_big = big
		_thick = thick
		for i in _wool.size():
			var off := (_wool[i] == 1 and sheared) or (_wool[i] == 2 and not sheared)
			skel.set_bone_pose_scale(i, Vector3.ONE * (0.001 if off else (thick if _wool[i] == 1 else (big if slot[i] == HEAD else 1.0))))
	for i in slot.size():
		var k := slot[i]
		if k < 0:
			continue
		var at := _rest[i] + shift[k]
		if _parent[i] >= 0:
			at -= shift[_parent[i]]
		if at != _put[i]:
			_put[i] = at
			skel.set_bone_pose_position(i, at)
		var q := turn[k]
		if q != _put_q[i]:
			_put_q[i] = q
			skel.set_bone_pose_rotation(i, q)

## the timers: what the animal does next while it stands about
func _idle(dt: float, calm: bool, grazing: bool) -> void:
	for e in 2:
		_ear[e] = maxf(0.0, _ear[e] - dt / 0.32)
		_ear_t[e] -= dt
		if _ear_t[e] <= 0.0:
			_ear_t[e] = 0.35 if randf() < 0.35 else 2.0 + randf() * 6.0     # often twice in a row
			_ear[e] = 1.0
	_lash = maxf(0.0, _lash - dt / 1.3)
	_lash_t -= dt
	if _lash_t <= 0.0:
		_lash_t = 5.0 + randf() * 10.0
		_lash = 1.0
	_cud_t -= dt
	if _cud_t <= 0.0:
		_cud_on = not _cud_on
		_cud_t = 7.0 + randf() * 9.0
	_cud += ((1.0 if _cud_on and calm and not grazing else 0.0) - _cud) * minf(1.0, dt * 3.0)
	_sniff = maxf(0.0, _sniff - dt / 1.8)
	_sniff_t -= dt
	if _sniff_t <= 0.0:
		_sniff_t = 9.0 + randf() * 14.0
		if calm and not grazing:
			_sniff = 1.0

## the walk cycle's speed (radians a second): short legs have to take quicker steps to keep up with a run
const FASTEST := 34.0
func cadence(speed: float) -> float:
	return maxf(5.0 + 2.6 * speed, minf(speed * PI / (2.0 * _hip * 0.5), FASTEST))

func _mood(was: float, m, key: String, k: float) -> float:
	var want = m.get(key)
	var v := was + ((float(want) if want != null else 0.0) - was) * k
	return 0.0 if v < 0.002 else v

## how far over it has toppled, `dead` seconds after its death: 0 upright .. 1 on its side. Its knees give first; then it goes
## over slowly at first and ever faster, as heavy things do, and rocks back a little as it lands
static func toppled(dead: float) -> float:
	var f := (dead - 0.13) / 0.29
	if f <= 0.0: return 0.0
	if f < 1.0: return f * f * (0.35 + 0.65 * f)
	return 1.0 - 0.085 * sin(clampf((dead - 0.42) / 0.17, 0.0, 1.0) * PI)

## works out every part for this frame. mm is the MobModel (its walk, phase, look, graze and clock), m the creature
func update(mm, m, dt: float) -> void:
	var t: float = mm.t
	var died: float = m.dead
	var dead := smoothstep(0.14, 0.42, died)           # the fall itself; before it, the forelegs fold and its head goes down
	var kneel := smoothstep(0.0, 0.15, died) * (1.0 - smoothstep(0.34, 0.52, died))
	var alive := 1.0 - smoothstep(0.0, 0.2, died)
	var small: float = m.small if m.get("small") != null else 1.0
	var speed: float = m.hspeed / small            # (on short legs it's a run)
	var g: float = smoothstep(0.0, 1.0, mm.graze) * alive
	var body = m.get("body")
	var wet: bool = body != null and body.in_liquid
	var ease := 1.0 if dt <= 0.0 or not _started else minf(1.0, dt * 8.0)

	# ── what has just happened to it ──
	var hurt: float = m.hurt
	if hurt > _hurt_was + 0.001 and died <= 0.0:
		_blow = 1.0
	_hurt_was = hurt
	_blow = maxf(0.0, _blow - dt / 0.4)
	_flinch += (_blow - _flinch) * minf(1.0, dt * 20.0)
	if _flinch < 0.002: _flinch = 0.0
	if wet:
		_wet = minf(_wet + dt, 1.0)
	elif _wet > 0.0:
		if _wet >= 0.5 and bool(m.on_ground):
			_start_shake(m, true)
		if bool(m.on_ground):
			_wet = 0.0
	# rained on: once it stops, each shakes itself dry when it gets round to it
	if Game.rain > 0.4 and float(m.sky) > 0.95:
		_soaked = 1.0 + randf() * 6.0
	elif _soaked > 0.0 and Game.rain < 0.15:
		_soaked -= dt
		if _soaked <= 0.0 and died <= 0.0:
			_start_shake(m, true)
	if _started and bool(m.sheared) and not _was_sheared:
		_start_shake(m, false)
	_was_sheared = bool(m.sheared)
	_shake = maxf(0.0, _shake - dt / 1.0)
	_idle(dt, speed < 0.3 and hurt <= 0.0 and died <= 0.0 and not wet, mm.graze > 0.3)

	if _pet:
		var k := 1.0 if dt <= 0.0 else minf(1.0, dt * 6.0)
		_sit = _mood(_sit, m, "pose_sit", k)
		_growl = _mood(_growl, m, "pose_growl", k)
		_dig = _mood(_dig, m, "pose_dig", k)
		_happy = _mood(_happy, m, "pose_happy", k)
		_curious = _mood(_curious, m, "pose_curious", k)
		_shy = _mood(_shy, m, "pose_shy", k)
		_proud = _mood(_proud, m, "pose_proud", k)
		_shame = _mood(_shame, m, "pose_shame", k)
		_limp = _mood(_limp, m, "pose_limp", k)
		_no = _mood(_no, m, "pose_no", k)
		_point = _mood(_point, m, "pose_point", k)
		_doze = _mood(_doze, m, "pose_doze", minf(1.0, k * 0.35))
		if m.get("shake_off") == true:              # up out of the ground: the dirt has to come off
			m.shake_off = false
			_start_shake(m, false)
	var attack: float = m.attack_anim
	var strike := sin(clampf(attack, 0.0, 1.0) * PI) * alive if _pet else 0.0

	# ── legs ──
	var rate := cadence(speed)
	var want := asin(clampf(speed * PI / (2.0 * _hip * rate), 0.0, 0.62)) * 1.1
	_stride += (want - _stride) * ease
	_run += (smoothstep(1.6, 2.4, speed) - _run) * ease
	_swim += ((1.0 if wet else 0.0) - _swim) * minf(1.0, dt * 4.0)
	_started = true
	var ph: float = mm.phase
	var lead := lerpf(PI * 0.5, PI, _run)          # how far the foreleg is ahead of the hind leg on its side
	var amp := lerpf(_stride, 0.4, _swim) * alive
	var bend := clampf(amp / 0.3, 0.0, 1.0)
	var spread := float(K.spread) * g
	var drop_f := 9.0                              # how far the hips drop for the lowest hoof to touch, front and hind
	var drop_h := 9.0
	for n in 4:
		var front := n < 2
		var left := n % 2 == 0
		var lp := ph + (0.0 if left else PI) + (lead if front else 0.0)
		if _swim > 0.01:
			lp = lerpf(lp, t * 6.5 + (0.0 if left else PI) + (PI if front else 0.0), _swim)
		var a := sin(lp) * amp
		var lifted := maxf(0.0, -cos(lp)) * bend     # while the hoof swings forward
		var b := 0.0
		if front:
			a += (0.75 if left else -1.0) * spread - lifted * 0.22     # the knee comes up and forward, the hoof folds back
			b = lifted * (0.75 + _run * 0.35)
		else:
			a += 0.07 + lifted * 0.12                # the hock bends the other way
			b = -0.1 - lifted * (0.5 + _run * 0.2)
		if _pet:
			var low_k := maxf(_growl, _shy * 0.7) * (1.0 - _sit)
			if front:                                  # crouched to growl or in fright, scooping as it digs, straight as it sits
				a = lerpf(a, -0.85, low_k) * (1.0 - _sit) + sin(t * 21.0 + (0.0 if left else PI)) * 0.75 * _dig - 0.25 * _dig
				b = lerpf(b, 1.25, low_k) * (1.0 - _sit) + 0.3 * _dig
				if left:                               # the sore paw hangs, and touches down for a moment as the other swings
					var other := maxf(0.0, cos(lp)) * bend
					var sore := _limp * (1.0 - 0.6 * other) * (1.0 - _dig)
					a = lerpf(a, -0.95 + a * 0.25, sore)
					b = lerpf(b, 1.75, sore)
				else:                                  # scuffing: a slow draw back through the dirt and a quick step forward
					var drag := fposmod(t * 1.15, 1.0)
					a += _shame * (lerpf(-0.55, 0.5, drag / 0.72) if drag < 0.72 else lerpf(0.5, -0.55, (drag - 0.72) / 0.28))
					b += _shame * (0.0 if drag < 0.72 else sin((drag - 0.72) / 0.28 * PI) * 0.7)
					a = lerpf(a, -0.95, _point)
					b = lerpf(b, 1.55, _point)
			else:                                      # it sits down on its hind legs
				a = lerpf(lerpf(a, -0.6, _shy * 0.7), -1.35, _sit)
				b = lerpf(lerpf(b, 0.9, _shy * 0.7), 1.35, _sit)
		if _doze > 0.0:                              # all four folded under it
			a = lerpf(a, -1.3, _doze)
			b = lerpf(b, 1.9 if front else 1.4, _doze)
		if died > 0.0:                               # in death the forelegs give way, then all four draw up
			a = lerpf(a, (-0.95 + (0.12 if left else -0.1)) if front else 0.12, kneel)
			b = lerpf(b, 1.95 if front else -0.25, kneel)
			a = lerpf(a, (-0.55 if front else 0.35) + (0.15 if left else 0.0), dead)
			b = lerpf(b, 1.1 if front else -0.9, dead)
		var k := LEGS + n * 2
		turn[k] = Quaternion(Vector3.RIGHT, a)
		turn[k + 1] = Quaternion(Vector3.RIGHT, b)
		var low := _hip - _thigh * cos(a) - _knee * cos(a + b) - _hoof * absf(sin(a + b))    # its hoof's height with the hip up
		if front:
			drop_f = minf(drop_f, low)
		else:
			drop_h = minf(drop_h, low)
	drop_f *= -1.0
	drop_h *= -1.0
	for k in 4:
		shift[LEGS + k].y = drop_f
		shift[LEGS + 4 + k].y = drop_h

	# ── body: it rides on its legs, breathes, sways a little with the walk, shakes and flinches ──
	var sh := sin(_shake * 38.0) * sin(_shake * PI) * alive if _shake > 0.0 else 0.0
	var pitch := (drop_h - drop_f) / (_front - _hind) + g * 0.035 - _sit * 0.26 + (_limp * (0.05 + 0.13 * maxf(0.0, sin(ph)) * bend) - _proud * 0.07 if _pet else 0.0)
	var roll := sin(ph) * 0.022 * bend * alive + sh * 0.16
	var qb := _x(pitch) * _z(roll + _flinch * 0.07)
	if _pet:                                       # the whole creature wags when it's happy, and trembles as it growls
		qb = _y(sin(t * 11.0) * 0.07 * _happy) * qb * _z(sin(t * 57.0) * 0.012 * _growl)
	var c := Vector3(0, K.mid, (_front + _hind) * 0.5)
	var up := c + Vector3(0, (drop_f + drop_h) * 0.5 + sin(t * lerpf(1.9, 1.1, _doze)) * (0.006 + _doze * 0.014) * alive, 0)
	turn[BODY] = qb
	shift[BODY] = up + qb * -c                      # where a point p of the body goes: up + qb * (p - c)

	# ── neck and head ──
	var look: float = mm.look * alive
	var look_p: float = mm.look_p * alive
	var quiet := 1.0 - g
	_chew_t += dt * float(K.chew) * (1.25 if g > 0.5 else 1.0)
	var tear := pow(maxf(0.0, sin(_chew_t * 0.5)), 6.0) * g                 # every other chew it tears a mouthful off
	# a pig roots instead: it shoves its snout along the ground and scoops up, turning the soil
	var root := float(K.get("root", 0.0)) * g
	var shove := (0.5 + 0.5 * sin(_chew_t * 0.5)) * root
	var bite := floori(_chew_t / (TAU * 2.0) + 0.75)
	if bite > _bite and g > 0.85 and m.has_method("graze_bite"):
		m.graze_bite()
	_bite = bite
	var chews := floori(_chew_t / TAU + 0.5)         # the jaw shuts: a soft munch between mouthfuls
	if chews > _chews and g > 0.85 and m.has_method("chew"):
		m.chew()
	_chews = chews
	var nod := sin(ph * 2.0 + 0.6) * 0.16 * _stride
	var snf := sin(_sniff * PI) * quiet
	var np := look_p * 0.35 * quiet + nod + g * float(K.neck) + snf * 0.3 - tear * 0.1 - _flinch * 0.45 - _swim * 0.35 + dead * 0.25 + kneel * 0.4 - shove * 0.08
	var hp := look_p * 0.65 * quiet - nod * 0.7 + g * float(K.head) + snf * (0.12 + sin(t * 21.0) * 0.05) + tear * 0.12 - _flinch * 0.25 + _swim * 0.1 - shove * 0.24
	if _pet:
		np += -pitch * 0.85 + _growl * 0.2 + _dig * 0.75 + _shy * 0.1 - _happy * 0.08 - strike * 0.12 - _proud * 0.26 + _shame * 0.6 + _limp * 0.2 * maxf(0.0, sin(ph)) * bend + _point * 0.12
		hp += -_growl * 0.12 + _dig * (0.1 + sin(t * 10.5) * 0.12) + strike * 0.2 + _proud * 0.12 + _shame * 0.12 - _point * 0.1
		np += _doze * 0.75
		hp += _doze * 0.1
		if m.get("pose_toss") != null:              # it flicks what it fetched over to you
			np -= sin(clampf(m.pose_toss, 0.0, 1.0) * PI) * 0.75
	var qn := qb * _y(look * 0.4 * quiet) * _x(np)
	turn[NECK] = qn
	var ns := up + qb * (_neck_at - c) - _neck_at + Vector3(0, -float(K.down) * g, float(K.reach) * g)
	shift[NECK] = ns
	turn[HEAD] = _y(look * 0.6 * quiet * (1.0 - _point) + sin(t * 15.0) * 0.5 * _no + sin(t * 0.9) * 0.25 * g) * _x(hp) * _z(sh * -0.3 + sin(t * 0.63) * 0.03 + clampf(sin(t * 1.4) * 5.0, -1.0, 1.0) * 0.32 * _curious)
	# a shift that isn't the neck's own: the head slides out along the neck as it stretches to the grass or sniffs
	var hs := ns + Vector3(0, 0, float(K.stretch) * g + snf * 0.05 + shove * 0.07 + strike * 0.09)
	shift[HEAD] = hs
	# the jaw drops and slides round in a circle: chewing isn't up and down
	var chew := maxf(_cud if not _pet else 0.0, g * 0.9)
	var open := (0.5 - 0.5 * cos(_chew_t)) * chew * 0.17 + tear * 0.12 + dead * 0.25 + _flinch * 0.3
	if _pet:                                       # panting, a bared growl, and jaws that open for the bite and snap shut
		open += _happy * (0.13 + sin(t * 13.0) * 0.05) + _growl * 0.12 + strike * smoothstep(0.35, 0.6, attack) * 0.6
	turn[JAW] = _x(open)
	shift[JAW] = hs + Vector3(sin(_chew_t) * 0.02 * chew, 0, 0)
	var alert := 0.35 if bool(m.looking) else 0.0
	var back := clampf(_flinch * 1.3 + _run, 0.0, 1.0)
	for e in 2:
		var s := 1.0 if e == 0 else -1.0
		var fl: float = sin(_ear[e] * TAU) * _ear[e] * 0.65
		turn[EAR_L + e] = _z(s * (-float(K.ear) - fl - sh * 0.8 - dead * 0.3)) * _y(s * (-alert * (1.0 - back) + back * 0.75))
		if _pet:                                     # tall ears say what it feels: pricked, flat back, or flung out in joy
			var flat := clampf(maxf(maxf(maxf(_growl, _shy), maxf(maxf(_shame * 0.8, _doze * 0.9), _no * 0.5)), back * 0.8), 0.0, 1.0)
			turn[EAR_L + e] = _z(s * (-float(K.ear) - fl * 0.6 - sh * 0.8 - _happy * (0.22 + sin(t * 11.0) * 0.08) - _shy * 0.35 - dead * 0.5)) \
				* _x((0.16 * alert / 0.35 + _curious * 0.15 + _point * 0.25) * (1.0 - flat) - flat * 1.0)
		shift[EAR_L + e] = hs

	# ── tail: hangs and swishes, lashes at a fly, streams behind when it runs; the tuft follows late ──
	var la := sin(_lash * PI)
	var sway := sin(t * 1.7) * float(K.swish) * (1.0 - la) + sin(_lash * TAU * 1.5) * la * 0.95 + sh * 0.5
	var late := sin(t * 1.7 - 0.9) * float(K.swish) * (1.0 - la) + sin((_lash + 0.13) * TAU * 1.5) * la * 1.1
	var stream := 0.06 + _run * 0.55 + _flinch * 0.5 + la * 0.22 + _stride * 0.12
	turn[TAIL] = qb * _z(sway * alive) * _x(stream * alive)
	shift[TAIL] = up + qb * (_tail_at - c) - _tail_at
	turn[TAILTIP] = _z((late - sway * 0.4) * alive) * _x(_run * 0.2)
	shift[TAILTIP] = shift[TAIL]
	if _pet:                                       # a brush held out behind: it wags side to side, stands up in a growl, tucks in fright
		var still := (1.0 - _growl) * (1.0 - _point)
		var wag := sin(t * 11.0) * 0.65 * maxf(_happy, _proud * 0.6) + sway * (1.0 - _happy) * still
		var wag_late := sin(t * 11.0 - 0.9) * 0.55 * _happy + late * 0.7 * (1.0 - _happy) * still
		var lift := 0.12 + _sit * 0.3 + _happy * 0.35 + _growl * 0.65 + _proud * 0.6 + _point * 0.1 - (_shy + _shame * 0.8) * 0.75 + _run * 0.15 - dead * 0.4
		turn[TAIL] = qb * _y(wag) * _x(lift - pitch)
		turn[TAILTIP] = _y(wag_late) * _x(lift * 0.35 + sin(t * 1.3) * 0.06)
		_garden(t, ph, sh, hs, qb, up, c)
		var under: float = m.pose_sink if m.get("pose_sink") != null else 0.0
		if under > 0.0:                                # going down into the ground, or coming up out of it
			for i in shift.size(): shift[i].y -= under * DEEP

## what grows on it nods as it walks and flies about as it shakes itself
func _garden(t: float, ph: float, sh: float, hs: Vector3, qb: Quaternion, up: Vector3, c: Vector3) -> void:
	var bob := sin(ph * 2.0 - 0.7) * _stride * 0.55 + sin(t * 21.0) * _dig * 0.12
	turn[SPROUT] = _x(bob + sin(t * 1.9) * 0.08 - _flinch * 0.5) * _z(sh * 0.9 + sin(t * 1.3) * 0.1 + sin(t * 11.0 - 1.0) * _happy * 0.16)
	shift[SPROUT] = hs
	for e in 2:
		var p: Vector3 = _bloom_at[e]
		turn[BLOOM + e] = qb * _x(bob * 0.8 + sin(t * 1.7 + e * 2.0) * 0.09) * _z(sh * 1.1 + sin(t * 1.2 + e) * 0.09)
		shift[BLOOM + e] = up + qb * (p - c) - p

func _start_shake(m, was_wet: bool) -> void:
	_shake = 1.0
	if was_wet and m.has_method("shake_water"):
		m.shake_water()
