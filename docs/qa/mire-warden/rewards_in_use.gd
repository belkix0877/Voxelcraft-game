extends SceneTree
## The Warden's rewards in use: air and swimming speed in 0..4 pieces of Mireplate, and the Lantern's pulse on creatures.
func _initialize() -> void:
	await process_frame
	var game = root.get_node("Game"); var main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var toasts := []; root.get_node("Events").on("toast", func(d): toasts.append(String(d.get("text", ""))))
	var info = game.create_world("gr", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); var p = main.player; var w = main.world; var sv = main.survival; var c := Vector3i(int(p.position.x), 100, int(p.position.z))
	for i in 200: await physics_frame
	for x in range(-4, 31): for z in range(-4, 5): for y in range(-1, 6):
		var rim: bool = y == -1 or x in [-4, 30] or z in [-4, 4]; w.set_block(c.x + x, c.y + y, c.z + z, 3 if rim else (Blocks.WATER if y < 4 else 0))
	for i in 60: await physics_frame
	for n in 5:
		for i in 4: main.inventory.armor[i] = Items.mk_stack(213 + i, 1) if i < n else null
		main.inventory.changed(); p.spawn_at(Vector3(c.x - 2.0, c.y + 1.0, c.z + 0.5)); p.yaw = -PI / 2; p.pitch = 0.0; sv.health = 20.0; sv.hunger = 20.0
		for i in 30: await physics_frame
		sv.air = sv.max_air(); Input.action_press("move_forward"); for i in 60: await physics_frame
		var x0: float = p.position.x; var a0: float = sv.air; for i in 120: await physics_frame
		Input.action_release("move_forward"); printerr("GEAR %d pieces: air %.0f, swims %.2f blocks/s, uses %.2f air/s, head under %s, sight x%.1f, armour %d" % [n, sv.max_air(), (p.position.x - x0) / 2.0, (a0 - sv.air) / 2.0, p.head_in_water, main.water_gear.sight(), main.inventory.armor_points()])
	for i in 4: main.inventory.armor[i] = null
	p.spawn_at(Vector3(c.x + 0.5, c.y + 0.2, c.z + 0.5)); await physics_frame
	var ms := []
	for q in [["zombie", 4, 0], ["zombie", 8, 0], ["zombie", 13, 0], ["pig", 4, 2], ["zombie", 4, 6]]:   # near, far, out of range, friendly, dry (above)
		var b = main.mobs.spawn(q[0], Vector3(c.x + q[1] + 0.5, c.y + q[2] * (1 if q[2] == 6 else 0), c.z + (2.5 if q[0] == "pig" else 0.5)))
		if b != null: ms.append([q, b, b.hp])
	var ok = main.water_gear.use_lantern(); var again = main.water_gear.use_lantern(); for i in 50: sv.health = 20.0; await physics_frame
	for m in ms: printerr("GEAR pulse on %s %d away%s: %.0f -> %s" % [m[0][0], m[0][1], ", dry" if m[0][2] == 6 else "", m[2], "%.0f" % m[1].hp if is_instance_valid(m[1]) else "gone"])
	printerr("GEAR pulse went %s, at once again %s, sight just after x%.1f, wait %.1f s" % [ok, again, main.water_gear.sight(), main.water_gear.wait]); main.mobs.clear()
	for i in 60 * 6: sv.health = 20.0; sv.air = 10.0; await physics_frame
	p.spawn_at(Vector3(c.x + 0.5, c.y + 40, c.z + 0.5)); p.flying = true; p.pitch = 0.0; await physics_frame; toasts.clear()
	printerr("GEAR in the air: %s %s" % [main.water_gear.use_lantern(), toasts]); quit()
