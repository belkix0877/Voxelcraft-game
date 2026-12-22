extends RefCounted
## End to end, weapons and toys (stage 3d): guns fire and hurt mobs, reload (magazine and shell by shell),
## attachments fit at the gunsmith bench and change the gun, a gun's magazine and attachments survive
## saving, the bow shoots an arrow after a draw, the skateboard rolls, scores tricks and bails.

var tree: SceneTree
var main: Node
var w: Weapons
var p: Player
var inv: Inventory

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _id(k: String) -> int:
	return int(Data.item_ids[k])

func _grid(cells: Dictionary) -> Array:
	var g := []
	g.resize(9)
	g.fill(null)
	for k in cells:
		g[k] = cells[k]
	return g

func test_weapons_and_toys() -> String:
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("Weapons test", "2024", "survival")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	if Game.state != Game.State.PLAYING: return "never reached PLAYING"
	w = main.weapons
	p = main.player
	inv = main.inventory
	main.mobs.clear()
	await _frames(20)
	# a flat pad up in the air so nothing is in the way
	var b := Vector3i(floori(p.position.x), floori(p.position.y) + 14, floori(p.position.z))
	for z in range(-45, 11):
		for x in range(-10, 11):
			main.world.set_block(b.x + x, b.y - 1, b.z + z, Blocks.STONE)
			for y in range(0, 5):
				main.world.set_block(b.x + x, b.y + y, b.z + z, Blocks.AIR)
	main.sim.clear()
	p.spawn_at(Vector3(b.x + 0.5, b.y, b.z + 0.5))
	p.yaw = 0.0
	p.pitch = 0.0
	await _frames(10)

	# the gunsmith bench: rounds are a bench recipe; a scope fits a sidearm but not a scattergun
	var rounds := Crafting.match_recipe(_grid({0: {"id": _id("IRON"), "count": 1}, 1: {"id": _id("COAL"), "count": 1}}), 3, "bench")
	if rounds.get("id", 0) != _id("ROUNDS"): return "no rounds from the bench"
	var fitted := Crafting.match_recipe(_grid({0: Items.mk_stack(_id("SIDEARM")), 4: Items.mk_stack(_id("SCOPE"))}), 3, "bench")
	if fitted.is_empty() or not (Crafting.result_stack(fitted).att as Array).has("scope"): return "scope didn't fit the sidearm"
	if not Crafting.match_recipe(_grid({0: Items.mk_stack(_id("SCATTERGUN")), 4: Items.mk_stack(_id("SCOPE"))}), 3, "bench").is_empty(): return "a scope fitted a scattergun"
	var ext := Items.mk_stack(_id("REPEATER"))
	ext.att = ["mag"]
	if Guns.mag_cap(ext) != 45: return "extended magazine gives %d rounds" % Guns.mag_cap(ext)

	# fire at a pig: the magazine empties a round at a time and the pig takes damage
	var gun := Items.mk_stack(_id("SIDEARM"))
	gun.mag = 12
	inv.slots[0] = gun
	main.interaction.select(0)
	var pig = main.mobs.spawn("pig", Vector3(b.x + 0.5, b.y, b.z - 4.5))
	await _frames(2)
	# aim at the middle of the pig's body
	var to_pig: Vector3 = (pig.body.pos + Vector3(0, 0.45, 0)) - p.eye_position()
	p.pitch = atan2(to_pig.y, Vector2(to_pig.x, to_pig.z).length())
	p.yaw = atan2(-to_pig.x, -to_pig.z)
	var hp0: float = pig.hp
	w.cd = 0.0
	w.spread = 0.0
	var fx: MobFx = main.mobs.fx
	fx.clear()
	w.fire(gun, Guns.spec(int(gun.id)))
	if int(gun.mag) != 11: return "a shot left %d rounds" % int(gun.mag)
	if pig.hp >= hp0: return "the shot didn't hurt the pig (hp %.1f)" % pig.hp
	# first person: the casing and two puffs come out of the gun you see, in the gun rig (player_view.gd); the
	# world gets none (world-space ones flew off from half a block ahead: the 1.0.9 play test's floating squares)
	if fx._n != 0: return "a first-person shot made %d world particles, wanted none" % fx._n
	var casings := []
	var puffs := 0
	for f in main.view._fx:
		if f.age < f.life:
			if f.kind == "casing": casings.append(f)
			else: puffs += 1
	if casings.size() != 1 or puffs != 2: return "a first-person shot made %d casings and %d puffs, wanted 1 and 2" % [casings.size(), puffs]
	if casings[0].vel.x <= 0.0: return "the first-person casing flew left, not right"
	await _frames(60)
	for f in main.view._fx:
		if f.age < f.life: return "a first-person %s was still showing a second after the shot" % f.kind
	# seen from behind: a brass casing flicks out into the world and two puffs of smoke at the muzzle
	p.view_mode = 1
	await _frames(2)
	main.mobs.clear()      # or the second shot kills it, and its puff counts as well (Mike)
	fx.clear()      # the pig's own puffs, if it died or landed meanwhile
	w.cd = 0.0
	w.fire(gun, Guns.spec(int(gun.id)))
	if fx._n != 3: return "a third-person shot made %d particles, wanted a casing and 2 puffs" % fx._n
	var brass := -1
	for i in fx._n:
		if fx._col[i].r > fx._col[i].b * 2.0: brass = i
	if brass < 0: return "no brass casing after a shot"
	var right := Vector3(cos(p.yaw), 0, -sin(p.yaw))
	if fx._vel[brass].dot(right) <= 0.0: return "the casing flew left, not right"
	# it lands on the floor instead of falling through it
	await _frames(40)
	for i in fx._n:
		if fx._col[i].r > fx._col[i].b * 2.0 and fx._pos[i].y < float(b.y) - 0.01:
			return "the casing sank through the floor (y %.2f, floor %d)" % [fx._pos[i].y, b.y]
	p.view_mode = 0

	# reload a magazine: takes what's needed from the inventory
	gun.mag = 5
	inv.add(_id("ROUNDS"), 20)
	w.start_reload()
	await _frames(int(Guns.spec(int(gun.id)).reload * 60.0) + 20)
	if int(gun.mag) != 12: return "reload left %d rounds" % int(gun.mag)
	if inv.count(_id("ROUNDS")) != 13: return "reload took %d rounds" % (20 - inv.count(_id("ROUNDS")))
	# a gun's magazine and attachments survive saving
	gun.att = ["grip"]
	var back := Inventory.new()
	back.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
	if int(back.slots[0].mag) != 12 or not (back.slots[0].att as Array).has("grip"): return "gun state lost on save: %s" % back.slots[0]

	# the scattergun loads shell by shell
	var sg := Items.mk_stack(_id("SCATTERGUN"))
	sg.mag = 4
	inv.slots[1] = sg
	inv.add(_id("SHELLS"), 10)
	main.interaction.select(1)
	await _frames(2)
	w.start_reload()
	await _frames(int(Guns.spec(int(sg.id)).reload * 60.0) + 10)
	if int(sg.mag) != 5: return "one reload step should load one shell (mag %d)" % int(sg.mag)
	await _frames(150)
	if int(sg.mag) != 6: return "shell reloading didn't continue to full (mag %d)" % int(sg.mag)

	# the bow: draw and release shoots an arrow and uses one
	inv.slots[2] = Items.mk_stack(_id("BOW"))
	inv.add(_id("ARROW"), 5)
	main.interaction.select(2)
	await _frames(2)
	var arrows_before: int = main.mobs.arrows.size()
	Input.action_press("use")
	await _frames(55)
	Input.action_release("use")
	await _frames(3)
	if main.mobs.arrows.size() <= arrows_before: return "no arrow left the bow"
	if inv.count(_id("ARROW")) != 4: return "the bow didn't use an arrow"

	# the skateboard: hop on, push, ollie a kickflip, land it
	inv.slots[3] = Items.mk_stack(_id("SKATEBOARD"))
	main.interaction.select(3)
	p.spawn_at(Vector3(b.x + 0.5, b.y, b.z + 9.5))
	p.yaw = 0.0
	await _frames(10)
	if not p.mount_board(): return "couldn't get on the board"
	Input.action_press("move_forward")
	await _frames(90)
	var spd := float(p.board.speed)
	if spd < 4.0: return "pushing only reached speed %.1f" % spd
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	await _frames(2)
	p.board_trick("Kickflip", 0.42)
	var score0: int = p.skate_score
	await _frames(70)
	Input.action_release("move_forward")
	if p.skate_score <= score0: return "landing a kickflip scored nothing (riding %s, on ground %s)" % [p.riding(), p.on_ground]
	# a trick that hasn't finished when you land is a bail: you come off the board
	await _frames(20)
	if not p.riding(): p.mount_board()
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(1)
	p.board_trick("360 Shuvit", 5.0)
	await _frames(60)
	if p.riding(): return "landing mid-trick should bail"

	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return ""
