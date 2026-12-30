class_name Friend
extends Player
## Somebody else in this world: the same body you have (MobModel "player") moved by what their game says about them, a moment
## behind so that it's smooth. To creatures it is a Player like you: it has a place, eyes, can be hurt and pushed; what that does
## to them is said to their game. It takes no keys, has no camera and moves nowhere of itself.

const BEHIND := 0.12               # seconds: long enough that the next word is nearly always here
const KEEP := 24
const NAME_FAR := 40.0

var id := 0
var called := ""
var now := Wire.Step.new()         # the newest word
var armor: Array = [0, 0, 0, 0]
var att: Array = []                # what is fitted to the gun in hand
var tell := Callable()             # (kind, Dictionary): the host tells them what happens to them (Wire.HURT, Wire.PUSH)
var position_known := false
var dead := false

var _heard: Array[Wire.Step] = []
var _clock := 0.0                  # where in their time we draw them, seconds
var _body: MobModel
var _proxy := PlayerView.Proxy.new()
var _armor: MeshInstance3D
var _item: MeshInstance3D
var _item_mat: ShaderMaterial
var _gun: Node3D
var _gun_mat: ShaderMaterial
var _gun_now := GunBody.Moment.new()
var _hands: GunHands               # what their hands do on it: the same as in their own eyes, seen only in the arms and the gun's parts
var _flash: MeshInstance3D
var _shot_t := 10.0                # seconds since their last shot
var _rounds := 0
var _act := ""
var _far := 0.0
var _bow: BowModel
var _bow_mat: ShaderMaterial
var _bow_now := BowBody.Moment.new()
var _label: Label3D
var _board: MeshInstance3D
var _held := -1
var _swings := 0
var _light_t := 0.0
var _dressed := []
var _steps := 0.0

func _ready() -> void: pass
func _exit_tree() -> void: pass
func _unhandled_input(_e: InputEvent) -> void: pass
func _physics_process(_dt: float) -> void: pass

func setup(w: VoxelWorld, their_id: int, their_name: String) -> void:
	world = w
	id = their_id
	called = their_name
	name = "Friend%d" % their_id
	_body = MobModel.new("player", 0.3)
	add_child(_body)
	_armor = MeshInstance3D.new()
	_armor.material_override = _body.mat
	_body.skel.add_child(_armor)
	_armor.skeleton = NodePath("..")
	_armor.skin = _body.mesh_instance.skin
	_item_mat = PlayerView.item_material()
	_item = MeshInstance3D.new()
	_item.material_override = _item_mat
	_body.add_hand().add_child(_item)
	_gun_mat = GunModel.flat_material()
	_bow_mat = GunModel.flat_material()
	_label = Label3D.new()
	_label.text = their_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, 2.15, 0)
	_label.pixel_size = 0.006
	_label.font_size = 40
	_label.outline_size = 10
	_label.modulate = Color(0.97, 0.94, 0.86)
	_label.outline_modulate = Color(0.08, 0.07, 0.06, 0.75)
	_label.shaded = false
	_label.no_depth_test = false
	add_child(_label)
	visible = false

func eye_height() -> float: return EYE_SNEAK if sneaking else EYE
func eye_position() -> Vector3: return position + Vector3(0, eye_height(), 0)
func riding() -> bool: return now.has(Wire.RIDE)

func knockback(horizontal: Vector3, up: float) -> void:
	if tell.is_valid(): tell.call(Wire.PUSH, {"way": horizontal, "up": up})

## a creature or a trap has got them: their own game takes it from their health (Survival), through their armour
func hurt(d: Dictionary) -> void:
	if not tell.is_valid() or dead or creative: return
	var out := {}
	for k in ["amount", "cause", "from", "fire", "air", "raw", "wear"]: if d.has(k): out[k] = d[k]
	if d.get("mob") is Mob and is_instance_valid(d.mob): out.mob = d.mob.net
	if snared > 0.0:
		out.snared = snared
		snared = 0.0
	tell.call(Wire.HURT, out)

## what they said last about how they stand
func hear(s: Wire.Step) -> void:
	if not _heard.is_empty() and s.ms <= _heard[-1].ms and _heard[-1].ms - s.ms < 5000: return      # (late, or twice)
	var jumped := _heard.is_empty() or s.pos.distance_to(_heard[-1].pos) > 8.0 or s.ms < _heard[-1].ms
	if jumped: _heard.clear()
	_heard.append(s)
	if _heard.size() > KEEP: _heard.pop_front()
	now = s
	sneaking = s.has(Wire.SNEAK); sprinting = s.has(Wire.SPRINT); on_ground = s.has(Wire.GROUND); in_water = s.has(Wire.WATER)
	flying = s.has(Wire.FLY); on_ladder = s.has(Wire.LADDER); dead = s.has(Wire.DOWN)
	if jumped:
		_clock = s.ms / 1000.0 - BEHIND
		_swings = s.swings
		_set_at(s.pos, s.yaw, s.pitch, 0.0)
	position_known = true

