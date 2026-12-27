extends SceneTree
## Mike's gun/HUD look check (not part of the suite): SHOT_DIR=/some/dir/ (with the slash), ONLY=sidearm|repeater|scattergun|long_rifle
## to limit it. Run under xvfb OpenGL, e.g. xvfb-run -a godot --path godot --rendering-driver opengl3 --rendering-method
## gl_compatibility --resolution 1280x720 -s res://tests/shot_guns.gd
## Each gun, with and without a scope, at hip, aimed, reloading and firing.
var main
var out := ""

func _pin() -> void:
	main.time_of_day = 0.45
	root.get_node("Game").time_of_day = 0.45

func _frames(n: int) -> void:
	for i in n:
		_pin()
		await process_frame

func _shot(name: String) -> void:
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(out + name + ".png")

func _initialize() -> void:
	out = OS.get_environment("SHOT_DIR")
	await process_frame
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.apply_preset("medium")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var info = game.create_world("guns", "4242", "creative")
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await process_frame
	main.mobs.spawning = false
	main.mobs.clear()
	var p = main.player
	var w = main.world
	p.flying = true
	var top: int = w.gen.surface_height(0, 0)
	p.spawn_at(Vector3(0.5, top + 2.0, 0.5))
	p.yaw = 0.0
	p.pitch = -0.05
	var quiet := 0
	while quiet < 30:
		_pin()
		await process_frame
		quiet = 0 if w.pending_jobs() > 0 else quiet + 1
	main.mobs.spawn("pig", Vector3(0.5, w.gen.surface_height(0, -8) + 1, -7.5))
	var ids = root.get_node("Data").item_ids
	var inv = main.inventory
	var sel: int = main.interaction.selected
	var wp = main.weapons
	var only := OS.get_environment("ONLY")
	for gun in ["SIDEARM", "REPEATER", "SCATTERGUN", "LONG_RIFLE"]:
		for att in [[], ["scope"]]:
			var tag: String = String(gun).to_lower() + ("_scope" if not att.is_empty() else "")
			if only != "" and not tag.begins_with(only): continue
			inv.slots[sel] = {"id": int(ids[gun]), "count": 1, "att": att}
			inv.changed()
			await _frames(30)
			await _shot(tag + "_1hip")
			Input.action_press("use")
			await _frames(30)
			await _shot(tag + "_2ads")
			Input.action_release("use")
			await _frames(20)
			inv.slots[sel].mag = 9      # (it would load itself again, a bolt gun)
			if att.is_empty():
				# reloading at fixed points of the animation
				inv.slots[sel].mag = 0
				wp.start_reload()
				for pr in ([0.06, 0.15, 0.24, 0.3, 0.5, 0.58, 0.68, 0.8] if gun == "LONG_RIFLE" else [0.15, 0.35, 0.5, 0.65, 0.85]):
					wp.reload = wp.reload_dur * (1.0 - pr)
					await process_frame
					wp.reload = wp.reload_dur * (1.0 - pr)
					await _shot(tag + "_3reload%02d" % int(pr * 100))
				wp.reload = 0.0
				await _frames(10)
				# firing (held trigger for the repeater, clicks for the others), a few frames in a row
				for i in 4:
					if gun == "REPEATER":
						Input.action_press("attack")
					else:
						wp._trigger = true
					await process_frame
					await _shot(tag + "_4fire%d" % i)
				Input.action_release("attack")
				await _frames(10)
	print("GUNSHOTS done")
	game.quit_to_menu()
	await process_frame
	game.delete_world(info.id)
	quit()
