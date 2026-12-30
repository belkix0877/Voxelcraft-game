class_name Company
extends Node
## Playing together, what both sides share: the line, the bodies of the others, and what your own game says about you. The host's
## side is net/host.gd, a guest's is net/guest.gd (docs/design/MULTIPLAYER.md, "How step one is built").

const STEPS := 0.05                  # seconds between two words about how you stand

var main: Node
var link: Link
var friends := {}                    # id -> Friend
var called := ""                     # your own name
var _step_t := 0.0
var _swings := 0
var _looked := ""
var _look_t := 0.0

func start(m: Node, my_name: String) -> void:
	main = m
	called = my_name
	process_mode = Node.PROCESS_MODE_ALWAYS
	link = Link.new()
	add_child(link)
	link.came.connect(_came)
	link.gone.connect(_gone)
	link.got.connect(_got)
	Events.on("player_swing", _on_swing)

func _exit_tree() -> void:
	Events.off("player_swing", _on_swing)
	Events.off("sfx", _on_sfx)
	Events.off("arrow_loosed", _on_arrow)
	Events.off("gun_smoke", _on_smoke)
	Game.together = false

func _on_swing(_d: Dictionary) -> void: _swings += 1

func _came(_id: int) -> void: pass
func _gone(_id: int) -> void: pass
func _got(_id: int, _kind: int, _b: PackedByteArray) -> void: pass

# ── you ──
func my_step() -> Wire.Step:
	var p: Player = main.player
	var s := Wire.Step.new()
	s.ms = Time.get_ticks_msec()
	s.pos = p.position
	s.yaw = p.yaw
	s.pitch = p.pitch
	s.held = main.interaction.held_id()
	s.swings = _swings
	var w: Weapons = main.weapons
	for f: Array in [[Wire.SNEAK, p.sneaking], [Wire.SPRINT, p.sprinting], [Wire.GROUND, p.on_ground], [Wire.WATER, p.in_water], [Wire.LADDER, p.on_ladder],
			[Wire.FLY, p.flying], [Wire.DOWN, main.survival.dead], [Wire.RIDE, p.riding()], [Wire.EAT, main.interaction.eating >= 0.0],
			[Wire.AIM, w != null and w.ads > 0.3], [Wire.DRAW, w != null and w.draw > 0.02], [Wire.BUSY, Game.state != Game.State.PLAYING]]:
		if f[1]: s.flags |= f[0]
	var gun = main.interaction.held()
	if w != null and Guns.is_gun(gun):
		if w._last_id == s.held:
			var at := w.hands_at()
			s.act = at[0]
			s.far = at[1]
		s.step = Guns.step_of(gun)
		s.jam = Guns.jammed(gun)
		s.rounds = Guns.mag_of(gun)
	return s

func my_looks() -> Dictionary:
	var ids := []
	for a in main.inventory.armor: ids.append(0 if a == null else int(a.id))
	var h = main.interaction.held()
	return {"armor": ids, "att": (h.get("att", []) as Array).duplicate() if Guns.is_gun(h) else []}

## what somebody wears, as it came over the wire: only what there is, and in its place
static func looks_of(d) -> Dictionary:
	var out := {"armor": [0, 0, 0, 0], "att": []}
	if d == null: return out
	var ids := Wire.list(d.get("armor"))
	for i in mini(4, ids.size()):
		var a := Wire.whole(ids[i], 0, 65535)
		if int(Items.info(a).get("armor", {}).get("slot", -1)) == i: out.armor[i] = a
	for k in Wire.list(d.get("att")).slice(0, 8):
		if k is String and k in ["scope", "mag", "muzzle", "grip"]: out.att.append(k)
	return out

func _speak(dt: float, tell: Callable) -> void:
	if main.player == null or main.interaction == null or Game.state == Game.State.LOADING: return
	_step_t -= dt
	if _step_t <= 0.0:
		_step_t = maxf(_step_t + STEPS, 0.0)
		tell.call(Wire.MOVE, Wire.step(my_step()), false)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.25
		var d := my_looks()
		if str(d) != _looked:
			_looked = str(d)
			tell.call(Wire.LOOKS, Wire.pack(d), true)

# ── what is heard and shot ──
const YOURS := ["ollie", "fizz", "hurt", "eat", "death", "throw", "bow_draw", "slide", "cloth", "pump", "dryfire", "rev_round", "magin", "magout", "bolt_open", "bolt_close", "shell", "rifle_roll", "arrow_fetch", "arrow_nock"]
const SEEN_TO := ["step", "break", "place", "dig"]        # the blocks and the feet of others are heard where they are seen to
var _quiet := false                  # what they told us isn't told back

func hear() -> void:
	Events.on("sfx", _on_sfx)
	Events.on("arrow_loosed", _on_arrow)
	Events.on("gun_smoke", _on_smoke)

## to the others: the host tells those who are near, a guest the host
func pass_on(_kind: int, _d: Dictionary) -> void: pass