## on the way to another dimension: nobody sees them or goes for them until they say where they are
func off() -> void:
	_heard.clear()
	position_known = false
	dead = true
	visible = false

func dress(ids: Array, fitted: Array) -> void:
	armor = ids
	att = fitted
	_held = -1
	if ids != _dressed:
		_dressed = ids.duplicate()
		_armor.mesh = MobModel.armor_mesh(_body, ids)

func _set_at(p: Vector3, y: float, pi_: float, dt: float) -> void:
	if dt > 0.0: vel = vel.lerp((p - position) / dt, minf(1.0, dt * 14.0))
	else: vel = Vector3.ZERO
	position = p
	yaw = y
	pitch = pi_

func _process(dt: float) -> void:
	if _heard.is_empty(): return
	var newest: float = _heard[-1].ms / 1000.0
	# their clock runs on here, a little faster or slower to stay BEHIND the newest word
	var off := newest - BEHIND - _clock
	if absf(off) > 0.6: _clock = newest - BEHIND
	else: _clock += dt * clampf(1.0 + off * 1.5, 0.7, 1.4)
	while _heard.size() > 2 and _heard[1].ms / 1000.0 <= _clock: _heard.pop_front()
	var a := _heard[0]
	var b := _heard[mini(1, _heard.size() - 1)]
	var k := clampf((_clock - a.ms / 1000.0) / maxf((b.ms - a.ms) / 1000.0, 0.001), 0.0, 1.0)
	_set_at(a.pos.lerp(b.pos, k), lerp_angle(a.yaw, b.yaw, k), lerpf(a.pitch, b.pitch, k), dt)
	# (how far the hands are goes on evenly between two words; a new round begins with the next)
	_act = a.act
	_far = lerpf(a.far, b.far if b.act == a.act and b.far >= a.far else 1.0 if b.act == a.act else a.far, k)
	visible = not dead
	if dead: return
	_hold()
	_pose(dt)
	_footsteps(dt)
	var cam := get_viewport().get_camera_3d()
	_label.visible = cam != null and not sneaking and cam.global_position.distance_to(global_position) < NAME_FAR
	_light_t -= dt
	if _light_t <= 0.0: _light()

func _hold() -> void:
	if now.held == _held: return
	_held = now.held
	if _gun != null: _gun.queue_free()
	_gun = null
	_hands = null
	_item.mesh = null
	_proxy.holding = _held > 0
	_proxy.tool = String(Data.items.get(_held, {}).get("tool", {}).get("type", "")) if _held > 0 else ""
	if _held <= 0: return
	if PlayerView.is_bow(_held):
		_proxy.holding = false
		if _bow == null:
			_bow = BowModel.new(_bow_mat)
			_body.skel.add_child(_bow)
	elif Guns.is_gun({"id": _held}):
		var parts := {}
		_gun = PlayerView.gun_in_hand(_held, att, _gun_mat, parts)
		_body.skel.add_child(_gun)
		_hands = GunHands.new(_gun_mat)
		_hands.visible = false
		_gun.add_child(_hands)
		_hands.as_it_is(now.step, now.jam, now.rounds)
		_hands.take_up(_held, parts)
		_rounds = now.rounds
		_flash = PlayerView._mi(GunModel.flash_mesh(), PlayerView.flash_material())
		_gun.add_child(_flash)
		_flash.position = GunModel.meshes(_held).muzzle
		_flash.visible = false
		_gun_now = GunBody.Moment.new()
		_gun_now.kind = String(Guns.spec(_held).get("kind", ""))
		_gun_now.left = 0.0 if _gun_now.kind in GunBody.PISTOLS else 1.0
	else:
		_item.mesh = ItemMesh.for_item(_held)
		_item.transform = PlayerView.item_in_hand(_held)

func _toward(what: String, on: bool, k: float) -> void:
	var v: float = _proxy.get(what)
	var to := 1.0 if on else 0.0
	v += (to - v) * k
	_proxy.set(what, to if absf(to - v) < 0.004 else v)

