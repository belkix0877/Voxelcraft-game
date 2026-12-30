class_name Angling
extends Node3D
## The hand line and the amber rod (docs/design/FISHING.md): hold to aim, let go to throw; the current carries the float; draw the line in
## slowly where there's none. When a fish has the bait, lift. Then pull, and let go when the line groans. No bar
## and no screen: the line itself sags, straightens and trembles. The fish are entities/fishes.gd's.

enum {IDLE, FLYING, OUT, FIGHT, LANDING}

## reach: how far it's thrown; line: all there is of it; draw: blocks a second, drawing it in; strain: how fast a pull tells
## on the line (a rod gives); haul: how fast a fish comes in on it
static var TOOLS := {
	"HAND_LINE": {"reach": 9.0, "line": 15.0, "draw": 0.95, "strain": 1.0, "haul": 1.0},
	"AMBER_ROD": {"reach": 16.0, "line": 27.0, "draw": 1.5, "strain": 0.62, "haul": 1.4},
}
const DROP := 12.0                 # as far down as it may fall to the water
const ASHORE := 5.5                # a fish at the bank is lifted out over this much land
const UNPULLED := 3.4              # seconds without a pull until it shakes the hook off
const HANG := 1.0                  # how deep the bait hangs at most
const HANG_ICE := 1.42             # through a hole, down to where they swim
const LIFT := 0.5                  # seconds you have to lift once it has the bait
const LIFT_SLOW := 1.2             # with more time for slower hands (a setting)
const SPLASH := 0.85               # a float landing nearer than this to a fish frightens it
const HOME := 1.9                  # as near as this it's in your hand
const BAITS := ["WORM", "BREAD"]
const WORM_LUCK := 0.2             # digging grass or earth with a line in your pack

var player: Player
var world: VoxelWorld
var sim: WorldSim
var inv: Inventory
var interaction: Interaction
var fishes: Fishes
var state := IDLE
var aiming := false
var spot = null                    # where the float would land, null if that's no water
var pos := Vector3.ZERO            # the float
var was := Vector3.ZERO
var vel := Vector3.ZERO
var baited := 0                    # the item on the hook, 0 for none
var on: Fish = null                # the fish that comes, bites or fights
var tension := 0.0                 # 1: it breaks
var tired := 0.0                   # seconds of strength it has left
var running := false
var _spell := 0.0                  # until it runs or rests
var _slack := 0.0
var _t := 0.0
var _out_for := 0.0
var _from := Vector3.ZERO
var _fly := 1.0
var _hang := 0.6
var _creak := 0.0
var _used := 0                     # what it was thrown with
var view: PlayerView = null
var _float := MeshInstance3D.new()
var _bait := MeshInstance3D.new()
var _line := MeshInstance3D.new()
var _strip := ImmediateMesh.new()
var _ring: MeshInstance3D          # where it would land
var _line_mat := StandardMaterial3D.new()

func setup(p: Player, w: VoxelWorld, s: WorldSim, i: Inventory, ix: Interaction, f: Fishes) -> void:
	player = p; world = w; sim = s; inv = i; interaction = ix; fishes = f
	name = "Angling"

func _ready() -> void:
	_float.mesh = FishModels.mesh("float", 0.3)
	_bait.mesh = FishModels.mesh("worm", 0.16)
	for m: MeshInstance3D in [_float, _bait]:
		m.material_override = fishes._mats[13] if fishes != null and not fishes._mats.is_empty() else null
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_line_mat.albedo_color = Color(0.86, 0.83, 0.72)
	_line.mesh = _strip
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	_ring = Fishes.new_ring()
	add_child(_ring)
	_show()

static func line_id() -> int:
	return int(Data.item_ids.get("HAND_LINE", -1))

static func rod_id() -> int:
	return int(Data.item_ids.get("AMBER_ROD", -1))

static func in_pack(i: Inventory) -> bool:
	return i.count(line_id()) > 0 or i.count(rod_id()) > 0

