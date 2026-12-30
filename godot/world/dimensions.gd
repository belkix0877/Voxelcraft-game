class_name Dimensions
extends Node
## Dimensions at play (ported from legacy-web/game/js/17_game.js switchDim, lightPortal use, the Ember Effigy,
## respawn, portal travel in step(), the boss bar in the HUD frame and spawn.js "bosses"):
##
##   travel           standing in a portal for a moment (2.5 s, 1 s in creative) with a swirling tint and a
##                    rising hum takes you through. The current dimension's chunks and entities are saved
##                    in its own folder (the Overworld at the top of the world folder, the others under
##                    dims/<name>/), the world swaps generator and folder, and you arrive at the linked
##                    portal near the same x/z — or a new portal is built on safe ground — stepping out
##                    facing away from it. The dimension you're in is kept in world.json ("dim"), with
##                    your last position in each ("dim_pos") and beaten bosses ("bosses").
##   portals          the Ember Striker / Rift Key light frames (Portals.light), worn by 1; breaking a frame
##                    collapses its portal (any solid block next to a portal sheet that goes away).
##   bosses           the Ember Effigy calls up the Cinder Tyrant (only in the Emberdeep); the Void Wyrm
##                    comes when you approach the Skyreach's home island until it is beaten. Boss bars:
##                    "boss_bar" {visible: true, name, frac} / {visible: false}.
##   the rest         dying in another dimension sends you home to your spawn point; falling into the
##                    void kills (creative: back to the top); beds only work in the Overworld; each
##                    dimension's sky, fog and light (Dims.LOOK) replace the Overworld's day cycle.
##
## main.gd owns one (main.dims) while a world is open: begin() before streaming, before_save() at the
## start of save_game(), apply_sky() at the end of _update_sky().

const PORTAL_TIME := 2.5
const PORTAL_TIME_CREATIVE := 1.0
const COOLDOWN := 4.0
const LOAD_RADIUS := 2
const BOSS_BAR_RANGE := 90.0

var main: Node
var dim := Dims.OVER
var traveling := false
var in_portal := 0.0
var portal_fx := 0                # the kind of portal last stood in (for the tint)
var cooldown := 0.0
var overlay: PortalOverlay
var landing := Vector3.INF         # where you came into this dimension: with friends here, you get up there again
var _boss_key := ""
var _boss_t := 0.0
var _look_dim := ""
var _stars: Texture2D

func _init() -> void:
	name = "Dimensions"

## main._start_world: the world and its systems exist but nothing has streamed yet
func begin(m: Node, info: Dictionary) -> void:
	main = m
	Dims.register_mobs()
	var d := String(info.get("dim", Dims.OVER))
	dim = d if Dims.ALL.has(d) else Dims.OVER
	landing = WorldSave.to_v3((info.get("dim_gate", {}) as Dictionary).get(dim), Vector3.INF)
	_use_dim(dim, false)
	overlay = PortalOverlay.new()
	add_child(overlay)
	Events.on("block_changed", _on_block_changed)
	Events.on("mob_killed", _on_mob_killed)
	main.survival.home_hook = _respawn_home
	main.survival.away_hook = func() -> bool: return dim != Dims.OVER
	main.survival.landing_hook = func() -> Vector3: return landing if dim != Dims.OVER and with_friends() else Vector3.INF
	main.interaction.dims = self

func _exit_tree() -> void:
	Events.off("block_changed", _on_block_changed)
	Events.off("mob_killed", _on_mob_killed)
	Events.emit_event("boss_bar", {"visible": false})   # quit mid-fight: the HUD outlives the world
	if main != null and main.survival != null and is_instance_valid(main.survival):
		main.survival.home_hook = Callable()
		main.survival.away_hook = Callable()
		main.survival.landing_hook = Callable()

func with_friends() -> bool: return Game.together or Game.visiting()

