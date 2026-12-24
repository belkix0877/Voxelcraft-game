extends RefCounted
## The 1.0.9 play test's gun findings (Mike's B1-B5), kept fixed:
##  - the gun in the body's hand only casts its shadow in first person (drawn, it rose into view beside the
##    first-person gun when aiming: the "ghost gun", and the model seen inside the scope)
##  - the sidearm's scope is a low-zoom reflex sight; the long guns keep the magnified scope
##  - the Scattergun aims along a bead: the bead lines up with the eye line and the receiver stays below it
##  - while reloading, the ammo count stays on its own line and a reload bar shows above it

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func _id(key: String) -> int:
	return int(Data.item_ids[key])

func test_scope_styles_and_zoom() -> String:
	var side := {"id": _id("SIDEARM"), "count": 1, "att": ["scope"]}
	var rep := {"id": _id("REPEATER"), "count": 1, "att": ["scope"]}
	var bare := {"id": _id("REPEATER"), "count": 1, "att": []}
	if Weapons.scope_style(side) != "reflex": return "the sidearm's scope is %s, wanted a reflex sight" % Weapons.scope_style(side)
	if Weapons.scope_style(rep) != "scope": return "the repeater's scope is %s, wanted the magnified scope" % Weapons.scope_style(rep)
	if not (Weapons.scope_zoom(rep) < Weapons.scope_zoom(side) and Weapons.scope_zoom(side) < Weapons.scope_zoom(bare)):
		return "zoom order wrong: scope %.2f, reflex %.2f, iron sights %.2f (wanted scope < reflex < iron)" % [Weapons.scope_zoom(rep), Weapons.scope_zoom(side), Weapons.scope_zoom(bare)]
	return ""

func test_scattergun_bead_sight() -> String:
	var g := GunModel.meshes(_id("SCATTERGUN"))
	var m := GunModel.model_of(_id("SCATTERGUN"))
	var eye := float(g.ads_sight)
	var dist := absf(float((g.muzzle as Vector3).z) + float(g.ads_z))   # eye to muzzle, along the gun
	# the bead: the highest part right at the muzzle
	var bead_top := -1.0
	var receiver_top := -1.0
	for p in m.parts:
		if p is Dictionary and String(p.get("s", "box")) != "cyl":
			var a: Array = p.a
			var b: Array = p.b
			if maxf(a[2], b[2]) < float((g.muzzle as Vector3).z) + 0.02:
				bead_top = maxf(bead_top, maxf(a[1], b[1]))
			elif minf(a[2], b[2]) < 0.0 and maxf(a[2], b[2]) > -0.2:
				receiver_top = maxf(receiver_top, maxf(a[1], b[1]))
	if bead_top < 0.0: return "the Scattergun has no bead at the muzzle"
	# with the muzzle-up tilt, the bead sits on the eye line (within ~0.3 degrees)
	var bead_angle := atan2(eye - bead_top, dist) - float(g.ads_pitch)
	if absf(bead_angle) > 0.006: return "the bead is %.2f degrees off the eye line" % rad_to_deg(bead_angle)
	# the receiver stays well under the eye line (the play test: its back filled the middle of the screen)
	if eye - receiver_top < 0.03: return "the receiver's top is only %.3f below the eye line" % (eye - receiver_top)
	return ""

func test_ghost_gun_and_reload_hud() -> String:
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames(2)
	var info := Game.create_world("QA gun view", "4242", "creative")
	Game.play_world(info)
	var t0 := Time.get_ticks_msec()
	while Game.state != Game.State.PLAYING and Time.get_ticks_msec() - t0 < 120000:
		await _frames(1)
	var err := ""
	if Game.state != Game.State.PLAYING:
		err = "never reached PLAYING"
	else:
		err = await _run(main)
	main.player.view_mode = 0
	Game.quit_to_menu()
	await _frames(10)
	main.queue_free()
	Game.delete_world(info.id)
	await _frames(2)
	return err

