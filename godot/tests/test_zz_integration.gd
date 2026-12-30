extends RefCounted
## End to end: the real main scene, a new world, loading, walking, jumping, breaking and placing.
## (Named zz so it runs last.)

var tree: SceneTree
var main: Node

func setup(t: SceneTree) -> void:
	tree = t

## n steps of the game, and at least one whole drawn frame: on a busy machine up to five steps fit into one frame, and what
## the game does once a frame (keys, the light in your hand) wouldn't have happened yet
func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame
	for i in 2:
		await tree.process_frame

func test_play_a_world() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Integration", "1234", "survival")
	var t0 := Time.get_ticks_msec()
	main.hud_hidden = true          # (F1 from the world before)
	Game.play_world(info)
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var load_ms := Time.get_ticks_msec() - t0
	print("  world loaded in %d ms, %d chunks" % [load_ms, main.world.chunks.size()])
	if Game.state != Game.State.PLAYING: return "never reached PLAYING"
	if not main.view.hide_fp or not main.interaction._hud_hidden: return "F1 was on, and in the next world the arm and the outline are back"
	main.hud_hidden = false
	Events.emit_event("hud_hidden", {"hidden": false})
	var p: Player = main.player
	# settle onto the ground
	await _frames(90)
	if not p.on_ground: return "player not on the ground at %s" % p.position
	if main.world.is_solid(floori(p.position.x), floori(p.position.y + 0.5), floori(p.position.z)): return "player inside a block"
	# walk forward for a second
	var start := p.position
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	var walked := Vector2(p.position.x - start.x, p.position.z - start.z).length()
	print("  walked %.2f blocks in 1 s" % walked)
	if walked < 1.5 and not p.position.y > start.y + 0.5: return "barely moved: %.2f" % walked
	# jump
	await _frames(30)
	var y0 := p.position.y
	Input.action_press("jump")
	var peak := y0
	for i in 30:
		await _frames(1)
		peak = max(peak, p.position.y)
	Input.action_release("jump")
	print("  jumped %.2f blocks" % (peak - y0))
	if peak - y0 < 1.0: return "jump too low: %.2f" % (peak - y0)
	await _frames(60)
	# break the block below the player's feet
	var ix: Interaction = main.interaction
	p.pitch = -1.5
	await _frames(2)
	if ix.target.is_empty(): return "no block targeted when looking down"
	var tp: Vector3i = ix.target.pos
	var tid := int(ix.target.id)
	Input.action_press("attack")
	var broke := false
	for i in 400:
		await _frames(1)
		if main.world.get_block(tp.x, tp.y, tp.z) != tid:
			broke = true
			break
	Input.action_release("attack")
	if not broke: return "holding attack didn't break %s" % Blocks.names[tid]
	var got := 0
	for s in ix.inv.slots:
		if s != null: got += int(s.count)
	var should_drop := Items.can_harvest(tid, null) and not Items.block_drops(tid, 0, 0.0, null).is_empty()
	if should_drop and got < 1: return "broken %s didn't reach the inventory" % Blocks.names[tid]
	if ix.inv.slots[0] == null:
		ix.inv.add(Blocks.DIRT, 1)
	# step out of the hole onto open ground, then place the block on the ground in front
	await _frames(30)
	var gx := floori(p.position.x) + 3
	var gz := floori(p.position.z)
	# terrain height (ignores trees); clear a little space so a tree can't be in the way
	var gy: int = main.world.gen.surface_height(gx, gz)
	for dz in range(-3, 1):
		for dy in range(1, 4):
			main.world.set_block(gx, gy + dy, gz + dz, Blocks.AIR)
	p.spawn_at(Vector3(gx + 0.5, gy + 1, gz + 0.5))
	await _frames(30)
	p.pitch = -1.2
	await _frames(2)
	if ix.target.is_empty():
		var below := []
		for dy in range(0, 4): below.append(Blocks.names[main.world.get_block(floori(p.position.x), floori(p.position.y) - dy, floori(p.position.z))])
		return "nothing to place against at %s yaw %.2f pitch %.2f dir %s; below: %s; ray: %s" % [p.position, p.yaw, p.pitch, p.look_dir(), below, main.world.raycast(p.eye_position(), p.look_dir(), 5.0)]
	var place_at: Vector3i = ix.target.pos + Vector3i(ix.target.normal)
	ix.select(0)
	Input.action_press("use")
	await _frames(3)
	Input.action_release("use")
	await _frames(3)
	if main.world.get_block(place_at.x, place_at.y, place_at.z) == Blocks.AIR: return "right click didn't place at %s" % place_at
	# F1 hides the interface, the first-person arm and item, and the outline round the block you look at; F1 again brings them back
	if not main.view._fp.visible: return "first-person arm hidden before F1"
	if not ix._outline.visible: return "no outline round the block before F1"
	for want_hidden in [true, false]:
		for down in [true, false]:
			var ev := InputEventAction.new()
			ev.action = "hide_hud"
			ev.pressed = down
			Input.parse_input_event(ev)
			await _frames(2)
		if main.hud_hidden != want_hidden: return "F1 didn't toggle the interface (%s)" % want_hidden
		if main.view._fp.visible == want_hidden: return "first-person arm visible=%s with the interface hidden=%s" % [main.view._fp.visible, want_hidden]
		if ix.target.is_empty(): return "no block looked at any more"
		if ix._outline.visible == want_hidden: return "outline visible=%s with the interface hidden=%s" % [ix._outline.visible, want_hidden]
	# the journal from the pause menu: some controllers have no button left for it
	Game.set_state(Game.State.PAUSED)
	await _frames(2)
	(main.ui.pause_column.find_child("JournalButton", false, false) as Button).pressed.emit()
	await _frames(2)
	if not main.ui.journal_screen.is_open: return "the pause menu doesn't open the journal"
	main.ui.close_journal()
	await _frames(2)
	if Game.state != Game.State.PLAYING: return "closing the journal leaves you in state %d" % Game.state
	# 5f: walking into a new biome names it, after two checks in it (not after one)
	var named := []
	var on_biome := func(d: Dictionary) -> void: named.append(String(d.name))
	Events.on("biome_entered", on_biome)
	var here: int = main.biome_here()
	if here < 0: return "no biome under the player"
	var other := (here + 1) % 10
	main._biome_shown = other
	main._biome_seen = other
	main._biome_t = 0.0
	main._update_biome(0.016)
	if not named.is_empty(): return "named a biome after one check: %s" % [named]
	main._biome_t = 0.0
	main._update_biome(0.016)
	Events.off("biome_entered", on_biome)
	if named != [main.biome_name(here)]: return "after two checks heard %s, want %s" % [named, main.biome_name(here)]
	await _frames(2)
	var bl: Label = main.get_tree().root.find_child("BiomeName", true, false)
	if bl == null or bl.text != main.biome_name(here): return "the HUD doesn't show the biome name"
	# 5f: a torch in the hand lights the terrain around you; putting it away puts the light out
	var ix2: Interaction = main.interaction
	if Interaction.hand_light_of(Blocks.TORCH) != 13: return "a held torch lights %d, want 13" % Interaction.hand_light_of(Blocks.TORCH)
	if Interaction.hand_light_of(int(Data.item_ids.LAVA_BUCKET)) != 10: return "a held lava bucket should light 10"
	if Interaction.hand_light_of(Blocks.STONE) != 0: return "held stone gives light"
	var keep = main.inventory.slots[ix2.selected]
	main.inventory.slots[ix2.selected] = Items.mk_stack(Blocks.TORCH, 4)
	await _frames(3)
	var tm := main.world._materials[0] as ShaderMaterial
	if absf(float(tm.get_shader_parameter("hand_light")) - 13.0 / 15.0) > 0.01: return "terrain hand light %s with a torch held" % tm.get_shader_parameter("hand_light")
	if (tm.get_shader_parameter("hand_pos") as Vector3).distance_to(p.eye_position()) > 0.5: return "the hand light isn't at the player"
	main.inventory.slots[ix2.selected] = keep
	await _frames(3)
	var off = tm.get_shader_parameter("hand_light")
	if off != null and float(off) != 0.0: return "the hand light stayed on after putting the torch away"
	# 1.0.2 play test: swimming into a bank whose top is level with the water, holding forward and jump,
	# climbs out (it used to bob just below the edge forever). A basin in the air: pool x in [bx-3, bx], bank
	# x in [bx+1, bx+3], water and bank tops both at by + 2.
	var bx := gx
	var bz := gz
	var by := gy + 8
	for x in range(bx - 4, bx + 4):
		for z in range(bz - 2, bz + 3):
			for y in range(by, by + 6):
				var id := Blocks.AIR
				if y == by or x == bx - 4 or z == bz - 2 or z == bz + 2:
					id = Blocks.STONE if y <= by + 1 else Blocks.AIR
				elif y == by + 1:
					id = Blocks.WATER if x <= bx else Blocks.STONE
				main.world.set_block(x, y, z, id)
	await _frames(5)
	p.spawn_at(Vector3(bx - 1.5, by + 1.0, bz + 0.5))
	p.yaw = -PI / 2.0   # facing +x, the bank
	p.pitch = 0.0
	await _frames(10)
	if not p.in_water: return "the swim test didn't start in water at %s" % p.position
	Input.action_press("move_forward")
	Input.action_press("jump")
	var out := false
	for i in 240:
		await _frames(1)
		if p.position.x > bx + 1.0 and p.position.y >= by + 2.0 - 0.01:
			out = true
			break
	# (let go as soon as they're over it: with jump held they touch the bank for one tick only, and hop on over its far side)
	Input.action_release("move_forward")
	Input.action_release("jump")
	for i in 60:
		if p.on_ground: break
		await _frames(1)
	if not out or not p.on_ground or p.position.x < bx + 0.7 or absf(p.position.y - by - 2.0) > 0.01: return "couldn't climb out of the water onto the bank: at %s" % p.position
	# save and quit
	Game.quit_to_menu()
	await _frames(10)
	if Game.state != Game.State.MENU: return "not back on the menu"
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return ""
