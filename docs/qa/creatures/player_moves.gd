extends SceneTree
## OUT=folder: the player's moves, 8 frames each (pickaxe, shovel, sword, crouch, ride, swim, climb, eat, fall, hurt), and the zombie's strike
const C := 220
class D:
	var type := "player"; var dead := 0.0; var yaw := 0.0; var hspeed := 0.0; var speed := 4.3; var size := 2; var vel_y := 0.0
	var on_ground := true; var looking := false; var look_at := Vector3(0, 0.8, 6); var head_y := 1.6; var global_position := Vector3.ZERO
	var draw := 0.0; var attack_anim := 0.0; var sheared := false; var sky := 1.0; var blk := 0.0; var hurt := 0.0; var burn := 0.0
	var max_hp := 20.0; var chasing := false; var holding := false; var aim := 0.0; var aim_pitch := 0.0; var tool := ""
	var crouch := 0.0; var ride := 0.0; var grab := 0.0; var swim := 0.0; var climb := 0.0; var climb_y := 0.0; var eat := 0.0; var fall := 0.0
func _initialize() -> void:
	await process_frame
	var MM = load("res://entities/mob_model.gd"); MM.shared_ambient = Color(0.75, 0.78, 0.85); MM.shared_brightness = 1.0; MM.shared_version += 1
	var vp := SubViewport.new(); vp.size = Vector2i(C, C); vp.own_world_3d = true; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 2.9; cam.position = Vector3(0, 1.75, 5); cam.rotation.x = -0.17; vp.add_child(cam)
	# name, frames before, frames between, turn
	var rows := [["pickaxe", 40, 2, 1.1], ["shovel", 40, 2, 1.1], ["sword", 40, 2, 0.7], ["crouch", 40, 6, 1.1], ["ride", 40, 12, 0.9], ["swim", 40, 14, 1.2], ["climb", 40, 6, 2.4], ["eat", 40, 6, 0.7], ["fall", 40, 6, 0.9], ["hurt", 40, 2, 1.2], ["zombie", 40, 2, 1.2]]
	var only := OS.get_environment("ONLY")
	if only != "" and only != "x": rows = rows.filter(func(r): return only.split(",").has(r[0]))
	var sheet := Image.create(C * 8, C * rows.size(), false, Image.FORMAT_RGBA8); sheet.fill(Color(0.36, 0.42, 0.48))
	for r in rows.size():
		var what: String = rows[r][0]
		var b = MM.new("zombie" if what == "zombie" else "player", 0.3); vp.add_child(b); var m := D.new(); if what == "zombie": m.type = "zombie"
		b.look_t = 99.0; b.t = 5.0
		match what:
			"pickaxe", "shovel", "sword": m.tool = what; m.holding = true
			"crouch": m.crouch = 1.0; m.hspeed = 1.3
			"ride", "swim", "climb", "eat", "fall": m.set(what, 1.0)
		if what == "fall": m.on_ground = false; m.vel_y = -9.0
		if what == "eat": m.holding = true
		for n in int(rows[r][1]): b.animate(m, 1.0 / 60.0)
		if what in ["pickaxe", "shovel", "sword", "zombie"]: m.attack_anim = 1.0
		if what == "hurt": m.hurt = 0.4
		for k in 8:
			for n in int(rows[r][2]):
				m.attack_anim = maxf(0.0, m.attack_anim - 3.6 / 60.0); m.hurt = maxf(0.0, m.hurt - 1.0 / 60.0); m.climb_y += 2.4 * m.climb / 60.0
				b.animate(m, 1.0 / 60.0)
			b.transform = Transform3D(Basis(Vector3.UP, -float(rows[r][3])), Vector3.ZERO) * b.transform
			for n in 2: await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8); sheet.blend_rect(img, Rect2i(0, 0, C, C), Vector2i(k * C, r * C))
		b.free()
	sheet.save_png(OS.get_environment("OUT") + "/moods.png"); quit()