## points the world (and the spawner) at a dimension's generator and folder
func _use_dim(d: String, reset: bool) -> void:
	var w: VoxelWorld = main.world
	var sv: WorldSave = main.company.land if Game.visiting() else main.save if d == Dims.OVER else WorldSave.new(Dims.save_dir(Game.world_dir(), d))
	var g: WorldGen = w.gen if (d == Dims.OVER and not reset and not (w.gen is EmberGen or w.gen is SkyGen)) else Dims.make_gen(d, w.world_seed)
	if d == Dims.OVER:
		g.gen_version = w.gen_version   # Barrows only in worlds made with them (gen 2)
	w.frost_line = main.seasons.frost.line() if d == Dims.OVER and main.seasons != null else -99.0
	if reset:
		w.reset(g, sv)
	else:
		w.gen = g
		w.save = sv
	w.void_below = d == Dims.SKY     # the Skyreach has no floor: falling below the islands is the void
	if main.mobs != null:
		main.mobs.spawner.dim = d
	Game.world_info["dim"] = d

func before_save() -> void:
	if main == null or main.player == null:
		return
	# saved while dead in another dimension: come back home (respawned, as the death screen would)
	var dead: bool = main.survival.dead
	Game.world_info["dim"] = Dims.OVER if dead else dim
	if not dead:
		_remember(dim, main.player.position)

func _remember(d: String, p: Vector3) -> void:
	var dp: Dictionary = Game.world_info.get("dim_pos", {})
	dp[d] = WorldSave.v3(p)
	Game.world_info["dim_pos"] = dp

func bosses_beaten() -> Dictionary:
	if not Game.world_info.has("bosses"):
		Game.world_info["bosses"] = {}
	return Game.world_info["bosses"]

# ── every tick: portals and the void ──
func _physics_process(dt: float) -> void:
	if main == null or main.world == null or main.player == null or traveling:
		return
	var p: Player = main.player
	var w: VoxelWorld = main.world
	if Game.together and not Game.visiting():
		main.company.crossing.step(dt)         # (all of you, or nobody)
		if traveling: return
	if Game.state != Game.State.PLAYING:
		overlay.set_amount(0.0, portal_fx == Dims.SKY_PORTAL)
		return
	var pid := Crossing.sheet_at(w, p.position)
	cooldown -= dt
	if pid != 0 and with_friends():
		in_portal = minf(in_portal + dt, PORTAL_TIME * 0.6)
		portal_fx = pid
	elif pid != 0:
		in_portal += dt
		portal_fx = pid
		if in_portal > (PORTAL_TIME_CREATIVE if p.creative else PORTAL_TIME) and cooldown <= 0.0:
			travel(Dims.portal_target(pid, dim), pid)
			return
	else:
		in_portal = maxf(0.0, in_portal - dt * 2.0)
	overlay.set_amount(minf(0.85, in_portal / PORTAL_TIME), portal_fx == Dims.SKY_PORTAL)
	# falling out of the world (the Skyreach's void)
	if dim != Dims.OVER and p.position.y < -12.0:
		if p.creative:
			p.spawn_at(Vector3(p.position.x, Blocks.CH + 4, p.position.z))
		else:
			main.survival.damage(1000.0, "You fell, and there was no ground.", {"raw": true})

func _process(dt: float) -> void:
	if main == null or main.mobs == null or main.player == null or traveling:
		return
	_update_boss_bar()
	_boss_t -= dt
	if _boss_t <= 0.0 and Game.simulating():
		_boss_t = 1.0
		_maybe_wyrm()

# ── travel ──
## in a friend's world: the host is on the way. Whatever was open closes, and the colours turn till the land over there is made
func set_off(to: String) -> void:
	if not Dims.ALL.has(to) or traveling: return
	if Game.state == Game.State.INVENTORY: main.ui.close_container()
	Game.set_state(Game.State.LOADING)
	overlay.travel_begin(Dims.display_name(to), to == Dims.SKY or (to == Dims.OVER and dim == Dims.SKY))
	Events.emit_event("sfx", {"name": "fizz", "vol": 0.8, "pitch": 0.6})

