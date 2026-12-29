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

func say(text: String, kind := "") -> void:
	var d := {"text": text}
	if kind != "": d.kind = kind
	Events.emit_event("toast", d)

## the world closes
func stop() -> void:
	link.stop()
	for id in friends.keys(): _forget(id)
	Game.together = false
