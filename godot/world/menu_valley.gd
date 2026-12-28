class_name MenuValley
extends Node3D
## The living valley behind the main menu (docs/design/MAIN-MENU.md): one fixed place in one fixed world, drawn by the
## game itself at the player's own settings. main.gd builds the land, as for any world but with nobody in it; this is
## what's special to the menu: the camera's slow drift, the hours, and who is there. assets/data/menu_valley.json says where.

const FILE := "res://assets/data/menu_valley.json"
const DISTANCE := 6                    # chunks drawn at most; the far land carries on from there
## [seconds, hour at the start]: a long golden evening, dusk, a short night, dawn, and the day flies past
const HOURS := [[95.0, 0.718], [30.0, 0.742], [30.0, 0.775], [16.0, 0.830], [34.0, 1.205], [22.0, 1.300], [0.0, 1.718]]
const LIFE_RANGE := 70.0
const SHOWER_EVERY := 3
const SHOWER := [30.0, 38.0, 60.0, 72.0]   # seconds into the loop: it starts, falls evenly, thins out, is over
const SHOWER_RAIN := 0.42              # light: the low sun still shines through it
const WIDEST := 1.85                   # the widest window shape (width over height) that shows more to the sides

var spot := {}
var camera := Camera3D.new()
var world: VoxelWorld
var hour := 0.718
var days := 1
var clock := 0.0                       # seconds since the menu opened
var leaving := -1.0                    # 0..1 while the camera glides down to the water, -1 before
var shown := false                     # the menu has faded from its picture to the valley
var going_to := {}                     # the world that opens at the end of the way in
var _along := 0.0
var _life: Array = []                  # Beings, once their ground is there
var _waiting: Array = []               # [kind, x, z] still to be set down
var _fire: Campfire = null
var _heron: Heron = null
var _rain_fx: CPUParticles3D = null
var rain := 0.0                         # 0..1 now: a light rain passes in one loop of three
var shower := randi() % SHOWER_EVERY    # which of three loops has it: one visit to the menu in three sees it early

## somebody in the valley: a body from MobModel and what its animation reads
class Being:
	extends Node3D
	var body: MobModel
	var me := PlayerView.Proxy.new()
	var t := randf() * 20.0
	var act_t := 6.0 + randf() * 10.0
	var home := Vector3.ZERO
	var fire := Vector3.INF

	func _init(kind: String, half_w: float) -> void:
		body = MobModel.new(kind, half_w)
		add_child(body)
		me.type = kind
		me.looking = false

	func live(dt: float, eye: Vector3) -> void:
		t += dt
		act_t -= dt
		me.global_position = global_position
		if fire != Vector3.INF:
			# by the fire: mostly at the flames, now and then up at whoever is watching, or out over the water
			if act_t <= 0.0:
				act_t = 5.0 + randf() * 9.0
				me.looking = true
				var r := randf()
				me.look_at = fire if r < 0.55 else (eye if r < 0.75 else fire + Vector3(randf_range(-20, 20), 1.0, 20.0))
		body.animate(me, dt)

static func spot_data() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return d if d is Dictionary else {}

## whether the menu shows the living valley or the still picture of it ("auto": the picture on Low)
static func wanted() -> bool:
	if DisplayServer.get_name() == "headless": return false
	var how := String(Settings.get_value("menu_scene"))
	return how == "living" or (how == "auto" and Settings.get_value("shadows") != "off")

## a very wide window shows less above and below instead of more to the sides, where nobody chose what stands
static func fov_for(fov: float, shape: float) -> float:
	return fov if shape <= WIDEST else rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * WIDEST / shape))

func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)
	camera.fov = fov_for(float(spot.get("fov", 60)), size.x / maxf(size.y, 1.0))

func _init(data := {}) -> void:
	name = "MenuValley"
	spot = data if not data.is_empty() else spot_data()
	add_child(camera)
	camera.far = 1000.0
	camera.near = 0.05
	_fit_camera()
	hour = HOURS[0][1]