## takes the player to another dimension, and with friends in this world all of them. In a friend's world it's the host's to say
## (net/guest.gd _went). With a portal id: arrives at (or builds) the linked portal near
## the same x/z. With arrive (a Vector3): exactly there (respawning at home). Otherwise: on safe ground
## where you last were in that dimension.
func travel(to: String, portal := 0, arrive = null) -> void:
	if traveling or not Dims.ALL.has(to) or main == null or main.world == null:
		return
	var w: VoxelWorld = main.world
	var p: Player = main.player
	var my_world := w
	var ours := not Game.visiting()
	if ours:
		if main.company != null: main.company.setting_off(to)
		Game.set_state(Game.State.LOADING)
		overlay.travel_begin(Dims.display_name(to), portal == Dims.SKY_PORTAL or (portal == 0 and to == Dims.SKY))
		Events.emit_event("sfx", {"name": "fizz", "vol": 0.8, "pitch": 0.6})
	else: set_off(to)
	traveling = true
	if main.angling != null: main.angling.come_home()      # (while its water is still there)
	if main.fishes != null: main.fishes.clear()
	# leave: everything of this dimension goes to its folder
	if ours: _remember(dim, p.position)
	# a following Mossling close by comes along (taken out before this dimension saves)
	var travelers: Array = main.mobs.take_travelers(p.position) if ours and main.mobs != null and main.mobs.has_method("take_travelers") else []
	if ours: _save_here()
	main.mobs.clear()
	main.drops.clear()
	if main.felling != null: main.felling.clear()
	main.block_entities.clear()
	main.sim.clear()
	if main.traps != null:
		main.traps.clear()
	if main.get("progression") != null:
		main.progression.clear()
	_boss_key = ""
	Events.emit_event("boss_bar", {"visible": false})
	dim = to
	_use_dim(to, true)
	# where to look for the ground
	var target := p.position
	if arrive is Vector3:
		target = arrive
	elif portal == 0:
		var dp: Dictionary = Game.world_info.get("dim_pos", {})
		target = WorldSave.to_v3(dp.get(to), w.gen.find_spawn())
	p.spawn_at(Vector3(target.x, Blocks.CH - 2, target.z))
	var ed = w.save.load_json("entities.json")
	if ed is Dictionary:
		main.block_entities.load_data(ed.get("blocks", {}))
		main.drops.load_data(ed.get("drops", []))
	# stream the new surroundings
	var t0 := Time.get_ticks_msec()
	while true:
		w.update(p.position, 30.0)
		var m := w.meshed_around(p.position, LOAD_RADIUS)
		overlay.travel_progress(m.x, m.y)
		if m.x >= m.y or Time.get_ticks_msec() - t0 > 60000:
			break
		await get_tree().process_frame
		if main == null or main.world != my_world:
			traveling = false
			return
	var ax := floori(target.x)
	var az := floori(target.z)
	if portal != 0:
		var spot := Portals.find_near(w, ax, az, portal, 24)
		if spot.is_empty():
			spot = Portals.build(w, Portals.arrival_ground(w, ax, az, to), Dims.frame_of(portal), portal, to)
		var sp: Vector3i = spot.pos
		var axis: int = spot.axis
		# step out facing away from the portal
		p.spawn_at(Vector3(sp.x + 0.5 + (1.6 if axis else 0.0), sp.y, sp.z + 0.5 + (0.0 if axis else 1.6)))
		p.yaw = -PI / 2.0 if axis else PI
		p.pitch = 0.0
	elif arrive is Vector3:
		p.spawn_at(arrive)
	else:
		var g := Portals.arrival_ground(w, ax, az, to)
		p.spawn_at(Vector3(g.x + 0.5, g.y, g.z + 0.5))
	while w.is_solid(floori(p.position.x), floori(p.position.y), floori(p.position.z)) or w.is_solid(floori(p.position.x), floori(p.position.y + 1), floori(p.position.z)):
		p.position.y += 1.0
	p.fall_start = p.position.y
	cooldown = COOLDOWN
	in_portal = 0.0
	if ed is Dictionary and main.mobs != null:
		main.mobs.load_data(ed.get("mobs", []))
	if main.mobs != null and not travelers.is_empty():
		main.mobs.bring_travelers(travelers, p.position)
	if ours:
		landing = p.position
		var gates: Dictionary = Game.world_info.get("dim_gate", {})
		gates[dim] = WorldSave.v3(landing)
		Game.world_info["dim_gate"] = gates
	else: landing = WorldSave.to_v3((Game.world_info.get("dim_gate", {}) as Dictionary).get(dim), p.position)
	if main.company != null: main.company.arrived()
	if arrive is Vector3 and ours:
		Events.emit_event("got_up", {"pos": p.position})
	Game.set_state(Game.State.PLAYING)
	overlay.travel_end()
	Events.emit_event("toast", {"text": Dims.display_name(to)})
	Events.emit_event("dimension_changed", {"dim": to})
	traveling = false
	main.save_game()

