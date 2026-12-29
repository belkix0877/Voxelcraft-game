class_name HollowManager
extends Node
## The living part of a Drowned Hollow (world/hollows.gd; docs/design/MIRE-WARDEN.md), on the main thread:
## - near one, its water is murky: the pool, the flooded way in and the hall (VoxelWorld.set_murk; main thickens the
##   fog under it);
## - stepping well into the hall wakes the Mire Warden and seals the shaft you came up behind you;
## - at 75, 50 and 25% of its health it slams the floor, and 1.5 s later the water starts to rise 3 blocks (Tide);
## - die, leave or change dimension and the fight resets: the Warden goes, the water drains, the shaft opens;
## - beat it and the floor cracks where it fell: the water runs out, then the way is open for good (saved).
## A world saved in the middle of a fight is put right when you come near again (_tidy).

const TICK := 0.25
const NEAR := 110.0                 # from this far on a Hollow's water is murky
const WAKE_R := 10                  # this near the hall's middle, on your feet, you wake it (the shaft is at 13)
const STAGES: Array[float] = [0.75, 0.5, 0.25]
const TELL := 1.5
const RISE := 6.0
const STAND := 5.0                  # a tide stands at least this long before the next is called
const DRAIN := 8.0
const RESET_DRAIN := 1.5
const CLEARS_IN := 14.0             # seconds for the murk to go once the Warden is beaten
const RUBBLE := 8                   # cobble that falls beside you after each tide

var main: Node
var tide: Tide
var down := {}                      # "rx,rz" -> true: that Hollow's Warden is beaten
var boss_type := "warden"           # tests put another creature here
var stage := 0                      # tides called so far in this fight
var _fight := {}                    # {key, h, boss}
var _tell := -1.0                   # seconds until the called tide starts to rise
var _stood := 0.0                   # seconds since the last one was up
var _near := {}                     # the Hollow you're near
var _murk_r := 0.0                  # how far its murky water reaches from the middle of the hall; 0 once its Warden is beaten
var _tidied := {}                   # key -> true: looked over since you came near
var _open_after: Dictionary = {}    # the Hollow whose shaft opens once the water is gone
var _peace_told := false
var _reached := {}                  # key -> true: the journal knows you were there
var _t := 0.0
var folk: Everybody = null               # you, and friends in this world
var watching := false              # in a friend's world: only its murky water is shown here, the rest is the host's


func _init() -> void:
	name = "Hollows"


func setup(m: Node) -> void:
	main = m
	folk = Everybody.new(m)
	tide = Tide.new()
	add_child(tide)
	tide.setup(main.world, main.sim)
	tide.drained.connect(_on_drained)
	tide.risen.connect(_on_risen)
	for k in (Game.world_info.get("hollows", {}) as Dictionary).get("down", []):
		down[String(k)] = true


func to_dict() -> Dictionary:
	return {"down": down.keys()}


static func key_of(h: Dictionary) -> String:
	return "%d,%d" % [int(h.rx), int(h.rz)]


func fighting() -> bool:
	return not _fight.is_empty()


## how murky the water is at a place, 0..1 (the shader has the same circle)
func murk(p: Vector3) -> float:
	if _near.is_empty() or _murk_r <= 0.0:
		return 0.0
	return 1.0 - smoothstep(_murk_r, _murk_r + VoxelWorld.MURK_FADE, Vector2(p.x - int(_near.x), p.z - int(_near.z)).length())


func _process(dt: float) -> void:
	if main == null or main.world == null or main.player == null or not Game.simulating():
		return
	_t -= dt
	if _t <= 0.0:
		_t = TICK
		_look(_visitor())
	if fighting():
		_run(dt, folk.nearest(Vector3(int(_fight.h.x), int(_fight.h.y0), int(_fight.h.z))).position)
	elif _murk_r > 0.0 and down.has(key_of(_near)):
		# beaten: the murk draws back from the pool toward the hall, and every bit of its water is clear for good
		_murk_r = maxf(0.0, _murk_r - dt * Hollows.REACH / CLEARS_IN)
		_show_murk()


## who is nearest to a Hollow: you, unless only a friend is near one. While it's on, whoever is nearest to that one
func _visitor() -> Player:
	if fighting(): return folk.nearest(Vector3(int(_fight.h.x), int(_fight.h.y0), int(_fight.h.z)))
	var gen: WorldGen = main.world.gen
	if folk.others.is_empty() or gen.gen_version < 3 or gen.structures == null: return main.player
	var best: Player = main.player
	var d := INF
	for who: Player in folk.all():
		var h: Dictionary = gen.structures.hollows.nearest(who.position.x, who.position.z, NEAR)
		if h.is_empty(): continue
		var far := who.position.distance_to(Vector3(int(h.x), int(h.y0), int(h.z)))
		if far < d:
			d = far
			best = who
	return best


