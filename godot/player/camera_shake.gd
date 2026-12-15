class_name CameraShake
extends RefCounted
## Camera shake (port of the web version's applyShake): getting hurt, gunfire, explosions, roars and
## thunder add "trauma" (0..1), which decays; the camera's offset grows with trauma² and follows smooth
## waves, so small knocks stay subtle. Turning view bobbing off turns it off. Listens on the event bus
## (the same moments the controller rumbles for): "player_hurt", and "sfx" gun_*, boom, roar, thunder.

const DECAY := 1.5            # trauma lost a second
const ROT := 0.035            # radians at full trauma
const MOVE := 0.06            # blocks at full trauma

var trauma := 0.0
var _time := 0.0
var _origin := Callable()     # → the listener's position, for how near a sound is
var _recoil := {}             # gun kind → recoil (guns.json)

func _init(origin: Callable) -> void:
	_origin = origin
	var guns: Dictionary = Data.tables.get("guns", {})
	for g in guns.values():
		_recoil[String(g.get("kind", ""))] = float(g.get("recoil", 0.03))
	Events.on("player_hurt", _on_hurt)
	Events.on("sfx", _on_sfx)

func stop() -> void:
	Events.off("player_hurt", _on_hurt)
	Events.off("sfx", _on_sfx)

func add(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)

## this frame's offset: x yaw, y pitch (radians), z sideways, w up (blocks); zero when bobbing is off
func step(dt: float) -> Vector4:
	_time += dt
	if trauma <= 0.0:
		return Vector4.ZERO
	var k := trauma * trauma if bool(Settings.get_value("view_bobbing")) else 0.0
	trauma = maxf(0.0, trauma - dt * DECAY)
	if k <= 0.0:
		return Vector4.ZERO
	return Vector4(_wave(23.0, 1.0) * ROT * k, _wave(29.0, 4.0) * ROT * k,
		_wave(31.0, 7.0) * MOVE * k, _wave(37.0, 2.0) * MOVE * k)

func _wave(f: float, o: float) -> float:
	return sin(_time * f + o) * 0.6 + sin(_time * f * 2.3 + o * 1.7) * 0.4

func _on_hurt(d: Dictionary) -> void:
	add(minf(0.7, 0.15 + float(d.get("amount", 1.0)) * 0.05))

func _on_sfx(d: Dictionary) -> void:
	var n := String(d.get("name", ""))
	if n.begins_with("gun_"):
		# a suppressed shot (quieter) kicks the same: the recoil is the gun's
		add(float(_recoil.get(n.trim_prefix("gun_"), 0.03)) * 2.5)
	elif n == "boom":
		add(0.5 * _nearness(d, 30.0))
	elif n == "roar":
		add(0.6 * _nearness(d, 45.0))
	elif n == "thunder":
		add(0.25)

## 1 right here … 0 at `reach` blocks or further (a sound without a position counts as near)
func _nearness(d: Dictionary, reach: float) -> float:
	if not d.has("pos") or not _origin.is_valid():
		return 0.8
	var here: Vector3 = _origin.call()
	return clampf(1.0 - here.distance_to(Vector3(d.pos)) / reach, 0.0, 1.0)
