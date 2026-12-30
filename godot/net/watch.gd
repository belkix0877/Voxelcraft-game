class_name Watch
extends RefCounted
## What a guest's body can do, as the host sees it: how fast it digs, how hard and how often it strikes, how much it can take
## before it falls, and that it goes round walls and comes down again. Everything is measured at its kindest: the best tool they
## have, the most luck, and time for a slow line. An honest game is never near it.

const DIG_SAVED := 10.0              # seconds of digging somebody may have in hand (a slow line hands it all in at once)
const DIG_EASY := 0.7                # ...and it counts as so much of what it takes
const HIT_EVERY := 0.42              # (Interaction._attack)
const FURY_SAVED := 4.0              # seconds of striking in hand
const FLIES := 3000                  # ms a ball may be on its way, a slow line included
const DEAD_BY := 8.0                 # hearts' points below nothing before anybody says so
const DEAD_FOR := 6.0                # (their word that they fell, or that a charm held, may be slow)
const HANGS := 2.2                   # seconds nobody hangs in the air (a jump: half a second; a boss's blow: under one)
const SINKS := 2.0                   # blocks a second: slower than this isn't falling
const WALL_AFTER := 0.7              # seconds until a wall somebody went through is looked at again (they may just have dug it)

var tally: Tally
var world: VoxelWorld
var dig := DIG_SAVED
var fury := 40.0
var arrows := 0                      # shot, and not landed yet
var balls: Array = []                # a flintlock's, shot and not landed yet: until when (ms)
var hp := 20.0                       # at the most
var bitten := 0                      # when a creature last got them (ms): thorns prick back then
var _spent := {}                     # ammunition -> parts of a round used by what landed
var _dead_t := 0.0
var _air := 0.0
var _free := Vector3.INF             # where they stood last on something, and in no wall
var _last := Vector3.INF
var _pass := {}                      # {cells, from, at}: a wall they seem to have gone through

func _init(t: Tally, w: VoxelWorld) -> void:
	tally = t
	world = w

func tick(dt: float, healing := 1.0 / 3.0) -> void:
	dig = minf(dig + dt, DIG_SAVED)
	fury = minf(fury + dt * _might(), _might() * FURY_SAVED + 20.0 + _loaded())
	hp = minf(hp + dt * healing, 20.0)

# ── digging ──
## "" or why they can't have broken that yet
func digs(id: int) -> String:
	var takes := Items.break_time(id, null)
	for t: int in tally.owned(): if Items.info(t).has("tool"): takes = minf(takes, Items.break_time(id, {"id": t, "count": 1}))
	if takes == INF: return "breaks %s" % Data.name_of(id)
	var rests: bool = Data.blocks[id].get("support") != null or Blocks.shape[id] in [Blocks.S_LADDER, Blocks.S_DOOR, Blocks.S_TORCH]
	if rests: takes = minf(takes, 0.05)      # (it may have come off with what it stood on)
	elif takes * DIG_EASY > dig:              # a better tool, made a moment ago?
		var kind := String(Data.blocks[id].get("tool", "")) if Data.blocks[id].get("tool") != null else ""
		var better := tally.tools(kind) if kind != "" else []
		better.reverse()
		for t: int in better:
			if tally.has(t):
				takes = minf(takes, Items.break_time(id, {"id": t, "count": 1}))
				break
	if takes * DIG_EASY > dig: return "digs faster than anybody can"
	dig -= takes * DIG_EASY
	return ""

# ── striking ──
func _guns() -> Array: return tally.owned().filter(func(id: int) -> bool: return Guns.is_gun({"id": id}))

func _hand() -> float:
	var best := 1.0
	for id: int in tally.owned(): best = maxf(best, float(Items.info(id).get("dmg", 0.0)))
	return best * 1.5

static func _lands(g: Dictionary) -> float: return float(g.get("pellets", 1)) * (2.0 if String(g.get("gift", "")) == "through" else 1.0)