func _run(main: Node) -> String:
	var p: Player = main.player
	main.mobs.spawning = false
	p.flying = true
	var sel: int = main.interaction.selected
	main.inventory.slots[sel] = {"id": _id("REPEATER"), "count": 1, "att": ["scope"], "mag": 10}
	main.inventory.changed()
	await _frames(5)
	var view: PlayerView = main.view
	if view._tp_gun == null or view._tp_gun.get_child_count() == 0: return "no third-person gun was built"
	for c in view._tp_gun.get_children():
		if (c as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			return "in first person the body's gun part %s is drawn (cast_shadow %d), not shadow-only" % [c.name, (c as GeometryInstance3D).cast_shadow]
	p.view_mode = 1
	await _frames(3)
	for c in view._tp_gun.get_children():
		if (c as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			return "seen from behind the body's gun part %s isn't drawn" % c.name
	p.view_mode = 0
	await _frames(3)
	# reloading: the count line stays as it was, and the reload bar shows and fills
	var hud = main.ui.hud
	if hud == null or hud.get("_ammo") == null: return "couldn't find the HUD's ammo readout"
	var before: String = hud._ammo.text
	main.weapons.start_reload()
	await _frames(20)
	if not hud._reload_row.visible: return "no reload bar while reloading"
	if hud._ammo.text != before: return "the ammo count changed while reloading: %s -> %s" % [before.c_escape(), String(hud._ammo.text).c_escape()]
	if hud._reload_bar.value <= 0.0: return "the reload bar isn't filling (%.2f)" % hud._reload_bar.value
	# wait on the clock: the reload runs on physics ticks, and headless frames can come faster than those
	var t1 := Time.get_ticks_msec()
	while main.weapons.reload > 0.0 and Time.get_ticks_msec() - t1 < 6000:
		await _frames(1)
	await _frames(5)
	if main.weapons.reload > 0.0: return "the reload never finished"
	if hud._reload_row.visible: return "the reload bar stayed after the reload"
	# aiming through the sidearm's reflex sight: the gun stays in view under the dot, the dot replaces the
	# crosshair; through the repeater's scope the gun is hidden (Alex's review of B1)
	main.inventory.slots[sel] = {"id": _id("SIDEARM"), "count": 1, "att": ["scope"], "mag": 12}
	main.inventory.changed()
	await _frames(20)
	Input.action_press("use")
	var t2 := Time.get_ticks_msec()   # aiming in runs on the clock, headless frames come faster
	while main.weapons.ads < 0.999 and Time.get_ticks_msec() - t2 < 3000:
		await _frames(1)
	await _frames(3)
	var ok_reflex: bool = view._gun_root.visible and hud._reflex.visible and hud.crosshair.modulate.a < 0.1
	var why := "gun %s, red dot %s, crosshair alpha %.2f" % [view._gun_root.visible, hud._reflex.visible, hud.crosshair.modulate.a]
	main.inventory.slots[sel] = {"id": _id("REPEATER"), "count": 1, "att": ["scope"], "mag": 10}
	main.inventory.changed()
	t2 = Time.get_ticks_msec()
	while (view._gun_root.visible or main.weapons.ads < 0.999) and Time.get_ticks_msec() - t2 < 3000:
		await _frames(1)
	var hidden_scoped: bool = not view._gun_root.visible
	Input.action_release("use")
	t2 = Time.get_ticks_msec()
	while main.weapons.ads > 0.0 and Time.get_ticks_msec() - t2 < 3000:
		await _frames(1)
	await _frames(3)
	if not ok_reflex: return "aiming the reflex sight: " + why
	if not hidden_scoped: return "the gun is still drawn through the repeater's scope"
	if hud.crosshair.modulate.a < 0.99: return "the crosshair didn't come back after aiming"
	return ""

func test_reflex_sight_model() -> String:
	var side := _id("SIDEARM")
	var rep := _id("REPEATER")
	var rm: Mesh = GunModel.attachment(side, "scope")
	var sm: Mesh = GunModel.attachment(rep, "scope")
	if rm == null or sm == null: return "missing a scope mesh"
	var ra := rm.get_aabb()
	if ra.size.z > 0.08 or ra.size.x > 0.04: return "the sidearm's sight is %s, not a small reflex sight" % ra.size
	if sm.get_aabb().size.z < 0.2: return "the repeater lost its long scope"
	# the eye looks through the window: above the slide and the iron sights, below the frame's top
	var eye := GunModel.reflex_eye(side)
	var sight: float = GunModel.meshes(side).sight
	if eye <= sight or eye >= ra.end.y - 0.004: return "reflex eye %.3f isn't inside the window (sight %.3f, frame top %.3f)" % [eye, sight, ra.end.y]
	return ""