func _look(who: Player) -> void:
	var p := who.position
	var gen: WorldGen = main.world.gen
	if gen.gen_version < 3 or gen.structures == null or (main.dims != null and main.dims.dim != Dims.OVER):
		if fighting() or not _near.is_empty():
			# another dimension's blocks stand here now: nothing to drain or open, only to forget (_tidy does the rest later)
			_fight = {}
			_open_after = {}
			tide.let_go()
			_set_near({})
		return
	_set_near(gen.structures.hollows.nearest(p.x, p.z, NEAR))
	if watching: return
	if _near.is_empty() or not _loaded(_near):
		if not fighting() and tide.held:
			tide.let_go()
			_tidied.clear()
		return
	var key := key_of(_near)
	if not fighting() and not _tidied.has(key):
		_tidied[key] = true
		_tidy(_near)
	# the journal: you're down there, on the landing or in the hall
	if not _reached.has(key) and Vector2(p.x - int(_near.x), p.z - int(_near.z)).length() < Hollows.STAIR_U and absf(p.y - int(_near.y0)) < 5.0:
		_reached[key] = true
		Events.emit_event("barrow_reached", {"where": "hollow"})
	if not fighting() and not tide.held and not down.has(key):
		_wake(_near, who)


func _set_near(h: Dictionary) -> void:
	if h.get("x") == _near.get("x") and h.get("z") == _near.get("z"):
		return
	_near = h
	_tidied.clear()
	_murk_r = 0.0 if h.is_empty() or down.has(key_of(h)) else float(Hollows.REACH)
	_show_murk()


func _show_murk() -> void:
	main.world.set_murk(Vector3.ZERO if _murk_r <= 0.0 else Vector3(int(_near.x) + 0.5, int(_near.z) + 0.5, _murk_r))


## every chunk under the hall and its walls is loaded
func _loaded(h: Dictionary) -> bool:
	var r := Hollows.R + Hollows.WALL
	for dx in [-r, 0, r]:
		for dz in [-r, 0, r]:
			if not main.world.is_ready_at(int(h.x) + dx, int(h.z) + dz):
				return false
	return true


## puts right what a fight cut short left behind: a Warden, water, the seal over the shaft
func _tidy(h: Dictionary) -> void:
	_send_off(h)
	_empty(h, Hollows.chamber_centre(h), RESET_DRAIN)


func _send_off(h: Dictionary) -> void:
	if main.mobs == null:
		return
	for m: Mob in main.mobs.mobs.duplicate():
		if m.type in [boss_type, "lure"] and m.dead <= 0.0 and Vector2(m.body.pos.x - int(h.x), m.body.pos.z - int(h.z)).length() < Hollows.R + 4 and absf(m.body.pos.y - int(h.y0)) < Hollows.CHAMBER_H + 4:
			main.mobs.remove(m)


## drains the hall, then opens the shaft
func _empty(h: Dictionary, crack: Vector3i, seconds: float) -> void:
	_open_after = h
	if not tide.held:
		tide.hold(Hollows.chamber_centre(h), Hollows.R, Hollows.WATER_H)
	if tide.busy() or tide.has_water():
		tide.drain(crack, seconds)
	else:
		tide.let_go()
		_on_drained()


## each tide shakes loose stone from the roof: something to build with, beside you
func _on_risen() -> void:
	if not fighting():
		return
	_stood = 0.0
	if stage == 1:
		folk.tell_near(_fight.boss.body.pos, 40.0, "The water weakens your blows. Stand high, let it lunge and miss, then strike!")
	var p: Vector3 = folk.nearest(_fight.boss.body.pos).position
	main.mobs.sfx("break", p + Vector3(0, 4, 0), 1.0, {"mat": "stone"})
	for i in 2:
		Events.emit_event("spawn_drop", {"id": Hollows.COBBLE, "count": RUBBLE / 2, "pos": p + Vector3(randf() - 0.5, 2.5, randf() - 0.5) * Vector3(2, 1, 2)})


func _on_drained() -> void:
	if _open_after.is_empty():
		return
	var h := _open_after
	_open_after = {}
	_set_shaft(h, true)
	if down.has(key_of(h)):
		main.call_deferred("save_game")


## opens the shaft's top (a ladder and the free cell beside it) or seals it
func _set_shaft(h: Dictionary, open: bool) -> void:
	var y := int(h.y0) - 1
	for v in 2:
		var p := Hollows.at_uv(h, Hollows.R - 1, v)
		var is_shut: bool = main.world.get_block(p.x, y, p.y) == Blocks.DROWNED_SEAL
		if open and is_shut:
			if v == 0:
				main.world.set_block(p.x, y, p.y, Hollows.LADDER, int(Hollows.LADDER_FACING[h.dir]))
			else:
				main.world.set_block(p.x, y, p.y, Blocks.AIR)
		elif not open and not is_shut:
			main.world.set_block(p.x, y, p.y, Blocks.DROWNED_SEAL)


# ───────────────────────── the fight ─────────────────────────

