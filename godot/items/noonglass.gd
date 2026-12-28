class_name Noonglass
extends Node3D
## The Noonglass (docs/design/NOONWELL.md): a lens from a Noonwell. Carried under the open sky it fills with the sun, as fast as the
## sun stands high (a day at the equator, longer in a winter, never in a polar night). Full, it lets a noon out once: LASTS
## seconds of daylight round you, wherever you are, and what the sun burns, burns. How full it is is its "dur".

const FULL := 300.0              # seconds under a sun straight above
const LASTS := 10.0
const REACH := 11.0
const BURNS := 0.6               # seconds between two burns, 2 health each: as the sun does it (mob.gd)
const SHOVE := 8.0               # and they reel back from it: this fast, the first time half as fast again

var main: Node
var left := 0.0                  # seconds of noon still to come
var _drop := 0.0                 # sun gathered, in parts of the glass's hundred
var _burn_t := 0.0
var _light := OmniLight3D.new()


func _init() -> void:
	name = "Noonglass"
	process_physics_priority = 20    # after the creatures: their own tick puts their flames out
	_light.light_color = Color(1.0, 0.95, 0.82)
	_light.omni_range = REACH + 5.0
	_light.omni_attenuation = 0.7
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)


static func id() -> int:
	return int(Data.item_ids.get("NOONGLASS", -1))


func setup(m: Node) -> void:
	main = m
	Events.on("noonglass_used", _on_used)


func _exit_tree() -> void:
	Events.off("noonglass_used", _on_used)


## how strong the noon is now, 0 .. 1
func noon() -> float:
	return smoothstep(LASTS, LASTS - 0.35, left) * smoothstep(0.0, 1.8, left)


## the light it gives the land, as a torch in your hand would (0 .. 15)
func level() -> int:
	return roundi(15.0 * noon()) if left > 0.0 else 0


func under_sky() -> bool:
	var e: Vector3 = main.player.eye_position()
	return (main.dims == null or main.dims.dim == Dims.OVER) and MobLight.open_sky(main.world, floori(e.x), floori(e.y), floori(e.z))


func _physics_process(dt: float) -> void:
	if main == null or main.player == null or main.world == null or not Game.simulating(): return
	_fill(dt)
	if left <= 0.0: return
	left = maxf(0.0, left - dt)
	var k := noon()
	_light.visible = left > 0.0
	_light.light_energy = 2.2 * k
	_light.global_position = main.player.eye_position() + Vector3(0, 0.7, 0)
	_scorch(dt, k)


func _fill(dt: float) -> void:
	var s: Vector3 = main.noonwells.sun()
	if s == Vector3.ZERO or not under_sky(): return
	_drop += dt * s.y * 100.0 / FULL
	if _drop < 1.0: return
	_drop -= 1.0
	for st in main.inventory.slots:              # one after the other, the first that isn't full
		if st == null or int(st.id) != id(): continue
		var most := int(Items.info(id()).dur)
		if int(st.get("dur", most)) >= most: continue
		st.dur = int(st.dur) + 1
		if int(st.dur) >= most: Events.emit_event("toast", {"text": "The Noonglass is full of sun."})
		main.inventory.changed()
		return


func _on_used(d: Dictionary) -> void:
	if left > 0.0 or main == null: return
	var most := int(Items.info(id()).dur)
	var s: Dictionary = d.stack
	if int(s.get("dur", most)) < most:
		Events.emit_event("toast", {"text": "The Noonglass is %d%% full. Carry it under the open sky by day." % (int(s.dur) * 100 / most)})
		return
	if Game.daylight > 0.75 and under_sky():
		Events.emit_event("toast", {"text": "It's day already. Keep the noon for the dark."})
		return
	if not main.interaction.creative():
		s.dur = 0
		main.inventory.changed()
	left = LASTS
	_burn_t = 0.0
	Events.emit_event("sfx", {"name": "chime", "vol": 0.7})


func _scorch(dt: float, k: float) -> void:
	if main.mobs == null or k < 0.3: return
	_burn_t -= dt
	var now := _burn_t <= 0.0
	if now: _burn_t = BURNS
	var eye: Vector3 = main.player.eye_position()
	for m: Mob in main.mobs.mobs.duplicate():
		if not m.alive() or not (m.type == "zombie" or bool(m.def.get("burns", false))): continue
		var to: Vector3 = m.body.pos + Vector3(0, m.body.height * 0.7, 0) - eye
		if to.length() > REACH or m.body.in_liquid: continue
		if now: m.set_meta("noon", to.length() < 0.5 or not _walled(eye, to))
		if not m.get_meta("noon", false): continue
		m.burn = 1.0
		if randf() < dt * 14.0: main.mobs.fx.fire(m.body.pos + Vector3((randf() - 0.5) * m.body.half_w * 2.0, randf() * m.body.height, (randf() - 0.5) * m.body.half_w * 2.0))
		if not now: continue
		var flat := Vector2(to.x, to.z)
		if flat.length() < REACH * 0.7 and flat.length() > 0.01: m.kb = flat.normalized() * SHOVE * m.gives() * (1.5 if left > LASTS - BURNS else 1.0)
		m.hp -= 2.0
		m.hurt = maxf(m.hurt, 0.2)
		if m.hp <= 0.0: main.mobs.kill(m, true)


func _walled(eye: Vector3, to: Vector3) -> bool:
	var hit: Dictionary = main.world.raycast(eye, to.normalized(), to.length(), false, true)
	return not hit.is_empty() and Blocks.opaque[int(hit.id)] == 1
