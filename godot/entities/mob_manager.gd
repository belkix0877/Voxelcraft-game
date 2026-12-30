class_name MobManager
extends Node3D
## Owns every creature and arrow in the world: ticks their AI and physics on the fixed 60 Hz step
## (only while Game.simulating(); everything freezes otherwise), runs the Spawner, and is the one door
## gameplay uses to reach creatures (a direct call, see PLAN.md "Contracts between systems"):
##
##   setup(world, player)                      once, after adding the node to the scene
##   raycast(origin, dir, max_dist)            {} or {"mob": Mob, "dist": float} — nearest living mob hit
##   hit(mob, damage, from, crit) -> bool      damage (final, after weapon/crit maths), knockback away
##                                             from `from`, flash, sound; true if it died
##   use_item(mob, stack) -> bool              shears on a sheep; true if something happened (wear the tool)
##   companion_use(mob, stack, player_pos)     a Mossling: feed / befriend / follow-stay / its pouch
##                                             ({"handled", "eat", "open"?, "data"?})
##   interact(mob, player_pos) -> Dictionary   right-click: {} or a screen to open, {"kind": "trade", "data"}
##   hostiles_near(pos, radius) -> int         e.g. "you can't sleep, monsters are nearby"
##   save_data() -> Array / load_data(Array)   JSON-safe
##   clear()
##   shoot_arrow(origin, target, owner, dmg) / launch_arrow(origin, velocity, owner, dmg)   (the bow later)
##
## Events sent: player_damage {amount, cause, from}, spawn_drop {id, count, pos}, sfx, mob_killed
## {type, pos, by_player}.

const MAX_MOBS := 48            # hard cap over all groups (spawns.json caps are per group)
const SIM_RADIUS := 72.0        # beyond this (blocks, either axis) creatures stand still (bosses always act)
const DIFF_MUL := {"peaceful": 0.0, "easy": 0.6, "normal": 1.0, "hard": 1.5}
const ANIMAL_VOICES := ["pig", "cow", "sheep"]
## per-type scripts for creatures that need their own brain (stage 3: imp, stalker, villager, bosses)
static var TYPE_SCRIPTS := {}

var world: VoxelWorld
var player: Player
var sim: WorldSim = null        # the currents (main.gd)
## a Barrow guard left behind (despawn distance or old age): BarrowManager keeps it and brings it back
signal guard_left(m: Mob)

var mobs: Array[Mob] = []
var arrows: Array[Arrow] = []
var bullets: Bullets
var smoke: SmokeBanks            # what a flintlock leaves in the air
var spawner: Spawner
var fx: MobFx
var ctx := Mob.Ctx.new()
var spawning := true            # tests switch the spawner off
var shadow_range := 48.0        # creatures farther than this from the camera cast no shadow (main.gd sets it; < 0: none)
var _amb_t := 0.0

static var _defs := {}
static var _drops := {}         # type -> [[id, min, max, chance, cond], ...]

static func defs() -> Dictionary:
	if _defs.is_empty():
		_defs = Data.tables.get("mobs", {})
	return _defs

## a mob's drop table with keys resolved to ids (items first, then blocks)
static func drop_table(type: String) -> Array:
	if _drops.has(type):
		return _drops[type]
	var out := []
	for e: Array in defs().get(type, {}).get("drops", []):
		var key := String(e[0])
		var id := int(Data.item_ids.get(key, Data.block_ids.get(key, -1)))
		if key.contains(":"):
			id = StructureLoot.item_ref(key)   # "armor:2:1" (a diamond chestplate) and "tool:..." keys, as loot tables use
			if id == 0:
				id = -1
		if id < 0:
			push_warning("MobManager: unknown drop %s for %s" % [key, type])
			continue
		out.append([id, int(e[1]), int(e[2]), float(e[3]) if e.size() > 3 else 1.0, String(e[4]) if e.size() > 4 else ""])
	_drops[type] = out
	return out

func _init() -> void:
	name = "Mobs"
	if not TYPE_SCRIPTS.has("villager"):
		TYPE_SCRIPTS["villager"] = load("res://entities/villager.gd")
	if not TYPE_SCRIPTS.has("knight"):
		TYPE_SCRIPTS["knight"] = load("res://entities/knight.gd")
	if not TYPE_SCRIPTS.has("mossling"):
		TYPE_SCRIPTS["mossling"] = load("res://entities/mossling.gd")
	if not TYPE_SCRIPTS.has("echo"):
		TYPE_SCRIPTS["echo"] = load("res://entities/echo.gd")
	if not TYPE_SCRIPTS.has("thornback"):
		TYPE_SCRIPTS["thornback"] = load("res://entities/thornback.gd")
	if not TYPE_SCRIPTS.has("warden"):
		TYPE_SCRIPTS["warden"] = load("res://entities/warden.gd")
		TYPE_SCRIPTS["lure"] = load("res://entities/lure.gd")

