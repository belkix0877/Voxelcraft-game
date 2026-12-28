class_name Navigation
extends Node
## Finding your way (stage 4b), the gameplay side: the world's waypoints (Waypoints), the explored map
## (WorldMap), the death point and the spawn marker. main.gd owns one while a world is open.
##   - "waypoint" (B / R3) drops a waypoint at your feet ("Waypoint 3"), with a toast
##   - "player_died" sets the death point where you fell (in that dimension); it clears when you get back
##     within Waypoints.CLEAR_RADIUS blocks, or by hand from the map screen
##   - the spawn marker (Overworld only) is the survival spawn point: "Bed" when a bed is under it
##   - "teleport_requested" {pos: Vector3} (map screen, creative only) moves you there, flying
##   - "map" (M / View) asks UIRoot for the map screen ("open_map" {nav})
## The HUD (compass, minimap) and the map screen get this object through "nav_ready" {nav} (and {nav: null}
## when the world closes) and read markers(), player_pos(), heading() and the map from it each frame.
## main.save_game() calls save(): waypoints.json and the changed map regions.

const CHECK_SECONDS := 0.25
const ARRIVE := 12.0               # blocks over the ground you come in at when the map takes you somewhere far
const AT_ECHO := 8.0               # blocks: a mark this near your echo is the echo's

var main: Node
const NOT_ROOF := [Blocks.LOG, Blocks.LEAVES, Blocks.BIRCH_LOG, Blocks.BIRCH_LEAVES, Blocks.PINE_LOG, Blocks.PINE_LEAVES,
	Blocks.BLOOM_LEAVES, Blocks.ICE, Blocks.BURNT_LOG]
const NEAR := 4                    # blocks around you that decide a new pin's shape

var waypoints: Waypoints
var map: WorldMap
var _check_t := 0.0
var _toast_death := false
var _toast_echo := false

func _init() -> void:
	name = "Navigation"

var towns: Towns = null        # the villages you know, for the map
var burrows: Burrows = null      # the rings off a Mossling's scrap of map (world/burrows.gd)
var care: Care = null           # how the land is, for the map (world/care.gd)

func setup(m: Node) -> void:
	main = m
	waypoints = Waypoints.load_from(Game.world_dir())
	map = WorldMap.new()
	add_child(map)
	map.setup(main.world, Game.world_dir(), dim())
	Events.on("player_died", _on_died)
	Events.on("respawn_requested", _on_respawn)
	Events.on("teleport_requested", _on_teleport)
	Events.emit_event("nav_ready", {"nav": self})

func _exit_tree() -> void:
	Events.off("player_died", _on_died)
	Events.off("respawn_requested", _on_respawn)
	Events.off("teleport_requested", _on_teleport)
	Events.emit_event("nav_ready", {"nav": null})

func shutdown() -> void:
	if map != null:
		map.shutdown()

# ── what the HUD reads ──
func dim() -> String:
	return main.dims.dim if main != null and main.dims != null else Dims.OVER

func player_pos() -> Vector3:
	return main.player.position if main != null and main.player != null else Vector3.ZERO

## the way you face as a compass heading in degrees: 0 north (-z), 90 east (+x), 180 south, 270 west
func heading() -> float:
	return heading_of(main.player.yaw) if main != null and main.player != null else 0.0

static func heading_of(yaw: float) -> float:
	return fposmod(-rad_to_deg(yaw), 360.0)

## the compass bearing from one point to another (degrees, 0 = north, clockwise)
static func bearing(from: Vector3, to: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(to.x - from.x, -(to.z - from.z))), 360.0)

## a bearing relative to a heading, in -180..180 (positive: to the right)
static func relative(bearing_deg: float, heading_deg: float) -> float:
	return wrapf(bearing_deg - heading_deg, -180.0, 180.0)

func creative() -> bool:
	return main != null and main.player != null and main.player.creative

## the spawn point (Overworld only): {pos: Vector3, bed: bool} or {}
func spawn_marker() -> Dictionary:
	if dim() != Dims.OVER or main == null or main.survival == null:
		return {}
	var sp: Vector3 = main.survival.spawn_point
	var bed: bool = main.world != null and main.world.get_block(floori(sp.x), floori(sp.y) - 1, floori(sp.z)) == Blocks.BED
	return {"pos": sp, "bed": bed}

