extends RefCounted
## The death screen's longest texts (your echo's line, every boss tip) fit a 1280 x 720 window.

const DeathScreen := preload("res://ui/death_screen.gd")
var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_long_texts_fit() -> String:
	var d := DeathScreen.new()
	d.theme = UITheme.build()
	tree.root.add_child(d)
	d.visible = true
	var bad := ""
	for boss in DeathScreen.TIPS:
		d.set_info("The Mire Warden's wave broke over you: the " + boss, Vector3i(-12345, 64, -12345), false, true, "Where you first arrived, 12345 blocks from here")
		d.set_tip("the " + boss)
		await tree.process_frame
		await tree.process_frame
		var s: Vector2 = d.content.get_combined_minimum_size()
		if s.x > 1000.0 or s.y > 680.0: bad = "%s: the death screen needs %s" % [boss, s]
	d.set_info("A skeleton got you", Vector3i(-12345, 64, -12345), false, false, "Where you first arrived, 12345 blocks from here", false, true)
	d.set_tip("A skeleton got you", true)
	await tree.process_frame
	await tree.process_frame
	if d.tip_label.text == "" or d.content.get_combined_minimum_size().y > 680.0: bad = "the night's tip: %s" % d.content.get_combined_minimum_size()
	# a narrow window: nothing runs out on the right
	d.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for wide in [800, 640, 600]:
		d.size = Vector2(wide, 480)
		await tree.process_frame
		await tree.process_frame
		var ends: float = d.content.position.x + d.content.size.x
		if ends > wide: bad = "%d wide: the text ends at %.0f" % [wide, ends]
	d.queue_free()
	return bad
