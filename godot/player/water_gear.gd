class_name WaterGear
extends Node3D
## What the Mire Warden leaves you, at work (docs/design/MIRE-WARDEN.md):
##   Mireplate         (armour material 5) for the water: every piece worn adds BREATH_PIECE seconds of air and
##                     SWIM_PIECE of swimming speed, and the full set lets you see far under water.
##   Warden's Lantern  (made from the Drowned Core) in your hand it lights what's round you, and under water it pushes
##                     the murk back. Used, it sends out the Warden's own pulse through the water you're in, or the
##                     water you point at: PULSE_DMG to every hostile creature touching water within PULSE_R.
## main.gd owns one (main.water_gear) while a world is open.

const MIREPLATE := 5
const BREATH_PIECE := 5.0
const SWIM_PIECE := 0.12
const PULSE_R := 10.0
const PULSE_DMG := 8.0
const PULSE_EVERY := 6.0
const CLEAR_FOR := 4.0             # and it pushes the murk back that long
const PULSE_OUT := 0.45            # seconds for the light to run out to its edge

var main: Node
var wait := 0.0                    # seconds until the lantern has gathered its light again
var _pulse := -1.0                 # seconds since a pulse left, or -1
var _from := Vector3.ZERO
var _struck := {}                  # creatures this pulse has already hurt
var _lamp: OmniLight3D

func _init() -> void:
	name = "WaterGear"

func setup(m: Node) -> void:
	main = m
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(0.72, 1.0, 0.62)
	_lamp.omni_range = 11.0
	_lamp.shadow_enabled = false
	_lamp.visible = false
	add_child(_lamp)

static func lantern_id() -> int:
	return int(Data.item_ids.get("WARDEN_LANTERN", 212))

static func breath(inv: Inventory) -> float:
	return BREATH_PIECE * inv.armor_pieces(MIREPLATE) if inv != null else 0.0

static func swim(inv: Inventory) -> float:
	return 1.0 + SWIM_PIECE * inv.armor_pieces(MIREPLATE) if inv != null else 1.0

func holding() -> bool:
	return main != null and main.interaction != null and main.interaction.held_id() == lantern_id()

## how much farther you see under water: 1 is as always
func sight() -> float:
	var k := 1.6 if holding() else 1.0
	if main.inventory != null and main.inventory.armor_pieces(MIREPLATE) >= 4:
		k += 1.2
	# its pulse clears the water round you for a few seconds
	k += 1.2 * smoothstep(PULSE_EVERY - CLEAR_FOR, PULSE_EVERY - CLEAR_FOR + 1.5, wait)
	return k

## the lantern used: true if a pulse went out
func use_lantern() -> bool:
	var p: Player = main.player
	if wait > 0.0:
		return false
	var at := p.position + Vector3(0, 0.6, 0)
	if not p.in_water and not p.head_in_water:
		var hit: Dictionary = main.world.raycast(p.eye_position(), p.look_dir(), 6.0, true)
		if hit.is_empty() or int(hit.id) != Blocks.WATER:
			Events.emit_event("toast", {"text": "Its light only runs through water", "kind": "warn"})
			return false
		at = Vector3(hit.pos) + Vector3(0.5, 0.5, 0.5)
	wait = PULSE_EVERY
	_pulse = 0.0
	_from = at
	_struck.clear()
	Events.emit_event("player_swing", {})
	Events.emit_event("sfx", {"name": "chime", "pos": at, "pitch": 0.5, "vol": 0.8})
	Events.emit_event("sfx", {"name": "fireball", "pos": at, "pitch": 0.7, "vol": 0.8})
	return true

static func in_water(w: VoxelWorld, p: Vector3) -> bool:
	for dy in [0.2, 1.0]:
		if w.get_block(floori(p.x), floori(p.y + dy), floori(p.z)) == Blocks.WATER:
			return true
	return false

func _process(dt: float) -> void:
	if main == null or main.world == null or main.player == null or not Game.simulating():
		return
	wait = maxf(0.0, wait - dt)
	main.player.swim_boost = swim(main.inventory)
	var held := holding()
	_lamp.visible = held or _pulse >= 0.0
	if _lamp.visible:
		_lamp.global_position = main.player.eye_position() + main.player.look_dir() * 0.5
		# dim while it gathers its light again
		_lamp.light_energy = lerpf(1.3, 0.6, wait / PULSE_EVERY) + (2.0 * (1.0 - _pulse / PULSE_OUT) if _pulse >= 0.0 and _pulse < PULSE_OUT else 0.0)
	if _pulse >= 0.0:
		_run(dt)

func _run(dt: float) -> void:
	_pulse += dt
	var r := PULSE_R * minf(1.0, _pulse / PULSE_OUT)
	var fade := clampf(1.0 - (_pulse - PULSE_OUT) / 0.5, 0.0, 1.0)
	main.world.set_water_glow(Vector4(_from.x, _from.z, r, 0.9 * fade))
	if _pulse <= PULSE_OUT + 0.05 and main.mobs != null:
		for m: Mob in main.mobs.mobs.duplicate():
			if m.alive() and m.hostile and not _struck.has(m) and m.body.pos.distance_to(_from) <= r and in_water(main.world, m.body.pos):
				_struck[m] = true
				main.mobs.hit(m, PULSE_DMG, _from, false)
	if fade <= 0.0:
		_pulse = -1.0
		_struck.clear()
		main.world.set_water_glow(Vector4.ZERO)

func _exit_tree() -> void:
	if _pulse >= 0.0 and main != null and is_instance_valid(main.world):
		main.world.set_water_glow(Vector4.ZERO)