## the current dimension's edited chunks, block entities, drops and creatures
func _save_here() -> void:
	var w: VoxelWorld = main.world
	if main.sim != null:
		main.sim.settle_falling()
	w.save_chunks()
	w.save.save_json("entities.json", {"blocks": main.block_entities.save_data(), "drops": main.drops.save_data() + (main.felling.save_data() if main.felling != null else []),
		"mobs": main.mobs.save_data() if main.mobs != null else []})

## survival.respawn(): dying in another dimension sends you home to your spawn point
func _respawn_home() -> bool:
	if dim == Dims.OVER:
		return false
	travel(Dims.OVER, 0, main.survival.spawn_point)
	return true

# ── items ──
## Interaction._use_item hook: portal keys, the Ember Effigy, and water boiling away in the Emberdeep.
## True if the click was used.
func use_item(ix: Interaction, s: Dictionary) -> bool:
	var id := int(s.id)
	var info := Items.info(id)
	if dim == Dims.EMBER and int(info.get("places", 0)) == Blocks.WATER and info.has("empties") and not ix.target.is_empty():
		# too hot for water: it boils away (the bucket comes back empty)
		var t: Dictionary = ix.target
		var tp: Vector3i = t.pos
		var at := Vector3(tp + Vector3i(t.normal)) + Vector3(0.5, 0.6, 0.5)
		Events.emit_event("sfx", {"name": "fizz", "pos": at})
		_burst(at, Color(0.85, 0.85, 0.85), 14, 1.5)
		if not ix.creative():
			ix.inv.slots[ix.selected] = Items.mk_stack(int(info.empties))
			ix.inv.changed()
		return true
	var portal := Dims.portal_for_key(id)
	if portal != 0:
		var t: Dictionary = ix.target
		Events.emit_event("player_swing", {})
		if Game.visiting() and not t.is_empty(): main.company.use("key", {"at": t.pos, "side": Vector3i(t.normal)})
		else: used("key", light_portal(t.pos, Vector3i(t.normal), portal) if not t.is_empty() else FRAMES[portal])
		return true
	if id == int(Data.item_ids.get("EMBER_EFFIGY", 185)):
		use_effigy(ix)
		return true
	if id == int(Data.item_ids.get("BRAMBLE_HORN", 204)) and main.get("progression") != null:
		main.progression.use_horn(ix)
		return true
	if id == WaterGear.lantern_id() and main.get("water_gear") != null:
		main.water_gear.use_lantern()
		return true
	return false

const FRAMES := {Dims.EMBER_PORTAL: "Strike the inside of a basalt frame (2×3 opening or larger)", Dims.SKY_PORTAL: "Use it on the inside of an ember brick frame (2×3 opening or larger)"}

static func effigy() -> int: return int(Data.item_ids.get("EMBER_EFFIGY", 185))

