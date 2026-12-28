class_name Villager
extends Mob
## A villager (ported from legacy-web/game/js: villagers in 17_spawn.js, their brain in 09_physics.js updateMob and
## talking in 17_game.js updateUse): they potter about their village and head back when they stray more
## than 14 blocks from the well, stop and look at a player standing close, and stand facing you while you
## trade (and a few seconds after). Struck, they bolt like animals. Each has a profession (farmer, smith,
## builder, shepherd, butcher, and a town's map maker) with its own model and a fixed handful of deals chosen by where they live.
##
## The trade rules (can_trade / trade) are static so the trade screen and the tests share them.

const HOME_RANGE := 14.0          # beyond this from the well, they walk back
const NOTICE := 3.0               # a player this close makes them stop and face you
const LOOK_RANGE := 8.0           # they watch a player this close
const PATIENCE := 12.0            # but only this long: then they get on with their day, however long you stand there
const AFTER_TRADE := 4.0          # seconds they keep facing you after the trade screen closes

var prof := "farmer"
var home := Vector2.ZERO          # the village centre (the well)
var village := ""                 # the village id ("x:z")
var vi := -1                      # their house (piece index in the village)
var trades: Array = []            # [[cost id, cost count, result id, result count], ...]
var trading := false              # the trade screen is open on them
var trade_t := 0.0                # keep facing the player this long

# ── at work ──
# Between strolls they work for a while: the farmer hoes at the nearest field, the builder drives pegs into a wall, the
# smith beats a glowing bar, the butcher hones the cleaver, the shepherd leans on the crook and waves the flock in,
# the map maker draws a line and looks up from it.
## seconds a stroke takes, and what it sounds like as it lands: [event, volume, pitch, block sound]
const TRADE := {
	"farmer": {"stroke": 1.7, "sound": ["dig", 0.45, 0.9, "gravel"]},
	"smith": {"stroke": 1.15, "sound": ["metal", 0.4, 1.35, ""]},
	"builder": {"stroke": 0.85, "sound": ["dig", 0.45, 1.15, "wood"]},
	"shepherd": {"stroke": 1.4, "sound": []},
	"butcher": {"stroke": 0.95, "sound": ["metal", 0.14, 2.1, ""]},
	"mapmaker": {"stroke": 1.25, "sound": []},
}
## how each one's voice sits (one recording for now)
const VOICE := {"farmer": 0.96, "smith": 0.8, "builder": 1.14, "shepherd": 1.26, "butcher": 0.87, "mapmaker": 1.06}
const BLOW := 0.7                 # the point in the stroke where it lands
const SPOT_RANGE := 7             # how far they look for a place to work
const FIELD_RANGE := 18           # a farmer goes further: the fields lie at the edge of the village
const WORK_HEAR := 16.0           # and how far off you hear it
const GREET := 5.0                # a player coming this close gets a nod
const GREET_AGAIN := 40.0         # seconds before the same villager greets you again

var work := 0.0                   # eased 0..1 (MobModel poses the arms by it)
var work_t := 0.0                 # seconds of work left
var stroke := 0.0                 # 0..1 through the stroke
var lift := 0.0                   # how high the tool is in it, 1 raised, 0 at the blow
var spot = null                   # the block they're walking to or working at (Vector3, its middle), or null
var spot_t := 0.0                 # give up walking there after this
var nod := 0.0                    # 1 → 0 through a nod
var talking := 0.0                # eased: the free hand talks along
var greet_cd := 0.0
var indoors := Indoors.new()      # home, while it snows hard
var rounds := Rounds.new()        # to the field or a neighbour and home again, always the same way
var job = null                    # Works.Job: a house to build from your blueprint (world/works.gd)
var moving_out := false        # they've had enough of this land (world/care.gd): out of the village and away
var stood := 0.0                  # how long they've stood with you: up to PATIENCE, forgotten as you move apart

func model_name() -> String:
	return "villager_" + prof