var towns: Towns = null         # the villages that grow (world/towns.gd)
var works = null                # Works: what is built from blueprints (world/works.gd)
var care: Care = null           # how the land is where they live (world/care.gd)
var runs := true                # false in a friend's world: the host's game moves them (net/)
var beasts = null               # BeastManager: the ones with a name (world/beasts.gd)
var fishes = null               # Fishes: villagers know of the old ones
var windy := true               # the Overworld: arrows drift in its wind

func setup(w: VoxelWorld, p: Player) -> void:
	world = w
	player = p
	you = p
	spawner = Spawner.new()
	ctx.world = w
	ctx.manager = self
	ctx.player = p
	if fx == null:
		fx = MobFx.new()
		add_child(fx)
	fx.world = w
	if bullets == null:
		bullets = Bullets.new(self)
		add_child(bullets)
	if smoke == null:
		smoke = SmokeBanks.new()
		add_child(smoke)
	smoke.world = w

func _enter_tree() -> void:
	Events.on("lightning_struck", _on_lightning)
	Events.on("got_up", _on_got_up)

func _exit_tree() -> void:
	Events.off("lightning_struck", _on_lightning)
	Events.off("got_up", _on_got_up)

## you're back on your feet after a death: no monster appears within this of you, so none stands there either. The one that
## killed you beside your bed would do it again before you have so much as a stick in your hand. Bosses, a Barrow's guards
## and your echo stay where they are
const ROOM_TO_WAKE := 24.0
func _on_got_up(d: Dictionary) -> void:
	if not runs: return                 # (in a friend's world the host sees to it: Wire.UP)
	for m: Mob in mobs.duplicate():
		if m.hostile and m.barrow == "" and m.type != "echo" and m.type != "lure" and not bool(m.def.get("boss", false)) \
				and m.body.pos.distance_to(d.pos) < ROOM_TO_WAKE:
			remove(m)
	for a in arrows.duplicate():
		if a.owner_kind != "player" and a.pos.distance_to(d.pos) < ROOM_TO_WAKE:
			arrows.erase(a)
			a.queue_free()

## whoever stands beside a strike is burnt, and nobody's to thank for what's left (a befriended Mossling is spared)
func _on_lightning(d: Dictionary) -> void:
	for m: Mob in mobs.duplicate():
		var off := m.body.pos + Vector3(0, m.body.height * 0.5, 0) - (d.pos as Vector3)
		if not m.alive() or m.get("owned") == true or bool(m.def.get("boss", false)) or off.length() > float(d.radius) + 0.5:
			continue
		m.hp -= 10.0
		m.hurt = 0.35
		m.burn = 1.0
		m.panic = 5.0
		m.ai_t = 0.0
		m.flee_yaw = atan2(off.x, off.z)
		if m.hp <= 0.0:
			kill(m, false)

# ── the tick ──
func _physics_process(dt: float) -> void:
	var __t := Perf.start()
	_perf__physics_process(dt)
	Perf.add("mobs ai", __t)

func _perf__physics_process(dt: float) -> void:
	if world == null or player == null or not Game.simulating():
		return
	tick(dt)

func _fill_ctx() -> void:
	ctx.feet = player.position
	ctx.eye = player.eye_position()
	var diff := Game.difficulty()
	ctx.can_target = not player.creative and not (player.dead if player is Friend else Game.state == Game.State.DEAD) and diff != "peaceful"
	ctx.daylight = Game.daylight
	ctx.dmul = float(DIFF_MUL.get(diff, 1.0))

