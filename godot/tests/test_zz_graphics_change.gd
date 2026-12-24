extends RefCounted
## Settings that make the driver build shaders again wait for the "Applying graphics…" card (ui/graphics_change.gd):
## the card is up before they are applied, a whole preset is applied in one go, and what was used before is instant.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_card_first_then_the_change() -> String:
	var game: Node = tree.root.get_node("Game")
	var keep: Dictionary = Settings.values.duplicate(true)
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	Settings.apply_preset("medium")
	Settings.set_value("anti_aliasing", "off")
	Settings.set_value("shadow_softness", "normal")
	var info: Dictionary = game.create_world("graphics", "2", "creative", {})
	game.play_world(info)
	while game.state != game.State.PLAYING:
		await tree.process_frame
	var bad := await _steps(main)
	game.quit_to_menu()
	await tree.process_frame
	await tree.process_frame
	game.delete_world(info.id)
	main.queue_free()
	for k in keep:
		Settings.values[k] = keep[k]
	Settings.save_settings()
	await tree.process_frame
	return bad

func _idle(g: GraphicsChange) -> bool:
	for i in 60:
		if not g.busy(): return true
		await tree.process_frame
	return false

func _steps(main: Node) -> String:
	var g: GraphicsChange = main.graphics_change
	g.instant = false
	var vp := main.get_viewport()
	tree.paused = true      # as in the settings menu
	Settings.set_value("anti_aliasing", "msaa4")
	if not g.busy() or not g._cover.visible: return "no card for a first change to MSAA"
	if vp.msaa_3d != Viewport.MSAA_DISABLED: return "MSAA was applied before the card could be seen"
	Settings.set_value("shadow_softness", "soft")     # changed again while it waits
	if not await _idle(g): return "the card never went away"
	if vp.msaa_3d != Viewport.MSAA_4X: return "MSAA was never applied"
	if absf(main.sun.shadow_blur - main.shadow_blur("soft")) > 0.001: return "the second change was lost"
	if g._cover.visible: return "the card stayed up"
	Settings.set_value("anti_aliasing", "off")
	await _idle(g)
	Settings.set_value("anti_aliasing", "msaa4")
	if g.busy(): return "a combination used before showed the card again"
	if vp.msaa_3d != Viewport.MSAA_4X: return "a combination used before wasn't applied at once"
	Settings.set_value("brightness", 0.6)
	if g.busy(): return "brightness showed the card"
	Settings.apply_preset("low")                       # shadows off: a new combination
	if not g.busy(): return "a preset with new shaders showed no card"
	if not await _idle(g): return "the preset never finished"
	if main.sun.shadow_enabled or not main.world.lite: return "the preset's shadows were not applied"
	await tree.process_frame
	if main.get_children().any(func(n: Node) -> bool: return n is ShaderWarmup): return "the warm-up stayed behind"
	tree.paused = false
	return ""
