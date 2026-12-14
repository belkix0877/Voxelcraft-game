extends SceneTree
## A soak test: plays the real game for a long time with random but sensible actions (walk, look, jump,
## sprint, sneak, dig, place, switch items, open the inventory, fight, eat, sleep, day/night, die and
## respawn, travel to the other dimensions and back, save, quit to the menu and reload), checking
## invariants every second. Not part of the regular suite (it runs for minutes).
##   G --headless --path godot -s res://tests/soak_bot.gd            (SOAK_MINUTES=5, SOAK_SEED=1 by default)
## Prints "SOAK OK ..." or "SOAK FAIL ..." lines and a summary; Godot's own SCRIPT ERROR lines in the
## output count as failures too (tools/soak.sh greps them).

var minutes := 5.0
var rng := RandomNumberGenerator.new()
var main: Node
var game: Node
var fails: Array[String] = []
var counts := {}
var node_marks: Array[int] = []
var stuck_t := 0.0
var t_start := 0
var _held: Array[String] = []
# class scripts are loaded at run time: they use autoloads, which don't exist yet when -s compiles this
var IT: GDScript
var DM: GDScript

func _initialize() -> void:
	minutes = float(OS.get_environment("SOAK_MINUTES")) if OS.get_environment("SOAK_MINUTES") != "" else 5.0
	rng.seed = int(OS.get_environment("SOAK_SEED")) if OS.get_environment("SOAK_SEED") != "" else 1
	IT = load("res://items/items.gd")
	DM = load("res://world/dims.gd")
	_run.call_deferred()

func _note(k: String) -> void:
	counts[k] = int(counts.get(k, 0)) + 1

func _fail(msg: String) -> void:
	if fails.size() < 60:
		print("SOAK FAIL t=%.0fs %s" % [_elapsed(), msg])
	fails.append(msg)