func setup(w: VoxelWorld) -> void:
	world = w
	CloudSky.blown = 0.0
	Breeze.carried = Vector2.ZERO; Breeze.set_out()
	_waiting = (spot.get("graze", []) as Array).duplicate()
	_place_camera()
	camera.make_current()

func eye() -> Vector3:
	return camera.global_position if camera.is_inside_tree() else camera.position

## the land round the camera is there (the menu then fades from its picture to the valley)
func ready_to_show() -> bool:
	if world == null: return false
	var m := world.meshed_around(eye(), mini(world.render_distance, 4), true)
	return m.y > 0 and m.x >= m.y and _waiting.is_empty() and _fire != null

func update(dt: float) -> void:
	clock += dt
	if leaving >= 0.0: leaving = minf(1.0, leaving + dt / 1.1)
	var h := hour_at(clock)
	days = 1 + int(h)
	hour = fposmod(h, 1.0)
	_fit_camera()
	_place_camera()
	_set_down()
	rain = rain_at(clock, shower)
	_let_it_rain()
	if _heron != null: _heron.live(dt, rain > 0.15 or hour > 0.79 or hour < 0.23)
	MobModel.share_light(world)
	for b: Being in _life:
		b.me.sky = 1.0
		b.live(dt, eye())

static func loop_seconds() -> float:
	var sum := 0.0
	for h in HOURS: sum += float(h[0])
	return sum

## the hour after so many seconds on the menu; whole numbers are days gone by
static func hour_at(seconds: float) -> float:
	var whole := floorf(seconds / loop_seconds())
	var left := seconds - whole * loop_seconds()
	for i in HOURS.size() - 1:
		if left <= float(HOURS[i][0]):
			var k := left / float(HOURS[i][0])
			return whole + lerpf(HOURS[i][1], HOURS[i + 1][1], k)
		left -= float(HOURS[i][0])
	return whole + float(HOURS[-1][1])

## how hard it rains after so many seconds on the menu
static func rain_at(seconds: float, which: int) -> float:
	var whole := floorf(seconds / loop_seconds())
	if posmod(int(whole), SHOWER_EVERY) != which: return 0.0
	var t := seconds - whole * loop_seconds()
	return SHOWER_RAIN * smoothstep(SHOWER[0], SHOWER[1], t) * (1.0 - smoothstep(SHOWER[2], SHOWER[3], t))

func _let_it_rain() -> void:
	if _rain_fx == null:
		if rain <= 0.0: return
		_rain_fx = Weather.particles(false)
		_rain_fx.amount = maxi(1, Settings.scaled_count(Weather.RAIN_AMOUNT / 2, Settings.particle_density()))
		_rain_fx.preprocess = 0.0
		add_child(_rain_fx)
	_rain_fx.emitting = rain > 0.10
	Weather.fall(_rain_fx, rain, Weather.slant(0.35, false))
	_rain_fx.position = camera.position + Vector3(-sin(camera.rotation.y), 0, -cos(camera.rotation.y)) * 8.0 + Vector3(0, 8, 0)