func _on_sfx(d: Dictionary) -> void:
	if _quiet or main.player == null or friends.is_empty(): return
	var n := String(d.get("name", ""))
	var creature: bool = d.has("by")                     # (or a trap: the host's to tell)
	if n in SEEN_TO and not creature: return
	if creature and Game.visiting(): return
	var at = d.get("pos")
	if at == null:
		if not n in YOURS and not n.begins_with("gun_") and not n.begins_with("flint_"): return
		at = main.player.eye_position()
	var out := {"pos": at, "name": n}
	for k in ["vol", "pitch", "mat", "tell", "foot", "far", "open"]: if d.has(k): out[k] = d[k]
	pass_on(Wire.HEAR, out)

func _on_arrow(d: Dictionary) -> void:
	if _quiet: return
	var out := {"at": d.at, "vel": d.vel}
	if d.has("kind"):
		out.kind = d.kind
		out.to = d.to.id if d.get("to") is Friend else Link.HOST
	pass_on(Wire.SHOT, out)

func _on_smoke(d: Dictionary) -> void:
	if not _quiet: pass_on(Wire.SHOT, {"at": d.at, "smoke": d.smoke})

## what was heard or shot, and how it's passed on: {} if it can't have been (a guest makes its noises where it stands)
func heard(kind: int, d: Dictionary, near := Vector3.INF) -> Dictionary:
	var out := {}
	_quiet = true
	if kind == Wire.HEAR:
		out = {"name": Wire.text(d.get("name"), 32), "pos": Wire.vec(d.get("pos")), "vol": Wire.number(d.get("vol"), 0.0, 1.5, 1.0), "pitch": Wire.number(d.get("pitch"), 0.3, 3.0, 1.0)}
		for k in ["mat", "foot"]: if d.get(k) is String: out[k] = String(d[k]).left(16)
		for k in ["tell", "open"]: if d.get(k) is bool: out[k] = d[k]
		if d.has("far"): out.far = Wire.number(d.far, 0.0, 1.0)
		if near == Vector3.INF or near.distance_to(out.pos) < 24.0: Events.emit_event("sfx", out)
		else: out = {}
	elif d.get("smoke") is Vector3:
		# a flintlock's: from a guest only which way it goes, and one in two seconds; where, we know ourselves
		var way := Wire.vec(d.smoke, 1.0)
		if way.length() > 0.5 and main.mobs != null and main.mobs.smoke != null:
			out = {"at": Wire.vec(d.get("at")) if near == Vector3.INF else near + Vector3(0, Player.EYE, 0) + way.normalized() * 0.5, "smoke": way.normalized()}
			main.mobs.smoke.put(out.at, out.smoke)
	else:
		out = {"at": Wire.vec(d.get("at")), "vel": Wire.vec(d.get("vel"), 80.0)}
		var kind_of := Wire.text(d.get("kind"), 8)            # (what a boss throws: only the host has those)
		if near != Vector3.INF and near.distance_to(out.at) > Host.REACH: out = {}
		elif main.mobs != null and main.mobs.arrows.size() < 200:
			Events.aside = func(e: String, _d: Dictionary) -> bool: return e == "sfx"      # (its sound comes by itself)
			if near != Vector3.INF or kind_of == "": main.mobs.launch_arrow(out.at, out.vel, "seen", 0.0)
			elif kind_of in ["fire", "orb"]: Bolt.shoot(main.mobs, kind_of, out.at, out.at + out.vel, out.vel.length(), 0.0).toward = body_of(Wire.whole(d.get("to"), 0, 0x7fffffff))
			elif kind_of == "web": WebShot.spit(main.mobs, out.at, out.at + out.vel, null)
			Events.aside = Callable()
	_quiet = false
	return out

# ── the others ──
func _new_friend(id: int, their_name: String) -> Friend:
	var f := Friend.new()
	f.setup(main.world, id, their_name)
	friends[id] = f
	add_child(f)
	return f

func _forget(id: int) -> void:
	if not friends.has(id): return
	friends[id].queue_free()
	friends.erase(id)

# ── chat and beds ──
## you say something to everybody here
func write(_line: String) -> void: pass

## your own chat filter (Settings)
static func filters() -> bool: return Settings.get_value("chat_filter") != false

var bed = null                       # where you lay down (Vector3), waiting for the others

func to_bed() -> void:
	if bed != null: return
	bed = main.player.position
	lies_down(true)

func lies_down(_yes: bool) -> void: pass

# ── on the way to another dimension (world/dimensions.gd travel, net/crossing.gd) ──
func setting_off(_to: String) -> void: pass
func arrived() -> void: pass

## whose body that is
func body_of(_id: int) -> Player: return null

## you get up again by walking away from it, or because something got you
func watch_bed() -> void:
	if bed == null: return
	if main._sleeping: bed = null
	elif main.player.position.distance_to(bed) > 1.0 or main.survival.dead or main.mobs.hostiles_near(main.player.position, 6.0) > 0:
		bed = null
		lies_down(false)
		say("You got up again.")

func say(text: String, kind := "") -> void:
	var d := {"text": text.replace("{", "(").replace("}", ")")}      # (in a name they aren't a key to press)
	if kind != "": d.kind = kind
	Events.emit_event("toast", d)

## the world closes
func stop() -> void:
	link.stop()
	for id in friends.keys(): _forget(id)
	Game.together = false