static func _from_shot_to_shot(g: Dictionary) -> float:
	return float(g.work.values().reduce(func(a: float, b: float) -> float: return a + b)) if g.has("lock") else float(g.rate)

## what they can deal in a second
func _might() -> float:
	var best := _hand() / HIT_EVERY
	for id: int in _guns():
		var g := Guns.spec(id)
		best = maxf(best, float(g.dmg) * 2.0 * _lands(g) / _from_shot_to_shot(g))
	if tally.sum.get(WaterGear.lantern_id(), 0) > 0: best = maxf(best, WaterGear.PULSE_DMG * 10.0 / WaterGear.PULSE_EVERY)
	return best * 1.25

## a flintlock is loaded for seconds, but whoever carries five can shoot five, one after the other
func _loaded() -> float:
	var sum := 0.0
	for id: int in _guns(): if Guns.spec(id).has("lock"): sum += float(Guns.spec(id).dmg) * 2.0 * mini(int(tally.sum.get(id, 1)), 40)
	return sum

func fires() -> void:
	balls.append(Time.get_ticks_msec() + FLIES)
	if balls.size() > 40: balls.pop_front()

func _ball(damage: float) -> bool:
	while not balls.is_empty() and balls[0] < Time.get_ticks_msec(): balls.pop_front()
	return not balls.is_empty() and damage <= float(Guns.spec(int(Data.item_ids.FLINTLOCK)).dmg) * 2.0 + 0.01

## the most of what they say this blow did that it can have done; 0: none of it. near: the creature is within arm's reach
func blow(damage: float, by_hand: bool, near: bool) -> float:
	var most := 0.0
	if by_hand: most = _hand()
	elif near and damage <= Weapons.STRIKE_DMG + 0.01: most = damage
	elif arrows > 0 and damage <= 6.01:
		arrows -= 1
		most = damage
	elif _ball(damage):
		balls.pop_front()
		most = damage
	else:
		var with := _guns().filter(func(id: int) -> bool: return float(Guns.spec(id).dmg) * 2.0 + 0.01 >= damage)
		if with.is_empty(): with = _guns()
		var ammo := {}
		var part := 1.0
		for id: int in with:
			most = maxf(most, float(Guns.spec(id).dmg) * 2.0)
			ammo[Guns.ammo_id({"id": id})] = true
			part = minf(part, 1.0 / _lands(Guns.spec(id)))
		if ammo.size() == 1:
			var a: int = ammo.keys()[0]
			_spent[a] = float(_spent.get(a, 0.0)) + part
			if _spent[a] >= 1.0:
				_spent[a] -= 1.0
				if not tally.pay_round(a): return 0.0
		if tally.has(WaterGear.lantern_id()): most = maxf(most, WaterGear.PULSE_DMG)
	damage = minf(damage, most + 0.01)
	if damage > fury: return 0.0
	fury -= damage
	return damage

func pricks(damage: float) -> float:
	if Time.get_ticks_msec() - bitten > 3000: return 0.0
	var n := 0
	for id: int in tally.owned(): if int(Items.info(id).get("armor", {}).get("mat", -1)) == Survival.THORNS_MAT: n += 1
	return minf(damage, Survival.THORNS_PER_PIECE * mini(n, 4))

# ── hearts ──
## something got them: what is left at the most, in the best armour they have
func hurt(d: Dictionary) -> void:
	var much := Wire.number(d.get("amount"), 0.0, 1000.0)
	if d.has("mob"): bitten = Time.get_ticks_msec()
	if not Wire.yes(d.get("raw")):
		var best := [0, 0, 0, 0]
		for id: int in tally.owned():
			var a: Dictionary = Items.info(id).get("armor", {})
			if not a.is_empty(): best[int(a.slot)] = maxi(best[int(a.slot)], int(a.points))
		much *= Survival.armor_factor(best[0] + best[1] + best[2] + best[3])
	hp -= much

## a charm held: they're at one heart
func held() -> void:
	hp = maxf(hp, 2.0)
	_dead_t = 0.0

