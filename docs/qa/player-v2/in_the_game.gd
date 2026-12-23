extends SceneTree
## The player in the real game: first-person arm, third person walking, crouching, the inventory's preview, the echo. OUT = folder.
var main; var p; var game; var outd := OS.get_environment("OUT")
func shot(n: String, frames := 30) -> void:
	for i in frames: main.time_of_day = 0.42; main.survival.health = 20.0; await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [outd, n]); printerr("VG ", n)
func _initialize() -> void:
	await process_frame
	game = root.get_node("Game"); var se = root.get_node("Settings"); se.apply_preset("medium"); se.set_value("render_distance", 3); se.set_value("controls_hint", false); se.set_value("dynamic_resolution", false)
	main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("vg", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.save_info(info); game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); p = main.player; var w = main.world; var c := Vector3i(floori(p.position.x), 100, floori(p.position.z))
	for x in range(-6, 7): for z in range(-6, 7): w.set_block(c.x + x, c.y - 1, c.z + z, 3)
	p.spawn_at(Vector3(c) + Vector3(0.5, 0, 0.5)); p.yaw = 0.6; p.pitch = -0.1; var inv = main.inventory
	for i in 60: await process_frame
	inv.slots[0] = null; inv.slots[1] = Items.mk_stack(125, 1); inv.slots[2] = Items.mk_stack(3, 20); inv.slots[3] = Items.mk_stack(165, 1); inv.slots[4] = Items.mk_stack(190, 1); inv.changed()
	for k in 5: main.interaction.select(k); await shot("fp%d" % k)
	for a in 4: inv.armor[a] = Items.mk_stack(154 + a, 1)
	inv.changed(); p.view_mode = 2; p.pitch = -0.15
	for k in [1, 2]: main.interaction.select(k); await shot("tp%d" % k)
	main.interaction.select(1); Input.action_press("move_forward"); await shot("walk", 25); Input.action_release("move_forward")
	p.spawn_at(Vector3(c) + Vector3(0.5, 0, 0.5)); Input.action_press("sneak"); await shot("crouch"); Input.action_release("sneak")
	p.view_mode = 0; main.interaction.open_container("inventory"); await shot("inventory", 40); game.set_state(game.State.PLAYING)
	main.survival.damage(1000.0, "A zombie got you.", {"raw": true}); await process_frame; main.survival.respawn(); for i in 20: await process_frame
	p.spawn_at(Vector3(c) + Vector3(0.5, 0, 5.0)); p.yaw = 0.0; p.pitch = -0.1; for i in 50: main.survival.health = 20.0; await process_frame
	var e = main.echo.echo; printerr("VG echo %s %s" % [e != null, e.body.pos if e != null else ""])
	if e != null: var d: Vector3 = e.body.pos - p.position; p.yaw = atan2(-d.x, -d.z)
	await shot("echo", 6); quit()
