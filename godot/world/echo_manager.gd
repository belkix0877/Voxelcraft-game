class_name EchoManager
extends Node
## The death echo (docs/design/NEXT-UPDATE.md, section 3) and the Second Wind charm.
##
##   notes        while you play it keeps four tallies on how you fight, in world.json "echo_notes":
##                  melee   blows that landed from close in (under 4 blocks)
##                  ranged  blows that landed from further (guns, bows)
##                  hitrun  close blows after which you backed off 2+ blocks within a second
##                  build   blocks you placed in a fight (a creature hit you in the last 8 s, or one is close)
##                They are halved when they grow large, so recent fights count most.
##   style        style_for(notes): marksman when most blows land from range; bulwark when you build a lot in
##                fights; skirmisher when you often hit and back off; else brawler (and brawler until it knows).
##   a death      survival.echo_hook asks: a fight death (a creature, its arrow, bolt or fireball, or burning
##                right after one hit you) on normal or hard, with no echo already out and something to carry?
##                Then your belongings go into the record (world.json "echo") instead of onto the ground, and the
##                echo rises where you fell. Falls, lava, the void, drowning, starving and traps: no echo.
##                "One echo at a time until it is defeated": while one is out, deaths drop as before.
##   the echo     made from the record whenever you're in its dimension and within 64 blocks (entities/echo.gd).
##                Killed by the Barrow Knight, it waits in the room before his arena, not inside it.
##   beaten       your things drop where it falls, with a bonus (materials by its strength) and a Lost Breath.
##   Second Wind  five Lost Breaths make the charm. Carried, once a day a killing blow leaves you at one heart
##                (not falling out of the world). survival.spare_hook asks.
##
## main.gd owns one (main.echo) while a world is open: setup() after the mobs and dimensions exist.

const ENSURE_RANGE := 64.0
const FIGHT_WINDOW_MS := 8000
const MELEE_DIST := 4.0
const NOTES_CAP := 60.0
const NOT_FIGHTS := ["The lava closed over you.", "The fire got the better of you.", "You went hungry for too long.", "You ran out of air.",
	"That was too far to fall.", "You fell, and there was no ground.", "A dart trap got you."]
const BURNED := "The fire got the better of you."
const VOID := "You fell, and there was no ground."

var main: Node
var echo: Mob = null
var _last_fight_ms := -1000000
var _checks: Array = []          # [mob, dist at the blow, seconds left]
var _ensure_t := 0.0
var _tell_on_respawn := false

func _init() -> void:
	name = "EchoManager"

func setup(m: Node) -> void:
	main = m
	main.survival.echo_hook = on_death
	main.survival.spare_hook = spare
	Events.on("player_damage", _on_player_damage)
	Events.on("player_struck_mob", _on_struck)
	Events.on("block_placed", _on_block_placed)
	Events.on("mob_killed", _on_mob_killed)
	Events.on("respawn_requested", _on_respawn)
	Events.on("got_up", _on_got_up)

func _exit_tree() -> void:
	Events.off("player_damage", _on_player_damage)
	Events.off("player_struck_mob", _on_struck)
	Events.off("block_placed", _on_block_placed)
	Events.off("mob_killed", _on_mob_killed)
	Events.off("respawn_requested", _on_respawn)
	Events.off("got_up", _on_got_up)

# ── the record ──
static func record() -> Dictionary:
	return Game.world_info.get("echo", {})

static func has_echo() -> bool:
	return not record().is_empty()

static func notes() -> Dictionary:
	if not Game.world_info.has("echo_notes"):
		Game.world_info["echo_notes"] = {"melee": 0.0, "ranged": 0.0, "hitrun": 0.0, "build": 0.0}
	return Game.world_info["echo_notes"]

static func note(key: String, n := 1.0) -> void:
	var d := notes()
	d[key] = float(d.get(key, 0.0)) + n
	var total := 0.0
	for k in d: total += float(d[k])
	if total > NOTES_CAP:
		for k in d: d[k] = float(d[k]) * 0.5

## the fight style that matches the notes
static func style_for(n: Dictionary) -> String:
	var melee := float(n.get("melee", 0.0))
	var ranged := float(n.get("ranged", 0.0))
	var hitrun := float(n.get("hitrun", 0.0))
	var build := float(n.get("build", 0.0))
	var blows := melee + ranged
	if blows < 4.0:
		return "brawler"
	if ranged / blows >= 0.55:
		return "marksman"
	if build >= 4.0 and build >= blows * 0.35:
		return "bulwark"
	if melee > 0.0 and hitrun / melee >= 0.4:
		return "skirmisher"
	return "brawler"