func _elapsed() -> float:
	return (Time.get_ticks_msec() - t_start) / 1000.0

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _seconds(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame
		_check_light()

func _press(a: String) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	Input.parse_input_event(e)
	if not _held.has(a):
		_held.append(a)

func _release(a: String) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = false
	Input.parse_input_event(e)
	_held.erase(a)

func _release_all() -> void:
	for a in _held.duplicate():
		_release(a)

## presses and releases the first key bound to an action (some screens only listen for keys)
func _key_for(a: String) -> void:
	for ev in InputMap.action_get_events(a):
		if ev is InputEventKey:
			for down in [true, false]:
				var k: InputEventKey = ev.duplicate()
				k.pressed = down
				Input.parse_input_event(k)
				await _frames(3)
			return

func _tap(a: String) -> void:
	_press(a)
	await _frames(3)
	_release(a)
	await _frames(2)

func _run() -> void:
	t_start = Time.get_ticks_msec()
	game = root.get_node("Game")
	var settings = root.get_node("Settings")
	settings.apply_preset("low")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	var info: Dictionary = game.create_world("Soak%d" % rng.seed, str(rng.seed), "survival", {"difficulty": "normal"})
	await _enter(info)
	var deadline := minutes * 60.0
	var next_save := 45.0
	var next_reload := 140.0
	var next_travel := 100.0
	while _elapsed() < deadline:
		if game.state == game.State.DEAD:
			_note("respawn")
			main.survival.respawn()
			await _frames(5)
		elif game.state == game.State.PLAYING:
			await _random_action()
		else:
			await _frames(2)
		_check()
		if _elapsed() > next_save:
			next_save += 45.0
			_note("save")
			main.save_game()
		if _elapsed() > next_travel and main.dims != null:
			next_travel += 100.0
			await _travel()
		if _elapsed() > next_reload:
			next_reload += 140.0
			await _reload(info)
	_release_all()
	_summary()
	quit(1 if not fails.is_empty() else 0)

func _enter(info: Dictionary) -> void:
	game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while game.state != game.State.PLAYING:
		await process_frame
		if Time.get_ticks_msec() - t0 > 120000:
			_fail("never finished loading")
			return
	await _frames(20)
	# give the player a useful kit (tools are found by name: not every item has a key)
	var D = root.get_node("Data")
	var inv = main.inventory
	for nm in ["Stone Pickaxe", "Stone Sword", "Bread", "Torch", "Bow", "Arrow", "Sidearm", "Rounds", "Cobblestone", "Oak Planks", "Planks"]:
		var id := _id_named(nm)
		if id > 0 and inv.count(id) == 0:
			inv.add(id, mini(32, IT.max_stack(id)))

func _id_named(nm: String) -> int:
	var D = root.get_node("Data")
	for i in D.blocks.size():
		if String(D.blocks[i].get("name", "")) == nm:
			return i
	for k in D.items:
		if String(D.items[k].get("name", "")) == nm:
			return int(k)
	return -1

func _reload(info: Dictionary) -> void:
	_note("reload")
	_release_all()
	# a player can't quit mid-trip (the loading screen is up): wait for a travel or respawn trip to end
	var tw := Time.get_ticks_msec()
	while game.state == game.State.LOADING and Time.get_ticks_msec() - tw < 60000:
		await process_frame
	var pos: Vector3 = main.player.position
	var was_dead: bool = main.survival.dead   # saved while dead: you come back respawned at home, by design
	var was := "%s dead=%s" % [main.dims.dim if main.dims != null else "?", was_dead]
	game.quit_to_menu()
	var t0 := Time.get_ticks_msec()
	while game.state != game.State.MENU and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	await _frames(30)
	node_marks.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if orphans > 50:
		_fail("%d orphan nodes after closing the world" % orphans)
	if node_marks.size() >= 3 and node_marks[-1] > node_marks[0] * 1.15 + 50:
		_fail("node count grows across reloads: %s" % [node_marks])
	await _enter(game.world_info if not game.world_info.is_empty() else info)
	print("SOAK reload: closed in %s at %s, back in %s at %s" % [was, pos, main.dims.dim if main.dims != null else "?", main.player.position])
	if not was_dead and main.player != null and main.dims != null and main.dims.dim == DM.OVER and pos.distance_to(main.player.position) > 3.0 and pos.y > 0.0:
		_fail("reloaded %.1f blocks from where the game was closed (%s → %s)" % [pos.distance_to(main.player.position), pos, main.player.position])

func _travel() -> void:
	var to: String = DM.EMBER if main.dims.dim == DM.OVER else (DM.SKY if main.dims.dim == DM.EMBER else DM.OVER)
	_note("travel_" + to)
	_release_all()
	main.dims.travel(to)
	var t0 := Time.get_ticks_msec()
	while (main.dims.dim != to or game.state != game.State.PLAYING) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	if main.dims.dim != to:
		_fail("travel to %s never finished" % to)
	await _frames(20)

func _random_action() -> void:
	var p = main.player
	var r := rng.randf()
	if r < 0.30:
		_note("walk")
		p.yaw += rng.randf_range(-1.2, 1.2)
		p.pitch = rng.randf_range(-0.6, 0.3)
		var dir: String = ["move_forward", "move_forward", "move_left", "move_right", "move_back"][rng.randi() % 5]
		_press(dir)
		if rng.randf() < 0.4: _press("sprint")
		var t := rng.randf_range(0.5, 2.5)
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < t * 1000.0 and game.state == game.State.PLAYING:
			if p.hit_wall:
				await _tap("jump")
			await process_frame
		_release(dir)
		_release("sprint")
	elif r < 0.45:
		_note("dig")
		_tap("hotbar_1")
		p.pitch = rng.randf_range(-1.2, 0.2)
		_press("attack")
		await _seconds(rng.randf_range(0.4, 2.0))
		_release("attack")
	elif r < 0.55:
		_note("place")
		var slot := _slot_with_block()
		if slot >= 0:
			_tap("hotbar_%d" % (slot + 1))
			p.pitch = rng.randf_range(-1.3, 0.1)
			await _tap("use")
	elif r < 0.60:
		_note("jump")
		await _tap("jump")
	elif r < 0.64:
		_note("sneak")
		_press("sneak")
		await _seconds(0.6)
		_release("sneak")
	elif r < 0.68:
		_note("inventory")
		await _tap("inventory")
		await _seconds(0.3)
		if game.state == game.State.INVENTORY:
			await _key_for("inventory")
		if game.state == game.State.INVENTORY:
			_fail("the inventory didn't close")
			game.set_state(game.State.PLAYING)
	elif r < 0.72:
		_note("hotbar")
		await _tap("hotbar_%d" % (rng.randi() % 9 + 1))
	elif r < 0.76:
		_note("shoot")
		var s := _slot_of("Sidearm") if rng.randf() < 0.5 else _slot_of("Bow")
		if s >= 0:
			await _tap("hotbar_%d" % (s + 1))
			_press("use")
			await _seconds(0.9)
			_press("attack")
			await _frames(4)
			_release("attack")
			_release("use")
			await _tap("reload")
	elif r < 0.79:
		_note("eat")
		main.survival.hunger = minf(main.survival.hunger, 12.0)
		var s := _slot_of("Bread")
		if s >= 0:
			await _tap("hotbar_%d" % (s + 1))
			await _tap("use")
	elif r < 0.82:
		_note("time_skip")
		main.time_of_day = fmod(main.time_of_day + rng.randf_range(0.1, 0.5), 1.0)
	elif r < 0.84:
		_note("mobs_near")
		var m = main.mobs
		if m != null:
			var at: Vector3 = p.position + Vector3(rng.randf_range(-6, 6), 1, rng.randf_range(-6, 6))
			m.spawn(["zombie", "skeleton", "spider", "pig", "slime"][rng.randi() % 5], at)
	elif r < 0.85:
		_note("hurt")
		main.survival.damage(rng.randf_range(2.0, 30.0), "Soak test")
	elif r < 0.86:
		_note("view")
		await _tap("perspective")
	else:
		await _seconds(0.3)

func _slot_with_block() -> int:
	var inv = main.inventory
	for i in 9:
		var s = inv.slots[i]
		if s != null and main.get_node("/root/Data").is_block(int(s.id)):
			return i
	return -1

func _slot_of(nm: String) -> int:
	var id := _id_named(nm)
	var inv = main.inventory
	for i in 9:
		if inv.slots[i] != null and int(inv.slots[i].id) == id:
			return i
	# move it into the hotbar's last slot
	for i in range(9, inv.slots.size()):
		if inv.slots[i] != null and int(inv.slots[i].id) == id:
			var tmp = inv.slots[8]
			inv.slots[8] = inv.slots[i]
			inv.slots[i] = tmp
			inv.changed()
			return 8
	return -1

## cheap per-frame checks
func _check_light() -> void:
	if main == null or main.player == null:
		return
	var p: Vector3 = main.player.position
	if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)):
		_fail("player position is not finite: %s" % p)

