class_name Beast
extends Mob
## A named beast in the flesh (docs/design/NAMED-BEASTS.md; its record and its home: world/beasts.gd). A zombie, skeleton,
## spider or big slime, a good deal bigger and harder to put down than its kind, with a scar across its face, a name over
## its head while you can see it, and a trait or more. All of that is in its record, which nothing in the game changes.
##
##   at home    it wanders within a few blocks of its home, and fights you when you come near it there
##   leash      it won't be led off: once you're too far from its home it turns back and heals
##              and from out there your blows hardly mark it (SHRUG): it can't be shot down by somebody it won't come after
##   by day     a zombie or a skeleton without a helmet isn't out at all: at first light it digs itself in
##   its move   from strength 2 on it has one thing its kind hasn't, and always shows it first (a light grows in it, for TELL
##              seconds, and it stands still): then you have time to get out of the way
##                skeleton  plants its feet, then a volley, one arrow after another: keep running or get behind something
##                zombie    roars, then charges straight on: step aside, and it's winded a while
##                spider    rears up, then spits a web: it holds you by the feet for a moment
##                slime     flattens itself, then leaps and lands hard: be somewhere else
##   for good   it never despawns and is never saved with the others (save() is empty): BeastManager makes it from its record
##
## A splitter's little ones are Beasts too, with no record (beast_id ""), born that way: they only hit harder.

const BIGGER := 1.15
const LEASH := 24.0              # you this far from its home: it gives you up (a keen one: further)
const KEEN_LEASH := 34.0
const SHRUG := 0.25              # what's left of a blow from beyond that
const WANDER := 8.0              # as far as it strolls from its home
const HEAL := 0.1                # of its health a second, once it's home and you've let it be
const LET_BE := 5.0
const TAG_FAR := 32.0
const KB_KEEP: Array[float] = [4.0, 3.2, 2.4]      # how hard a blow can shove it, by strength (7 for anything else)
const VENOM_BITES := 4
const TWICE := 0.35              # how often a sharpshooter looses a second arrow
const SCAR_ON := {"zombie": "head", "skeleton": "head", "spider": "head", "slime": "crown"}
const TELL := {"skeleton": 1.1, "zombie": 0.9, "spider": 0.9, "slime": 0.8}
const TELL_LIGHT := {"skeleton": Color(0.25, 0.62, 1.0), "zombie": Color(1.0, 0.42, 0.08), "spider": Color(1.0, 0.9, 0.7), "slime": Color(0.42, 1.0, 0.25)}
const VOLLEY_GAP := 0.22
const VOLLEY_EACH := 0.7         # of an arrow of its own
const CHARGE_TIME := 1.1
const CHARGE_SPEED := 3.4        # times its own
const CHARGE_HARD := 1.6         # and it hits this much harder
const WINDED := 1.4
const LEAP_TIME := 2.5           # a leap that has found no ground by then is over
const SLAM_REACH := 2.6
const SLAM_HARD := 1.5
const TAG_COLORS := [Color(0.96, 0.92, 0.84), Color(1.0, 0.78, 0.42), Color(1.0, 0.48, 0.36)]

var beast_id := ""
var rec := {}
var traits: Array = []
var strength := 1
var home := Vector3.ZERO
var going_home := false
var leaving := false             # digging itself in: the manager takes it away when it's done
var gone := false
var seen_now := false            # you can see it (within TAG_FAR)

var move := ""                   # "" | "tell" | "volley" | "charge" | "winded" | "leap"
var _move_t := 0.0
const SPRING := 15.0             # a spider's jump backwards (about four blocks)
var _spring := 0.0
var _move_cd := 4.0              # until it may try its move again
var _shots := 0
var _way := 0.0                  # which way it charges
var _pace := 0.0                 # and how fast it goes just now, if not at its own speed
var _hard := 1.0
var _light: OmniLight3D
var _since_hit := 99.0
var _shrug_t := 0.0              # until it says so again
var _leave_t := 0.0
var _again := -1.0
var _tag: Label3D
var _tag_t := 0.0
var _helmet: MeshInstance3D

