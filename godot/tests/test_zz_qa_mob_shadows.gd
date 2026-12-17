extends RefCounted
## 7e: creatures past the shadow distance cast no shadow (Godot would still draw them into the shadow map:
## about 1.5 draw calls and 1,700 primitives each). The range follows the "shadows" setting.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func _casts(m: Mob) -> bool:
	return m.model.mesh_instance.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func test_far_mobs_cast_no_shadow() -> String:
	var saved: Dictionary = Settings.values.duplicate(true)
	Settings.values["shadows"] = "low"
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA mob shadows", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		err = await _run(main)
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	Settings.values = saved
	await _frames(2)
	return err

## the point on the ground under (x, z)
func _ground(w: VoxelWorld, at: Vector3) -> Vector3:
	return Vector3(floorf(at.x) + 0.5, w.gen.surface_height(floori(at.x), floori(at.z)) + 1, floorf(at.z) + 0.5)

func _run(main: Node) -> String:
	var mm: MobManager = main.mobs
	var p: Player = main.player
	mm.spawning = false
	mm.clear()
	p.flying = true
	var range: float = main.mob_shadow_range("low")
	if absf(mm.shadow_range - range) > 0.01: return "mob shadow range %.0f, the Low shadow distance is %.0f" % [mm.shadow_range, range]
	var eye := p.eye_position()
	var w: VoxelWorld = main.world
	var near := mm.spawn("pig", _ground(w, eye + Vector3(0, 0, -10)))
	var far := mm.spawn("pig", _ground(w, eye + Vector3(0, 0, -(range + 12.0))))
	if near == null or far == null: return "a pig wasn't spawned (near %s, far %s)" % [near, far]
	await _frames(10)
	if not _casts(near): return "a pig 10 blocks away casts no shadow"
	if _casts(far): return "a pig %.0f blocks away (past the %.0f shadow distance) still casts a shadow" % [range + 12.0, range]
	# shadows off in the settings: nothing casts; back to High: its longer reach brings the far pig back
	Settings.set_value("shadows", "off")
	await _frames(10)
	if mm.shadow_range >= 0.0: return "shadows off left a mob shadow range of %.0f" % mm.shadow_range
	if _casts(near): return "with shadows off a pig still casts"
	Settings.set_value("shadows", "high")
	await _frames(10)
	var hr: float = main.mob_shadow_range("high")
	if absf(mm.shadow_range - hr) > 0.01: return "shadows high: range %.0f, expected %.0f" % [mm.shadow_range, hr]
	if far.body.pos.distance_to(p.eye_position()) < hr and not _casts(far): return "on High the pig at %.0f blocks lost its shadow" % far.body.pos.distance_to(p.eye_position())
	return ""