## one fixed step of every creature and arrow (tests call this directly)
func tick(dt: float) -> void:
	if not runs:
		_tick_shots(dt)
		return
	_fill_ctx()
	_call_clock += dt
	var n := mobs.size()          # creatures born this tick (split slimes) start next tick
	for i in n:
		var m := mobs[i]
		if m.dead >= m.lies:
			continue
		if m.get("downed") == true:
			m.tick_downed()   # a downed Mossling waits for the morning wherever you are
			continue
		if not world.is_ready_at(floori(m.body.pos.x), floori(m.body.pos.z)):
			continue
		if not others.is_empty(): turn(nearest(m.body.pos, m.hostile) if m.get("owned") != true and m.type != "echo" else you)
		var p := player.position
		var far := maxf(absf(m.body.pos.x - p.x), absf(m.body.pos.z - p.z))
		var boss := bool(m.def.get("boss", false))
		if not boss and far > SIM_RADIUS and m.dead <= 0.0:
			continue   # far creatures wait, but one shot from afar still falls over
		# far creatures think and move less often, in bigger steps
		m.tick_every = 1 if boss or far < 32.0 or m.dead > 0.0 else (2 if far < 56.0 else 3)
		m._since += 1
		m._acc += dt
		if m._since >= m.tick_every:
			m.tick(m._acc, ctx)
			m._since = 0
			m._acc = 0.0
	for i in range(mobs.size() - 1, -1, -1):
		if mobs[i].dead >= mobs[i].lies:
			var m := mobs[i]
			mobs.remove_at(i)
			m.queue_free()
	if not others.is_empty(): turn(you)
	_tick_shots(dt)
	if spawning:
		spawner.update(dt, self)

func _tick_shots(dt: float) -> void:
	for i in range(arrows.size() - 1, -1, -1):
		var a := arrows[i]
		if not others.is_empty(): turn(nearest(a.pos, true))
		if not a.tick(dt, self):
			arrows.remove_at(i)
			a.queue_free()
	if not others.is_empty(): turn(you)
	if bullets != null: bullets.tick(dt)
	if smoke != null: smoke.tick(dt)

# ── friends in the same world (net/) ──
var others: Array = []          # Friends: creatures hunt, flee and look at whoever is nearest
var you: Player                 # and this is you: `player` is whoever a creature is busy with just now
var strike := Callable()        # in a friend's world: (what, mob, Dictionary) asks the host

## prey: a hunter leaves those it can't hurt alone while there's anybody else
func nearest(at: Vector3, prey := false) -> Player:
	var best := you
	var d := you.position.distance_squared_to(at) if Game.state != Game.State.DEAD and not (prey and you.creative) else INF
	for f: Friend in others:
		var o := f.position.distance_squared_to(at) if not f.dead and not (prey and f.creative) else INF
		if o < d:
			d = o
			best = f
	return best

func turn(p: Player) -> void:
	if player == p: return
	player = p
	ctx.player = p
	_fill_ctx()
	Events.aside = _for_friend if p is Friend else Callable()

## once for you and once for each friend, with `player` and ctx turned to them (a blast gets all who stand in it)
func each(what: Callable) -> void:
	if others.is_empty(): return what.call()
	var was := player
	for who: Player in [you] + others:
		turn(who)
		what.call()
	turn(was)

func _for_friend(event: String, d: Dictionary) -> bool:
	if event != "player_damage": return false
	player.hurt(d)
	return true

func _process(dt: float) -> void:
	var __t := Perf.start()
	_perf__process(dt)
	Perf.add("mobs fx", __t)

func _perf__process(dt: float) -> void:
	# creatures are lit like the terrain: copy its sky ambient and brightness when they change
	_amb_t -= dt
	if _amb_t <= 0.0 and world != null:
		_amb_t = 0.2
		MobModel.share_light(world)

# ── creatures ──
func spawn(type: String, pos: Vector3) -> Mob:
	var d: Dictionary = defs().get(type, {})
	if not runs or d.is_empty() or not MobModel.has_model(type) and not TYPE_SCRIPTS.has(type):
		return null
	var script: Script = TYPE_SCRIPTS.get(type, Mob)
	var m: Mob = script.new()
	m.setup(type, d, world, self)
	if m.body.blocked_at(pos):
		m.free()
		return null
	m.place(pos)
	m.refresh_light(world, Game.daylight, true)
	add_child(m)
	mobs.append(m)
	return m

## is there such a creature?
static func has_type(type: String) -> bool:
	return defs().has(type)

func remove(m: Mob) -> void:
	var i := mobs.find(m)
	if i >= 0:
		mobs.remove_at(i)
	if is_instance_valid(m):
		m.queue_free()

const AROUND := 96.0             # with friends about, those within this of one count for one
func count(hostile: bool) -> int:
	var n := 0
	for m in mobs:
		# villagers live in their village and a befriended Mossling is yours: neither uses up the animals' cap
		if m.hostile == hostile and m.alive() and m.type != "villager" and m.get("owned") != true and (others.is_empty() or is_near(m, AROUND)):
			n += 1
	return n

func hostiles_near(pos: Vector3, radius: float) -> int:
	var n := 0
	var r2 := radius * radius
	for m in mobs:
		if m.get("your_door") == true and not m.get("engaged"): continue      # (your echo, waiting by your bed for your first blow)
		if m.hostile and m.alive() and (m.body.pos + Vector3(0, m.body.height * 0.5, 0)).distance_squared_to(pos) <= r2:
			n += 1
	return n