func configure(r: Dictionary) -> void:
	rec = r
	beast_id = String(r.get("id", ""))
	traits = r.get("traits", [])
	strength = int(r.get("strength", 1))
	_move_cd = 1.0 if strength >= 3 else 2.0
	if type == "slime": set_size(2)
	small = BIGGER
	_fit()
	model.half_w = body.half_w
	max_hp = roundf(base_hp() * hp_times(strength, has("tough")))
	hp = max_hp
	speed = float(def.get("speed", 2.0)) * (1.3 if has("quick") else 1.0)
	if has("keen"): sight = SENSE_RANGE * 2.0
	home = Vector3(float(r.get("x", 0)) + 0.5, body.pos.y, float(r.get("z", 0)) + 0.5)
	_scar()
	if has("sunproof"): _wear_helmet()
	_tag = Label3D.new()
	_tag.text = title(r)
	_tag.modulate = TAG_COLORS[clampi(strength, 1, 3) - 1]
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 40
	_tag.outline_size = 10
	_tag.position = Vector3(0, float(_tall()) + (1.0 if type == "spider" else 0.75 if type == "slime" else 0.35), 0)      # (over its knees, over its hat)
	_tag.visible = false
	add_child(_tag)

## one of a splitter's: small, and it means it
func configure_minion() -> void:
	set_size(1)
	hp = 5.0
	max_hp = 5.0
	angry = 30.0

## up a wall or a cliff, but not up a tree, nor from branch to branch: you'd come all that way and it would sit in the top, out of
## reach. If you're up there yourself, it comes after you
func climbs(hop := false) -> bool:
	if chasing and manager.player != null and manager.player.position.y > body.pos.y + 1.0: return true
	var to := Vector3(sin(yaw + move_off), 0, cos(yaw + move_off)) * (body.half_w + 0.4)
	var side := Vector3(to.z, 0, -to.x) * 0.9
	for s in [Vector3.ZERO, side, -side]:
		for up in ([0.1] if hop else [0.1, body.height]):
			var id := _block(body.pos + to + s + Vector3(0, up, 0))
			if Items.is_leaves(id) or (not hop and Care._is_log(id)): return false
	return true

## leaves under any part of it: wide as they are, they stop with their middle over the edge of a branch and only a rim on it
func _on_leaves() -> bool:
	var w := body.half_w      # (exactly: the rim it stands on can be a hundredth of a block)
	for d in [Vector3.ZERO, Vector3(w, 0, w), Vector3(-w, 0, w), Vector3(w, 0, -w), Vector3(-w, 0, -w)]:
		if Items.is_leaves(_block(body.pos + d - Vector3(0, 0.1, 0))): return true
	return false

## which way it can walk from here (its whole body, not climbing) to where the ground gives way under it, the nearest, `from` before the
## others; INF: none
var _down := INF
var _down_t := 0.0
func _way_down(from: float) -> float:
	var best := INF
	var near := 6.0
	for k in 16:
		var a := from + TAU * k / 16.0
		var d := 0.0
		while d + 0.4 < near:
			d += 0.4
			var p := body.pos + Vector3(sin(a) * d, 0.05, cos(a) * d)
			if body.blocked_at(p): break
			if body.blocked_at(p - Vector3(0, 0.6, 0)): continue
			best = a
			near = d
			break
	return best

## held up on its way to you, or home, it looks for a way round and takes it
const HELD_UP := 0.9             # seconds without getting anywhere (a slime sits between its hops: twice that)
var _way_there := PackedVector3Array()
var _search: WayRound
var _way_t := 0.0
var _was_at := Vector3.ZERO
func _round_things(dt: float, goal: Vector3, dist: float) -> void:
	if not (chasing or going_home) or not walking or move_off != 0.0 or move != "" or dist < body.half_w + 1.4 and absf(goal.y - body.pos.y) < 1.7:
		_way_there.clear()
		_search = null
		_way_t = 0.0
		_was_at = body.pos
		return
	if _search != null:
		if _search.go_on(12):
			_way_there = _search.way
			_search = null
			_way_t = 0.0 if not _way_there.is_empty() else -3.0      # (none: it asks again after a while)
		return
	_way_t += dt
	if not _way_there.is_empty():
		var next := _way_there[0]
		var off := Vector2(next.x - body.pos.x, next.z - body.pos.z)
		if off.length() < 0.35 or (type == "slime" and off.length() < 0.8 and on_ground):
			_way_there.remove_at(0)
			_way_t = 0.0
		elif _way_t > 3.0: _way_there.clear()          # (somebody built in its way, or pushed it off)
		else: target_yaw = atan2(off.x, off.y)
		if _way_there.is_empty(): _was_at = body.pos
		return
	if _way_t < HELD_UP * (2.0 if type == "slime" else 1.0) or not body.on_ground: return
	_way_t = 0.0
	var nearer := Vector2(goal.x - _was_at.x, goal.z - _was_at.z).length() - Vector2(goal.x - body.pos.x, goal.z - body.pos.z).length()
	_was_at = body.pos
	if nearer < 0.5: _search = WayRound.new(body, goal)