func holding() -> bool:
	return interaction != null and (interaction.held_id() == line_id() or interaction.held_id() == rod_id())

func with_rod() -> bool:
	return interaction != null and interaction.held_id() == rod_id()

func tool() -> Dictionary:
	return TOOLS["AMBER_ROD" if with_rod() else "HAND_LINE"]

## while it's in your hand the use button is its own; attack only once the line is out
func takes_use() -> bool:
	return holding()

func takes_attack() -> bool:
	return holding() and state != IDLE

func bait_held() -> int:
	for b in BAITS:
		var id := int(Data.item_ids.get(b, -1))
		if inv.count(id) > 0: return id
	return 0

# ── throwing ──
## where the float comes down if you throw it now: on the water you look at, or at the end of your reach; null for none
func where() -> Variant:
	var eye := player.eye_position()
	var d := player.look_dir()
	var reach: float = tool().reach
	var hit := world.raycast(eye, d, reach, true, true)
	var p := eye + d * reach if hit.is_empty() else eye + d * maxf(0.0, float(hit.dist) + 0.02)
	if not hit.is_empty() and int(hit.id) != Blocks.WATER: return null
	if hit.is_empty():             # from there it drops: not through a floor, a bridge or a hill
		var drop := world.raycast(p, Vector3.DOWN, DROP, true, true)
		if drop.is_empty() or int(drop.id) != Blocks.WATER: return null
	var top := Fishes.top_of(world, floori(p.x), floori(p.z))
	if top < 0 or top + 0.5 > eye.y: return null
	return Vector3(p.x, surface(top), p.z)

static func surface(top: int) -> float:
	return top + Blocks.fluid_height(Blocks.WATER, 0)

func cast(to: Vector3) -> void:
	state = FLYING
	aiming = false
	_used = interaction.held_id()
	_from = hand()
	_whip = 1.0
	spot = to
	pos = _from; was = pos
	_fly = 0.0
	on = null
	tension = 0.0
	baited = bait_held()
	if player.creative and baited == 0: baited = int(Data.item_ids.WORM)
	Events.emit_event("player_swing", {})
	Events.emit_event("sfx", {"name": "throw", "vol": 0.5, "pitch": 1.2})
	if baited == 0: Events.emit_event("toast", {"text": "Nothing on the hook: dig in grass for a worm, or bring bread", "kind": "warn"})

func _land() -> void:
	state = OUT
	pos = spot; was = pos
	vel = Vector3.ZERO
	_out_for = 0.0
	_hang = 0.3
	fishes.ripple(pos, 0.9)
	Events.emit_event("sfx", {"name": "splash", "vol": 0.22, "pitch": 1.8, "pos": pos})
	for f in fishes.fish:
		if Vector2(f.pos.x - pos.x, f.pos.z - pos.z).length() < SPLASH + f.size() * 0.4 and f.pos.y > pos.y - 2.6: fishes._off(f, pos)

var _hole = null                   # hooked through a hole in the ice: where that is
var _snag := {}                    # the hook is caught in this, and no fish
var _junk: MeshInstance3D = null   # and here it comes out
var _look_t := 0.0

func bait_at() -> Vector3:
	return pos - Vector3(0, _hang, 0)

# ── the lift ──
func lift() -> void:
	if state == FIGHT or state == LANDING or state == IDLE: return
	Events.emit_event("player_swing", {})
	_whip = -0.8
	if state == OUT and on != null and is_instance_valid(on) and on.state == Fish.BIT:
		_hook()
		return
	if state == OUT and not _snag.is_empty(): _drag_up(); return
	if state == OUT:
		fishes.ripple(pos, 0.7)
		for f in fishes.fish:      # the bait snatched away before its nose
			if f.pos.distance_to(bait_at()) < 1.1: fishes._off(f, pos)
	come_home()