func _pose(dt: float) -> void:
	var k := minf(1.0, dt * PlayerView.MOVE_EASE)
	var ride := riding()
	var wet := in_water and not on_ground and not ride
	var climbs := now.has(Wire.LADDER) and not on_ground
	_toward("crouch", sneaking and not ride and not climbs and not wet, k)
	_toward("ride", ride, k)
	_toward("swim", wet and not climbs, k)
	_toward("climb", climbs, k)
	_toward("eat", now.has(Wire.EAT), k)
	_toward("fall", not on_ground and not wet and not climbs and not flying and not ride, k)
	if climbs: _proxy.climb_y += vel.y * dt
	_proxy.global_position = global_position
	_proxy.yaw = yaw + PI
	_proxy.hspeed = 0.0 if ride else Vector2(vel.x, vel.z).length()
	_proxy.vel_y = vel.y
	_proxy.on_ground = on_ground
	_proxy.look_at = eye_position() + look_dir() * 10.0
	_shot_t += dt
	if now.swings != _swings:
		_swings = now.swings
		_proxy.attack_anim = 1.0
		if _hands != null and now.rounds < _rounds:
			_shot_t = 0.0
			_hands.shots += 1
			_hands.struck += 1
	_rounds = now.rounds
	_proxy.attack_anim = maxf(0.0, _proxy.attack_anim - dt * 3.0)
	_proxy.hurt = maxf(0.0, _proxy.hurt - dt)
	var bow := PlayerView.is_bow(_held)
	_proxy.aim += ((maxf(1.0 if now.has(Wire.AIM) else 0.0, PlayerView.CARRY_AIM) if _gun != null else 0.0) - _proxy.aim) * minf(1.0, dt * 12.0)
	_proxy.aim_pitch = pitch
	if _bow != null: _bow.visible = bow
	if bow:
		_bow_now.raised = move_toward(_bow_now.raised, 1.0 if now.has(Wire.DRAW) else 0.0, dt * 5.0)
		_bow_now.pull = move_toward(_bow_now.pull, 1.0 if now.has(Wire.DRAW) else 0.0, dt * (1.2 if now.has(Wire.DRAW) else 12.0))
		_bow_now.pitch = pitch
		BowBody.reach(_body, _bow_now)
	elif _gun != null:
		var at_eye := clampf((_proxy.aim - PlayerView.CARRY_AIM) / (1.0 - PlayerView.CARRY_AIM), 0.0, 1.0)
		_hands_do(dt)
		# (levelled for a shot from the hip too, and a moment longer)
		_gun_now.aimed = maxf(at_eye, smoothstep(0.0, 0.08, _shot_t) * (1.0 - smoothstep(0.6, 0.85, _shot_t)))
		_gun_now.low = 1.0 - smoothstep(0.0, 1.0, at_eye)
		_gun_now.pitch = pitch
		_gun_now.kick = maxf(0.0, _proxy.attack_anim * 2.0 - 1.0)
		GunBody.reach(_body, _gun_now, dt)
	else: _body.reach = {}
	_body.animate(_proxy, dt)
	if bow: BowBody.hold(_body, _bow, _bow_now)
	elif _gun != null: GunBody.hold(_body, _gun, _gun_now)
	_skate(ride)

## their hands on the gun, as they have them (GunHands moves the gun's parts with them)
func _hands_do(dt: float) -> void:
	var g := Guns.spec(_held)
	var pistol := _gun_now.kind in GunBody.PISTOLS
	_hands.act = _act
	_hands.p = _far
	if _act != "": _hands.long = Guns.takes_long(g, _act)
	_hands.as_it_is(now.step, now.jam, now.rounds)
	_hands.both = not pistol or (not g.has("lock") and not on_ladder and (now.has(Wire.AIM) if _gun_now.kind == "revolver" else not sprinting))
	_hands.step(dt)
	_hands.place(Transform3D(_hands.drawn_turn, Vector3(0.24, -0.22, -0.42) + _hands.drawn_at) * _hands.moved)
	_hands.tell(_gun_now)
	_gun_now.moved = _hands.moved
	_gun_now.left = move_toward(_gun_now.left, 1.0 if _hands.act != "" or _hands.both else 0.0, dt * 7.0)
	_flash.visible = _shot_t < 0.06 and not "muzzle" in att
	if _flash.visible: _flash.transform = Transform3D(Basis(Vector3.BACK, randf() * TAU), _flash.position)

func _skate(on: bool) -> void:
	if on and _board == null:
		_board = MeshInstance3D.new()
		_board.mesh = MobModel._model("skateboard").mesh
		_board.material_override = _body.mat
		add_child(_board)
	if _board == null: return
	_board.visible = on
	_board.transform = Transform3D(Basis(Vector3.UP, yaw + PI), Vector3(0, 0.02, 0))
	_body.position.y = 0.16 if on else 0.0

## you hear them walk
func _footsteps(dt: float) -> void:
	var v := Vector2(vel.x, vel.z).length()
	if not on_ground or v < 0.5 or riding(): return
	_steps += v * dt
	if _steps < (2.6 if sprinting else 2.0): return
	_steps = 0.0
	var under := world.get_block(floori(position.x), floori(position.y - 0.2), floori(position.z))
	if under != Blocks.AIR:
		Events.emit_event("sfx", {"name": "step", "pos": position, "mat": YearSigns.ground(world, position, under), "vol": 0.2 if sneaking else 0.5})

func _light() -> void:
	_light_t = 0.25
	var l := world.light_for_things(eye_position())
	var hand := Interaction.hand_light_of(maxi(_held, 0)) / 15.0
	var level := maxf(maxf(maxf(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0), hand), 0.06)
	for m in [_item_mat, _gun_mat, _bow_mat]: m.set_shader_parameter("light_level", level)
	_proxy.sky = l.x / 15.0
	_proxy.blk = maxf(l.y / 15.0, hand)

func struck() -> void:
	_proxy.hurt = 0.35