## lights the frame that was struck there: "" or why not
func light_portal(block: Vector3i, side: Vector3i, portal: int) -> String:
	if not Portals.light(main.world, block, side, Dims.frame_of(portal), portal): return FRAMES[portal]
	var at := Vector3(block + side) + Vector3(0.5, 0.5, 0.5)
	Events.emit_event("sfx", {"name": "fizz", "pos": at})
	Events.emit_event("sfx", {"name": "chime", "pos": at})
	_burst(at, Color(1.0, 0.6, 0.2) if portal == Dims.EMBER_PORTAL else Color(0.7, 0.5, 1.0), 24)
	return ""

## what came of it, here or in the host's game: "" it worked, and the key is worn or the effigy gone
func used(what: String, why: String) -> void:
	var ix: Interaction = main.interaction
	if why != "": Events.emit_event("toast", {"text": why, "kind": "warn"})
	elif what == "key":
		if Dims.portal_for_key(ix.held_id()) != 0: ix.wear_tool(1)
	elif what == "effigy" and not main.player.creative:
		if ix.held_id() == effigy(): ix.inv.slots[ix.selected] = null
		else: ix.inv.take(effigy(), 1)
		ix.inv.changed()

## the Ember Effigy calls up the Cinder Tyrant, but only in the Emberdeep
func use_effigy(_ix: Interaction) -> Mob:
	if Game.visiting():
		main.company.use("effigy")
		return null
	var why := call_tyrant(main.player)
	used("effigy", why)
	if why != "": return null
	for m in main.mobs.mobs: if m.type == "tyrant" and m.alive(): return m
	return null

## before whoever holds up the effigy: "" or why it doesn't stir
func call_tyrant(p: Player) -> String:
	if dim != Dims.EMBER: return "The effigy only stirs in the Emberdeep"
	for m in main.mobs.mobs: if m.type == "tyrant" and m.alive(): return "The Cinder Tyrant is already here"
	var d := p.look_dir()
	var hd := Vector2(d.x, d.z)
	hd = hd.normalized() if hd.length_squared() > 1e-4 else Vector2(0, -1)
	# a free 3×3, 4-high space near the player's own height (not on the surface above a cave):
	# the spot 8 blocks ahead first, then the nearest others 4–12 blocks away
	var at := Vector3.ZERO
	var found := false
	var ahead := Vector2(p.position.x, p.position.z) + hd * 8.0
	var spots: Array[Vector2i] = []
	for ox in range(-12, 13):
		for oz in range(-12, 13):
			var r := Vector2(ox, oz).length()
			if r >= 4.0 and r <= 12.0:
				spots.append(Vector2i(floori(p.position.x) + ox, floori(p.position.z) + oz))
	spots.sort_custom(func(u: Vector2i, v: Vector2i) -> bool:
		return ahead.distance_squared_to(Vector2(u) + Vector2(0.5, 0.5)) < ahead.distance_squared_to(Vector2(v) + Vector2(0.5, 0.5)))
	# only a spot you can see from where you stand: he must never wake behind a wall of rock (refused, the effigy is kept)
	for c in spots:
		var y := tyrant_room(main.world, c.x, floori(p.position.y), c.y)
		if y < 0:
			continue
		at = Vector3(c.x + 0.5, y, c.y + 0.5)
		if clear_line(main.world, p.eye_position(), at + Vector3(0, 1.7, 0)):
			found = true
			break
	if not found: return "There's no open room for the Cinder Tyrant here. Try a wider spot."
	_burst(at + Vector3(0, 1.0, 0), Color(1.0, 0.5, 0.1), 40, 3.0)
	return "" if spawn_boss("tyrant", at) != null else "The Cinder Tyrant doesn't come"

## nothing solid on the straight line between two points
static func clear_line(w: VoxelWorld, a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / 0.1)
	for i in n + 1:
		var q := a.lerp(b, float(i) / maxi(n, 1))
		if Blocks.solid[w.get_block(floori(q.x), floori(q.y), floori(q.z))] == 1:
			return false
	return true

