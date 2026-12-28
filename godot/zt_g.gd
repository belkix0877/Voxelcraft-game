extends RefCounted
## films wild trees cut in the game itself. WHAT: which scenes
var used := []; var tree: SceneTree; var main; var p; var w; var cam: Camera3D
func out(s) -> void: printerr("OUT ", s)
func axe() -> int:
	for id in 2000:
		if Data.name_of(id) == "Iron Axe": return id
	return 0
func frames(n: int) -> void:
	for i in n: await tree.process_frame
func ground(x: int, z: int) -> int:
	for y in range(110, 40, -1):
		var id: int = w.get_block(x, y, z)
		if Blocks.solid[id] == 1 and not Items.is_leaves(id) and not WildTrees.is_log(id): return y + 1
		if id == Blocks.WATER: return -y
	return 0
func go(x: float, z: float) -> void:
	p.set_physics_process(false); p.position = Vector3(x, 100, z)
	for i in 900:
		await tree.process_frame
		if w.meshed_around(p.position, 3).x >= 49: break
func run(t: SceneTree) -> void:
	tree = t; var st = t.root.get_node("Settings"); st.hold_saves = true
	st.apply_preset(OS.get_environment("PRESET")); st.set_value("render_distance", 5); st.set_value("far_terrain", "off"); st.set_value("controls_hint", false)
	main = load("res://main.tscn").instantiate(); t.root.add_child(main); await frames(2)
	RenderingServer.render_loop_enabled = false
	Game.play_world(Game.create_world("Woods", OS.get_environment("SEED"), "survival", {"difficulty": "normal", "keep_inventory": true}))
	while Game.state != Game.State.PLAYING: await tree.process_frame
	p = main.player; w = main.world; main.mobs.spawning = false; main.mobs.clear(); main.ui.visible = false
	cam = Camera3D.new(); t.root.add_child(cam); cam.fov = 60
	var hold := func() -> void: main.time_of_day = float(OS.get_environment("HOUR")); Game.time_of_day = main.time_of_day; main.survival.health = 20.0
	tree.process_frame.connect(hold)
	for what in OS.get_environment("WHAT").split(","): await scene(what)
	out("DONE"); t.quit()
## a tree of these kinds with open ground on one side, or a slope, or water: [tree, the way it should fall]
func pick(kinds: Array, want: String) -> Array:
	var best := []; var top := -99.0
	for ring in 5:
		for t in w.gen.trees_near(roundi(p.position.x), roundi(p.position.z), 70):
			if not t[2] in kinds or not w.is_ready_at(t[0], t[1]): continue
			for k in 8:
				var d := Vector3.RIGHT.rotated(Vector3.UP, k * PI / 4)
				var score := 0.0; var h0 := int(t[3]) + 1
				if t[2] in used: score -= 3.0
				for r in range(1, 14):
					var x := floori(t[0] + 0.5 + d.x * r); var z := floori(t[1] + 0.5 + d.z * r)
					if not w.is_ready_at(x, z): score -= 9.0; continue
					var g := ground(x, z); var wet := g < 0; g = absi(g)
					if want == "flat": score -= absf(g - h0) * 2.0 + (9.0 if wet else 0.0)
					elif want == "down": score += (clampf(h0 - g, -3, r * 0.55) if not wet else -5.0)
					elif want == "up": score += clampf(g - h0, -3, r * 0.5) - (6.0 if wet else 0.0)
					elif want == "water": score += 2.0 if wet else (-1.0 if r > 3 else 0.0)
					for y in range(h0, h0 + 10):
						if WildTrees.is_log(w.get_block(x, y, z)): score -= 1.5
				for r in range(2, 9):
					for s in [-1.0, 0.0, 1.0]:
						var side := d.rotated(Vector3.UP, PI * 0.5)
						var x := floori(t[0] + side.x * r * 1.4 + d.x * (3 + s * 3)); var z := floori(t[1] + side.z * r * 1.4 + d.z * (3 + s * 3))
						for y in range(h0 + 1, h0 + 8): score -= 0.6 if w.get_block(x, y, z) != 0 else 0.0
				if score > top: top = score; best = [t, d]
		if not best.is_empty(): break
	out("%s: %s score %.1f" % [want, best, top]); return best
