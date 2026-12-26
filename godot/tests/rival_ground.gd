extends RefCounted
## What the two tests of the named rivals share (test_rivals.gd: the records, test_rival_creature.gd: the creature): a world
## with a raised stone platform, a player, their health and a RivalManager, and a way to be killed by something.

const R := 14

class FakeChain extends RefCounted:
	var down := []
	func beaten(type: String) -> bool: return type in down

class FakeMain extends Node:
	var player: Player
	var survival: Survival
	var world: VoxelWorld
	var mobs: MobManager
	var progression := FakeChain.new()
	var dims = null
	var day := 4
	func save_game() -> void: pass

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var sv: Survival
var rm: RivalManager
var fake: FakeMain
var c := Vector3i.ZERO
var toasts: Array = []
var hurts: Array = []
var deaths: Array = []
var _saved_info := {}
var _saved_state := 0
var _saved_rain := 0.0

func _on_toast(d: Dictionary) -> void: toasts.append(String(d.get("text", "")))
func _on_damage(d: Dictionary) -> void: hurts.append(d)
func _on_died(d: Dictionary) -> void: deaths.append(d)

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	_saved_state = Game.state
	_saved_rain = Game.rain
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
	rm = RivalManager.new()
	rm.setup(fake)
	Events.on("toast", _on_toast)
	Events.on("player_damage", _on_damage)
	Events.on("player_died", _on_died)

func _ready_around(p: Vector3) -> bool:
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			if not world.is_ready_at(floori(p.x) + dx * 16, floori(p.z) + dz * 16): return false
	return true

func _at(dx: float, dz: float) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + 1, c.z + 0.5 + dz)

func _reset(difficulty := "normal", clean := true) -> void:
	mm.clear()
	if clean: Game.world_info.erase("rivals")
	Game.world_info.rules.difficulty = difficulty
	Game.state = Game.State.PLAYING
	Game.daylight = 0.1
	Game.rain = 0.0
	rm.rng.seed = 7
	rm._blows.clear()
	rm._tell = ""
	player.creative = false
	player.position = _at(0, 0)
	sv.spawn_point = _at(3, 0)
	sv.world_spawn = _at(3, 0)
	sv.dead = false
	sv.health = 20.0
	fake.progression.down = []
	toasts.clear()
	hurts.clear()
	deaths.clear()

## a creature of this kind strikes you dead
func _killed_by(type: String, dx := 1.0) -> Mob:
	var m := mm.spawn(type, _at(dx, 0))
	sv.dead = false
	sv.health = 1.0
	Game.state = Game.State.PLAYING
	mm._fill_ctx()
	mm.melee(m)
	return m

func _put_back() -> void:
	mm.clear()
	for i in 2: await tree.process_frame      # (the engine crashes if it closes with creatures still waiting to be let go)
	Events.off("toast", _on_toast)
	Events.off("player_damage", _on_damage)
	Events.off("player_died", _on_died)
	rm.free()
	sv.free()
	mm.queue_free()
	world.shutdown()
	world.queue_free()
	player.free()
	fake.free()
	Game.world_info = _saved_info
	Game.state = _saved_state
	Game.rain = _saved_rain
	Game.daylight = 1.0