## is this death a fight death? (the killing blow from a creature, or burning just after one hit you)
func is_fight(cause: String) -> bool:
	if cause == BURNED:
		return Time.get_ticks_msec() - _last_fight_ms < FIGHT_WINDOW_MS
	return not NOT_FIGHTS.has(cause)

## the echo's numbers from what you carried: {hp, dmg, weapon, armor: [4 ids], tier}
static func stats_for(slots: Array, armor: Array, style: String) -> Dictionary:
	var pts := 0
	var ids := [0, 0, 0, 0]
	for i in mini(armor.size(), 4):
		var s = armor[i]
		if s == null: continue
		ids[i] = int(s.id)
		pts += int(Items.info(int(s.id)).get("armor", {}).get("points", 0))
	var best_melee := 0
	var best_dmg := 1.0
	var ranged := 0
	for s in slots:
		if s == null: continue
		var id := int(s.id)
		var info := Items.info(id)
		var d := float(info.get("dmg", 0.0))
		var tool: Dictionary = info.get("tool", {})
		if d > best_dmg and String(tool.get("type", "")) in ["sword", "axe"]:
			best_dmg = d
			best_melee = id
		if ranged == 0 and (Guns.is_gun(s) or id == int(Data.item_ids.get("BOW", 165))):
			ranged = id
	var weapon := ranged if style == "marksman" and ranged != 0 else best_melee
	var hp := clampf(20.0 + pts * 1.5, 20.0, 56.0)
	var dmg := clampf(best_dmg * 0.65, 2.5, 6.0) if style != "marksman" else clampf(2.5 + pts * 0.12, 2.5, 5.0)
	var tier := clampi(int(pts / 6.0) + (1 if best_dmg >= 6.0 else 0), 0, 4)
	return {"hp": hp, "dmg": dmg, "weapon": weapon, "armor": ids, "tier": tier}

# ── survival's hooks ──
## true when your death echo takes your belongings (survival then clears the inventory instead of dropping it)
func on_death(cause: String, slots: Array, armor: Array) -> bool:
	if has_echo() or Game.difficulty() == "peaceful" or not is_fight(cause):
		return false
	var any := false
	for s in slots + armor:
		if s != null:
			any = true
			break
	if not any:
		return false
	var p: Vector3 = main.player.position
	var barrows = main.get("barrows")
	if barrows != null:
		p = barrows.echo_spot(p)   # not inside the Barrow Knight's sealed arena
	var hollows = main.get("hollows")
	if hollows != null:
		p = hollows.echo_spot(p)   # nor in the Mire Warden's flooded hall
	var at := stand_spot(main.world, p)
	if not has_ground(main.world, at):
		return false   # struck down over the void: what you carried falls into it, and so would an echo
	var style := style_for(notes())
	var rec := stats_for(slots, armor, style)
	rec.style = style
	rec.dim = main.dims.dim if main.dims != null else Dims.OVER
	rec.x = at.x
	rec.y = at.y
	rec.z = at.z
	rec.slots = slots
	rec.armor_stacks = armor
	rec.day = int(main.day)
	Game.world_info["echo"] = rec
	_tell_on_respawn = true
	_spawn()
	Events.emit_event("echo_risen", {"pos": at, "style": style})
	main.call_deferred("save_game")
	return true

## Second Wind: once a day a killing blow leaves you at one heart
func spare(cause: String) -> bool: return wind_holds(main, cause)

static func wind_holds(main: Node, cause: String) -> bool:
	if cause == VOID or main.inventory.count(int(Data.item_ids.get("SECOND_WIND", 203))) <= 0:
		return false
	if int(Game.world_info.get("second_wind_day", -1)) == int(main.day):
		return false
	Game.world_info["second_wind_day"] = int(main.day)
	Events.emit_event("came_by", {"how": "wind", "day": int(main.day)})
	Events.emit_event("toast", {"text": "Your Second Wind holds. It will be ready again tomorrow."})
	Events.emit_event("sfx", {"name": "chime"})
	return true

## a free 2-high spot to stand near p (up first, then a little around); p itself if none
static func stand_spot(w: VoxelWorld, p: Vector3) -> Vector3:
	var x0 := floori(p.x)
	var y0 := floori(p.y)
	var z0 := floori(p.z)
	for r in [0, 1, 2, 3]:
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				for dy in [0, 1, -1, 2, 3, -2, 4, 5, 6]:
					var x: int = x0 + dx
					var y: int = y0 + dy
					var z: int = z0 + dz
					if y < 1 or y > Blocks.CH - 3:
						continue
					if w.is_solid(x, y - 1, z) and not w.is_solid(x, y, z) and not w.is_solid(x, y + 1, z) \
							and w.get_block(x, y, z) != Blocks.LAVA:
						return Vector3(x + 0.5, y, z + 0.5)
	return p