## no fish: the boot, or the weed
func _drag_up() -> void:
	var id := int(Data.item_ids[_snag.what])
	_junk = MeshInstance3D.new()
	_junk.mesh = FishModels.mesh(FishModels.of(id), 0.55)
	_junk.material_override = _float.material_override
	add_child(_junk)
	state = LANDING
	_from = pos - Vector3(0, 0.3, 0)
	_fly = 0.0
	fishes.ripple(pos, 1.0)
	Events.emit_event("sfx", {"name": "splash", "vol": 0.4, "pitch": 1.0, "pos": pos})

func _got_junk() -> void:
	var id := int(Data.item_ids[_snag.what])
	fishes.caught[_snag.cell] = fishes.today
	_wait_up = true
	come_home()
	Events.emit_event("came_by", {"how": "fish", "id": id, "at": _from})
	interaction.give(id, 1)
	Events.emit_event("toast", {"text": Data.name_of(id), "kind": "info", "item": id})

func _hook() -> void:
	state = FIGHT
	var top := Fishes.top_of(world, floori(pos.x), floori(pos.z))
	_hole = Vector3(floorf(pos.x) + 0.5, surface(top), floorf(pos.z) + 0.5) if top >= 0 and Fishes.by_ice(world, floori(pos.x), top, floori(pos.z)) else null
	on.state = Fish.HOOKED
	baited = 0
	_use_bait()
	tired = (1.1 + 7.0 * on.size() * on.size() + on.size() * 1.5) * (1.5 if not on.old.is_empty() else 1.0)
	tension = 0.25
	running = true
	_spell = 0.5 + on.size()
	_slack = 0.0
	fishes.ripple(pos, 1.4)
	Events.emit_event("sfx", {"name": "splash", "vol": 0.5, "pitch": 1.3, "pos": pos})
	Pad.rumble(0.5, 0.2, 0.2)

func _use_bait() -> void:
	if player.creative: return
	for b in BAITS:
		var id := int(Data.item_ids.get(b, -1))
		if inv.count(id) > 0:
			inv.take(id, 1)
			inv.changed()
			return

## the line back in your hand, whatever was on it off again
func come_home() -> void:
	if is_instance_valid(on) and on.state != Fish.FLED:
		if on.state == Fish.HOOKED: on.state = Fish.LIE
		fishes._off(on, player.position)
	on = null
	_hole = null
	_snag = {}
	if _junk != null: _junk.queue_free(); _junk = null
	state = IDLE
	tension = 0.0
	player.drag = Vector3.ZERO

# ── a tick ──
func _physics_process(dt: float) -> void:
	if world == null or player == null or not Game.simulating(): return
	if not Game.is_playing():
		aiming = false
		if Game.state == Game.State.DEAD and state != IDLE: come_home()
	var mine := Game.is_playing() and holding()
	if state != IDLE and interaction.held_id() != _used: come_home()
	var pull := mine and Input.is_action_pressed("use")
	if mine and state == IDLE:
		if pull and not interaction._usable_target() and not _wait_up: aiming = true
		elif aiming and not pull:
			aiming = false
			spot = where()
			if spot != null: cast(spot)
	elif state == IDLE: aiming = false
	if not pull: _wait_up = false
	if aiming: spot = where()
	if mine and state != IDLE and Input.is_action_just_pressed("attack"): lift()
	step(dt, pull and state != IDLE)

var _wait_up := false              # the button that brought it home must come up before it aims anew

func step(dt: float, pull: bool) -> void:
	was = pos
	_t += dt
	match state:
		FLYING:
			_fly = minf(1.0, _fly + dt / (0.28 + _from.distance_to(spot) * 0.05))
			pos = _from.lerp(spot, _fly) + Vector3(0, sin(_fly * PI) * (0.5 + _from.distance_to(spot) * 0.1), 0)
			if _fly >= 1.0: _land()
		OUT: _drift(dt, pull)
		FIGHT: _fight(dt, pull)
		LANDING:
			if _junk != null:
				_fly = minf(1.0, _fly + dt / 0.55)
				pos = _from.lerp(hand(), _fly) + Vector3(0, sin(_fly * PI) * 0.7, 0)
				_junk.position = pos; _junk.rotation = Vector3(0.3, _fly * 4.0, 0.2)
				if _fly >= 1.0: _got_junk()
				return
			if not is_instance_valid(on): on = null; come_home(); return
			_fly = minf(1.0, _fly + dt / 0.55)
			on.pos = _from.lerp(hand(), _fly) + Vector3(0, sin(_fly * PI) * 0.7, 0)
			on.was = on.pos if _fly <= dt else on.was
			pos = on.pos
			if _fly >= 1.0: _got()