## how high the tool is in this stroke: up slowly, down fast, a rest at the bottom
func _lift() -> float:
	if stroke < BLOW - 0.12:
		return smoothstep(0.0, BLOW - 0.2, stroke)
	return 1.0 - smoothstep(BLOW - 0.12, BLOW, stroke)

func say(vol: float, call := false) -> void:
	var extra := {"pitch": float(VOICE.get(prof, 1.0)) * randf_range(0.96, 1.04)}
	if call:
		extra.call = true
	manager.sfx("villager", body.pos + Vector3(0, head_y, 0), vol, extra)

## you struck a deal: a nod, and a word
func thank() -> void:
	nod = 1.0
	say(0.6)

func _sounds(dt: float, dist: float) -> void:
	sound_t -= dt
	if sound_t <= 0.0:
		sound_t = 6.0 + randf() * 14.0
		if dist < 32.0 and manager.may_call(type):
			say(0.7, true)

func _start_work(world: VoxelWorld) -> void:
	work_t = 6.0 + randf() * 6.0
	stroke = 0.0
	spot = _find_spot(world)
	spot_t = 6.0 if spot == null else 4.0 + body.pos.distance_to(spot) * 1.8

## the nearest field for a farmer, the nearest wall for a builder; the others work where they stand
func _find_spot(world: VoxelWorld, from := body.pos):
	if world == null or not (prof == "farmer" or prof == "builder"):
		return null
	var best = null
	var best_d := INF
	var x0 := floori(from.x)
	var y0 := floori(from.y + 0.1)
	var z0 := floori(from.z)
	# (every other column will do for a field, which is wider than that)
	var reach := FIELD_RANGE if prof == "farmer" else SPOT_RANGE
	var step := 2 if prof == "farmer" else 1
	for dz in range(-reach, reach + 1, step):
		for dx in range(-reach, reach + 1, step):
			var d := float(dx * dx + dz * dz)
			if d >= best_d:
				continue
			if prof == "farmer":
				for y in [y0 - 1, y0, y0 - 2]:
					if world.get_block(x0 + dx, y, z0 + dz) == Data.block_ids.FARMLAND:
						best = Vector3(x0 + dx + 0.5, y + 1.0, z0 + dz + 0.5)
						best_d = d
						break
			elif Blocks.sounds[world.get_block(x0 + dx, y0 + 1, z0 + dz)] == "wood" and world.is_solid(x0 + dx, y0 + 1, z0 + dz) \
					and world.is_solid(x0 + dx, y0, z0 + dz):
				best = Vector3(x0 + dx + 0.5, y0 + 1.0, z0 + dz + 0.5)
				best_d = d
	return best