## the floor y of a free 3×3 space, 4 blocks high, over solid ground, within a few blocks of y0; -1 if none
static func tyrant_room(w: VoxelWorld, x: int, y0: int, z: int) -> int:
	for dy in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, 6]:
		var y: int = y0 + dy
		if y < 2 or y > Blocks.CH - 5 or not Blocks.solid[w.get_block(x, y - 1, z)] == 1:
			continue
		var free := true
		for ox in range(-1, 2):
			for oz in range(-1, 2):
				for oy in 4:
					if Blocks.solid[w.get_block(x + ox, y + oy, z + oz)] == 1:
						free = false
						break
				if not free: break
			if not free: break
		if free:
			return y
	return -1

# ── bosses ──
func spawn_boss(type: String, pos: Vector3) -> Mob:
	var mm: MobManager = main.mobs
	var m := mm.spawn(type, pos)
	if m == null:
		m = mm._spawn_saved(type, pos)
	if m == null:
		return null
	Events.emit_event("sfx", {"name": "roar", "vol": 1.0})
	Events.emit_event("toast", {"text": "%s awakens!" % String(m.def.get("name", type))})
	if Game.together:
		main.company.tell_all("%s awakens!" % String(m.def.get("name", type)))
		main.company.pass_on(Wire.HEAR, {"name": "roar", "pos": pos, "vol": 1.0})
	Events.emit_event("boss_awakened", {"type": type})
	return m

## the Void Wyrm guards the Skyreach's home island until it is beaten (spawns.json "bosses")
func _maybe_wyrm() -> void:
	if dim != Dims.SKY or Game.visiting() or bool(bosses_beaten().get("wyrm", false)) or Game.difficulty() == "peaceful":
		return
	var rules: Dictionary = Data.tables.get("spawns", {})
	for b: Dictionary in rules.get("bosses", []):
		if String(b.get("dim", "")) != dim:
			continue
		var type := String(b.type)
		var near := float(b.get("radius", 110))
		if not ([main.player] + main.mobs.others).any(func(who: Player) -> bool: return Vector2(who.position.x, who.position.z).length() < near and not (who is Friend and who.dead)):
			continue
		var present := false
		for m in main.mobs.mobs:
			if m.type == type and m.dead < 1.0:
				present = true
		if present:
			continue
		var at: Array = b.get("at", [42, 54, 0])
		spawn_boss(type, Vector3(float(at[0]), float(at[1]) * Dims.VS, float(at[2])))

func _on_mob_killed(d: Dictionary) -> void:
	var type := String(d.get("type", ""))
	var def: Dictionary = MobManager.defs().get(type, {})
	if not bool(def.get("boss", false)):
		return
	bosses_beaten()[type] = true
	if Game.together and not Game.visiting(): main.company.fallen(type, d.get("pos", main.player.position))
	Events.emit_event("toast", {"text": "%s has fallen!" % String(def.get("name", type))})
	Events.emit_event("sfx", {"name": "chime"})
	Events.emit_event("sfx", {"name": "boom", "vol": 1.0})
	main.call_deferred("save_game")

## "boss_bar" for the nearest living boss within range (sent only when it changes)
func _update_boss_bar() -> void:
	var best: Mob = null
	var best_d := BOSS_BAR_RANGE
	var p: Vector3 = main.player.position
	for m in main.mobs.mobs:
		if not m.alive() or not bool(m.def.get("boss", false)):
			continue
		var dd := Vector2(m.body.pos.x - p.x, m.body.pos.z - p.z).length()
		if dd < best_d:
			best_d = dd
			best = m
	if best == null:
		if _boss_key != "":
			_boss_key = ""
			Events.emit_event("boss_bar", {"visible": false})
		return
	var enraged: bool = best.get("enraged") == true
	var bname := String(best.def.get("name", best.type)) + (" · enraged" if enraged else "")
	var frac := clampf(best.hp / maxf(best.max_hp, 1.0), 0.0, 1.0)
	var key := "%s|%d" % [bname, roundi(frac * 400.0)]
	if key != _boss_key:
		_boss_key = key
		Events.emit_event("boss_bar", {"visible": true, "name": bname, "frac": frac, "type": best.type})