## in a tree without you, it comes down before anything else, by the shortest way. (Straight at you, it would push against the next
## branch for good.) In a thick wood there may be none: then the branches give way under it after a while, but never leaves
## somebody planted
const HOLDS := 4.0
var _up_t := 0.0
func _out_of_the_tree(dt: float, c: Ctx, to: Vector3) -> void:
	_down_t -= dt
	if not body.on_ground or move != "": return
	var with_you := chasing and (to.y > 1.0 or (to.y > -1.5 and Items.is_leaves(_block(c.feet - Vector3(0, 0.1, 0)))))
	if with_you or not _on_leaves():
		_up_t = 0.0
		_down_t = 0.0
		return
	_up_t += dt
	if _up_t > HOLDS and _give_way():
		_up_t = HOLDS - 0.5
		_down_t = 0.0
	if _down_t <= 0.0:
		_down_t = 0.3
		_down = _way_down(atan2(to.x, to.z))
	if _down != INF:
		walking = true
		target_yaw = _down

func _give_way() -> bool:
	var w: VoxelWorld = manager.world
	var any := false
	for x in range(floori(body.pos.x - body.half_w), floori(body.pos.x + body.half_w) + 1):
		for z in range(floori(body.pos.z - body.half_w), floori(body.pos.z + body.half_w) + 1):
			var y := floori(body.pos.y - 0.1)
			if not Items.is_leaves(w.get_block(x, y, z)) or w.get_meta_at(x, y, z) & Blocks.LEAF_PLAYER: continue
			w.set_block(x, y, z, Blocks.AIR)
			manager.fx.poof(Vector3(x + 0.5, y + 0.4, z + 0.5), Vector3(0.45, 0.3, 0.45), Color(0.24, 0.36, 0.18), clampf(sky, 0.2, 1.0))
			any = true
	if any: manager.sfx("break", body.pos, 1.0, {"mat": "grass", "pitch": 0.7})
	return any

func _block(p: Vector3) -> int: return manager.world.get_block(floori(p.x), floori(p.y), floori(p.z))

## a splitter's little ones are its own
func small_one(at: Vector3) -> Mob:
	if not has("splitter"): return super.small_one(at)
	var m := Beast.new()
	m.setup(type, def, manager.world, manager)
	if m.body.blocked_at(at):
		m.free()
		return null
	m.place(at)
	m.refresh_light(manager.world, Game.daylight, true)
	manager.add_child(m)
	m.configure_minion()
	manager.mobs.append(m)
	return m

## its whole name (here and not in beasts.gd: two scripts that name each other crash the engine as they are let go)
static func title(r: Dictionary) -> String:
	var e := String(r.get("epithet", ""))
	return String(r.get("name", "")) + ("" if e == "" else (", " if e.begins_with("the ") else " ") + e)

func has(t: String) -> bool:
	return t in traits

func base_hp() -> float:
	return 14.0 if type == "slime" else float(def.get("hp", 20))

## how many times its kind's health it has. A sword is through a common zombie in two seconds, so the higher ones need
## a good deal more for there to be a fight in which you see its move at all
const HP_TIMES: Array[float] = [1.75, 3.0, 4.5]
const HITS: Array[float] = [1.25, 1.5, 1.75]       # and how much harder it hits
static func hp_times(of_strength: int, tough: bool) -> float:
	return HP_TIMES[clampi(of_strength, 1, 3) - 1] * (1.43 if tough else 1.0)          # (tough: 2.5 at strength 1)