func flat_to_you() -> Vector3:
	return Vector3(player.position.x - pos.x, 0, player.position.z - pos.z)

func _drift(dt: float, pull: bool) -> void:
	_out_for += dt
	if not _snag.is_empty():       # fast on the bed: the float under, until you lift
		pos.y = surface(Fishes.top_of(world, floori(pos.x), floori(pos.z))) - 0.16 + sin(_t * 1.3) * 0.02 if Fishes.top_of(world, floori(pos.x), floori(pos.z)) >= 0 else pos.y
		if pull and _out_for > 0.6: _drag_up()
		return
	var home := flat_to_you()
	var push := sim.flow_at(Vector3(pos.x, pos.y - 0.3, pos.z)) * 2.0
	var want := Vector3(push.x, 0, push.z)
	if want.length() < 0.05 and not Fishes.by_ice(world, floori(pos.x), floori(pos.y), floori(pos.z)): want += Vector3(Breeze.way.x, 0, Breeze.way.y) * Breeze.wind * 0.35       # (still water: the wind has it)
	if pull: want = want * 0.4 + home.normalized() * float(tool().draw)
	vel = vel.lerp(want, 1.0 - exp(-3.0 * dt))
	_reel(dt, pull)
	var held := on != null and is_instance_valid(on) and on.state == Fish.BIT
	if held: vel = vel.lerp(Vector3(on.pos.x - pos.x, 0, on.pos.z - pos.z).limit_length(1.0) * 1.5, 0.2)
	var next := pos + vel * dt
	if Vector2(next.x - player.position.x, next.z - player.position.z).length() > float(tool().line):       # at the end of the line it swings round
		var out := -flat_to_you().normalized()
		vel -= out * maxf(0.0, vel.dot(out))
		next = pos + vel * dt
		if Vector2(next.x - player.position.x, next.z - player.position.z).length() > float(tool().line) + 3.0: come_home(); return
	var top := Fishes.top_of(world, floori(next.x), floori(next.z))
	if top < 0:                     # the bank: along it, or home if you draw it in
		if pull and home.length() < HOME + 1.6: _in(); return
		var a := Vector3(next.x, pos.y, pos.z); var b := Vector3(pos.x, pos.y, next.z)
		if Fishes.top_of(world, floori(a.x), floori(a.z)) >= 0: next = a
		elif Fishes.top_of(world, floori(b.x), floori(b.z)) >= 0: next = b
		else: next = pos
		if pull and next.is_equal_approx(pos) and _out_for > 1.0: _in(); return
		top = Fishes.top_of(world, floori(next.x), floori(next.z))
		if top < 0: come_home(); return
	if pull and home.length() < HOME: _in(); return
	next.y = surface(top) + sin(_t * 2.1) * 0.02 - (0.2 + 0.05 * sin(_t * 19.0) if held else 0.0)       # under it goes
	pos = next
	var d := Fishes.deep(world, floori(pos.x), top, floori(pos.z))
	_hang = move_toward(_hang, clampf(d - 0.75, 0.3, HANG_ICE if Fishes.by_ice(world, floori(pos.x), top, floori(pos.z)) else HANG), dt * 1.2)
	_fish_and_bait(dt)
	_look_t -= dt
	if on == null and d <= 2 and _out_for > 1.2 and _look_t <= 0.0:      # (as shallow as this it drags along the bed)
		_look_t = 0.1
		_snag = fishes.snag_by(pos)
		if not _snag.is_empty():
			_out_for = 0.0
			fishes.ripple(pos, 0.6)
			Events.emit_event("sfx", {"name": "drip", "vol": 0.5, "pitch": 0.7, "pos": pos})