const BIGGEST := 8.0             # no creature but a boss reaches further than this from where it stands
## nearest living mob whose box the ray hits within max_dist: {} or {"mob": Mob, "dist": float}
## (`bags`: a Mossling's bag counts too; a gun's round leaves it alone)
func raycast(origin: Vector3, dir: Vector3, max_dist: float, past: Mob = null, bags := true) -> Dictionary:
	if dir.length_squared() < 1e-8:
		return {}
	var d := dir.normalized()
	var best: Mob = null
	var best_t := max_dist
	var mid := origin + d * (max_dist * 0.5)
	var near := (max_dist * 0.5 + BIGGEST) * (max_dist * 0.5 + BIGGEST)
	for m in mobs:
		if m.body.pos.distance_squared_to(mid) > near and not bool(m.def.get("boss", false)): continue
		if not m.alive() or m == past:
			continue
		for bx: AABB in m.hit_boxes():
			if bx.get_center().distance_squared_to(origin) > (max_dist + 3.0) * (max_dist + 3.0):
				continue
			var t := _ray_box(origin, d, bx.position, bx.end)
			if t >= 0.0 and t <= best_t:
				best_t = t
				best = m
	if bags and burrows != null and max_dist < 8.0:      # a Mossling's bag, within arm's reach (it's no target for a gun)
		var bag := burrows.looked_at(origin, d, best_t)
		if not bag.is_empty():
			return bag
	if best == null:
		return {}
	return {"mob": best, "dist": best_t}

## slab test: distance along the (unit) ray to the box, 0 if it starts inside, -1 if it misses
static func _ray_box(o: Vector3, d: Vector3, lo: Vector3, hi: Vector3) -> float:
	var t0 := 0.0
	var t1 := 1e30
	for a in 3:
		if absf(d[a]) < 1e-9:
			if o[a] < lo[a] or o[a] > hi[a]:
				return -1.0
			continue
		var inv := 1.0 / d[a]
		var ta := (lo[a] - o[a]) * inv
		var tb := (hi[a] - o[a]) * inv
		if ta > tb:
			var s := ta; ta = tb; tb = s
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return -1.0
	return t0

## the player (or an arrow) strikes a mob. `damage` is final; crit only adds sparks. `push`: how hard it shoves a zombie,
## blocks a second (left out: by the damage, as a hand's blow or an arrow does; a gun's own is "push" in guns.json)
const PUSH_MOST := 8.0
var by_hand := false          # the blow landing now is a hand's or a blade's, no shot (the Tyrant's plates ask, boss_tyrant.gd)
func hit(mob: Mob, damage: float, from: Vector3, crit: bool, push := -1.0) -> bool:
	if mob == null or not is_instance_valid(mob) or not mob.alive():
		return false
	if mob.has_method("player_hits_count") and not mob.player_hits_count():
		return false   # a befriended Mossling: your own blows, shots and arrows never hurt it
	if mob.has_method("burrow_away"):
		if runs: mob.burrow_away()   # a wild Mossling you hit digs in and is gone
		else: strike.call("hit", mob, {"damage": 1.0})
		return false
	if mob.hostile and not _companion_blow:
		last_struck = mob
		last_struck_ms = Time.get_ticks_msec()
		# how you fight (EchoManager keeps simple notes for your death echo): how far you were when it landed
		if player != null:
			Events.emit_event("player_struck_mob", {"mob": mob, "dist": Vector2(mob.body.pos.x - player.position.x, mob.body.pos.z - player.position.z).length()})
	by_hand = push < 0.0 and _arrow == null
	if not runs:
		mob.hurt = 0.35
		if crit: fx.sparks(mob.body.pos + Vector3(0, mob.body.height * 0.7, 0))
		strike.call("hit", mob, {"damage": damage, "crit": crit, "push": 3.0 if _arrow != null else push, "from": from, "hand": by_hand})
		return false
	damage *= mob.damage_taken(from)
	mob.hp -= damage
	mob.hurt = 0.35
	mob.angry = 30.0
	if mob.fooled: mob.lost_at = from      # (another shot out of the smoke says where you are)
	var away := Vector2(mob.body.pos.x - from.x, mob.body.pos.z - from.z)
	away = away.normalized() if away.length_squared() > 1e-6 else Vector2(sin(mob.yaw + PI), cos(mob.yaw + PI))
	_note_blow(mob, damage, from, away, push)
	if push < 0.0: push = 3.0 if _arrow != null else clampf(4.5 + damage * 0.4, 4.5, PUSH_MOST)
	push *= mob.gives()
	mob.kb = (mob.kb + away * push).limit_length(maxf(push, PUSH_MOST * mob.gives()))
	# off its feet only when it stands on them, and only by a blow that lifts: a bullet doesn't
	if by_hand and mob.body.on_ground: mob.body.vel.y = minf(push * 0.78, 5.5)
	if not mob.hostile:
		# bolt away from the blow
		mob.panic = 4.0
		mob.ai_t = 0.0
		mob.flee_yaw = atan2(away.x, away.y)
		mob.target_yaw = mob.flee_yaw
		mob.walking = true
	if mob.hp > 0.0:
		sfx(voice(mob.type, "hurt"), mob.body.pos + Vector3(0, mob.head_y, 0), 0.8)
	if crit:
		fx.sparks(mob.body.pos + Vector3(0, mob.body.height * 0.7, 0))
	if mob.hp <= 0.0:
		kill(mob, true)
		return true
	return false

