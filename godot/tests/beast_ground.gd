extends RefCounted
## What the tests of the named beasts share (test_beasts.gd: who lives where, test_beast_creature.gd: the creature,
## test_trophies.gd): a world with a raised stone platform, a player, their health and a BeastManager.

const R := 14

class FakeMain extends Node:
	var player: Player
	var survival: Survival
	var world: VoxelWorld
	var mobs: MobManager
	var dims = null
	var journal = null
	var day := 4
	func save_game() -> void: pass

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var sv: Survival
var rm: BeastManager
var fake: FakeMain
var c := Vector3i.ZERO
var sq := Vector2i.ZERO          # the platform's square
var toasts: Array = []
var hurts: Array = []
var _saved_info := {}
var _saved_state := 0

func _on_toast(d: Dictionary) -> void: toasts.append(String(d.get("text", "")))
func _on_damage(d: Dictionary) -> void: hurts.append(d)

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	_saved_state = Game.state
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": true}, "mode": "survival"}
	world = VoxelWorld.new(4243)
	world.render_distance = 3
	tree.root.add_child(world)
	var spawn := world.gen.find_spawn()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(spawn, 50.0)
		await tree.process_frame
		if _ready_around(spawn): break
	c = Vector3i(floori(spawn.x), 100, floori(spawn.z))
	sq = BeastManager.square_of(c.x, c.z)
	for z in range(-R, R + 1):
		for x in range(-R, R + 1):
			for y in range(0, 6): world.set_block(c.x + x, c.y + y, c.z + z, Blocks.STONE if y == 0 else Blocks.AIR)
	player = Player.new()
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	sv = Survival.new()
	sv.setup(player, Inventory.new())
	fake = FakeMain.new()
	fake.player = player
	fake.survival = sv
	fake.world = world
	fake.mobs = mm
	rm = BeastManager.new()
	rm.setup(fake)
	Events.on("toast", _on_toast)
	Events.on("player_damage", _on_damage)

func _ready_around(p: Vector3) -> bool:
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			if not world.is_ready_at(floori(p.x) + dx * 16, floori(p.z) + dz * 16): return false
	return true

func _at(dx: float, dz: float) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + 1, c.z + 0.5 + dz)

func _reset(difficulty := "normal") -> void:
	mm.clear()
	rm.out.clear()
	rm._done()
	rm._known.clear()
	rm._venom = 0
	Game.world_info.erase("beasts")
	Game.world_info.rules.difficulty = difficulty
	Game.state = Game.State.PLAYING
	Game.daylight = 0.1
	player.creative = false
	player.position = _at(0, 0)
	player.snared = 0.0
	sv.spawn_point = _at(3, 0)
	sv.world_spawn = _at(3, 0)
	sv.dead = false
	sv.health = 20.0
	toasts.clear()
	hurts.clear()

## one of our own making, at home on the platform, `n` squares from it on paper (0 in its own)
func _rec(type: String, traits := [], strength := 1, dx := 0, dz := 0, called := "Grim Rattle", n := 0) -> Dictionary:
	var r := {"id": "%d,%d" % [sq.x + n, sq.y], "type": type, "name": called, "epithet": "the One-Eyed", "traits": traits, "strength": strength, "x": c.x + dx, "z": c.z + dz}
	r.make_read_only()
	rm._known[Vector2i(sq.x + n, sq.y)] = r
	return r

func _put_back() -> void:
	mm.clear()
	for i in 2: await tree.process_frame      # (the engine crashes if it closes with creatures still waiting to be let go)
	Events.off("toast", _on_toast)
	Events.off("player_damage", _on_damage)
	rm.free()
	sv.free()
	mm.queue_free()
	world.shutdown()
	world.queue_free()
	player.free()
	fake.free()
	Game.world_info = _saved_info
	Game.state = _saved_state
	Game.daylight = 1.0
