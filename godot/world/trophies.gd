class_name Trophies
extends Node3D
## The trophies that stand somewhere: draws each (the terrain leaves them out), and knows whose each one is.
##
##   the block     plain, one for each kind (Blocks.TROPHY and the three after it), its front to whoever put it there
##   whose it is   world.json "trophies": where it stands ("dimension:x,y,z") -> the beast's id. Putting one down takes the
##                 first you beat of that kind that has none standing. One without a beast (creative) has no name.
##   its name      over it, with the day, while you look at it from close by; gone with the interface
##
## The BeastManager owns one (and isn't named here: two scripts that name each other crash the engine as they are let go).

const NEAR := 4                  # chunks round you that are looked through
const FAR := 80.0
const READS := 5.5               # blocks from which you can read it

var beasts                       # the BeastManager
var main
var nodes := {}                  # where (Vector3i) -> its MeshInstance3D
var tag := Label3D.new()
var _looked := {}                # chunk's place -> the chunk that was looked through
var _materials: Array[ShaderMaterial] = []
var _t := 0.0
var _all_seen := false            # nothing new the last time: no more looking until the next half second
static var _meshes := {}

func setup(of) -> void:
	beasts = of
	main = of.main
	for i in 16:
		var m := ShaderMaterial.new()
		m.shader = load("res://entities/drop_item.gdshader")
		m.set_shader_parameter("atlas", load(Blocks.ATLAS))
		m.set_shader_parameter("light_level", maxf(i / 15.0, 0.06))
		_materials.append(m)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.outline_size = 10
	tag.pixel_size = 0.003
	tag.visible = false
	add_child(tag)
	Events.on("block_changed", _on_block_changed)

func _exit_tree() -> void:
	Events.off("block_changed", _on_block_changed)

# ── whose it is ──
static func names() -> Dictionary:
	var n = Game.world_info.get("trophies")
	return n if n is Dictionary else {}

static func key(p: Vector3i) -> String:
	return "%s:%d,%d,%d" % [Game.world_info.get("dim", Dims.OVER), p.x, p.y, p.z]

func whose(p: Vector3i) -> Dictionary:
	var id := String(names().get(key(p), ""))
	if id.begins_with("f:"): return main.fishes.old_one(id) if main.get("fishes") != null else {}
	return beasts.find(id)

func _on_block_changed(d: Dictionary) -> void:
	var was := TrophyModels.is_one(int(d.old))
	var now := TrophyModels.is_one(int(d.id))
	if not was and not now: return
	if was and int(d.old) != int(d.id):
		names().erase(key(d.pos))
		_drop(d.pos)
	if now:
		if int(d.old) != int(d.id): _name(d.pos, int(d.id))
		_stand(d.pos)

func _name(p: Vector3i, id: int) -> void:
	if id == Blocks.MOUNTED:       # the first you landed that has no board yet
		var mine: Array = OldFish.notes().keys().filter(func(k) -> bool: return OldFish.is_caught(k) and not k in names().values())
		mine.sort_custom(func(a, b) -> bool: return int(OldFish.note_of(a).caught) < int(OldFish.note_of(b).caught))
		if mine.is_empty(): return
		if not Game.world_info.get("trophies") is Dictionary: Game.world_info["trophies"] = {}
		Game.world_info["trophies"][key(p)] = mine[0]
		return
	var all: Array = beasts.known()
	all.reverse()                  # (it lists the latest win first)
	for r: Dictionary in all:
		if not beasts.is_beaten(r.id) or r.type != TrophyModels.type_of(id) or r.id in names().values(): continue
		if not Game.world_info.get("trophies") is Dictionary: Game.world_info["trophies"] = {}
		Game.world_info["trophies"][key(p)] = r.id
		return