## where a blow landed and which way it went: yours where you look, an arrow's or a round's where it is, any other in the middle of it
func _note_blow(mob: Mob, damage: float, from: Vector3, away: Vector2, push: float) -> void:
	if not mob.type in MobModel.TUMBLES: return
	var at := mob.body.pos + Vector3(0, mob.body.height * 0.55, 0)
	var way := (Vector3(away.x, 0.25, away.y)).normalized()
	if _arrow != null:
		at = _arrow.pos
		way = _arrow.vel.normalized()
	elif bullets != null and bullets.landing > 0:
		at = bullets.landing_at + bullets.landing_way * mob.body.half_w * 0.6
		way = (bullets.landing_way + Vector3(0, 0.12, 0)).normalized()
	elif player != null and from == player.position:
		var o := player.eye_position()
		var d := player.look_dir()
		var b := mob.body.aabb()
		var t := _ray_box(o, d, b.position, b.end)
		if t >= 0.0:
			at = o + d * (t + mob.body.half_w * 0.6)
			way = (d + Vector3(0, 0.12, 0)).normalized()
	# (the pellets of one shot count as one blow, though they land one after another)
	var now := Time.get_ticks_msec()
	var all := damage
	var shot := bullets.landing if bullets != null else 0
	if push >= 0.0 and not mob.struck.is_empty() and (shot > 0 and int(mob.struck.shot) == shot or shot == 0 and now - int(mob.struck.ms) < 8): all += float(mob.struck.all)
	mob.struck = {"at": at, "way": way, "hard": throw_of(all, push), "moving": mob.body.vel, "ms": now, "all": all, "shot": shot}
var _arrow: Arrow = null

## how hard a blow throws a body, blocks a second: by what it does, and by a gun's own push
static func throw_of(damage: float, push: float) -> float:
	return clampf(2.4 + damage * 0.2 if push < 0.0 else 2.0 + damage * 0.22 + push * 0.4, 2.6, 7.6)

## a mob dies: drops (when killed by the player), a puff, big slimes split, then it tips over and fades
func kill(mob: Mob, drops: bool) -> void:
	if not mob.alive():
		return
	mob.dead = 0.001
	mob.hp = 0.0
	var b := mob.body
	sfx(voice(mob.type, "death"), b.pos + Vector3(0, mob.head_y, 0), 0.85)
	if drops and mob.young <= 0.0:
		for e: Array in drop_table(mob.type):
			var cond: String = e[4]
			if cond == "small" and mob.size > 1:
				continue
			var n := 0
			if float(e[3]) >= 1.0 or randf() < float(e[3]):
				n = int(e[1]) + randi() % (int(e[2]) - int(e[1]) + 1)
			if cond == "unsheared" and mob.sheared:
				n = 0
			if n > 0:
				Events.emit_event("spawn_drop", {"id": int(e[0]), "count": n, "delay": 0.0 if mob.def.get("boss", false) else 0.4,
					"pos": mob.drop_at() + Vector3(0, 0.5, 0) if mob.def.get("boss", false) else _loot_at(mob.drop_at())})      # (a boss's comes straight to you: his heart rolled into the lava)
	var shade := clampf(maxf(mob.blk, mob.sky * Game.daylight) * 0.9 + 0.1, 0.15, 1.0)
	fx.poof(b.pos, Vector3(b.half_w, b.height * 0.5, b.half_w), Color(0.36, 0.6, 0.42) if mob.type == "slime" else Color(0.85, 0.85, 0.85), shade)
	# big slimes split into little ones
	if mob.type == "slime" and mob.size > 1:
		for i in 2 + randi() % 2:
			var s := mob.small_one(b.pos + Vector3((randf() - 0.5) * 0.6, 0.2, (randf() - 0.5) * 0.6))
			if s != null:
				s.body.vel.y = 4.0
				s.kb = Vector2(randf() - 0.5, randf() - 0.5) * 3.0
				s.angry = 30.0
	Events.emit_event("mob_killed", {"type": mob.type, "pos": b.pos, "by_player": drops})