func _tall() -> float:
	return (0.9 if type == "slime" else float(def.get("h", 1.8))) * small

## as wide as it looks, but never too tall for a doorway its kind fits through
func _fit() -> void:
	var h := 0.9 if type == "slime" else float(def.get("h", 1.8))
	body.half_w = (0.9 if type == "slime" else float(def.get("w", 0.6))) * 0.5 * small
	body.height = minf(h * small, maxf(h, 1.95))
	head_y = _tall() * (0.7 if type == "slime" else 0.82)

func hit_boxes() -> Array:
	var b := body.aabb()
	b.size.y = maxf(b.size.y, _tall())
	return [b]

func persistent() -> bool:
	return beast_id != ""

func save() -> Dictionary:
	return {} if beast_id != "" else super.save()

func damage_amount() -> float:
	return 2.0 if beast_id == "" else super.damage_amount() * _hard * float(HITS[clampi(strength, 1, 3) - 1])

## (an archer's arrows don't grow with its strength: it already lands more than any of the others. Those of a volley are
## lighter, so that all five together never kill somebody who was in full health)
func arrow_damage() -> float:
	return super.arrow_damage() * (VOLLEY_EACH if move == "volley" else 1.0)

func death_cause() -> String:
	return super.death_cause() if beast_id == "" else "%s got you." % rec.get("name", "")

# ── how it looks ──
func _scar() -> void:
	var face := face_of(type)
	if face.size == Vector2.ZERO: return
	model.mat.set_shader_parameter("scar_face", Vector4(face.position.x, face.position.y, face.end.x, face.end.y))
	model.mat.set_shader_parameter("scar", float(strength))

static var _faces := {}
## where its face is in characters.png, in texels: the foremost big front side of its head
static func face_of(kind: String) -> Rect2:
	if _faces.has(kind): return _faces[kind]
	var best := Rect2()
	var fore := -INF
	for p: Dictionary in MobModel.characters().get("geo", {}).get(MobModel.source_model(kind), MobModel.characters().geo.get(kind, [])):
		if p.get("tag") != SCAR_ON.get(kind) and not (kind == "slime" and p.get("tag") == "body"): continue
		var pos: Array = p.geo.pos
		var uv: Array = p.geo.uv
		for f in pos.size() / 12:
			var b := AABB(Vector3(pos[f * 12], pos[f * 12 + 1], pos[f * 12 + 2]), Vector3.ZERO)
			var u := Rect2(uv[f * 8] * 1024.0, (1.0 - uv[f * 8 + 1]) * 2048.0, 0, 0)
			for k in range(1, 4):
				b = b.expand(Vector3(pos[f * 12 + k * 3], pos[f * 12 + k * 3 + 1], pos[f * 12 + k * 3 + 2]))
				u = u.expand(Vector2(uv[f * 8 + k * 2] * 1024.0, (1.0 - uv[f * 8 + k * 2 + 1]) * 2048.0))
			if b.size.z > 0.001 or b.size.x * b.size.y < 0.12 or b.position.z <= fore or b.position.z < 0.05: continue
			fore = b.position.z
			best = u
	_faces[kind] = best
	return best

func _wear_helmet() -> void:
	_helmet = MeshInstance3D.new()
	_helmet.material_override = model.mat
	model.skel.add_child(_helmet)
	_helmet.skeleton = NodePath("..")
	_helmet.skin = model.mesh_instance.skin
	_helmet.mesh = _fitted(MobModel.armor_mesh(model, [helmet_id()]))

const ROOM := 0.05
## a helmet is made for your head (half a block each way): this one is stretched over its own
func _fitted(worn: ArrayMesh) -> ArrayMesh:
	var i := model.part_index("head")
	if worn == null or i < 0: return worn
	var b: AABB = model.parts[i].box
	var top := b.end.y
	var on: Vector3 = model.parts[i].pivot
	var arr := worn.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bone: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var kept := PackedInt32Array()             # (your pouch and boot cuffs come with it, and those are yours)
	for k in arr[Mesh.ARRAY_INDEX]:
		if bone[k * 4] == i: kept.append(k)
	arr[Mesh.ARRAY_INDEX] = kept
	for k in v.size():
		var p := v[k] - on
		v[k] = on + Vector3(b.get_center().x + p.x * (b.size.x + ROOM) / 0.5, (p.y + 0.02) * (top + ROOM * 0.5) / 0.5, b.get_center().z + p.z * (b.size.z + ROOM) / 0.5)
	arr[Mesh.ARRAY_VERTEX] = v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out

