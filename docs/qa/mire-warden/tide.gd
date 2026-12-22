extends SceneTree
var main; var p; var sv; var c := Vector3i.ZERO
const R := 14
func inside(x: int, z: int) -> bool: return x * x + z * z <= R * R + 14
func layer(k: int, id: int) -> int:
	var n := 0
	for x in range(-R, R + 1):
		for z in range(-R, R + 1):
			if inside(x, z) and main.world.get_block(c.x + x, c.y + k, c.z + z) in [Blocks.AIR, Blocks.WATER] and main.world.get_block(c.x + x, c.y + k, c.z + z) != id:
				main.world.set_block(c.x + x, c.y + k, c.z + z, id); n += 1
	return n
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); root.get_node("Settings").apply_preset("medium")
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("tide", "4242", "survival", {"difficulty": "normal"}); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; sv = main.survival
	c = Vector3i(floori(p.position.x), 90, floori(p.position.z))
	for x in range(-R - 2, R + 3):
		for z in range(-R - 2, R + 3):
			main.world.set_block(c.x + x, c.y - 1, c.z + z, Blocks.STONE)
			if not inside(x, z):
				for y in range(0, 11): main.world.set_block(c.x + x, c.y + y, c.z + z, Blocks.STONE)
	for style in ["still", "hold_jump"]:
		for k in range(10, -1, -1): layer(k, Blocks.AIR)
		sv.health = 20.0; sv.hunger = 20.0; sv.air = 10.0
		p.spawn_at(Vector3(c.x + 0.5, c.y, c.z + 0.5)); p.vel = Vector3.ZERO
		for i in 60: await physics_frame
		if style == "hold_jump": Input.action_press("jump")
		var lowest := 10.0; var under := 0; var t := 0; var died := -1.0
		for k in 9:
			var t0 := Time.get_ticks_usec(); var n := layer(k, Blocks.WATER); var fill := (Time.get_ticks_usec() - t0) / 1000.0
			var worst := 0.0; var prev := Time.get_ticks_usec()
			for i in 120:      # one layer each 2 s, as the design says
				await physics_frame
				var now := Time.get_ticks_usec(); worst = maxf(worst, (now - prev) / 1000.0); prev = now
				t += 1; under += int(p.head_in_water); lowest = minf(lowest, sv.air)
				if sv.health <= 0.0 and died < 0.0: died = t / 60.0
				if died >= 0.0: break
			if style == "hold_jump": print("TIDE layer %d: %d blocks, fill call %.1f ms, worst frame after %.1f ms" % [k + 1, n, fill, worst])
			if died >= 0.0: break
		print("TIDE %s: feet %.1f above the floor, air never below %.1f, head under %.1f s of %.1f s, health %.1f, died at %.1f s" % [style, p.position.y - c.y, lowest, under / 60.0, t / 60.0, sv.health, died])
		if style == "hold_jump":
			# held under for 4 s from full breath, then let go
			sv.air = 10.0; sv.health = 20.0; Input.action_release("jump")
			for i in 240: p.position = Vector3(c.x + 0.5, c.y + 1, c.z + 0.5); p.vel = Vector3.ZERO; await physics_frame
			print("TIDE grabbed 4 s: air %.1f of 10, health %.1f" % [sv.air, sv.health])
			Input.action_press("jump"); var u := 0
			while p.head_in_water and u < 900: u += 1; await physics_frame
			print("TIDE back up from the floor of 9 deep water: %.1f s, air %.1f" % [u / 60.0, sv.air])
			Input.action_release("jump")
			p.position = Vector3(c.x + 0.5, c.y + 9.5, c.z + 0.5); p.vel = Vector3.ZERO; u = 0
			while p.position.y > c.y + 0.1 and u < 900: u += 1; await physics_frame
			print("TIDE sinking 9 blocks: %.1f s" % (u / 60.0))
	game.quit_to_menu(); await process_frame; game.delete_world(info.id); quit()