# ── drawing them ──
func _stand(p: Vector3i) -> void:
	_drop(p)
	var id: int = main.world.get_block(p.x, p.y, p.z)
	if not TrophyModels.is_one(id): return
	var as_ = id
	if id == Blocks.MOUNTED: as_ = whose(p).get("kind", "carp")
	if not _meshes.has(as_): _meshes[as_] = TrophyModels.mesh(id, 0.5) if id != Blocks.MOUNTED else FishModels.mounted(as_, 0.62)
	var n := MeshInstance3D.new()
	n.mesh = _meshes[as_]
	n.position = Vector3(p) + Vector3(0.5, 0.0, 0.5)
	n.rotation.y = -PI * 0.5 * (main.world.get_meta_at(p.x, p.y, p.z) & 3)
	nodes[p] = n
	_light(p)
	add_child(n)

func _drop(p: Vector3i) -> void:
	if not nodes.has(p): return
	nodes[p].queue_free()
	nodes.erase(p)

func _light(p: Vector3i) -> void:
	var l: Vector2 = main.world.light_for_things(Vector3(p) + Vector3(0.5, 0.5, 0.5))
	var level := maxf(l.x / 15.0 * (0.1 + 0.9 * Game.daylight), l.y / 15.0)
	nodes[p].material_override = _materials[clampi(roundi(level * 15.0), 0, 15)]

## looks through one chunk near you that hasn't been yet (they come and go with the land, and another dimension has its own);
## false when there was none
func _look() -> bool:
	var c := Vector2i(floori(main.player.position.x) >> 4, floori(main.player.position.z) >> 4)
	for dz in range(-NEAR, NEAR + 1):
		for dx in range(-NEAR, NEAR + 1):
			var at := c + Vector2i(dx, dz)
			var ch: Chunk = main.world.chunks.get(at)
			if ch == null or ch.stage != Chunk.Stage.READY or _looked.get(at) == ch.get_instance_id(): continue
			_looked[at] = ch.get_instance_id()
			for id in range(Blocks.TROPHY, Blocks.MOUNTED + 1):
				var i := ch.blocks.find(id)
				while i >= 0:
					var p := Vector3i(at.x * 16 + (i & 15), i >> 8, at.y * 16 + ((i >> 4) & 15))
					if not nodes.has(p): _stand(p)
					i = ch.blocks.find(id, i + 1)
			return true
	return false

func _process(dt: float) -> void:
	if main == null or main.world == null or main.player == null: return
	if not _all_seen: _all_seen = not _look()
	_read()
	_t -= dt
	if _t > 0.0: return
	_t = 0.5
	_all_seen = false
	for at in _looked.keys():
		var ch: Chunk = main.world.chunks.get(at)
		if ch == null or ch.get_instance_id() != _looked[at]: _looked.erase(at)
	for p: Vector3i in nodes.keys():
		if not TrophyModels.is_one(main.world.get_block(p.x, p.y, p.z)): _drop(p)
		elif Vector3(p).distance_to(main.player.position) > FAR:
			_drop(p)
			_looked.erase(Vector2i(p.x >> 4, p.z >> 4))
		else: _light(p)

func _read() -> void:
	tag.visible = false
	var hand = main.get("interaction")
	if nodes.is_empty() or Beast.no_tags or hand == null or hand.target.is_empty(): return
	var p: Vector3i = hand.target.pos
	if not nodes.has(p) or Vector3(p).distance_to(main.player.position) > READS: return
	var r := whose(p)
	if r.is_empty(): return
	if r.has("cm"):
		tag.text = "%s\n%d cm, landed on day %d" % [r.name, int(r.cm), int(OldFish.note_of(r.id).get("caught", 1))]
		tag.modulate = Color(0.75, 0.9, 1.0)
	else:
		tag.text = "%s\nbeaten on day %d" % [Beast.title(r), int(beasts.note_of(r.id).get("beaten", 1))]
		tag.modulate = Beast.TAG_COLORS[r.strength - 1]
	tag.position = Vector3(p) + Vector3(0.5, 0.78, 0.5)
	tag.pixel_size = 0.003 * clampf(tag.position.distance_to(main.player.eye_position()) / 2.8, 0.3, 1.0)      # (no bigger when you stand over it)
	tag.visible = true