func _fish_and_bait(dt: float) -> void:
	if baited != 0 and not player.creative and bait_held() == 0: baited = 0       # (put away once it was thrown)
	var at := bait_at()
	if on != null and (not is_instance_valid(on) or on.state == Fish.FLED or on.state == Fish.LIE): on = null
	if on == null:
		if _out_for < 0.5: return
		for f in fishes.fish:
			if f.notice(at, baited != 0): on = f; break
		return
	on.bait_is(at)
	if on.state != Fish.BIT: return
	if on.bit_for <= dt * 1.5:
		fishes.ripple(pos, 0.8)
		Events.emit_event("sfx", {"name": "drip", "vol": 0.8, "pos": pos})
		Pad.rumble(0.25, 0.0, 0.12)
	if on.bit_for > (LIFT_SLOW if Settings.get_value("slow_strike") else LIFT):      # it spits it out
		on.leave(18.0)
		on = null

func _in() -> void:
	_wait_up = true
	come_home()

func _fight(dt: float, pull: bool) -> void:
	if not is_instance_valid(on): on = null; come_home(); return
	var big := on.size()
	var home := flat_to_you()
	var far := home.length()
	if _hole != null:              # it's drawn to the hole, and out there
		home = Vector3(_hole.x - on.pos.x, 0, _hole.z - on.pos.z)
		far += home.length()
	_spell -= dt
	if _spell <= 0.0:
		running = not running and tired > 0.0
		_spell = (0.7 + big * 1.3) if running else 1.3
		if running:
			fishes.ripple(pos, 1.2)
			Events.emit_event("sfx", {"name": "splash", "vol": 0.35 + 0.3 * big, "pitch": 1.4 - 0.4 * big, "pos": pos})
	if pull or running: tired -= dt * (1.0 if pull else 0.5)      # (resting with no line on it, it stays fresh)
	var want := Vector3.ZERO
	var kit := tool()
	var taut := pull or far > float(kit.line)
	if running:
		var out := (-home.normalized() + on.flow(on.pos) * 0.35 + Vector3(sin(_t * 1.7), 0, cos(_t * 1.3)) * 0.5).normalized()
		want = out * (1.4 + 2.2 * big + (0.9 if not on.old.is_empty() else 0.0)) * (0.3 if taut else 1.0)
		if far > float(kit.line): want -= out * maxf(0.0, want.dot(-home.normalized()))
		tension += dt * ((0.45 + 0.75 * big) * float(kit.strain) * (1.35 if not on.old.is_empty() else 1.0) if taut else -0.9)
	else:
		if pull: want = home.normalized() * (1.6 - 0.5 * big) * float(kit.haul)
		else: want = on.flow(on.pos)
		tension = move_toward(tension, 0.3 + 0.15 * big if pull else 0.0, dt * 0.9)
	tension = maxf(0.0, tension)
	_slack = 0.0 if pull else _slack + dt
	on.vel = on.vel.lerp(want, 1.0 - exp(-6.0 * dt))
	on.was = on.pos
	on._yaw_was = on.yaw
	on._go(dt)
	on._turn(on.vel if running else home, 7.0, dt)
	var top := Fishes.top_of(world, floori(on.pos.x), floori(on.pos.z))
	if _hole != null:
		top = Fishes.top_of(world, floori(_hole.x), floori(_hole.z))
		if top < 0: _lost("The ice cut the line", 6); return
		var y := top - 0.5 - 0.3 * big
		if on.wet(Vector3(on.pos.x, y, on.pos.z)): on.pos.y = lerpf(on.pos.y, y, 1.0 - exp(-2.0 * dt))
		pos = _hole - Vector3(0, 0.15 * tension, 0) + (on.pos - _hole).limit_length(0.3) * Vector3(1, 0, 1)
	else:
		if top < 0 and Fishes.top_of(world, floori(on.was.x), floori(on.was.z)) >= 0:       # along the edge of the ice, not beneath it
			on.pos.x = on.was.x; on.pos.z = on.was.z; on.vel *= 0.5
			top = Fishes.top_of(world, floori(on.pos.x), floori(on.pos.z))
		if top < 0: _lost("The ice cut the line", 6); return
		on.pos.y = lerpf(on.pos.y, surface(top) - 0.45 - 0.5 * big, 1.0 - exp(-2.0 * dt))
		pos = Vector3(on.mouth().x, surface(top) - 0.15 * tension, on.mouth().z)
	player.drag = -home.normalized() * (2.4 * big) if running and pull and big > 0.45 else Vector3.ZERO      # a big one pulls you along the bank
	_creak -= dt
	_reel(dt, pull and not running)
	if taut and tension > 0.45 and _creak <= 0.0:                # (at the end of the line it groans without a pull)
		_creak = 0.34 - 0.2 * tension
		Events.emit_event("sfx", {"name": "bow_draw", "vol": 0.25 + 0.4 * tension, "pitch": 1.1 + 0.8 * tension})
		Pad.rumble(0.2 + 0.4 * tension, 0.4 * tension, 0.12)
	if tension >= 1.0: _lost("The line broke", 6)
	elif _slack > UNPULLED: _lost("It shook the hook off", 0)
	elif (home.length() < 0.45 and far < ASHORE if _hole != null else far < HOME + 0.5 * big or (pull and far < ASHORE and _at_the_bank(home))) and (tired <= 0.0 or (big < 0.25 and not running)): _pull_out()
	elif far > float(kit.line) + 6.0: _lost("The line broke", 6)

