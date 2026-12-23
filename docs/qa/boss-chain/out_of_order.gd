extends SceneTree
var ts := []
func _initialize() -> void:
	await process_frame
	var ev = root.get_node("Events"); ev.on("toast", func(d): ts.append(String(d.text)))
	var game = root.get_node("Game"); var main = load("res://main.tscn").instantiate(); root.add_child(main); await process_frame
	var info = game.create_world("ord", "4242", "survival", {"difficulty": "normal"}); info["gen"] = 3; game.play_world(info)
	while game.state != game.State.PLAYING: await process_frame
	main.mobs.spawning = false; main.mobs.clear(); var p = main.player; var pr = main.progression
	var hl = main.world.gen.structures.hollows; var h: Dictionary = hl.nearest(p.position.x, p.position.z, 2400.0)
	main.hollows.down[main.hollows.key_of(h)] = true; ts.clear()
	ev.emit_event("mob_killed", {"type": "warden", "by_player": true, "pos": Vector3(h.x, h.y0, h.z)}); await process_frame
	printerr("ORD Warden first: ", ts); ts.clear()
	ev.emit_event("mob_killed", {"type": "thornback", "by_player": true, "pos": p.position}); await process_frame
	printerr("ORD then the Thornback: ", ts); printerr("ORD beaten Hollow at %s, journal points to %s" % [h.pool, main.journal.rumours]); ts.clear()
	ev.emit_event("mob_killed", {"type": "thornback", "by_player": true, "pos": p.position}); await process_frame
	printerr("ORD a second Thornback: ", ts); ts.clear()
	var before: Dictionary = main.world.gen.structures.hollows.nearest(p.position.x, p.position.z, 2400.0); var near := []
	for rx in range(-6, 7): for rz in range(-6, 7):
		var q: Dictionary = hl.hollow_at(rx, rz)
		if not q.is_empty(): near.append(roundi(Vector2(q.x - p.position.x, q.z - p.position.z).length()))
	near.sort(); printerr("ORD distances of all Hollows about: ", near.slice(0, 8)); quit()
