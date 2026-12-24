extends RefCounted
## The inventory's live 3D you (ui/player_preview.gd) and the numbers beside it: it wears what you wear, holds what's
## in your hand, turns when dragged, and the stats card shows the held item's damage and a ready Second Wind.

const ContainerScript := preload("res://ui/container_screen.gd")
const IRON := [154, 155, 156, 157]
const SWORD := 121

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_you_and_your_numbers() -> String:
	var saved := Game.world_info
	Game.world_info = {}
	var cs = ContainerScript.new()
	tree.root.add_child(cs)
	await tree.process_frame
	var err := await _run(cs)
	cs.queue_free()
	Game.world_info = saved
	await tree.process_frame
	return err

func _run(cs) -> String:
	var inv := Inventory.new()
	cs.fit(Vector2(1280, 720))
	cs.today = 3
	cs.open("inventory", inv)
	await tree.process_frame
	var you = cs.you
	if you == null: return "no 3D you on the survival inventory"
	# bare, it wears only what sticks out of the body itself (the pouch, cuffs and the like: "player_extras")
	var own := 0
	for e in MobModel.characters().get("player_extras", []): own += (e.geo.pos as Array).size() / 3
	var worn: int = 0 if you._armor.mesh == null else you._armor.mesh.surface_get_array_len(0)
	if worn != own or you._held != null: return "bare and empty-handed, yet it wears or holds something (%d corners, its own are %d)" % [worn, own]
	if cs.stats.damage.text != "1 dmg" or cs.stats.wind.visible: return "bare hands: %s, wind %s" % [cs.stats.damage.text, cs.stats.wind.visible]
	for i in 4: inv.armor[i] = Items.mk_stack(IRON[i], 1, 100)
	inv.slots[0] = Items.mk_stack(SWORD, 1, 100)
	inv.slots[20] = Items.mk_stack(int(Data.item_ids.SECOND_WIND), 1)
	cs.refresh()
	if you._armor.mesh == null: return "the armor isn't on it"
	if not you._held is MeshInstance3D: return "the sword isn't in its hand"
	if cs.stats.damage.text != "6 dmg": return "iron sword shows %s" % cs.stats.damage.text
	if not cs.stats.wind.visible: return "a carried Second Wind doesn't show as ready"
	Game.world_info["second_wind_day"] = 3
	inv.slots[0] = Items.mk_stack(int(Data.item_ids.SCATTERGUN), 1)
	cs.refresh()
	if cs.stats.wind.visible: return "a spent Second Wind shows as ready"
	if not String(cs.stats.damage.text).contains("×"): return "the Scattergun shows %s, not its pellets" % cs.stats.damage.text
	if you._held == null or you._held is MeshInstance3D: return "the gun isn't in its hand"
	inv.slots[0] = null
	cs.refresh()
	if you._held != null: return "it still holds the gun after it left your hand"
	# dragging turns it
	var y0: float = you._yaw
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	you._gui_input(press)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(50, 0)
	you._gui_input(move)
	if absf(you._yaw - y0) < 0.3: return "dragging doesn't turn it"
	cs.close()
	cs.open("inventory", inv, true)
	if cs.you != null: return "the creative palette kept the old 3D you"
	return ""