func _wake(h: Dictionary, who: Player) -> void:
	var p := who.position
	if main.mobs == null or not MobManager.has_type(boss_type) or folk.down(who):
		return
	var from_mid := Vector2(p.x - int(h.x) - 0.5, p.z - int(h.z) - 0.5)
	if from_mid.length() > WAKE_R or p.y < int(h.y0) - 0.5 or p.y > int(h.y0) + 4 or not who.on_ground:
		return
	if Game.difficulty() == "peaceful":
		if not _peace_told:
			_peace_told = true
			folk.tell(who, "Something huge sleeps under the mud. It won't wake on Peaceful.")
		return
	# it rises across the hall from you, not on top of you
	var away := -from_mid.normalized() if from_mid.length() > 1.0 else Vector2(-float(h.dir.x), -float(h.dir.y))
	var boss: Mob = main.mobs.spawn(boss_type, Vector3(int(h.x) + 0.5 + away.x * 5.0, int(h.y0), int(h.z) + 0.5 + away.y * 5.0))
	if boss == null:
		return
	boss.yaw = atan2(-away.x, -away.y)
	boss.target_yaw = boss.yaw
	boss.angry = 30.0
	boss.set("arena", h)
	boss.set("tide", tide)
	stage = 0
	_tell = -1.0
	_fight = {"key": key_of(h), "h": h, "boss": boss}
	_set_shaft(h, false)
	tide.hold(Hollows.chamber_centre(h), Hollows.R, Hollows.WATER_H)
	main.mobs.sfx("boom", Vector3(int(h.x), int(h.y0) + 1, int(h.z)), 0.6)
	folk.tell_near(boss.body.pos, 40.0, "Stone grinds shut below you. The Mire Warden wakes.")


func _run(dt: float, p: Vector3) -> void:
	var h: Dictionary = _fight.h
	var boss = _fight.boss
	if is_instance_valid(boss) and boss.dead > 0.0:
		_victory(boss)
		return
	var out := Vector2(p.x - int(h.x), p.z - int(h.z)).length() > Hollows.R + 6 or p.y > int(h.y0) + Hollows.CHAMBER_H + 5 or p.y < int(h.y0) - 6
	if not is_instance_valid(boss) or out or folk.all_down():
		_reset()
		return
	# whatever happened to it, it fights in its hall
	var bp: Vector3 = boss.body.pos
	if Vector2(bp.x - int(h.x) - 0.5, bp.z - int(h.z) - 0.5).length() > Hollows.R + 1.5 or bp.y < int(h.y0) - 1.5 or bp.y > int(h.y0) + Hollows.CHAMBER_H:
		boss.place(Vector3(int(h.x) + 0.5, int(h.y0) + 0.1, int(h.z) + 0.5))
		boss.body.vel = Vector3.ZERO
	_stood += dt
	# the tides: one at a time, each with its warning, however fast its health goes
	if _tell >= 0.0:
		_tell -= dt
		if _tell < 0.0:
			tide.rise(Hollows.STAGE, RISE)
	elif stage < STAGES.size() and not tide.busy() and (stage == 0 or _stood >= STAND) and float(boss.hp) <= float(boss.max_hp) * STAGES[stage]:
		stage += 1
		_tell = TELL
		if boss.has_method("slam"):
			boss.slam()
		main.mobs.sfx("boom", boss.body.pos, 1.0)
		main.mobs.sfx("roar", boss.body.pos, 0.6)
		if stage == 1:
			folk.tell_near(boss.body.pos, 40.0, "It slams the floor, and water wells up. Get to higher ground!")


func _reset() -> void:
	var h: Dictionary = _fight.h
	var boss = _fight.boss
	_fight = {}
	_tell = -1.0
	if is_instance_valid(boss) and boss.alive():
		main.mobs.remove(boss)
	_send_off(h)
	_empty(h, Hollows.chamber_centre(h), RESET_DRAIN)


func _victory(boss: Mob) -> void:
	var h: Dictionary = _fight.h
	down[String(_fight.key)] = true
	_fight = {}
	_tell = -1.0
	_send_off(h)
	var c := Hollows.chamber_centre(h)
	var crack := Vector3i(clampi(floori(boss.body.pos.x), c.x - 9, c.x + 9), c.y, clampi(floori(boss.body.pos.z), c.z - 9, c.z + 9))
	main.mobs.sfx("boom", Vector3(crack), 1.0)
	folk.tell_near(Vector3(crack), 40.0, "The floor cracks under it, and the water runs out.")
	Events.emit_event("hollow_drained", {"pos": Vector3(crack), "h": h})
	_empty(h, crack, DRAIN)


## where a death echo waits when you fall to the Warden: the landing before the flooded way in, not the sealed hall
func echo_spot(p: Vector3) -> Vector3:
	var h: Dictionary = _fight.get("h", {})
	if h.is_empty():
		return p
	var q := Hollows.at_uv(h, Hollows.STAIR_U - 3, 0)
	return Vector3(q.x + 0.5, int(h.y0), q.y + 0.5)