## a little to one side, but not into a wall: from in there it came out on top of it, out of your sight (the Tyrant's heart,
## three times of fifteen with your back to the rock)
func _loot_at(p: Vector3) -> Vector3:
	var at := p + Vector3(randf() - 0.5, 0.5, randf() - 0.5)
	for x in [-0.15, 0.15]:
		for z in [-0.15, 0.15]:
			if world.is_solid(floori(at.x + x), floori(at.y), floori(at.z + z)): return p + Vector3(0, 0.5, 0)
	return at

## right-click on a creature that has something to say (villagers: their trades). {} if nothing, else
## {"kind": container kind, "data": its data} for gameplay to send as "open_container"
func interact(mob: Mob, player_pos: Vector3) -> Dictionary:
	if mob == null or not is_instance_valid(mob) or not mob.alive() or not mob.has_method("talk"):
		return {}
	return mob.talk(player_pos)

## right-click on a Mossling (food in hand: feed or befriend; empty hand: follow or stay):
## {"handled": bool, "eat": bool}; eat = take one of the held food (gameplay does that)
func companion_use(mob: Mob, stack, player_pos: Vector3) -> Dictionary:
	if not runs or mob == null or not is_instance_valid(mob) or not mob.alive() or not mob.has_method("use_by_player"):
		return {"handled": false, "eat": false}
	return mob.use_by_player(stack, player_pos)

## what the player holds (main.gd sets held_source to the Interaction), for creatures that react to it
var held_source: Object = null
## where the player sleeps (main.gd sets home_source to Survival: its spawn_point, a bedroll's or the world's)
var home_source: Object = null
## the dropped items (main.gd sets it to the DropManager): a bonded Mossling fetches them
var drop_source: Object = null
## what's remembered of the Mossling's burrow trips (main.gd)
var burrows: Burrows = null
## the last monster that hit the player, and the last one the player hit (a Mossling bites them)
var last_attacker: Mob = null
var last_attacker_ms := -100000
var last_struck: Mob = null
var last_struck_ms := -100000
var _companion_blow := false

func home_point() -> Vector3:
	if home_source != null and is_instance_valid(home_source) and home_source.get("spawn_point") != null:
		return home_source.spawn_point
	return player.position if player != null else Vector3.ZERO

## a befriended Mossling bites a monster: a normal blow, but it doesn't count as yours for its next pick
func companion_bite(m: Mob, target: Mob, damage: float) -> bool:
	_companion_blow = true
	var died := hit(target, damage, m.body.pos, false)
	_companion_blow = false
	return died

## Thornhide armour pricks a creature that struck you. Not a blow of yours: no knockback, it can't stagger a boss,
## shields don't stop it, and the death echo's notes and the Mossling's next pick ignore it
func thorns_blow(target: Mob, damage: float) -> bool:
	if target == null or not target.alive():
		return false
	if not runs:
		strike.call("thorns", target, {"damage": damage})
		return false
	target.hp -= damage
	target.hurt = 0.2
	fx.add(target.body.pos + Vector3(0, target.body.height * 0.6, 0), Vector3(0, 1.5, 0), Color(0.55, 0.25, 0.2), 0.3, 0.08, 4.0)
	if target.hp <= 0.0:
		kill(target, true)
		return true
	return false

func held_id() -> int:
	if held_source == null or not is_instance_valid(held_source) or not held_source.has_method("held_id"):
		return 0
	return int(held_source.held_id())

## shears on an unsheared sheep: 1–3 white wool and up to 2 more of its winter coat, regrows in 2–4 minutes
func use_item(mob: Mob, stack) -> bool:
	if mob == null or not is_instance_valid(mob) or not mob.alive() or stack == null:
		return false
	if mob.type == "sheep" and not mob.sheared and mob.young <= 0.0 and String(Items.tool_of(stack).get("type", "")) == "shears":
		if not runs:
			mob.sheared = true
			strike.call("shear", mob, {})
			return true
		mob.sheared = true
		mob.regrow = 120.0 + randf() * 120.0
		Events.emit_event("spawn_drop", {"id": int(Data.block_ids.get("WOOL", 44)), "count": 1 + randi() % 3 + roundi(YearLife.fleece(mob.body.pos) * 2.0),
			"pos": mob.body.pos + Vector3(0, 1.0, 0)})
		if YearLife.fleece(mob.body.pos) >= 0.5: Events.emit_event("year", {"what": "coat"})
		sfx("sheep", mob.body.pos + Vector3(0, mob.head_y, 0), 0.8)
		return true
	return false