## it can come no nearer to you by water
func _at_the_bank(home: Vector3) -> bool:
	var p := on.pos + home.normalized() * 0.6
	return not on.wet(p) and world.is_solid(floori(p.x), floori(p.y), floori(p.z))

func _lost(what: String, wear: int) -> void:
	Events.emit_event("toast", {"text": what, "kind": "info"})
	Events.emit_event("sfx", {"name": "bow" if wear > 0 else "drip", "vol": 0.7, "pitch": 1.5})
	_wait_up = true
	come_home()
	if wear > 0 and not player.creative: interaction.wear_tool(wear)

func _pull_out() -> void:
	state = LANDING
	_from = on.pos if _hole == null else _hole
	_fly = 0.0
	player.drag = Vector3.ZERO
	fishes.ripple(pos, 1.5)
	Events.emit_event("sfx", {"name": "splash", "vol": 0.6, "pitch": 1.2, "pos": pos})

func _got() -> void:
	var f := on
	on = null
	state = IDLE
	_wait_up = true
	var id := int(Data.item_ids[Fish.KINDS[f.kind].item])
	var cm := f.cm
	fishes.took(f)
	Events.emit_event("came_by", {"how": "fish", "id": id if f.old.is_empty() else Blocks.MOUNTED, "at": _from})
	if not f.old.is_empty():
		interaction.give(Blocks.MOUNTED, 1)
		FishLog.add(f.kind, cm, f.pos, fishes.today)
		Events.emit_event("toast", {"text": "You landed %s, %d cm" % [f.old.name, cm], "item": Blocks.MOUNTED})
		Events.emit_event("fish_caught", {"kind": f.kind, "id": Blocks.MOUNTED, "cm": cm, "old": f.old.id})
		Events.emit_event("journal_changed", {})
		if not player.creative: interaction.wear_tool(2)
		return
	var stowed := interaction.give_catch(id)
	var new := FishLog.of(f.kind).is_empty()
	var best := FishLog.add(f.kind, cm, f.pos, fishes.today)
	Events.emit_event("toast", {"text": "%s, %d cm%s" % [Data.name_of(id), cm, " · noted in your Journal" if new else " · your biggest yet" if best else " · in your creel" if stowed else ""], "kind": "info", "item": id})
	if new: Events.emit_event("journal_changed", {})
	Events.emit_event("fish_caught", {"kind": f.kind, "id": id, "cm": cm})
	if not player.creative: interaction.wear_tool(1)

