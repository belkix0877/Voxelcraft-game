extends RefCounted
## What the player is doing reaches the body's model (PlayerView.Proxy): crouching, riding, climbing, swimming, eating
## and falling each ease in and back out, and none of them is on while you just stand there.

const MOVES := ["crouch", "ride", "grab", "swim", "climb", "eat", "fall"]

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func test_moves_reach_the_body() -> String:
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Moves", "4242", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := "never reached PLAYING"
	if Game.state == Game.State.PLAYING:
		err = await _run(main)
	for a in ["sneak", "use", "jump"]:
		Input.action_release(a)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return err

## waits until only `on` is held (all the others back at 0), or says what is
func _only(main: Node, on: Array) -> String:
	var x = main.view._proxy
	var say := ""
	for i in 400:
		await _frames(1)
		say = ""
		for m in MOVES:
			var v: float = x.get(m)
			if (v < 0.9) if on.has(m) else (v > 0.0):
				say += "%s %.2f " % [m, v]
		if say == "":
			return ""
	return "wanted only %s, but %s" % [str(on), say]

func _run(main: Node) -> String:
	var p: Player = main.player
	var w: VoxelWorld = main.world
	main.mobs.spawning = false
	p.view_mode = 1
	# a stone room in the air with a ladder and a pool
	var o := Vector3i(floori(p.position.x), mini(floori(p.position.y) + 14, Blocks.CH - 14), floori(p.position.z))
	for x in range(-4, 5):
		for z in range(-4, 5):
			for y in range(-4, 7):
				w.set_block(o.x + x, o.y + y, o.z + z, Blocks.STONE if y < 0 or absi(x) == 4 or absi(z) == 4 else Blocks.AIR)
	for y in 5:
		w.set_block(o.x + 3, o.y + y, o.z, int(Data.block_ids.LADDER))
	var mid := Vector3(o) + Vector3(0.5, 0.01, 0.5)
	var put := func(at: Vector3) -> void: p.position = at; p.vel = Vector3.ZERO; p.fall_start = at.y
	put.call(mid)
	var err := await _only(main, [])
	if err != "": return "standing: " + err
	Input.action_press("sneak")
	err = await _only(main, ["crouch"])
	Input.action_release("sneak")
	if err != "": return "crouching: " + err
	err = await _only(main, [])
	if err != "": return "up again: " + err
	main.inventory.slots[0] = Items.mk_stack(int(Data.item_ids.SKATEBOARD))
	main.inventory.changed()
	main.interaction.select(0)
	await _frames(5)
	if not p.mount_board(): return "couldn't get on the board"
	err = await _only(main, ["ride"])
	p.board = {}
	if err != "": return "riding: " + err
	main.interaction.eating = 0.2
	main.interaction.set_process(false)
	var ate := 0.0
	for i in 60:
		main.interaction.eating = 0.2
		await _frames(1)
		ate = maxf(ate, main.view._proxy.eat)
	main.interaction.eating = -1.0
	main.interaction.set_process(true)
	if ate < 0.5: return "eating: %.2f" % ate
	put.call(Vector3(o) + Vector3(3.5, 0.2, 0.5))
	Input.action_press("jump")
	var climbed := 0.0
	var y0: float = main.view._proxy.climb_y
	for i in 200:
		await _frames(1)
		climbed = maxf(climbed, main.view._proxy.climb)
		if climbed > 0.9: break
	Input.action_release("jump")
	if climbed < 0.9: return "climbing: %.2f" % climbed
	if main.view._proxy.climb_y <= y0: return "climbing: it doesn't know how far"
	for x in range(-3, 3):
		for z in range(-3, 4):
			for y in range(-4, 0):
				w.set_block(o.x + x, o.y + y, o.z + z, Blocks.WATER if y > -4 else Blocks.STONE)
	put.call(mid + Vector3(0, -2.0, 0))
	Input.action_press("jump")
	var swam := 0.0
	for i in 200:
		await _frames(1)
		swam = maxf(swam, main.view._proxy.swim)
		if swam > 0.9: break
	Input.action_release("jump")
	return "" if swam > 0.9 else "swimming: %.2f" % swam
