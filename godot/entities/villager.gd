class_name Villager
extends Mob
## A villager (ported from legacy-web/game/js: villagers in 17_spawn.js, their brain in 09_physics.js updateMob and
## talking in 17_game.js updateUse): they potter about their village and head back when they stray more
## than 14 blocks from the well, stop and look at a player standing close, and stand facing you while you
## trade (and a few seconds after). Struck, they bolt like animals. Each has a profession (farmer, smith,
## builder, shepherd, butcher) with its own model and a fixed handful of deals chosen by where they live.
##
## The trade rules (can_trade / trade) are static so the trade screen and the tests share them.

const HOME_RANGE := 14.0          # beyond this from the well, they walk back
const NOTICE := 3.0               # a player this close makes them stop and face you
const LOOK_RANGE := 8.0           # they watch a player this close
const AFTER_TRADE := 4.0          # seconds they keep facing you after the trade screen closes

var prof := "farmer"
var home := Vector2.ZERO          # the village centre (the well)
var village := ""                 # the village id ("x:z")
var vi := -1                      # their house (piece index in the village)
var trades: Array = []            # [[cost id, cost count, result id, result count], ...]
var trading := false              # the trade screen is open on them
var trade_t := 0.0                # keep facing the player this long

func model_name() -> String:
	return "villager_" + prof

## who they are and where they live; swaps in the model for a different profession
func set_villager(p_prof: String, p_home: Vector2, p_village: String, p_vi: int, p_trades: Array) -> void:
	home = p_home
	village = p_village
	vi = p_vi
	trades = p_trades
	set_profession(p_prof)

func set_profession(p: String) -> void:
	if not MobModel.has_model("villager_" + p):
		p = "farmer"
	if p == prof and model != null:
		return
	prof = p
	if model != null:
		remove_child(model)
		model.free()
	model = MobModel.new(model_name(), body.half_w)
	model.yaw_s = yaw
	add_child(model)

func display_name() -> String:
	return String(Structures.PROF_NAMES.get(prof, "Villager"))

## where despawning is measured from: their village (they never leave while it's near)
func anchor() -> Vector3:
	return Vector3(home.x, body.pos.y, home.y) if village != "" else body.pos

# ── the brain ──
func think(dt: float, c: Mob.Ctx, to: Vector3, dist: float) -> void:
	chasing = false
	move_off = 0.0
	if trading and Game.state != Game.State.INVENTORY:
		trading = false
		trade_t = AFTER_TRADE
	trade_t -= dt
	if panic > 0.0:
		set_state(State.FLEE)
		looking = false
		if ai_t <= 0.0:
			ai_t = 0.4 + randf() * 0.4
			target_yaw = flee_yaw + (randf() - 0.5) * 1.6
		walking = true
		return
	if state == State.FLEE:
		set_state(State.IDLE)
		ai_t = 0.0
	if trading or trade_t > 0.0:
		# stand still and face whoever is trading with them
		walking = false
		target_yaw = atan2(to.x, to.z)
		looking = true
		look_at = c.eye
		set_state(State.IDLE)
		ai_t = maxf(ai_t, 0.5)
		return
	if ai_t <= 0.0:
		ai_t = 2.0 + randf() * 4.0
		walking = randf() < 0.55
		if walking:
			target_yaw = randf() * TAU
		# they potter about their village and head home if they stray
		if village != "":
			var hx := home.x - body.pos.x
			var hz := home.y - body.pos.z
			if Vector2(hx, hz).length() > HOME_RANGE:
				walking = true
				target_yaw = atan2(hx, hz) + (randf() - 0.5) * 0.6
		set_state(State.WANDER if walking else State.IDLE)
	# a player right beside them: they stop and turn to face you
	if c.player != null and dist < NOTICE and absf(to.y) < 3.0:
		if walking:
			walking = false
			set_state(State.IDLE)
		target_yaw = atan2(to.x, to.z)
	# and they watch a player standing nearby
	looking = c.player != null and not walking and dist < LOOK_RANGE and absf(to.y) < 4.0
	if looking:
		look_at = c.eye

## right-click: they stop, face you and show their deals. Returns what to open.
func talk(player_pos: Vector3) -> Dictionary:
	walking = false
	var to := player_pos - body.pos
	target_yaw = atan2(to.x, to.z)
	yaw = target_yaw
	trading = true
	trade_t = AFTER_TRADE
	ai_t = AFTER_TRADE
	manager.sfx("villager", body.pos + Vector3(0, head_y, 0), 0.9)
	var data := {"villager": self, "prof": prof, "title": "%s · trades" % display_name(), "trades": trades}
	var r := rumour()
	if not r.is_empty():
		data.rumour = String(r.text)
		Events.emit_event("barrow_rumour", r)
	return {"kind": "trade", "data": data}

## what this villager has heard of the nearest Barrow (world gen 2, from their village's well), or {}
func rumour() -> Dictionary:
	if village == "" or manager == null or manager.world == null:
		return {}
	var gen: WorldGen = manager.world.gen
	if gen == null or gen.gen_version < 2 or gen.structures == null:
		return {}
	return gen.structures.barrows.rumour(home.x, home.y)

# ── trading (shared with the trade screen and tests) ──
## enough of the cost item in the inventory?
static func can_trade(inv: Inventory, offer: Array) -> bool:
	return inv != null and offer.size() >= 4 and inv.count(int(offer[0])) >= int(offer[1])

## takes the cost and gives the result; returns [ok, leftover stack or null] (the leftover is what did not
## fit: the caller throws it as "drop_stack"). Refuses (changing nothing) when you can't afford it.
static func trade(inv: Inventory, offer: Array) -> Array:
	if not can_trade(inv, offer):
		return [false, null]
	inv.take(int(offer[0]), int(offer[1]))
	var rid := int(offer[2])
	var left := inv.add(rid, int(offer[3]))
	var rest = Items.mk_stack(rid, left) if left > 0 else null
	return [true, rest]

# ── saving ──
func save() -> Dictionary:
	var d := super.save()
	d.prof = prof
	d.home = [home.x, home.y]
	d.village = village
	d.vi = vi
	d.trades = trades.duplicate(true)
	return d

func restore(d: Dictionary) -> void:
	super.restore(d)
	var h: Array = d.get("home", [body.pos.x, body.pos.z])
	var list := []
	for t in d.get("trades", []):
		if t is Array and t.size() >= 4:
			list.append([int(t[0]), int(t[1]), int(t[2]), int(t[3])])
	set_villager(String(d.get("prof", "farmer")), Vector2(float(h[0]), float(h[1])), String(d.get("village", "")),
		int(d.get("vi", -1)), list)