func scene(what: String) -> void:
	var kinds: Array = {"oak": [0], "big": [1], "birch": [2], "pine": [3, 4], "any": [0, 1, 2, 3, 4], "tall": [4]}[what.get_slice("-", 0)]
	var want := what.get_slice("-", 1); var view := what.get_slice("-", 2)
	var got := await pick(kinds, "flat" if want == "cow" else want)
	if got.is_empty(): out("no tree for " + what); return
	var t: Array = got[0]; var d: Vector3 = got[1]; var side := d.rotated(Vector3.UP, PI * 0.5)
	var foot := Vector3(t[0] + 0.5, t[3] + 1, t[1] + 0.5)
	p.position = foot - d * 1.9; p.position.y = absi(ground(floori(p.position.x), floori(p.position.z)))
	p.yaw = atan2(-d.x, -d.z); p.pitch = 0.1; p.vel = Vector3.ZERO
	main.inventory.slots[0] = Items.mk_stack(axe(), 1); main.interaction.selected = 0
	for r in range(0, 9):
		for s in range(-2, 3):
			var q := foot + side * r + d * (s + 3)
			for y in range(0, 3):
				if Blocks.model[w.get_block(floori(q.x), floori(q.y) + y, floori(q.z))] == Blocks.M_CROSS: w.set_block(floori(q.x), floori(q.y) + y, floori(q.z), 0)
	var m = null
	if want == "cow":
		m = main.mobs.spawn("spider", foot + d * 3.2 + side * 1.2); m.set_process(false); m.set_physics_process(false); m.yaw = 0
	if view == "eye": p.pitch = 0.35; p.camera.current = true; p.set_physics_process(true)
	else:
		p.visible = false
		var from := foot + side * 10.5 + d * 3.2 + Vector3(0, 3.4, 0); from.y = maxf(from.y, absi(ground(floori(from.x), floori(from.z))) + 1.7)
		cam.look_at_from_position(from, foot + d * 3.6 + Vector3(0, 2.6, 0)); cam.current = true
	await frames(60)
	RenderingServer.render_loop_enabled = true
	out("MARK %s %d" % [what, Engine.get_process_frames()])
	await frames(50)
	var cut := Vector3i(t[0], int(t[3]) + 2, t[1])
	if m != null: m.set_physics_process(false)
	main.interaction._break_block(cut, w.get_block(cut.x, cut.y, cut.z))
	if what.ends_with("slow"): Engine.time_scale = 0.25
	out("cut: %d fall" % main.felling.down.size())
	var last := -1; var n := 0; if m != null: main.mobs.set_process(false)
	while not main.felling.down.is_empty() and n < 1600:
		n += 1
		if view == "eye": p.pitch = move_toward(p.pitch, -0.12 if main.felling.down[0].at > 0.6 else 0.45, 0.012)
		var f = main.felling.down[0]
		if f.state == 2 and f.t > 0.9: Engine.time_scale = 1.0
		if f.state != last: out("state %d after %d frames, over %.2f, speed %.2f, %d logs weigh %.1f tall %.1f" % [f.state, n, f.at, f.speed, f.logs.size(), f.weighs, f.tall]); last = f.state
		if m != null and f.state == 1 and f.struck.has(m): m.set_process(true); m.set_physics_process(true); main.mobs.set_process(true)
		await tree.process_frame
	if m != null and is_instance_valid(m): out("spider's health %.1f" % m.hp)
	Engine.time_scale = 1.0; await frames(80)
	out("END %s %d" % [what, Engine.get_process_frames()])
	RenderingServer.render_loop_enabled = false
	main.mobs.set_process(true); main.mobs.clear(); main.drops.clear()