## 0..1 along the way after so many seconds: there, a rest, back, a rest, easing in and out
static func way_at(seconds: float, one_way: float, rest: float) -> float:
	var t := fposmod(seconds, (one_way + rest) * 2.0)
	var back := t > one_way + rest
	var k := clampf((t - (one_way + rest if back else 0.0)) / one_way, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	return 1.0 - k if back else k

func _place_camera() -> void:
	var a: Dictionary = spot.get("from", {}); var b: Dictionary = spot.get("to", a)
	_along = way_at(clock, float(spot.get("seconds", 50)), float(spot.get("rest", 4)))
	var at := _v3(a.at).lerp(_v3(b.at), _along)
	var yaw := deg_to_rad(lerpf(float(a.yaw), float(b.yaw), _along))
	var pitch := deg_to_rad(lerpf(float(a.pitch), float(b.pitch), _along))
	# a hand's sway, not a rail
	at += Vector3(sin(clock * 0.23) * 0.10, sin(clock * 0.31 + 1.0) * 0.07, cos(clock * 0.19) * 0.10)
	yaw += sin(clock * 0.17) * 0.006
	pitch += sin(clock * 0.21 + 2.0) * 0.004
	if leaving > 0.0:
		var k := leaving * leaving * (3.0 - 2.0 * leaving)
		at += Vector3(-sin(yaw), 0, -cos(yaw)) * 9.0 * k + Vector3.DOWN * 3.2 * k
		pitch += 0.10 * k
	camera.position = at
	camera.rotation = Vector3(pitch, yaw, 0)

static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

## the ground's height at a place, or -1 while its chunk isn't there
func _ground(x: float, z: float) -> float:
	var h := MobLight.height_at(world, floori(x), floori(z))
	return -1.0 if h >= 999 else float(h + 1)

## sets everyone down as soon as there is ground to stand on
func _set_down() -> void:
	if _fire == null and spot.has("fire"):
		var f := Vector3(float(spot.fire[0]), 0, float(spot.fire[1]))
		f.y = _ground(f.x, f.z)
		if f.y >= 0.0: _light_fire(f)
	if _heron == null and spot.has("heron"):
		var a := Vector3(float(spot.heron[0][0]), 0, float(spot.heron[0][1]))
		var b := Vector3(float(spot.heron[1][0]), 0, float(spot.heron[1][1]))
		var bed := _ground(b.x, b.z)
		if bed >= 0.0:
			a.y = Blocks.SEA + Blocks.fluid_height(Blocks.WATER, 0)
			b.y = a.y
			_heron = Heron.new(a, b, a.y - bed)
			add_child(_heron)
	for i in range(_waiting.size() - 1, -1, -1):
		var w: Array = _waiting[i]
		var y := _ground(float(w[1]) + 0.5, float(w[2]) + 0.5)
		if y < 0.0: continue
		_waiting.remove_at(i)
		var b := Being.new(String(w[0]), 0.45)
		b.position = Vector3(float(w[1]) + 0.5, y, float(w[2]) + 0.5)
		b.me.yaw = randf() * TAU
		_add(b)

func _add(b: Being) -> void:
	b.home = b.position
	add_child(b)
	_life.append(b)

func _light_fire(at: Vector3) -> void:
	_fire = Campfire.new()
	_fire.position = at
	add_child(_fire)
	# you, sitting where the camera sees your face and the fire lights it, and a Mossling close by
	var side := Vector3(cos(camera.rotation.y), 0, -sin(camera.rotation.y))
	var away := Vector3(-sin(camera.rotation.y), 0, -cos(camera.rotation.y))
	for who in [["player", side * -1.5 + away * 0.25, 0.3], ["mossling", side * -0.62 + away * 1.3, 0.3]]:
		var b := Being.new(who[0], who[2])
		b.position = at + who[1]
		var y := _ground(b.position.x, b.position.z)
		if y >= 0.0: b.position.y = y
		var to := at - b.position
		b.me.yaw = atan2(to.x, to.z)
		b.body.yaw_s = b.me.yaw
		b.fire = at + Vector3(0, 0.3, 0)
		b.me.blk = 0.45
		if who[0] == "player":
			b.me.sit = 1.0
			_wear(b)
		_add(b)

## you wear what you last wore: the armour in your most recent world's save
func _wear(b: Being) -> void:
	var worlds := Game.list_worlds()
	if worlds.is_empty(): return
	var path := "%s/%s/player.json" % [Game.WORLDS_DIR, worlds[0].get("id", "")]
	if not FileAccess.file_exists(path): return      # made, but never played
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary: return
	var inv := Inventory.new()
	inv.load_dict(d.get("inventory", {}))
	var ids := []
	for s in inv.armor: ids.append(0 if s == null else int(s.id))
	var armor := MeshInstance3D.new()
	armor.mesh = MobModel.armor_mesh(b.body, ids)
	armor.material_override = b.body.mat
	b.body.skel.add_child(armor)
	armor.skeleton = NodePath("..")
	armor.skin = b.body.mesh_instance.skin