## walking to the spot, then stroke after stroke; false when there's no work on
func _work(dt: float, dist: float) -> bool:
	if work_t <= 0.0:
		return false
	ai_t = maxf(ai_t, 0.3)
	if spot != null:
		var at := Vector2(spot.x - body.pos.x, spot.z - body.pos.z)
		target_yaw = atan2(at.x, at.y)
		if at.length() > 1.45 and spot_t > 0.0:
			spot_t -= dt
			walking = true
			set_state(State.WANDER)
			if spot_t <= 0.0:
				work_t = 0.0        # something's in the way: leave it
			return true
	walking = false
	set_state(State.IDLE)
	work_t -= dt
	var was := stroke
	stroke += dt / float(TRADE[prof].stroke) * work
	if was < BLOW and stroke >= BLOW and dist < WORK_HEAR:
		var s: Array = TRADE[prof].sound
		if not s.is_empty():
			var extra := {"pitch": float(s[2]) * randf_range(0.95, 1.05)}
			if s[3] != "":
				extra.mat = s[3]
			manager.sfx(s[0], body.pos + Vector3(0, 0.9, 0), float(s[1]), extra)
	stroke = fmod(stroke, 1.0)
	lift = _lift()
	return true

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
	greet_cd -= dt
	nod = maxf(0.0, nod - dt / 0.9)
	var busy: bool = job != null and job.up and job.cell >= 0 and work_t > 0.0 or panic <= 0.0 and not trading and trade_t <= 0.0 and work_t > 0.0 and not walking and not _minds(dist)
	work = move_toward(work, 1.0 if busy else 0.0, dt * 3.0)
	talking = move_toward(talking, 1.0 if trading and panic <= 0.0 else 0.0, dt * 3.0)
	if panic > 0.0:
		work_t = 0.0
		rounds.leave()
		indoors.leave(self)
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
		stood = 0.0
		walking = false
		target_yaw = atan2(to.x, to.z)
		looking = true
		look_at = c.eye
		set_state(State.IDLE)
		ai_t = maxf(ai_t, 0.5)
		return
	if moving_out:
		rounds.leave()
		work_t = 0.0
		looking = false
		if ai_t <= 0.0:
			ai_t = 1.5 + randf() * 2.0
			target_yaw = atan2(body.pos.x - home.x, body.pos.z - home.y) + (randf() - 0.5) * 1.1       # (round what's in the way)
		walking = true
		set_state(State.WANDER)
		return
	if dist < GREET and absf(to.y) < 3.0 and c.player != null and greet_cd <= 0.0:
		greet_cd = GREET_AGAIN
		nod = 1.0
	if c.player != null and dist < NOTICE:
		stood += dt
		if stood >= PATIENCE and stood - dt < PATIENCE:      # off they go
			work_t = 0.0
			walking = true
			ai_t = 4.0 + randf() * 2.0
			target_yaw = atan2(-to.x, -to.z) + (randf() - 0.5) * 1.4
	else:
		stood = maxf(0.0, minf(stood, PATIENCE) - dt * 0.4)
	if job != null and (job.up or not _minds(dist)) and job.think(self, c.world, dt):
		looking = false
		if not job.up or job.waits(): _watch(c, to, dist)
		return
	if village != "" and c.world != null and (indoors.leg != Indoors.OUT or not _minds(dist)) and indoors.step(self, c.world, dt):
		rounds.leave()
		work_t = 0.0
		looking = false
		if indoors.leg == Indoors.IN:
			if c.player != null and dist < NOTICE: target_yaw = atan2(to.x, to.z)
			_watch(c, to, dist)
		return
	if not _minds(dist) and village != "" and c.world != null:
		if Game.gloom >= 0.45 or c.daylight < Rounds.DAYLIGHT:
			rounds.leave()
		elif rounds.step(self, c.world, dt):
			_watch(c, to, dist)
			return
	if not _minds(dist) and _work(dt, dist):
		_watch(c, to, dist)
		return
	if ai_t <= 0.0:
		ai_t = 2.0 + randf() * 4.0
		walking = randf() < 0.45
		if walking:
			target_yaw = randf() * TAU
		elif randf() < 0.55:
			_start_work(c.world)
		_ashore(c.world)
		# they potter about their village and head home if they stray
		if village != "":
			var hx := home.x - body.pos.x
			var hz := home.y - body.pos.z
			if Vector2(hx, hz).length() > HOME_RANGE:
				work_t = 0.0
				walking = true
				target_yaw = atan2(hx, hz) + (randf() - 0.5) * 0.6
		if Game.gloom >= 0.45:
			work_t = 0.0
			seek_cover(c.world, 16.0)
		set_state(State.WANDER if walking else State.IDLE)
	# a player right beside them: they stop and turn to face you
	if c.player != null and _minds(dist) and absf(to.y) < 3.0:
		if walking:
			walking = false
			set_state(State.IDLE)
		target_yaw = atan2(to.x, to.z)
	_watch(c, to, dist)

## on a scaffold their feet go where it is; frightened, they jump off
func _physics(dt: float, c: Mob.Ctx, sp: float) -> void:
	if job != null and job.up and (panic > 0.0 or dead > 0.0): job.leave(self)
	if job == null or not job.up:
		super._physics(dt, c, sp)
		return
	if trading or trade_t > 0.0:
		body.vel = Vector3.ZERO
		hspeed = 0.0
		return
	job.move(self, c.world, dt)