## the invariants, about once a second
var _last_check := 0
func _check() -> void:
	if Time.get_ticks_msec() - _last_check < 1000:
		return
	_last_check = Time.get_ticks_msec()
	if game.state == game.State.LOADING:
		stuck_t += 1.0
		if stuck_t > 90.0:
			_fail("stuck loading")
			stuck_t = 0.0
		return
	stuck_t = 0.0
	if main.player == null:
		return
	var p = main.player
	var w = main.world
	# not inside a solid block (feet and head), for more than a moment
	var bx := floori(p.position.x)
	var bz := floori(p.position.z)
	var feet: int = w.get_block(bx, floori(p.position.y + 0.1), bz)
	var head: int = w.get_block(bx, floori(p.position.y + 1.5), bz)
	if Blocks.solid[feet] and Blocks.solid[head] and not p.flying:
		_note("inside_block")
		if int(counts.get("inside_block", 0)) % 5 == 4:
			_fail("the player has been inside solid blocks at %s (%d, %d)" % [p.position, feet, head])
	# inventory sane
	var D = root.get_node("Data")
	for i in main.inventory.slots.size():
		var s = main.inventory.slots[i]
		if s == null:
			continue
		var id := int(s.id)
		if D.name_of(id) == "" or D.name_of(id) == "?":
			_fail("slot %d holds an unknown id %d" % [i, id])
		if int(s.count) < 1 or int(s.count) > IT.max_stack(id):
			_fail("slot %d count %d (max %d) for %s" % [i, int(s.count), IT.max_stack(id), D.name_of(id)])
		if s.has("dur") and (int(s.dur) < 0 or int(s.dur) > int(IT.info(id).get("dur", 1 << 30))):
			_fail("slot %d durability %d out of range for %s" % [i, int(s.dur), D.name_of(id)])
	# vitals sane
	var sv = main.survival
	if sv.health < 0.0 or sv.health > 20.01 or sv.hunger < 0.0 or sv.hunger > 20.01:
		_fail("vitals out of range: health %.2f hunger %.2f" % [sv.health, sv.hunger])
	# bounded entity counts
	if main.mobs != null and main.mobs.mobs.size() > 150:
		_fail("%d mobs alive" % main.mobs.mobs.size())
	if main.drops != null and main.drops.drops.size() > 400:
		_fail("%d dropped items" % main.drops.drops.size())

func _summary() -> void:
	var keys := counts.keys()
	keys.sort()
	var parts: Array[String] = []
	for k in keys:
		parts.append("%s %d" % [k, counts[k]])
	print("SOAK actions: " + ", ".join(parts))
	print("SOAK node counts after reloads: %s" % [node_marks])
	print("SOAK %s after %.0f s: %d failures" % ["OK" if fails.is_empty() else "FAIL", _elapsed(), fails.size()])
