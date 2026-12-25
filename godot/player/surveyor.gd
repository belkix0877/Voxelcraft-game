class_name Surveyor
extends Node3D
## The Surveyor's Quill in your hand (docs/design/LIVING-BLUEPRINTS.md). Use it on one corner of something you built and then on
## the other: it's drawn up as a blueprint. Crouch and use it (or use it on the sky) for the ones you have; the one you set out
## follows where you look until you peg it down. Interaction asks it first while it's held; the screen answers with "plan_*".

const REACH := 40.0                      # how far off you can point with it
const ASK := {
	"": "{use} a corner of what you built     {sneak} + {use} Your blueprints",
	"corner": "{use} the opposite corner     {attack} Start over",
	"set": "{use} Set it out here     {reload} Turn     {attack} Put away",
}

var player: Player
var world: VoxelWorld
var works: Works
var ghost: Ghost
var corner = null                        # Vector3i: the first one
var plan: Blueprint = null               # the one you're setting out, as it's drawn
var turns := 0
var _shown: Blueprint = null             # and as it's turned
var _where = null                        # Vector3i its corner would go to
var _why := ""
var _bad: Array[Vector3i] = []
var _fresh: Array[Vector3i] = []
var _y := 0
var _said := ""

func setup(p: Player, w: VoxelWorld, wo: Works) -> void:
	player = p
	world = w
	works = wo
	ghost = Ghost.new(w, p)
	add_child(ghost)
	works.view = ghost
	Events.on("plan_set_out", _on_set_out)

func _exit_tree() -> void:
	Events.off("plan_set_out", _on_set_out)
	_hint("")

static func quill() -> int:
	return int(Data.item_ids.get("SURVEYORS_QUILL", -1))

func _on_set_out(d: Dictionary) -> void:
	put_away()
	plan = d.plan
	turns = 0
	_shown = plan

func put_away() -> void:
	corner = null
	plan = null
	_shown = null
	_where = null
	if ghost != null:
		ghost.aim(null, Vector3i.ZERO, _bad, false)
		ghost.frame(Vector3i.ZERO, Vector3i.ZERO)

## what you point at: the block, or {}
func _aim(far := REACH) -> Dictionary:
	return world.raycast(player.eye_position(), player.look_dir(), far, false, true)

## each tick; held: the quill is in your hand
func step(held: bool, _dt: float) -> void:
	ghost.with_quill = held
	if not held:
		if corner != null or plan != null: put_away()
		_hint("")
		return
	_hint(ASK["set" if plan != null else ("corner" if corner != null else "")])
	if plan != null:
		var t := _aim()
		if t.is_empty():
			_where = null
			ghost.aim(null, Vector3i.ZERO, _bad, false)
			return
		var g: Vector3i = t.pos
		# (pointing at a wall or the side of a hill: on the ground in front of it)
		if Vector3i(t.normal).y == 0: g += Vector3i(t.normal) + Vector3i.DOWN
		var at := Works.corner_for(_shown, g)
		if at != _where:                                  # (a big one is looked over in a few frames)
			_where = at
			_bad = []
			_fresh = []
			_y = 0
		if _y == 0: _why = works.refuses(_shown, at, true)
		if works._ready_at(_shown, at): _fresh.append_array(works.in_the_way(_shown, at, _y, _y + 3))
		_y += 3
		if _y >= _shown.size.y:
			_y = 0
			_bad = _fresh
			_fresh = []
		elif _bad.is_empty() and not _fresh.is_empty(): _bad = _fresh.duplicate()
		ghost.aim(_shown, at, _bad, _why == "" and _bad.is_empty())
	elif corner != null:
		var t := _aim()
		var to: Vector3i = t.pos if not t.is_empty() else corner
		var lo := Vector3i(mini(corner.x, to.x), mini(corner.y, to.y), mini(corner.z, to.z))
		var size: Vector3i = (to - corner).abs() + Vector3i.ONE
		ghost.frame(lo, size, maxi(size.x, maxi(size.y, size.z)) <= works.most())

func _hint(t: String) -> void:
	if t == _said: return
	_said = t
	Events.emit_event("quill_hint", {"text": t})

## a click of the use button
func use(sneaking: bool) -> void:
	if plan != null:
		if _where == null: return
		var why := works.refuses(_shown, _where)
		if why != "":
			_tell(why, true)
			return
		var s := works.set_out(_shown, _where)
		Events.emit_event("sfx", {"name": "place", "mat": "wood", "pos": Vector3(s.at)})
		_tell(_what_now(s))
		put_away()
		return
	var t := _aim()
	if sneaking or (t.is_empty() and corner == null):
		corner = null
		ghost.frame(Vector3i.ZERO, Vector3i.ZERO)
		Events.emit_event("open_plans", {"works": works})
		return
	if t.is_empty(): return
	Events.emit_event("sfx", {"name": "click", "vol": 0.7})
	if corner == null:
		corner = t.pos
		return
	var why := [""]
	var p := Blueprint.capture(world, corner, t.pos, why, works.most())
	corner = null
	ghost.frame(Vector3i.ZERO, Vector3i.ZERO)
	if p == null:
		var more := "" if works.most() > Blueprint.MOST else ", until one of your villages is a town"
		_tell({"big": "That's too big for a blueprint: %d blocks each way at most%s." % [works.most(), more], "tall": "That's too tall for a blueprint: %d blocks at most%s." % [works.most(), more]}.get(why[0], "There's nothing built there."), true)
		return
	p.name = p.guess()
	Events.emit_event("open_plans", {"works": works, "new": p})

## what happens next, once it's pegged out
func _what_now(s: Works.Site) -> String:
	if works.creative: return "It goes up."
	if s.village == "": return "Pegged out. With the quill in your hand you see what goes where."
	var name := String(works.towns.known[s.village].name)
	if not works.has_builder(s.village): return "Pegged out. There's no builder in %s now: a crafting table in a free home draws one." % name
	return "Pegged out. The builder of %s will see to it: put a chest beside it with what it takes." % name

func _tell(text: String, bad := false) -> void:
	Events.emit_event("toast", {"text": text, "kind": "warn"} if bad else {"text": text, "icon": quill()})

## a click of the attack button: back one step. The quill breaks nothing
func cancel() -> void:
	if corner == null and plan == null: return
	put_away()
	Events.emit_event("sfx", {"name": "click", "vol": 0.5, "pitch": 0.8})

func turn() -> void:
	if plan == null: return
	turns = (turns + 1) % 4
	_shown = plan.turned(turns)
	_where = null
	Events.emit_event("sfx", {"name": "click", "vol": 0.6, "pitch": 1.2})