## on the line they always take they wear a path; strolling about, no more than a sheep does
func wears() -> float:
	return 1.0 if rounds.leg == Rounds.OUT or rounds.leg == Rounds.BACK else super.wears()

## you're right beside them, and they still have time for you
func _minds(dist: float) -> bool:
	return dist < NOTICE and stood < PATIENCE

## they watch a player standing nearby
func _watch(c: Mob.Ctx, to: Vector3, dist: float) -> void:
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
	work_t = 0.0
	say(0.9)
	var data := {"villager": self, "prof": prof, "title": "%s · trades" % display_name(), "trades": trades}
	var land: String = manager.care.word(self) if manager != null and manager.care != null else ""
	var plan: String = manager.works.word(self) if manager != null and manager.works != null else ""
	if plan != "": land = plan
	if land == "" and manager != null and manager.towns != null: land = manager.towns.word(self)
	if plan == "" and not land == Care.THANKS:      # (now and then it's the time of year they talk about)
		var year := YearLife.word(self)
		if year != "": land = year
	if land != "": data.land = land
	if prof == "mapmaker" and manager != null and manager.towns != null and manager.towns.rank(village) >= 3:
		data.charts = manager.towns.charts.offers(village)
		data.chart = manager.towns.charts.buy
		if not data.charts.is_empty(): data.trades = trades.slice(0, 2)
	elif not FishLog.all().is_empty():          # (to somebody who fishes)
		data.trades = trades + fish_deals(village, manager != null and manager.towns != null and manager.towns.rank(village) >= 3)
	var r := rumour()
	# (once the Barrow is no news to you, they tell of what lives round here and has a name)
	var beast: String = manager.beasts.word(home.x, home.y, r) if not data.has("charts") and village != "" and manager != null and manager.beasts != null else ""
	if not r.is_empty():
		if not data.has("charts"): data.rumour = String(r.text)
		Events.emit_event("barrow_rumour", r)
	if beast != "": data.rumour = beast
	elif r.is_empty() and not data.has("charts") and manager != null and manager.fishes != null:      # (and to somebody who fishes, of the old ones)
		var old: String = manager.fishes.word(home.x, home.y)
		if old != "": data.rumour = old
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
## what a deal asks for: an item's id, or a list of them, any of which will do (a town buys any fish)
static func asks(offer: Array):
	return offer[0] if offer[0] is Array else int(offer[0])

## the fish this village likes, and in a town any fish at all: [[ids or id, how many, amber, 1], ...]
const FISH_LIKED: Array[String] = ["BROOK_TROUT", "SILVER_PERCH", "MUD_CARP", "REEDPIKE", "SUNFIN"]
static func fish_deals(where: String, town: bool) -> Array:
	if where == "": return []
	var amber := int(Data.item_ids.AMBER)
	var out := [[int(Data.item_ids[FISH_LIKED[posmod(where.hash(), FISH_LIKED.size())]]), 3, amber, 1]]
	if town:
		var any := []
		for k in Fish.KINDS: any.append(int(Data.item_ids[Fish.KINDS[k].item]))
		out.append([any, 5, amber, 1])
	return out

## enough of the cost item in the inventory?
static func can_trade(inv: Inventory, offer: Array) -> bool:
	return inv != null and offer.size() >= 4 and inv.count_all(asks(offer)) >= int(offer[1])

## takes the cost and gives the result; returns [ok, leftover stack or null] (the leftover is what did not
## fit: the caller throws it as "drop_stack"). Refuses (changing nothing) when you can't afford it.
static func trade(inv: Inventory, offer: Array) -> Array:
	if not can_trade(inv, offer):
		return [false, null]
	inv.take_all(asks(offer), int(offer[1]))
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