## a mob's melee blow lands on the player
func melee(mob: Mob) -> void:
	if not ctx.can_target or mob.fooled:
		return
	Events.emit_event("player_damage", {"amount": mob.damage_amount() * ctx.dmul, "cause": mob.death_cause(), "from": mob.body.pos, "mob": mob})
	last_attacker = mob
	last_attacker_ms = Time.get_ticks_msec()
	# a wild Mossling that sees you get hurt trusts you a little less
	for m in mobs:
		if m.has_method("startle") and m.alive() and m.body.pos.distance_squared_to(ctx.feet) < 100.0:
			m.startle()

## an archer looses an arrow at the player's chest
func shoot_at_player(mob: Mob) -> void:
	var fwd := Vector3(sin(mob.yaw), 0, cos(mob.yaw))
	var origin := mob.body.pos + Vector3(0, mob.body.height * 0.78, 0) + fwd * 0.45
	shoot_arrow(origin, ctx.eye - Vector3(0, 0.3, 0), "mob", mob.arrow_damage() * ctx.dmul)

## aimed shot: leads upward to make up for the drop, with a little scatter
func shoot_arrow(origin: Vector3, target: Vector3, owner: String, dmg: float) -> Arrow:
	var speed := 34.0 if owner == "player" else 22.0
	var dx := target.x - origin.x
	var dz := target.z - origin.z
	var dh := maxf(Vector2(dx, dz).length(), 0.01)
	var t := dh / speed
	var v := Vector3(dx / dh * speed, (target.y - origin.y) / maxf(t, 0.05) + 10.0 * t, dz / dh * speed)
	v.x += (randf() - 0.5) * 1.2
	v.z += (randf() - 0.5) * 1.2
	return launch_arrow(origin, v, owner, dmg)

func launch_arrow(origin: Vector3, velocity: Vector3, owner: String, dmg: float) -> Arrow:
	var a := Arrow.new(origin, velocity, owner, dmg)
	add_child(a)
	arrows.append(a)
	sfx("bow", origin, 0.8)
	Events.emit_event("arrow_loosed", {"at": origin, "vel": velocity, "owner": owner})
	return a

## a mob's arrow reaching the player's box; true if it hit (the arrow is used up)
func arrow_hits_player(a: Arrow) -> bool:
	var p := player.position
	if absf(a.pos.x - p.x) >= 0.4 or absf(a.pos.z - p.z) >= 0.4 or a.pos.y <= p.y or a.pos.y >= p.y + Player.HEIGHT:
		return false
	if Game.state == Game.State.DEAD:
		return false
	if not player.creative:
		Events.emit_event("player_damage", {"amount": a.dmg, "cause": "A dart trap got you." if a.owner_kind == "trap" else "An arrow got you.", "from": a.pos - a.vel.normalized()})
	return true

## a player's arrow reaching a mob
func arrow_hits_mob(a: Arrow) -> bool:
	for m in mobs:
		if not m.alive():
			continue
		for bx in m.hit_boxes():
			if (bx as AABB).grow(0.15).has_point(a.pos):
				_arrow = a
				hit(m, a.dmg, a.pos - a.vel.normalized() * 2.0, false)
				_arrow = null
				return true
	return false

## the sound a creature makes when hurt or killed: its own "<type>_hurt" / "<type>_death" recording when
## there is one, else animals use their call and everything else the shared hit sound
func voice(type: String, kind: String) -> String:
	if Audio.has_sound(type + "_" + kind):
		return type + "_" + kind
	if kind == "death" and Audio.has_sound(type + "_hurt"):
		return type + "_hurt"
	return type if ANIMAL_VOICES.has(type) else "hurt"