## is there any ground under this place, however far down? (the Skyreach has none under much of it)
static func has_ground(w: VoxelWorld, p: Vector3) -> bool:
	if w == null: return true
	for y in range(clampi(floori(p.y), 0, Blocks.CH - 1), -1, -1):
		if w.is_solid(floori(p.x), y, floori(p.z)): return true
	return false

## would things thrown about here all come to rest on something, and not in lava or the void?
static func firm(w: VoxelWorld, p: Vector3) -> bool:
	if w == null: return true
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var y := clampi(floori(p.y + 0.6), 0, Blocks.CH - 1)
			while y >= 0 and w.get_block(floori(p.x) + dx, y, floori(p.z) + dz) != Blocks.LAVA and not w.is_solid(floori(p.x) + dx, y, floori(p.z) + dz): y -= 1
			if y < 0 or not w.is_solid(floori(p.x) + dx, y, floori(p.z) + dz): return false
	return true

## this place, or the nearest with ground under it (Vector3.INF: there's none about, or it isn't loaded yet)
static func ashore(w: VoxelWorld, p: Vector3) -> Vector3:
	if has_ground(w, p): return p
	for r in range(2, int(ENSURE_RANGE) + 1, 2):
		for i in 16:
			var a := TAU * i / 16.0
			var x := floori(p.x + cos(a) * r)
			var z := floori(p.z + sin(a) * r)
			for y in range(Blocks.CH - 3, 0, -1):
				if w.is_solid(x, y, z): return Vector3(x + 0.5, y + 1, z + 0.5)
	return Vector3.INF

# ── keeping the echo in the world ──
func _physics_process(dt: float) -> void:
	for i in range(_checks.size() - 1, -1, -1):
		var ch: Array = _checks[i]
		ch[2] = float(ch[2]) - dt
		if float(ch[2]) > 0.0:
			continue
		var m = ch[0]              # (no type: it may be gone, and handing a freed creature to a Mob stops this function)
		if is_instance_valid(m) and main.player != null:
			var d := Vector2(m.body.pos.x - main.player.position.x, m.body.pos.z - main.player.position.z).length()
			if d > float(ch[1]) + 2.0:
				note("hitrun")
		_checks.remove_at(i)
	_ensure_t -= dt
	if _ensure_t <= 0.0:
		_ensure_t = 2.0
		_ensure()

## the echo exists whenever you're in its dimension and near enough
func _ensure() -> void:
	if echo != null and (not is_instance_valid(echo) or not echo.alive() or not main.mobs.mobs.has(echo)):
		echo = null
	var rec := record()
	if rec.is_empty() or main.mobs == null or main.player == null:
		return
	var here: String = main.dims.dim if main.dims != null else Dims.OVER
	if String(rec.get("dim", Dims.OVER)) != here:
		if echo != null:
			main.mobs.remove(echo)
			echo = null
		return
	if echo != null and echo.body.pos.y < 1.0:
		main.mobs.remove(echo)      # it went over the edge: it rises again where it was
		echo = null
	if echo != null:
		_your_door()
		return
	var at := Vector3(float(rec.x), float(rec.y), float(rec.z))
	var p: Vector3 = main.player.position
	if Vector2(at.x - p.x, at.z - p.z).length() > ENSURE_RANGE or not main.world.is_ready_at(floori(at.x), floori(at.z)):
		return
	var dry := ashore(main.world, at)      # (echoes from before 1.2 could be left over the void, out of reach for good)
	if dry == Vector3.INF:
		_ensure_t = 10.0
		return
	rec.x = dry.x
	rec.y = dry.y
	rec.z = dry.z
	_spawn()

func _spawn() -> void:
	var rec := record()
	var at := Vector3(float(rec.x), float(rec.y), float(rec.z))
	var m: Mob = main.mobs._spawn_saved("echo", at)
	if m == null:
		return
	m.call("configure", rec)
	echo = m
	_your_door()

## near where you wake it waits for your first blow (as far off as it would follow you)
func _your_door() -> void:
	var w: Vector3 = main.survival.spawn_point
	var e := echo as Mob
	e.set("your_door", (main.dims == null or main.dims.dim == Dims.OVER) and Vector2(w.x - e.get("home").x, w.z - e.get("home").z).length() < 28.0)

