extends RefCounted
## docs/qa: the Void Wyrm brought down by an arrow in its mouth, on the Skyreach: pictures from where you stand and from the side. OUT=folder
var tree: SceneTree; var main; var game; var p; var shots := []
func ticks(n: int) -> void:
	for i in n: await tree.physics_frame
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + n + ".png"); print("SNAP ", n)
func look(at: Vector3) -> void:
	var d: Vector3 = at - p.eye_position(); p.yaw = atan2(-d.x, -d.z); p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
func find():
	for m in main.mobs.mobs: if is_instance_valid(m) and m.type == "wyrm": return m
	return null
func run(t: SceneTree) -> void:
	tree = t; game = t.root.get_node("Game"); var st = t.root.get_node("Settings"); st.hold_saves = true; st.apply_preset("medium"); st.set_value("render_distance", 4)
	main = load("res://main.tscn").instantiate(); t.root.add_child(main); await ticks(3)
	game.play_world(game.create_world("Film", "4242", "survival", {"difficulty": "normal"}))
	while game.state != game.State.PLAYING: await tree.process_frame
	p = main.player; main.mobs.spawning = false; main.dims.travel("sky")
	while main.dims.traveling or main.dims.dim != "sky" or game.state != game.State.PLAYING: await tree.process_frame
	main.mobs.spawning = false; await ticks(200)
	var w = find(); var k := 0
	while w == null and k < 600: await ticks(1); k += 1; w = find()
	main.inventory.slots[0] = Items.mk_stack(int(Data.item_ids.BOW), 1); main.inventory.changed(); main.interaction.select(0)
	print("SNAP home ", p.position, " wyrm ", w.body.pos)
	w.boss_state = "dive"; w.st = 6.0; w.aim = Vector3.INF; w.spit_cd = 99.0; var hit := false; var down := 0
	for i in 60 * 14:
		main.survival.health = 20.0; look(w.body.pos + Vector3(0, .8, 0)); await tree.physics_frame
		var d: float = w.body.pos.distance_to(p.position)
		if not hit and w.boss_state == "dive" and d < 13.0:
			await snap("1_dive"); hit = true
			var a := Arrow.new(w.body.pos + Vector3(0, .8, 0), Vector3(0, 5, 20), "player", 6.0); main.mobs.arrow_hits_mob(a); a.free(); print("SNAP now ", w.boss_state)
		if hit and w.boss_state == "down":
			down += 1
			if down == 1: main.get_node_or_null("HUD")
			if down == 120:
				await snap("3_down"); var s: Vector3 = p.position; var side: Vector3 = (w.segs[5] - w.body.pos); side.y = 0; side = Vector3(-side.z, 0, side.x).normalized()
				p.flying = true; p.spawn_at((w.body.pos + w.segs[7]) * .5 + side * 11.0 + Vector3(0, 4, 0)); look(w.segs[4]); await ticks(2); p.vel = Vector3.ZERO; look(w.segs[4]); await tree.process_frame; await snap("4_side"); p.spawn_at(s); p.flying = false
		if down > 0 and w.boss_state == "climb":
			await ticks(35); look(w.body.pos); await tree.process_frame; await snap("5_up"); break
	tree.quit()