static func helmet_id() -> int:
	return StructureLoot.item_ref("armor:1:0")

## no names while the interface is hidden (somebody's taking a picture); BeastManager says when
static var no_tags := false

func _name_tag(dt: float) -> void:
	if _tag == null: return
	_tag_t -= dt
	if _tag_t > 0.0: return
	_tag_t = 0.25
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var from := cam.global_position if cam != null else manager.player.eye_position()
	var d := from.distance_to(body.pos)
	seen_now = alive() and not leaving and d < TAG_FAR and manager.world != null \
		and _line_of_sight(manager.world, from, body.pos + Vector3(0, head_y, 0))
	_tag.visible = seen_now and not no_tags
	_tag.pixel_size = clampf(d * 0.0007, 0.0028, 0.016)      # (as big to the eye from near as from afar)

func _perf__process(dt: float) -> void:
	super._perf__process(dt)
	if leaving: position.y -= clampf(_leave_t / DIG, 0.0, 1.0) * _tall()
	_name_tag(dt)

# ── the brain ──
func smoke_fools() -> bool: return false

func think(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	if beast_id == "":
		super.think(dt, c, to, dist)
		return
	# the higher it stands the less a blow moves it, and once its move is under way it isn't shoved out of it
	# (a blast from close by throws even a beast, for half a second)
	if _spring > 0.0: _spring -= dt
	elif _reeled < REEL_AGAIN - 0.5: kb = kb.limit_length(1.0 if move != "" and move != "winded" else float(KB_KEEP[clampi(strength, 1, 3) - 1]))
	_since_hit = 0.0 if hurt > 0.3 else _since_hit + dt
	if leaving or (hides_by_day() and c.daylight > 0.75 and _since_hit > LET_BE):
		_dig_in(dt)
		return
	_second_arrow(dt)
	var from_home := _off(body.pos)
	var far := _reach()
	_shrug_t -= dt
	if c.can_target and _off(c.feet) < far and sees and dist < sight:
		going_home = false
		angry = maxf(angry, 0.5)        # (a spider too, whatever the light)
	elif _off(c.feet) >= far or from_home > far or not c.can_target:
		going_home = from_home > WANDER * 0.5
		angry = 0.0
		memory = 0.0
	if not chasing and _since_hit > LET_BE and from_home < WANDER * 1.5 and hp < max_hp:
		hp = minf(max_hp, hp + max_hp * HEAL * dt)
	if move != "":
		_go_on(dt, c, to, dist)
		return
	if going_home:
		set_state(State.WANDER)
		chasing = false
		looking = false
		draw_t = -1.0
		draw = maxf(0.0, draw - dt * 3.0)
		move_off = 0.0
		walking = true
		target_yaw = atan2(home.x - body.pos.x, home.z - body.pos.z)
		if from_home < WANDER * 0.5: going_home = false
		_round_things(dt, Vector3(home.x, body.pos.y, home.z), from_home)
		_out_of_the_tree(dt, c, to)
		return
	super.think(dt, c, to, dist)
	_move_cd -= dt
	if strength >= 2 and chasing and sees and on_ground and _move_cd <= 0.0 and draw_t < 0.0 and _in_reach(dist, to):
		_begin("tell")
		_call_out()
		if type == "spider" and dist < 5.0:          # back out of your reach first, so there's a gap to see the web coming across
			var away := Vector2(-to.x, -to.z).normalized()
			kb = away * SPRING
			body.vel.y = 5.5
			_spring = 0.5
	_round_things(dt, c.feet, dist)
	_out_of_the_tree(dt, c, to)
	if not chasing and walking and from_home > WANDER: target_yaw = atan2(home.x - body.pos.x, home.z - body.pos.z)

## how far from its home it goes for you
func _reach() -> float:
	return KEEN_LEASH if has("keen") else LEASH

func damage_taken(from: Vector3) -> float:
	var all := super.damage_taken(from)
	if beast_id == "" or manager.player == null or _off(manager.player.position) < _reach(): return all
	if _shrug_t <= 0.0:
		_shrug_t = 20.0
		Events.emit_event("toast", {"text": "%s shrugs it off from there · go closer to its home" % rec.get("name", "")})
	return all * SHRUG

func _off(p: Vector3) -> float:
	return Vector2(p.x - home.x, p.z - home.z).length()

func _kite(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	var was := draw_t
	super._kite(dt, c, to, dist)
	if not sees and draw_t < 0.0:          # it comes to where it can see you, instead of circling behind a wall
		walking = true
		move_off = 0.0
	if not has("sharpshooter"): return
	if was < 0.0 and draw_t >= 0.0: draw_t *= 0.6
	elif was >= 0.0 and draw_t < 0.0 and attack_cd > 1.0 and randf() < TWICE: _again = 0.2

func _second_arrow(dt: float) -> void:
	if _again < 0.0: return
	_again -= dt
	if _again < 0.0 and sees: manager.shoot_at_player(self)

# ── the sun ──
func hides_by_day() -> bool:
	return (type == "zombie" or bool(def.get("burns", false))) and not has("sunproof")

func _hazards(dt: float, c: Ctx) -> void:
	var was := sky_raw
	sky_raw = 0                     # it's gone before the sun can hurt it, or it has a helmet
	super._hazards(dt, c)
	sky_raw = was

## down into the ground it goes, and earth flies
const DIG := 1.4
func _dig_in(dt: float) -> void:
	if not leaving:
		leaving = true
		manager.step_sound(self, 1.6)
	set_state(State.IDLE)
	chasing = false
	walking = false
	looking = false
	draw_t = -1.0
	_leave_t += dt
	if randf() < dt * 14.0: manager.fx.poof(body.pos, Vector3(body.half_w, 0.1, body.half_w), Color(0.42, 0.3, 0.2), clampf(sky, 0.2, 1.0))
	gone = gone or _leave_t >= DIG

# ── its move ──
func _in_reach(dist: float, to: Vector3) -> bool:
	match type:
		"skeleton": return dist > 4.0 and dist < 16.0
		"slime": return dist < 8.0 and absf(to.y) < 2.0
	return dist < 11.0 and absf(to.y) < 2.0          # (from close by too: that's where you fight it)

func _begin(what: String) -> void:
	move = what
	_move_t = 0.0

func _end() -> void:
	move = ""
	_pace = 0.0
	_hard = 1.0
	_glow(0.0)
	_move_cd = randf_range(4.5, 6.5) if strength >= 3 else randf_range(7.0, 10.0)
	attack_cd = maxf(attack_cd, 0.6)

## its move goes too, whatever part of it was running (winded, it stays winded: that's your chance)
func break_off() -> bool:
	if not super.break_off(): return false
	_again = -1.0
	_shots = 0
	if move != "" and move != "winded": _end()
	return true

func _call_out() -> void:
	var at := body.pos + Vector3(0, head_y, 0)
	match type:
		"skeleton": manager.tell("bow_draw", at, 1.0, {"pitch": 0.7})
		"spider": manager.tell("spider_leap", at, 1.0, {"pitch": 0.7})
		"slime": manager.tell("slime_attack", at, 1.0, {"pitch": 0.6})
		_: manager.tell("zombie_attack", at, 1.0, {"pitch": 0.6})

## the light that warns you: it rises in its own body, falls on the ground round it, and sparks are drawn in
func _glow(how_much: float) -> void:
	var c: Color = TELL_LIGHT.get(type, Color.WHITE)
	if _light == null:
		if how_much <= 0.0: return
		_light = OmniLight3D.new()
		_light.light_color = c
		_light.omni_range = 7.0
		_light.shadow_enabled = false
		_light.position = Vector3(0, _tall() + 0.9, 0)      # (over it, or ground a block higher gets none)
		add_child(_light)
		model.mat.set_shader_parameter("tall", _tall())
	_light.visible = how_much > 0.0
	_light.light_energy = 1.7 * how_much
	model.mat.set_shader_parameter("gathers", Vector4(c.r, c.g, c.b, how_much))

func _sparks(dt: float) -> void:
	if randf() > dt * 40.0 * Settings.particle_density(): return
	var a := randf() * TAU
	var from := Vector3(sin(a) * 1.7, randf() * _tall(), cos(a) * 1.7)
	manager.fx.add(body.pos + from, (Vector3(0, _tall() * 0.6, 0) - from) / 0.45, TELL_LIGHT.get(type, Color.WHITE), 0.42, 0.07, 0.0)

func _go_on(dt: float, c: Ctx, to: Vector3, dist: float) -> void:
	_move_t += dt
	chasing = true
	set_state(State.KITE if type == "skeleton" else State.CHASE)
	move_off = 0.0
	looking = true
	look_at = c.eye
	if not c.can_target:
		_end()
		return
	match move:
		"tell":
			walking = false
			target_yaw = atan2(to.x, to.z)
			_glow(clampf(_move_t / float(TELL[type]), 0.05, 1.0))
			_sparks(dt)
			match type:
				"skeleton": draw = minf(1.0, draw + dt * 1.6)
				"spider": attack_anim = 0.5           # reared up (the pose peaks halfway through a bite)
				"zombie": attack_anim = 0.76           # its arm up and back
			if _move_t >= float(TELL[type]): _let_go(c, to, dist)
		"volley":
			walking = false
			target_yaw = atan2(to.x, to.z)
			if _move_t >= VOLLEY_GAP:
				_move_t = 0.0
				_shots -= 1
				manager.shoot_at_player(self)
				if _shots <= 0:
					draw = 0.0
					_end()
		"charge":
			walking = true
			target_yaw = _way
			if dist < body.half_w + 0.9 and absf(to.y) < 1.7:
				attack_anim = 1.0
				manager.melee(self)
				_end()
			elif _move_t >= CHARGE_TIME or body.hit_wall: _begin("winded")
		"winded":
			walking = false
			_pace = 0.0
			_hard = 1.0
			_glow(0.0)
			looking = false
			if _move_t >= WINDED: _end()
		"leap":
			walking = true
			target_yaw = _way
			if body.on_ground and _move_t > 0.2: _slam(c, to, dist)
			elif (body.in_liquid and _move_t > 0.2) or _move_t > LEAP_TIME: _end()      # (into a lake: there it would swim on for good)

func _let_go(c: Ctx, to: Vector3, dist: float) -> void:
	_way = atan2(to.x, to.z)
	match type:
		"skeleton":
			_shots = 3 if strength < 3 else 5
			_begin("volley")
		"zombie":
			_pace = speed * CHARGE_SPEED
			_hard = CHARGE_HARD
			_begin("charge")
		"spider":
			attack_anim = 0.5
			WebShot.spit(manager, body.pos + Vector3(sin(yaw), 0.0, cos(yaw)) * body.half_w + Vector3(0, head_y, 0), c.feet + Vector3(0, 0.9, 0), self)
			_end()
		"slime":
			body.vel.y = 11.0
			_pace = dist * GRAVITY / 22.0      # to come down where you stood
			_hard = SLAM_HARD
			manager.sfx("slime_land", body.pos, 1.0, {"pitch": 1.2})
			_begin("leap")

func _slam(c: Ctx, to: Vector3, dist: float) -> void:
	manager.sfx("slime_land", body.pos, 1.3, {"pitch": 0.6})
	for i in 10:
		var a := TAU * i / 10.0
		manager.fx.add(body.pos + Vector3(0, 0.15, 0), Vector3(cos(a) * 4.0, 1.4, sin(a) * 4.0), Color(0.36, 0.6, 0.42), 0.5, 0.14, 8.0)
	if dist < SLAM_REACH and absf(to.y) < 1.2: manager.melee(self)
	_end()

func _speed() -> float:
	return _pace if _pace > 0.0 and walking else super._speed()

## one with a name knows how to come down (and nobody gets it by a cliff)
func _hit_the_ground(_far: float) -> void: pass

## (a slime goes by its own hops: here it's flung)
func _physics(dt: float, c: Ctx, sp: float) -> void:
	if type != "slime" or move == "":
		super._physics(dt, c, sp)
		return
	var was := speed
	speed = _pace / 1.3
	hop_t = 1.0
	super._physics(dt, c, sp)
	speed = was