## a creature's footstep: the block underfoot, as heavy as the creature ("creature_steps" in audio.json: [volume,
## pitch, which feet are heard: "1" every one, "10" one per stride for four legs, "1110000000000000" a spider's skitter, "0" none:
## a slime only slaps when it lands];
## none = it makes no steps). Every foot of a herd would be 13 to 31 steps a second (Mike's count), so only the
## nearest few are heard, harmless creatures only close by, and those that hunt you count as nearer
const STEP_RANGE := 20.0
const CALM_STEP_RANGE := 8.0
const STEPPERS := 4
const CALM_STEPPERS := 2
func step_sound(mob: Mob, vol := 1.0, foot := 0) -> void:
	var spec = Audio.map.get("creature_steps", {}).get(mob.type)
	if spec == null or player == null:
		return
	var feet := String(spec[2])
	if feet[foot % feet.length()] == "0" or not is_stepper(mob, STEPPERS if mob.hostile else CALM_STEPPERS):
		return
	var at := mob.body.pos
	var who := "foe" if mob.hostile else "calm"
	if mob.body.in_liquid:      # wading
		sfx("splash", at, float(spec[0]) * vol * 0.35, {"pitch": float(spec[1]), "foot": who})
		return
	var under := world.get_block(floori(at.x), floori(at.y - 0.2), floori(at.z))
	if under != Blocks.AIR:
		sfx("step", at, float(spec[0]) * vol, {"mat": YearSigns.ground(world, at, under), "pitch": float(spec[1]), "foot": who})

## how near it counts for being heard, or INF if it's out of earshot
func _step_near(m: Mob) -> float:
	var d := m.body.pos.distance_to(player.position)
	if d > (STEP_RANGE if m.hostile else CALM_STEP_RANGE):
		return INF
	return d * (0.4 if m.hostile else 1.0)

## is it one of the few (`most`) whose steps you hear now? own_kind: only its own kind counts against it
func is_stepper(mob: Mob, most: int, own_kind := false) -> bool:
	var mine := _step_near(mob)
	if mine == INF:
		return false
	var nearer := 0
	for m in mobs:
		if m != mob and (not own_kind or m.type == mob.type) and m.walking and m.alive() and Audio.map.creature_steps.has(m.type) and _step_near(m) < mine:
			nearer += 1
			if nearer >= most:
				return false
	return true

## within `reach` blocks of the player
func is_near(m: Mob, reach: float) -> bool:
	return player != null and m.body.pos.distance_squared_to(player.position) < reach * reach

## idle calls: a kind shares a clock, so ten cows don't moo ten times as often as one
const CALL_GAP := 5.0
var _call_clock := 0.0
var _next_call := {}            # type -> when one of its kind may call again
func may_call(type: String) -> bool:
	if _call_clock < float(_next_call.get(type, 0.0)):
		return false
	_next_call[type] = _call_clock + CALL_GAP + randf() * 4.0
	return true

## the warning before a blow: it has its own voices, and steps and calls hush while it plays (Audio)
func tell(sound: String, pos: Vector3, vol := 1.0, extra := {}) -> void:
	sfx(sound, pos, vol, {"tell": true}.merged(extra))

func sfx(sound: String, pos: Vector3, vol := 1.0, extra := {}) -> void:
	var d := {"name": sound, "pos": pos, "vol": vol, "by": "creature"}
	d.merge(extra)
	Events.emit_event("sfx", d)

# ── saving ──
func save_data() -> Array:
	var out := []
	for m in mobs:
		if m.alive():
			out.append(m.save())
	return out

func load_data(data: Array) -> void:
	for d in data:
		if not d is Dictionary or not d.has("type"):
			continue
		var m := _spawn_saved(String(d.type), Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0))))
		if m != null:
			m.restore(d)

## a portal trip: creatures that go with you (a following Mossling within 8 blocks) are taken out before the
## old dimension saves (dimensions.gd), as save dicts
func take_travelers(feet: Vector3) -> Array:
	var out := []
	for m in mobs.duplicate():
		if m.alive() and m.has_method("travels_with") and m.travels_with(feet):
			out.append(m.save())
			remove(m)
	return out

## ...and put back beside you once the new dimension has loaded
func bring_travelers(list: Array, feet: Vector3) -> void:
	for d in list:
		if not d is Dictionary or not d.has("type"):
			continue
		var m := _spawn_saved(String(d.type), feet)
		if m != null:
			m.restore(d)
			m.place(feet)
			if m.has_method("arrived"):
				m.arrived()

## like spawn(), but trusts the saved spot (its chunk may not be loaded yet)
func _spawn_saved(type: String, pos: Vector3) -> Mob:
	var d: Dictionary = defs().get(type, {})
	if d.is_empty():
		return null
	var script: Script = TYPE_SCRIPTS.get(type, Mob)
	var m: Mob = script.new()
	m.setup(type, d, world, self)
	m.place(pos)
	if world.is_ready_at(floori(pos.x), floori(pos.z)):
		m.refresh_light(world, Game.daylight, true)
	add_child(m)
	mobs.append(m)
	return m

func clear() -> void:
	for m in mobs:
		m.queue_free()
	mobs.clear()
	for a in arrows:
		a.queue_free()
	arrows.clear()
	if bullets != null: bullets.clear()
	if smoke != null: smoke.clear()
	if fx != null:
		fx.clear()