# ── what you see ──
## the ratchet of the reel, while line comes in
var _tick := 0.0
func _reel(dt: float, turning: bool) -> void:
	if not turning or not with_rod(): return
	_tick -= dt
	if _tick > 0.0: return
	_tick = 0.11
	Events.emit_event("sfx", {"name": "click", "vol": 0.12, "pitch": 1.7})

## the rod in your own hand: five lengths, each bent a little on from the one before, towards what pulls at it
var _rod: Node3D
var _joints: Array[Node3D] = []
var _whip := 0.0                   # 1: just thrown, -1: jerked up
var _lean := 0.0                   # how far it's held back, aiming
var _bend := 0.0
var _strain := 0.0
const ROD := 0.86                  # its length, where the hand is
const SLIM := 0.42                 # and how much slimmer than its model: this near the eye it would be a club
const AIR := 0.05                  # it hangs by so much of its own weight

func _build_rod() -> void:
	var m: Dictionary = FishModels.data().models.rod
	var cuts: Array = [0] + m.cuts + [int(m.size[2])]
	var s := ROD / int(m.size[2])
	_rod = Node3D.new()
	_rod.name = "Rod"
	var on_ := _rod
	for i in range(cuts.size() - 2, -1, -1):
		var j := Node3D.new()
		if i < cuts.size() - 2: j.position.z = -(int(cuts[i + 2]) - int(cuts[i + 1])) * s
		on_.add_child(j)
		var mi := MeshInstance3D.new()
		mi.mesh = FishModels.mesh("rod", ROD, cuts[i], cuts[i + 1])
		mi.scale = Vector3(SLIM, SLIM, 1.0)
		mi.position = Vector3(0, -1.5 * s * SLIM, -(int(cuts[i + 1]) - int(cuts[i])) * s)
		mi.material_override = view._item_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		j.add_child(mi)
		_joints.append(j)
		on_ = j
	view._fp_rig.add_child(_rod)

func _pose_rod(dt: float) -> void:
	if view == null: return
	var mine := with_rod() and player.view_mode == 0
	if _rod == null:
		if not mine: return
		_build_rod()
	_rod.visible = mine
	if not mine: return
	_whip = move_toward(_whip, 0.0, dt * 3.2)
	_lean = lerpf(_lean, 1.0 if aiming else 0.0, 1.0 - exp(-9.0 * dt))
	var up := 0.5 + 0.55 * _lean - 0.75 * _whip + _strain * 0.62
	var aim := Basis(Vector3.UP, 0.34) * Basis(Vector3.RIGHT, up)
	_rod.transform = Transform3D(aim, PlayerView.HAND + Vector3(-0.004, -0.02, 0.004))
	_strain = lerpf(_strain, clampf(0.25 + tension, 0.0, 1.0) if state == FIGHT else 0.0, 1.0 - exp(-6.0 * dt))      # (you lift it against the fish)
	var load := 0.3 + tension * 1.25 if state == FIGHT else (0.16 if state == OUT and Input.is_action_pressed("use") else 0.0)
	_bend = lerpf(_bend, load + AIR + absf(_whip) * 0.35, 1.0 - exp(-14.0 * dt))
	var pulls := Vector3.DOWN
	if state != IDLE and _rod.is_inside_tree():
		pulls = (_rod.global_transform.basis.inverse() * (pos - _rod.global_position)).normalized()
	var axis := Vector3.FORWARD.cross(pulls)
	axis = axis.normalized() if axis.length() > 0.05 else Vector3.LEFT
	var shake := sin(_t * 70.0) * 0.012 * tension if state == FIGHT else 0.0
	for i in _joints.size():       # (the thin end gives most)
		_joints[i].basis = Basis(axis, (_bend + shake) * (0.0 if i == 0 else 0.12 + 0.05 * i))