## you're on your feet again: whatever fight it was in with you is over
func _on_got_up(_d: Dictionary) -> void:
	if echo == null or not is_instance_valid(echo) or not echo.alive(): return
	_your_door()
	echo.set("_biding", echo.get("your_door"))
	echo.call("calm")

# ── notes ──
func _on_player_damage(d: Dictionary) -> void:
	if d.has("from"):
		_last_fight_ms = Time.get_ticks_msec()

func _on_struck(d: Dictionary) -> void:
	var mob = d.get("mob")
	if mob is Mob and mob.type == "echo":
		return   # how you fight your own echo doesn't teach the next one
	var dist := float(d.get("dist", 0.0))
	if dist < MELEE_DIST:
		note("melee")
		# one pending back-off check per creature: two quick blows and one step back is one hit-and-run, not two
		_checks = _checks.filter(func(ch: Array) -> bool: return ch[0] != mob)
		_checks.append([mob, dist, 1.0])
	else:
		note("ranged")

func _on_block_placed(_d: Dictionary) -> void:
	if main.player == null or main.mobs == null:
		return
	if Time.get_ticks_msec() - _last_fight_ms < FIGHT_WINDOW_MS or main.mobs.hostiles_near(main.player.position, 10.0) > 0:
		note("build")

# ── beaten ──
func _on_mob_killed(d: Dictionary) -> void:
	if String(d.get("type", "")) != "echo":
		return
	if not bool(d.get("by_player", false)):
		echo = null
		return   # something else got it (it shouldn't): it comes back from the record
	var rec := record()
	if rec.is_empty():
		return
	var at: Vector3 = d.get("pos", Vector3(float(rec.x), float(rec.y), float(rec.z)))
	var thrown := firm(main.world, at)
	if not thrown and main.player != null:
		at = main.player.position       # over lava or the void half of it was gone before you got there: it comes to you
	for s in rec.get("slots", []) + rec.get("armor_stacks", []):
		if s == null or not s is Dictionary:
			continue
		var st: Dictionary = ints(s)
		_drop(st, at, thrown)
	for b in bonus(int(rec.get("tier", 0))):
		_drop(Items.mk_stack(int(b[0]), int(b[1])), at, thrown)
	Game.world_info.erase("echo")
	echo = null
	Events.emit_event("toast", {"text": "You beat your echo. Your things are back, with a Lost Breath."})
	Events.emit_event("sfx", {"name": "chime"})
	main.call_deferred("save_game")

func _drop(st: Dictionary, at: Vector3, thrown := true) -> void:
	var dd := {"id": int(st.id), "count": int(st.get("count", 1)), "pos": at + Vector3(0, 0.6, 0),
		"vel": Vector3(randf_range(-2.5, 2.5), randf_range(3, 5), randf_range(-2.5, 2.5)) if thrown else Vector3.ZERO, "stack": st}
	if st.has("dur"): dd.dur = int(st.dur)
	Events.emit_event("spawn_drop", dd)

## the bonus for beating an echo of this tier (0-4): [[id, count], ...], always ending with a Lost Breath
static func bonus(tier: int) -> Array:
	var iron := int(Data.item_ids.get("IRON", 102))
	var gold := int(Data.item_ids.get("GOLD", 103))
	var diamond := int(Data.item_ids.get("DIAMOND", 104))
	var out := []
	match clampi(tier, 0, 4):
		0: out = [[iron, 2]]
		1: out = [[iron, 3], [gold, 1]]
		2: out = [[iron, 3], [gold, 2]]
		3: out = [[gold, 2], [diamond, 1]]
		_: out = [[gold, 3], [diamond, 2]]
	out.append([int(Data.item_ids.get("LOST_BREATH", 202)), 1])
	return out

## JSON turns whole numbers into floats: back to ints (ids, counts, durability, a gun's rounds)
static func ints(v):
	if v is float and v == floorf(v) and absf(v) < 1e9:
		return int(v)
	if v is Dictionary:
		var o := {}
		for k in v: o[k] = ints(v[k])
		return o
	if v is Array:
		var a := []
		for x in v: a.append(ints(x))
		return a
	return v

func _on_respawn(_d: Dictionary) -> void:
	if _tell_on_respawn:
		_tell_on_respawn = false
		Events.emit_event("toast", {"text": "Your echo waits where you fell, as long as it takes. Bring a weapon and beat it to get your things back."})