func _burst(at: Vector3, c: Color, n: int, up := 1.5) -> void:
	if main.mobs == null:
		return
	var fx: MobFx = main.mobs.fx
	for i in n:
		fx.add(at + Vector3(randf() - 0.5, randf() * 2.0 - 0.5, randf() - 0.5) * 0.8,
			Vector3((randf() - 0.5) * 2.0, up * (0.5 + randf()), (randf() - 0.5) * 2.0),
			c.lerp(Color.WHITE, randf() * 0.3), 0.7 + randf() * 0.6, 0.08 + randf() * 0.08, -1.0)

# ── blocks ──
## a solid block next to a portal going away (the frame broken) collapses the portal
func _on_block_changed(d: Dictionary) -> void:
	if main == null or main.world == null or traveling or Game.visiting():
		return
	var old := int(d.get("old", 0))
	var id := int(d.get("id", 0))
	if old == id or Dims.is_portal(old) or Blocks.solid[old] == 0 or Blocks.solid[id] == 1:
		return
	Portals.collapse_near(main.world, d.pos)

# ── sky ──
## main._update_sky has set the Overworld's sky; in another dimension, its own replaces it
func apply_sky(env: WorldEnvironment, sun: DirectionalLight3D, world: VoxelWorld, player: Player) -> void:
	var e := env.environment
	var mat := e.sky.sky_material as VoxelSky
	if dim != _look_dim:
		_look_dim = dim
		var stars: bool = dim != Dims.OVER and bool(Dims.LOOK[dim].stars)
		mat.sky_cover = _star_texture() if stars else null
		mat.cover_alpha = 0.9
	if dim == Dims.OVER:
		sun.visible = true
		return
	# the other dimensions have no sun, moon or night stars (the Skyreach has its own starfield)
	mat.sun_alpha = 0.0
	mat.moon_alpha = 0.0
	mat.star_alpha = 0.0
	var L: Dictionary = Dims.LOOK[dim]
	Game.daylight = float(L.daylight)
	mat.sky_top_color = L.top
	mat.sky_horizon_color = L.horizon
	mat.ground_horizon_color = L.horizon
	mat.ground_bottom_color = L.horizon if dim == Dims.EMBER else L.top
	e.ambient_light_energy = 0.6
	world.set_ambient(Dims.NATURAL_EMBER_SHADE if dim == Dims.EMBER and NaturalLight.on() else L.ambient)
	var energy := float(L.light_energy)
	sun.visible = energy > 0.0
	if energy > 0.0:
		var dir: Vector3 = (L.light_dir as Vector3).normalized()
		sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.FORWARD if absf(dir.y) > 0.99 else Vector3.UP)
		sun.light_color = L.light
		sun.light_energy = energy
	if player != null and player.head_in_water:
		return
	e.fog_light_color = L.fog
	var far := float(world.render_distance * Blocks.CS)
	e.fog_depth_begin = far * float(L.fog_near)
	e.fog_depth_end = far * float(L.fog_far)

## a starfield for the Skyreach (equirectangular, made once)
func _star_texture() -> Texture2D:
	if _stars != null:
		return _stars
	var img := Image.create(2048, 1024, false, Image.FORMAT_RGB8)
	img.fill(Color(0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in 7000:
		var x := rng.randi_range(0, 2047)
		var y := rng.randi_range(0, 1023)
		var b := pow(rng.randf(), 4.0)
		var tint := Color(0.85 + rng.randf() * 0.15, 0.8 + rng.randf() * 0.15, 1.0)
		img.set_pixel(x, y, tint * (0.2 + b * 0.8))
		if b > 0.85 and x < 2047 and y < 1023:
			# a few bright ones get a little more body
			img.set_pixel(x + 1, y, tint * 0.4)
			img.set_pixel(x, y + 1, tint * 0.4)
	_stars = ImageTexture.create_from_image(img)
	return _stars