## should they lie there by now, and don't?
func lives_on(dt: float, down: bool) -> bool:
	if down:
		hp = 20.0
		_dead_t = 0.0
		return false
	_dead_t = _dead_t + dt if hp < -DEAD_BY else 0.0
	if _dead_t < DEAD_FOR: return false
	hp = 20.0
	return true

# ── where they go ──
func full(p: Vector3) -> bool:
	var x := floori(p.x); var y := floori(p.y); var z := floori(p.z)
	if not world.is_ready_at(x, z): return false
	var id := world.get_block(x, y, z)
	return id != Blocks.ICE and Blocks.full_cube(id)        # (each game freezes its own water)

func _stuck(p: Vector3) -> bool: return full(p + Vector3(0, 0.9, 0)) and full(p + Vector3(0, 1.45, 0))

## is anything there that holds them up or that they hold on to?
func held_up(p: Vector3) -> bool:
	for x in range(floori(p.x - 0.35), floori(p.x + 0.35) + 1):
		for z in range(floori(p.z - 0.35), floori(p.z + 0.35) + 1):
			if not world.is_ready_at(x, z): return true
			for y in range(floori(p.y - 0.7), floori(p.y + 1.8) + 1):
				var id := world.get_block(x, y, z)
				if id != Blocks.AIR and (Blocks.solid[id] == 1 or Blocks.is_liquid(id) or Blocks.shape[id] == Blocks.S_LADDER): return true
	return false

func _way(a: Vector3, b: Vector3) -> Array:
	var out := []
	for i in range(1, maxi(ceili(a.distance_to(b) / 0.4), 1)):
		var p := a.lerp(b, i / float(maxi(ceili(a.distance_to(b) / 0.4), 1)))
		if _stuck(p): out.append(Vector3i((p + Vector3(0, 0.9, 0)).floor()))
	return out

func comes_in(p: Vector3) -> void:
	_free = p; _last = p; _air = 0.0; _pass = {}

func shoved() -> void: _air = minf(_air, 0.0) - 1.0

## a step they took. Where they belong instead, or INF: it's all right. `dt`: since the one before
func step(p: Vector3, dt: float) -> Vector3:
	if _last == Vector3.INF: comes_in(p)
	var now := Time.get_ticks_msec()
	var was := _last
	_last = p
	var inside := _stuck(p)
	var cells := [Vector3i((p + Vector3(0, 0.9, 0)).floor())] if inside else []
	if not inside and was.distance_to(p) > 0.9 and not _stuck(was):
		cells = _way(was, p)                              # (words get lost, and a corner is cut: is there a way round it?)
		var c1 := Vector3(p.x, maxf(p.y, was.y), was.z)
		var c2 := Vector3(was.x, maxf(p.y, was.y), p.z)
		if not cells.is_empty() and ((_way(was, c1) + _way(c1, p)).is_empty() or (_way(was, c2) + _way(c2, p)).is_empty()): cells = []
	if not cells.is_empty() and _pass.is_empty(): _pass = {"cells": [], "from": was if _free == Vector3.INF else _free, "at": now + int(WALL_AFTER * 1000)}
	for c in cells: if _pass.cells.size() < 64 and not c in _pass.cells: _pass.cells.append(c)
	if not _pass.is_empty() and now >= int(_pass.at):
		var still: bool = _pass.cells.any(func(c: Vector3i) -> bool: return Blocks.full_cube(world.get_block(c.x, c.y, c.z)))
		var from: Vector3 = _pass.from
		_pass = {}
		if still: return from
	var stands := held_up(p)
	if stands: _air = minf(_air + dt, 0.0) if _air < 0.0 else 0.0
	elif p.y > was.y - SINKS * dt: _air += dt
	if _air > HANGS:
		_air = 0.0
		if _free != Vector3.INF: return _free
	if stands and not inside and _pass.is_empty(): _free = p
	return Vector3.INF