func hand() -> Vector3:
	if with_rod() and view != null:
		if player.view_mode == 0 and not _joints.is_empty() and _joints[-1].is_inside_tree():
			return _joints[-1].global_transform * Vector3(0, 0, -12.0 / 60.0 * ROD)
		if player.view_mode != 0 and view._tp_item.is_inside_tree(): return view._tp_item.global_transform * FishModels.rod_tip()
	var b := Basis(Vector3.UP, player.yaw)
	if player.view_mode != 0: return player.position + b * Vector3(0.36, 1.05, -0.5)
	return player.eye_position() + b * Basis(Vector3.RIGHT, player.pitch) * Vector3(0.3, -0.24, -0.62)

func _process(dt: float) -> void:
	if player == null: return
	_pose_rod(dt)
	_show()

func _show() -> void:
	_ring.visible = aiming and spot != null
	if _ring.visible:
		_ring.position = (spot as Vector3) + Vector3(0, 0.03, 0)
		_ring.scale = Vector3(0.16, 0.02, 0.16) * (1.0 + 0.08 * sin(_t * 5.0))
	_float.visible = state == FLYING or state == OUT or state == FIGHT
	_bait.visible = state == OUT and baited != 0 and (on == null or not is_instance_valid(on) or on.state != Fish.BIT)
	_line.visible = state != IDLE
	if state == IDLE: return
	var p := was.lerp(pos, Engine.get_physics_interpolation_fraction())
	_float.position = p
	_float.rotation = Vector3(0.12 * sin(_t * 2.3) - vel.z * 0.15, 0, 0.12 * cos(_t * 1.9) + vel.x * 0.15) if state != FIGHT else Vector3(tension * 0.9, 0, 0)
	_bait.position = p - Vector3(0, _hang, 0)
	_draw_line(hand(), p + Vector3(0, 0.12, 0))

## a thread as wide on the screen near and far, hanging as slack as it is
func _draw_line(a: Vector3, b: Vector3) -> void:
	_strip.clear_surfaces()
	var eye := player.camera.global_position if player.camera != null and player.camera.is_inside_tree() else player.eye_position()
	var long := a.distance_to(b)
	if long < 0.05: return
	var sag := (0.09 * long if state != FIGHT else 0.09 * long * maxf(0.0, 1.0 - tension * 2.5))
	var shake := 0.012 * tension if state == FIGHT else 0.0
	_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _line_mat)
	for i in 17:
		var t := i / 16.0
		var q := a.lerp(b, t) - Vector3(0, sin(t * PI) * sag, 0) + Vector3(0, sin(t * PI) * sin(_t * 90.0 + t * 20.0) * shake, 0)
		var side := (b - a).cross(q - eye).normalized() * clampf(q.distance_to(eye) * 0.0011, 0.0009, 0.02)
		_strip.surface_add_vertex(q - side)
		_strip.surface_add_vertex(q + side)
	_strip.surface_end()

## what stands at the bottom right while the line is in your hand
func hud() -> Dictionary:
	var b := bait_held()
	return {"visible": true, "text": "Worms  ∞" if player.creative else ("No bait" if b == 0 else "%s  %d" % ["Worms" if b == int(Data.item_ids.WORM) else Data.name_of(b), inv.count(b)]),
		"say": "{use} Hold to aim, let go to throw" if state == IDLE else (_fight_says() if state == FIGHT else "{attack} Lift    {use} Draw it in")}

## what wins is listening to the line: with nothing left of it, only going after the fish helps
func _fight_says() -> String:
	if is_instance_valid(on) and flat_to_you().length() > float(tool().line) - 1.5: return "The line's all out: walk after it"
	return "{use} Pull, let go when the line groans"