## the Barrow rumours villagers told you, as search circles on the map (Overworld only):
## [{centre: Vector2 (x, z), r: float (blocks), text}]. The Barrow is somewhere inside, not at the middle.
func rumour_rings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if dim() != Dims.OVER or main == null or main.journal == null:
		return out
	for k in main.journal.rumours:
		var r: Dictionary = main.journal.rumours[k]
		if int(r.get("hr", 50)) <= 0: continue          # (nobody has said where)
		out.append({"centre": Vector2(int(r.get("hx", 0)), int(r.get("hz", 0))), "r": float(r.get("hr", 50)),
			"text": String(r.get("text", ""))})
	if burrows != null: out.append_array(burrows.rings())      # and the ones off a Mossling's scrap of map
	var beasts = main.get("beasts")
	if beasts != null: out.append_array(beasts.rings())      # and round the named beasts
	var fishes = main.get("fishes")
	if fishes != null: out.append_array(fishes.old_rings())      # and the water of the old fish
	return out

## everything to draw in this dimension: [{kind: "waypoint"/"death"/"spawn", name, color, pos: Vector3, id}]
## (pos is the middle of the block, at its feet). Hidden waypoints are left out unless `all`.
func markers(all := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := dim()
	var sp := spawn_marker()
	if not sp.is_empty():
		var p: Vector3 = sp.pos
		out.append({"kind": "spawn", "name": "Bed" if sp.bed else "Spawn", "color": Waypoints.SPAWN_COLOR,
			"pos": Vector3(floorf(p.x) + 0.5, p.y, floorf(p.z) + 0.5), "id": -2})
	if waypoints.death_in(d):
		var dp: Vector3i = waypoints.death.pos
		out.append({"kind": "death", "name": "Death point", "color": Waypoints.DEATH_COLOR, "pos": Vector3(dp.x + 0.5, dp.y, dp.z + 0.5), "id": -1})
	for w in (waypoints.in_dim(d) if all else waypoints.shown_in(d)):
		var wp: Vector3i = w.pos
		out.append({"kind": "waypoint", "name": String(w.name), "color": w.color, "shape": String(w.shape), "pos": Vector3(wp.x + 0.5, wp.y, wp.z + 0.5),
			"id": int(w.id), "shown": bool(w.shown)})
	return out

# ── adding ──
## a waypoint at your feet (the "waypoint" key, or "Add here" on the map screen)
func add_here(wp_name := "") -> Dictionary:
	var p := player_pos()
	var at := Vector3i(floori(p.x), floori(p.y), floori(p.z))
	var w := waypoints.add(at, dim(), wp_name, null, guess_shape(main.world if main != null else null, at, dim()))
	Events.emit_event("sfx", {"name": "pop", "pitch": 1.2})
	return w

## the shape a pin dropped here starts with: a portal, bed or chest close by, or a pickaxe when you're underground
static func guess_shape(world: VoxelWorld, at: Vector3i, d: String) -> String:
	if world == null or not world.is_ready_at(at.x, at.z):
		return "gem"
	var near := {}
	for dy in range(-1, 4):
		for dz in range(-NEAR, NEAR + 1):
			for dx in range(-NEAR, NEAR + 1):
				var id := world.get_block(at.x + dx, at.y + dy, at.z + dz)
				if id != Blocks.AIR:
					near[id] = true
	if near.has(Dims.EMBER_PORTAL) or near.has(Dims.SKY_PORTAL):
		return "portal"
	if near.has(Blocks.BED):
		return "house"
	if near.has(Blocks.CHEST):
		return "chest"
	if d == Dims.OVER:
		# rock or earth overhead, not just a tree, the sea or its ice
		var c := world.get_chunk(at.x >> 4, at.z >> 4)
		for y in range(at.y + 6, c.surface_y(at.x & 15, at.z & 15) + 1):
			var id := c.get_block(at.x & 15, y, at.z & 15)
			if Blocks.solid[id] == 1 and not NOT_ROOF.has(id):
				return "pick"
	return "gem"

func add_at(x: int, z: int, wp_name := "") -> Dictionary:
	var y := floori(player_pos().y)
	if main != null and main.world != null and main.world.is_ready_at(x, z):
		var c: Chunk = main.world.get_chunk(x >> 4, z >> 4)
		var s := c.surface_y(x & 15, z & 15)
		if s >= 0:
			y = s + 1
	Events.emit_event("sfx", {"name": "pop", "pitch": 1.2})
	return waypoints.add(Vector3i(x, y, z), dim(), wp_name)

func _unhandled_input(event: InputEvent) -> void:
	if main == null or main.player == null or not Game.is_playing():
		return
	if event.is_action_pressed("map") and not event.is_echo():
		Events.emit_event("open_map", {"nav": self})
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("waypoint") and not event.is_echo():
		if event is InputEventJoypadButton and main.weapons != null and main.weapons.holding_gun():
			main.weapons.strike()      # a controller has no button to spare: with a gun in hand this one shoves
			get_viewport().set_input_as_handled()
			return
		var w := add_here()
		Events.emit_event("toast", {"text": "%s added · {map} Map" % String(w.name)})
		get_viewport().set_input_as_handled()

# ── the death point ──
func _on_died(d: Dictionary) -> void:
	if bool(d.get("lost", false)): return      # nothing is left to go back for
	# with empty pockets there's nothing to go back for here either: the mark stays with what you left the time before
	if bool(d.get("empty", false)) and (waypoints.death_in(dim()) or not _echo_at().is_empty()):
		_to_echo()
		return
	var at: Vector3i = d.get("at", Vector3i.ZERO)
	at.y = clampi(at.y, 0, Blocks.CH - 1)
	waypoints.set_death(at, dim())
	_toast_death = true

## where your death echo stands with everything you had, in this dimension: {pos: Vector3i} or {}
func _echo_at() -> Dictionary:
	var e := EchoManager.record()
	if e.is_empty() or String(e.get("dim", Dims.OVER)) != dim(): return {}
	return {"pos": Vector3i(floori(float(e.x)), clampi(floori(float(e.y)), 0, Blocks.CH - 1), floori(float(e.z)))}

## a death that left nothing: the mark stays, or leads to your echo again if you had been there and it was gone
func _to_echo() -> void:
	var e := _echo_at()
	if e.is_empty(): return
	if not waypoints.death_in(dim()): waypoints.set_death(e.pos, dim())
	_toast_echo = Vector3(waypoints.death.pos).distance_to(Vector3(e.pos)) <= AT_ECHO

func _on_respawn(_d: Dictionary) -> void:
	if _toast_echo:
		_toast_echo = false
		Events.emit_event("toast", {"text": "The mark on your map still leads to your echo."})
	if _toast_death:
		_toast_death = false
		Events.emit_event("toast", {"text": "Your death point is on the compass and the map"})

func _process(dt: float) -> void:
	if main == null or main.world == null or main.player == null:
		return
	var t := Perf.start()
	if map.world != main.world:
		map.world = main.world
	map.focus = main.player.position
	map.set_dim(dim())
	Perf.add("map", t)
	map.update(dt)
	_check_t -= dt
	if _check_t <= 0.0 and Game.is_playing() and not main.survival.dead:
		_check_t = CHECK_SECONDS
		if waypoints.check_death_reached(main.player.position, dim()):
			Events.emit_event("toast", {"text": "You made it back. Death point cleared"})
			Events.emit_event("sfx", {"name": "chime", "pitch": 1.1, "vol": 0.7})
			# you died again since your echo rose, and have been back there: now the mark leads to the echo
			var e := _echo_at()
			if not e.is_empty() and main.player.position.distance_to(Vector3(e.pos)) > AT_ECHO:
				waypoints.set_death(e.pos, dim())
				Events.emit_event("toast", {"text": "The mark leads to your echo now: it still has your things."})

# ── creative: teleport ──
## how high to come in over a place nobody has seen: above the ground or the sea, and clear of a tree or a ring's stone, which
## the ground's height knows nothing of
static func arrive(gen: WorldGen, x: int, z: int) -> float:
	return float(maxi(gen.surface_height(x, z), WorldGen.SEA)) + ARRIVE

func _on_teleport(d: Dictionary) -> void:
	if not creative() or not d.has("pos"):
		return
	var p: Vector3 = d.pos
	# a spot whose chunk isn't loaded yet: go by the generated ground there, or you could land inside it
	var x := floori(p.x)
	var z := floori(p.z)
	if main.world != null and not main.world.is_ready_at(x, z) and main.world.gen != null and main.world.gen.has_method("surface_height"):
		p.y = maxf(p.y, arrive(main.world.gen, x, z))
	main.player.flying = true
	main.player.spawn_at(Vector3(p.x, maxf(p.y, 1.0) + 0.5, p.z))

# ── saving ──
func save() -> void:
	waypoints.save(Game.world_dir())
	map.save()
